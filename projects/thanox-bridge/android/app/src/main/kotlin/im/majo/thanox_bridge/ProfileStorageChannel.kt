package im.majo.thanox_bridge

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** Accessed only from the serial storage executor. */
internal class ProfilePersistenceState {
    var uncertain = false
        private set

    fun commit(write: () -> Boolean) {
        uncertain = true
        check(write())
        uncertain = false
    }
}

/** App-private profile persistence; the JSON is validated by the Flutter model. */
internal class ProfileStorageChannel(context: Context, messenger: BinaryMessenger) {
    private val preferences = context.getSharedPreferences("permission_profiles", Context.MODE_PRIVATE)
    private val channel = MethodChannel(messenger, "im.majo.thanox_bridge/profiles")
    private val closed = AtomicBoolean(false)

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "load" && call.method != "save") {
                result.notImplemented()
            } else {
                val data = call.argument<String>("data")
                if (call.method == "save" && (data == null || data.toByteArray(Charsets.UTF_8).size > MAX_BYTES)) {
                    result.error("profile_invalid", "配置数据无效或过大", null)
                } else {
                    executor.execute {
                        try {
                            val value = if (call.method == "load") {
                                val document = preferences.getString("document", null)?.also {
                                    require(it.toByteArray(Charsets.UTF_8).size <= MAX_BYTES)
                                }
                                mapOf("document" to document, "durabilityUncertain" to persistence.uncertain)
                            } else {
                                persistence.commit { preferences.edit().putString("document", data).commit() }
                                null
                            }
                            main.post { if (!closed.get()) result.success(value) }
                        } catch (_: Exception) {
                            main.post { if (!closed.get()) result.error("profile_storage", "无法读取或保存配置", null) }
                        }
                    }
                }
            }
        }
    }

    fun close() {
        closed.set(true)
        channel.setMethodCallHandler(null)
    }

    private companion object {
        const val MAX_BYTES = 262144
        val executor = Executors.newSingleThreadExecutor()
        val main = Handler(Looper.getMainLooper())
        val persistence = ProfilePersistenceState()
    }
}
