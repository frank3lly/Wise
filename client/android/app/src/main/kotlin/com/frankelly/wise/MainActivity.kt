package com.frankelly.wise

import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var readerKeysChannel: MethodChannel? = null
    private var readerActive = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        readerKeysChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wise/reader_keys")
                .also { channel ->
                    channel.setMethodCallHandler { call, result ->
                        if (call.method == "setReaderActive") {
                            readerActive = call.arguments as? Boolean ?: false
                            if (readerActive) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                            result.success(null)
                        } else {
                            result.notImplemented()
                        }
                    }
                }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val keyCode = event.keyCode
        val isVolumeKey =
            keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN
        if (readerActive && isVolumeKey) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                val direction = if (keyCode == KeyEvent.KEYCODE_VOLUME_UP) "up" else "down"
                readerKeysChannel?.invokeMethod("onVolumeKey", direction)
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }
}
