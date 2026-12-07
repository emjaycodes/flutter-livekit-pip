package com.example.pip_demo

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.util.Rational
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pipArmed = false
    private var pipSuppressed = false
    private var frameworkHandlesBack = false
    private var pipBackCallback: OnBackInvokedCallback? = null
    private var pipEvents: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, PIP_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "enable" -> { setPipArmed(true); result.success(null) }
                "disable" -> { setPipArmed(false); result.success(null) }
                else -> result.success(null)
            }
        }

        EventChannel(messenger, "$PIP_CHANNEL/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    pipEvents = events
                }
                override fun onCancel(arguments: Any?) {
                    pipEvents = null
                }
            },
        )
    }

    private fun setPipArmed(armed: Boolean) {
        pipArmed = armed
        applyPipParams()
    }

    private fun pipParams(): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder().setAspectRatio(Rational(9, 16))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(pipArmed && !pipSuppressed)
                .setSeamlessResizeEnabled(false)
        }
        return builder.build()
    }

    private fun applyPipParams() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            setPictureInPictureParams(pipParams())
        }
        updatePipBackCallback()
    }

    override fun onPictureInPictureModeChanged(isInPip: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPip, newConfig)
        pipEvents?.success(isInPip)
    }

    companion object {
        private const val PIP_CHANNEL = "com.example.app/call_pip"
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (!pipArmed || pipSuppressed) return
        if (Build.VERSION.SDK_INT in Build.VERSION_CODES.O until Build.VERSION_CODES.S) {
            runCatching { enterPictureInPictureMode(pipParams()) }
        }
    }

    override fun popSystemNavigator(): Boolean {
        if (!pipArmed || pipSuppressed || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return super.popSystemNavigator()
        }
        return runCatching { enterPictureInPictureMode(pipParams()) }.getOrDefault(false)
    }

    override fun setFrameworkHandlesBack(frameworkHandlesBack: Boolean) {
        super.setFrameworkHandlesBack(frameworkHandlesBack)
        this.frameworkHandlesBack = frameworkHandlesBack
        updatePipBackCallback()
    }

    private fun updatePipBackCallback() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val wanted = pipArmed && !pipSuppressed && !frameworkHandlesBack
        val current = pipBackCallback
        if (wanted && current == null) {
            val callback = OnBackInvokedCallback {
                runCatching { enterPictureInPictureMode(pipParams()) }
            }
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                OnBackInvokedDispatcher.PRIORITY_DEFAULT, callback,
            )
            pipBackCallback = callback
        } else if (!wanted && current != null) {
            onBackInvokedDispatcher.unregisterOnBackInvokedCallback(current)
            pipBackCallback = null
        }
    }

    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        if (pipArmed && !pipSuppressed) {
            pipSuppressed = true
            applyPipParams()
        }
        super.startActivityForResult(intent, requestCode, options)
    }

    override fun onResume() {
        super.onResume()
        if (pipSuppressed) {
            pipSuppressed = false
            applyPipParams()
        }
    }
}
