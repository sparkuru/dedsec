package im.majo.ctos;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.app.Instrumentation;
import android.content.Intent;
import android.os.Bundle;
import android.view.KeyEvent;
import androidx.test.platform.app.InstrumentationRegistry;
import org.junit.Test;

/**
 * Drives the real ctOS UI against the synthetic SSH fixture on the board.
 * The vault and SSH passwords come from instrumentation arguments and are
 * never stored in the source tree.
 */
public final class SshDeviceUiTest {
    private final Instrumentation instrumentation = InstrumentationRegistry.getInstrumentation();

    private void submit() {
        // The instrumentation's shell-identity UiAutomation may inject events even
        // though the test package itself has no INJECT_EVENTS permission.
        android.app.UiAutomation automation = instrumentation.getUiAutomation();
        automation.injectInputEvent(new KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_ENTER), true);
        automation.injectInputEvent(new KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_ENTER), true);
    }

    private void unlock(UiDriver driver, String vaultPassword) throws Exception {
        if (driver.await("解锁 ctOS 秘密库", 2_000) == null) return;
        assertTrue("vault password field", driver.typeInto("android.widget.EditText", vaultPassword, 10_000));
        if (!driver.imeEnter("android.widget.EditText")) submit();
    }

    @Test public void opensTheFixtureHostAndRunsAMarkerCommand() throws Exception {
        Bundle arguments = InstrumentationRegistry.getArguments();
        String vaultPassword = arguments.getString("vaultPassword");
        String sshPassword = arguments.getString("sshPassword");
        assertNotNull("vaultPassword argument", vaultPassword);
        assertNotNull("sshPassword argument", sshPassword);
        // A Flutter surface repaints continuously, so waiting for an idle main
        // thread would time out. Start the activity and wait on the node tree.
        instrumentation.getTargetContext().startActivity(new Intent(
                instrumentation.getTargetContext(), MainActivity.class)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        Thread.sleep(2_000);
        UiDriver driver = new UiDriver();
        {
            assertTrue("terminal tab", driver.click("终端", 20_000));
            unlock(driver, vaultPassword);
            if (driver.await("执行命令", 3_000) == null) {
                assertTrue("ssh card", driver.click("连接远端主机", 20_000));
                unlock(driver, vaultPassword);
                if (driver.await("重新读取连接信息", 2_000) != null) {
                    driver.click("重新读取连接信息", 5_000);
                    unlock(driver, vaultPassword);
                }
                if (!driver.clickExact("选择配置主机", 15_000)
                        && !driver.clickExact("更换配置主机", 15_000)) {
                    assertTrue("host picker; screen was: " + driver.text(), false);
                }
                if (!driver.click("ctosdev@192.168.9.5:22225", 20_000)) {
                    assertTrue("fixture host row; screen was: " + driver.text(), false);
                }
                driver.hideIme();
            assertTrue("connect", driver.tapExact("连接", 20_000));
                long deadline = android.os.SystemClock.elapsedRealtime() + 120_000;
                java.util.LinkedHashSet<String> observed = new java.util.LinkedHashSet<>();
                while (android.os.SystemClock.elapsedRealtime() < deadline) {
                    String currentScreen = driver.text();
                    if (observed.size() < 6 && !observed.contains(currentScreen))
                        observed.add(currentScreen.length() > 600
                                ? currentScreen.substring(0, 600) : currentScreen);
                    if (driver.await("Password", 2_000) != null) {
                        assertTrue("ssh password field",
                                driver.typeInto("android.widget.EditText", sshPassword, 10_000));
                        if (!driver.imeEnter("android.widget.EditText")) submit();
                    } else if (driver.await("确认使用已保存的密码", 1_000) != null) {
                        driver.clickExact("使用已保存的密码", 5_000);
                    } else if (driver.await("继续", 2_000) != null) {
                        driver.tapExact("继续", 5_000);
                    } else if (driver.await("信任新指纹并继续", 2_000) != null) {
                        String screen = driver.text();
                        assertFalse("only the synthetic fixture host may be trusted: " + screen,
                                screen.contains("majoim") || screen.contains("pve-") || screen.contains("zhao_"));
                        driver.tapExact("信任新指纹并继续", 5_000);
                    } else if (driver.await("执行命令", 1_000) != null) {
                        break;
                    } else if (driver.await("服务器问题已过期", 1_000) != null) {
                        break;
                    }
                    Thread.sleep(300);
                }
                assertNotNull("terminal input; screens were: " + observed,
                        driver.await("执行命令", 5_000));
            }
            if (driver.await("执行命令", 60_000) == null) {
                assertNotNull("terminal input; screen was: " + driver.text(), null);
            }
            assertTrue("marker command typed",
                    driver.typeInto("android.widget.EditText", "id>/tmp/ctos-instrumentation-marker", 10_000));
            assertTrue("marker command run", driver.click("执行命令", 10_000));
        }
    }
}
