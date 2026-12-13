using System;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Text.Json;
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

        private static Plugin? _instance;
        private static string? _tokenPath;
        private static bool _authenticateAnswered;
        private static string? _lastReportedProblem;

        public override void Load()
        {
            _instance = this;
            var harmony = new Harmony(PluginId);

            try
            {
                _tokenPath = Path.Combine(PrivateFilesDirectory(), TokenFileName);
                Log.LogInfo("[account] ponte EriMods-style iniciado; arquivo privado localizado.");
            }
            catch (Exception error)
            {
                Log.LogError("[account] não consegui localizar a pasta privada do app: " + error.GetType().Name);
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
                          method.GetParameters().Any(parameter => HasInvokeMethod(parameter.ParameterType)),
                nameof(RespondAuthenticate), "PlayGamesPlatform.Authenticate(SignInInteractivity, …)");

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
                    _instance?.Log.LogWarning("[account] método não encontrado: " + description);
                    return;
                }

                harmony.Patch(target, prefix: new HarmonyMethod(prefix));
                _instance?.Log.LogInfo("[account] interceptação instalada: " + description);
            }
            catch (Exception error)
            {
                _instance?.Log.LogError("[account] falha ao interceptar " + description + ": " + error.GetType().Name);
            }
        }

        private enum TokenState
        {
            Missing,
            Invalid,
            Expired,
            Valid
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
                    return TokenState.Invalid;

                var payload = pieces[1].Replace('-', '+').Replace('_', '/');
                payload = payload.PadRight(payload.Length + ((4 - payload.Length % 4) % 4), '=');
                var json = Encoding.UTF8.GetString(Convert.FromBase64String(payload));

                using var document = JsonDocument.Parse(json);
                var root = document.RootElement;

                var issuer = root.TryGetProperty("iss", out var issuerElement)
                    ? issuerElement.GetString() : null;
                if (issuer != "accounts.google.com" && issuer != "https://accounts.google.com")
                    return TokenState.Invalid;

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
                    return TokenState.Invalid;

                if (!root.TryGetProperty("exp", out var expiryElement) ||
                    !expiryElement.TryGetInt64(out expiry) || expiry <= 0)
                    return TokenState.Invalid;

                if (expiry <= DateTimeOffset.UtcNow.ToUnixTimeSeconds())
                    return TokenState.Expired;

                return TokenState.Valid;
            }
            catch
            {
                token = string.Empty;
                expiry = 0;
                return TokenState.Invalid;
            }
        }

        private static void ReportProblem(TokenState state)
        {
            var message = state switch
            {
                TokenState.Missing => "sem login da conta Innersloth salvo no app.",
                TokenState.Invalid => "arquivo do login inválido; entre novamente pela página da Innersloth.",
                TokenState.Expired => "token expirado; entre novamente pela página da Innersloth.",
                _ => string.Empty
            };

            if (message.Length == 0 || message == _lastReportedProblem)
                return;

            _lastReportedProblem = message;
            _instance?.Log.LogWarning("[account] " + message);
        }

        private static bool DeliverToken(ref string __result)
        {
            var state = ReadToken(out var token, out var expiry);
            if (state != TokenState.Valid)
            {
                ReportProblem(state);
                if (state == TokenState.Expired || state == TokenState.Invalid)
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
                    _instance?.Log.LogWarning("[account] Authenticate recebido sem callback; mantendo o fluxo original.");
                    return true;
                }

                var invoke = callback.GetType().GetMethod("Invoke",
                    BindingFlags.Public | BindingFlags.Instance);
                var parameters = invoke?.GetParameters();
                if (invoke == null || parameters == null || parameters.Length != 1)
                {
                    _instance?.Log.LogWarning("[account] callback Authenticate com assinatura desconhecida; mantendo o fluxo original.");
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
                _instance?.Log.LogInfo("[account] Authenticate respondido como sucesso usando o login Innersloth salvo (sem iniciar outro login Play Games).");
                return false;
            }
            catch (Exception error)
            {
                _instance?.Log.LogError("[account] não consegui responder ao Authenticate: " +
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
