import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  static const MethodChannel _game = MethodChannel('com.eouser.usermods/amongus');
  static final Uri _accountUri = Uri.https(
    'accounts.innersloth.com',
    '/',
    const <String, String>{'store': 'google'},
  );

  bool _checking = true;
  bool _installed = false;
  bool _opening = false;
  String? _version;
  String _status = 'Verificando se o Among Us está instalado...';

  @override
  void initState() {
    super.initState();
    _inspectGame();
  }

  Future<void> _inspectGame() async {
    if (!_checking) setState(() => _checking = true);
    try {
      final info = await _game.invokeMapMethod<String, dynamic>('inspect');
      if (!mounted) return;
      setState(() {
        _installed = info?['installed'] == true;
        _version = info?['versionName']?.toString();
        _status = _installed
            ? 'Among Us encontrado neste aparelho.'
            : 'Among Us não foi encontrado neste aparelho.';
      });
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _installed = false;
          _status = 'Não foi possível verificar o jogo (' + error.code + ').';
        });
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _installed = false;
          _status = 'A integração Android não está disponível nesta versão.';
        });
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openAccountManager() async {
    final opened = await launchUrl(
      _accountUri,
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir a página oficial da Innersloth.')),
      );
    }
  }

  Future<void> _launchGame() async {
    if (_opening || !_installed) return;
    setState(() => _opening = true);
    try {
      final opened = await _game.invokeMethod<bool>('launch') ?? false;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            opened
                ? 'Among Us aberto. Confira o indicador de conta no menu do jogo.'
                : 'Não foi possível abrir o Among Us.',
          ),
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
          const SnackBar(content: Text('A integração Android não está disponível nesta versão.')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      appBar: AppBar(title: const Text('LOGIN DO AMONG US')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: const Color(0xFF343434)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 43,
                      height: 43,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.sports_esports_rounded, color: Colors.black, size: 23),
                    ),
                    const SizedBox(width: 11),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('GOOGLE PLAY', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                          SizedBox(height: 4),
                          Text('CONTA OFICIAL DO JOGO', style: TextStyle(color: Colors.white54, fontSize: 8, letterSpacing: .6)),
                        ],
                      ),
                    ),
                    const Icon(Icons.verified_user_outlined, color: Colors.white70, size: 22),
                  ],
                ),
                const SizedBox(height: 17),
                const Text(
                  'O login é feito pelo próprio Among Us usando o perfil Google Play ativo no Android. O UserMods não precisa receber sua senha nem um token.',
                  style: TextStyle(color: Colors.white70, fontSize: 10, height: 1.6),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _openAccountManager,
                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    label: const Text('VINCULAR GOOGLE PLAY'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                const Text(
                  'A página aberta é oficial da Innersloth. Feche o jogo antes de vincular contas, escolha “Merge Google Play” e conclua a confirmação na própria página.',
                  style: TextStyle(color: Colors.white54, fontSize: 8, height: 1.55),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF303030)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ESTADO DO JOGO', style: TextStyle(color: Colors.white54, fontSize: 8, letterSpacing: .8)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      _installed ? Icons.check_circle_outline : Icons.info_outline,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _checking ? 'VERIFICANDO...' : _installed ? 'JOGO INSTALADO' : 'JOGO NÃO ENCONTRADO',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 4),
                          Text(_status, style: const TextStyle(color: Colors.white54, fontSize: 8, height: 1.5)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Verificar novamente',
                      onPressed: _checking ? null : _inspectGame,
                      icon: const Icon(Icons.refresh_rounded, size: 19),
                    ),
                  ],
                ),
                if (_version != null) ...[
                  const SizedBox(height: 8),
                  Text('VERSÃO  ' + _version!, style: const TextStyle(color: Colors.white54, fontSize: 8)),
                ],
                const SizedBox(height: 13),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: !_installed || _opening ? null : _launchGame,
                    icon: _opening
                        ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.play_arrow_rounded, size: 19),
                    label: Text(_opening ? 'ABRINDO...' : 'ABRIR AMONG US'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF292929),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFF181818),
                      disabledForegroundColor: Colors.white38,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF303030)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('COMO CONCLUIR O LOGIN', style: TextStyle(color: Colors.white54, fontSize: 8, letterSpacing: .8)),
                const SizedBox(height: 13),
                _StepLine(number: '01', title: 'Confira o Google Play Games', description: 'Use o perfil Google correto nas configurações do Play Games do aparelho.'),
                const SizedBox(height: 12),
                _StepLine(number: '02', title: 'Vincule na Innersloth', description: 'Abra a página oficial e escolha Merge Google Play.'),
                const SizedBox(height: 12),
                _StepLine(number: '03', title: 'Abra o Among Us', description: 'Inicie o jogo e confira o indicador de conta no menu principal.'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'IMPORTANTE: o UserMods só consegue verificar se o pacote do jogo está instalado. O estado real da conta e as permissões são controlados pelo Among Us e pelo Google Play.',
            style: TextStyle(color: Colors.white38, fontSize: 8, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _StepLine extends StatelessWidget {
  final String number;
  final String title;
  final String description;

  const _StepLine({
    required this.number,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 29,
          height: 29,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF252525),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF444444)),
          ),
          child: Text(number, style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(description, style: const TextStyle(color: Colors.white54, fontSize: 8, height: 1.5)),
            ],
          ),
        ),
      ],
    );
  }
}
