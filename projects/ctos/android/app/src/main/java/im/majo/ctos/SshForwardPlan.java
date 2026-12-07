package im.majo.ctos;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.List;

/** Exact evaluated forward declarations plus the exposure decision the user must see. */
final class SshForwardPlan {
    enum Exposure { LOOPBACK, WILDCARD, EXTERNAL, REMOTE }

    final int type, listenPort, connectPort;
    final String listenHost, connectHost;
    final Exposure exposure;
    final boolean serverDecided;

    SshForwardPlan(SshConfigEvaluator.Forward forward, int gatewayPorts) {
        type = forward.type;
        listenPort = forward.listenPort;
        connectPort = forward.connectPort;
        listenHost = forward.listenHost;
        connectHost = forward.connectHost;
        if (type == SshConfigEvaluator.Forward.REMOTE) {
            Exposure requested = classify(forward.listenHostSet, forward.listenHost,
                    gatewayPorts > 0, true);
            exposure = requested == Exposure.LOOPBACK ? Exposure.REMOTE : requested;
            serverDecided = true;
        } else {
            exposure = classify(forward.listenHostSet, forward.listenHost, gatewayPorts > 0, false);
            serverDecided = false;
        }
    }

    static List<SshForwardPlan> from(SshConfigEvaluator.DirectPlan plan) {
        if (plan == null || plan.forwards.isEmpty()) return List.of();
        List<SshForwardPlan> result = new ArrayList<>(plan.forwards.size());
        for (SshConfigEvaluator.Forward forward : plan.forwards)
            result.add(new SshForwardPlan(forward, plan.gatewayPorts));
        return java.util.Collections.unmodifiableList(result);
    }

    static Exposure classify(boolean hostSet, String host, boolean wildcardDefault, boolean remote) {
        if (!hostSet) return wildcardDefault ? Exposure.WILDCARD : Exposure.LOOPBACK;
        String value = host;
        if (value.startsWith("[") && value.endsWith("]")) value = value.substring(1, value.length() - 1);
        if (value.equals("*") || value.equals("0.0.0.0") || value.equals("::")) return Exposure.WILDCARD;
        if (value.equalsIgnoreCase("localhost") || value.startsWith("127.")
                || value.equals("::1")) return Exposure.LOOPBACK;
        return remote ? Exposure.REMOTE : Exposure.EXTERNAL;
    }

    boolean requiresConfirmation() {
        return exposure != Exposure.LOOPBACK;
    }

    String displayBind() {
        if (!listenHost.isEmpty()) return listenHost;
        return type == SshConfigEvaluator.Forward.REMOTE ? "localhost" : "127.0.0.1";
    }

    /** Stable digest of the exact exposure-bearing declarations for one request. */
    static String digest(List<SshForwardPlan> forwards) {
        if (forwards == null || forwards.isEmpty()) return "";
        StringBuilder text = new StringBuilder();
        for (SshForwardPlan forward : forwards) {
            text.append(forward.type).append('\u0000')
                    .append(forward.listenHost).append('\u0000')
                    .append(forward.listenPort).append('\u0000')
                    .append(forward.connectHost).append('\u0000')
                    .append(forward.connectPort).append('\u0000')
                    .append(forward.exposure.name()).append('\u0000')
                    .append(forward.serverDecided ? 1 : 0).append('\n');
        }
        try {
            byte[] hash = MessageDigest.getInstance("SHA-256")
                    .digest(text.toString().getBytes(StandardCharsets.UTF_8));
            StringBuilder hex = new StringBuilder(hash.length * 2);
            for (byte value : hash) hex.append(String.format("%02x", value));
            return hex.toString();
        } catch (java.security.NoSuchAlgorithmException failure) {
            throw new IllegalStateException("SHA-256 is unavailable", failure);
        }
    }
}
