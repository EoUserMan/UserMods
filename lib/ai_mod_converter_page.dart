import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  @override
  void dispose() {
    _nameController.dispose();
    _sourceController.dispose();
    _dependenciesController.dispose();
    super.dispose();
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
