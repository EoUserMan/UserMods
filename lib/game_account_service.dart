import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'supabase_api.dart';

class GameAccount {
  const GameAccount({
    required this.token,
    required this.name,
    required this.subject,
    required this.expiresAt,
  });

  final String token;
  final String name;
  final String subject;
  final DateTime expiresAt;

  bool get isValid =>
      expiresAt.isAfter(DateTime.now().add(const Duration(minutes: 2)));
}

/// Login oficial do Among Us via accounts.innersloth.com.
/// Não cria conta UserMods: a sessão Google pertence ao jogo e fica local.
class GameAccountService {
  GameAccountService._();

  static const MethodChannel _bridge =
      MethodChannel('com.eouser.usermods/among');
  static const FlutterSecureStorage _secure = FlutterSecureStorage();

  static const String googleClientId =
      '229679017402-kjalm0imngijq5q4vhesmsvqqgm2h5t7.apps.googleusercontent.com';

  static const String _tokenKey = 'among_us_google_id_token';
  static const String _subjectKey = 'among_us_google_subject';
  static const String _nameKey = 'among_us_google_name';
  static const String _expiryKey = 'among_us_google_expiry';
  static const String _friendCodeKey = 'usermods_linked_friend_code';
  static const String _friendCodeSubjectKey = 'usermods_linked_friend_code_subject';
  static const String _roleKey = 'usermods_account_role';
  static const String _playAfterLoginKey = 'among_us_play_after_login_at';

  static Future<GameAccount?> load() async {
    final token = await _secure.read(key: _tokenKey);
    if (token == null || token.isEmpty) return null;

    try {
      final claims = _readJwtClaims(token);
      final expiry = DateTime.fromMillisecondsSinceEpoch(
        (claims['exp'] as num).toInt() * 1000,
      );
      final subject = claims['sub']?.toString() ?? '';
      if (subject.isEmpty || !expiry.isAfter(DateTime.now())) {
        await _secure.delete(key: _tokenKey);
        return null;
      }
      return GameAccount(
        token: token,
        name: await _secure.read(key: _nameKey) ?? '',
        subject: subject,
        expiresAt: expiry,
      );
    } catch (_) {
      await _secure.delete(key: _tokenKey);
      return null;
    }
  }

  static Future<String?> rememberedSubject() =>
      _secure.read(key: _subjectKey);

  static Future<String?> linkedFriendCode() async {
    final account = await load();
    if (account == null) return null;
    final subject = await _secure.read(key: _friendCodeSubjectKey);
    if (subject != account.subject) return null;
    final code = await _secure.read(key: _friendCodeKey);
    return code == null || code.trim().isEmpty ? null : code;
  }

  static Future<String> accountRole() async {
    final account = await load();
    if (account == null) return 'guest';
    final subject = await _secure.read(key: _friendCodeSubjectKey);
    if (subject != account.subject) return 'unlinked';
    return await _secure.read(key: _roleKey) ?? 'user';
  }

  static Future<Map<String, dynamic>> linkFriendCode(String friendCode) async {
    final account = await load();
    if (account == null || !account.isValid) {
      throw const SupabaseApiException(
        'Entre primeiro pelo login oficial da Innersloth.',
      );
    }
    final cleanCode = friendCode.trim();
    if (!RegExp(r'^[^#\s]{1,32}#[0-9]{4,8}
    final opened = await _bridge.invokeMethod<bool>('openGameLogin', {
      'loginHint': loginHint,
    }) ?? false;
    if (!opened) {
      throw PlatformException(
        code: 'LOGIN_BROWSER_UNAVAILABLE',
        message: 'Não foi possível abrir o navegador para o login oficial.',
      );
    }
  }

  static Future<String?> consumeLoginCallback() =>
      _bridge.invokeMethod<String>('consumeGameLoginCallback');

  static Future<GameAccount> acceptLoginCallback(String rawValue) async {
    final url = _extractOfficialUrl(rawValue);
    if (url.path == '/merge-error') {
      throw const FormatException(
        'Esta conta Google ainda não possui uma conta Among Us vinculada.',
      );
    }

    final store = url.queryParameters['store'];
    final token = url.queryParameters['token'];
    if (store != null && store != 'google') {
      throw const FormatException('O site retornou um login que não é Google.');
    }
    if (token == null || token.isEmpty || token.length > 12000) {
      throw const FormatException(
        'O site não retornou um token de login válido.',
      );
    }

    // Primeiro valida a estrutura do JWT; depois confirma o token nos servidores
    // do Google, em vez de confiar apenas nos campos decodificados localmente.
    final localClaims = _readJwtClaims(token);
    final verifiedClaims = await _verifyWithGoogle(token);

    final subject = verifiedClaims['sub']?.toString() ?? '';
    final name = verifiedClaims['name']?.toString() ??
        localClaims['name']?.toString() ??
        '';
    final expirySeconds =
        int.tryParse(verifiedClaims['exp']?.toString() ?? '') ??
        (localClaims['exp'] as num?)?.toInt() ??
        0;

    if (subject.isEmpty || expirySeconds <= 0) {
      throw const FormatException('O Google não confirmou a identidade da conta.');
    }

    final expiry = DateTime.fromMillisecondsSinceEpoch(expirySeconds * 1000);
    if (!expiry.isAfter(DateTime.now().add(const Duration(minutes: 2)))) {
      throw const FormatException('O login recebido já está expirado.');
    }

    await _secure.write(key: _tokenKey, value: token);
    await _secure.write(key: _subjectKey, value: subject);
    await _secure.write(key: _nameKey, value: name);
    await _secure.write(key: _expiryKey, value: expiry.toIso8601String());

    return GameAccount(
      token: token,
      name: name,
      subject: subject,
      expiresAt: expiry,
    );
  }

  static Uri _extractOfficialUrl(String rawValue) {
    final cleaned = rawValue.trim();
    final match = RegExp(r'https://accounts\.innersloth\.com/[^\s<>"]*')
        .firstMatch(cleaned);
    final candidate = (match?.group(0) ?? cleaned)
        .replaceAll(RegExp(r'[),.;]+$'), '');
    final uri = Uri.tryParse(candidate);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.toLowerCase() != 'accounts.innersloth.com') {
      throw const FormatException(
        'O retorno não veio do domínio oficial da Innersloth.',
      );
    }
    return uri;
  }

  static Map<String, dynamic> _readJwtClaims(String token) {
    final parts = token.split('.');
    if (parts.length != 3) {
      throw const FormatException('O token retornado não é um JWT válido.');
    }
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final claims = jsonDecode(payload);
    if (claims is! Map) {
      throw const FormatException('Os dados do token são inválidos.');
    }
    final result = Map<String, dynamic>.from(claims);
    final issuer = result['iss']?.toString();
    if (issuer != 'accounts.google.com' &&
        issuer != 'https://accounts.google.com') {
      throw const FormatException('O emissor do token não é o Google.');
    }
    if (result['aud']?.toString() != googleClientId) {
      throw const FormatException(
        'O token não foi emitido para o cliente do Among Us.',
      );
    }
    return result;
  }

  static Future<Map<String, dynamic>> _verifyWithGoogle(String token) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final uri = Uri.https(
        'oauth2.googleapis.com',
        '/tokeninfo',
        {'id_token': token},
      );
      final request = await client.getUrl(uri).timeout(
            const Duration(seconds: 12),
          );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(
            const Duration(seconds: 12),
          );
      final body = await response.transform(utf8.decoder).join().timeout(
            const Duration(seconds: 12),
          );
      if (response.statusCode != HttpStatus.ok) {
        throw const FormatException('O Google recusou o token de login.');
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException('Resposta de validação do Google inválida.');
      }
      final claims = Map<String, dynamic>.from(decoded);
      final issuer = claims['iss']?.toString();
      final expiry = int.tryParse(claims['exp']?.toString() ?? '') ?? 0;
      if (claims['aud']?.toString() != googleClientId ||
          (issuer != 'accounts.google.com' &&
              issuer != 'https://accounts.google.com') ||
          (claims['sub']?.toString().isEmpty ?? true) ||
          expiry <= DateTime.now().millisecondsSinceEpoch ~/ 1000) {
        throw const FormatException('O Google não confirmou este login.');
      }
      return claims;
    } on TimeoutException {
      throw const FormatException(
        'O Google demorou para validar o login. Tente novamente.',
      );
    } on SocketException {
      throw const FormatException(
        'Sem conexão para validar o login com o Google.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static Future<bool> inspectGame() async {
    final info = await _bridge.invokeMapMethod<String, dynamic>('inspect');
    return info?['installed'] == true;
  }

  static Future<void> launchGame() async {
    final launched = await _bridge.invokeMethod<bool>('launch') ?? false;
    if (!launched) {
      throw PlatformException(
        code: 'GAME_LAUNCH_FAILED',
        message: 'Não foi possível abrir o Among Us.',
      );
    }
  }

  static Future<void> markPlayAfterLogin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _playAfterLoginKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  static Future<bool> consumePlayAfterLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final requestedAt = prefs.getInt(_playAfterLoginKey);
    await prefs.remove(_playAfterLoginKey);
    if (requestedAt == null) return false;
    return DateTime.now().millisecondsSinceEpoch - requestedAt <
        const Duration(minutes: 15).inMilliseconds;
  }

  static Future<void> forgetLocalLogin() async {
    await _secure.delete(key: _tokenKey);
    await _secure.delete(key: _expiryKey);
    await _secure.delete(key: _friendCodeKey);
    await _secure.delete(key: _friendCodeSubjectKey);
    await _secure.delete(key: _roleKey);
    // Mantém o subject e o nome para que o próximo login retorne à mesma conta.
  }
}
).hasMatch(cleanCode)) {
      throw const SupabaseApiException(
        'Friend Code inválido. Use o formato Nome#1234.',
      );
    }

    final result = await SupabaseApi.linkGameAccount(
      googleIdToken: account.token,
      friendCode: cleanCode,
      displayName: account.name,
    );
    final profile = result['profile'];
    if (profile is! Map) {
      throw const SupabaseApiException(
        'O servidor não retornou a identidade vinculada.',
      );
    }
    final linkedCode = profile['friendCode']?.toString() ?? cleanCode;
    final role = profile['role']?.toString() ?? 'user';
    await _secure.write(key: _friendCodeKey, value: linkedCode);
    await _secure.write(key: _friendCodeSubjectKey, value: account.subject);
    await _secure.write(key: _roleKey, value: role);
    return Map<String, dynamic>.from(profile);
  }

  static Future<Map<String, dynamic>> communityRequest(
    String action, {
    Map<String, dynamic>? body,
  }) async {
    final account = await load();
    if (account == null || !account.isValid) {
      throw const SupabaseApiException(
        'Seu login Google expirou. Toque em JOGAR e entre novamente.',
        statusCode: 401,
      );
    }
    if (await linkedFriendCode() == null) {
      throw const SupabaseApiException(
        'Vincule seu Friend Code para usar a comunidade.',
        statusCode: 409,
      );
    }
    return SupabaseApi.community(
      googleIdToken: account.token,
      action: action,
      body: body,
    );
  }

  static Future<void> openLogin({String? loginHint}) async {
    final opened = await _bridge.invokeMethod<bool>('openGameLogin', {
      'loginHint': loginHint,
    }) ?? false;
    if (!opened) {
      throw PlatformException(
        code: 'LOGIN_BROWSER_UNAVAILABLE',
        message: 'Não foi possível abrir o navegador para o login oficial.',
      );
    }
  }

  static Future<String?> consumeLoginCallback() =>
      _bridge.invokeMethod<String>('consumeGameLoginCallback');

  static Future<GameAccount> acceptLoginCallback(String rawValue) async {
    final url = _extractOfficialUrl(rawValue);
    if (url.path == '/merge-error') {
      throw const FormatException(
        'Esta conta Google ainda não possui uma conta Among Us vinculada.',
      );
    }

    final store = url.queryParameters['store'];
    final token = url.queryParameters['token'];
    if (store != null && store != 'google') {
      throw const FormatException('O site retornou um login que não é Google.');
    }
    if (token == null || token.isEmpty || token.length > 12000) {
      throw const FormatException(
        'O site não retornou um token de login válido.',
      );
    }

    // Primeiro valida a estrutura do JWT; depois confirma o token nos servidores
    // do Google, em vez de confiar apenas nos campos decodificados localmente.
    final localClaims = _readJwtClaims(token);
    final verifiedClaims = await _verifyWithGoogle(token);

    final subject = verifiedClaims['sub']?.toString() ?? '';
    final name = verifiedClaims['name']?.toString() ??
        localClaims['name']?.toString() ??
        '';
    final expirySeconds =
        int.tryParse(verifiedClaims['exp']?.toString() ?? '') ??
        (localClaims['exp'] as num?)?.toInt() ??
        0;

    if (subject.isEmpty || expirySeconds <= 0) {
      throw const FormatException('O Google não confirmou a identidade da conta.');
    }

    final expiry = DateTime.fromMillisecondsSinceEpoch(expirySeconds * 1000);
    if (!expiry.isAfter(DateTime.now().add(const Duration(minutes: 2)))) {
      throw const FormatException('O login recebido já está expirado.');
    }

    await _secure.write(key: _tokenKey, value: token);
    await _secure.write(key: _subjectKey, value: subject);
    await _secure.write(key: _nameKey, value: name);
    await _secure.write(key: _expiryKey, value: expiry.toIso8601String());

    return GameAccount(
      token: token,
      name: name,
      subject: subject,
      expiresAt: expiry,
    );
  }

  static Uri _extractOfficialUrl(String rawValue) {
    final cleaned = rawValue.trim();
    final match = RegExp(r'https://accounts\.innersloth\.com/[^\s<>"]*')
        .firstMatch(cleaned);
    final candidate = (match?.group(0) ?? cleaned)
        .replaceAll(RegExp(r'[),.;]+$'), '');
    final uri = Uri.tryParse(candidate);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.toLowerCase() != 'accounts.innersloth.com') {
      throw const FormatException(
        'O retorno não veio do domínio oficial da Innersloth.',
      );
    }
    return uri;
  }

  static Map<String, dynamic> _readJwtClaims(String token) {
    final parts = token.split('.');
    if (parts.length != 3) {
      throw const FormatException('O token retornado não é um JWT válido.');
    }
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final claims = jsonDecode(payload);
    if (claims is! Map) {
      throw const FormatException('Os dados do token são inválidos.');
    }
    final result = Map<String, dynamic>.from(claims);
    final issuer = result['iss']?.toString();
    if (issuer != 'accounts.google.com' &&
        issuer != 'https://accounts.google.com') {
      throw const FormatException('O emissor do token não é o Google.');
    }
    if (result['aud']?.toString() != googleClientId) {
      throw const FormatException(
        'O token não foi emitido para o cliente do Among Us.',
      );
    }
    return result;
  }

  static Future<Map<String, dynamic>> _verifyWithGoogle(String token) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final uri = Uri.https(
        'oauth2.googleapis.com',
        '/tokeninfo',
        {'id_token': token},
      );
      final request = await client.getUrl(uri).timeout(
            const Duration(seconds: 12),
          );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(
            const Duration(seconds: 12),
          );
      final body = await response.transform(utf8.decoder).join().timeout(
            const Duration(seconds: 12),
          );
      if (response.statusCode != HttpStatus.ok) {
        throw const FormatException('O Google recusou o token de login.');
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException('Resposta de validação do Google inválida.');
      }
      final claims = Map<String, dynamic>.from(decoded);
      final issuer = claims['iss']?.toString();
      final expiry = int.tryParse(claims['exp']?.toString() ?? '') ?? 0;
      if (claims['aud']?.toString() != googleClientId ||
          (issuer != 'accounts.google.com' &&
              issuer != 'https://accounts.google.com') ||
          (claims['sub']?.toString().isEmpty ?? true) ||
          expiry <= DateTime.now().millisecondsSinceEpoch ~/ 1000) {
        throw const FormatException('O Google não confirmou este login.');
      }
      return claims;
    } on TimeoutException {
      throw const FormatException(
        'O Google demorou para validar o login. Tente novamente.',
      );
    } on SocketException {
      throw const FormatException(
        'Sem conexão para validar o login com o Google.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static Future<bool> inspectGame() async {
    final info = await _bridge.invokeMapMethod<String, dynamic>('inspect');
    return info?['installed'] == true;
  }

  static Future<void> launchGame() async {
    final launched = await _bridge.invokeMethod<bool>('launch') ?? false;
    if (!launched) {
      throw PlatformException(
        code: 'GAME_LAUNCH_FAILED',
        message: 'Não foi possível abrir o Among Us.',
      );
    }
  }

  static Future<void> markPlayAfterLogin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _playAfterLoginKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  static Future<bool> consumePlayAfterLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final requestedAt = prefs.getInt(_playAfterLoginKey);
    await prefs.remove(_playAfterLoginKey);
    if (requestedAt == null) return false;
    return DateTime.now().millisecondsSinceEpoch - requestedAt <
        const Duration(minutes: 15).inMilliseconds;
  }

  static Future<void> forgetLocalLogin() async {
    await _secure.delete(key: _tokenKey);
    await _secure.delete(key: _expiryKey);
    await _secure.delete(key: _friendCodeKey);
    await _secure.delete(key: _friendCodeSubjectKey);
    await _secure.delete(key: _roleKey);
    // Mantém o subject e o nome para que o próximo login retorne à mesma conta.
  }
}
