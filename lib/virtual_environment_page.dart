import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class VirtualEnvironmentPage extends StatefulWidget {
  final String profileName;
  final List<String> selectedMods;
  const VirtualEnvironmentPage({super.key, this.profileName = 'Perfil', this.selectedMods = const []});
  @override
  State<VirtualEnvironmentPage> createState() => _VirtualEnvironmentPageState();
}

class _VirtualEnvironmentPageState extends State<VirtualEnvironmentPage> {
  static const _steps = <String>[
    'Preparando o ambiente virtual',
    'Verificando a instalação original',
    'Preparando a cópia isolada do Among Us',
    'Iniciando o EoUserLoader',
    'Inicializando o runtime Unity/IL2CPP',
  ];
  int _step = -1;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
    super.dispose();
  }

  double get _progress => _step < 0 ? 0 : (_step + 1) / _steps.length;

  Future<void> _startPreview() async {
    if (_loading) return;
    setState(() { _loading = true; _failed = false; _step = 0; });
    for (var i = 0; i < _steps.length; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 850));
      if (!mounted) return;
      setState(() => _step = i);
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    setState(() { _loading = false; _failed = true; });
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
                      IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back, color: white)),
                      Expanded(child: Text('UserMods • ${widget.profileName}', style: const TextStyle(color: white, fontSize: 19, fontWeight: FontWeight.w900))),
                      const Icon(Icons.layers_rounded, color: white),
                    ]),
                    const Spacer(),
                    Container(
                      width: 82, height: 82,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF111111), border: Border.all(color: Colors.white24)),
                      child: const Icon(Icons.rocket_launch_rounded, color: white, size: 40),
                    ),
                    const SizedBox(height: 12),
                    const Text('EoUserLoader', style: TextStyle(color: white, fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: 1)),
                    const SizedBox(height: 5),
                    Text('Perfil: ${widget.profileName} • Mods: ${widget.selectedMods.isEmpty ? 'Nenhum' : widget.selectedMods.join(', ')}', textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 11)),
                    const Spacer(),
                    const Text('PRÉVIA VISUAL • NÃO INICIA O JOGO REAL', style: TextStyle(color: Colors.white38, fontSize: 8, letterSpacing: .7)),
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
                    Text(_loading || _failed ? 'INICIALIZAÇÃO' : 'AMBIENTE VIRTUAL', style: const TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                    const SizedBox(height: 9),
                    if (_loading || _failed) ...[
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        const Text('Progresso', style: TextStyle(color: muted, fontSize: 11)),
                        Text('${(_progress * 100).round()}%', style: const TextStyle(color: white, fontWeight: FontWeight.w800)),
                      ]),
                      const SizedBox(height: 7),
                      ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: _progress, minHeight: 6, backgroundColor: Colors.white12, valueColor: const AlwaysStoppedAnimation<Color>(white))),
                      const SizedBox(height: 15),
                      ...List.generate(_steps.length, (i) {
                        final done = _step > i || (_failed && _step >= i);
                        final active = _loading && _step == i;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Row(children: [
                            Icon(done ? Icons.check_circle : active ? Icons.sync : Icons.circle_outlined, size: 16, color: done || active ? white : Colors.white30),
                            const SizedBox(width: 9),
                            Expanded(child: Text(_steps[i], style: TextStyle(color: done || active ? white : muted, fontSize: 11))),
                            if (active) const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 1.7, color: white)),
                          ]),
                        );
                      }),
                    ] else
                      const Text('A tela de carregamento será exibida na horizontal, dentro do ambiente virtual, antes de abrir a cópia do jogo.', style: TextStyle(color: muted, fontSize: 12, height: 1.5)),
                    if (_failed) ...[
                      const SizedBox(height: 7),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(color: const Color(0xFF171717), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white24)),
                        child: const Text('FALHA: VIRTUAL_RUNTIME_NOT_CONNECTED\nO backend de virtualização ainda não foi integrado. Falha controlada de demonstração; o UserMods continua aberto.', style: TextStyle(color: muted, fontFamily: 'monospace', fontSize: 9, height: 1.4)),
                      ),
                    ],
                    const SizedBox(height: 13),
                    FilledButton.icon(
                      onPressed: _loading ? null : _startPreview,
                      icon: Icon(_failed ? Icons.refresh : Icons.play_arrow_rounded),
                      label: Text(_loading ? 'Carregando...' : _failed ? 'Tentar novamente' : 'Iniciar ambiente virtual'),
                      style: FilledButton.styleFrom(backgroundColor: white, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 12)),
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
