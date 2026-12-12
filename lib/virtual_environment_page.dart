import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class VirtualEnvironmentPage extends StatefulWidget {
  const VirtualEnvironmentPage({super.key});

  @override
  State<VirtualEnvironmentPage> createState() => _VirtualEnvironmentPageState();
}

class _VirtualEnvironmentPageState extends State<VirtualEnvironmentPage> {
  static const _steps = <String>[
    'Preparando o ambiente virtual...',
    'Verificando a instalação original do Among Us...',
    'Preparando a área isolada do jogo...',
    'Iniciando o EoUserLoader...',
    'Inicializando o runtime Unity/IL2CPP...',
  ];

  int _step = -1;
  bool _loading = false;
  bool _failed = false;

  double get _progress => _step < 0 ? 0 : (_step + 1) / _steps.length;

  Future<void> _startPreview() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
      _step = 0;
    });

    for (var i = 0; i < _steps.length; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 850));
      if (!mounted) return;
      setState(() => _step = i);
    }

    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    const muted = Color(0xFF9A9A9A);
    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
          children: [
            Row(children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back, color: white),
              ),
              const SizedBox(width: 5),
              const Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('UserMods Clone', style: TextStyle(color: white, fontSize: 20, fontWeight: FontWeight.w900)),
                  Text('Ambiente virtual • Prévia do EoUserLoader', style: TextStyle(color: muted, fontSize: 11)),
                ],
              )),
              const Icon(Icons.layers_rounded, color: white, size: 25),
            ]),
            const SizedBox(height: 8),
            Center(
              child: Container(
                width: 116,
                height: 116,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24, width: 1.5),
                  color: const Color(0xFF111111),
                ),
                child: const Icon(Icons.rocket_launch_rounded, color: white, size: 52),
              ),
            ),
            const SizedBox(height: 25),
            const Center(child: Text(
              'EoUserLoader',
              style: TextStyle(color: white, fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: 1.1),
            )),
            const SizedBox(height: 8),
            const Center(child: Text(
              'Preparando sua cópia virtual do Among Us',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12),
            )),
            const SizedBox(height: 14),
            if (_loading || _failed) ...[
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('INICIALIZAÇÃO', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
                Text((_progress * 100).round().toString() + '%', style: const TextStyle(color: white, fontSize: 12, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 7,
                  backgroundColor: Colors.white12,
                  valueColor: const AlwaysStoppedAnimation<Color>(white),
                ),
              ),
              const SizedBox(height: 22),
              ...List.generate(_steps.length, (index) {
                final complete = _step > index || (_failed && _step >= index);
                final active = _loading && _step == index;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 13),
                  child: Row(children: [
                    Icon(
                      complete ? Icons.check_circle : active ? Icons.sync : Icons.circle_outlined,
                      color: complete || active ? white : Colors.white30,
                      size: 17,
                    ),
                    const SizedBox(width: 11),
                    Expanded(child: Text(
                      _steps[index],
                      style: TextStyle(color: complete || active ? white : muted, fontSize: 12),
                    )),
                    if (active) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8, color: white)),
                  ]),
                );
              }),
            ] else ...[
              const Text('PRONTO PARA TESTAR', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
              const SizedBox(height: 10),
              const Text(
                'Esta prévia mostra a sequência visual de inicialização. A cópia real do jogo e o runtime virtual ainda não estão conectados.',
                style: TextStyle(color: muted, height: 1.5, fontSize: 12),
              ),
            ],
            if (_failed) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF171717),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white30),
                ),
                child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.error_outline_rounded, color: white, size: 20),
                    SizedBox(width: 9),
                    Expanded(child: Text('O ambiente não conseguiu iniciar', style: TextStyle(color: white, fontWeight: FontWeight.w800, fontSize: 13))),
                  ]),
                  SizedBox(height: 10),
                  Text(
                    'FALHA: VIRTUAL_RUNTIME_NOT_CONNECTED\nO EoUserLoader chegou à etapa de inicialização, mas o backend de virtualização ainda não foi integrado.\n\nO UserMods permaneceu aberto; esta é uma falha controlada de demonstração, não um crash real.',
                    style: TextStyle(color: muted, fontFamily: 'monospace', fontSize: 10, height: 1.55),
                  ),
                ]),
              ),
              const SizedBox(height: 17),
              OutlinedButton.icon(
                onPressed: () => setState(() { _failed = false; _step = -1; }),
                icon: const Icon(Icons.description_outlined),
                label: const Text('Fechar relatório'),
                style: OutlinedButton.styleFrom(foregroundColor: white, side: const BorderSide(color: Colors.white38)),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _loading ? null : _startPreview,
                icon: Icon(_failed ? Icons.refresh_rounded : Icons.play_arrow_rounded),
                label: Text(_loading ? 'Carregando ambiente...' : _failed ? 'Tentar novamente' : 'Iniciar ambiente virtual'),
                style: FilledButton.styleFrom(
                  backgroundColor: white,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Center(child: Text(
              'PRÉVIA VISUAL • NÃO INICIA O AMONG US REAL',
              style: TextStyle(color: Colors.white38, fontSize: 9, letterSpacing: 1),
              textAlign: TextAlign.center,
            )),
          ],
        ),
      ),
    );
  }
}
