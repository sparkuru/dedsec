package im.majo.ctos;

import static org.junit.Assert.*;
import java.lang.reflect.Field;
import java.nio.charset.StandardCharsets;
import java.util.List;
import org.junit.Test;

/** A background forward may reuse only saved credentials, never a transient secret. */
public final class SshForwardSessionsTest {
    private static Object field(Object instance, String name) throws Exception {
        Field field = instance.getClass().getDeclaredField(name);
        field.setAccessible(true);
        return field.get(instance);
    }

    private static SshForwardSessions password(List<SshPasswordConnector.JumpCredential> jumps)
            throws Exception {
        return SshForwardSessions.password(null, "alias", "binding", "user", jumps);
    }

    @Test public void forwardingSessionsKeepOnlySavedCredentialMarkers() throws Exception {
        byte[] secret = "transient-secret".getBytes(StandardCharsets.UTF_8);
        SshForwardSessions sessions = password(List.of(
                SshPasswordConnector.JumpCredential.savedPassword(),
                SshPasswordConnector.JumpCredential.temporaryPassword(secret, true),
                SshPasswordConnector.JumpCredential.privateKey("key-1", null, true),
                SshPasswordConnector.JumpCredential.privateKey("key-2", null, false, true)));
        @SuppressWarnings("unchecked")
        List<SshPasswordConnector.JumpCredential> jumps =
                (List<SshPasswordConnector.JumpCredential>) field(sessions, "jumps");
        assertEquals(4, jumps.size());
        for (SshPasswordConnector.JumpCredential credential : jumps) {
            assertTrue(credential.kind == SshPasswordConnector.JumpCredential.Kind.SAVED_PASSWORD
                    || credential.kind == SshPasswordConnector.JumpCredential.Kind.PRIVATE_KEY);
            assertTrue("no forwarding credential may keep plaintext",
                    credential.password == null || credential.password.length == 0);
            assertTrue("no forwarding credential may keep a passphrase",
                    credential.passphrase == null || credential.passphrase.length == 0);
        }
        assertTrue((Boolean) field(sessions, "jumpsReusable"));
    }

    @Test public void oneTransientJumpCredentialMakesTheWholeForwardPlanUnusable() throws Exception {
        byte[] secret = "transient-secret".getBytes(StandardCharsets.UTF_8);
        assertFalse((Boolean) field(password(List.of(
                SshPasswordConnector.JumpCredential.temporaryPassword(secret, false))), "jumpsReusable"));
        assertFalse((Boolean) field(password(List.of(
                SshPasswordConnector.JumpCredential.keyboardInteractive())), "jumpsReusable"));
        assertTrue((Boolean) field(password(List.of()), "jumpsReusable"));
    }
}
