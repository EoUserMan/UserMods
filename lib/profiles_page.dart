import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'virtual_environment_page.dart';

const Color _profileInk = Color(0xFF050505);
const Color _profilePanel = Color(0xFF111111);
const Color _profileRaised = Color(0xFF1B1B1B);
const Color _profileLine = Color(0xFF303030);
const Color _profileMuted = Color(0xFF999999);

class ProfilesPage extends StatefulWidget {
  const ProfilesPage({super.key});

  @override
  State<ProfilesPage> createState() => _ProfilesPageState();
}

class _ProfilesPageState extends State<ProfilesPage> {
  static const _key = 'usermods_profiles_v1';
  static const _icons = <IconData>[
    Icons.person,
    Icons.palette,
    Icons.flash_on,
    Icons.shield,
    Icons.star,
    Icons.bolt,
    Icons.pets,
    Icons.rocket_launch,
    Icons.diamond,
    Icons.sports_esports,
  ];

  List<Map<String, dynamic>> _profiles = [];
  List<Map<String, dynamic>> _importedDlls = [];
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
        _profiles = (jsonDecode(raw) as List)
            .map((entry) => Map<String, dynamic>.from(entry as Map))
            .toList();
      } catch (_) {
        _profiles = [];
      }
    }
    await _reloadImportedDlls(prefs);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _reloadImportedDlls([SharedPreferences? preferences]) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    final raw = prefs.getString('usermods_imported_dlls');
    final files = <Map<String, dynamic>>[];
    if (raw != null) {
      try {
        for (final value in jsonDecode(raw) as List) {
          if (value is! Map) continue;
          final entry = Map<String, dynamic>.from(value);
          final path = entry['path']?.toString() ?? '';
          if (path.isNotEmpty && await File(path).exists()) {
            files.add(entry);
          }
        }
      } catch (_) {
        // Um registro inválido não deve impedir a criação dos perfis.
      }
    }
    _importedDlls = files;
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_profiles));
  }

  Future<void> _edit({Map<String, dynamic>? existing, int? index}) async {
    await _reloadImportedDlls();
    final availableDlls = List<Map<String, dynamic>>.from(_importedDlls);
    final name = TextEditingController(text: existing?['name'] as String? ?? '');
    int icon = (existing?['icon'] as int?) ?? 0;
    bool onePlayer = existing?['onePlayer'] as bool? ?? false;
    bool color = existing?['color'] as bool? ?? false;
    final selectedDllPaths = <String>{
      ...((existing?['dllPaths'] as List?) ?? const [])
          .map((value) => value.toString()),
    };

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(existing == null ? 'NOVO PERFIL' : 'EDITAR PERFIL'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  maxLength: 28,
                  decoration: const InputDecoration(labelText: 'Nome do perfil'),
                ),
                const SizedBox(height: 13),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('ÍCONE', style: TextStyle(color: _profileMuted, fontSize: 8)),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(
                    _icons.length,
                    (i) => ChoiceChip(
                      selected: icon == i,
                      label: Icon(_icons[i], size: 17),
                      onSelected: (_) => refresh(() => icon = i),
                    ),
                  ),
                ),
                const Divider(height: 25),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('OnePlayer', style: TextStyle(fontSize: 10)),
                  value: onePlayer,
                  onChanged: (value) => refresh(() => onePlayer = value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Color', style: TextStyle(fontSize: 10)),
                  value: color,
                  onChanged: (value) => refresh(() => color = value),
                ),
                const Divider(height: 24),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'DLLs IMPORTADAS',
                    style: TextStyle(
                      color: _profileMuted,
                      fontSize: 8,
                      letterSpacing: .8,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                if (availableDlls.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Nenhuma DLL importada. Importe arquivos na aba Mods.',
                        style: TextStyle(color: _profileMuted, fontSize: 9),
                      ),
                    ),
                  )
                else
                  ...availableDlls.map((dll) {
                    final path = dll['path']?.toString() ?? '';
                    final fileName = dll['name']?.toString() ??
                        (path.isEmpty ? 'DLL' : File(path).uri.pathSegments.last);
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 9),
                      ),
                      subtitle: Text(
                        'Selecionar para este perfil',
                        style: const TextStyle(
                          color: _profileMuted,
                          fontSize: 7,
                        ),
                      ),
                      value: selectedDllPaths.contains(path),
                      onChanged: path.isEmpty
                          ? null
                          : (checked) => refresh(() {
                                if (checked == true) {
                                  selectedDllPaths.add(path);
                                } else {
                                  selectedDllPaths.remove(path);
                                }
                              }),
                    );
                  }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('CANCELAR'),
            ),
            FilledButton(
              onPressed: () {
                final value = name.text.trim();
                if (value.isEmpty) return;
                Navigator.pop(dialogContext, <String, dynamic>{
                  'name': value,
                  'icon': icon,
                  'onePlayer': onePlayer,
                  'color': color,
                  'dllPaths': selectedDllPaths.toList(),
                });
              },
              child: const Text('SALVAR'),
            ),
          ],
        ),
      ),
    );

    name.dispose();
    if (result == null) return;

    setState(() {
      if (index == null) {
        _profiles.add(<String, dynamic>{
          ...result,
          'createdAt': DateTime.now().toIso8601String(),
        });
      } else {
        _profiles[index] = <String, dynamic>{..._profiles[index], ...result};
      }
    });
    await _save();
  }

  void _openProfile(Map<String, dynamic> profile) {
    final name = profile['name'] as String? ?? 'Perfil';
    final dllPaths = ((profile['dllPaths'] as List?) ?? const [])
        .map((value) => value.toString())
        .toList();
    final importedNames = _importedDlls
        .where((dll) => dllPaths.contains(dll['path']?.toString()))
        .map((dll) => dll['name']?.toString() ?? 'Mod DLL')
        .toList();
    final mods = <String>[
      if (profile['onePlayer'] == true) 'OnePlayer',
      if (profile['color'] == true) 'Color',
      ...importedNames,
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _profilePanel,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.folder_special_outlined, color: Colors.white, size: 25),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              const Text('MODS SELECIONADOS', style: TextStyle(color: _profileMuted, fontSize: 8, letterSpacing: .8)),
              const SizedBox(height: 11),
              if (mods.isEmpty)
                const Text('Nenhum mod selecionado.', style: TextStyle(color: Colors.white70, fontSize: 10))
              else
                Wrap(
                  spacing: 7,
                  children: mods.map((mod) => Chip(label: Text(mod))).toList(),
                ),
              const SizedBox(height: 17),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => VirtualEnvironmentPage(
                        profileName: name,
                        selectedMods: mods,
                        importedDllPaths: dllPaths,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('INICIAR AMBIENTE'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
              const SizedBox(height: 9),
              const Text(
                'O carregamento real de DLLs ainda depende de um runtime Android compatível.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white38, fontSize: 8, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _delete(int index) async {
    final name = _profiles[index]['name']?.toString() ?? 'Perfil';
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('EXCLUIR PERFIL?'),
        content: Text('O perfil "' + name + '" será removido deste aparelho.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('EXCLUIR'),
          ),
        ],
      ),
    );
    if (yes == true) {
      setState(() => _profiles.removeAt(index));
      await _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _profileInk,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: [
            const Text(
              'BIBLIOTECA LOCAL',
              style: TextStyle(color: _profileMuted, fontSize: 8, letterSpacing: 1.2),
            ),
            const SizedBox(height: 7),
            const Text(
              'Perfis',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.1),
            ),
            const SizedBox(height: 6),
            const Text(
              'Organize combinações de mods em perfis separados.',
              style: TextStyle(color: _profileMuted, fontSize: 10, height: 1.5),
            ),
            const SizedBox(height: 17),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: _profilePanel,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: _profileLine),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _profileRaised,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.folder_copy_outlined, size: 20),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _profiles.length.toString().padLeft(2, '0'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                        ),
                        const Text(
                          'PERFIS NESTE APARELHO',
                          style: TextStyle(color: _profileMuted, fontSize: 7, letterSpacing: .4),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _edit(),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('CRIAR'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 19),
            const Text(
              'SEUS PERFIS',
              style: TextStyle(color: _profileMuted, fontSize: 8, letterSpacing: 1),
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              )
            else if (_profiles.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 27),
                decoration: BoxDecoration(
                  color: _profilePanel,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: _profileLine),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.folder_open_outlined, color: _profileMuted, size: 28),
                    SizedBox(height: 10),
                    Text('Nenhum perfil criado', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    SizedBox(height: 5),
                    Text(
                      'Crie seu primeiro perfil para organizar os mods.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _profileMuted, fontSize: 9, height: 1.5),
                    ),
                  ],
                ),
              )
            else
              ...List.generate(_profiles.length, (index) {
                final profile = _profiles[index];
                final rawIndex = profile['icon'] as int? ?? 0;
                final iconIndex = rawIndex.clamp(0, _icons.length - 1).toInt();
                final selectedPaths = ((profile['dllPaths'] as List?) ?? const [])
                    .map((value) => value.toString())
                    .toList();
                final activeMods = <String>[
                  if (profile['onePlayer'] == true) 'OnePlayer',
                  if (profile['color'] == true) 'Color',
                  ..._importedDlls
                      .where((dll) => selectedPaths.contains(dll['path']?.toString()))
                      .map((dll) => dll['name']?.toString() ?? 'Mod DLL'),
                ];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Material(
                    color: _profilePanel,
                    borderRadius: BorderRadius.circular(15),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(15),
                      onTap: () => _openProfile(profile),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(13, 13, 7, 13),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: _profileLine),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 43,
                              height: 43,
                              decoration: BoxDecoration(
                                color: _profileRaised,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(_icons[iconIndex], color: Colors.white, size: 21),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    profile['name'] as String? ?? 'Perfil',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    activeMods.isEmpty ? 'SEM MODS SELECIONADOS' : activeMods.join('  •  ').toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: _profileMuted, fontSize: 7),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'edit') _edit(existing: profile, index: index);
                                if (value == 'delete') _delete(index);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('Editar')),
                                PopupMenuItem(value: 'delete', child: Text('Excluir')),
                              ],
                            ),
                            const Icon(Icons.chevron_right_rounded, color: _profileMuted, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
