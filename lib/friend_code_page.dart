import 'package:flutter/material.dart';

import 'game_account_service.dart';

const _ink = Color(0xFF050505);
const _surface = Color(0xFF111111);
const _line = Color(0xFF303030);
const _muted = Color(0xFF999999);
const _paper = Color(0xFFF4F4F4);

class FriendCodePage extends StatefulWidget {
  const FriendCodePage({super.key});

  @override
  State<FriendCodePage> createState() => _FriendCodePageState();
}

class _FriendCodePageState extends State<FriendCodePage> {
  final _controller = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _accountName = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final account = await GameAccountService.load();
      final friendCode = await GameAccountService.linkedFriendCode();
      if (!mounted) return;
      setState(() {
        _accountName = account?.name ?? '';
        _controller.text = friendCode ?? '';
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final profile = await GameAccountService.linkFriendCode(_controller.text);
      if (!mounted) return;
      final isOwner = profile['isOwner'] == true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isOwner
                ? 'Friend Code vinculado. Identidade de proprietário reconhecida.'
                : 'Friend Code vinculado ao login oficial.',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _ink,
      appBar: AppBar(
        title: const Text('IDENTIDADE DO JOGO'),
        backgroundColor: _ink,
        foregroundColor: _paper,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _paper))
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                children: [
                  const Icon(Icons.verified_user_outlined, size: 38, color: _paper),
                  const SizedBox(height: 15),
                  const Text(
                    'VINCULAR FRIEND CODE',
                    style: TextStyle(
                      color: _paper,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .5,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _accountName.isEmpty
                        ? 'Digite o Friend Code da conta que você usa no Among Us.'
                        : 'Login Google confirmado para $_accountName. Agora informe o Friend Code dessa conta.',
                    style: const TextStyle(color: _muted, fontSize: 11, height: 1.6),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: _surface,
                      border: Border.all(color: _line),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'FRIEND CODE',
                          style: TextStyle(
                            color: _muted,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 9),
                        TextField(
                          controller: _controller,
                          textCapitalization: TextCapitalization.none,
                          autocorrect: false,
                          enableSuggestions: false,
                          maxLength: 41,
                          decoration: const InputDecoration(
                            hintText: 'Nome#1234',
                            counterText: '',
                            prefixIcon: Icon(Icons.tag_rounded),
                          ),
                          onSubmitted: (_) => _save(),
                        ),
                        const SizedBox(height: 12),
                        if (_error != null) ...[
                          Text(
                            _error!,
                            style: const TextStyle(color: Color(0xFFFFA7AF), fontSize: 10),
                          ),
                          const SizedBox(height: 10),
                        ],
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            icon: _saving
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.link_rounded, size: 18),
                            label: Text(_saving ? 'VINCULANDO...' : 'VINCULAR AO SUPABASE'),
                            style: FilledButton.styleFrom(
                              backgroundColor: _paper,
                              foregroundColor: _ink,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'O Friend Code precisa ser exclusivo. O servidor impede que o mesmo código seja vinculado a duas contas Google diferentes.',
                    style: TextStyle(color: _muted, fontSize: 9, height: 1.55),
                  ),
                ],
              ),
            ),
    );
  }
}
