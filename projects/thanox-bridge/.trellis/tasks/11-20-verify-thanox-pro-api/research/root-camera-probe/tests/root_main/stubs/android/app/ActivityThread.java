package android.app;

import android.content.Context;

public final class ActivityThread {
    public static boolean failBootstrap;

    public static ActivityThread systemMain() {
        if (failBootstrap) throw new IllegalStateException("bootstrap failure");
        return new ActivityThread();
    }

    public Context getSystemContext() {
        return new Context("android");
    }
}
