import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game_account_service.dart';
import 'profiles_page.dart';
import 'panel_page.dart';
import 'community_page.dart';
import 'settings_page.dart';

const Color ink = Color(0xFF050505);
const Color panel = Color(0xFF111111);
const Color raised = Color(0xFF191919);
const Color line = Color(0xFF303030);
const Color paper = Color(0xFFF4F4F4);
const Color muted = Color(0xFF999999);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const UserModsApp());
}

class UserModsApp extends StatelessWidget {
  const UserModsApp({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ink,
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.white,
        brightness: Brightness.dark,
        surface: panel,
      ),
      fontFamily: 'VCR OSD Mono',
      useMaterial3: true,
      dividerColor: line,
      appBarTheme: const AppBarTheme(
        backgroundColor: ink,
        foregroundColor: paper,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'VCR OSD Mono',
          color: paper,
          fontSize: 13,
          fontWeight: FontWeight.w900,
          letterSpacing: .5,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: raised,
        labelStyle: const TextStyle(color: muted, fontSize: 11),
        hintStyle: const TextStyle(color: muted, fontSize: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: Colors.white, width: 1.2),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titleTextStyle: const TextStyle(
          fontFamily: 'VCR OSD Mono',
          color: paper,
          fontSize: 15,
          fontWeight: FontWeight.w900,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: 'VCR OSD Mono',
          color: muted,
          fontSize: 10,
          height: 1.5,
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Color(0xFF202020),
        contentTextStyle: TextStyle(
          fontFamily: 'VCR OSD Mono',
          color: paper,
          fontSize: 10,
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );

    return MaterialApp(
      title: 'UserMods',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: const UserModsShell(),
    );
  }
}

class UserModsShell extends StatefulWidget {
  const UserModsShell({super.key});
  @override
  State<UserModsShell> createState() => _UserModsShellState();
}
class _UserModsShellState extends State<UserModsShell> with WidgetsBindingObserver {
  int _tab = 0;
  bool _handlingLoginCallback = false;
  static const List<Widget> _pages = [
    UserModsPanelPage(), ProfilesPage(), ModsPage(), CommunityPage(), OptimizationPage(), LogsPage()
  ];
  static const _titles = [
    'Painel UserMods', 'Perfis', 'Biblioteca de mods', 'Jogar comigo', 'Optimizar', 'Logs'
  ];
  static const _subtitles = [
    'Controles de jogo, periféricos e interface.',
    'Seus ambientes e configurações salvos.',
    'Arquivos locais e ferramentas disponíveis.',
    'Fila, chat e salas da comunidade UserMods.',
    'Preferências de desempenho do UserMods.',
    'Diagnóstico e atividade do aplicativo.',
  ];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumeGameLoginCallback());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _consumeGameLoginCallback();
  }

  void _openSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const SettingsPage()));

  Future<void> _consumeGameLoginCallback() async {
    if (_handlingLoginCallback) return;
    _handlingLoginCallback = true;
    try {
      final callback = await GameAccountService.consumeLoginCallback();
      if (callback == null || callback.trim().isEmpty) return;

      final account = await GameAccountService.acceptLoginCallback(callback);
      if (mounted) {
        final displayName = account.name.isEmpty ? 'conta Google' : account.name;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Login recebido da Innersloth: $displayName.')),
        );
      }

      if (await GameAccountService.consumePlayAfterLogin()) {
        await GameAccountService.launchGame();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível validar o login: $error')),
        );
      }
    } finally {
      _handlingLoginCallback = false;
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ink,
    body: SafeArea(child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(17, 13, 13, 14),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset(
              'assets/images/usermods_icon.webp',
              width: 43,
              height: 43,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 11),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('USERMODS', style: TextStyle(fontSize: 16, height: 1, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
            SizedBox(height: 5),
            Text('EOUSER  /  ANDROID TOOLKIT', style: TextStyle(color: muted, fontSize: 7, letterSpacing: .65)),
          ])),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(color: panel, border: Border.all(color: line), borderRadius: BorderRadius.circular(7)),
            child: const Text('2.5.1', style: TextStyle(color: paper, fontSize: 9, fontWeight: FontWeight.w900))),
          const SizedBox(width: 5),
          IconButton(tooltip: 'Configurações', onPressed: _openSettings,
            style: IconButton.styleFrom(backgroundColor: panel, side: const BorderSide(color: line),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9))),
            icon: const Icon(Icons.settings_outlined, size: 20)),
          const SizedBox(width: 4),
        ]),
      ),
      Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(17, 0, 17, 12),
        padding: const EdgeInsets.fromLTRB(15, 13, 13, 13),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF202020), Color(0xFF101010)]),
          border: Border.all(color: const Color(0xFF393939)), borderRadius: BorderRadius.circular(15)),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('PAINEL  /  0${_tab + 1}', style: const TextStyle(color: muted, fontSize: 7, letterSpacing: 1)),
            const SizedBox(height: 7),
            Text(_titles[_tab], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, height: 1.1)),
            const SizedBox(height: 5),
            Text(_subtitles[_tab], style: const TextStyle(color: muted, fontSize: 8, height: 1.4)),
          ])),
          Container(width: 42, height: 42,
            decoration: BoxDecoration(color: const Color(0xFF292929), borderRadius: BorderRadius.circular(12)),
            child: _tab == 2
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/images/usermods_icon.webp',
                      width: 42,
                      height: 42,
                      fit: BoxFit.cover,
                    ),
                  )
                : Icon(
                    [Icons.tune_rounded, Icons.folder_copy_outlined, Icons.apps_outlined, Icons.groups_rounded, Icons.speed_rounded, Icons.terminal_rounded][_tab],
                    color: paper,
                    size: 22,
                  )),
        ]),
      ),
      Expanded(child: IndexedStack(index: _tab, children: _pages)),
    ])),
    bottomNavigationBar: Container(
      decoration: const BoxDecoration(color: Color(0xFF080808), border: Border(top: BorderSide(color: line, width: .8))),
      child: NavigationBar(
        height: 69, backgroundColor: Colors.transparent, indicatorColor: const Color(0xFF303030),
        elevation: 0, selectedIndex: _tab,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (value) => setState(() => _tab = value),
        destinations: [
          NavigationDestination(icon: Icon(Icons.tune_outlined, size: 19), selectedIcon: Icon(Icons.tune_rounded, size: 19), label: 'Painel'),
          NavigationDestination(icon: Icon(Icons.folder_open_outlined, size: 19), selectedIcon: Icon(Icons.folder_rounded, size: 19), label: 'Perfis'),
          NavigationDestination(
            icon: Image.asset('assets/images/usermods_icon.webp', width: 23, height: 23, fit: BoxFit.cover),
            selectedIcon: Image.asset('assets/images/usermods_icon.webp', width: 23, height: 23, fit: BoxFit.cover),
            label: 'Mods',
          ),
          NavigationDestination(icon: Icon(Icons.groups_outlined, size: 19), selectedIcon: Icon(Icons.groups_rounded, size: 19), label: 'Jogar'),
          NavigationDestination(icon: Icon(Icons.speed_outlined, size: 19), selectedIcon: Icon(Icons.speed_rounded, size: 19), label: 'Optimizar'),
          NavigationDestination(icon: Icon(Icons.terminal_outlined, size: 19), selectedIcon: Icon(Icons.terminal_rounded, size: 19), label: 'Logs'),
        ],
      ),
    ),
  );
}

class PageHeading extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String subtitle;

  const PageHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow.toUpperCase(),
          style: const TextStyle(
            color: muted,
            fontSize: 8,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          title,
          style: const TextStyle(
            color: paper,
            fontSize: 23,
            height: 1.08,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          subtitle,
          style: const TextStyle(color: muted, fontSize: 10, height: 1.55),
        ),
      ],
    );
  }
}

class Surface extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;

  const Surface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(15),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: line, width: .9),
      ),
      child: child,
    );
  }
}

class ModsPage extends StatefulWidget {
  const ModsPage({super.key});

  @override
  State<ModsPage> createState() => _ModsPageState();
}

class _ModsPageState extends State<ModsPage> {
  static const _key = 'usermods_imported_dlls';
  static const _regionsKey = 'usermods_custom_regions_v1';
  static const List<Map<String, String>> _officialRegions = [
    {'name': 'North America', 'code': 'NA', 'host': 'Servidor oficial'},
    {'name': 'Europe', 'code': 'EU', 'host': 'Servidor oficial'},
    {'name': 'Asia', 'code': 'AS', 'host': 'Servidor oficial'},
  ];
  List<Map<String, String>> _customRegions = [];
  bool _loading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _files = [];

  @override
  void initState() {
    super.initState();
    _load();
    _loadRegions();
  }

  Future<void> _loadRegions() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_regionsKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as List;
      final values = decoded.whereType<Map>().map((e) => Map<String, String>.from(
        e.map((key, value) => MapEntry(key.toString(), value.toString())),
      )).toList();
      if (mounted) setState(() => _customRegions = values);
    } catch (_) {}
  }

  Future<void> _saveRegions() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_regionsKey, jsonEncode(_customRegions));
  }

  Future<void> _addRegion() async {
    final name = TextEditingController();
    final host = TextEditingController();
    final port = TextEditingController(text: '443');
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Adicionar região'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome da região')),
            const SizedBox(height: 8),
            TextField(
              controller: host,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Endereço HTTPS da região',
                hintText: 'https://servidor.exemplo.com',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: port,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Porta HTTPS'),
            ),
            const SizedBox(height: 10),
            const Text(
              'Use o endereço HTTPS fornecido pelo administrador do servidor. O UserMods abrirá o link oficial de integração do Among Us para registrar a região.',
              style: TextStyle(color: muted, fontSize: 9, height: 1.45),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('CANCELAR')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ADICIONAR')),
        ],
      ),
    );
    if (accepted == true) {
      final regionName = name.text.trim();
      var serverHost = host.text.trim();
      final serverPort = port.text.trim();
      final validPort = int.tryParse(serverPort);
      if (serverHost.isNotEmpty && !serverHost.toLowerCase().startsWith('https://')) {
        serverHost = 'https://$serverHost';
      }
      final parsedUrl = Uri.tryParse(serverHost);
      if (regionName.isEmpty ||
          serverHost.isEmpty ||
          parsedUrl == null ||
          parsedUrl.scheme != 'https' ||
          parsedUrl.host.isEmpty ||
          parsedUrl.userInfo.isNotEmpty ||
          parsedUrl.query.isNotEmpty ||
          parsedUrl.fragment.isNotEmpty ||
          validPort == null ||
          validPort < 1 ||
          validPort > 65535) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Informe nome, endereço HTTPS válido e porta entre 1 e 65535.')),
          );
        }
      } else {
        final region = {
          'name': regionName,
          'code': 'CUSTOM',
          'host': serverHost,
          'port': serverPort,
        };
        setState(() => _customRegions.add(region));
        await _saveRegions();
        await _installRegion(region);
      }
    }
    name.dispose();
    host.dispose();
    port.dispose();
  }

  Future<void> _installRegion(Map<String, String> region) async {
    try {
      await GameAccountService.installRegion(
        name: region['name'] ?? 'UserMods Region',
        serverUrl: region['host'] ?? '',
        port: int.tryParse(region['port'] ?? '443') ?? 443,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Enviando "${region['name']}" para o Among Us. Se aparecer uma confirmação, aceite.')),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? 'Não foi possível abrir o Among Us para instalar a região.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Falha ao instalar região: $error')),
        );
      }
    }
  }

  Future<void> _removeRegion(int index) async {
    setState(() => _customRegions.removeAt(index));
    await _saveRegions();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    final result = <Map<String, dynamic>>[];
    if (raw != null) {
      try {
        for (final value in jsonDecode(raw) as List) {
          if (value is Map) {
            final entry = Map<String, dynamic>.from(value);
            final path = entry['path']?.toString() ?? '';
            if (path.isNotEmpty && await File(path).exists()) result.add(entry);
          }
        }
      } catch (_) {}
    }
    if (mounted) setState(() { _files = result; _loading = false; });
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_files));
  }

  Future<void> _import() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['dll'],
      );
      if (result.isEmpty) return;
      final support = await getApplicationSupportDirectory();
      final folder = Directory(support.path + '/eouserloader/imported-mods');
      await folder.create(recursive: true);
      var count = 0;
      for (final picked in result) {
        final sourcePath = picked.path;
        if (sourcePath == null || sourcePath.isEmpty) continue;
        final source = File(sourcePath);
        if (!await source.exists()) continue;
        final safe = picked.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        var target = File(folder.path + '/' + safe);
        if (await target.exists()) {
          final dot = safe.lastIndexOf('.');
          final stem = dot > 0 ? safe.substring(0, dot) : safe;
          final ext = dot > 0 ? safe.substring(dot) : '.dll';
          target = File(folder.path + '/' + stem + '_' + DateTime.now().microsecondsSinceEpoch.toString() + ext);
        }
        await source.copy(target.path);
        _files.insert(0, {
          'name': picked.name,
          'path': target.path,
          'size': await target.length(),
        });
        count++;
      }
      await _save();
      if (mounted && count > 0) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$count arquivo(s) importado(s).')));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Falha ao importar: $error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(int index) async {
    final path = _files[index]['path']?.toString();
    if (path != null) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    setState(() => _files.removeAt(index));
    await _save();
  }

  String _size(dynamic value) {
    final bytes = value is num ? value.toInt() : 0;
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1048576) return (bytes / 1024).toStringAsFixed(1) + ' KB';
    return (bytes / 1048576).toStringAsFixed(1) + ' MB';
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 9, 18, 26),
      children: [
        const PageHeading(
          eyebrow: 'Biblioteca',
          title: 'Mods',
          subtitle: 'Gerencie seus arquivos e consulte os mods do catálogo.',
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(child: Text('REGIÕES', style: TextStyle(color: muted, fontSize: 9, letterSpacing: 1))),
            TextButton.icon(onPressed: _addRegion, icon: const Icon(Icons.add, size: 15), label: const Text('ADICIONAR')),
          ],
        ),
        const SizedBox(height: 8),
        Surface(
          padding: const EdgeInsets.all(11),
          child: Column(
            children: [
              ..._officialRegions.map((region) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  const Icon(Icons.public, size: 17, color: paper),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(region['name']!, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                    Text(region['host']!, style: const TextStyle(color: muted, fontSize: 8)),
                  ])),
                  Text(region['code']!, style: const TextStyle(color: muted, fontSize: 9, fontWeight: FontWeight.w800)),
                ]),
              )),
              if (_customRegions.isNotEmpty) const Divider(color: line, height: 16),
              ...List.generate(_customRegions.length, (index) {
                final region = _customRegions[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    const Icon(Icons.dns_outlined, size: 17, color: paper),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(region['name'] ?? 'Região personalizada', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                      Text('${region['host'] ?? ''}:${region['port'] ?? '443'}', style: const TextStyle(color: muted, fontSize: 8), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ])),
                    IconButton(
                      onPressed: () => _installRegion(region),
                      icon: const Icon(Icons.install_mobile_outlined, color: paper, size: 18),
                      tooltip: 'Instalar no Among Us',
                    ),
                    IconButton(onPressed: () => _removeRegion(index), icon: const Icon(Icons.delete_outline, color: muted, size: 17), tooltip: 'Remover região'),
                  ]),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text('CATÁLOGO INICIAL', style: TextStyle(color: muted, fontSize: 9, letterSpacing: 1)),
        const SizedBox(height: 9),
        _mod('OnePlayer', 'Experiência com um jogador.', Icons.person_outline, 'PLANEJADO'),
        const SizedBox(height: 8),
        _mod('Color', 'Personalização de cores no jogo.', Icons.palette_outlined, 'PLANEJADO'),
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(child: Text('ARQUIVOS IMPORTADOS', style: TextStyle(color: muted, fontSize: 9, letterSpacing: 1))),
            Text(_files.length.toString().padLeft(2, '0'), style: const TextStyle(color: muted, fontSize: 9)),
          ],
        ),
        const SizedBox(height: 9),
        OutlinedButton.icon(
          onPressed: _busy ? null : _import,
          icon: _busy
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.add, size: 17),
          label: Text(_busy ? 'IMPORTANDO...' : 'IMPORTAR DLL'),
        ),
        const SizedBox(height: 9),
        if (_loading)
          const Center(child: CircularProgressIndicator(color: Colors.white))
        else if (_files.isEmpty)
          const Surface(
            child: Column(
              children: [
                Icon(Icons.inbox_outlined, color: muted, size: 25),
                SizedBox(height: 8),
                Text('Nenhum arquivo importado.', style: TextStyle(color: muted, fontSize: 9)),
              ],
            ),
          )
        else
          ...List.generate(_files.length, (index) {
            final item = _files[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Surface(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(
                  children: [
                    const Icon(Icons.insert_drive_file_outlined, color: paper, size: 19),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item['name']?.toString() ?? 'mod.dll', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10)),
                          const SizedBox(height: 4),
                          Text(_size(item['size']), style: const TextStyle(color: muted, fontSize: 8)),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => _remove(index),
                      icon: const Icon(Icons.delete_outline, size: 19, color: muted),
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 9),
        const Text(
          'Importar apenas copia DLLs para o armazenamento privado. Isso não executa nem ativa os arquivos no Among Us.',
          style: TextStyle(color: muted, fontSize: 9, height: 1.5),
        ),
      ],
    );
  }

  void _showModDetails(String name, String description, IconData icon) {
    final isOnePlayer = name == 'OnePlayer';
    final details = isOnePlayer
        ? 'Mod planejado para oferecer uma experiência de partida individual. A proposta é permitir jogar em um formato solo, sem depender de uma sala com outros participantes.'
        : 'Mod planejado para personalização de cores no Among Us. A proposta é ampliar as opções visuais de cores disponíveis ao jogador.';
    final features = isOnePlayer
        ? const ['Categoria: Jogabilidade', 'Foco: experiência individual', 'Disponibilidade: em planejamento']
        : const ['Categoria: Personalização', 'Foco: cores dos jogadores', 'Disponibilidade: em planejamento'];

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        title: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: raised, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: paper, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
        ]),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(details, style: const TextStyle(color: paper, fontSize: 11, height: 1.55)),
              const SizedBox(height: 17),
              const Text('INFORMAÇÕES', style: TextStyle(color: muted, fontSize: 9, letterSpacing: 1)),
              const SizedBox(height: 9),
              ...features.map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.info_outline, size: 14, color: muted),
                  const SizedBox(width: 8),
                  Expanded(child: Text(item, style: const TextStyle(color: paper, fontSize: 10))),
                ]),
              )),
              const SizedBox(height: 8),
              const Text(
                'Este mod ainda não pode ser ativado. A integração do carregador de mods compatível com Android precisa ser concluída antes que a ativação funcione.',
                style: TextStyle(color: muted, fontSize: 9, height: 1.5),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('FECHAR')),
          FilledButton(
            onPressed: null,
            child: const Text('AINDA NÃO DISPONÍVEL'),
          ),
        ],
      ),
    );
  }

  Widget _mod(String name, String description, IconData icon, String state) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showModDetails(name, description, icon),
      child: Surface(
        child: Row(
          children: [
            Container(
              width: 41,
              height: 41,
              decoration: BoxDecoration(color: raised, borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, color: paper, size: 21),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(description, style: const TextStyle(color: muted, fontSize: 9)),
                  const SizedBox(height: 6),
                  Text(state, style: const TextStyle(color: Colors.white70, fontSize: 8)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: muted, size: 18),
          ],
        ),
      ),
    );
  }
}

class OptimizationPage extends StatefulWidget {
  const OptimizationPage({super.key});

  @override
  State<OptimizationPage> createState() => _OptimizationPageState();
}

class _OptimizationPageState extends State<OptimizationPage> {
  static const _key = 'usermods_optimization_v2';
  final Map<String, bool> _values = {
    'Animações reduzidas': false,
    'Atualizações em segundo plano': false,
    'Alertas de manutenção': true,
  };
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      try {
        final saved = Map<String, dynamic>.from(jsonDecode(raw));
        for (final key in _values.keys.toList()) {
          if (saved[key] is bool) _values[key] = saved[key] as bool;
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _set(String key, bool value) async {
    setState(() => _values[key] = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_values));
  }

  String _description(String key) {
    if (key == 'Animações reduzidas') return 'Reduz efeitos visuais dentro do UserMods.';
    if (key == 'Atualizações em segundo plano') return 'Preferência para verificações futuras.';
    return 'Exibe avisos de manutenção no aplicativo.';
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 9, 18, 25),
      children: [
        const PageHeading(
          eyebrow: 'Desempenho',
          title: 'Optimizar',
          subtitle: 'Ajustes locais para deixar a interface mais leve.',
        ),
        const SizedBox(height: 20),
        const Surface(
          padding: EdgeInsets.all(17),
          child: Row(
            children: [
              Icon(Icons.speed_outlined, size: 30),
              SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MODO LEVE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                    SizedBox(height: 5),
                    Text('Preferências aplicadas ao próprio UserMods.', style: TextStyle(color: muted, fontSize: 9)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 19),
        const Text('PREFERÊNCIAS', style: TextStyle(color: muted, fontSize: 9, letterSpacing: 1)),
        const SizedBox(height: 9),
        if (_loading)
          const Center(child: CircularProgressIndicator(color: Colors.white))
        else
          ..._values.keys.map((key) => Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Surface(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 2),
              child: Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: Colors.white,
                  title: Text(key, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                  subtitle: Text(_description(key), style: const TextStyle(color: muted, fontSize: 8)),
                  value: _values[key]!,
                  onChanged: (value) => _set(key, value),
                ),
              ),
            ),
          )),
        const SizedBox(height: 9),
        const Text(
          'Essas opções não alteram o Android nem prometem aumentar o FPS do jogo. Otimizações externas exigem APIs e permissões específicas.',
          style: TextStyle(color: muted, fontSize: 9, height: 1.5),
        ),
      ],
    );
  }
}

class LogsPage extends StatefulWidget {
  const LogsPage({super.key});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  static const _key = 'usermods_local_logs_v1';
  static const MethodChannel _game = MethodChannel('com.eouser.usermods/among');
  List<String> _logs = [];
  bool _loading = true;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _logs = prefs.getStringList(_key) ?? [];
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _write(String message) async {
    final prefs = await SharedPreferences.getInstance();
    final stamp = DateTime.now().toIso8601String().replaceFirst('T', ' ');
    _logs.insert(0, '[' + stamp + '] ' + message);
    if (_logs.length > 100) _logs = _logs.take(100).toList();
    await prefs.setStringList(_key, _logs);
    if (mounted) setState(() {});
  }

  Future<void> _checkGame() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final result = await _game.invokeMapMethod<String, dynamic>('inspect');
      final installed = result?['installed'] == true;
      final version = result?['versionName']?.toString();
      final runtimeLogs =
          await _game.invokeListMethod<String>('collectRuntimeLogs') ?? const <String>[];

      if (runtimeLogs.isEmpty) {
        await _write(
          'Coleta concluída, mas nenhum log do BepInEx/runtime ficou acessível. '
          'Inicie o Among Us pelo UserMods, reproduza o aviso e tente coletar novamente.',
        );
      } else {
        final stamp = DateTime.now().toIso8601String().replaceFirst('T', ' ');
        final additions = runtimeLogs.take(90)
            .map((entry) => '[$stamp] $entry')
            .toList()
            .reversed
            .toList();
        _logs.insertAll(0, additions);
        if (_logs.length > 100) _logs = _logs.take(100).toList();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(_key, _logs);
        if (mounted) setState(() {});
      }

      await _write(installed
          ? 'Among Us encontrado' + (version == null ? '.' : ' • versão ' + version + '.')
          : 'Among Us não encontrado neste aparelho.');
    } on PlatformException catch (error) {
      await _write('Falha na verificação/coleta: ' + error.code + '.');
    } on MissingPluginException {
      await _write('Bridge Android indisponível nesta build.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _clear() async {
    _logs.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    if (mounted) setState(() {});
  }

  Future<void> _copyLogs() async {
    if (_logs.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _logs.reversed.join('\n')));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Logs copiados para a área de transferência.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 9, 18, 25),
      children: [
        const PageHeading(
          eyebrow: 'Diagnóstico local',
          title: 'Logs',
          subtitle: 'Eventos do UserMods e registros do FusionCore/BepInEx que o Android permite ler.',
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _checking ? null : _checkGame,
                icon: _checking
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.search, size: 16),
                label: const Text('VERIFICAR + COLETAR LOGS'),
              ),
            ),
            IconButton(
              onPressed: _logs.isEmpty || _loading ? null : _copyLogs,
              tooltip: 'Copiar todos os logs',
              icon: const Icon(Icons.copy, color: muted),
            ),
            IconButton(
              onPressed: _logs.isEmpty ? null : _clear,
              tooltip: 'Limpar logs',
              icon: const Icon(Icons.delete_outline, color: muted),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Surface(
          child: Row(
            children: [
              const Icon(Icons.storage_outlined, size: 18),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  _loading ? 'LENDO...' : _logs.length.toString() + ' REGISTRO(S) LOCAL(IS)',
                  style: const TextStyle(color: muted, fontSize: 9),
                ),
              ),
              const Text('LOCAL', style: TextStyle(color: muted, fontSize: 8)),
            ],
          ),
        ),
        const SizedBox(height: 9),
        if (_loading)
          const Center(child: CircularProgressIndicator(color: Colors.white))
        else if (_logs.isEmpty)
          const Surface(
            child: Text(
              'Nenhum evento registrado. Use “Verificar Among Us” para criar o primeiro diagnóstico.',
              style: TextStyle(color: muted, fontSize: 9, height: 1.5),
            ),
          )
        else
          ..._logs.map((entry) => Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Surface(
              padding: const EdgeInsets.all(10),
              child: Text(entry, style: const TextStyle(color: Colors.white70, fontSize: 8, height: 1.5)),
            ),
          )),
      ],
    );
  }
}
