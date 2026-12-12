import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dll_inspector.dart';

class AiModConverterPage extends StatefulWidget {
  const AiModConverterPage({super.key});

  @override
  State<AiModConverterPage> createState() => _AiModConverterPageState();
}

class _AiModConverterPageState extends State<AiModConverterPage> {
  final _nameController = TextEditingController();
  final _sourceController = TextEditingController();
  final _dependenciesController = TextEditingController();
  bool _loading = false;
  String? _analysis;
  String? _error;
  String? _model;
  DllInspection? _dllInspection;
  String? _dllImportError;
  bool _dllPicking = false;
  bool _decompiling = false;
  Uint8List? _dllBytes;
  String? _dllFileName;
  String? _decompileError;
  String? _decompileSaved;

  @override
  void dispose() {
    _nameController.dispose();
    _sourceController.dispose();
    _dependenciesController.dispose();
    super.dispose();
  }

  Future<void> _pickAndInspectDll() async {
    if (_dllPicking) return;
    setState(() {
      _dllPicking = true;
      _dllImportError = null;
      _dllInspection = null;
      _dllBytes = null;
      _dllFileName = null;
      _decompileError = null;
      _decompileSaved = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['dll'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Não foi possível ler os bytes da DLL selecionada.');
      }
      if (bytes.length > 32 * 1024 * 1024) {
        throw Exception('A DLL excede o limite local de 32 MB.');
      }
      final inspection = DllInspection.inspect(file.name, bytes);
      if (!mounted) return;
      setState(() {
        _dllInspection = inspection;
        _dllBytes = bytes;
        _dllFileName = file.name;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _dllImportError =
          error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _dllPicking = false);
    }
  }

  Future<void> _decompileDll() async {
    final bytes = _dllBytes;
    final fileName = _dllFileName;
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      setState(() => _decompileError = 'Entre na sua conta UserMods antes de descompilar.');
      return;
    }
    if (bytes == null || fileName == null || _dllInspection?.isManaged != true) {
      setState(() => _decompileError = 'Selecione uma DLL .NET válida antes de continuar.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('WARN: DLL para Windows'),
        content: const Text(
          'Esta etapa envia a DLL ao ILSpy para extrair o código-fonte. '
          'Ela ainda não converte nem compila o mod para Android. Deseja continuar?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Descompilar')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _decompiling = true;
      _decompileError = null;
      _decompileSaved = null;
    });
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://hgfegckrukgzrlluoqnp.supabase.co/functions/v1/ai-mod-decompile'),
      );
      request.headers.addAll({
        'Authorization': 'Bearer ${session.accessToken}',
        'apikey': 'sb_publishable_gM_qdg5qgwjJ1UzBZ-ghrA_l-OCBhjX',
      });
      request.files.add(http.MultipartFile.fromBytes('dll', bytes, filename: fileName));

      final streamed = await request.send().timeout(const Duration(seconds: 165));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode != 200) {
        var message = 'O servidor retornou HTTP ${response.statusCode}.';
        try {
          final body = jsonDecode(response.body);
          if (body is Map) {
            message = body['error']?.toString() ??
                body['detail']?.toString() ?? message;
            if (body['status'] != null) {
              message = '$message (worker HTTP ${body['status']})';
            }
          }
        } catch (_) {
          if (response.body.isNotEmpty) message = response.body;
        }
        throw Exception(message);
      }
      if (response.bodyBytes.isEmpty) {
        throw Exception('O descompilador retornou um ZIP vazio.');
      }

      final baseName = fileName.replaceAll(RegExp(r'(?i)\\.dll
    FocusScope.of(context).unfocus();
    final client = Supabase.instance.client;
    final session = client.auth.currentSession;
    if (session == null) {
      setState(() {
        _error = 'Entre na sua conta UserMods na página Perfil para usar a IA.';
        _analysis = null;
      });
      return;
    }

    final modName = _nameController.text.trim();
    final source = _sourceController.text;
    if (modName.isEmpty || source.trim().isEmpty) {
      setState(() => _error = 'Informe o nome do mod e cole o código-fonte.');
      return;
    }
    if (source.length > 60000) {
      setState(() => _error = 'O código ultrapassa o limite de 60.000 caracteres. Divida em arquivos menores.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _analysis = null;
      _model = null;
    });

    try {
      final dependencies = _dependenciesController.text
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();

      final response = await client.functions.invoke(
        'ai-mod-analyze',
        body: {
          'mod_name': modName,
          'source_code': source,
          'dependencies': dependencies,
          'target_runtime': 'Android ARM64 + FusionCore/BepInEx + Among Us',
        },
        headers: {
          'Authorization': 'Bearer ${session.accessToken}',
        },
      );

      final data = response.data;
      if (response.status < 200 || response.status >= 300) {
        final message = data is Map ? data['error']?.toString() : null;
        throw Exception(message ?? 'A função retornou HTTP ${response.status}.');
      }
      if (data is! Map || data['success'] != true || data['analysis'] == null) {
        throw Exception('A resposta da IA veio em um formato inesperado.');
      }

      if (!mounted) return;
      setState(() {
        _analysis = data['analysis'].toString();
        _model = data['model']?.toString();
      });
    } on FunctionException catch (error) {
      if (!mounted) return;
      final details = error.details;
      setState(() => _error = details is Map
          ? (details['error']?.toString() ?? 'Falha ao chamar a IA.')
          : 'Falha ao chamar a IA: $details');
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = Supabase.instance.client.auth.currentSession != null;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('IA Conversora de Mods', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF171717),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white12),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.auto_awesome, color: Colors.white, size: 22),
                    SizedBox(width: 9),
                    Text('OpenAI • GPT-6.3 Astra', style: TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                  SizedBox(height: 9),
                  Text(
                    'A IA examina o código-fonte e identifica o que precisa mudar para Android ARM64. Esta etapa ainda não recompila nem executa DLLs.',
                    style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.45),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (!signedIn)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Faça login no UserMods pelo Perfil para enviar uma análise.',
                    style: TextStyle(color: Colors.amberAccent, fontSize: 12)),
              ),
            OutlinedButton.icon(
              onPressed: _dllPicking ? null : _pickAndInspectDll,
              icon: _dllPicking
                  ? const SizedBox(width: 17, height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.file_open_outlined),
              label: Text(_dllPicking ? 'Lendo DLL...' : 'Importar e inspecionar DLL'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            if (_dllImportError != null) ...[
              const SizedBox(height: 10),
              _resultCard(
                title: 'Falha na inspeção',
                child: Text(_dllImportError!,
                    style: const TextStyle(color: Colors.redAccent)),
              ),
            ],
            if (_dllInspection != null) ...[
              const SizedBox(height: 10),
              _dllInspectionCard(_dllInspection!),
              if (_dllInspection!.isValidPe && _dllInspection!.isManaged) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _decompiling ? null : _decompileDll,
                    icon: _decompiling
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                        : const Icon(Icons.code),
                    label: Text(_decompiling ? 'Descompilando no ILSpy...' : 'Descompilar DLL com ILSpy'),
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
                  ),
                ),
              ],
              if (_decompileError != null) ...[
                const SizedBox(height: 9),
                _resultCard(title: 'Falha na descompilação', child: Text(_decompileError!, style: const TextStyle(color: Colors.redAccent))),
              ],
              if (_decompileSaved != null) ...[
                const SizedBox(height: 9),
                _resultCard(title: 'Resultado do ILSpy', child: Text(_decompileSaved!, style: const TextStyle(color: Colors.white70))),
              ],
            ],
            const SizedBox(height: 14),
            _field(_nameController, 'Nome do mod', 'Ex.: ComandoColor'),
            const SizedBox(height: 12),
            _field(
              _dependenciesController,
              'Dependências (opcional)',
              'BepInEx, Harmony, Il2CppInterop',
            ),
            const SizedBox(height: 12),
            _field(
              _sourceController,
              'Código-fonte',
              'Cole aqui o código C# do mod...',
              maxLines: 12,
              maxLength: 60000,
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _loading ? null : _analyze,
                icon: _loading
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                    : const Icon(Icons.psychology_alt_outlined),
                label: Text(_loading ? 'Analisando código...' : 'Analisar com OpenAI'),
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              _resultCard(
                title: 'Não foi possível analisar',
                child: Text(_error!, style: const TextStyle(color: Colors.redAccent, height: 1.4)),
              ),
            ],
            if (_analysis != null) ...[
              const SizedBox(height: 18),
              _resultCard(
                title: 'Relatório de compatibilidade',
                subtitle: _model == null ? null : 'Modelo: $_model',
                child: SelectableText(_analysis!, style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.55)),
              ),
              const SizedBox(height: 10),
              const Text(
                'Importante: o relatório é uma análise automática. Nenhum arquivo DLL foi modificado, compilado ou testado.',
                style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.4),
              ),
            ],
            const SizedBox(height: 18),
            const Text(
              'O código enviado será processado pela API OpenAI por meio do servidor seguro do UserMods. Nunca coloque chaves de API neste formulário.',
              style: TextStyle(color: Colors.white38, fontSize: 10, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dllInspectionCard(DllInspection info) {
    String sizeLabel;
    if (info.fileSize >= 1024 * 1024) {
      sizeLabel = '${(info.fileSize / (1024 * 1024)).toStringAsFixed(2)} MB';
    } else {
      sizeLabel = '${(info.fileSize / 1024).toStringAsFixed(1)} KB';
    }
    return _resultCard(
      title: info.isValidPe ? 'DLL inspecionada' : 'Arquivo inválido',
      subtitle: info.fileName,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _inspectionLine('Tamanho', sizeLabel),
          _inspectionLine('Arquitetura', info.machineLabel),
          _inspectionLine('Assembly .NET', info.isManaged ? 'Detectado' : 'Não detectado'),
          if (info.isIlOnly != null)
            _inspectionLine('Código IL-only', info.isIlOnly! ? 'Sim' : 'Não / misto'),
          if (info.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(info.error!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 11)),
            ),
          const SizedBox(height: 9),
          const Text(
            'Inspeção local dos cabeçalhos PE/CLR. O botão ILSpy envia assemblies .NET ao servidor para descompilação; isso não converte nem executa a DLL.',
            style: TextStyle(color: Colors.white54, fontSize: 10, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _inspectionLine(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text(label,
          style: const TextStyle(color: Colors.white60, fontSize: 11))),
      Text(value, style: const TextStyle(color: Colors.white, fontSize: 11,
          fontWeight: FontWeight.w700)),
    ]),
  );

  Widget _field(
    TextEditingController controller,
    String label,
    String hint, {
    int maxLines = 1,
    int? maxLength,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: maxLines > 1 ? TextInputType.multiline : TextInputType.text,
      style: const TextStyle(fontSize: 12, color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white30, fontSize: 11),
        filled: true,
        fillColor: const Color(0xFF151515),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.white12),
        ),
      ),
    );
  }

  Widget _resultCard({required String title, String? subtitle, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 10)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
), '');
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Salvar código-fonte descompilado',
        fileName: '${baseName}_decompiled-source.zip',
        bytes: response.bodyBytes,
        mimeType: 'application/zip',
      );
      if (!mounted) return;
      setState(() => _decompileSaved = saved == null
          ? 'Descompilação concluída; salvamento cancelado.'
          : 'ZIP salvo com sucesso.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _decompileError =
          error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _decompiling = false);
    }
  }

  Future<void> _analyze() async {
    FocusScope.of(context).unfocus();
    final client = Supabase.instance.client;
    final session = client.auth.currentSession;
    if (session == null) {
      setState(() {
        _error = 'Entre na sua conta UserMods na página Perfil para usar a IA.';
        _analysis = null;
      });
      return;
    }

    final modName = _nameController.text.trim();
    final source = _sourceController.text;
    if (modName.isEmpty || source.trim().isEmpty) {
      setState(() => _error = 'Informe o nome do mod e cole o código-fonte.');
      return;
    }
    if (source.length > 60000) {
      setState(() => _error = 'O código ultrapassa o limite de 60.000 caracteres. Divida em arquivos menores.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _analysis = null;
      _model = null;
    });

    try {
      final dependencies = _dependenciesController.text
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList();

      final response = await client.functions.invoke(
        'ai-mod-analyze',
        body: {
          'mod_name': modName,
          'source_code': source,
          'dependencies': dependencies,
          'target_runtime': 'Android ARM64 + FusionCore/BepInEx + Among Us',
        },
        headers: {
          'Authorization': 'Bearer ${session.accessToken}',
        },
      );

      final data = response.data;
      if (response.status < 200 || response.status >= 300) {
        final message = data is Map ? data['error']?.toString() : null;
        throw Exception(message ?? 'A função retornou HTTP ${response.status}.');
      }
      if (data is! Map || data['success'] != true || data['analysis'] == null) {
        throw Exception('A resposta da IA veio em um formato inesperado.');
      }

      if (!mounted) return;
      setState(() {
        _analysis = data['analysis'].toString();
        _model = data['model']?.toString();
      });
    } on FunctionException catch (error) {
      if (!mounted) return;
      final details = error.details;
      setState(() => _error = details is Map
          ? (details['error']?.toString() ?? 'Falha ao chamar a IA.')
          : 'Falha ao chamar a IA: $details');
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = Supabase.instance.client.auth.currentSession != null;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('IA Conversora de Mods', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF171717),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white12),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.auto_awesome, color: Colors.white, size: 22),
                    SizedBox(width: 9),
                    Text('OpenAI • GPT-6.3 Astra', style: TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                  SizedBox(height: 9),
                  Text(
                    'A IA examina o código-fonte e identifica o que precisa mudar para Android ARM64. Esta etapa ainda não recompila nem executa DLLs.',
                    style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.45),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (!signedIn)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Faça login no UserMods pelo Perfil para enviar uma análise.',
                    style: TextStyle(color: Colors.amberAccent, fontSize: 12)),
              ),
            OutlinedButton.icon(
              onPressed: _dllPicking ? null : _pickAndInspectDll,
              icon: _dllPicking
                  ? const SizedBox(width: 17, height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.file_open_outlined),
              label: Text(_dllPicking ? 'Lendo DLL...' : 'Importar e inspecionar DLL'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            if (_dllImportError != null) ...[
              const SizedBox(height: 10),
              _resultCard(
                title: 'Falha na inspeção',
                child: Text(_dllImportError!,
                    style: const TextStyle(color: Colors.redAccent)),
              ),
            ],
            if (_dllInspection != null) ...[
              const SizedBox(height: 10),
              _dllInspectionCard(_dllInspection!),
            ],
            const SizedBox(height: 14),
            _field(_nameController, 'Nome do mod', 'Ex.: ComandoColor'),
            const SizedBox(height: 12),
            _field(
              _dependenciesController,
              'Dependências (opcional)',
              'BepInEx, Harmony, Il2CppInterop',
            ),
            const SizedBox(height: 12),
            _field(
              _sourceController,
              'Código-fonte',
              'Cole aqui o código C# do mod...',
              maxLines: 12,
              maxLength: 60000,
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _loading ? null : _analyze,
                icon: _loading
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                    : const Icon(Icons.psychology_alt_outlined),
                label: Text(_loading ? 'Analisando código...' : 'Analisar com OpenAI'),
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              _resultCard(
                title: 'Não foi possível analisar',
                child: Text(_error!, style: const TextStyle(color: Colors.redAccent, height: 1.4)),
              ),
            ],
            if (_analysis != null) ...[
              const SizedBox(height: 18),
              _resultCard(
                title: 'Relatório de compatibilidade',
                subtitle: _model == null ? null : 'Modelo: $_model',
                child: SelectableText(_analysis!, style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.55)),
              ),
              const SizedBox(height: 10),
              const Text(
                'Importante: o relatório é uma análise automática. Nenhum arquivo DLL foi modificado, compilado ou testado.',
                style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.4),
              ),
            ],
            const SizedBox(height: 18),
            const Text(
              'O código enviado será processado pela API OpenAI por meio do servidor seguro do UserMods. Nunca coloque chaves de API neste formulário.',
              style: TextStyle(color: Colors.white38, fontSize: 10, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dllInspectionCard(DllInspection info) {
    String sizeLabel;
    if (info.fileSize >= 1024 * 1024) {
      sizeLabel = '${(info.fileSize / (1024 * 1024)).toStringAsFixed(2)} MB';
    } else {
      sizeLabel = '${(info.fileSize / 1024).toStringAsFixed(1)} KB';
    }
    return _resultCard(
      title: info.isValidPe ? 'DLL inspecionada' : 'Arquivo inválido',
      subtitle: info.fileName,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _inspectionLine('Tamanho', sizeLabel),
          _inspectionLine('Arquitetura', info.machineLabel),
          _inspectionLine('Assembly .NET', info.isManaged ? 'Detectado' : 'Não detectado'),
          if (info.isIlOnly != null)
            _inspectionLine('Código IL-only', info.isIlOnly! ? 'Sim' : 'Não / misto'),
          if (info.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(info.error!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 11)),
            ),
          const SizedBox(height: 9),
          const Text(
            'Inspeção local dos cabeçalhos PE/CLR. Isso não descompila, converte nem executa a DLL.',
            style: TextStyle(color: Colors.white54, fontSize: 10, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _inspectionLine(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text(label,
          style: const TextStyle(color: Colors.white60, fontSize: 11))),
      Text(value, style: const TextStyle(color: Colors.white, fontSize: 11,
          fontWeight: FontWeight.w700)),
    ]),
  );

  Widget _field(
    TextEditingController controller,
    String label,
    String hint, {
    int maxLines = 1,
    int? maxLength,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: maxLines > 1 ? TextInputType.multiline : TextInputType.text,
      style: const TextStyle(fontSize: 12, color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white30, fontSize: 11),
        filled: true,
        fillColor: const Color(0xFF151515),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.white12),
        ),
      ),
    );
  }

  Widget _resultCard({required String title, String? subtitle, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 10)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
