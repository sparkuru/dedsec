package im.majo.ctos;

/** Validates the small Light/Dark preference exchanged with Flutter. */
public final class AppearancePreferences {
    public static final String LIGHT = "light";
    public static final String DARK = "dark";

    private AppearancePreferences() { }

    /** Missing or unknown stored values keep the documented Dark default. */
    public static String storedOrDefault(String value) {
        return LIGHT.equals(value) ? LIGHT : DARK;
    }

    /** Accepts only the two explicit modes; there is no system mode. */
    public static String requested(Object value) {
        if (!(value instanceof String)) {
            throw new IllegalArgumentException("Theme mode must be light or dark");
        }
        String mode = (String) value;
        if (!LIGHT.equals(mode) && !DARK.equals(mode)) {
            throw new IllegalArgumentException("Theme mode must be light or dark");
        }
        return mode;
    }
}
