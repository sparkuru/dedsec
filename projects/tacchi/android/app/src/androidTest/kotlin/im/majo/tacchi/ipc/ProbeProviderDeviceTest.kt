package im.majo.tacchi.ipc

import android.net.Uri
import android.os.Bundle
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Test

/** Manager-originated, in-process checks; cross-process Binder identity needs separate device tests. */
class ProbeProviderDeviceTest {
    @Test fun managerOriginatedValidLoadedRequestIsRejected() {
        val reply = InstrumentationRegistry.getInstrumentation().targetContext.contentResolver.call(
            Uri.parse("content://im.majo.tacchi.probe"), "loaded", null, null,
        )
        assertNotNull(reply)
        assertFalse(reply!!.getBoolean("ok"))
        assertFalse(reply.containsKey("id"))
        assertFalse(reply.containsKey("revision"))
        assertFalse(reply.containsKey("deadline"))
    }

    @Test fun managerOriginatedMalformedClaimedPackageRequestIsRejected() {
        val reply = InstrumentationRegistry.getInstrumentation().targetContext.contentResolver.call(
            Uri.parse("content://im.majo.tacchi.probe"), "begin", null,
            Bundle().apply { putString("package", "dev.tacchi.probe") },
        )
        assertNotNull(reply)
        assertFalse(reply!!.getBoolean("ok"))
        assertFalse(reply.containsKey("id"))
    }
}
