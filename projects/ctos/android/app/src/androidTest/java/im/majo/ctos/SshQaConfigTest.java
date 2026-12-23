package im.majo.ctos;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotEquals;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertSame;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import android.app.Instrumentation;
import android.content.Context;
import android.content.pm.PackageManager;
import android.os.Process;
import android.os.SystemClock;
import androidx.test.platform.app.InstrumentationRegistry;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.UUID;
import org.junit.Assume;
import org.junit.Before;
import org.junit.Test;

/**
 * Headless configuration probe for the isolated im.majo.ctos.qa1008 package.
 * It uses the installed production JNI parser with only an in-memory synthetic
 * SSH view or supplied manifest: no real vault, account, socket, command
 * execution or persistent write.
 */
public final class SshQaConfigTest {
    private static final String TARGET = "im.majo.ctos.qa1008";
    private static final String PRODUCTION = "im.majo.ctos";
    private static final String TEST = TARGET + ".test";
    private static final String ROOT_PATH = ".ssh/config";
    private static final String CHILD_PATH = ".ssh/parts/beta.conf";
    private static final String ROOT_CONFIG = "Host alpha\n"
            + "    HostName alpha.example\n"
            + "Include parts/beta.conf\n"
            + "Include %h.conf\n";
    private static final String CHILD_CONFIG = "Host beta\n"
            + "    User beta-user\n";

    /** Normal androidTest runs skip; the internal guard still asserts every detail. */
    @Before public void onlyIsolatedQaPackage() {
        Assume.assumeTrue("Only the isolated QA package is in scope",
                TARGET.equals(InstrumentationRegistry.getInstrumentation()
                        .getTargetContext().getPackageName()));
    }

    /** Fail closed unless the instrumentation really runs in the isolated QA package. */
    private static Context guard() throws Exception {
        Instrumentation instrumentation = InstrumentationRegistry.getInstrumentation();
        Context target = instrumentation.getTargetContext();
        assertEquals("Only the isolated QA package may run", TARGET, target.getPackageName());
        assertEquals("Unexpected test package", TEST,
                instrumentation.getContext().getPackageName());
        assertEquals("Unexpected target UID", target.getApplicationInfo().uid, Process.myUid());
        assertTrue("System UID cannot be a QA package",
                Process.myUid() >= Process.FIRST_APPLICATION_UID);
        assertNull("The QA package cannot share a UID",
                target.getPackageManager().getPackageInfo(TARGET, 0).sharedUserId);
        assertNull("The test package cannot share a UID",
                target.getPackageManager().getPackageInfo(TEST, 0).sharedUserId);
        try {
            int production = target.getPackageManager()
                    .getApplicationInfo(PRODUCTION, 0).uid;
            assertNotEquals("The QA package must be isolated from production",
                    production, Process.myUid());
        } catch (PackageManager.NameNotFoundException absent) {
            // A clean device without the production package is still isolated.
        }
        return target;
    }

    private static VaultManifest.FileObject config(String id, String path, String body,
            String... references) {
        return new VaultManifest.FileObject(VaultManifest.FileType.CONFIG, id, path, id,
                body.getBytes(StandardCharsets.UTF_8), VaultCollections.list(references));
    }

    /** Synthetic in-memory view; the envelope is wiped and never persisted. */
    private static SshPublicFileLease lease(VaultManifest.FileObject... files) throws Exception {
        long deadline = SystemClock.elapsedRealtime() + 30_000L;
        VaultEnvelope envelope = VaultEnvelope.encrypt(UUID.randomUUID(), 73,
                new byte[16], new byte[32], new byte[0]);
        try {
            VaultOperation operation = new VaultOperation(VaultOperation.Consumer.SSH,
                    VaultOperation.Purpose.SSH_FILES, ROOT_PATH, "", "qa-config",
                    envelope, 7, deadline);
            return SshPublicFileLease.create(new SshFileSnapshot(operation,
                    VaultCollections.list(files)));
        } finally {
            VaultCodec.wipe(envelope.salt);
            VaultCodec.wipe(envelope.nonce);
            VaultCodec.wipe(envelope.header);
            VaultCodec.wipe(envelope.ciphertext);
        }
    }

    private static SshConfigEvaluator.Request request(String alias) throws IOException {
        return new SshConfigEvaluator.Request(alias, "", "", "qa-local", "local.example",
                "", "", 0, Process.myUid());
    }

    private static String diagnostic(SshConfigEvaluator.EvaluationException failure) {
        return "reason=" + failure.diagnostic.reason + " object="
                + failure.diagnostic.object + " line=" + failure.diagnostic.line;
    }

    private static void runOrFail(SshConfigEvaluator evaluator) throws IOException {
        try {
            evaluator.run();
        } catch (SshConfigEvaluator.EvaluationException failure) {
            throw new AssertionError("Configuration evaluation failed: "
                    + diagnostic(failure), failure);
        }
    }

    @Test public void catalogListsTwoHostsAndIncludeSources() throws Exception {
        guard();
        try (SshPublicFileLease lease = lease(
                config("root", ROOT_PATH, ROOT_CONFIG, CHILD_PATH),
                config("child", CHILD_PATH, CHILD_CONFIG))) {
            long token = lease.nativeToken();
            try (SshConfigEvaluator evaluator = SshConfigEvaluator.openCatalog(lease)) {
                runOrFail(evaluator);
                SshConfigEvaluator.Catalog catalog = evaluator.catalog();
                assertTrue(catalog.declarationsOnly);
                assertFalse(catalog.omittedSelectors);
                assertFalse(catalog.hasMatch);
                assertTrue(catalog.includesIncomplete);
                assertEquals(2, catalog.scannedFiles);
                assertEquals(2, catalog.entries.size());
                assertEquals("alpha", catalog.entries.get(0).alias);
                assertEquals(1, catalog.entries.get(0).object);
                assertEquals(1, catalog.entries.get(0).line);
                assertEquals("beta", catalog.entries.get(1).alias);
                assertEquals(2, catalog.entries.get(1).object);
                assertEquals(1, catalog.entries.get(1).line);
                assertEquals(1, catalog.deferredSites.size());
                assertEquals(1, catalog.deferredSites.get(0).object);
                assertEquals(4, catalog.deferredSites.get(0).line);
                try {
                    evaluator.summary();
                    fail("A catalog is not an effective configuration");
                } catch (IOException expected) { }
            }
            assertTrue(lease.active());
            assertEquals(token, lease.nativeToken());
        }
    }

    @Test public void auditKeepsStaticIncludeEdgeAndDefersDynamicInclude() throws Exception {
        guard();
        VaultManifest.FileObject root = config("root", ROOT_PATH, ROOT_CONFIG, CHILD_PATH);
        VaultManifest.FileObject child = config("child", CHILD_PATH, CHILD_CONFIG);
        byte[] original = root.content.clone();
        SshManifestConfigInspector job = new SshManifestConfigInspector();
        try (VaultManifest manifest = new VaultManifest(VaultCollections.list(),
                VaultCollections.list(root, child))) {
            try {
                SshManifestConfigInspector.Report report;
                try {
                    report = job.inspectAudit(manifest,
                            SystemClock.elapsedRealtime() + 30_000L,
                            new SshManifestConfigInspector.Cancellation());
                } catch (SshConfigEvaluator.EvaluationException failure) {
                    throw new AssertionError("Audit evaluation failed: "
                            + diagnostic(failure), failure);
                }
                assertTrue(report.staticIncludeReferencesVerified);
                assertTrue(report.localEffectsPolicyChecked);
                assertTrue(report.declarationsOnly);
                assertFalse(report.admissionComplete);
                assertEquals(2, report.processedRootCount);
                SshManifestConfigInspector.Root first = report.roots.get(0);
                assertEquals(1, first.object);
                assertSame(first.catalog, first.audit.catalog);
                assertEquals(1, first.audit.edges.size());
                assertEquals(1, first.audit.edges.get(0).parent);
                assertEquals(3, first.audit.edges.get(0).line);
                assertEquals(2, first.audit.edges.get(0).child);
                assertEquals(2, first.catalog.entries.size());
                assertEquals("alpha", first.catalog.entries.get(0).alias);
                assertEquals("beta", first.catalog.entries.get(1).alias);
                assertTrue(first.catalog.includesIncomplete);
                assertEquals(1, first.catalog.deferredSites.size());
                assertFalse(report.roots.get(1).catalog.includesIncomplete);
                assertFalse(job.hasPendingCleanup());
                assertArrayEquals(original, root.content);
            } finally {
                job.close();
            }
        } finally {
            java.util.Arrays.fill(original, (byte)0);
        }
    }

    @Test public void effectiveConfigKeepsProxyJumpAndForwardDeclarations() throws Exception {
        guard();
        String body = "Host qa-target\n"
                + "    HostName target.example\n"
                + "    User qa-user\n"
                + "    ProxyJump qa-jump\n"
                + "    LocalForward 127.0.0.1:15001 target.example:80\n"
                + "    RemoteForward 15002 127.0.0.1:8080\n"
                + "    DynamicForward 15003\n"
                + "Host qa-jump\n"
                + "    HostName jump.example\n";
        try (SshPublicFileLease lease = lease(config("root", ROOT_PATH, body))) {
            try (SshConfigEvaluator evaluator = SshConfigEvaluator.open(lease,
                    request("qa-target"))) {
                runOrFail(evaluator);
                SshConfigEvaluator.Summary summary = evaluator.summary();
                assertEquals("qa-target", summary.alias);
                assertEquals("target.example", summary.hostname);
                assertEquals("qa-user", summary.user);
                assertEquals(22, summary.port);
                assertTrue(summary.hasJump);
                assertFalse(summary.hasRemoteCommand);
                assertFalse(summary.userRequired);
                assertEquals(2, summary.localForwards);
                assertEquals(1, summary.remoteForwards);
            }
            assertTrue(lease.active());
        }
    }

    @Test public void executionOptionsFailWithStaticDiagnostics() throws Exception {
        guard();
        String marker = "ctos-qa-must-not-run";
        String[] lines = {
                "ProxyCommand echo " + marker,
                "LocalCommand echo " + marker,
                "Match exec \"echo " + marker + "\""
        };
        for (String line : lines) {
            try (SshPublicFileLease lease = lease(config("root", ROOT_PATH,
                    "Host qa-diagnostic\n    " + line + "\n"))) {
                try (SshConfigEvaluator evaluator = SshConfigEvaluator.open(lease,
                        request("qa-diagnostic"))) {
                    try {
                        evaluator.run();
                        fail("An execution option must be rejected: " + line);
                    } catch (SshConfigEvaluator.EvaluationException expected) {
                        assertEquals(4, expected.diagnostic.reason);
                        assertEquals(1, expected.diagnostic.object);
                        assertEquals(2, expected.diagnostic.line);
                        assertTrue(expected.diagnostic.errorNumber > 0);
                        assertFalse(expected.getMessage().contains(marker));
                    }
                }
            }
        }
    }
}
