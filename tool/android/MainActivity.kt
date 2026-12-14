package com.eouser.usermods

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.util.Base64
import android.util.Log
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import java.io.File
import java.util.concurrent.TimeUnit
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.eouser.usermods/amongus"
    private val shareChannelName = "com.eouser.usermods/share"
    private val logsChannelName = "com.eouser.usermods/logs"
    private val starlightChannelName = "com.eouser.usermods/starlight"
    private val starlightFile by lazy { File(noBackupFilesDir, "starlight-google-login.bin") }
    private val starlightKeyAlias = "usermods.starlight.google.v1"
    private val googleClientId = "229679017402-kjalm0imngijq5q4vhesmsvqqgm2h5t7.apps.googleusercontent.com"
    private val loginRequestPrefs = "usermods_login_pedido"
    private val loginRequestKey = "em"
    private val loginRequestWindowMs = 15 * 60 * 1000L

    private fun starlightKey(): SecretKey {
        val store = java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(starlightKeyAlias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(KeyGenParameterSpec.Builder(starlightKeyAlias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setRandomizedEncryptionRequired(true).build())
        return generator.generateKey()
    }

    private fun googleTokenClaims(token: String): org.json.JSONObject {
        val parts = token.split(".")
        require(parts.size == 3) { "Token JWT inválido." }
        val payload = Base64.decode(parts[1], Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
        return org.json.JSONObject(String(payload, Charsets.UTF_8))
    }

    private fun validateGoogleToken(token: String, expectedExpiry: Long? = null): Long {
        val claims = googleTokenClaims(token)
        val issuer = claims.optString("iss", "")
        require(issuer == "accounts.google.com" || issuer == "https://accounts.google.com") {
            "O token não foi emitido pelo Google."
        }
        val audience = claims.opt("aud")
        val validAudience = when (audience) {
            is String -> audience == googleClientId
            is org.json.JSONArray -> (0 until audience.length()).any { audience.optString(it) == googleClientId }
            else -> false
        }
        require(validAudience) {
            "O token é de outro cliente Google; o Among Us exige o cliente oficial do jogo."
        }
        val expiry = claims.optLong("exp", 0L)
        require(expiry > System.currentTimeMillis() / 1000L + 120L) {
            "O token Google expirou ou está perto de expirar. Entre novamente."
        }
        if (expectedExpiry != null) {
            require(kotlin.math.abs(expiry - expectedExpiry) <= 5L) {
                "A expiração informada não corresponde ao token Google."
            }
        }
        return expiry
    }

    // Open Innersloth's own account-management page in a Custom Tab.
    // The toolbar check action returns the current Innersloth page URL through its PendingIntent,
    // so the user can finish the merge without opening Android's share sheet.
    private fun openInnerslothAccountManagement() {
        getSharedPreferences(loginRequestPrefs, MODE_PRIVATE).edit()
            .putLong(loginRequestKey, System.currentTimeMillis()).apply()
        // Start the official Google OAuth step with Innersloth as the redirect target.
        val googleClientId = "229679017402-kjalm0imngijq5q4vhesmsvqqgm2h5t7.apps.googleusercontent.com"
        val loginUrl = "https://accounts.google.com/o/oauth2/v2/auth" +
            "?client_id=" + Uri.encode(googleClientId) +
            "&redirect_uri=" + Uri.encode("https://accounts.innersloth.com/google") +
            "&response_type=code" +
            "&scope=" + Uri.encode("openid profile") +
            "&prompt=select_account"
        val url = Uri.parse(loginUrl)
        val callback = Intent(this, MainActivity::class.java)
            .setAction("com.eouser.usermods.ACTION_INNERSLOTH_LOGIN")
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val pendingFlags = android.app.PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) android.app.PendingIntent.FLAG_MUTABLE else 0
        // The browser fills the callback Intent data with the current Innersloth page URL.
        val pending = android.app.PendingIntent.getActivity(this, 7, callback, pendingFlags)
        val iconSize = (24 * resources.displayMetrics.density).toInt().coerceAtLeast(1)
        val icon = android.graphics.Bitmap.createBitmap(iconSize, iconSize, android.graphics.Bitmap.Config.ARGB_8888)
        val canvas = android.graphics.Canvas(icon)
        val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
            color = android.graphics.Color.WHITE
            style = android.graphics.Paint.Style.STROKE
            strokeWidth = 5.5f
            strokeCap = android.graphics.Paint.Cap.ROUND
            strokeJoin = android.graphics.Paint.Join.ROUND
        }
        val scale = iconSize / 48f
        canvas.save()
        canvas.scale(scale, scale)
        val check = android.graphics.Path().apply {
            moveTo(8f, 25f)
            lineTo(19f, 36f)
            lineTo(41f, 11f)
        }
        canvas.drawPath(check, paint)
        canvas.restore()
        val action = android.os.Bundle().apply {
            putParcelable("android.support.customtabs.customaction.ICON", icon)
            putString("android.support.customtabs.customaction.DESCRIPTION", "Entrar na conta")
            putParcelable("android.support.customtabs.customaction.PENDING_INTENT", pending)
        }
        val menuItem = android.os.Bundle().apply {
            putString("android.support.customtabs.customaction.MENU_ITEM_TITLE", "Entrar na conta")
            putParcelable("android.support.customtabs.customaction.PENDING_INTENT", pending)
        }
        val menuItems = arrayListOf(menuItem)
        val session = android.os.Bundle().apply {
            putBinder("android.support.customtabs.extra.SESSION", null)
        }
        val intent = Intent(Intent.ACTION_VIEW, url).addCategory(Intent.CATEGORY_BROWSABLE).apply {
            // Configure the Custom Tabs toolbar action and return callback.
            putExtras(session)
            putExtra("android.support.customtabs.extra.TITLE_VISIBILITY", 1)
            putExtra("android.support.customtabs.extra.TOOLBAR_COLOR", android.graphics.Color.rgb(25, 31, 35))
            putExtra("android.support.customtabs.extra.ACTION_BUTTON_BUNDLE", action)
            // CriCri ativa o tint do ícone e oferece o mesmo comando também no menu ⋮.
            putExtra("android.support.customtabs.extra.TINT_ACTION_BUTTON", true)
            putParcelableArrayListExtra("android.support.customtabs.extra.MENU_ITEMS", menuItems)
        }
        startActivity(intent)
    }

    private fun readInnerslothActionUrl(intent: Intent?): String? {
        if (intent?.action != "com.eouser.usermods.ACTION_INNERSLOTH_LOGIN") return null
        if (!loginWasRequested()) {
            Log.w("UserModsAuth", "Ação ✓ ignorada: não há login Innersloth recente.")
            return null
        }
        val raw = intent.dataString ?: return null
        return try {
            val uri = Uri.parse(raw)
            require(uri.scheme == "https" && uri.host == "accounts.innersloth.com")
            require(uri.getQueryParameter("store") == "google")
            val token = uri.getQueryParameter("token") ?: throw IllegalArgumentException("Token ausente.")
            validateGoogleToken(token)
            raw
        } catch (error: Exception) {
            Log.w("UserModsAuth", "Ação ✓ acionada, mas o retorno Innersloth ainda não contém credencial válida: ${error.javaClass.simpleName}")
            null
        }
    }

    private fun loginWasRequested(): Boolean {
        val requestedAt = getSharedPreferences(loginRequestPrefs, MODE_PRIVATE)
            .getLong(loginRequestKey, 0L)
        val elapsed = System.currentTimeMillis() - requestedAt
        return requestedAt > 0L && elapsed in 0 until loginRequestWindowMs
    }

    private fun saveStarlightToken(token: String, expiry: Long) {
        val verifiedExpiry = validateGoogleToken(token, expiry)
        require(verifiedExpiry * 1000L > System.currentTimeMillis()) { "Token expirado." }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, starlightKey())
        val record = org.json.JSONObject().put("token", token).put("expiry", expiry).toString()
        val payload = cipher.iv + cipher.doFinal(record.toByteArray(Charsets.UTF_8))
        val temp = File(starlightFile.parentFile, starlightFile.name + ".tmp")
        temp.writeBytes(payload)
        if (!temp.renameTo(starlightFile)) { temp.delete(); throw IllegalStateException("Não foi possível salvar o login.") }
        writeEriModsToken(token)
    }

    // Safe Android identity diagnostics for FusionCore / Google Play Games.
    // Logs package, version, signing SHA-1 and public game metadata only.
    private fun logPackageIdentity(label: String, packageName: String) {
        try {
            @Suppress("DEPRECATION")
            val info = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
            @Suppress("DEPRECATION")
            val signatures = if (Build.VERSION.SDK_INT >= 28) {
                info.signingInfo?.apkContentsSigners
            } else {
                info.signatures
            }
            val sha1 = signatures.orEmpty().map { signature ->
                java.security.MessageDigest.getInstance("SHA-1").digest(signature.toByteArray())
                    .joinToString(":") { byte -> "%02X".format(byte) }
            }.distinct().joinToString(",")
            @Suppress("DEPRECATION")
            val versionCode = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
            Log.i("UserModsAuth", "Identidade " + label + ": pacote=" + packageName + " versao=" + (info.versionName ?: "?") + "(" + versionCode + ") certificadoSHA1=" + (sha1.ifBlank { "indisponivel" }))
            @Suppress("DEPRECATION")
            val appInfo = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
            val gamesAppId = appInfo.metaData?.get("com.google.android.gms.games.APP_ID")
            Log.i("UserModsAuth", "Metadado Play Games " + label + ": APP_ID=" + (gamesAppId?.toString() ?: "ausente"))
        } catch (_: PackageManager.NameNotFoundException) {
            Log.w("UserModsAuth", "Identidade " + label + ": pacote nao instalado (" + packageName + ")")
        } catch (error: Exception) {
            Log.w("UserModsAuth", "Identidade " + label + " indisponivel: " + error.javaClass.simpleName)
        }
    }

    private fun logPlayGamesEnvironment() {
        Log.i("UserModsAuth", "Preparando FusionCore: pacote hospedeiro=" + packageName + "; alvo=" + amongUsPackage + "; Android=" + Build.VERSION.SDK_INT)
        logPackageIdentity("UserMods", packageName)
        logPackageIdentity("com.innersloth.spacemafia", amongUsPackage)
        logPackageIdentity("GooglePlayServices", "com.google.android.gms")
        logPackageIdentity("GooglePlayGames", "com.google.android.play.games")
    }

    // Arquivo privado lido pelo plugin de autenticação no estilo EriMods.
    private val eriModsTokenFile by lazy { File(filesDir, "erikore-login-innersloth.txt") }

    // Copia a data real informada no primeiro acesso do Flutter para o diretório
    // privado compartilhado com o processo do jogo/plugin.
    private val userModsBirthDateFile by lazy { File(filesDir, "usermods-birth-date.txt") }

    private fun prepareUserModsBirthDateForGame() {
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val rawDate = prefs.getString("flutter.usermods_birth_date_v1", null)?.trim()
        if (rawDate.isNullOrEmpty()) {
            userModsBirthDateFile.delete()
            Log.w("UserModsAge", "Data de nascimento ainda não foi informada no UserMods.")
            return
        }
        val parsed = java.time.LocalDate.parse(rawDate)
        require(!parsed.isAfter(java.time.LocalDate.now())) { "A data de nascimento não pode estar no futuro." }
        require(parsed.year >= 1900) { "Data de nascimento inválida." }
        val temp = File(userModsBirthDateFile.parentFile, userModsBirthDateFile.name + ".tmp")
        temp.writeText(parsed.toString(), Charsets.UTF_8)
        if (!temp.renameTo(userModsBirthDateFile)) {
            temp.delete()
            throw IllegalStateException("Não foi possível preparar a data de nascimento para o jogo.")
        }
        userModsBirthDateFile.setReadable(false, false)
        userModsBirthDateFile.setWritable(false, false)
        userModsBirthDateFile.setReadable(true, true)
        userModsBirthDateFile.setWritable(true, true)
        Log.i("UserModsAge", "Data de nascimento real preparada para integração com Among Us.")
    }

    // Mantém a cópia protegida no Android Keystore e materializa o JWT em
    // files/erikore-login-innersloth.txt, que o plugin lê dentro do processo do jogo.
    private fun writeEriModsToken(token: String) {
        validateGoogleToken(token)
        val temp = File(eriModsTokenFile.parentFile, eriModsTokenFile.name + ".tmp")
        temp.writeText(token.trim(), Charsets.UTF_8)
        if (!temp.renameTo(eriModsTokenFile)) {
            temp.delete()
            throw IllegalStateException("Não foi possível preparar o arquivo privado de autenticação.")
        }
        eriModsTokenFile.setReadable(false, false)
        eriModsTokenFile.setWritable(false, false)
        eriModsTokenFile.setReadable(true, true)
        eriModsTokenFile.setWritable(true, true)
    }

    private fun prepareEriModsLoginForGame() {
        if (!starlightFile.exists()) {
            eriModsTokenFile.delete()
            Log.i("UserModsAuth", "Nenhum login Innersloth salvo; o jogo seguirá a autenticação normal.")
            return
        }

        val payload = starlightFile.readBytes()
        require(payload.size > 12) { "Armazenamento do login inválido." }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, starlightKey(), GCMParameterSpec(128, payload.copyOfRange(0, 12)))
        val saved = org.json.JSONObject(cipher.doFinal(payload.copyOfRange(12, payload.size)).toString(Charsets.UTF_8))
        val token = saved.optString("token", "")
        val expiry = saved.optLong("expiry", 0L)
        require(token.split(".").size == 3 && expiry * 1000L > System.currentTimeMillis()) {
            "O login Innersloth expirou ou está inválido. Entre novamente pela página da Innersloth."
        }
        validateGoogleToken(token, expiry)

        // Match CriCri Mods: when an explicit, valid Innersloth Google login is
        // prepared, discard only this app local EOS Device ID guest credential.
        // This prevents EOS from reusing the guest identity during Google login.
        val guestPrefsFile = File(applicationInfo.dataDir, "shared_prefs/EOS_KeychainPreferences.xml")
        if (guestPrefsFile.exists()) {
            val removed = deleteSharedPreferences("EOS_KeychainPreferences")
            Log.i(
                "UserModsAuth",
                "Credencial EOS Guest local descartada antes do login Google: " + removed +
                    "; arquivo restante=" + guestPrefsFile.exists() + "."
            )
        } else {
            Log.i("UserModsAuth", "Nenhuma credencial EOS Guest local encontrada antes do login Google.")
        }

        writeEriModsToken(token)
        Log.i("UserModsAuth", "Token Innersloth preparado no arquivo privado para o plugin de autenticação; credencial não registrada no log.")
    }
    private fun consumeStarlightToken(): String? {
        if (!starlightFile.exists()) return null
        val payload = starlightFile.readBytes()
        require(payload.size > 12) { "Armazenamento do login inválido." }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, starlightKey(), GCMParameterSpec(128, payload.copyOfRange(0, 12)))
        val record = org.json.JSONObject(cipher.doFinal(payload.copyOfRange(12, payload.size)).toString(Charsets.UTF_8))
        val expiry = record.optLong("expiry", 0L)
        val token = record.optString("token", "")
        starlightFile.delete()
        if (token.isEmpty() || expiry * 1000L <= System.currentTimeMillis()) return null
        return token
    }
    private val amongUsPackage = "com.innersloth.spacemafia"
    private var pendingSharedText: String? = null
    private var shareEvents: EventChannel.EventSink? = null

    private fun readSharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND || intent.type != "text/plain") return null
        if (!loginWasRequested()) {
            Log.w("UserModsAuth", "Link compartilhado ignorado: nenhum login Google foi solicitado nos últimos 15 minutos.")
            return null
        }
        val shared = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim() ?: return null
        val match = Regex("https://accounts\\.innersloth\\.com/\\S+")
            .find(shared)?.value ?: return null
        return try {
            val uri = Uri.parse(match)
            require(uri.scheme == "https" && uri.host == "accounts.innersloth.com")
            require(!uri.path.orEmpty().contains("merge-error"))
            require(uri.getQueryParameter("store") == "google")
            val token = uri.getQueryParameter("token") ?: throw IllegalArgumentException("Token ausente.")
            validateGoogleToken(token)
            shared
        } catch (error: Exception) {
            Log.w("UserModsAuth", "Link Google compartilhado não passou na validação: ${error.javaClass.simpleName}")
            null
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        pendingSharedText = readInnerslothActionUrl(intent) ?: readSharedText(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        pendingSharedText = readInnerslothActionUrl(intent) ?: readSharedText(intent)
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
                        result.error("BOOTSTRAP_REQUIRED", "Inicialização direta desativada. Use o Bootstrap do FusionCore.", null)
                    }
                    "launchBootstrap" -> {
                        try {
                            val bootstrapClass = "dev.allofus.fusioncore.BootstrapActivity"
                            Class.forName(bootstrapClass)
                            logPlayGamesEnvironment()
                            prepareEriModsLoginForGame()
                            prepareUserModsBirthDateForGame()
                            val selectedMods = call.argument<List<String>>("selectedMods") ?: emptyList()
                            val importedDlls = call.argument<List<String>>("importedDlls") ?: emptyList()
                            val intent = Intent().setClassName(packageName, bootstrapClass).apply {
                                putExtra("target_package", amongUsPackage)
                                putExtra("og_libunity", false)
                                putExtra("use_il2cpp2mono", false)
                                putStringArrayListExtra("usermods_selected_mods", ArrayList(selectedMods))
                                putStringArrayListExtra("usermods_imported_dlls", ArrayList(importedDlls))
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: ClassNotFoundException) {
                            result.error("FUSIONCORE_NOT_INTEGRATED", "FusionCore BootstrapActivity ainda não foi incorporado ao APK. O jogo não foi iniciado.", null)
                        } catch (error: Exception) {
                            Log.e("UserModsAuth", "Falha ao preparar a conta ou iniciar o FusionCore: ${error.javaClass.simpleName}", error)
                            result.error("BOOTSTRAP_LAUNCH_FAILED", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, logsChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "readLogs" -> {
                        try {
                            val stamp = java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", java.util.Locale.US)
                                .format(java.util.Date())
                            val logcat = try {
                                val outputFile = File(cacheDir, "usermods-logcat-capture.tmp")
                                val process = ProcessBuilder("logcat", "-b", "all", "-d", "-v", "threadtime", "-t", "2500")
                                    .redirectErrorStream(true).redirectOutput(outputFile).start()
                                if (!process.waitFor(6, TimeUnit.SECONDS)) {
                                    process.destroyForcibly()
                                    outputFile.delete()
                                    "Falha: timeout ao consultar Logcat."
                                } else {
                                    val captured = if (outputFile.exists()) outputFile.readText() else ""
                                    outputFile.delete()
                                    captured
                                }
                            } catch (firstError: Exception) {
                                try {
                                    val fallbackFile = File(cacheDir, "usermods-logcat-fallback.tmp")
                                    val fallback = ProcessBuilder("logcat", "-d", "-v", "time", "-t", "2500")
                                        .redirectErrorStream(true).redirectOutput(fallbackFile).start()
                                    if (!fallback.waitFor(4, TimeUnit.SECONDS)) {
                                        fallback.destroyForcibly()
                                        fallbackFile.delete()
                                        "Falha: timeout no Logcat alternativo."
                                    } else {
                                        val captured = if (fallbackFile.exists()) fallbackFile.readText() else ""
                                        fallbackFile.delete()
                                        captured
                                    }
                                } catch (secondError: Exception) {
                                    "Logcat indisponível: ${secondError.javaClass.simpleName}"
                                }
                            }
                            // FusionCore/CriCri stores its runtime logs in app-specific EXTERNAL storage,
                            // not in filesDir/virtual-environment. CrashDetector writes exit_info_*.txt and
                            // java_crash_*.txt directly in getExternalFilesDir(null).
                            val externalRoot = getExternalFilesDir(null)
                            val runtimeDir = getDir("fusion_runtime", MODE_PRIVATE)
                            val bepInExDir = externalRoot?.let { File(it, "com.innersloth.spacemafia/BepInEx") }
                            val localFiles = listOfNotNull(
                                runtimeDir,
                                bepInExDir,
                                File(filesDir, "eouserloader/logs"),
                                File(filesDir, "virtual-environment/AmongUs/BepInEx"),
                                File(filesDir, "virtual-environment/BepInEx"),
                                File(filesDir, "usermods-auth.log")
                            ).distinctBy { it.absolutePath }
                            val seenLogPaths = hashSetOf<String>()
                            val fileLogs = buildList {
                                // CrashDetector and Abertura write their reports directly in externalFilesDir.
                                externalRoot?.listFiles()?.filter { file ->
                                    file.isFile && file.extension.equals("txt", true) &&
                                        (file.name.startsWith("exit_info_") ||
                                         file.name.startsWith("java_crash_") ||
                                         file.name.equals("abertura.txt", true))
                                }?.forEach { file -> add(file) }
                                localFiles.filter { it.exists() && it.isDirectory }.forEach { dir ->
                                    dir.walkTopDown().take(5000).filter { file ->
                                        file.isFile &&
                                            (file.extension.equals("log", true) ||
                                             file.extension.equals("txt", true) ||
                                             file.extension.equals("out", true)) &&
                                            seenLogPaths.add(file.absolutePath)
                                    }.take(40).forEach { add(it) }
                                }
                                localFiles.filter { it.exists() && it.isFile }
                                    .filter { seenLogPaths.add(it.absolutePath) }
                                    .forEach { add(it) }
                            }.distinctBy { it.absolutePath }.take(60).map { file ->
                                try {
                                    val content = file.inputStream().bufferedReader().use { it.readText() }
                                    "\n===== ARQUIVO: ${file.absolutePath} (${file.length()} bytes) =====\n" +
                                        content.takeLast(350000)
                                } catch (readError: Exception) {
                                    "\n[Não foi possível ler ${file.name}: ${readError.javaClass.simpleName}]"
                                }
                            }.joinToString("\n")
                            val authLogFile = File(filesDir, "usermods-auth.log")
                            val authStatus = if (authLogFile.exists()) {
                                "Arquivo User Auth encontrado: ${authLogFile.length()} bytes."
                            } else {
                                "ARQUIVO USER AUTH AUSENTE: o plugin pode não ter sido instalado/carregado, ou falhou antes de conseguir gravar o primeiro diagnóstico."
                            }
                            val output = "===== DIAGNÓSTICO USERMODS: $stamp =====\n" +
                                authStatus + "\n" +
                                "Coleta: Logcat (buffers acessíveis) + arquivos privados do FusionCore/BepInEx.\n" +
                                "Tags importantes: UserModsAuth, Unity, BepInEx, FusionCore, Games, PlayGames.\n\n" +
                                "===== LOGCAT =====\n" + logcat + "\n\n===== LOGS LOCAIS =====\n" + fileLogs
                            result.success(output.takeLast(650000))
                        } catch (error: Exception) {
                            result.error("LOG_READ_FAILED", error.message, null)
                        }
                    }
                    "clearLogs" -> {
                        try {
                            val externalRoot = getExternalFilesDir(null)
                            val directories = listOfNotNull(
                                getDir("fusion_runtime", MODE_PRIVATE),
                                externalRoot?.let { File(it, "com.innersloth.spacemafia/BepInEx") },
                                File(filesDir, "eouserloader/logs"),
                                File(filesDir, "virtual-environment/AmongUs/BepInEx"),
                                File(filesDir, "virtual-environment/BepInEx")
                            )
                            var deleted = 0
                            var failed = 0
                            // Only known FusionCore crash/startup reports are removed from the external root.
                            externalRoot?.listFiles()?.filter { file ->
                                file.isFile && file.extension.equals("txt", true) &&
                                    (file.name.startsWith("exit_info_") ||
                                     file.name.startsWith("java_crash_") ||
                                     file.name.equals("abertura.txt", true))
                            }?.forEach { file ->
                                if (file.delete()) deleted++ else failed++
                            }
                            directories.filter { it.exists() }.forEach { dir ->
                                dir.walkTopDown().filter { file ->
                                    file.isFile && (file.extension.equals("log", true) ||
                                        file.extension.equals("txt", true) ||
                                        file.extension.equals("out", true))
                                }.forEach { file ->
                                    if (file.delete()) deleted++ else failed++
                                }
                            }
                            val process = ProcessBuilder("logcat", "-c").start()
                            val finished = process.waitFor(4, TimeUnit.SECONDS)
                            if (!finished) process.destroyForcibly()
                            result.success(mapOf(
                                "deletedFiles" to deleted,
                                "failedFiles" to failed,
                                "logcatCleared" to finished
                            ))
                        } catch (error: Exception) {
                            result.error("LOG_CLEAR_FAILED", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, starlightChannelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "openInnerslothLogin" -> {
                            openInnerslothAccountManagement()
                            result.success(true)
                        }
                        "saveGoogleLogin" -> {
                            val token = call.argument<String>("token") ?: throw IllegalArgumentException("Token ausente.")
                            val expiry = call.argument<Number>("expiry")?.toLong() ?: throw IllegalArgumentException("Expiração ausente.")
                            saveStarlightToken(token, expiry)
                            getSharedPreferences(loginRequestPrefs, MODE_PRIVATE).edit().remove(loginRequestKey).apply()
                            result.success(true)
                        }
                        "hasGoogleLogin" -> result.success(starlightFile.exists())
                        "consumeGoogleLogin" -> result.success(consumeStarlightToken())
                        "clearGoogleLogin" -> {
                            val cleared = !starlightFile.exists() || starlightFile.delete()
                            eriModsTokenFile.delete()
                            result.success(cleared && !eriModsTokenFile.exists())
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) { result.error("STARLIGHT_STORAGE_FAILED", error.message, null) }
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
