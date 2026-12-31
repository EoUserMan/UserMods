package com.eouser.usermods

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.eouser.usermods/amongus"
    private val amongUsPackage = "com.innersloth.spacemafia"
    private var pendingSharedText: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingSharedText = intent?.getStringExtra(Intent.EXTRA_TEXT)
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
                            result.success(mapOf("installed" to true, "versionName" to info.versionName))
                        } catch (_: PackageManager.NameNotFoundException) {
                            result.success(mapOf("installed" to false))
                        } catch (error: Exception) {
                            result.error("PACKAGE_CHECK_FAILED", error.message, null)
                        }
                    }
                    "launch" -> {
                        try {
                            val gameIntent = packageManager.getLaunchIntentForPackage(amongUsPackage)
                            if (gameIntent == null) result.success(false) else {
                                gameIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(gameIntent)
                                result.success(true)
                            }
                        } catch (error: Exception) {
                            result.error("GAME_LAUNCH_FAILED", error.message, null)
                        }
                    }
                    "consumeSharedLink" -> {
                        val shared = pendingSharedText
                        pendingSharedText = null
                        result.success(shared)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        pendingSharedText = intent.getStringExtra(Intent.EXTRA_TEXT)
    }
}
