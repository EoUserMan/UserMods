import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'game_account_service.dart';

class VirtualEnvironmentPage extends StatefulWidget {
  final String profileName;
  final List<String> selectedMods;
  final List<String> importedDllPaths;

  const VirtualEnvironmentPage({
    super.key,
    this.profileName = 'Perfil',
    this.selectedMods = const [],
    this.importedDllPaths = const [],
  });

  @override
  State<VirtualEnvironmentPage> createState() => _VirtualEnvironmentPageState();
}

class _VirtualEnvironmentPageState extends State<VirtualEnvironmentPage> {
  bool _starting = false;
  bool? _installed;
  String _status = 'Pronto para verificar e iniciar o Among Us.';
  String? _error;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  Future<void> _startGame() async {
    if (_starting) return;

    if (!Platform.isAndroid) {
      setState(() {
        _error = 'O teste de inicialização está disponível somente no Android.';
        _status = 'Plataforma não compatível.';
      });
      return;
    }

    setState(() {
      _starting = true;
      _error = null;
      _installed = null;
      _status = 'Verificando se o Among Us está instalado...';
    });

    try {
      final installed = await GameAccountService.inspectGame();
      if (!mounted) return;

      setState(() => _installed = installed);

      if (!installed) {
        setState(() {
          _status = 'Among Us não encontrado neste aparelho.';
          _error = 'Instale o Among Us pela loja oficial e tente novamente.';
        });
        return;
      }

      final login = await GameAccountService.load();
      if (login == null || !login.isValid) {
        final choice = await showDialog<String>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('LOGIN OPCIONAL'),
            content: const Text(
              'Você pode entrar com sua conta Google para vincular o Friend Code e usar a Comunidade, ou iniciar o Among Us sem conta.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'guest'),
                child: const Text('JOGAR SEM CONTA'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, 'google'),
                child: const Text('ENTRAR COM GOOGLE'),
              ),
            ],
          ),
        );
        if (!mounted || choice == null) return;
        if (choice == 'google') {
          await GameAccountService.markPlayAfterLogin();
          await GameAccountService.openLogin();
          if (!mounted) return;
          setState(() {
            _status = 'Aguardando retorno do login oficial da Innersloth...';
            _error = 'Ao concluir, use o botão “Usar este login” na barra do navegador. O UserMods voltará e abrirá o jogo.';
          });
          return;
        }
        // O modo convidado inicia o jogo sem armazenar nem inventar identidade.
      }

      setState(() {
        _status = login != null && login.isValid
            ? 'Login disponível. Solicitando abertura do Among Us...'
            : 'Modo convidado. Solicitando abertura do Among Us...';
      });

      await GameAccountService.launchGame(\n        selectedMods: widget.selectedMods,\n        importedDllPaths: widget.importedDllPaths,\n      );
      if (!mounted) return;
      setState(() {
        _status = 'Comando para iniciar o runtime Android enviado.';
        _error = null;
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'O Android retornou uma falha ao iniciar o jogo.';
        _error = '${e.code}: ${e.message ?? 'Sem detalhes adicionais.'}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = 'Não foi possível concluir o teste de inicialização.';
        _error = e.toString();
      });
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    const muted = Color(0xFF9A9A9A);

    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back, color: white),
                      ),
                      Expanded(
                        child: Text(
                          'UserMods • ${widget.profileName}',
                          style: const TextStyle(
                            color: white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const Icon(Icons.layers_rounded, color: white),
                    ]),
                    const Spacer(),
                    Container(
                      width: 82,
                      height: 82,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF111111),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: const Icon(
                        Icons.rocket_launch_rounded,
                        color: white,
                        size: 40,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'EoUserLoader',
                      style: TextStyle(
                        color: white,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Perfil: ${widget.profileName} • Mods selecionados: ${widget.selectedMods.isEmpty ? 'Nenhum' : widget.selectedMods.join(', ')}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                    const Spacer(),
                    const Text(
                      'INICIALIZAÇÃO DO PERFIL',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 8,
                        letterSpacing: .7,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 26),
              Expanded(
                flex: 6,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'INICIALIZAÇÃO',
                      style: TextStyle(
                        color: muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Icon(
                        _starting
                            ? Icons.sync
                            : _installed == true
                                ? Icons.check_circle
                                : _installed == false
                                    ? Icons.cancel_outlined
                                    : Icons.info_outline,
                        color: white,
                        size: 19,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          _status,
                          style: const TextStyle(
                            color: white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (_starting)
                        const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: white,
                          ),
                        ),
                    ]),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF171717),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: muted,
                            fontFamily: 'monospace',
                            fontSize: 10,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _starting ? null : _startGame,
                      icon: Icon(_starting
                          ? Icons.hourglass_top
                          : Icons.play_arrow_rounded),
                      label: Text(_starting
                          ? 'Verificando...'
                          : 'JOGAR COM ESTE PERFIL'),
                      style: FilledButton.styleFrom(
                        backgroundColor: white,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Este teste abre o jogo original. Os mods ainda não são carregados nesta etapa.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white38, fontSize: 9),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
