package im.majo.ctos;

/** Validates the appearance preference exchanged with Flutter. */
public final class AppearancePreferences {
    public static final String SYSTEM = "system";
    public static final String LIGHT = "light";
    public static final String DARK = "dark";

    private AppearancePreferences() { }

    public static String storedOrDefault(String value) {
        return LIGHT.equals(value) || DARK.equals(value) ? value : SYSTEM;
    }

    public static String requested(Object value) {
        if (!LIGHT.equals(value) && !DARK.equals(value) && !SYSTEM.equals(value)) {
            throw new IllegalArgumentException("Theme mode must be system, light or dark");
        }
        return (String) value;
    }
}
