package com.sora.simple_live

import android.Manifest
import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        @Volatile
        var backgroundPlaybackChannel: MethodChannel? = null

        @Volatile
        var miniWindowChannel: MethodChannel? = null

        private const val NOTIFICATION_PERMISSION_REQUEST = 1001
    }

    private var pendingNotificationPermissionResult: MethodChannel.Result? = null

    private var pipAutoEnter = false
    private var pipAspectRatio: Rational = Rational(16, 9)
    private var pipSourceRect: Rect? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "simple_live/display",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "sensorLandscape" -> {
                    requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                    result.success(null)
                }
                "sensorPortrait" -> {
                    requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT
                    result.success(null)
                }
                "fullUser" -> {
                    requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_USER
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        val playbackChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "simple_live/background_playback",
        )
        playbackChannel.setMethodCallHandler { call, result ->
            val args = call.arguments as? Map<*, *>
            val title = args?.get("title") as? String ?: ""
            val subtitle = args?.get("subtitle") as? String ?: ""
            val isPlaying = args?.get("isPlaying") as? Boolean ?: false
            when (call.method) {
                "start" -> {
                    PlaybackService.start(this, title, subtitle, isPlaying)
                    result.success(null)
                }
                "update" -> {
                    PlaybackService.update(this, title, subtitle, isPlaying)
                    result.success(null)
                }
                "stop" -> {
                    stopService(Intent(this, PlaybackService::class.java))
                    result.success(null)
                }
                "requestNotificationPermission" -> {
                    requestNotificationPermission(result)
                }
                "isNotificationPermissionGranted" -> {
                    result.success(hasNotificationPermission())
                }
                "openNotificationSettings" -> {
                    openNotificationSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        backgroundPlaybackChannel = playbackChannel

        val miniChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "simple_live/mini_window",
        )
        miniChannel.setMethodCallHandler { call, result ->
            val args = call.arguments as? Map<*, *>
            when (call.method) {
                "isSupported" -> result.success(isPipSupported())
                "setAutoEnter" -> {
                    pipAutoEnter = (args?.get("enabled") as? Boolean ?: false) &&
                        isPipSupported()
                    parseAspectRatio(args)?.let { pipAspectRatio = it }
                    pipSourceRect = parseSourceRect(args)
                    applyPipParams()
                    result.success(null)
                }
                "enter" -> {
                    parseAspectRatio(args)?.let { pipAspectRatio = it }
                    pipSourceRect = parseSourceRect(args)
                    result.success(enterMiniWindow())
                }
                else -> result.notImplemented()
            }
        }
        miniWindowChannel = miniChannel
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Android 12 起由 setAutoEnterEnabled 交给系统处理，低版本在离开时手动进入。
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S && pipAutoEnter) {
            enterMiniWindow()
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            miniWindowChannel?.invokeMethod("activeChanged", isInPictureInPictureMode)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotificationPermissionResult?.success(granted)
            pendingNotificationPermissionResult = null
        }
    }

    override fun onDestroy() {
        if (backgroundPlaybackChannel != null) {
            stopService(Intent(this, PlaybackService::class.java))
            backgroundPlaybackChannel = null
        }
        miniWindowChannel = null
        super.onDestroy()
    }

    private fun isPipSupported(): Boolean {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
    }

    private fun isInPictureInPictureModeCompat(): Boolean {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
            isInPictureInPictureMode
    }

    private fun buildPipParams(): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(pipAspectRatio)
        pipSourceRect?.let { builder.setSourceRectHint(it) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(pipAutoEnter)
            builder.setSeamlessResizeEnabled(true)
        }
        return builder.build()
    }

    private fun applyPipParams() {
        if (!isPipSupported()) {
            return
        }
        try {
            setPictureInPictureParams(buildPipParams())
        } catch (_: IllegalArgumentException) {
            // 极端比例或空矩形时忽略参数更新，避免把 Activity 拖进画中画失败。
        }
    }

    private fun enterMiniWindow(): Boolean {
        if (!isPipSupported() || isInPictureInPictureModeCompat()) {
            return false
        }
        return try {
            enterPictureInPictureMode(buildPipParams())
        } catch (_: IllegalArgumentException) {
            false
        }
    }

    private fun parseAspectRatio(args: Map<*, *>?): Rational? {
        val x = (args?.get("aspectRatioX") as? Number)?.toInt() ?: return null
        val y = (args?.get("aspectRatioY") as? Number)?.toInt() ?: return null
        if (x <= 0 || y <= 0) {
            return null
        }
        return Rational(x, y)
    }

    private fun parseSourceRect(args: Map<*, *>?): Rect? {
        val rect = args?.get("sourceRect") as? Map<*, *> ?: return null
        val left = (rect["left"] as? Number)?.toInt() ?: return null
        val top = (rect["top"] as? Number)?.toInt() ?: return null
        val right = (rect["right"] as? Number)?.toInt() ?: return null
        val bottom = (rect["bottom"] as? Number)?.toInt() ?: return null
        if (right <= left || bottom <= top) {
            return null
        }
        return Rect(left, top, right, bottom)
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            hasNotificationPermission()
        ) {
            result.success(true)
            return
        }
        pendingNotificationPermissionResult?.success(false)
        pendingNotificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST,
        )
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return true
        }
        return checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun openNotificationSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            }
        } else {
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName"),
            )
        }
        startActivity(intent)
    }
}
