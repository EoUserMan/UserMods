package com.eouser.usermods

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.view.InputDevice
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.eouser.usermods/among"
    private val amongUsPackage = "com.innersloth.spacemafia"
    private val notificationRequestCode = 4201
    private var pendingSharedText: String? = null
    private var pendingNotificationPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingSharedText = readSharedText(intent)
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
                    "inputDevices" -> {
                        try {
                            val devices = InputDevice.getDeviceIds()
                                .mapNotNull { InputDevice.getDevice(it) }
                                .filter { !it.isVirtual }
                            val hasKeyboard = devices.any {
                                (it.sources and InputDevice.SOURCE_KEYBOARD) == InputDevice.SOURCE_KEYBOARD
                            }
                            val hasMouse = devices.any {
                                (it.sources and InputDevice.SOURCE_MOUSE) == InputDevice.SOURCE_MOUSE
                            }
                            result.success(mapOf(
                                "hasKeyboard" to hasKeyboard,
                                "hasMouse" to hasMouse,
                                "deviceCount" to devices.size
                            ))
                        } catch (error: Exception) {
                            result.error("INPUT_DEVICE_CHECK_FAILED", error.message, null)
                        }
                    }
                    "requestNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT < 33 ||
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(true)
                        } else if (pendingNotificationPermission != null) {
                            result.error("PERMISSION_REQUEST_PENDING", "A solicitação de permissão já está aberta.", null)
                        } else {
                            pendingNotificationPermission = result
                            requestPermissions(
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                notificationRequestCode
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun readSharedText(source: Intent?): String? {
        if (source?.action != Intent.ACTION_SEND) return null
        val value = source.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
            ?: source.getStringExtra(Intent.EXTRA_TEXT)
        return value?.trim()?.takeIf { it.isNotEmpty() }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        pendingSharedText = readSharedText(intent)
    }

    @Deprecated("Deprecated in Android API 33; retained for compatibility with the permission request API.")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == notificationRequestCode) {
            val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
            pendingNotificationPermission?.success(granted)
            pendingNotificationPermission = null
        }
    }
}
