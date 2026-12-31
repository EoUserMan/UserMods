import 'dart:async';
import 'dart:convert';
import 'dart:io';

class SupabaseApiException implements Exception {
  const SupabaseApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class SupabaseApi {
  SupabaseApi._();

  static const String projectUrl = 'https://esbykzqgrdfpivanbzui.supabase.co';
  static const String publishableKey = 'sb_publishable_AMU5ct0hMPXfqTHbNEjzNw_pGHaq2VU';

  static Future<Map<String, dynamic>> linkGameAccount({
    required String googleIdToken,
    required String friendCode,
    required String displayName,
  }) {
    return _post(
      'link-game-account',
      googleIdToken,
      {
        'friendCode': friendCode,
        'displayName': displayName,
      },
    );
  }

  static Future<Map<String, dynamic>> community({
    required String googleIdToken,
    required String action,
    Map<String, dynamic>? body,
  }) {
    return _post(
      'usermods-community',
      googleIdToken,
      <String, dynamic>{'action': action, ...?body},
    );
  }

  static Future<Map<String, dynamic>> _post(
    String functionName,
    String googleIdToken,
    Map<String, dynamic> body,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final uri = Uri.parse('$projectUrl/functions/v1/$functionName');
      final request = await client.postUrl(uri).timeout(
            const Duration(seconds: 12),
          );
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.contentTypeHeader, 'application/json')
        ..set('apikey', publishableKey)
        ..set(HttpHeaders.authorizationHeader, 'Bearer $googleIdToken');
      request.write(jsonEncode(body));

      final response = await request.close().timeout(
            const Duration(seconds: 15),
          );
      final responseText = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));

      dynamic decoded;
      try {
        decoded = responseText.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(responseText);
      } catch (_) {
        decoded = <String, dynamic>{};
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map
            ? decoded['error']?.toString()
            : null;
        throw SupabaseApiException(
          message?.isNotEmpty == true
              ? message!
              : 'Supabase respondeu HTTP ' + response.statusCode.toString() + '.',
          statusCode: response.statusCode,
        );
      }

      if (decoded is! Map) {
        throw const SupabaseApiException('Resposta inválida do Supabase.');
      }
      return Map<String, dynamic>.from(decoded);
    } on TimeoutException {
      throw const SupabaseApiException(
        'O Supabase demorou para responder. Verifique a conexão e tente novamente.',
      );
    } on SocketException {
      throw const SupabaseApiException(
        'Sem conexão com o Supabase. Verifique a internet e tente novamente.',
      );
    } finally {
      client.close(force: true);
    }
  }
}
