package im.majo.ctos;

import android.os.SystemClock;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Compares the evaluated profile plan with the pinned OpenSSH client's {@code ssh -G}
 * for the supported fields. The client is the one shipped in the fixture image; this
 * is a bounded reference comparison, not device or connection evidence.
 */
public final class SshProductReferenceTest {
    private static final List<String> DEFAULT_IDENTITIES = Arrays.asList(
            "~/.ssh/id_rsa", "~/.ssh/id_ecdsa", "~/.ssh/id_ecdsa_sk", "~/.ssh/id_ed25519",
            "~/.ssh/id_ed25519_sk", "~/.ssh/id_xmss", "~/.ssh/id_dsa");
    private static final List<String> FIELDS = Arrays.asList(
            "user", "hostname", "port", "connecttimeout", "identityfile", "proxyjump",
            "localforward", "dynamicforward", "remoteforward", "exitonforwardfailure", "gatewayports",
            "requesttty", "serveraliveinterval", "serveralivecountmax");

    private static void require(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    private static String bracket(String host, int port) {
        return "[" + (host.isEmpty() ? "127.0.0.1" : host) + "]:" + port;
    }

    private static Map<String, List<String>> reference(String config, String alias) throws Exception {
        Process process = new ProcessBuilder("ssh", "-G", "-F", config, alias)
                .redirectErrorStream(true).start();
        List<String> lines;
        try (InputStream input = process.getInputStream()) {
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            input.transferTo(bytes);
            lines = Arrays.asList(bytes.toString(StandardCharsets.UTF_8).split("\n"));
        }
        require(process.waitFor() == 0, "reference ssh -G failed for " + alias);
        Map<String, List<String>> values = new LinkedHashMap<>();
        for (String line : lines) {
            int space = line.indexOf(' ');
            if (space <= 0) continue;
            String name = line.substring(0, space), value = line.substring(space + 1);
            if (!FIELDS.contains(name)) continue;
            if (name.equals("identityfile") && DEFAULT_IDENTITIES.contains(value)) continue;
            values.computeIfAbsent(name, ignored -> new ArrayList<>()).add(value);
        }
        return values;
    }

    private static String referenceJumpHost(String config, String alias) throws Exception {
        Map<String, List<String>> values = reference(config, alias);
        List<String> hostname = values.get("hostname");
        require(hostname != null && hostname.size() == 1, "reference jump has no hostname: " + alias);
        return hostname.get(0);
    }

    public static void main(String[] args) throws Exception {
        require(args.length >= 2, "expected a config path and aliases");
        String config = args[0];
        byte[] bytes = Files.readAllBytes(Path.of(config));
        int differences = 0, comparisons = 0;
        List<VaultManifest.FileObject> configs = new ArrayList<>();
        configs.add(new VaultManifest.FileObject(VaultManifest.FileType.CONFIG,
                SshConnectionMaterial.id("config", SshConnectionMaterial.ROOT), SshConnectionMaterial.ROOT,
                SshConnectionMaterial.id("config-owner", SshConnectionMaterial.ROOT), bytes, List.of()));
        List<byte[]> included = new ArrayList<>();
        try {
            for (String line : new String(bytes, StandardCharsets.UTF_8).split("\n")) {
                String trimmed = line.trim();
                if (trimmed.length() <= 8 || !trimmed.substring(0, 8).equalsIgnoreCase("Include ")) continue;
                String name = trimmed.substring(8).trim();
                byte[] content = Files.readAllBytes(Path.of(config).resolveSibling(name));
                included.add(content);
                String path = ".ssh/" + name;
                configs.add(new VaultManifest.FileObject(VaultManifest.FileType.CONFIG,
                        SshConnectionMaterial.id("config", path), path,
                        SshConnectionMaterial.id("config-owner", path), content, List.of()));
            }
        } catch (Exception failure) {
            for (byte[] content : included) VaultCodec.wipe(content);
            throw failure;
        }
        try (VaultManifest manifest = new VaultManifest(List.of(), configs);
                SshConnectionMaterial.Snapshot source = new SshConnectionMaterial.Snapshot(
                manifest, 3, 7, "fixture")) {
            for (int argument = 1; argument < args.length; argument++) {
                String alias = args[argument];
                SshConfigEvaluator.ProfileRoute route = SshConnectionMaterial.profileRoute(manifest,
                        SshConnectionMaterial.ROOT, alias, "", SystemClock.elapsedRealtime() + 30_000, () -> { });
                SshConfigEvaluator.ProfilePlan target = route.target();
                Map<String, List<String>> expected = new LinkedHashMap<>();
                expected.put("user", List.of(target.user));
                expected.put("hostname", List.of(target.hostname));
                expected.put("port", List.of(Integer.toString(target.port)));
                expected.put("connecttimeout", List.of(Long.toString(target.connectTimeoutMillis / 1000)));
                if (!target.identityHints.isEmpty()) expected.put("identityfile", target.identityHints);
                if (!route.jumps().isEmpty()) {
                    List<String> proxies = new ArrayList<>();
                    for (SshConfigEvaluator.ProfilePlan jump : route.jumps()) proxies.add(jump.hostname);
                    expected.put("proxyjump", proxies);
                }
                for (SshConfigEvaluator.Forward forward : target.forwards) {
                    if (forward.type == SshConfigEvaluator.Forward.LOCAL)
                        expected.computeIfAbsent("localforward", ignored -> new ArrayList<>())
                                .add(bracket(forward.listenHost, forward.listenPort)
                                        + " " + bracket(forward.connectHost, forward.connectPort));
                    else if (forward.type == SshConfigEvaluator.Forward.DYNAMIC)
                        expected.computeIfAbsent("dynamicforward", ignored -> new ArrayList<>())
                                .add(bracket(forward.listenHost, forward.listenPort));
                    else expected.computeIfAbsent("remoteforward", ignored -> new ArrayList<>())
                            .add(bracket(forward.listenHost, forward.listenPort)
                                    + " " + bracket(forward.connectHost, forward.connectPort));
                }
                expected.put("exitonforwardfailure", List.of(target.exitOnForwardFailure ? "yes" : "no"));
                expected.put("gatewayports", List.of(target.gatewayPorts == 0 ? "no"
                        : target.gatewayPorts == 1 ? "yes" : "clientspecified"));
                // ssh -G dumps RequestTTY no/yes as false/true, force as force and auto as auto.
                expected.put("requesttty", List.of(target.requestTty == 0 ? "auto"
                        : target.requestTty == 1 ? "false" : target.requestTty == 2 ? "true" : "force"));
                expected.put("serveraliveinterval", List.of(Integer.toString(target.serverAliveInterval)));
                expected.put("serveralivecountmax", List.of(Integer.toString(target.serverAliveCountMax)));
                Map<String, List<String>> actual = reference(config, alias);
                if (actual.containsKey("proxyjump")) {
                    List<String> resolved = new ArrayList<>();
                    for (String hop : actual.get("proxyjump").get(0).split(","))
                        resolved.add(hop.equals("none") ? "none" : referenceJumpHost(config, hop));
                    actual.put("proxyjump", resolved);
                }
                for (String field : FIELDS) {
                    List<String> product = expected.get(field), openSsh = actual.get(field);
                    if (product == null && openSsh == null) continue;
                    comparisons++;
                    boolean same = product != null && openSsh != null && product.equals(openSsh);
                    if (!same) differences++;
                    System.out.println("REF alias=" + alias + " field=" + field
                            + " product=" + (product == null ? "-" : String.join(",", product))
                            + " reference=" + (openSsh == null ? "-" : String.join(",", openSsh))
                            + " " + (same ? "same" : "DIFF"));
                }
            }
        } finally {
            VaultCodec.wipe(bytes);
            for (byte[] content : included) VaultCodec.wipe(content);
        }
        System.out.println("REFERENCE_COMPARE comparisons=" + comparisons + " differences=" + differences);
        if (differences != 0) throw new AssertionError("reference differences: " + differences);
    }
}
