package com.eouser.usermods

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.app.ActivityManager
import android.os.StatFs
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.eouser.usermods/amongus"
    private val shareChannelName = "com.eouser.usermods/share"
    private val amongUsPackage = "com.innersloth.spacemafia"
    private var pendingSharedText: String? = null
    private var shareEvents: EventChannel.EventSink? = null

    private fun readSharedText(intent: Intent?): String? {
        if (intent?.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            return intent.getStringExtra(Intent.EXTRA_TEXT)
        }
        return null
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        pendingSharedText = readSharedText(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        pendingSharedText = readSharedText(intent)
        pendingSharedText?.let { shareEvents?.success(it) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "inspect" -> {
                        try {
                            val info = if (Build.VERSION.SDK_INT >= 33) {
                                packageManager.getPackageInfo(amongUsPackage, PackageManager.PackageInfoFlags.of(0))
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.getPackageInfo(amongUsPackage, 0)
                            }
                            @Suppress("DEPRECATION")
                            val versionCode = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                            result.success(mapOf("installed" to true, "versionName" to info.versionName, "versionCode" to versionCode))
                        } catch (_: PackageManager.NameNotFoundException) {
                            result.success(mapOf("installed" to false))
                        } catch (error: Exception) {
                            result.error("PACKAGE_CHECK_FAILED", error.message, null)
                        }
                    }
                    "launch" -> {
                        try {
                            val intent: Intent? = packageManager.getLaunchIntentForPackage(amongUsPackage)
                            if (intent == null) result.success(false) else {
                                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(intent)
                                result.success(true)
                            }
                        } catch (error: Exception) {
                            result.error("GAME_LAUNCH_FAILED", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.eouser.usermods/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceStats" -> {
                        try {
                            val memory = ActivityManager.MemoryInfo()
                            (getSystemService(ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(memory)
                            val storage = StatFs(filesDir.absolutePath)
                            result.success(mapOf(
                                "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
                                "androidVersion" to "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
                                "availableRamMb" to (memory.availMem / (1024 * 1024)),
                                "totalRamMb" to (memory.totalMem / (1024 * 1024)),
                                "freeStorage" to android.text.format.Formatter.formatFileSize(this, storage.availableBytes)
                            ))
                        } catch (error: Exception) {
                            result.error("DEVICE_STATS_FAILED", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "getSharedText") {
                    result.success(pendingSharedText)
                    pendingSharedText = null
                } else result.notImplemented()
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannelName + "/events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { shareEvents = events }
                override fun onCancel(arguments: Any?) { shareEvents = null }
            })
    }
}
