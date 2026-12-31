import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  static const _expiryKey = 'innersloth_session_expiry_epoch';
  static const _sessionKey = 'innersloth_google_play_session';
  static const MethodChannel _game = MethodChannel('com.eouser.usermods/amongus');
  static const MethodChannel _share = MethodChannel('com.eouser.usermods/share');
  static const EventChannel _shareEvents = EventChannel('com.eouser.usermods/share/events');
  static final Uri _accountUri = Uri.parse('https://accounts.innersloth.com/');
  static const FlutterSecureStorage _secure = FlutterSecureStorage();

  Timer? _ticker;
  StreamSubscription<dynamic>? _subscription;
  DateTime? _expiresAt;
  Duration _remaining = Duration.zero;
  bool _loading = true;
  bool _checkingGame = false;
  bool _gameInstalled = false;
  String? _version;
  String _message = 'Nenhuma sessão foi importada neste aparelho.';

  @override
  void initState() {
    super.initState();
    _restore();
    _receivePendingShare();
    _subscription = _shareEvents.receiveBroadcastStream().listen(
      (value) {
        if (value is String && value.trim().isNotEmpty) _acceptLink(value);
      },
      onError: (_) {
        if (mounted) setState(() => _message = 'Falha ao receber o compartilhamento do Android.');
      },
    );
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _checkGame();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seconds = prefs.getInt(_expiryKey);
      final saved = await _secure.read(key: _sessionKey);
      if (saved != null && saved.isNotEmpty && seconds != null) {
        _expiresAt = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
        _tick();
      }
    } catch (_) {
      _message = 'Não foi possível acessar o armazenamento seguro.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _receivePendingShare() async {
    try {
      final value = await _share.invokeMethod<String>('getSharedText');
      if (value != null && value.trim().isNotEmpty) await _acceptLink(value);
    } on PlatformException {
      // Compartilhamento pendente é opcional.
    } on MissingPluginException {
      // Disponível apenas na integração Android.
    }
  }

  Map<String, String> _parameters(Uri uri) {
    final result = <String, String>{};
    result.addAll(uri.queryParameters);
    if (uri.fragment.contains('=')) {
      try {
        result.addAll(Uri.splitQueryString(uri.fragment));
      } catch (_) {}
    }
    return result;
  }

  int? _expiry(String value, Map<String, String> params) {
    final direct = params['exp'] ?? params['expires_at'];
    if (direct != null) {
      final parsed = int.tryParse(direct);
      if (parsed != null) return parsed > 20000000000 ? parsed ~/ 1000 : parsed;
      final date = DateTime.tryParse(direct);
      if (date != null) return date.millisecondsSinceEpoch ~/ 1000;
    }

    final token = params['access_token'] ?? value;
    final parts = token.split('.');
    if (parts.length >= 2) {
      try {
        final payloadText = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
        final payload = jsonDecode(payloadText);
        if (payload is Map && payload['exp'] is num) {
          return (payload['exp'] as num).toInt();
        }
      } catch (_) {}
    }

    final seconds = int.tryParse(params['expires_in'] ?? '');
    if (seconds != null && seconds > 0) {
      return DateTime.now().millisecondsSinceEpoch ~/ 1000 + seconds;
    }
    return null;
  }

  Future<void> _acceptLink(String value) async {
    final cleaned = value.trim();
    final uri = Uri.tryParse(cleaned);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.toLowerCase() != 'accounts.innersloth.com') {
      if (mounted) setState(() => _message = 'Link recusado. Compartilhe somente o resultado de accounts.innersloth.com.');
      return;
    }

    final params = _parameters(uri);
    final seconds = _expiry(cleaned, params);
    if (seconds == null) {
      if (mounted) setState(() => _message = 'Link oficial recebido, mas não encontrei um prazo de sessão reconhecido. Nada foi salvo.');
      return;
    }

    final expiry = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    if (!expiry.isAfter(DateTime.now())) {
      if (mounted) setState(() => _message = 'Esse link já está expirado. Faça o Merge Google Play novamente.');
      return;
    }

    try {
      await _secure.write(key: _sessionKey, value: cleaned);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_expiryKey, seconds);
      if (!mounted) return;
      setState(() {
        _expiresAt = expiry;
        _remaining = expiry.difference(DateTime.now());
        _message = 'Link oficial salvo no armazenamento seguro. A validade do token ainda precisa ser confirmada pelo serviço que o utilizar.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Link de sessão salvo com segurança.')),
      );
    } catch (_) {
      if (mounted) setState(() => _message = 'Não foi possível guardar a sessão com segurança.');
    }
  }

  void _tick() {
    final expiry = _expiresAt;
    if (expiry == null || !mounted) return;
    final left = expiry.difference(DateTime.now());
    setState(() {
      _remaining = left.isNegative ? Duration.zero : left;
      if (left.isNegative) {
        _message = 'O prazo informado no link terminou. Importe uma nova sessão.';
      }
    });
  }

  Future<void> _openAccountSite() async {
    final opened = await launchUrl(_accountUri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir a página da Innersloth.')),
      );
    }
  }

  Future<void> _checkGame() async {
    if (_checkingGame) return;
    setState(() => _checkingGame = true);
    try {
      final info = await _game.invokeMapMethod<String, dynamic>('inspect');
      if (!mounted) return;
      setState(() {
        _gameInstalled = info?['installed'] == true;
        _version = info?['versionName']?.toString();
      });
    } on PlatformException {
      if (mounted) setState(() => _gameInstalled = false);
    } on MissingPluginException {
      if (mounted) setState(() => _gameInstalled = false);
    } finally {
      if (mounted) setState(() => _checkingGame = false);
    }
  }

  Future<void> _openGame() async {
    try {
      final opened = await _game.invokeMethod<bool>('launch') ?? false;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(opened
              ? 'Among Us aberto. Confira o indicador de conta dentro do jogo.'
              : 'Não foi possível abrir o Among Us.'),
        ),
      );
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Falha ao abrir o jogo: ' + error.code)),
        );
      }
    } on MissingPluginException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Integração Android indisponível nesta build.')),
        );
      }
    }
  }

  Future<void> _clear() async {
    await _secure.delete(key: _sessionKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_expiryKey);
    if (!mounted) return;
    setState(() {
      _expiresAt = null;
      _remaining = Duration.zero;
      _message = 'Sessão removida deste aparelho.';
    });
  }

  String _format(Duration value) {
    final hours = value.inHours.toString().padLeft(2, '0');
    final minutes = (value.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final saved = _expiresAt != null && _remaining > Duration.zero;
    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      appBar: AppBar(title: const Text('LOGIN AMONG US')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 25),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              border: Border.all(color: Colors.white24),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('GOOGLE PLAY LOGIN', style: TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: 1)),
                const SizedBox(height: 13),
                Row(
                  children: [
                    Icon(saved ? Icons.check_circle_outline : Icons.account_circle_outlined, color: Colors.white, size: 25),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _loading ? 'LENDO SESSÃO...' : saved ? 'LINK DE SESSÃO SALVO' : 'AGUARDANDO LOGIN',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 5),
                          Text(_message, style: const TextStyle(color: Colors.white60, fontSize: 8, height: 1.5)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                const Text(
                  '1. Abra a página oficial.\n2. Escolha “Merge Google Play” e a conta usada no jogo.\n3. Compartilhe o resultado do navegador com UserMods.',
                  style: TextStyle(color: Colors.white70, fontSize: 9, height: 1.7),
                ),
                const SizedBox(height: 13),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _openAccountSite,
                    icon: const Icon(Icons.open_in_browser, size: 16),
                    label: const Text('ABRIR INNERSLOTH ACCOUNT'),
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                  ),
                ),
                const SizedBox(height: 7),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _checkingGame ? null : _checkGame,
                    icon: _checkingGame
                        ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.search, size: 16),
                    label: const Text('VERIFICAR AMONG US INSTALADO'),
                  ),
                ),
                if (_gameInstalled) ...[
                  const SizedBox(height: 7),
                  Text(
                    'Among Us detectado' + (_version == null ? '' : ' • versão ' + _version!),
                    style: const TextStyle(color: Colors.white70, fontSize: 8),
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _openGame,
                      icon: const Icon(Icons.play_arrow_rounded, size: 17),
                      label: const Text('ABRIR AMONG US'),
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF252525), foregroundColor: Colors.white),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 11),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              border: Border.all(color: Colors.white12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                const Text('TEMPO RESTANTE INFORMADO', style: TextStyle(color: Colors.white60, fontSize: 8, letterSpacing: .8)),
                const SizedBox(height: 9),
                Text(_loading ? '--:--:--' : _format(_remaining), style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
                if (_expiresAt != null) ...[
                  const SizedBox(height: 7),
                  Text('Prazo informado: ' + _expiresAt!.toLocal().toString(), style: const TextStyle(color: Colors.white54, fontSize: 8), textAlign: TextAlign.center),
                ],
                const SizedBox(height: 8),
                const Text(
                  'O cronômetro apenas lê a expiração compartilhada. Ele não confirma a validade do token no servidor da Innersloth.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 8, height: 1.5),
                ),
                TextButton(
                  onPressed: _expiresAt == null ? null : _clear,
                  child: const Text('REMOVER SESSÃO SALVA'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
