package com.eouser.usermods

import android.Manifest
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.net.Uri
import androidx.browser.customtabs.CustomTabsIntent
import android.os.Bundle
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.pm.PackageManager
import android.os.Build
import android.view.InputDevice
import java.io.File
import java.util.concurrent.TimeUnit
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.eouser.usermods/among"
    private val amongUsPackage = "com.innersloth.spacemafia"
    private val notificationRequestCode = 4201
    private val googleClientId = "229679017402-kjalm0imngijq5q4vhesmsvqqgm2h5t7.apps.googleusercontent.com"
    private val loginAction = "com.eouser.usermods.USE_AMONG_US_LOGIN"
    private val loginPrefs = "usermods_among_login"
    private val loginRequestedAtKey = "requested_at"
    private var pendingSharedText: String? = null
    private var pendingGameLoginCallback: String? = null
    private var pendingNotificationPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingSharedText = readSharedText(intent)
        pendingGameLoginCallback = readGameLoginCallback(intent)
        if (pendingGameLoginCallback == null && loginRequestActive() &&
            pendingSharedText?.contains("https://accounts.innersloth.com/") == true
        ) {
            pendingGameLoginCallback = pendingSharedText
            pendingSharedText = null
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "collectRuntimeLogs" -> {
                        try {
                            result.success(collectRuntimeLogs())
                        } catch (error: Exception) {
                            result.error("RUNTIME_LOG_COLLECTION_FAILED", error.message, null)
                        }
                    }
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
                    "installRegion" -> {
                        try {
                            val args = call.arguments as? Map<*, *>
                            val regionName = args?.get("name")?.toString()?.trim().orEmpty()
                            val rawServerUrl = args?.get("serverUrl")?.toString()?.trim().orEmpty()
                            val port = (args?.get("port") as? Number)?.toInt() ?: 443
                            val serverUri = Uri.parse(
                                if (rawServerUrl.startsWith("https://", ignoreCase = true)) rawServerUrl
                                else "https://$rawServerUrl"
                            )
                            if (regionName.isBlank() || regionName.length > 48 ||
                                serverUri.scheme != "https" || serverUri.host.isNullOrBlank() ||
                                serverUri.userInfo != null || serverUri.query != null ||
                                serverUri.fragment != null || port !in 1..65535
                            ) {
                                result.error(
                                    "INVALID_REGION",
                                    "Informe um nome e um endereço HTTPS válido. Para Among Us mobile, use HTTPS.",
                                    null
                                )
                            } else {
                                val regionLink = Uri.Builder()
                                    .scheme("amongus")
                                    .authority("init")
                                    .appendQueryParameter("servername", regionName)
                                    .appendQueryParameter("serverport", port.toString())
                                    .appendQueryParameter("serverip", serverUri.toString().trimEnd('/'))
                                    .appendQueryParameter("usedtls", "false")
                                    .build()
                                val gameIntent = Intent(Intent.ACTION_VIEW, regionLink).apply {
                                    setPackage(amongUsPackage)
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                if (gameIntent.resolveActivity(packageManager) == null) {
                                    result.error(
                                        "AMONG_US_REGION_LINK_UNAVAILABLE",
                                        "Esta instalação do Among Us não registrou o link de regiões.",
                                        null
                                    )
                                } else {
                                    startActivity(gameIntent)
                                    result.success(true)
                                }
                            }
                        } catch (error: Exception) {
                            result.error("REGION_INSTALL_FAILED", error.message, null)
                        }
                    }
                    "launchWithMods" -> {
                        try {
                            val args = call.arguments as? Map<*, *>
                            val selectedMods = (args?.get("selectedMods") as? List<*>)
                                ?.mapNotNull { it?.toString()?.takeIf { value -> value.isNotBlank() } }
                                ?: emptyList()
                            val importedDllPaths = (args?.get("importedDllPaths") as? List<*>)
                                ?.mapNotNull { it?.toString()?.takeIf { value -> value.isNotBlank() } }
                                ?: emptyList()
                            val runtimeIntent = Intent().setClassName(
                                this,
                                "dev.allofus.fusioncore.BootstrapActivity"
                            ).apply {
                                putExtra("target_package", amongUsPackage)
                                putStringArrayListExtra(
                                    "usermods_selected_mods",
                                    ArrayList(selectedMods)
                                )
                                putStringArrayListExtra(
                                    "usermods_imported_dll_paths",
                                    ArrayList(importedDllPaths)
                                )
                            }
                            startActivity(runtimeIntent)
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("GAME_RUNTIME_LAUNCH_FAILED", error.message, null)
                        }
                    }
                    "consumeSharedLink" -> {
                        val shared = pendingSharedText
                        pendingSharedText = null
                        result.success(shared)
                    }
                    "openGameLogin" -> {
                        try {
                            val args = call.arguments as? Map<*, *>
                            val loginHint = args?.get("loginHint")?.toString()?.trim()
                                ?.takeIf { it.isNotEmpty() }
                            result.success(openGameLogin(loginHint))
                        } catch (error: Exception) {
                            result.error("LOGIN_OPEN_FAILED", error.message, null)
                        }
                    }
                    "consumeGameLoginCallback" -> {
                        val callback = pendingGameLoginCallback
                        pendingGameLoginCallback = null
                        result.success(callback)
                    }
                    "inputDevices" -> {
                        try {
                            val devices = InputDevice.getDeviceIds()
                                .map { InputDevice.getDevice(it) }
                                .filterNotNull()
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
                                val notificationId = (args?.get("id") as? Number)?.toInt() ?: 7311
                                val channelId = "usermods_community"
                                val manager = getSystemService(NotificationManager::class.java)
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    val channel = NotificationChannel(
                                        channelId,
                                        "Jogar comigo",
                                        NotificationManager.IMPORTANCE_DEFAULT
                                    )
                                    channel.description = "Avisos de salas e chamadas da fila UserMods"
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
        val callback = readGameLoginCallback(intent)
        if (callback != null) {
            pendingGameLoginCallback = callback
            pendingSharedText = null
        } else if (loginRequestActive() &&
            pendingSharedText?.contains("https://accounts.innersloth.com/") == true
        ) {
            // Fallback for browsers that do not support the Custom Tab action button:
            // the player can share the official return page to UserMods.
            pendingGameLoginCallback = pendingSharedText
            pendingSharedText = null
        }
    }

    private fun loginRequestActive(): Boolean {
        val startedAt = getSharedPreferences(loginPrefs, MODE_PRIVATE)
            .getLong(loginRequestedAtKey, 0L)
        val elapsed = System.currentTimeMillis() - startedAt
        return startedAt > 0L && elapsed >= 0L && elapsed <= 15 * 60 * 1000L
    }

    private fun openGameLogin(loginHint: String?): Boolean {
        getSharedPreferences(loginPrefs, MODE_PRIVATE).edit()
            .putLong(loginRequestedAtKey, System.currentTimeMillis())
            .apply()

        val authUri = Uri.Builder()
            .scheme("https")
            .authority("accounts.google.com")
            .path("/o/oauth2/v2/auth")
            .appendQueryParameter("client_id", googleClientId)
            .appendQueryParameter("redirect_uri", "https://accounts.innersloth.com/google")
            .appendQueryParameter("response_type", "code")
            .appendQueryParameter("scope", "openid profile")
            .apply {
                if (!loginHint.isNullOrBlank()) {
                    appendQueryParameter("login_hint", loginHint)
                } else {
                    appendQueryParameter("prompt", "select_account")
                }
            }
            .build()

        val callbackIntent = Intent(this, MainActivity::class.java).apply {
            action = loginAction
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val useLogin = PendingIntent.getActivity(this, 7401, callbackIntent, pendingFlags)

        // Usa a API AndroidX oficial para criar o botão de ação da Custom Tab.
        // O Chrome preenche no callback a URL atual da página da Innersloth.
        val customTabs = CustomTabsIntent.Builder()
            .setToolbarColor(0xFF111111.toInt())
            .setShowTitle(true)
            // Não deixar o Chrome substituir a ação do UserMods pelo botão Compartilhar.
            .setShareState(CustomTabsIntent.SHARE_STATE_OFF)
            .setActionButton(
                createLoginActionIcon(),
                "Usar este login",
                useLogin,
                true
            )
            .addMenuItem("Usar este login", useLogin)
            .build()

        return try {
            customTabs.launchUrl(this, authUri)
            true
        } catch (_: android.content.ActivityNotFoundException) {
            getSharedPreferences(loginPrefs, MODE_PRIVATE).edit()
                .remove(loginRequestedAtKey)
                .apply()
            false
        }
    }

    /**
     * Reads BepInEx output and, when Android permits it, relevant runtime logcat
     * entries. Credentials and account identifiers are redacted before return.
     */
    private fun collectRuntimeLogs(): List<String> {
        val collected = mutableListOf<String>()
        val candidates = mutableListOf<File>()
        getExternalFilesDir("FusionCore")?.let { root ->
            candidates.add(File(root, amongUsPackage + "/BepInEx/LogOutput.log"))
        }
        candidates.add(File(filesDir, "FusionCore/" + amongUsPackage + "/BepInEx/LogOutput.log"))

        for (file in candidates.distinct()) {
            if (!file.isFile) continue
            try {
                file.useLines { lines ->
                    lines.toList().takeLast(300).forEach { line ->
                        if (line.isNotBlank()) collected.add("[BepInEx] " + redactRuntimeLog(line))
                    }
                }
            } catch (error: Exception) {
                collected.add("[BepInEx] Não foi possível ler LogOutput.log (" +
                    error.javaClass.simpleName + ").")
            }
        }

        try {
            val process = ProcessBuilder(
                "/system/bin/logcat", "-d", "-v", "time", "-t", "800"
            ).redirectErrorStream(true).start()
            val output = process.inputStream.bufferedReader().use { it.readLines() }
            process.waitFor(3, TimeUnit.SECONDS)
            val relevant = Regex(
                "(?i)(FusionCore|BepInEx|Il2Cpp|Unity|Google.?Play|PlayGames|Innersloth|age[ _-]?data|\\bage\\b|account)"
            )
            output.filter { relevant.containsMatchIn(it) }.takeLast(300).forEach { line ->
                collected.add("[Android] " + redactRuntimeLog(line))
            }
        } catch (error: Exception) {
            collected.add("[Android] Logcat indisponível: " + error.javaClass.simpleName)
        }

        return collected.distinct().takeLast(400)
    }

    private fun redactRuntimeLog(value: String): String {
        var safe = value
        safe = Regex("(?i)(id_token|access_token|refresh_token|authorization|bearer)(\\s*[:=]\\s*)[^\\s,]+")
            .replace(safe) { match ->
                match.groupValues[1] + match.groupValues[2] + "[redigido]"
            }
        safe = Regex("(?i)(date[_ ]?of[_ ]?birth|birthdate|dob)(\\s*[:=]\\s*)[^,; ]+")
            .replace(safe) { match ->
                match.groupValues[1] + match.groupValues[2] + "[redigido]"
            }
        safe = safe.replace(
            Regex("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"),
            "[e-mail]"
        )
        safe = safe.replace(
            Regex("\\beyJ[A-Za-z0-9_-]{15,}\\.[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\b"),
            "[token JWT redigido]"
        )
        return safe.take(1000)
    }

    private fun createLoginActionIcon(): Bitmap {
        val size = (24 * resources.displayMetrics.density).toInt().coerceAtLeast(24)
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = android.graphics.Color.WHITE
            style = Paint.Style.STROKE
            strokeWidth = size * 0.09f
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        val path = Path().apply {
            moveTo(size * 0.20f, size * 0.52f)
            lineTo(size * 0.42f, size * 0.73f)
            lineTo(size * 0.82f, size * 0.28f)
        }
        canvas.drawPath(path, paint)
        return bitmap
    }

    private fun readGameLoginCallback(source: Intent?): String? {
        if (source?.action != loginAction) return null
        // Custom Tabs anexa a URL da página atual em Intent.data ao
        // disparar o PendingIntent do botão de ação.
        val value = source.dataString?.trim()?.takeIf { it.isNotEmpty() }
            ?: source.getStringExtra(Intent.EXTRA_TEXT)?.trim()?.takeIf { it.isNotEmpty() }
            ?: return null
        if (!loginRequestActive()) return null
        val uri = Uri.parse(value)
        val mergeError = uri.path == "/merge-error"
        val queryHasToken = listOf("token", "id_token", "google_id_token")
            .any { !uri.getQueryParameter(it).isNullOrBlank() }
        val fragmentParams = Uri.parse("https://callback.invalid/?${uri.fragment}")
        val fragmentHasToken = listOf("token", "id_token", "google_id_token")
            .any { !fragmentParams.getQueryParameter(it).isNullOrBlank() }
        if (uri.scheme != "https" ||
            uri.host?.lowercase() != "accounts.innersloth.com" ||
            (!mergeError && !queryHasToken && !fragmentHasToken)
        ) {
            return null
        }
        getSharedPreferences(loginPrefs, MODE_PRIVATE).edit()
            .remove(loginRequestedAtKey)
            .apply()
        return value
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
