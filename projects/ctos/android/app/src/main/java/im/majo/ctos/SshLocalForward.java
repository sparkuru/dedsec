package im.majo.ctos;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

/** Strict first-step LocalForward extraction from one already-authorized CONFIG body. */
final class SshLocalForward {
    static final int MAX_FORWARDS = 32;
    final String bindAddress;
    final int bindPort;
    final String host;
    final int hostPort;

    SshLocalForward(String bindAddress, int bindPort, String host, int hostPort) {
        this.bindAddress = bindAddress;
        this.bindPort = bindPort;
        this.host = host;
        this.hostPort = hostPort;
    }

    static List<SshLocalForward> parse(byte[] config) throws VaultException {
        if (config == null || config.length == 0 || config.length > VaultManifest.MAX_FILE_BYTES)
            throw VaultException.invalid();
        String text = new String(config, StandardCharsets.UTF_8);
        List<SshLocalForward> result = new ArrayList<>();
        for (String raw : text.split("\n", -1)) {
            String line = raw.trim();
            if (line.isEmpty() || line.startsWith("#")) continue;
            int whitespace = firstWhitespace(line);
            String keyword = whitespace < 0 ? line : line.substring(0, whitespace);
            if (!"LocalForward".equalsIgnoreCase(keyword)) continue;
            if (whitespace < 0) throw invalid();
            String rest = line.substring(whitespace).trim();
            if (rest.isEmpty() || rest.indexOf('\0') >= 0 || rest.indexOf('"') >= 0
                    || rest.indexOf('\'') >= 0 || rest.indexOf('%') >= 0 || rest.indexOf('$') >= 0)
                throw invalid();
            String[] fields = rest.split("\\s+");
            if (fields.length != 2) throw invalid();
            String bind = fields[0], destination = fields[1];
            int colon = bind.lastIndexOf(':');
            String bindAddress;
            int bindPort;
            if (colon < 0) {
                bindAddress = "127.0.0.1";
                bindPort = port(bind);
            } else {
                if (bind.indexOf(':') != colon) throw invalid();
                bindAddress = bind.substring(0, colon);
                if (bindAddress.isEmpty() || bindAddress.length() > 512) throw invalid();
                bindPort = port(bind.substring(colon + 1));
            }
            int separator = destination.lastIndexOf(':');
            if (separator < 1 || separator == destination.length() - 1
                    || destination.indexOf(':') != separator) throw invalid();
            String host = destination.substring(0, separator);
            strictHost(host);
            result.add(new SshLocalForward(bindAddress, bindPort, host, port(destination.substring(separator + 1))));
            if (result.size() > MAX_FORWARDS) throw invalid();
        }
        return result;
    }

    private static int firstWhitespace(String value) {
        for (int index = 0; index < value.length(); index++) {
            char c = value.charAt(index);
            if (c == ' ' || c == '\t') return index;
        }
        return -1;
    }

    private static int port(String value) throws VaultException {
        if (value.isEmpty() || value.length() > 5) throw invalid();
        for (int index = 0; index < value.length(); index++) {
            char c = value.charAt(index);
            if (c < '0' || c > '9') throw invalid();
        }
        int result = Integer.parseInt(value);
        if (result < 1 || result > 65535) throw invalid();
        return result;
    }

    private static void strictHost(String host) throws VaultException {
        if (host.isEmpty() || host.length() > 512 || host.charAt(0) == '-' || host.charAt(host.length() - 1) == '.')
            throw invalid();
        for (int index = 0; index < host.length(); index++) {
            char c = host.charAt(index);
            if (c <= 0x20 || c == 0x7f || c == '/' || c == '\\' || c == '@' || c == '=')
                throw invalid();
        }
    }

    private static VaultException invalid() {
        return new VaultException("SSH_FORWARD_INVALID", "The SSH forwarding configuration is invalid");
    }
}
