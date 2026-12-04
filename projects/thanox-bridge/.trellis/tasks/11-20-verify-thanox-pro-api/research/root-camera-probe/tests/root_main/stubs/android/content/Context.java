package android.content;

public class Context {
    public static boolean wrongPackage;
    private final String packageName;

    public Context(String packageName) {
        this.packageName = packageName;
    }

    public Context createPackageContext(String name, int flags) {
        return new Context(wrongPackage ? "unexpected.package" : name);
    }

    public String getPackageName() {
        return packageName;
    }
}
