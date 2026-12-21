package com.sora.simple_live

import android.Manifest
import android.app.PictureInPictureParams
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Rect
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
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

    /// 刚退出画中画（展开或关闭）时置位，避免关闭小窗后立刻又被拉起来。
    private var pipJustExited = false

    private val mainHandler = Handler(Looper.getMainLooper())
    private val audioManager: AudioManager by lazy {
        getSystemService(Context.AUDIO_SERVICE) as AudioManager
    }
    private var audioModeWatchActive = false
    private var audioModeListener: AudioManager.OnModeChangedListener? = null
    private var systemAudioSuspended = false
    private val audioModePoll = object : Runnable {
        override fun run() {
            if (!audioModeWatchActive) {
                return
            }
            evaluateAudioMode(audioManager.mode)
            mainHandler.postDelayed(this, 400)
        }
    }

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
        // Android 12 起由 setAutoEnterEnabled 交给系统处理，这里作为兜底：
        // 部分机型从多任务回到桌面时不会触发系统自动进入。
        tryEnterMiniWindow()
    }

    override fun onStop() {
        super.onStop()
        // 进多任务再回桌面时可能已经错过直接回桌面的时机，这里再试一次；
        // 系统会拒绝已停止的 Activity，失败就按普通后台处理。
        tryEnterMiniWindow()
    }

    private fun tryEnterMiniWindow() {
        if (!pipAutoEnter || pipJustExited || isFinishing || isChangingConfigurations) {
            return
        }
        if (!isPipSupported() || isInPictureInPictureModeCompat()) {
            return
        }
        if (!screenIsInteractive()) {
            // 息屏 / 锁屏时不要进入画中画。
            return
        }
        try {
            enterPictureInPictureMode(buildPipParams())
        } catch (_: IllegalStateException) {
            // Activity 已经不在前台，系统会拒绝进入画中画。
        } catch (_: IllegalArgumentException) {
            // 参数异常时保持普通后台。
        }
    }

    private fun screenIsInteractive(): Boolean {
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        return powerManager.isInteractive
    }

    override fun onResume() {
        super.onResume()
        pipJustExited = false
        // 退到后台 / 方向切换期间调用 setPictureInPictureParams 可能被系统丢弃，
        // 回到前台时用最新参数补一次，保证 sourceRectHint 与当前布局一致。
        applyPipParams()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // 展开回应用时窗口重新拿到焦点，确保不会残留“刚退出小窗”的抑制状态。
        if (hasFocus) {
            pipJustExited = false
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        if (!isInPictureInPictureMode) {
            pipJustExited = true
        }
        PlaybackService.setPipActive(isInPictureInPictureMode)
        if (isInPictureInPictureMode) {
            startAudioModeWatch()
        } else {
            stopAudioModeWatch()
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            miniWindowChannel?.invokeMethod("activeChanged", isInPictureInPictureMode)
        }
    }

    private fun startAudioModeWatch() {
        if (audioModeWatchActive) {
            return
        }
        audioModeWatchActive = true
        systemAudioSuspended = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val listener = AudioManager.OnModeChangedListener { mode ->
                evaluateAudioMode(mode)
            }
            audioModeListener = listener
            audioManager.addOnModeChangedListener(mainExecutor, listener)
        }
        evaluateAudioMode(audioManager.mode)
        mainHandler.postDelayed(audioModePoll, 400)
    }

    private fun stopAudioModeWatch() {
        if (!audioModeWatchActive) {
            return
        }
        audioModeWatchActive = false
        mainHandler.removeCallbacks(audioModePoll)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            audioModeListener?.let {
                audioManager.removeOnModeChangedListener(it)
            }
        }
        audioModeListener = null
        if (systemAudioSuspended) {
            systemAudioSuspended = false
            if (audioManager.mode == AudioManager.MODE_NORMAL) {
                sendBackgroundCommand("systemAudioEnd")
            }
        }
    }

    private fun evaluateAudioMode(mode: Int) {
        if (!audioModeWatchActive) {
            return
        }
        val blocking = mode != AudioManager.MODE_NORMAL
        if (blocking && !systemAudioSuspended) {
            systemAudioSuspended = true
            sendBackgroundCommand("systemAudioBegin")
        } else if (!blocking && systemAudioSuspended) {
            systemAudioSuspended = false
            sendBackgroundCommand("systemAudioEnd")
        }
    }

    private fun sendBackgroundCommand(command: String) {
        try {
            backgroundPlaybackChannel?.invokeMethod("command", command)
        } catch (_: Exception) {
            // Flutter 引擎已销毁时忽略模式同步。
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
        stopAudioModeWatch()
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
        } catch (_: IllegalStateException) {
            // Activity 不在前台时系统会拒绝手动进入。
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
