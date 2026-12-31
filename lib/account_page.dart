import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});
  @override
  State<AccountPage> createState() => _AccountPageState();
}
class _AccountPageState extends State<AccountPage> with WidgetsBindingObserver {
  static const MethodChannel _game = MethodChannel('com.eouser.usermods/amongus');
  static const FlutterSecureStorage _secure = FlutterSecureStorage();
  static const String _sessionKey = 'innersloth_account_link';
  static final Uri _accountUri = Uri.https('accounts.innersloth.com', '/', const {'store': 'google'});
  bool _checking = true, _installed = false, _opening = false, _saving = false;
  String? _version, _savedLink;
  String _status = 'Verificando se o Among Us está instalado...';
  String _linkStatus = 'Nenhum link de conta recebido neste aparelho.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inspectGame();
    _loadSavedLink();
    _consumeSharedLink();
  }
  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); super.dispose(); }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _consumeSharedLink();
  }
  bool _isOfficial(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null && uri.scheme == 'https' && uri.host.toLowerCase() == 'accounts.innersloth.com';
  }
  Future<void> _loadSavedLink() async {
    final saved = await _secure.read(key: _sessionKey);
    if (!mounted) return;
    setState(() {
      _savedLink = saved;
      _linkStatus = saved == null ? 'Nenhum link de conta recebido neste aparelho.'
        : 'Google Play login salvo, como no fluxo do Starlight. Validade não verificada.';
    });
  }
  Future<void> _consumeSharedLink() async {
    try {
      final shared = await _game.invokeMethod<String>('consumeSharedLink');
      if (shared == null || shared.trim().isEmpty || !mounted) return;
      if (!_isOfficial(shared)) {
        setState(() => _linkStatus = 'Link ignorado: endereço fora do domínio oficial da Innersloth.');
        return;
      }
      setState(() => _saving = true);
      await _secure.write(key: _sessionKey, value: shared.trim());
      if (!mounted) return;
      setState(() {
        _savedLink = shared.trim();
        _linkStatus = 'Google Play login salvo com segurança. A validade da sessão ainda não foi verificada.';
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link oficial recebido com segurança.')));
    } on PlatformException catch (e) {
      if (mounted) setState(() => _linkStatus = 'Não foi possível receber o link (${e.code}).');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
  Future<void> _inspectGame() async {
    if (mounted) setState(() => _checking = true);
    try {
      final info = await _game.invokeMapMethod<String, dynamic>('inspect');
      if (!mounted) return;
      setState(() {
        _installed = info?['installed'] == true;
        _version = info?['versionName']?.toString();
        _status = _installed ? 'Among Us encontrado neste aparelho.' : 'Among Us não foi encontrado neste aparelho.';
      });
    } on PlatformException catch (e) {
      if (mounted) setState(() { _installed = false; _status = 'Falha na verificação (${e.code}).'; });
    } on MissingPluginException {
      if (mounted) setState(() { _installed = false; _status = 'Integração Android indisponível nesta versão.'; });
    } finally { if (mounted) setState(() => _checking = false); }
  }
  Future<void> _openAccountManager() async {
    final opened = await launchUrl(_accountUri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Não foi possível abrir a página oficial da Innersloth.')));
  }
  Future<void> _launchGame() async {
    if (_opening || !_installed) return;
    setState(() => _opening = true);
    try {
      final opened = await _game.invokeMethod<bool>('launch') ?? false;
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(opened ? 'Among Us aberto.' : 'Não foi possível abrir o Among Us.')));
    } on PlatformException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Falha ao abrir o jogo: ${e.code}')));
    } on MissingPluginException {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Integração Android indisponível.')));
    } finally { if (mounted) setState(() => _opening = false); }
  }
  Future<void> _clearLink() async {
    await _secure.delete(key: _sessionKey);
    if (!mounted) return;
    setState(() { _savedLink = null; _linkStatus = 'Link removido do armazenamento seguro deste aparelho.'; });
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF050505), panel = Color(0xFF111111), raised = Color(0xFF1B1B1B);
    const line = Color(0xFF303030), muted = Color(0xFF999999), paper = Color(0xFFF4F4F4);
    Widget section(String title, Widget child) => Container(
      width: double.infinity, padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: muted, fontSize: 8, letterSpacing: .8)),
        const SizedBox(height: 13), child,
      ]),
    );
    return Scaffold(
      backgroundColor: ink,
      appBar: AppBar(title: const Text('LOGIN DO AMONG US')),
      body: ListView(padding: const EdgeInsets.fromLTRB(17, 9, 17, 28), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF252525), Color(0xFF101010)]),
            borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFF444444))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.sports_esports_rounded, size: 24, color: paper), SizedBox(width: 10),
              Expanded(child: Text('VÍNCULO OFICIAL / GOOGLE PLAY', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900))),
              Icon(Icons.shield_outlined, color: muted, size: 20),
            ]),
            const SizedBox(height: 13),
            const Text('A conta é autenticada pelo Among Us e pelo Google Play Games. O UserMods não faz login no lugar do jogo e nunca solicita sua senha Google.',
              style: TextStyle(color: muted, fontSize: 9, height: 1.6)),
            const SizedBox(height: 14),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: _openAccountManager, icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: const Text('LOGIN COM GOOGLE PLAY'),
              style: FilledButton.styleFrom(backgroundColor: paper, foregroundColor: ink, padding: const EdgeInsets.symmetric(vertical: 14)))),
            const SizedBox(height: 9),
            const Text('Na página oficial, escolha Merge Google Play e conclua a vinculação. Depois toque em Compartilhar e selecione UserMods, como no fluxo do Starlight.',
              style: TextStyle(color: muted, fontSize: 8, height: 1.55)),
          ]),
        ),
        const SizedBox(height: 11),
        section('LINK DE CONTA / ARMAZENAMENTO SEGURO', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(_savedLink == null ? Icons.link_off_rounded : Icons.lock_outline_rounded, color: paper, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(_saving ? 'SALVANDO LINK...' : _savedLink == null ? 'NENHUM LINK RECEBIDO' : 'LINK OFICIAL RECEBIDO',
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900))),
            if (_saving) const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          const SizedBox(height: 8),
          Text(_linkStatus, style: const TextStyle(color: muted, fontSize: 8, height: 1.5)),
          const SizedBox(height: 11),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _consumeSharedLink,
              icon: const Icon(Icons.download_rounded, size: 15), label: const Text('VERIFICAR COMPARTILHAMENTO'))),
            if (_savedLink != null) ...[
              const SizedBox(width: 7),
              IconButton(tooltip: 'Remover link salvo', onPressed: _clearLink,
                icon: const Icon(Icons.delete_outline_rounded, color: muted)),
            ],
          ]),
        ])),
        const SizedBox(height: 11),
        section('ESTADO DO JOGO', Column(children: [
          Row(children: [
            Icon(_installed ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded, color: paper, size: 21),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_checking ? 'VERIFICANDO...' : _installed ? 'JOGO INSTALADO' : 'JOGO NÃO ENCONTRADO',
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4), Text(_status, style: const TextStyle(color: muted, fontSize: 8, height: 1.5)),
            ])),
            IconButton(tooltip: 'Verificar novamente', onPressed: _checking ? null : _inspectGame,
              icon: const Icon(Icons.refresh_rounded, size: 19)),
          ]),
          if (_version != null) Align(alignment: Alignment.centerLeft,
            child: Padding(padding: const EdgeInsets.only(left: 31, top: 5),
              child: Text('VERSÃO  $_version', style: const TextStyle(color: muted, fontSize: 8)))),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: !_installed || _opening ? null : _launchGame,
            icon: _opening ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(_opening ? 'ABRINDO...' : 'ABRIR AMONG US'),
            style: FilledButton.styleFrom(backgroundColor: raised, foregroundColor: paper,
              disabledBackgroundColor: const Color(0xFF181818), disabledForegroundColor: Colors.white38,
              padding: const EdgeInsets.symmetric(vertical: 13)))),
        ])),
        const SizedBox(height: 11),
        section('COMO FUNCIONA', const Column(children: [
          _StepLine(number: '01', title: 'Conta Google Play', description: 'Confirme o perfil correto no Google Play Games do Android.'),
          SizedBox(height: 12),
          _StepLine(number: '02', title: 'Página da Innersloth', description: 'Faça o vínculo oficial usando a opção Google Play.'),
          SizedBox(height: 12),
          _StepLine(number: '03', title: 'Compartilhar com UserMods', description: 'Compartilhe o link de retorno para o aplicativo validar o domínio e guardá-lo com segurança.'),
          SizedBox(height: 12),
          _StepLine(number: '04', title: 'Abrir o jogo', description: 'O Among Us confirma a conta e controla a sessão; o UserMods não consegue confirmar o login internamente.'),
        ])),
        const SizedBox(height: 11),
        const Text('LIMITAÇÃO: guardar um link oficial não comprova que a sessão continua válida. O estado autenticado só pode ser confirmado pelo próprio Among Us ou por uma integração oficial da Innersloth.',
          style: TextStyle(color: muted, fontSize: 8, height: 1.6)),
      ]),
    );
  }
}
class _StepLine extends StatelessWidget {
  final String number, title, description;
  const _StepLine({required this.number, required this.title, required this.description});
  @override
  Widget build(BuildContext context) {
    const muted = Color(0xFF999999);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 28, height: 28, alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xFF252525), borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF444444))),
        child: Text(number, style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w900))),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4), Text(description, style: const TextStyle(color: muted, fontSize: 8, height: 1.5)),
      ])),
    ]);
  }
}
