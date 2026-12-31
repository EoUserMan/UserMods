import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color _panelSurface = Color(0xFF111111);
const Color _panelRaised = Color(0xFF1B1B1B);
const Color _panelLine = Color(0xFF303030);
const Color _panelText = Color(0xFFF4F4F4);
const Color _panelMuted = Color(0xFF999999);

class UserModsPanelPage extends StatefulWidget {
  const UserModsPanelPage({super.key});
  @override
  State<UserModsPanelPage> createState() => _UserModsPanelPageState();
}

class _UserModsPanelPageState extends State<UserModsPanelPage> {
  static const _storageKey = 'usermods_game_panel_v1';
  static const _bridge = MethodChannel('com.eouser.usermods/among');

  int _fpsLimit = 60;
  String _keyboardMode = 'Automático';
  double _mouseSensitivity = .5;
  double _controlScale = 1;
  bool _showFps = true;
  bool _showCursor = true;
  bool _compactHud = false;
  bool _reduceEffects = false;
  bool _hapticFeedback = false;
  bool _autoDetect = true;
  bool _loading = true;
  bool _detectingInputs = false;
  bool _hasKeyboard = false;
  bool _hasMouse = false;

  String get _inputStatus {
    if (_keyboardMode == 'Desligado') return 'Modo desativado pela preferência';
    if (_keyboardMode == 'Ligado') return 'Modo solicitado manualmente';
    if (!_autoDetect) return 'Detecção automática pausada nas configurações';
    if (_hasKeyboard || _hasMouse) {
      final devices = <String>[
        if (_hasKeyboard) 'teclado',
        if (_hasMouse) 'mouse',
      ].join(' e ');
      return 'Automático: $devices detectado(s)';
    }
    return 'Automático: aguardando teclado ou mouse';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null) {
      try {
        final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        _fpsLimit = (data['fpsLimit'] as num?)?.toInt() ?? 60;
        _keyboardMode = data['keyboardMode'] as String? ?? 'Automático';
        _mouseSensitivity = (data['mouseSensitivity'] as num?)?.toDouble() ?? .5;
        _controlScale = (data['controlScale'] as num?)?.toDouble() ?? 1;
        _showFps = data['showFps'] as bool? ?? true;
        _showCursor = data['showCursor'] as bool? ?? true;
        _compactHud = data['compactHud'] as bool? ?? false;
        _reduceEffects = data['reduceEffects'] as bool? ?? false;
        _hapticFeedback = data['hapticFeedback'] as bool? ?? false;
        _autoDetect = data['autoDetect'] as bool? ?? true;
      } catch (_) {}
    }
    if (mounted) setState(() => _loading = false);
    if (_autoDetect) _detectInputDevices();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode({
      'fpsLimit': _fpsLimit,
      'keyboardMode': _keyboardMode,
      'mouseSensitivity': _mouseSensitivity,
      'controlScale': _controlScale,
      'showFps': _showFps,
      'showCursor': _showCursor,
      'compactHud': _compactHud,
      'reduceEffects': _reduceEffects,
      'hapticFeedback': _hapticFeedback,
      'autoDetect': _autoDetect,
    }));
  }

  Future<void> _detectInputDevices() async {
    if (_detectingInputs) return;
    setState(() => _detectingInputs = true);
    try {
      final info = await _bridge.invokeMapMethod<String, dynamic>('inputDevices');
      if (!mounted) return;
      setState(() {
        _hasKeyboard = info?['hasKeyboard'] == true;
        _hasMouse = info?['hasMouse'] == true;
      });
    } on PlatformException {
      // Versões antigas do bridge podem não oferecer detecção de periféricos.
    } on MissingPluginException {
      // Mantém a tela utilizável em testes e versões sem bridge nativo.
    } finally {
      if (mounted) setState(() => _detectingInputs = false);
    }
  }

  Future<void> _update(VoidCallback change) async {
    setState(change);
    await _save();
  }

  Widget _section({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: _panelSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _panelLine),
      ),
      child: Material(
        color: _panelSurface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _panelRaised,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: _panelText, size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(color: _panelMuted, fontSize: 8)),
              ],
            )),
          ]),
          const SizedBox(height: 14),
          ...children,
          ],
        ),
      ),
    );
  }

  Widget _switch({
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      activeColor: _panelText,
      title: Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
      subtitle: Text(description, style: const TextStyle(color: _panelMuted, fontSize: 8, height: 1.4)),
      value: value,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _panelText));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(17, 12, 17, 28),
      children: [
        const Text('GAME CONTROL CENTER',
            style: TextStyle(color: _panelMuted, fontSize: 8, letterSpacing: 1.3)),
        const SizedBox(height: 7),
        const Text('Painel UserMods',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, height: 1.1)),
        const SizedBox(height: 6),
        const Text('Central de preferências do jogo, periféricos e interface.',
            style: TextStyle(color: _panelMuted, fontSize: 9, height: 1.5)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF292929), Color(0xFF101010)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF444444)),
          ),
          child: const Row(children: [
            Icon(Icons.tune_rounded, size: 28),
            SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CONFIGURAÇÃO DO JOGADOR',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                SizedBox(height: 5),
                Text('Preferências salvas neste aparelho.',
                    style: TextStyle(color: _panelMuted, fontSize: 8)),
              ],
            )),
            Icon(Icons.settings_input_component_rounded, size: 21, color: _panelMuted),
          ]),
        ),
        const SizedBox(height: 13),
        _section(
          icon: Icons.speed_rounded,
          title: 'FPS E DESEMPENHO',
          subtitle: 'Limites e indicadores do painel',
          children: [
            const Text('Limite de FPS preferido',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
            const SizedBox(height: 7),
            SizedBox(
              width: double.infinity,
              child: DropdownButton<int>(
                isExpanded: true,
                value: _fpsLimit,
                dropdownColor: _panelRaised,
                underline: const SizedBox.shrink(),
                items: const [30, 45, 60, 90, 120].map((value) =>
                  DropdownMenuItem(value: value, child: Text('$value FPS',
                    style: const TextStyle(fontSize: 10)))).toList(),
                onChanged: (value) {
                  if (value != null) _update(() => _fpsLimit = value);
                },
              ),
            ),
            const Divider(color: _panelLine, height: 15),
            _switch(
              title: 'Exibir indicador de FPS',
              description: 'Guarda a preferência de exibição do contador.',
              value: _showFps,
              onChanged: (value) => _update(() => _showFps = value),
            ),
            _switch(
              title: 'Reduzir efeitos visuais',
              description: 'Preferência para integrações compatíveis com o runtime.',
              value: _reduceEffects,
              onChanged: (value) => _update(() => _reduceEffects = value),
            ),
          ],
        ),
        _section(
          icon: Icons.keyboard_alt_outlined,
          title: 'TECLADO E MOUSE',
          subtitle: 'Modo de entrada e detecção de periféricos',
          children: [
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'Ligado', label: Text('Ligado')),
                ButtonSegment(value: 'Automático', label: Text('Auto')),
                ButtonSegment(value: 'Desligado', label: Text('Desligado')),
              ],
              selected: {_keyboardMode},
              onSelectionChanged: (values) async {
                final mode = values.first;
                await _update(() => _keyboardMode = mode);
                if (mode == 'Automático' && _autoDetect) _detectInputDevices();
              },
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: _panelRaised, borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Icon(
                  (_hasKeyboard || _hasMouse) ? Icons.usb_rounded : Icons.usb_off_rounded,
                  color: _panelText,
                  size: 19,
                ),
                const SizedBox(width: 9),
                Expanded(child: Text(_inputStatus,
                    style: const TextStyle(color: _panelMuted, fontSize: 8))),
                IconButton(
                  tooltip: 'Detectar novamente',
                  onPressed: _detectingInputs ? null : _detectInputDevices,
                  icon: _detectingInputs
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded, size: 18),
                ),
              ]),
            ),
            _switch(
              title: 'Detectar automaticamente',
              description: 'O modo Automático usa a presença de teclado e mouse físicos.',
              value: _autoDetect,
              onChanged: (value) async {
                await _update(() => _autoDetect = value);
                if (value) _detectInputDevices();
              },
            ),
            _switch(
              title: 'Mostrar cursor preferido',
              description: 'Guarda a preferência para interfaces compatíveis.',
              value: _showCursor,
              onChanged: (value) => _update(() => _showCursor = value),
            ),
            const SizedBox(height: 7),
            Text('Sensibilidade do mouse  ' + (_mouseSensitivity * 100).round().toString() + '%',
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700)),
            Slider(
              value: _mouseSensitivity,
              min: .1,
              max: 1,
              divisions: 18,
              onChanged: (value) => setState(() => _mouseSensitivity = value),
              onChangeEnd: (_) => _save(),
            ),
          ],
        ),
        _section(
          icon: Icons.gamepad_outlined,
          title: 'CONTROLES',
          subtitle: 'Escala e resposta dos controles',
          children: [
            Text('Tamanho dos controles  ' + (_controlScale * 100).round().toString() + '%',
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700)),
            Slider(
              value: _controlScale,
              min: .7,
              max: 1.5,
              divisions: 16,
              onChanged: (value) => setState(() => _controlScale = value),
              onChangeEnd: (_) => _save(),
            ),
            _switch(
              title: 'Resposta tátil',
              description: 'Preferência de vibração quando suportada.',
              value: _hapticFeedback,
              onChanged: (value) => _update(() => _hapticFeedback = value),
            ),
          ],
        ),
        _section(
          icon: Icons.dashboard_customize_outlined,
          title: 'INTERFACE',
          subtitle: 'Organização visual do jogo',
          children: [
            _switch(
              title: 'Interface compacta',
              description: 'Solicita uma disposição mais compacta ao runtime compatível.',
              value: _compactHud,
              onChanged: (value) => _update(() => _compactHud = value),
            ),
            const Text(
              'As opções desta tela são persistidas no UserMods. Alterações internas no FPS, HUD e controles do Among Us dependem de suporte específico do runtime; o aplicativo não força configurações ocultas do jogo.',
              style: TextStyle(color: _panelMuted, fontSize: 8, height: 1.55),
            ),
          ],
        ),
      ],
    );
  }
}
