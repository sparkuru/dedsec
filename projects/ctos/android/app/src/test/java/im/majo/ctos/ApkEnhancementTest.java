package im.majo.ctos;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.nio.file.attribute.PosixFilePermission;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.EnumSet;
import java.util.Set;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import javax.xml.parsers.DocumentBuilderFactory;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;
import org.w3c.dom.Document;
import org.w3c.dom.Element;

public final class ApkEnhancementTest {
    private static final String MODEL = "PLR110";
    private static final String BUILD = "PLR110_16.0.1.306(CN01M001)";
    private static final String FILE_NAME = "safe_default_app_list.xml";
    private static final String VERIFIED_SHA256 =
            "b3909e89b8261c8997854d6812691045787d71caa9cd8f3e5309ecec80ddd8be";
    private static final String LEGACY_XML = """
            <!-- ctOS apk-enhancement v1 -->
            <default-app><item name="im.majo.ctos" role="installer" category="force" /></default-app>
            """;
    private static final Set<PosixFilePermission> PRIVATE = EnumSet.of(
            PosixFilePermission.OWNER_READ, PosixFilePermission.OWNER_WRITE);

    @Rule public final TemporaryFolder temporary = new TemporaryFolder();

    @Test public void supportedBuildAndUserAreExact() {
        assertTrue(ApkEnhancement.isSupported(MODEL, BUILD, 10_123));
        assertFalse(ApkEnhancement.isSupported("PLR111", BUILD, 10_123));
        assertFalse(ApkEnhancement.isSupported(MODEL, BUILD + "-ota", 10_123));
        assertFalse(ApkEnhancement.isSupported(MODEL, null, 10_123));
        assertFalse(ApkEnhancement.isSupported(MODEL, BUILD, 1_010_123));
        assertFalse(ApkEnhancement.isSupported(MODEL, BUILD, -1));
    }

    @Test public void cleanupOnlyIsLimitedToTheSameDeviceAndUserAfterAnUpdate() {
        assertFalse(ApkEnhancement.cleanupOnly(MODEL, BUILD, 10_123));
        assertTrue(ApkEnhancement.cleanupOnly(MODEL, "PLR110-after-ota", 10_123));
        assertTrue(ApkEnhancement.cleanupOnly(MODEL, null, 10_123));
        assertFalse(ApkEnhancement.cleanupOnly("PLR111", "updated", 10_123));
        assertFalse(ApkEnhancement.cleanupOnly(MODEL, "updated", 1_010_123));
        assertFalse(ApkEnhancement.cleanupOnly(MODEL, "updated", -1));
    }

    @Test public void whitelistAndDeviceChecksHappenBeforeAnyRootRequest() {
        AtomicInteger calls = new AtomicInteger();
        ApkEnhancement.RootRunner runner = script -> {
            calls.incrementAndGet();
            return "owned";
        };
        for (String invalid : new String[] {null, "", "inspect;id", "restore\nrm", "ENABLE"}) {
            assertEquals("error", ApkEnhancement.runForDevice(invalid, MODEL, BUILD, 10_123, runner));
        }
        assertEquals("unsupported", ApkEnhancement.runForDevice("enable", MODEL,
                "updated", 10_123, runner));
        assertEquals("unsupported", ApkEnhancement.runForDevice("restore", "other", BUILD,
                10_123, runner));
        assertEquals("unsupported", ApkEnhancement.runForDevice("inspect", MODEL, BUILD,
                1_010_123, runner));
        assertEquals(0, calls.get());
    }

    @Test public void otaAllowsInspectionAndCleanupButNeverAnewEnable() {
        AtomicInteger calls = new AtomicInteger();
        ApkEnhancement.RootRunner runner = script -> {
            calls.incrementAndGet();
            return "absent";
        };
        assertEquals("unsupported", ApkEnhancement.runForDevice("enable", MODEL,
                "PLR110-after-ota", 10_123, runner));
        assertEquals("absent", ApkEnhancement.runForDevice("inspect", MODEL,
                "PLR110-after-ota", 10_123, runner));
        assertEquals("absent", ApkEnhancement.runForDevice("restore", MODEL,
                "PLR110-after-ota", 10_123, runner));
        assertEquals(2, calls.get());
        assertEquals("legacy", ApkEnhancement.runForDevice("inspect", MODEL,
                "PLR110-after-ota", 10_123, script -> "legacy"));
        assertEquals("absent", ApkEnhancement.runForDevice("restoreLegacy", MODEL,
                "PLR110-after-ota", 10_123, runner));
        assertEquals(3, calls.get());
        assertEquals("error", ApkEnhancement.runForDevice("inspect", MODEL, BUILD, 10_123,
                script -> "not-a-state"));
        assertEquals("error", ApkEnhancement.runForDevice("inspect", MODEL, BUILD, 10_123,
                script -> { throw new IllegalStateException(); }));
        assertEquals("denied", ApkEnhancement.runForDevice("inspect", MODEL, BUILD, 10_123,
                script -> "denied"));
    }

    @Test public void rootWaitIsBoundedAndAlwaysDestroysTheProcess() {
        FakeProcess stalled = new FakeProcess("", false, 0);
        assertEquals("error", ApkEnhancement.awaitRoot(stalled, 125));
        assertEquals(125, stalled.timeoutMillis);
        assertTrue(stalled.destroyed);

        FakeProcess completed = new FakeProcess(
                "CTOS_APK_ROOT\nCTOS_APK_STATE=owned\n", true, 0);
        assertEquals("owned", ApkEnhancement.awaitRoot(completed, 125));
        assertTrue(completed.destroyed);

        assertEquals("denied", ApkEnhancement.awaitRoot(new FakeProcess("denied\n", true, 1), 125));
        assertEquals("error", ApkEnhancement.awaitRoot(new FakeProcess(
                "CTOS_APK_ROOT\nCTOS_APK_STATE=owned\nCTOS_APK_STATE=absent\n", true, 0), 125));
        char[] excessive = new char[5000];
        Arrays.fill(excessive, 'x');
        assertEquals("error", ApkEnhancement.awaitRoot(new FakeProcess(
                "CTOS_APK_ROOT\n" + new String(excessive), true, 0), 125));
    }

    @Test public void isolatedCreateInspectAndRestoreUsesRealXmlAndPrivateMode() throws Exception {
        Path dir = temporary.newFolder().toPath();
        Path target = dir.resolve(FILE_NAME);
        assertEquals("absent", run(dir, "inspect"));
        assertEquals("owned", run(dir, "enable"));
        assertEquals("owned", run(dir, "enable"));
        assertEquals("owned", run(dir, "inspect"));
        assertTrue(Files.isRegularFile(target, LinkOption.NOFOLLOW_LINKS));
        assertEquals(PRIVATE, Files.getPosixFilePermissions(target));

        byte[] bytes = Files.readAllBytes(target);
        assertEquals(VERIFIED_SHA256, sha256(bytes));
        Document document = DocumentBuilderFactory.newInstance().newDocumentBuilder()
                .parse(new ByteArrayInputStream(bytes));
        Element root = document.getDocumentElement();
        assertEquals("default-app", root.getTagName());
        assertEquals(1, root.getElementsByTagName("item").getLength());
        Element item = (Element) root.getElementsByTagName("item").item(0);
        assertEquals("im.majo.ctos", item.getAttribute("name"));
        assertEquals("installer", item.getAttribute("role"));
        assertEquals("force", item.getAttribute("category"));

        assertEquals("absent", run(dir, "restore"));
        assertEquals("absent", run(dir, "restore"));
        assertFalse(Files.exists(target, LinkOption.NOFOLLOW_LINKS));
        try (java.util.stream.Stream<Path> entries = Files.list(dir)) {
            assertEquals(0, entries.count());
        }
    }

    @Test public void restoringRequiresTheExactConfirmedFormat() throws Exception {
        Path dir = temporary.newFolder().toPath();
        Path target = dir.resolve(FILE_NAME);
        writeUtf8(target, LEGACY_XML);
        Files.setPosixFilePermissions(target, PRIVATE);
        for (String operation : new String[] {"inspect", "enable", "restore"}) {
            assertEquals("legacy", run(dir, operation));
            assertEquals(LEGACY_XML, readUtf8(target));
        }
        assertEquals("absent", run(dir, "restoreLegacy"));
        assertDirectoryEmpty(dir);
        assertEquals("owned", run(dir, "enable"));
        assertEquals("owned", run(dir, "restoreLegacy"));
        assertEquals(VERIFIED_SHA256, sha256(Files.readAllBytes(target)));
        writeUtf8(target, LEGACY_XML.replace("v1", "v2"));
        assertEquals("conflict", run(dir, "restoreLegacy"));
        assertEquals(LEGACY_XML.replace("v1", "v2"), readUtf8(target));
    }

    @Test public void existingForeignFileIsNeverOverwrittenOrRemoved() throws Exception {
        Path dir = temporary.newFolder().toPath();
        Path target = dir.resolve(FILE_NAME);
        byte[] foreign = "<default-app><item name=\"other\"/></default-app>\n"
                .getBytes(StandardCharsets.UTF_8);
        Files.write(target, foreign);
        Files.setPosixFilePermissions(target, PRIVATE);
        for (String operation : new String[] {"inspect", "enable", "restore"}) {
            assertEquals("conflict", run(dir, operation));
            assertEquals(new String(foreign, StandardCharsets.UTF_8), readUtf8(target));
        }
    }

    @Test public void evenWhitespaceChangesPreventRemoval() throws Exception {
        Path dir = temporary.newFolder().toPath();
        Path target = dir.resolve(FILE_NAME);
        assertEquals("owned", run(dir, "enable"));
        String changed = readUtf8(target).replace("    <item", "  <item");
        writeUtf8(target, changed);
        assertEquals("conflict", run(dir, "inspect"));
        assertEquals("conflict", run(dir, "enable"));
        assertEquals("conflict", run(dir, "restore"));
        assertEquals(changed, readUtf8(target));
    }

    @Test public void wrongPermissionsOrOwnerAreConflicts() throws Exception {
        Path dir = temporary.newFolder().toPath();
        Path target = dir.resolve(FILE_NAME);
        assertEquals("owned", run(dir, "enable"));
        Files.setPosixFilePermissions(target, EnumSet.of(PosixFilePermission.OWNER_READ,
                PosixFilePermission.OWNER_WRITE, PosixFilePermission.GROUP_READ));
        assertEquals("conflict", run(dir, "restore"));
        assertTrue(Files.exists(target));
        Files.setPosixFilePermissions(target, PRIVATE);
        String otherOwner = ApkEnhancement.fixtureScript("restore")
                .replace("owner=\"$(id -u):$(id -g)\"", "owner=999999:999999");
        assertEquals("conflict", runScript(dir, otherOwner));
        assertTrue(Files.exists(target));
    }

    @Test public void symlinksAndDirectoriesAreNeverFollowedOrRemoved() throws Exception {
        Path dir = temporary.newFolder().toPath();
        Path target = dir.resolve(FILE_NAME);
        Path foreign = dir.resolve("foreign");
        writeUtf8(foreign, "outside");
        Files.createSymbolicLink(target, foreign);
        assertEquals("conflict", run(dir, "enable"));
        assertEquals("conflict", run(dir, "restore"));
        assertTrue(Files.isSymbolicLink(target));
        assertEquals("outside", readUtf8(foreign));
        Files.delete(target);
        Files.createSymbolicLink(target, dir.resolve("missing"));
        assertEquals("conflict", run(dir, "enable"));
        assertEquals("conflict", run(dir, "restore"));
        assertTrue(Files.isSymbolicLink(target));
        Files.delete(target);
        Files.createDirectory(target);
        assertEquals("conflict", run(dir, "enable"));
        assertEquals("conflict", run(dir, "restore"));
        assertTrue(Files.isDirectory(target));
    }

    @Test public void matchingContentWithAnotherHardLinkIsNotOwned() throws Exception {
        Path dir = temporary.newFolder().toPath();
        Path target = dir.resolve(FILE_NAME);
        Path link = dir.resolve("another-name");
        assertEquals("owned", run(dir, "enable"));
        Files.createLink(link, target);
        assertEquals("conflict", run(dir, "inspect"));
        assertEquals("conflict", run(dir, "restore"));
        assertTrue(Files.exists(target));
        assertEquals(readUtf8(target), readUtf8(link));
    }

    @Test public void incompleteCreationCleansOnlyItsOwnTemporaryFiles() throws Exception {
        Path dir = temporary.newFolder("failed-create").toPath();
        Path commands = temporary.newFolder("failed-create-commands").toPath();
        writeCommand(commands, "stat", "#!/bin/sh\n"
                + "case \"$*\" in */fd/3*) exit 1 ;; esac\n"
                + "PATH=\"$CTOS_TEST_SYSTEM_PATH\" exec stat \"$@\"\n");
        assertEquals("error", runScript(dir, ApkEnhancement.fixtureScript("enable"), commands, false));
        assertDirectoryEmpty(dir);

        Files.delete(commands.resolve("stat"));
        writeCommand(commands, "chown", "#!/bin/sh\nexit 1\n");
        assertEquals("error", runScript(dir, ApkEnhancement.fixtureScript("enable"), commands, false));
        assertDirectoryEmpty(dir);
    }

    @Test public void creationDoesNotRemoveAReplacedTemporaryFile() throws Exception {
        Path dir = temporary.newFolder("replaced-create").toPath();
        Path commands = temporary.newFolder("replaced-create-commands").toPath();
        writeCommand(commands, "stat", "#!/bin/sh\n"
                + "for arg in \"$@\"; do\n"
                + "  case \"$arg\" in /proc/*/fd/3)\n"
                + "    pid=${arg#/proc/}; pid=${pid%/fd/3}\n"
                + "    tmp=\"$CTOS_TEST_DIR/.ctos-apk-enhancement.$pid\"\n"
                + "    PATH=\"$CTOS_TEST_SYSTEM_PATH\" mv -T -- \"$tmp\" \"$CTOS_TEST_DIR/displaced\" || exit 1\n"
                + "    printf '%s' foreign > \"$tmp\" || exit 1 ;;\n"
                + "  esac\n"
                + "done\n"
                + "PATH=\"$CTOS_TEST_SYSTEM_PATH\" exec stat \"$@\"\n");
        assertEquals("conflict", runScript(dir, ApkEnhancement.fixtureScript("enable"), commands, false));
        assertTrue(Files.exists(dir.resolve("displaced")));
        try (java.util.stream.Stream<Path> entries = Files.list(dir)) {
            Path replacement = entries.filter(path -> path.getFileName().toString()
                    .startsWith(".ctos-apk-enhancement.")).findFirst().orElseThrow(AssertionError::new);
            assertEquals("foreign", readUtf8(replacement));
        }
        assertFalse(Files.exists(dir.resolve(FILE_NAME)));
    }

    @Test public void failedDescriptorCheckDoesNotDeleteAReplacement() throws Exception {
        Path dir = temporary.newFolder("failed-stat-replacement").toPath();
        Path commands = temporary.newFolder("failed-stat-replacement-commands").toPath();
        writeCommand(commands, "stat", "#!/bin/sh\n"
                + "for arg in \"$@\"; do\n"
                + "  case \"$arg\" in /proc/*/fd/3)\n"
                + "    pid=${arg#/proc/}; pid=${pid%/fd/3}\n"
                + "    tmp=\"$CTOS_TEST_DIR/.ctos-apk-enhancement.$pid\"\n"
                + "    PATH=\"$CTOS_TEST_SYSTEM_PATH\" mv -T -- \"$tmp\" \"$CTOS_TEST_DIR/displaced\" || exit 1\n"
                + "    printf '%s' foreign > \"$tmp\" || exit 1\n"
                + "    exit 1 ;;\n"
                + "  esac\n"
                + "done\n"
                + "PATH=\"$CTOS_TEST_SYSTEM_PATH\" exec stat \"$@\"\n");
        assertEquals("error", runScript(dir, ApkEnhancement.fixtureScript("enable"), commands, false));
        assertTrue(Files.exists(dir.resolve("displaced")));
        try (java.util.stream.Stream<Path> entries = Files.list(dir)) {
            Path replacement = entries.filter(path -> path.getFileName().toString()
                    .startsWith(".ctos-apk-enhancement.")).findFirst().orElseThrow(AssertionError::new);
            assertEquals("foreign", readUtf8(replacement));
        }
        assertFalse(Files.exists(dir.resolve(FILE_NAME)));
    }

    @Test public void restoreReturnsAReplacedFileWithoutDeletingIt() throws Exception {
        Path dir = temporary.newFolder("replaced-restore").toPath();
        Path commands = temporary.newFolder("replaced-restore-commands").toPath();
        assertEquals("owned", run(dir, "enable"));
        writeRestoreRaceCommand(commands);
        assertEquals("conflict", runScript(dir, ApkEnhancement.fixtureScript("restore"), commands, false));
        assertEquals("foreign config", readUtf8(dir.resolve(FILE_NAME)));
        assertEquals(VERIFIED_SHA256, sha256(Files.readAllBytes(dir.resolve("displaced"))));
    }

    @Test public void restoreKeepsSameInodeWhenItsContentChangesDuringTheMove() throws Exception {
        Path dir = temporary.newFolder("modified-restore").toPath();
        Path commands = temporary.newFolder("modified-restore-commands").toPath();
        assertEquals("owned", run(dir, "enable"));
        writeCommand(commands, "mv", "#!/bin/sh\n"
                + "if [ \"$1\" = -T ] && [ \"$3\" = \"$CTOS_TEST_DIR/safe_default_app_list.xml\" ]; then\n"
                + "  PATH=\"$CTOS_TEST_SYSTEM_PATH\" mv \"$@\" || exit 1\n"
                + "  printf '%s' 'modified' > \"$4\" || exit 1\n"
                + "  exit 0\n"
                + "fi\n"
                + "PATH=\"$CTOS_TEST_SYSTEM_PATH\" exec mv \"$@\"\n");
        assertEquals("conflict", runScript(dir, ApkEnhancement.fixtureScript("restore"), commands, false));
        assertEquals("modified", readUtf8(dir.resolve(FILE_NAME)));
    }

    @Test public void restoreKeepsReplacedContentWhenTheOriginalNameBecomesOccupied() throws Exception {
        Path dir = temporary.newFolder("occupied-restore").toPath();
        Path commands = temporary.newFolder("occupied-restore-commands").toPath();
        assertEquals("owned", run(dir, "enable"));
        writeRestoreRaceCommand(commands);
        assertEquals("error", runScript(dir, ApkEnhancement.fixtureScript("restore"), commands, true));
        assertEquals("new occupant", readUtf8(dir.resolve(FILE_NAME)));
        assertEquals(VERIFIED_SHA256, sha256(Files.readAllBytes(dir.resolve("displaced"))));
        try (java.util.stream.Stream<Path> entries = Files.list(dir)) {
            Path retained = entries.filter(path -> Files.isDirectory(path)
                    && path.getFileName().toString().startsWith(".ctos-apk-enhancement."))
                    .findFirst().orElseThrow(AssertionError::new);
            assertEquals("foreign config", readUtf8(retained.resolve("candidate")));
            assertEquals(EnumSet.of(PosixFilePermission.OWNER_READ, PosixFilePermission.OWNER_WRITE,
                    PosixFilePermission.OWNER_EXECUTE), Files.getPosixFilePermissions(retained));
        }
    }

    @Test public void fixturePathIsAnArgumentEvenWhenItContainsShellSyntax() throws Exception {
        Path dir = temporary.newFolder("quoted-$(touch injected)-';false;#").toPath();
        assertEquals("owned", run(dir, "enable"));
        assertEquals("absent", run(dir, "restore"));
        assertFalse(Files.exists(dir.resolve("injected")));
    }

    @Test public void concurrentCreationDoesNotReplaceAnotherFile() throws Exception {
        Path dir = temporary.newFolder().toPath();
        CompletableFuture<String> first = CompletableFuture.supplyAsync(() -> uncheckedRun(dir, "enable"));
        CompletableFuture<String> second = CompletableFuture.supplyAsync(() -> uncheckedRun(dir, "enable"));
        String one = first.get(15, TimeUnit.SECONDS);
        String two = second.get(15, TimeUnit.SECONDS);
        assertTrue(one.equals("owned") || one.equals("conflict"));
        assertTrue(two.equals("owned") || two.equals("conflict"));
        assertEquals("owned", run(dir, "inspect"));
        assertEquals("absent", run(dir, "restore"));
    }

    private static String uncheckedRun(Path dir, String operation) {
        try { return run(dir, operation); }
        catch (Exception failure) { throw new AssertionError(failure); }
    }

    private static String run(Path dir, String operation) throws Exception {
        return runScript(dir, ApkEnhancement.fixtureScript(operation));
    }

    private static String runScript(Path dir, String script) throws Exception {
        return runScript(dir, script, null, false);
    }

    private static String runScript(Path dir, String script, Path commands, boolean occupy) throws Exception {
        // All paths and the shell's working directory are contained by @TemporaryFolder.
        ProcessBuilder builder = new ProcessBuilder("sh", "-c", script, "ctos-fixture", dir.toString())
                .directory(new File(dir.toString())).redirectErrorStream(true);
        if (commands != null) {
            String systemPath = System.getenv("PATH");
            if (systemPath == null || systemPath.isEmpty()) systemPath = "/usr/bin:/bin";
            builder.environment().put("CTOS_TEST_SYSTEM_PATH", systemPath);
            builder.environment().put("CTOS_TEST_DIR", dir.toString());
            builder.environment().put("CTOS_TEST_OCCUPY", occupy ? "yes" : "no");
            builder.environment().put("PATH", commands + File.pathSeparator + systemPath);
        }
        Process process = builder.start();
        try {
            assertTrue("fixture timed out", process.waitFor(10, TimeUnit.SECONDS));
            String output = readUtf8(process.getInputStream()).trim();
            assertEquals(output, 0, process.exitValue());
            assertTrue(output, output.startsWith("CTOS_APK_STATE="));
            return output.substring("CTOS_APK_STATE=".length());
        } finally {
            process.destroyForcibly();
        }
    }

    private static void writeRestoreRaceCommand(Path commands) throws IOException {
        writeCommand(commands, "mv", "#!/bin/sh\n"
                + "if [ \"$1\" = -T ] && [ \"$3\" = \"$CTOS_TEST_DIR/safe_default_app_list.xml\" ]; then\n"
                + "  PATH=\"$CTOS_TEST_SYSTEM_PATH\" mv -T -- \"$3\" \"$CTOS_TEST_DIR/displaced\" || exit 1\n"
                + "  printf '%s' 'foreign config' > \"$3\" || exit 1\n"
                + "fi\n"
                + "if [ \"$1\" = -nT ] && [ \"$CTOS_TEST_OCCUPY\" = yes ]; then\n"
                + "  printf '%s' 'new occupant' > \"$4\" || exit 1\n"
                + "fi\n"
                + "PATH=\"$CTOS_TEST_SYSTEM_PATH\" exec mv \"$@\"\n");
    }

    private static void writeCommand(Path directory, String name, String script) throws IOException {
        Path command = directory.resolve(name);
        writeUtf8(command, script);
        Files.setPosixFilePermissions(command, EnumSet.of(PosixFilePermission.OWNER_READ,
                PosixFilePermission.OWNER_WRITE, PosixFilePermission.OWNER_EXECUTE));
    }

    private static void assertDirectoryEmpty(Path directory) throws IOException {
        try (java.util.stream.Stream<Path> entries = Files.list(directory)) {
            assertEquals(0, entries.count());
        }
    }

    private static String sha256(byte[] bytes) throws Exception {
        StringBuilder hex = new StringBuilder();
        for (byte b : MessageDigest.getInstance("SHA-256").digest(bytes)) {
            hex.append(String.format("%02x", b & 0xff));
        }
        return hex.toString();
    }

    private static String readUtf8(Path path) throws IOException {
        return new String(Files.readAllBytes(path), StandardCharsets.UTF_8);
    }

    private static void writeUtf8(Path path, String text) throws IOException {
        Files.write(path, text.getBytes(StandardCharsets.UTF_8));
    }

    private static String readUtf8(InputStream input) throws IOException {
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        byte[] buffer = new byte[512];
        int count;
        while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
        return new String(output.toByteArray(), StandardCharsets.UTF_8);
    }

    private static final class FakeProcess extends Process {
        private final ByteArrayInputStream output;
        private final ByteArrayOutputStream input = new ByteArrayOutputStream();
        private final boolean finishes;
        private final int exit;
        long timeoutMillis;
        boolean destroyed;

        FakeProcess(String output, boolean finishes, int exit) {
            this.output = new ByteArrayInputStream(output.getBytes(StandardCharsets.UTF_8));
            this.finishes = finishes;
            this.exit = exit;
        }

        @Override public OutputStream getOutputStream() { return input; }
        @Override public InputStream getInputStream() { return output; }
        @Override public InputStream getErrorStream() { return new ByteArrayInputStream(new byte[0]); }
        @Override public int waitFor() { return exit; }
        @Override public boolean waitFor(long timeout, TimeUnit unit) {
            timeoutMillis = unit.toMillis(timeout);
            return finishes;
        }
        @Override public int exitValue() { return exit; }
        @Override public void destroy() { destroyed = true; }
        @Override public Process destroyForcibly() { destroyed = true; return this; }
    }
}
