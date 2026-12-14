using System;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Text.Json;
using System.Globalization;
using BepInEx;
using BepInEx.Unity.IL2CPP;
using HarmonyLib;

namespace EoUserMods.Account
{
    // Independent implementation of the EriMods mobile login bridge.
    // The app writes the short-lived Innersloth JWT to its private files directory.
    [BepInPlugin(PluginId, "UserMods Innersloth Login", "1.0.0")]
    public sealed class Plugin : BasePlugin
    {
        private const string PluginId = "com.eouser.usermods.innersloth-login";
        private const string GoogleClientId = "229679017402-kjalm0imngijq5q4vhesmsvqqgm2h5t7.apps.googleusercontent.com";
        private const string TokenFileName = "erikore-login-innersloth.txt";
        private const string BirthDateFileName = "usermods-birth-date.txt";

        private static Plugin? _instance;
        private static string? _tokenPath;
        private static bool _authenticateAnswered;
        private static string? _lastReportedProblem;

        public override void Load()
        {
            _instance = this;
            var harmony = new Harmony(PluginId);

            AuthLog("INFO", "=== DIAGNÓSTICO DE AUTENTICAÇÃO INICIADO ===");
            AuthLog("INFO", "Plugin carregado: SIM");
            InstallBirthDateBridge(harmony);

            try
            {
                _tokenPath = Path.Combine(PrivateFilesDirectory(), TokenFileName);
                AuthLog("INFO", "Diretório privado resolvido; arquivo de diagnóstico e token usam o filesDir do processo.");
                AuthLog("INFO", "Arquivo de token encontrado: " + (File.Exists(_tokenPath) ? "SIM" : "NÃO"));
            }
            catch (Exception error)
            {
                AuthLog("ERROR", "FALHA ao localizar diretório privado: " + error.GetType().Name);
            }

            var playGames = AccessTools.TypeByName("GooglePlayGames.PlayGamesPlatform");
            if (playGames == null)
            {
                AuthLog("WARN", "PlayGamesPlatform não encontrado; continuando a inicialização para tentar AndroidClient diretamente.");
            }
            else
            {
            InstallPrefix(harmony, playGames,
                method => method.Name == "GetIdToken" && method.ReturnType == typeof(string) && method.GetParameters().Length == 0,
                nameof(DeliverToken), "PlayGamesPlatform.GetIdToken");

            InstallPrefix(harmony, playGames,
                method => method.Name == "IsAuthenticated" && method.ReturnType == typeof(bool) && method.GetParameters().Length == 0,
                nameof(ReportAuthenticated), "PlayGamesPlatform.IsAuthenticated");

            InstallPrefix(harmony, playGames,
                method => method.Name == "Authenticate" &&
                          method.GetParameters().Any(parameter => parameter.ParameterType.Name == "SignInInteractivity") &&
                          method.GetParameters().Length >= 2,
                nameof(RespondAuthenticate), "PlayGamesPlatform.Authenticate(SignInInteractivity, …)");
            }

            // EOSManager in this Among Us build calls AndroidClient directly
            // (visible in the game's stack trace), bypassing the platform facade.
            // Patch the concrete client too, otherwise the native Google sign-in
            // still runs and can fail with GmsClient status 17.
            var androidClient = AccessTools.TypeByName("GooglePlayGames.Android.AndroidClient");
            if (androidClient == null)
            {
                AuthLog("ERROR", "AndroidClient não encontrado; o login nativo pode continuar sem a ponte.");
            }
            else
            {
                InstallPrefix(harmony, androidClient,
                    method => method.Name == "GetIdToken" && method.ReturnType == typeof(string) && method.GetParameters().Length == 0,
                    nameof(DeliverToken), "AndroidClient.GetIdToken");

                InstallPrefix(harmony, androidClient,
                    method => method.Name == "IsAuthenticated" && method.ReturnType == typeof(bool) && method.GetParameters().Length == 0,
                    nameof(ReportAuthenticated), "AndroidClient.IsAuthenticated");

                InstallPrefix(harmony, androidClient,
                    method => method.Name == "Authenticate" &&
                              method.GetParameters().Length >= 2 &&
                              method.GetParameters()[0].ParameterType == typeof(bool),
                    nameof(RespondAuthenticate), "AndroidClient.Authenticate(Boolean, …)");
            }

            var eosManager = AccessTools.TypeByName("EOSManager");
            if (eosManager != null)
            {
                try
                {
                    // StartInitialLoginFlow runs before Player.Account is fully loaded.
                    // Change LoginStatus only after EOS has processed Google's callback.
                    var authenticated = eosManager.GetMethods(BindingFlags.Public | BindingFlags.NonPublic |
                                                               BindingFlags.Instance | BindingFlags.Static)
                        .FirstOrDefault(method => method.Name == "OnGoogleAuthenticated");
                    var postfix = typeof(Plugin).GetMethod(nameof(MarkFullAccount),
                        BindingFlags.NonPublic | BindingFlags.Static);
                    if (authenticated == null || postfix == null)
                        Log.LogError("[UserMods Auth] EOSManager.OnGoogleAuthenticated não encontrado; LoginStatus não será ajustado.");
                    else
                    {
                        var diagnosticPrefix = typeof(Plugin).GetMethod(nameof(DiagnoseGoogleAuthCallback),
                            BindingFlags.NonPublic | BindingFlags.Static);
                        harmony.Patch(authenticated,
                            prefix: diagnosticPrefix == null ? null : new HarmonyMethod(diagnosticPrefix),
                            postfix: new HarmonyMethod(postfix));
                        AuthLog("INFO", "Interceptação instalada: EOSManager.OnGoogleAuthenticated (diagnóstico do callback + postfix).");
                    }
                }
                catch (Exception error)
                {
                    AuthLog("ERROR", "Falha ao interceptar OnGoogleAuthenticated: " + error.GetType().Name);
                }
            }
            else
            {
                AuthLog("WARN", "EOSManager não foi encontrado; ajuste de LoginStatus indisponível.");
            }
        }



        private static void InstallBirthDateBridge(Harmony harmony)
        {
            try
            {
                var ageType = AppDomain.CurrentDomain.GetAssemblies()
                    .SelectMany(SafeGetTypes)
                    .FirstOrDefault(type => string.Equals(type.Name, "PlayerAgeData", StringComparison.Ordinal));
                // Patch PlayerData independently: OnLoadComplete is the point after
                // the saved PlayerAgeData JSON has been decrypted and assigned.
                InstallPlayerDataAgeBridge(harmony);
                if (ageType == null)
                {
                    _instance?.Log.LogWarning("[age] tipo PlayerAgeData não encontrado no carregamento inicial; ponte pós-PlayerData mantida para diagnóstico.");
                    return;
                }

                _instance?.Log.LogInfo("[age] PlayerAgeData encontrado: " + ageType.FullName);
                var methods = ageType.GetMethods(BindingFlags.Public | BindingFlags.NonPublic |
                                                 BindingFlags.Instance | BindingFlags.Static);
                var patched = 0;
                foreach (var method in methods)
                {
                    if (method.IsStatic || method.IsAbstract || method.ContainsGenericParameters)
                        continue;
                    var name = method.Name;
                    var isLoad = name.IndexOf("load", StringComparison.OrdinalIgnoreCase) >= 0 ||
                                 name.IndexOf("deserialize", StringComparison.OrdinalIgnoreCase) >= 0 ||
                                 name.IndexOf("initialize", StringComparison.OrdinalIgnoreCase) >= 0 ||
                                 name.IndexOf("decrypt", StringComparison.OrdinalIgnoreCase) >= 0;
                    var isSave = name.IndexOf("save", StringComparison.OrdinalIgnoreCase) >= 0 ||
                                 name.IndexOf("serialize", StringComparison.OrdinalIgnoreCase) >= 0 ||
                                 name.IndexOf("encrypt", StringComparison.OrdinalIgnoreCase) >= 0;
                    if (!isLoad && !isSave)
                        continue;
                    try
                    {
                        var postfix = typeof(Plugin).GetMethod(nameof(ApplyBirthDatePostfix),
                            BindingFlags.NonPublic | BindingFlags.Static);
                        var prefix = isSave ? typeof(Plugin).GetMethod(nameof(ApplyBirthDatePrefix),
                            BindingFlags.NonPublic | BindingFlags.Static) : null;
                        harmony.Patch(method,
                            prefix: prefix == null ? null : new HarmonyMethod(prefix),
                            postfix: postfix == null ? null : new HarmonyMethod(postfix));
                        patched++;
                    }
                    catch (Exception error)
                    {
                        _instance?.Log.LogWarning("[age] não foi possível interceptar " + name + ": " + error.GetType().Name);
                    }
                }

                // Alguns modelos são inicializados pelo construtor e não expõem Load().
                foreach (var constructor in ageType.GetConstructors(BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance))
                {
                    try
                    {
                        var postfix = typeof(Plugin).GetMethod(nameof(ApplyBirthDatePostfix),
                            BindingFlags.NonPublic | BindingFlags.Static);
                        if (postfix != null)
                        {
                            harmony.Patch(constructor, postfix: new HarmonyMethod(postfix));
                            patched++;
                        }
                    }
                    catch { }
                }

                _instance?.Log.LogInfo("[age] interceptações instaladas em PlayerAgeData: " + patched);
            }
            catch (Exception error)
            {
                _instance?.Log.LogWarning("[age] falha ao preparar integração de nascimento: " + error.GetType().Name);
            }
        }

        private static void InstallPlayerDataAgeBridge(Harmony harmony)
        {
            try
            {
                var postfix = typeof(Plugin).GetMethod(nameof(ApplyPlayerDataBirthDatePostfix),
                    BindingFlags.NonPublic | BindingFlags.Static);
                var playerDataType = AccessTools.TypeByName("AmongUs.Data.Player.PlayerData") ??
                    AppDomain.CurrentDomain.GetAssemblies().SelectMany(SafeGetTypes)
                        .FirstOrDefault(type => type.Name == "PlayerData");

                if (playerDataType == null)
                {
                    _instance?.Log.LogWarning("[age] PlayerData não encontrado na inicialização; usando o hook de DataManager.Player como alternativa.");
                }
                else
                {
                    var targets = playerDataType.GetMethods(BindingFlags.Public | BindingFlags.NonPublic |
                                                            BindingFlags.Instance)
                        .Where(method => method.Name == "OnLoadComplete" && method.GetParameters().Length == 0)
                        .ToArray();
                    if (targets.Length == 0 || postfix == null)
                        _instance?.Log.LogWarning("[age] PlayerData.OnLoadComplete não encontrado; usando o hook de DataManager.Player.");
                    else
                    {
                        foreach (var target in targets)
                            harmony.Patch(target, postfix: new HarmonyMethod(postfix));
                        _instance?.Log.LogInfo("[age] Ponte instalada após PlayerData.OnLoadComplete: " + targets.Length);
                    }
                }

                // DataManager.Player is the exact getter seen in the game's load stack.
                // It applies the DOB after ForceLoad/decryption and before returning to callers.
                var dataManager = AccessTools.TypeByName("AmongUs.Data.DataManager");
                var playerProperty = dataManager == null ? null : AccessTools.Property(dataManager, "Player");
                var playerGetter = playerProperty?.GetGetMethod(true);
                var dataPostfix = typeof(Plugin).GetMethod(nameof(ApplyDataManagerPlayerAgePostfix),
                    BindingFlags.NonPublic | BindingFlags.Static);
                if (playerGetter != null && dataPostfix != null)
                {
                    harmony.Patch(playerGetter, postfix: new HarmonyMethod(dataPostfix));
                    _instance?.Log.LogInfo("[age] Ponte instalada em DataManager.get_Player.");
                }
                else
                {
                    _instance?.Log.LogError("[age] DataManager.get_Player não encontrado; nenhuma ponte de fallback instalada.");
                }
            }
            catch (Exception error)
            {
                _instance?.Log.LogError("[age] Falha ao instalar ponte pós-carregamento de PlayerData: " + error.GetType().Name);
            }
        }

        private static void ApplyDataManagerPlayerAgePostfix(object __result)
        {
            if (__result == null) return;
            ApplyPlayerDataBirthDatePostfix(__result);
        }

        private static void ApplyPlayerDataBirthDatePostfix(object __instance)
        {
            if (__instance == null || !ReadUserBirthDate().HasValue) return;

            try
            {
                const BindingFlags flags = BindingFlags.Public | BindingFlags.NonPublic |
                                           BindingFlags.Instance | BindingFlags.IgnoreCase;
                var members = __instance.GetType().GetMembers(flags)
                    .Where(member => member is FieldInfo || member is PropertyInfo)
                    .ToArray();
                foreach (var member in members)
                {
                    try
                    {
                        var declaredType = member is FieldInfo field ? field.FieldType :
                            ((PropertyInfo)member).PropertyType;
                        if (declaredType.Name != "PlayerAgeData" &&
                            !member.Name.Contains("Age", StringComparison.OrdinalIgnoreCase))
                            continue;

                        var value = member is FieldInfo f ? f.GetValue(__instance) :
                            ((PropertyInfo)member).GetGetMethod(true) != null
                                ? ((PropertyInfo)member).GetValue(__instance) : null;
                        if (value != null && value.GetType().Name == "PlayerAgeData")
                        {
                            _instance?.Log.LogInfo("[age] PlayerAgeData localizado em PlayerData." + member.Name +
                                                   " após a descriptografia.");
                            ApplyBirthDate(value);
                            return;
                        }
                    }
                    catch { }
                }

                _instance?.Log.LogError("[age] PlayerData.OnLoadComplete executou, mas nenhum membro PlayerAgeData foi localizado.");
            }
            catch (Exception error)
            {
                _instance?.Log.LogError("[age] Erro ao localizar PlayerAgeData em PlayerData: " + error.GetType().Name);
            }
        }

        private static Type[] SafeGetTypes(Assembly assembly)
        {
            try { return assembly.GetTypes(); }
            catch (ReflectionTypeLoadException error) { return error.Types.Where(type => type != null).Cast<Type>().ToArray(); }
            catch { return Array.Empty<Type>(); }
        }

        private static DateTime? ReadUserBirthDate()
        {
            try
            {
                var path = Path.Combine(PrivateFilesDirectory(), BirthDateFileName);
                if (!File.Exists(path)) return null;
                var raw = File.ReadAllText(path, Encoding.UTF8).Trim();
                if (!DateTime.TryParseExact(raw, "yyyy-MM-dd", CultureInfo.InvariantCulture,
                        DateTimeStyles.None, out var date))
                    return null;
                if (date.Date > DateTime.Today || date.Year < 1900) return null;
                return DateTime.SpecifyKind(date.Date, DateTimeKind.Unspecified);
            }
            catch { return null; }
        }

        private static void ApplyBirthDatePrefix(object __instance)
        {
            ApplyBirthDate(__instance);
        }

        private static void ApplyBirthDatePostfix(object __instance)
        {
            ApplyBirthDate(__instance);
        }

        private static void ApplyBirthDate(object instance)
        {
            if (instance == null) return;
            var birthDate = ReadUserBirthDate();
            if (!birthDate.HasValue) return;

            try
            {
                var type = instance.GetType();
                const BindingFlags flags = BindingFlags.Public | BindingFlags.NonPublic |
                                           BindingFlags.Instance | BindingFlags.IgnoreCase;
                var appliedBirthDate = SetDateMember(instance, type, "dateOfBirth", birthDate.Value);
                // The save model also carries a last-set marker; keep it initialized.
                var appliedLatestSetDate = SetDateMember(instance, type, "latestSetDate", DateTime.UtcNow);
                if (appliedBirthDate)
                {
                    _instance?.Log.LogInfo("[age] dateOfBirth aplicada após o carregamento de PlayerData; latestSetDate=" +
                                            (appliedLatestSetDate ? "atualizada" : "não exposta como membro gravável") + ".");
                    return;
                }

                _instance?.Log.LogError("[age] PlayerAgeData existe, mas não encontrei membro gravável dateOfBirth compatível.");
            }
            catch (Exception error)
            {
                _instance?.Log.LogWarning("[age] não foi possível aplicar a data ao PlayerAgeData: " + error.GetType().Name);
            }
        }

        private static bool SetDateMember(object instance, Type type, string memberName, DateTime date)
        {
            const BindingFlags flags = BindingFlags.Public | BindingFlags.NonPublic |
                                       BindingFlags.Instance | BindingFlags.IgnoreCase;
            // IL2CPP can expose private members on a generated base class. Walk the
            // hierarchy instead of relying on GetFields/GetProperties on the leaf type.
            for (var current = type; current != null; current = current.BaseType)
            {
                var declaredFlags = flags | BindingFlags.DeclaredOnly;
                var property = current.GetProperties(declaredFlags).FirstOrDefault(item =>
                    item.Name.Equals(memberName, StringComparison.OrdinalIgnoreCase) &&
                    item.GetIndexParameters().Length == 0 && item.GetSetMethod(true) != null);
                if (property != null && TryConvertBirthDate(date, property.PropertyType, out var propertyValue))
                {
                    property.SetValue(instance, propertyValue);
                    return true;
                }

                var field = current.GetFields(declaredFlags).FirstOrDefault(item =>
                    item.Name.Equals(memberName, StringComparison.OrdinalIgnoreCase) && !item.IsInitOnly);
                if (field != null && TryConvertBirthDate(date, field.FieldType, out var fieldValue))
                {
                    field.SetValue(instance, fieldValue);
                    return true;
                }
            }
            return false;
        }

        private static bool TryConvertBirthDate(DateTime date, Type targetType, out object value)
        {
            value = date;
            var actualType = Nullable.GetUnderlyingType(targetType) ?? targetType;
            if (actualType == typeof(DateTime)) { value = date; return true; }
            if (actualType == typeof(string))
            {
                value = date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
                return true;
            }
            if (actualType == typeof(DateTimeOffset)) { value = new DateTimeOffset(date); return true; }

            // Some IL2CPP interop builds expose System.DateTime as the generated
            // Il2CppSystem.DateTime wrapper. Avoid a compile-time dependency on a
            // particular interop package and construct it through reflection.
            if (actualType.Name == "DateTime" &&
                actualType.Namespace != null &&
                actualType.Namespace.StartsWith("Il2CppSystem", StringComparison.Ordinal))
            {
                try
                {
                    var parse = actualType.GetMethod("Parse", BindingFlags.Public | BindingFlags.Static,
                        null, new[] { typeof(string) }, null);
                    if (parse != null)
                    {
                        var parsed = parse.Invoke(null, new object[]
                        {
                            date.ToString("yyyy-MM-dd'T'00:00:00", CultureInfo.InvariantCulture)
                        });
                        if (parsed != null) { value = parsed; return true; }
                    }
                }
                catch { }

                try
                {
                    var ticksConstructor = actualType.GetConstructor(new[] { typeof(long) });
                    if (ticksConstructor != null)
                    {
                        value = ticksConstructor.Invoke(new object[] { date.Ticks });
                        return true;
                    }
                }
                catch { }

                try
                {
                    var dateConstructor = actualType.GetConstructor(new[]
                    {
                        typeof(int), typeof(int), typeof(int)
                    });
                    if (dateConstructor != null)
                    {
                        value = dateConstructor.Invoke(new object[] { date.Year, date.Month, date.Day });
                        return true;
                    }
                }
                catch { }
            }
            return false;
        }

        private static readonly object AuthLogLock = new object();

        // Persist authentication diagnostics separately from BepInEx LogOutput.log.
        // The Android Logs screen reads this file directly through MainActivity.
        private static void AuthLog(string level, string message)
        {
            var line = DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ss.fffZ", CultureInfo.InvariantCulture) +
                       " [UserMods Auth][" + level + "] " + message;
            try
            {
                lock (AuthLogLock)
                {
                    var path = Path.Combine(PrivateFilesDirectory(), "usermods-auth.log");
                    Directory.CreateDirectory(Path.GetDirectoryName(path)!);
                    File.AppendAllText(path, line + Environment.NewLine, Encoding.UTF8);
                    var info = new FileInfo(path);
                    if (info.Length > 512 * 1024)
                    {
                        var tail = File.ReadAllLines(path).TakeLast(1500);
                        File.WriteAllLines(path, tail, Encoding.UTF8);
                    }
                }
            }
            catch (Exception error)
            {
                _instance?.Log.LogWarning("[UserMods Auth] Não foi possível persistir diagnóstico: " + error.GetType().Name);
            }

            if (_instance == null) return;
            if (level == "ERROR") _instance.Log.LogError(line);
            else if (level == "WARN") _instance.Log.LogWarning(line);
            else _instance.Log.LogInfo(line);
        }

        private static string PrivateFilesDirectory()
        {
            // FusionCore runs the game inside the host app process. Resolve that app's
            // private files directory the same way as the EriMods mobile bridge.
            var commandLine = File.ReadAllText("/proc/self/cmdline");
            var processName = commandLine.Split('\0', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault();
            if (string.IsNullOrWhiteSpace(processName))
                throw new InvalidOperationException("Nome do processo Android indisponível.");

            var separator = processName.IndexOf(':');
            if (separator >= 0)
                processName = processName.Substring(0, separator);

            if (processName.Contains('/') || processName.Contains("..", StringComparison.Ordinal))
                throw new InvalidOperationException("Nome de pacote Android inválido.");

            return Path.Combine("/data/data", processName, "files");
        }

        private static bool HasInvokeMethod(Type type)
        {
            return type.GetMethod("Invoke", BindingFlags.Public | BindingFlags.Instance) != null;
        }

        private static void InstallPrefix(
            Harmony harmony,
            Type owner,
            Func<MethodInfo, bool> filter,
            string prefixName,
            string description)
        {
            try
            {
                var target = owner.GetMethods(BindingFlags.Public | BindingFlags.NonPublic |
                                              BindingFlags.Instance | BindingFlags.Static)
                    .FirstOrDefault(filter);
                var prefix = typeof(Plugin).GetMethod(prefixName,
                    BindingFlags.NonPublic | BindingFlags.Static);

                if (target == null || prefix == null)
                {
                    AuthLog("ERROR", "INTERCEPTAÇÃO NÃO INSTALADA: " + description + ".");
                    return;
                }

                harmony.Patch(target, prefix: new HarmonyMethod(prefix));
                AuthLog("INFO", "Interceptação instalada: " + description);
            }
            catch (Exception error)
            {
                AuthLog("ERROR", "FALHA ao instalar interceptação " + description + ": " + error.GetType().Name);
            }
        }

        private enum TokenState
        {
            Missing, Malformed, WrongIssuer, WrongAudience, MissingExpiry, Expired, ReadError, Valid
        }

        private static TokenState ReadToken(out string token, out long expiry)
        {
            token = string.Empty;
            expiry = 0;

            try
            {
                var path = _tokenPath;
                if (string.IsNullOrEmpty(path) || !File.Exists(path))
                    return TokenState.Missing;

                token = File.ReadAllText(path, Encoding.UTF8).Trim();
                var pieces = token.Split('.');
                if (pieces.Length != 3)
                    return TokenState.Malformed;

                var payload = pieces[1].Replace('-', '+').Replace('_', '/');
                payload = payload.PadRight(payload.Length + ((4 - payload.Length % 4) % 4), '=');
                var json = Encoding.UTF8.GetString(Convert.FromBase64String(payload));

                using var document = JsonDocument.Parse(json);
                var root = document.RootElement;

                var issuer = root.TryGetProperty("iss", out var issuerElement)
                    ? issuerElement.GetString() : null;
                if (issuer != "accounts.google.com" && issuer != "https://accounts.google.com")
                    return TokenState.WrongIssuer;

                var validAudience = false;
                if (root.TryGetProperty("aud", out var audienceElement))
                {
                    if (audienceElement.ValueKind == JsonValueKind.String)
                        validAudience = audienceElement.GetString() == GoogleClientId;
                    else if (audienceElement.ValueKind == JsonValueKind.Array)
                        validAudience = audienceElement.EnumerateArray().Any(value =>
                            value.ValueKind == JsonValueKind.String && value.GetString() == GoogleClientId);
                }
                if (!validAudience)
                {
                    var receivedAudience = audienceElement.ValueKind == JsonValueKind.String
                        ? audienceElement.GetString()
                        : audienceElement.ValueKind == JsonValueKind.Array
                            ? string.Join(",", audienceElement.EnumerateArray()
                                .Where(value => value.ValueKind == JsonValueKind.String)
                                .Select(value => value.GetString()))
                            : audienceElement.ValueKind.ToString();
                    if (_lastReportedProblem != "aud:" + receivedAudience)
                    {
                        _lastReportedProblem = "aud:" + receivedAudience;
                        _instance?.Log.LogError("[UserMods Auth] AUDIENCE DO TOKEN NÃO CONFERE. Recebida=" +
                            (receivedAudience ?? "(null)") + "; esperada=" + GoogleClientId + ". JWT não foi exibido.");
                    }
                    return TokenState.WrongAudience;
                }

                if (!root.TryGetProperty("exp", out var expiryElement) ||
                    !expiryElement.TryGetInt64(out expiry) || expiry <= 0)
                    return TokenState.MissingExpiry;

                if (expiry <= DateTimeOffset.UtcNow.ToUnixTimeSeconds())
                    return TokenState.Expired;

                return TokenState.Valid;
            }
            catch (Exception error)
            {
                token = string.Empty;
                expiry = 0;
                _instance?.Log.LogError("[UserMods Auth] ERRO LENDO TOKEN: " + error.GetType().Name);
                return TokenState.ReadError;
            }
        }

        private static void ReportProblem(TokenState state)
        {
            var message = state switch
            {
                TokenState.Missing => "sem login da conta Innersloth salvo no app.",
                TokenState.Malformed => "token malformado: formato JWT incorreto.",
                TokenState.WrongIssuer => "emissor incorreto: esperado accounts.google.com.",
                TokenState.WrongAudience => "AUDIENCE INCORRETA: token emitido para outro cliente Google.",
                TokenState.MissingExpiry => "token sem validade exp (exp) reconhecível.",
                TokenState.Expired => "TOKEN EXPIRADO: entre novamente pela página da Innersloth.",
                TokenState.ReadError => "não foi possível ler ou interpretar o arquivo do token.",
                _ => string.Empty
            };

            if (message.Length == 0 || message == _lastReportedProblem)
                return;

            _lastReportedProblem = message;
            AuthLog("ERROR", "FALHA IDENTIFICADA: " + message);
        }

        private static bool DeliverToken(ref string __result)
        {
            var state = ReadToken(out var token, out var expiry);
            if (state != TokenState.Valid)
            {
                ReportProblem(state);
                if (state != TokenState.Missing)
                {
                    __result = string.Empty;
                    return false;
                }
                return true;
            }

            __result = token;
            _lastReportedProblem = null;
            AuthLog("INFO", "Token local validado e entregue ao cliente Google Play Games; JWT omitido. Expira às " +
                    DateTimeOffset.FromUnixTimeSeconds(expiry).ToLocalTime().ToString("HH:mm") + ".");
            return false;
        }

        private static bool ReportAuthenticated(ref bool __result)
        {
            var state = ReadToken(out _, out _);
            if (state != TokenState.Valid)
            {
                ReportProblem(state);
                return true;
            }

            __result = true;
            _lastReportedProblem = null;
            AuthLog("INFO", "IsAuthenticated respondido como true usando token local validado.");
            return false;
        }

        private static bool RespondAuthenticate(object[] __args)
        {
            var state = ReadToken(out _, out _);
            if (state != TokenState.Valid)
            {
                ReportProblem(state);
                AuthLog("WARN", "LOGIN NATIVO LIBERADO: token local em estado " + state + ".");
                _instance?.Log.LogError("[UserMods Auth][DIAGNÓSTICO GPGS] Se o Android registrar SignInRequest status code 17 / SIGN_IN_FAILED: significa que o Google Play Games falhou ao autenticar a conta. Esse código, sozinho, NÃO informa a causa raiz. Verifique conta Google selecionada no Play Games, Google Play Services atualizado/conectado, configuração OAuth (nome do pacote + SHA-1 do certificado) e autorização do app no projeto Google Cloud. O status 17 vem do serviço Google Play, não do servidor Innersloth. Consulte as linhas [UserMods Auth] anteriores para ver se o JWT foi encontrado/validado e se os hooks AndroidClient foram instalados.");
                return true;
            }

            if (_authenticateAnswered)
            {
                _instance?.Log.LogInfo("[account] Authenticate repetido depois do sucesso; ignorando a repetição.");
                return false;
            }

            try
            {
                // The callback can be a regular .NET delegate or an IL2CPP wrapper.
                // Reflection keeps this bridge independent from a particular
                // GooglePlayGames package version.
                var callback = (__args ?? Array.Empty<object>())
                    .FirstOrDefault(argument =>
                        argument != null &&
                        argument.GetType().GetMethod("Invoke",
                            BindingFlags.Public | BindingFlags.Instance) != null);

                if (callback == null)
                {
                    _instance?.Log.LogError("[UserMods Auth] FALHA: Authenticate interceptado sem callback compatível; o fluxo nativo será tentado.");
                    return true;
                }

                var invoke = callback.GetType().GetMethod("Invoke",
                    BindingFlags.Public | BindingFlags.Instance);
                var parameters = invoke?.GetParameters();
                if (invoke == null || parameters == null || parameters.Length != 1)
                {
                    _instance?.Log.LogError("[UserMods Auth] FALHA: assinatura do callback Authenticate não reconhecida; o fluxo nativo será tentado.");
                    return true;
                }

                var parameterType = parameters[0].ParameterType;
                AuthLog("INFO", "Callback de Authenticate reconhecido: " +
                    callback.GetType().FullName + " -> " + parameterType.FullName);
                object success;
                if (parameterType.IsEnum)
                    success = Enum.Parse(parameterType, "Success", ignoreCase: true);
                else if (parameterType == typeof(int))
                    success = 0;
                else
                    success = Activator.CreateInstance(parameterType)
                              ?? throw new InvalidOperationException("Não foi possível criar o resultado de autenticação.");

                invoke.Invoke(callback, new[] { success });
                _authenticateAnswered = true;
                AuthLog("INFO", "Authenticate concluído pela ponte; login nativo do Google ignorado.");
                return false;
            }
            catch (Exception error)
            {
                AuthLog("ERROR", "FALHA ao responder Authenticate: " +
                        (error.InnerException?.GetType().Name ?? error.GetType().Name));
                _instance?.Log.LogError("[UserMods Auth][DIAGNÓSTICO GPGS] A ponte não concluiu Authenticate e o fluxo nativo poderá ser executado. Se aparecer status 17 (SIGN_IN_FAILED), é uma falha de autenticação do Google Play Games; confira conta Google, Play Services e configuração OAuth (package name/SHA-1). Isso não prova falha da conta Innersloth.");
                return true;
            }
        }

        private static void DiagnoseGoogleAuthCallback(object[] __args)
        {
            if (__args == null || __args.Length == 0)
                return;

            foreach (var result in __args)
            {
                if (result == null) continue;
                try
                {
                    var type = result.GetType();
                    var numericCode = -1;
                    if (type.IsEnum)
                        numericCode = Convert.ToInt32(result, CultureInfo.InvariantCulture);
                    else if (result is int intCode)
                        numericCode = intCode;

                    var details = new StringBuilder();
                    details.Append("tipo=").Append(type.FullName)
                        .Append("; valor=").Append(result)
                        .Append("; código=").Append(numericCode);

                    const BindingFlags flags = BindingFlags.Public | BindingFlags.NonPublic |
                                               BindingFlags.Instance;
                    foreach (var member in type.GetMembers(flags))
                    {
                        try
                        {
                            object? value = null;
                            if (member is PropertyInfo property && property.GetIndexParameters().Length == 0 &&
                                property.GetGetMethod(true) != null)
                                value = property.GetValue(result);
                            else if (member is FieldInfo field)
                                value = field.GetValue(result);
                            if (value == null || value is Delegate) continue;

                            var memberType = value.GetType();
                            if (memberType.IsPrimitive || memberType.IsEnum || value is string)
                                details.Append("; ").Append(member.Name).Append('=').Append(value);
                            else if (value is Exception exception)
                                details.Append("; ").Append(member.Name).Append('=')
                                    .Append(exception.GetType().Name).Append(": ").Append(exception.Message);
                        }
                        catch { }
                    }

                    AuthLog("INFO", "[CALLBACK GOOGLE] " + details);

                    if (numericCode == 17)
                    {
                        AuthLog("ERROR", "ERRO 17 CONFIRMADO: SIGN_IN_FAILED.");
                        _instance?.Log.LogError("[UserMods Auth] CAUSA: o status 17, isoladamente, não contém a causa raiz. O callback não forneceu um motivo mais específico; não é possível afirmar que seja OAuth, SHA-1 ou conta Google sem evidência adicional.");
                        AuthLog("ERROR", "INVESTIGAÇÃO: use os campos acima. Se não houver detalhe adicional, verificar configuração OAuth do app (package name + SHA-1 do certificado usado para assinar este APK), cliente OAuth Android correto, conta selecionada e estado do Google Play Services.");
                    }
                }
                catch (Exception error)
                {
                    _instance?.Log.LogWarning("[UserMods Auth] Não foi possível interpretar o callback Google: " + error.GetType().Name);
                }
            }
        }

        private static void MarkFullAccount()
        {
            if (ReadToken(out _, out _) != TokenState.Valid)
                return;

            try
            {
                var dataManager = AccessTools.TypeByName("AmongUs.Data.DataManager");
                var playerProperty = dataManager == null ? null : AccessTools.Property(dataManager, "Player");
                var player = playerProperty?.GetValue(null);
                if (player == null)
                    return;

                var playerType = player.GetType();
                var accountProperty = AccessTools.Property(playerType, "Account") ??
                                      AccessTools.Property(playerType, "account");
                var account = accountProperty?.GetValue(player);
                if (account == null)
                    return;

                var statusProperty = AccessTools.Property(account.GetType(), "LoginStatus");
                if (statusProperty == null)
                    return;

                var currentStatus = Convert.ToInt32(statusProperty.GetValue(account));
                AuthLog("INFO", "LoginStatus após OnGoogleAuthenticated: " + currentStatus);
                // EriMods changes only the temporary-account state (3) to full-account (1).
                if (currentStatus == 3)
                {
                    statusProperty.SetValue(account, Enum.ToObject(statusProperty.PropertyType, 1));
                    _instance?.Log.LogInfo("[account] LoginStatus temporário convertido para conta completa.");
                }
            }
            catch (Exception error)
            {
                _instance?.Log.LogWarning("[account] não consegui ajustar LoginStatus: " + error.GetType().Name);
            }
        }
    }
}
