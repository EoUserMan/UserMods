import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const String eouserBrApiBase = 'https://eouser-br.duckdns.org:20991/siteapi';
const String eouserBrWebsite = 'https://eouserman.github.io/EoUser-BR/';

class EoUserBrPage extends StatefulWidget {
  const EoUserBrPage({super.key});
  @override
  State<EoUserBrPage> createState() => _EoUserBrPageState();
}

class _EoUserBrPageState extends State<EoUserBrPage> {
  static const _enabledKey = 'eouserbr_integration_enabled';
  static const _removedKey = 'eouserbr_integration_removed';
  static const _friendCodeKey = 'eouserbr_friend_code';

  final TextEditingController _friendCode = TextEditingController();
  bool _enabled = true;
  bool _removed = false;
  bool _checking = false;
  bool _lookingUp = false;
  bool? _online;
  String _status = 'Conexão ainda não verificada.';
  String? _profileName;
  String? _profileMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _friendCode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_enabledKey) ?? true;
    _removed = prefs.getBool(_removedKey) ?? false;
    _friendCode.text = prefs.getString(_friendCodeKey) ?? '';
    if (mounted) setState(() {});
    if (_enabled && !_removed) _checkConnection();
  }

  Future<Map<String, dynamic>> _getJson(String path) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(eouserBrApiBase + path);
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 10));
      final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Servidor respondeu HTTP ' + response.statusCode.toString() + '.');
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) throw const FormatException('Resposta do servidor inválida.');
      return Map<String, dynamic>.from(decoded);
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _checkConnection() async {
    if (_checking || !_enabled || _removed) return;
    setState(() {
      _checking = true;
      _status = 'Verificando o servidor EoUser-BR...';
    });
    try {
      final result = await _getJson('/health');
      if (!mounted) return;
      setState(() {
        _online = result['ok'] == true;
        _status = _online == true
          ? 'Servidor conectado: ' + (result['service']?.toString() ?? 'EoUser-BR')
          : 'O servidor respondeu, mas não confirmou o estado saudável.';
      });
    } catch (error) {
      if (mounted) setState(() {
        _online = false;
        _status = 'Não foi possível conectar: $error';
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _lookupProfile() async {
    final friendCode = _friendCode.text.trim();
    if (friendCode.isEmpty || !friendCode.contains('#')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Digite um Friend Code no formato Nome#1234.')));
      return;
    }
    if (!_enabled || _removed) return;
    setState(() {
      _lookingUp = true;
      _profileMessage = null;
      _profileName = null;
    });
    try {
      final result = await _getJson('/profiles/' + Uri.encodeComponent(friendCode));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_friendCodeKey, friendCode);
      if (!mounted) return;
      setState(() {
        _profileName = result['displayName']?.toString() ?? friendCode;
        _profileMessage = [
          'Friend Code: ' + (result['friendCode']?.toString() ?? friendCode),
          'Registrado: ' + (result['registered'] == true ? 'Sim' : 'Não'),
          'Verificado: ' + (result['verified'] == true ? 'Sim' : 'Não'),
          'Partidas: ' + (result['matchesPlayed']?.toString() ?? '0'),
        ].join('\n');
      });
    } catch (error) {
      if (mounted) setState(() => _profileMessage = 'Consulta indisponível: $error');
    } finally {
      if (mounted) setState(() => _lookingUp = false);
    }
  }

  Future<void> _setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, value);
    if (!mounted) return;
    setState(() {
      _enabled = value;
      _online = null;
      _status = value ? 'Integração reativada. Verificando...' : 'Integração desativada neste aplicativo.';
    });
    if (value) _checkConnection();
  }

  Future<void> _removeIntegration() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('REMOVER EOUSER-BR?'),
        content: const Text(
          'Isso remove a configuração e o Friend Code salvos neste aparelho. Não apaga contas, perfis nem dados do servidor.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('CANCELAR')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('REMOVER')),
        ],
      ),
    );
    if (confirmed != true) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await prefs.setBool(_removedKey, true);
    await prefs.remove(_friendCodeKey);
    if (!mounted) return;
    setState(() {
      _enabled = false;
      _removed = true;
      _online = null;
      _friendCode.clear();
      _profileName = null;
      _profileMessage = null;
      _status = 'Integração removida deste aparelho.';
    });
  }

  Future<void> _restoreIntegration() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, true);
    await prefs.setBool(_removedKey, false);
    if (!mounted) return;
    setState(() {
      _enabled = true;
      _removed = false;
      _status = 'Integração adicionada novamente. Verificando...';
    });
    _checkConnection();
  }

  Future<void> _openWebsite() async {
    final opened = await launchUrl(Uri.parse(eouserBrWebsite), mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir o portal EoUser-BR.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    const muted = Color(0xFF999999);
    const panel = Color(0xFF111111);
    const line = Color(0xFF303030);
    final canUse = _enabled && !_removed;
    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      appBar: AppBar(title: const Text('SERVIDOR EOUSER-BR')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(17, 9, 17, 28),
        children: [
          const Text('INTEGRAÇÃO / SERVIDOR',
              style: TextStyle(color: muted, fontSize: 8, letterSpacing: 1)),
          const SizedBox(height: 7),
          const Text('EoUser-BR', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          const Text('Conecte o UserMods aos serviços públicos do portal.',
              style: TextStyle(color: muted, fontSize: 9, height: 1.5)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: line),
            ),
            child: Column(children: [
              Row(children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('INTEGRAÇÃO INSTALADA',
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
                  SizedBox(height: 4),
                  Text('Ative ou desative o uso do servidor.', style: TextStyle(color: muted, fontSize: 8)),
                ])),
                Switch(
                  value: canUse,
                  activeColor: Colors.white,
                  onChanged: _removed ? null : _setEnabled,
                ),
              ]),
              const Divider(color: line),
              Row(children: [
                Icon(
                  _online == true ? Icons.cloud_done_outlined
                    : _online == false ? Icons.cloud_off_outlined : Icons.cloud_outlined,
                  color: _online == true ? Colors.greenAccent : muted,
                ),
                const SizedBox(width: 9),
                Expanded(child: Text(_status,
                    style: const TextStyle(color: muted, fontSize: 8, height: 1.45))),
                IconButton(
                  tooltip: 'Testar conexão',
                  onPressed: canUse && !_checking ? _checkConnection : null,
                  icon: _checking
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded, size: 18),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          if (_removed)
            FilledButton.icon(
              onPressed: _restoreIntegration,
              icon: const Icon(Icons.add_link_rounded),
              label: const Text('ADICIONAR EOUSER-BR NOVAMENTE'),
            )
          else ...[
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: line),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('CONSULTAR PERFIL PÚBLICO',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                const Text(
                  'A consulta encontra informações públicas pelo Friend Code. Digitar um código não comprova que a conta pertence a você.',
                  style: TextStyle(color: muted, fontSize: 8, height: 1.5),
                ),
                const SizedBox(height: 11),
                TextField(
                  controller: _friendCode,
                  enabled: canUse,
                  decoration: const InputDecoration(
                    labelText: 'Friend Code',
                    hintText: 'Nome#1234',
                    prefixIcon: Icon(Icons.person_search_outlined),
                  ),
                  textCapitalization: TextCapitalization.none,
                ),
                const SizedBox(height: 9),
                SizedBox(width: double.infinity, child: FilledButton.icon(
                  onPressed: canUse && !_lookingUp ? _lookupProfile : null,
                  icon: _lookingUp
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.search_rounded, size: 17),
                  label: const Text('CONSULTAR PERFIL'),
                )),
                if (_profileMessage != null) ...[
                  const Divider(color: line, height: 20),
                  Text(_profileName ?? 'Resultado',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
                  const SizedBox(height: 6),
                  Text(_profileMessage!,
                      style: const TextStyle(color: muted, fontSize: 8, height: 1.5)),
                ],
              ]),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _openWebsite,
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: const Text('ABRIR PORTAL EOUSER-BR'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _removeIntegration,
              icon: const Icon(Icons.link_off_rounded, size: 17),
              label: const Text('REMOVER INTEGRAÇÃO DO APLICATIVO'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Color(0xFF633838)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Text(
            'A integração atual consulta a API de saúde e perfis públicos do EoUser-BR. Fila, chat em tempo real e notificações push exigem endpoints e serviço de notificações próprios; eles ainda não existem na API publicada.',
            style: TextStyle(color: muted, fontSize: 8, height: 1.55),
          ),
        ],
      ),
    );
  }
}
