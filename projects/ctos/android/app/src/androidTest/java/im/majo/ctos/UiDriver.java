package im.majo.ctos;

import android.app.UiAutomation;
import android.os.Bundle;
import android.os.SystemClock;
import android.view.accessibility.AccessibilityNodeInfo;
import androidx.test.platform.app.InstrumentationRegistry;

/**
 * Minimal in-process accessibility driver for the Flutter UI. It uses the
 * instrumentation's own UiAutomation, so no extra test dependency is needed.
 */
final class UiDriver {
    private final UiAutomation automation;

    UiDriver() {
        automation = InstrumentationRegistry.getInstrumentation().getUiAutomation();
    }

    private AccessibilityNodeInfo root() {
        return automation.getRootInActiveWindow();
    }

    private static AccessibilityNodeInfo find(AccessibilityNodeInfo node, String marker) {
        if (node == null) return null;
        CharSequence description = node.getContentDescription();
        CharSequence text = node.getText();
        if (description != null && description.toString().contains(marker)
                || text != null && text.toString().contains(marker)) return node;
        for (int index = 0; index < node.getChildCount(); index++) {
            AccessibilityNodeInfo found = find(node.getChild(index), marker);
            if (found != null) return found;
        }
        return null;
    }

    private static AccessibilityNodeInfo findExact(AccessibilityNodeInfo node, String marker) {
        if (node == null) return null;
        CharSequence description = node.getContentDescription();
        CharSequence text = node.getText();
        if (description != null && description.toString().equals(marker)
                || text != null && text.toString().equals(marker)) return node;
        for (int index = 0; index < node.getChildCount(); index++) {
            AccessibilityNodeInfo found = findExact(node.getChild(index), marker);
            if (found != null) return found;
        }
        return null;
    }

    private static AccessibilityNodeInfo findClass(AccessibilityNodeInfo node, String className) {
        if (node == null) return null;
        if (className.equals(node.getClassName())) return node;
        for (int index = 0; index < node.getChildCount(); index++) {
            AccessibilityNodeInfo found = findClass(node.getChild(index), className);
            if (found != null) return found;
        }
        return null;
    }

    AccessibilityNodeInfo await(String marker, long timeoutMillis) throws InterruptedException {
        long deadline = SystemClock.elapsedRealtime() + timeoutMillis;
        while (SystemClock.elapsedRealtime() < deadline) {
            AccessibilityNodeInfo node = find(root(), marker);
            if (node != null) return node;
            Thread.sleep(200);
        }
        return null;
    }

    boolean click(String marker, long timeoutMillis) throws InterruptedException {
        AccessibilityNodeInfo node = await(marker, timeoutMillis);
        if (node == null) return false;
        AccessibilityNodeInfo clickable = node;
        while (clickable != null && !clickable.isClickable()) clickable = clickable.getParent();
        return (clickable == null ? node : clickable).performAction(AccessibilityNodeInfo.ACTION_CLICK);
    }

    boolean clickExact(String marker, long timeoutMillis) throws InterruptedException {
        long deadline = SystemClock.elapsedRealtime() + timeoutMillis;
        while (SystemClock.elapsedRealtime() < deadline) {
            AccessibilityNodeInfo node = findExact(root(), marker);
            if (node != null) {
                AccessibilityNodeInfo clickable = node;
                while (clickable != null && !clickable.isClickable()) clickable = clickable.getParent();
                return (clickable == null ? node : clickable)
                        .performAction(AccessibilityNodeInfo.ACTION_CLICK);
            }
            Thread.sleep(200);
        }
        return false;
    }

    boolean typeInto(String className, String value, long timeoutMillis) throws InterruptedException {
        long deadline = SystemClock.elapsedRealtime() + timeoutMillis;
        while (SystemClock.elapsedRealtime() < deadline) {
            AccessibilityNodeInfo node = findClass(root(), className);
            if (node != null) {
                Bundle arguments = new Bundle();
                arguments.putCharSequence(
                        AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, value);
                return node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, arguments);
            }
            Thread.sleep(200);
        }
        return false;
    }

    /** Focus the field and submit it through the IME action when the platform supports it. */
    boolean imeEnter(String className) {
        AccessibilityNodeInfo node = findClass(root(), className);
        if (node == null) return false;
        node.performAction(AccessibilityNodeInfo.ACTION_FOCUS);
        return android.os.Build.VERSION.SDK_INT >= 30
                && node.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.getId());
    }

    /** Closes the IME when it is covering the page. */
    boolean hideIme() {
        for (android.view.accessibility.AccessibilityWindowInfo window : automation.getWindows()) {
            if (window.getType() == android.view.accessibility.AccessibilityWindowInfo.TYPE_INPUT_METHOD) {
                automation.performGlobalAction(
                        android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_BACK);
                return true;
            }
        }
        return false;
    }

    /** Real touch injection at the node's center, for widgets that ignore ACTION_CLICK. */
    boolean tapExact(String marker, long timeoutMillis) throws InterruptedException {
        long deadline = SystemClock.elapsedRealtime() + timeoutMillis;
        while (SystemClock.elapsedRealtime() < deadline) {
            AccessibilityNodeInfo node = findExact(root(), marker);
            if (node != null) {
                android.graphics.Rect bounds = new android.graphics.Rect();
                node.getBoundsInScreen(bounds);
                if (bounds.width() > 0 && bounds.height() > 0) {
                    try (android.os.ParcelFileDescriptor result = automation.executeShellCommand(
                            "input tap " + bounds.centerX() + " " + bounds.centerY())) {
                        return result != null;
                    } catch (java.io.IOException failure) { return false; }
                }
            }
            Thread.sleep(200);
        }
        return false;
    }

    String text() {
        StringBuilder result = new StringBuilder();
        collect(root(), result);
        return result.toString();
    }

    private static void collect(AccessibilityNodeInfo node, StringBuilder result) {
        if (node == null) return;
        if (node.getText() != null) result.append(node.getText()).append('\n');
        if (node.getContentDescription() != null) result.append(node.getContentDescription()).append('\n');
        for (int index = 0; index < node.getChildCount(); index++) collect(node.getChild(index), result);
    }
}
