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
using Il2CppInterop.Runtime.Injection;
using UnityEngine;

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
            InstallInGameLogOverlay();

            Log.LogInfo("[UserMods Auth] === DIAGNÓSTICO DE AUTENTICAÇÃO INICIADO ===");
            Log.LogInfo("[UserMods Auth] Plugin carregado: SIM");
            InstallBirthDateBridge(harmony);

            try
            {
                _tokenPath = Path.Combine(PrivateFilesDirectory(), TokenFileName);
                Log.LogInfo("[UserMods Auth] Diretório privado resolvido: " + Path.GetDirectoryName(_tokenPath));
                Log.LogInfo("[UserMods Auth] Arquivo de token encontrado: " + (File.Exists(_tokenPath) ? "SIM" : "NÃO"));
            }
            catch (Exception error)
            {
                Log.LogError("[UserMods Auth] FALHA: não foi possível localizar o diretório privado: " + error.GetType().Name);
            }

            var playGames = AccessTools.TypeByName("GooglePlayGames.PlayGamesPlatform");
            if (playGames == null)
            {
                Log.LogWarning("[account] PlayGamesPlatform não foi encontrado no jogo; login por token indisponível.");
                return;
            }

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

            // EOSManager in this Among Us build calls AndroidClient directly
            // (visible in the game's stack trace), bypassing the platform facade.
            // Patch the concrete client too, otherwise the native Google sign-in
            // still runs and can fail with GmsClient status 17.
            var androidClient = AccessTools.TypeByName("GooglePlayGames.Android.AndroidClient");
            if (androidClient == null)
            {
                _instance?.Log.LogError("[UserMods Auth] FALHA: AndroidClient não encontrado; o login nativo pode continuar sem a ponte.");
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
                InstallPrefix(harmony, eosManager,
                    method => method.Name == "StartInitialLoginFlow",
                    nameof(MarkFullAccount), "EOSManager.StartInitialLoginFlow");
            }
            else
            {
                Log.LogWarning("[account] EOSManager não foi encontrado; não foi possível aplicar o ajuste de LoginStatus.");
            }
        }



        private static void InstallInGameLogOverlay()
        {
            try
            {
                ClassInjector.RegisterTypeInIl2Cpp<InGameLogOverlay>();
                var host = new GameObject("UserMods-InGame-Log-Overlay");
                UnityEngine.Object.DontDestroyOnLoad(host);
                host.AddComponent<InGameLogOverlay>();
                _instance?.Log.LogInfo("[UserMods Logs] Botão de logs inicializado; disponível no menu e nas salas.");
            }
            catch (Exception error)
            {
                _instance?.Log.LogError("[UserMods Logs] Não foi possível iniciar o botão de logs: " + error.GetType().Name);
            }
        }

        // IL2CPP overlay: remains alive across scene changes, so the same button
        // is available on the main menu, in lobbies, and during a match.
        public sealed class InGameLogOverlay : MonoBehaviour
        {
            private readonly System.Collections.Generic.List<string> _lines = new();
            private bool _isOpen;
            private float _nextFileRead;
            private int _lastFileLineCount;
            private string? _logFile;
            private Rect _panelRect;
            private float _copyFeedbackUntil;

            public InGameLogOverlay(IntPtr ptr) : base(ptr) { }

            private void Start()
            {
                Application.logMessageReceived += OnUnityLog;
                _panelRect = new Rect(12, 60, Math.Min(560, Screen.width - 24), Math.Min(420, Screen.height - 80));
                AddLine("[UserMods Logs] Painel iniciado.");
                AddLine("[UserMods Logs] Botão disponível no menu principal e dentro das salas.");
            }

            private void OnDestroy()
            {
                Application.logMessageReceived -= OnUnityLog;
            }

            private void OnUnityLog(string condition, string stackTrace, LogType type)
            {
                AddLine("[" + type + "] " + condition);
            }

            private void AddLine(string line)
            {
                if (string.IsNullOrWhiteSpace(line)) return;
                // Never expose JWT-shaped credentials in the on-screen log viewer.
                line = System.Text.RegularExpressions.Regex.Replace(
                    line, @"(?<![A-Za-z0-9_-])[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{10,}(?![A-Za-z0-9_-])",
                    "[TOKEN REDACTED]");
                lock (_lines)
                {
                    _lines.Add(line);
                    if (_lines.Count > 300) _lines.RemoveRange(0, _lines.Count - 300);
                }
            }

            private void Update()
            {
                if (Time.unscaledTime < _nextFileRead) return;
                _nextFileRead = Time.unscaledTime + 1f;
                ReadBepInExLog();
            }

            private void ReadBepInExLog()
            {
                try
                {
                    if (string.IsNullOrEmpty(_logFile) || !File.Exists(_logFile))
                    {
                        var candidates = new[]
                        {
                            Path.Combine(Directory.GetCurrentDirectory(), "BepInEx", "LogOutput.log"),
                            Path.Combine(Application.persistentDataPath, "BepInEx", "LogOutput.log"),
                            Path.Combine(Directory.GetCurrentDirectory(), "LogOutput.log")
                        };
                        _logFile = candidates.FirstOrDefault(File.Exists);
                        if (string.IsNullOrEmpty(_logFile)) return;
                    }

                    var allLines = File.ReadAllLines(_logFile);
                    if (_lastFileLineCount > allLines.Length) _lastFileLineCount = 0;
                    var start = Math.Max(0, allLines.Length - 250);
                    if (_lastFileLineCount > start) start = _lastFileLineCount;
                    for (var i = start; i < allLines.Length; i++)
                        AddLine(allLines[i]);
                    _lastFileLineCount = allLines.Length;
                }
                catch (Exception error)
                {
                    AddLine("[UserMods Logs] Não foi possível ler LogOutput.log: " + error.GetType().Name);
                }
            }

            private void OnGUI()
            {
                const float buttonWidth = 104f;
                const float buttonHeight = 38f;
                var button = new Rect(Screen.width - buttonWidth - 14f, 14f, buttonWidth, buttonHeight);
                if (GUI.Button(button, "LOGS"))
                    _isOpen = !_isOpen;

                if (!_isOpen) return;

                var width = Math.Min(620f, Screen.width - 24f);
                var height = Math.Min(460f, Screen.height - 72f);
                _panelRect = new Rect((Screen.width - width) / 2f, (Screen.height - height) / 2f, width, height);
                GUI.Box(_panelRect, "UserMods - Logs");
                if (GUI.Button(new Rect(_panelRect.x + 10f, _panelRect.y + 8f, 132f, 26f), "COPIAR LOGS"))
                {
                    try
                    {
                        string allLogs;
                        lock (_lines)
                            allLogs = string.Join("\\n", _lines.ToArray());

                        GUIUtility.systemCopyBuffer = allLogs;
                        _copyFeedbackUntil = Time.unscaledTime + 2.5f;
                        AddLine("[UserMods Logs] Logs copiadas para a área de transferência.");
                    }
                    catch (Exception error)
                    {
                        AddLine("[UserMods Logs] Falha ao copiar logs: " + error.GetType().Name);
                    }
                }

                if (GUI.Button(new Rect(_panelRect.xMax - 34f, _panelRect.y + 8f, 26f, 24f), "X"))
                    _isOpen = false;

                if (Time.unscaledTime < _copyFeedbackUntil)
                    GUI.Label(new Rect(_panelRect.x + 150f, _panelRect.y + 12f, _panelRect.width - 195f, 20f), "Logs copiadas!");

                var snapshot = new string[0];
                lock (_lines)
                    snapshot = _lines.Skip(Math.Max(0, _lines.Count - 22)).ToArray();

                var lineHeight = 17f;
                var contentY = _panelRect.y + 42f;
                for (var i = 0; i < snapshot.Length; i++)
                {
                    var y = contentY + i * lineHeight;
                    if (y + lineHeight > _panelRect.yMax - 10f) break;
                    GUI.Label(new Rect(_panelRect.x + 10f, y, _panelRect.width - 20f, lineHeight), snapshot[i]);
                }
            }
        }

        private static void InstallBirthDateBridge(Harmony harmony)
        {
            try
            {
                var ageType = AppDomain.CurrentDomain.GetAssemblies()
                    .SelectMany(SafeGetTypes)
                    .FirstOrDefault(type => string.Equals(type.Name, "PlayerAgeData", StringComparison.Ordinal));
                if (ageType == null)
                {
                    _instance?.Log.LogWarning("[age] tipo PlayerAgeData não encontrado no carregamento inicial; integração não aplicada.");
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
                var property = type.GetProperties(flags).FirstOrDefault(item =>
                    item.Name.Equals("dateOfBirth", StringComparison.OrdinalIgnoreCase) && item.CanWrite);
                if (property != null)
                {
                    if (TryConvertBirthDate(birthDate.Value, property.PropertyType, out var value))
                    {
                        property.SetValue(instance, value);
                        _instance?.Log.LogInfo("[age] dataOfBirth aplicada ao PlayerAgeData a partir da data informada no UserMods.");
                        return;
                    }
                }

                var field = type.GetFields(flags).FirstOrDefault(item =>
                    item.Name.Equals("dateOfBirth", StringComparison.OrdinalIgnoreCase) && !item.IsInitOnly);
                if (field != null && TryConvertBirthDate(birthDate.Value, field.FieldType, out var fieldValue))
                {
                    field.SetValue(instance, fieldValue);
                    _instance?.Log.LogInfo("[age] dateOfBirth aplicada ao PlayerAgeData a partir da data informada no UserMods.");
                    return;
                }

                _instance?.Log.LogWarning("[age] PlayerAgeData existe, mas não encontrei membro gravável dateOfBirth compatível.");
            }
            catch (Exception error)
            {
                _instance?.Log.LogWarning("[age] não foi possível aplicar a data ao PlayerAgeData: " + error.GetType().Name);
            }
        }

        private static bool TryConvertBirthDate(DateTime date, Type targetType, out object value)
        {
            value = date;
            var actualType = Nullable.GetUnderlyingType(targetType) ?? targetType;
            if (actualType == typeof(DateTime)) { value = date; return true; }
            if (actualType == typeof(string)) { value = date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture); return true; }
            if (actualType == typeof(DateTimeOffset)) { value = new DateTimeOffset(date); return true; }
            return false;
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
                    _instance?.Log.LogError("[UserMods Auth] INTERCEPTAÇÃO NÃO INSTALADA: " + description + ".");
                    return;
                }

                harmony.Patch(target, prefix: new HarmonyMethod(prefix));
                _instance?.Log.LogInfo("[UserMods Auth] Interceptação instalada: " + description);
            }
            catch (Exception error)
            {
                _instance?.Log.LogError("[UserMods Auth] FALHA ao instalar interceptação " + description + ": " + error.GetType().Name);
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
                    return TokenState.WrongAudience;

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
            _instance?.Log.LogError("[UserMods Auth] FALHA IDENTIFICADA: " + message);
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
            _instance?.Log.LogInfo("[account] token Innersloth entregue ao Google Play Games do jogo (expira em " +
                                   DateTimeOffset.FromUnixTimeSeconds(expiry).ToLocalTime().ToString("HH:mm") + ").");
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
            return false;
        }

        private static bool RespondAuthenticate(object[] __args)
        {
            var state = ReadToken(out _, out _);
            if (state != TokenState.Valid)
            {
                ReportProblem(state);
                _instance?.Log.LogWarning("[UserMods Auth] Token ausente: liberando o fluxo original do Google Play Games. Se aparecer SignInRequest status 17, o Google Play Services não conseguiu conectar ao serviço de autenticação (GMS), e não é um erro de senha/conta Innersloth.");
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
                _instance?.Log.LogInfo("[UserMods Auth] Authenticate concluído pela ponte; login nativo do Google ignorado.");
                return false;
            }
            catch (Exception error)
            {
                _instance?.Log.LogError("[UserMods Auth] FALHA ao responder Authenticate: " +
                                        (error.InnerException?.GetType().Name ?? error.GetType().Name));
                return true;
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
