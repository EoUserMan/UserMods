package com.eouser.usermods

import android.Manifest
import android.content.Intent
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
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
                    "showNotification" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                            ) {
                                result.success(false)
                            } else {
                                val args = call.arguments as? Map<*, *>
                                val title = args?.get("title")?.toString()?.take(80) ?: "UserMods"
                                val body = args?.get("body")?.toString()?.take(220) ?: "Há uma novidade no UserMods."
                                val notificationId = (args?.get("id") as? Number)?.toInt() ?: 7311)
                                val channelId = "usermods_community"
                                val manager = getSystemService(NotificationManager::class.java)
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    val channel = NotificationChannel(
                                        channelId,
                                        "Jogar comigo",
                                        NotificationManager.IMPORTANCE_DEFAULT
                                    )
                                    channel.description = "Avisos de salas e chamadas da fila EoUser-BR"
                                    manager.createNotificationChannel(channel)
                                }
                                val openIntent = Intent(this, MainActivity::class.java).apply {
                                    flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                                }
                                val pendingIntent = PendingIntent.getActivity(
                                    this,
                                    notificationId,
                                    openIntent,
                                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                                )
                                val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    Notification.Builder(this, channelId)
                                } else {
                                    @Suppress("DEPRECATION")
                                    Notification.Builder(this).setPriority(Notification.PRIORITY_DEFAULT)
                                }
                                val notification = builder
                                    .setSmallIcon(applicationInfo.icon)
                                    .setContentTitle(title)
                                    .setContentText(body)
                                    .setStyle(Notification.BigTextStyle().bigText(body))
                                    .setContentIntent(pendingIntent)
                                    .setAutoCancel(true)
                                    .build()
                                manager.notify(notificationId, notification)
                                result.success(true)
                            }
                        } catch (error: SecurityException) {
                            result.success(false)
                        } catch (error: Exception) {
                            result.error("NOTIFICATION_FAILED", error.message, null)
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
