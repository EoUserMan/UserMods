import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAccountPanel extends StatefulWidget {
  const SupabaseAccountPanel({super.key});

  @override
  State<SupabaseAccountPanel> createState() => _SupabaseAccountPanelState();
}

class _SupabaseAccountPanelState extends State<SupabaseAccountPanel> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _showSignUp = false;
  String? _message;
  List<Map<String, dynamic>> _requests = [];
  bool _loadingRequests = false;

  SupabaseClient get _client => Supabase.instance.client;
  User? get _user => _client.auth.currentUser;
  bool get _isOwner => _user?.appMetadata['role'] == 'owner';

  @override
  void initState() {
    super.initState();
    _client.auth.onAuthStateChange.listen((_) {
      if (mounted) {
        setState(() {});
        if (_isOwner) _loadRequests();
      }
    });
    if (_isOwner) _loadRequests();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _authenticate() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || !email.contains('@') || password.length < 8) {
      setState(() => _message = 'Informe um e-mail válido e uma senha com pelo menos 8 caracteres.');
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      if (_showSignUp) {
        final result = await _client.auth.signUp(email: email, password: password);
        if (!mounted) return;
        setState(() => _message = result.session == null
            ? 'Conta criada. Confira seu e-mail para confirmar o cadastro e depois entre.'
            : 'Conta criada e login realizado.');
      } else {
        await _client.auth.signInWithPassword(email: email, password: password);
        if (!mounted) return;
        setState(() => _message = 'Login realizado com sucesso.');
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (error) {
      if (mounted) setState(() => _message = 'Falha na autenticação: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await _client.auth.signOut();
    if (mounted) setState(() { _requests = []; _message = 'Você saiu da conta.'; });
  }

  Future<void> _loadRequests() async {
    if (!_isOwner) return;
    setState(() => _loadingRequests = true);
    try {
      final rows = await _client.from('cc_requests').select().order('created_at', ascending: false);
      if (!mounted) return;
      setState(() => _requests = List<Map<String, dynamic>>.from(rows));
    } catch (error) {
      if (mounted) setState(() => _message = 'Não foi possível carregar as solicitações: $error');
    } finally {
      if (mounted) setState(() => _loadingRequests = false);
    }
  }

  Future<void> _review(String requestId, String decision) async {
    setState(() => _busy = true);
    try {
      await _client.functions.invoke('review-cc-request', body: {
        'request_id': requestId,
        'decision': decision,
      });
      await _loadRequests();
      if (mounted) setState(() => _message = decision == 'approved'
          ? 'Solicitação aprovada.' : 'Solicitação rejeitada.');
    } on FunctionException catch (error) {
      if (mounted) setState(() => _message = 'Falha na revisão: ${error.reasonPhrase ?? error.toString()}');
    } catch (error) {
      if (mounted) setState(() => _message = 'Falha na revisão: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('CONTA USERMODS', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1)),
        const SizedBox(height: 8),
        if (user == null) ...[
          const Text('Entre ou crie uma conta para enviar solicitações CC.', style: TextStyle(color: Colors.white60, fontSize: 12)),
          const SizedBox(height: 12),
          TextField(controller: _email, keyboardType: TextInputType.emailAddress, autocorrect: false,
            decoration: const InputDecoration(labelText: 'E-mail', border: OutlineInputBorder())),
          const SizedBox(height: 9),
          TextField(controller: _password, obscureText: true,
            decoration: const InputDecoration(labelText: 'Senha (mínimo 8 caracteres)', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: FilledButton(
            onPressed: _busy ? null : _authenticate,
            child: Text(_busy ? 'Aguarde...' : (_showSignUp ? 'Criar conta' : 'Entrar')),
          )),
          Align(alignment: Alignment.center, child: TextButton(
            onPressed: _busy ? null : () => setState(() { _showSignUp = !_showSignUp; _message = null; }),
            child: Text(_showSignUp ? 'Já tenho conta — entrar' : 'Não tenho conta — cadastrar'),
          )),
        ] else ...[
          Row(children: [
            const Icon(Icons.account_circle_outlined, color: Colors.white70),
            const SizedBox(width: 8),
            Expanded(child: Text(user.email ?? 'Conta conectada', style: const TextStyle(fontWeight: FontWeight.w700))),
            TextButton(onPressed: _busy ? null : _signOut, child: const Text('Sair')),
          ]),
          if (_isOwner) ...[
            const Divider(color: Colors.white24),
            Row(children: [
              const Expanded(child: Text('EoUser Host+ • Solicitações CC', style: TextStyle(fontWeight: FontWeight.w800))),
              IconButton(onPressed: _loadingRequests ? null : _loadRequests, icon: const Icon(Icons.refresh)),
            ]),
            if (_loadingRequests) const Center(child: CircularProgressIndicator())
            else if (_requests.isEmpty) const Text('Nenhuma solicitação recebida.', style: TextStyle(color: Colors.white60))
            else ..._requests.map((request) {
              final status = request['status']?.toString() ?? 'pending';
              final id = request['id'].toString();
              return Card(
                color: const Color(0xFF202020),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(request['channel_name']?.toString() ?? 'Canal', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('Friend ID: ${request['friend_id']} • ${request['subscribers']} inscritos',
                      style: const TextStyle(color: Colors.white60, fontSize: 11)),
                    Text(request['channel_url']?.toString() ?? '', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    Text(request['reason']?.toString() ?? '', style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 6),
                    Text('Status: $status', style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (status == 'pending') Row(children: [
                      Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _review(id, 'rejected'), child: const Text('Rejeitar'))),
                      const SizedBox(width: 8),
                      Expanded(child: FilledButton(onPressed: _busy ? null : () => _review(id, 'approved'), child: const Text('Aprovar'))),
                    ]),
                  ]),
                ),
              );
            }),
          ] else
            const Text('Conta conectada. O painel Host+ só aparece para contas autorizadas pelo servidor.', style: TextStyle(color: Colors.white60, fontSize: 12)),
        ],
        if (_message != null) ...[
          const SizedBox(height: 8),
          Text(_message!, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ]),
    );
  }
}
