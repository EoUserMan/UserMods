import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

class BepInExInstallerPage extends StatefulWidget {
  const BepInExInstallerPage({super.key});

  @override
  State<BepInExInstallerPage> createState() => _BepInExInstallerPageState();
}

class _BepInExInstallerPageState extends State<BepInExInstallerPage> {
  bool busy = false;
  String status = 'Nenhum pacote selecionado.';
  String? packageName;
  String? preparedPath;
  List<String> checks = const [];
  bool valid = false;

  Future<void> selectAndPrepare() async {
    if (busy) return;
    setState(() {
      busy = true;
      status = 'Selecionando pacote...';
      checks = const [];
      valid = false;
      preparedPath = null;
    });

    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );
      if (!mounted) return;
      if (result.isEmpty) {
        setState(() {
          busy = false;
          status = 'Seleção cancelada.';
        });
        return;
      }

      final picked = result.single;
      final selectedPath = picked.path;
      if (selectedPath == null || selectedPath.isEmpty) {
        throw const FormatException('O seletor não forneceu um caminho de arquivo legível.');
      }
      final bytes = await File(selectedPath).readAsBytes();
      if (bytes.isEmpty) {
        throw const FormatException('O arquivo ZIP está vazio.');
      }
      if (bytes.length > 250 * 1024 * 1024) {
        throw const FormatException('O pacote excede o limite de 250 MB.');
      }

      setState(() {
        packageName = picked.name;
        status = 'Verificando estrutura do pacote...';
      });

      final decoded = ZipDecoder().decodeBytes(bytes);
      final files = <String, List<int>>{};
      for (final entry in decoded) {
        if (!entry.isFile) continue;
        final normalized = entry.name.replaceAll('\\\\', '/');
        if (normalized.startsWith('/') ||
            normalized.split('/').any((part) => part == '..')) {
          throw const FormatException('O ZIP contém um caminho inseguro.');
        }
        final marker = normalized.indexOf('BepInEx/');
        if (marker < 0) continue;
        final relative = normalized.substring(marker + 'BepInEx/'.length);
        if (relative.isEmpty) continue;
        final content = entry.content;
        if (content is! List<int>) {
          throw const FormatException('Um arquivo do pacote não pôde ser lido.');
        }
        files[relative] = content;
      }

      final required = <String, bool>{
        'Configuração BepInEx.cfg': files.containsKey('config/BepInEx.cfg'),
        'Assemblies de interop': files.keys.any((p) => p.startsWith('interop/') && p.endsWith('.dll')),
        'Pasta de plugins': files.keys.any((p) => p.startsWith('plugins/')),
        'Metadados de versão': files.containsKey('erikore.json'),
      };
      final resultLines = required.entries
          .map((e) => '${e.value ? 'OK' : 'Ausente'} • ${e.key}')
          .toList();
      final isValid = required.values.where((v) => v).length >= 3 &&
          required['Configuração BepInEx.cfg']! &&
          required['Assemblies de interop']!;

      if (!mounted) return;
      setState(() {
        checks = resultLines;
        valid = isValid;
        status = isValid
            ? 'Pacote reconhecido. Preparando arquivos...'
            : 'Pacote incompleto ou incompatível com este formato.';
      });

      if (!isValid) return;

      final support = await getApplicationSupportDirectory();
      final destination = Directory('${support.path}/eouserloader/staging/BepInEx');
      if (await destination.exists()) {
        await destination.delete(recursive: true);
      }
      await destination.create(recursive: true);

      for (final item in files.entries) {
        final output = File('${destination.path}/${item.key}');
        await output.parent.create(recursive: true);
        await output.writeAsBytes(item.value, flush: false);
      }

      if (!mounted) return;
      setState(() {
        preparedPath = destination.path;
        status = 'Pacote validado e preparado no armazenamento privado do UserMods.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        valid = false;
        status = 'Falha ao preparar pacote: $error';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF42D9CE);
    return Scaffold(
      backgroundColor: const Color(0xFF090D18),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
          children: [
            Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF8B6CFF), accent],
                  ),
                ),
                child: const Icon(Icons.build_circle_outlined, color: Colors.white),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('EoUserLoader', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                  Text('Instalador BepInEx • Android', style: TextStyle(color: Colors.white54, fontSize: 11)),
                ]),
              ),
              const Icon(Icons.android, color: accent, size: 27),
            ]),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF141B2B),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF8B6CFF).withValues(alpha: .35)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Preparar pacote BepInEx', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                const Text(
                  'Selecione um ZIP contendo a pasta BepInEx. O instalador verifica os arquivos essenciais e prepara uma cópia privada para as próximas etapas.',
                  style: TextStyle(color: Colors.white70, height: 1.45, fontSize: 12),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: busy ? null : selectAndPrepare,
                    icon: busy
                        ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.folder_zip_outlined),
                    label: Text(busy ? 'Processando pacote...' : 'Selecionar ZIP do BepInEx'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF8B6CFF),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            _StatusCard(status: status, success: preparedPath != null, busy: busy),
            if (packageName != null) ...[
              const SizedBox(height: 14),
              _InfoCard(title: 'Arquivo selecionado', value: packageName!),
            ],
            if (checks.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('Verificação do pacote', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 9),
              ...checks.map((line) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Icon(line.startsWith('OK') ? Icons.check_circle : Icons.error_outline,
                      color: line.startsWith('OK') ? accent : Colors.orangeAccent, size: 18),
                  const SizedBox(width: 9),
                  Expanded(child: Text(line, style: const TextStyle(fontSize: 12, color: Colors.white70))),
                ]),
              )),
            ],
            if (preparedPath != null) ...[
              const SizedBox(height: 12),
              _InfoCard(title: 'Arquivos preparados em', value: preparedPath!),
            ],
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF332719).withValues(alpha: .65),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.orangeAccent.withValues(alpha: .25)),
              ),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline, color: Colors.orangeAccent, size: 19),
                SizedBox(width: 10),
                Expanded(child: Text(
                  'Esta primeira etapa apenas valida e prepara os arquivos no espaço privado do UserMods. Ainda não instala componentes no Among Us, não injeta bibliotecas e não inicia o jogo. Para isso será necessário implementar o bootstrap nativo ARM64 compatível com a versão instalada.',
                  style: TextStyle(color: Colors.white70, fontSize: 11, height: 1.45),
                )),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final String status;
  final bool success;
  final bool busy;
  const _StatusCard({required this.status, required this.success, required this.busy});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFF141B2B),
      borderRadius: BorderRadius.circular(15),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(
        success ? Icons.check_circle : busy ? Icons.sync : Icons.info_outline,
        color: success ? const Color(0xFF42D9CE) : Colors.white54,
        size: 20,
      ),
      const SizedBox(width: 10),
      Expanded(child: Text(status, style: const TextStyle(fontSize: 12, height: 1.4, color: Colors.white70))),
    ]),
  );
}

class _InfoCard extends StatelessWidget {
  final String title;
  final String value;
  const _InfoCard({required this.title, required this.value});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(color: const Color(0xFF141B2B), borderRadius: BorderRadius.circular(13)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w700)),
      const SizedBox(height: 5),
      SelectableText(value, style: const TextStyle(fontSize: 11, color: Colors.white70)),
    ]),
  );
}
