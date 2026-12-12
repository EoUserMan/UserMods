import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Account-link helper. It can open the official Innersloth account page and
/// read an expiry timestamp from a pasted JWT-like callback. It does NOT
/// authenticate or validate an Innersloth/Starlight session by itself.
class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  static const _expiryKey = 'account_session_expiry_epoch';
  static final Uri _accountUri = Uri.parse('https://accounts.innersloth.com/');
  final _linkController = TextEditingController();
  Timer? _ticker;
  DateTime? _expiresAt;
  Duration _remaining = Duration.zero;
  String _message = 'Nenhuma sessão registrada neste aparelho.';
  bool _loading = true;
  static const MethodChannel _shareMethods = MethodChannel('com.eouser.usermods/share');
  static const EventChannel _shareEvents = EventChannel('com.eouser.usermods/share/events');
  StreamSubscription<dynamic>? _shareSubscription;

  @override
  void initState() {
    super.initState();
    _restore();
    _loadInitialSharedText();
    _shareSubscription = _shareEvents.receiveBroadcastStream().listen((dynamic value) {
      if (value is String && value.trim().isNotEmpty) _acceptSharedLink(value);
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  Future<void> _loadInitialSharedText() async {
    try {
      final value = await _shareMethods.invokeMethod<String>('getSharedText');
      if (value != null && value.trim().isNotEmpty) _acceptSharedLink(value);
    } catch (_) {}
  }

  void _acceptSharedLink(String value) {
    if (!mounted) return;
    _linkController.text = value.trim();
    setState(() => _message = 'Link recebido pelo compartilhamento do Android. Toque em confirmar para processá-lo.');
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final seconds = prefs.getInt(_expiryKey);
    if (seconds != null) {
      _expiresAt = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
      _tick();
    }
    if (mounted) setState(() => _loading = false);
  }

  void _tick() {
    final expiry = _expiresAt;
    if (expiry == null) return;
    final left = expiry.difference(DateTime.now());
    if (!mounted) return;
    setState(() {
      _remaining = left.isNegative ? Duration.zero : left;
      _message = left.isNegative
          ? 'Prazo informado no link expirou. Entre novamente.'
          : 'Prazo de expiração encontrado no link. A sessão ainda precisa ser validada pelo serviço.';
    });
  }

  int? _readExpiry(String pasted) {
    // Accept an exp=... query parameter or the exp claim of a JWT.
    try {
      final uri = Uri.parse(pasted.trim());
      final fragmentExp = uri.fragment
          .split('&')
          .map((part) => part.split('='))
          .where((parts) => parts.length == 2 && parts.first == 'exp')
          .map((parts) => parts.last)
          .toList();
      final queryExp = uri.queryParameters['exp'] ??
          (fragmentExp.isEmpty ? null : fragmentExp.first);
      if (queryExp != null) {
        final parsed = int.tryParse(queryExp);
        if (parsed != null) return parsed;
      }
    } catch (_) {}

    final candidate = pasted.trim().split(RegExp(r'[?#]')).first;
    final parts = candidate.split('.');
    if (parts.length >= 2) {
      try {
        final normalized = base64Url.normalize(parts[1]);
        final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
        if (payload is Map && payload['exp'] is num) {
          return (payload['exp'] as num).toInt();
        }
      } catch (_) {}
    }
    return null;
  }

  Future<void> _openAccountSite() async {
    final ok = await launchUrl(_accountUri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir o site da Innersloth.')),
      );
    }
  }

  Future<void> _registerLink() async {
    final expiry = _readExpiry(_linkController.text);
    if (expiry == null) {
      setState(() => _message = 'Não encontrei um prazo exp (Unix/JWT) nesse link. O link não foi validado nem salvo como login.');
      return;
    }
    final date = DateTime.fromMillisecondsSinceEpoch(expiry * 1000);
    if (!date.isAfter(DateTime.now())) {
      setState(() => _message = 'Esse link já informa um prazo expirado.');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_expiryKey, expiry);
    setState(() {
      _expiresAt = date;
      _remaining = date.difference(DateTime.now());
      _message = 'Cronômetro iniciado com o prazo encontrado. Isso não confirma a autenticação.';
    });
  }

  Future<void> _clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_expiryKey);
    setState(() {
      _expiresAt = null;
      _remaining = Duration.zero;
      _message = 'Nenhum prazo de sessão registrado.';
    });
  }

  String _format(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _shareSubscription?.cancel();
    _linkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _expiresAt != null && _remaining > Duration.zero;
    return Scaffold(
      appBar: AppBar(title: const Text('Conta Among Us')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.account_circle_outlined, size: 64),
          const SizedBox(height: 12),
          const Text('Login pelo método Starlight',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text(
            'Entre pelo site da Innersloth. Você pode compartilhar o link diretamente com UserMods ou copiar o link no site e colar manualmente aqui.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _openAccountSite,
            icon: const Icon(Icons.open_in_new),
            label: const Text('Abrir conta oficial da Innersloth'),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _linkController,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Link de login da Innersloth',
              hintText: 'Cole aqui o link copiado do site...',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              final value = data?.text?.trim() ?? '';
              if (value.isEmpty) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('A área de transferência não contém um link.')),
                );
                return;
              }
              setState(() {
                _linkController.text = value;
                _message = 'Link colado. Toque em confirmar para analisar o prazo.';
              });
            },
            icon: const Icon(Icons.content_paste_rounded),
            label: const Text('Colar link copiado'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _registerLink,
            icon: const Icon(Icons.timer_outlined),
            label: const Text('Confirmar link e verificar prazo'),
          ),
          const SizedBox(height: 22),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Text(active ? 'TEMPO RESTANTE' : 'CRONÔMETRO',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    _loading ? '--:--:--' : _format(_remaining),
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  Text(_message, textAlign: TextAlign.center),
                  if (_expiresAt != null) ...[
                    const SizedBox(height: 8),
                    Text('Expira em: ${_expiresAt!.toLocal()}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _expiresAt == null ? null : _clear,
            child: const Text('Limpar prazo salvo'),
          ),
          const SizedBox(height: 8),
          const Text(
            'Dois jeitos de enviar o mesmo retorno do site: (1) Compartilhar → UserMods; (2) copiar o link no navegador, voltar aqui e tocar em Colar link copiado. O cronômetro de 1 hora é apenas um lembrete: analisar o parâmetro exp não autentica nem renova a sessão.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
