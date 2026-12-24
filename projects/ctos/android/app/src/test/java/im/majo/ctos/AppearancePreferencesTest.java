package im.majo.ctos;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.fail;

import org.junit.Test;

public final class AppearancePreferencesTest {
    @Test
    public void missingOrUnknownStoredModeFollowsSystem() {
        assertEquals("system", AppearancePreferences.storedOrDefault(null));
        assertEquals("system", AppearancePreferences.storedOrDefault(""));
        assertEquals("system", AppearancePreferences.storedOrDefault("system"));
        assertEquals("dark", AppearancePreferences.storedOrDefault("dark"));
        assertEquals("light", AppearancePreferences.storedOrDefault("light"));
    }

    @Test
    public void requestedModeAcceptsOnlySystemLightOrDark() {
        assertEquals("light", AppearancePreferences.requested("light"));
        assertEquals("dark", AppearancePreferences.requested("dark"));
        assertEquals("system", AppearancePreferences.requested("system"));
        for (Object value : new Object[] { null, "", "auto", 1, Boolean.TRUE }) {
            try {
                AppearancePreferences.requested(value);
                fail("Accepted unsupported theme mode: " + value);
            } catch (IllegalArgumentException expected) {
                // Invalid input must never replace an existing user preference.
            }
        }
    }
}
