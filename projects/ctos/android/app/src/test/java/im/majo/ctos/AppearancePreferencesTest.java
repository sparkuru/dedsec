package im.majo.ctos;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.fail;

import org.junit.Test;

public final class AppearancePreferencesTest {
    @Test
    public void missingOrUnknownStoredModeFallsBackToDark() {
        assertEquals("dark", AppearancePreferences.storedOrDefault(null));
        assertEquals("dark", AppearancePreferences.storedOrDefault(""));
        assertEquals("dark", AppearancePreferences.storedOrDefault("system"));
        assertEquals("dark", AppearancePreferences.storedOrDefault("dark"));
        assertEquals("light", AppearancePreferences.storedOrDefault("light"));
    }

    @Test
    public void requestedModeAcceptsOnlyLightOrDark() {
        assertEquals("light", AppearancePreferences.requested("light"));
        assertEquals("dark", AppearancePreferences.requested("dark"));
        for (Object value : new Object[] { null, "", "system", 1, Boolean.TRUE }) {
            try {
                AppearancePreferences.requested(value);
                fail("Accepted unsupported theme mode: " + value);
            } catch (IllegalArgumentException expected) {
                // Only the two explicit modes cross the bridge.
            }
        }
    }
}
