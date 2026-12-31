import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';


import 'friend_code_page.dart';
import 'game_account_service.dart';
import 'supabase_api.dart';

const _ink = Color(0xFF050505), _surface = Color(0xFF111111), _raised = Color(0xFF1B1B1B);
const _line = Color(0xFF303030), _muted = Color(0xFF999999), _paper = Color(0xFFF4F4F4);

class CommunityPage extends StatefulWidget {
  const CommunityPage({super.key});
  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> with WidgetsBindingObserver {
  static const _bridge = MethodChannel('com.eouser.usermods/among');
  final _roomCode = TextEditingController();
  final _chatInput = TextEditingController();
  final _moderatorCode = TextEditingController();
  Timer? _pollTimer;
  String? _token, _friendCode, _error, _lastRoomId;
  Map<String, dynamic>? _state;
  bool _hasLoadedInitialState = false;
  bool _loading = true, _refreshing = false, _busy = false;
  bool _popupNotifications = false, _notifyRoom = false;
  int _maxPlayers = 15;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GameAccountService.identityChanges.addListener(_onIdentityChanged);
    _load();
  }

  void _onIdentityChanged() {
    _reloadIdentityAndRefresh();
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GameAccountService.identityChanges.removeListener(_onIdentityChanged);
    _pollTimer?.cancel(); _roomCode.dispose(); _chatInput.dispose(); _moderatorCode.dispose();
    super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reloadIdentityAndRefresh();
  }

  Future<void> _reloadIdentityAndRefresh() async {
    final account = await GameAccountService.load();
    _token = account?.token;
    _friendCode = await GameAccountService.linkedFriendCode();
    if (!mounted) return;
    setState(() {});
    if (_token != null && _token!.isNotEmpty && _friendCode != null) {
      await _refresh();
      _pollTimer ??= Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
    }
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _lastRoomId = prefs.getString('usermods_last_seen_community_room');
    final raw = prefs.getString('usermods_settings_50_v1');
    if (raw != null) {
      try {
        final settings = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        _popupNotifications = settings['popup_notifications'] == true;
        _notifyRoom = settings['notify_eouser_room'] == true;
      } catch (_) {}
    }
    final account = await GameAccountService.load();
    _token = account?.token;
    _friendCode = await GameAccountService.linkedFriendCode();
    if (!mounted) return;
    setState(() => _loading = false);
    if (_token != null && _token!.isNotEmpty && _friendCode != null) {
      await _refresh();
      _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
    }
  }

  Future<Map<String, dynamic>> _request(String path, {String method = 'GET', Map<String, dynamic>? body}) async {
    final action = path.replaceFirst(RegExp(r'^/community/'), '');
    try {
      return await GameAccountService.communityRequest(action, body: body);
    } catch (error) {
      if (error is SupabaseApiException && error.statusCode == 401) {
        _token = null;
      }
      rethrow;
    }
  }

  Future<void> _refresh() async {
    if (_token == null || _token!.isEmpty || _refreshing || !mounted) return;
    _refreshing = true;
    try {
      final next = await _request('/community/state');
      final prefs = await SharedPreferences.getInstance();
      final rawSettings = prefs.getString('usermods_settings_50_v1');
      if (rawSettings != null) {
        try {
          final settings = Map<String, dynamic>.from(jsonDecode(rawSettings) as Map);
          _popupNotifications = settings['popup_notifications'] == true;
          _notifyRoom = settings['notify_eouser_room'] == true;
        } catch (_) {}
      }
      final room = next['room'] is Map ? Map<String, dynamic>.from(next['room'] as Map) : null;
      final roomId = room?['id']?.toString();
      if (_hasLoadedInitialState && roomId != null && roomId != _lastRoomId && _popupNotifications && _notifyRoom) {
        try {
          await _bridge.invokeMethod<bool>('showNotification', <String, dynamic>{
            'title': 'UserMods: sala aberta',
            'body': 'Uma sala Jogar Comigo está disponível. Toque para ver sua fila.',
            'id': 7311,
          });
        } catch (_) {}
      }
      _lastRoomId = roomId;
      _hasLoadedInitialState = true;
      if (roomId == null) { await prefs.remove('usermods_last_seen_community_room'); }
      else { await prefs.setString('usermods_last_seen_community_room', roomId); }
      if (mounted) setState(() { _state = next; _error = null; });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally { _refreshing = false; }
  }

  Future<void> _action(String path, {Map<String, dynamic>? body}) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try { await _request(path, method: 'POST', body: body); await _refresh(); }
    catch (error) { if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', '')); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _connect() async {
    final account = await GameAccountService.load();
    if (account == null || !account.isValid) {
      final remembered = await GameAccountService.rememberedSubject();
      try {
        await GameAccountService.openLogin(loginHint: remembered);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Entre no site oficial da Innersloth e toque em “Usar este login”.')),
          );
        }
      } catch (error) {
        if (mounted) setState(() => _error = error.toString());
      }
      return;
    }

    if (await GameAccountService.linkedFriendCode() == null) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(builder: (_) => const FriendCodePage()),
      );
    }

    await _reloadIdentityAndRefresh();
  }

  Future<void> _openRoom() async {
    final code = _roomCode.text.trim().toUpperCase();
    if (code.length < 4 || code.length > 6) { setState(() => _error = 'Digite o código da sala (4 a 6 caracteres).'); return; }
    await _action('/community/room/open', body: {'lobbyCode': code, 'maxPlayers': _maxPlayers});
  }

  Future<void> _sendMessage() async {
    final value = _chatInput.text.trim();
    if (value.isEmpty) return;
    await _action('/community/chat/send', body: {'message': value});
    if (_error == null) _chatInput.clear();
  }

  Future<void> _launchGame() async {
    try {
      await GameAccountService.launchGame();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não foi possível abrir Among Us nesta versão.')));
    }
  }

  Future<void> _moderate(String action, String target, {String messageId = ''}) async {
    await _action('/community/moderation/$action', body: {
      'targetFriendCode': target, 'reason': 'Ação aplicada pela moderação.', 'minutes': 10, 'messageId': messageId,
    });
  }

  Future<void> _report(Map<String, dynamic> message) async {
    await _action('/community/chat/report', body: {'messageId': message['id']?.toString() ?? '', 'reason': 'Mensagem inadequada.'});
  }

  Future<void> _setModerator(bool enabled) async {
    final code = _moderatorCode.text.trim();
    if (!code.contains('#')) { setState(() => _error = 'Informe um Friend Code no formato Nome#1234.'); return; }
    await _action('/community/moderators', body: {'friendCode': code, 'enabled': enabled});
    if (_error == null && enabled) _moderatorCode.clear();
  }

  @override
  Widget build(BuildContext context) {
    final room = _state?['room'] is Map ? Map<String, dynamic>.from(_state!['room'] as Map) : null;
    final queue = (_state?['queue'] as List?)?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? <Map<String, dynamic>>[];
    final messages = (_state?['messages'] as List?)?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? <Map<String, dynamic>>[];
    final owner = _state?['isOwner'] == true, staff = owner || _state?['isModerator'] == true;
    final position = (_state?['position'] as num?)?.toInt() ?? 0;
    final current = _state?['currentCallerFriendCode']?.toString() ?? '';
    final myTurn = position == 1 && current.isNotEmpty && queue.isNotEmpty && queue.first['friendCode']?.toString() == current;
    final fallback = _state?['needsManualFallback'] == true;

    return Scaffold(
      backgroundColor: _ink,
      appBar: AppBar(title: const Text('JOGAR COMIGO'), actions: [
        IconButton(tooltip: 'Atualizar fila', onPressed: _refreshing ? null : _refresh,
          icon: _refreshing ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh_rounded)),
      ]),
      body: _loading ? const Center(child: CircularProgressIndicator(color: _paper)) :
        (_token == null || _token!.isEmpty || _friendCode == null) ? _connectionPrompt() :
        ListView(padding: const EdgeInsets.fromLTRB(17, 10, 17, 28), children: [
          _heading('USERMODS / FILA DA COMUNIDADE', 'Jogar comigo', 'Entre na fila, converse com os participantes e acompanhe sua vez.'),
          if (_error != null) ...[const SizedBox(height: 12), _errorCard(_error!)],
          const SizedBox(height: 15),
          if (room == null) (owner ? _openRoomCard() : _emptyRoomCard()) else ...[
            _roomCard(room, queue, owner, position, current, fallback, myTurn),
            const SizedBox(height: 10),
            if (!owner && position == 0)
              FilledButton.icon(onPressed: _busy ? null : () => _action('/community/queue/join'), icon: const Icon(Icons.queue_rounded), label: const Text('ENTRAR NA FILA'))
            else if (!owner && position > 0)
              OutlinedButton.icon(onPressed: _busy ? null : () => _action('/community/queue/leave'), icon: const Icon(Icons.logout_rounded), label: const Text('SAIR DA FILA')),
            if (myTurn && !owner) ...[const SizedBox(height: 10), _yourTurnCard(room)],
            if (fallback && staff)
              OutlinedButton.icon(onPressed: _busy ? null : () => _action('/community/queue/next'), icon: const Icon(Icons.skip_next_rounded), label: const Text('PULAR CHAMADA APÓS AJUDA MANUAL')),
            const SizedBox(height: 12),
            _queueCard(queue, current),
            const SizedBox(height: 12),
            _chatCard(messages, staff),
            if (owner) ...[const SizedBox(height: 12), _moderatorsCard()],
            if (staff) ...[const SizedBox(height: 12), _auditCard()],
          ],
          const SizedBox(height: 12),
          const Text('A entrada automática depende de suporte do próprio jogo. O UserMods abre Among Us e mostra o código para entrada manual; confirme a entrada antes de liberar a próxima vez.',
              style: TextStyle(color: _muted, fontSize: 8, height: 1.5)),
        ]),
    );
  }

  Widget _connectionPrompt() {
    final hasLogin = _token != null && _token!.isNotEmpty;
    return ListView(padding: const EdgeInsets.fromLTRB(18, 22, 18, 28), children: [
      _heading(
        hasLogin ? 'IDENTIDADE DO JOGO' : 'LOGIN NECESSÁRIO',
        hasLogin ? 'Vincule seu Friend Code' : 'Entre com o Among Us',
        hasLogin
            ? 'O login oficial foi confirmado. Informe o Friend Code para entrar na fila e usar a comunidade.'
            : 'Use a mesma conta Google vinculada ao Among Us pelo site oficial da Innersloth.',
      ),
      const SizedBox(height: 15),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.verified_user_outlined, size: 28),
        const SizedBox(height: 10),
        Text(
          hasLogin ? 'VINCULAR FRIEND CODE' : 'LOGIN OFICIAL',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 7),
        Text(
          hasLogin
              ? 'O código será associado à conta Google confirmada e a duplicidade será bloqueada no Supabase.'
              : 'Abra a página oficial da Innersloth, conclua o login e toque em “Usar este login” na barra do navegador.',
          style: const TextStyle(color: _muted, fontSize: 9, height: 1.7),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _connect,
          icon: Icon(hasLogin ? Icons.link_rounded : Icons.login_rounded),
          label: Text(hasLogin ? 'VINCULAR FRIEND CODE' : 'ENTRAR COM GOOGLE'),
        ),
      ])),
    ]);
  }

  Widget _heading(String eyebrow, String title, String subtitle) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(eyebrow, style: const TextStyle(color: _muted, fontSize: 8, letterSpacing: 1.2)),
    const SizedBox(height: 7), Text(title, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
    const SizedBox(height: 6), Text(subtitle, style: const TextStyle(color: _muted, fontSize: 9, height: 1.5)),
  ]);

  Widget _card(Widget child) => Container(width: double.infinity, padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: _surface, border: Border.all(color: _line), borderRadius: BorderRadius.circular(15)), child: child);

  Widget _errorCard(String value) => Container(padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: const Color(0xFF281416), border: Border.all(color: const Color(0xFF6B3036)), borderRadius: BorderRadius.circular(11)),
    child: Text(value, style: const TextStyle(color: Color(0xFFFFB6BC), fontSize: 9)));

  Widget _openRoomCard() => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('ABRIR SALA PARA JOGAR COMIGO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
    const SizedBox(height: 6),
    const Text('A sala só fica disponível quando você ativar manualmente esta opção e informar o código da sala.', style: TextStyle(color: _muted, fontSize: 8, height: 1.5)),
    const SizedBox(height: 10),
    TextField(controller: _roomCode, maxLength: 6, textCapitalization: TextCapitalization.characters,
      decoration: const InputDecoration(labelText: 'Código da sala', hintText: 'ABCDEF')),
    DropdownButtonFormField<int>(value: _maxPlayers, decoration: const InputDecoration(labelText: 'Limite da sala'),
      items: const [4,5,6,7,8,9,10,11,12,13,14,15].map((n) => DropdownMenuItem(value: n, child: Text('$n jogadores'))).toList(),
      onChanged: (v) => setState(() => _maxPlayers = v ?? 15)),
    const SizedBox(height: 10),
    SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _busy ? null : _openRoom,
      icon: const Icon(Icons.meeting_room_outlined), label: const Text('ABRIR SALA'))),
  ]));

  Widget _emptyRoomCard() => _card(const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('NENHUMA SALA ABERTA', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
    SizedBox(height: 6),
    Text('Quando EoUser abrir uma sala manualmente, ela aparecerá aqui. Abrir o Among Us sozinho não cria uma sala na fila.',
      style: TextStyle(color: _muted, fontSize: 8, height: 1.5)),
  ]));

  Widget _roomCard(Map<String, dynamic> room, List<Map<String, dynamic>> queue, bool owner, int position,
      String current, bool fallback, bool myTurn) => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [
      const Icon(Icons.circle, color: Color(0xFF6DDBA1), size: 9), const SizedBox(width: 7),
      const Expanded(child: Text('SALA USERMODS ABERTA', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900))),
      if (owner) const Text('ANFITRIÃO', style: TextStyle(color: _muted, fontSize: 7)),
    ]),
    const SizedBox(height: 9),
    Text(room['lobbyCode']?.toString() ?? '------', style: const TextStyle(fontSize: 29, fontWeight: FontWeight.w900, letterSpacing: 3)),
    Text('Fila: ${queue.length} · Limite: ${room['maxPlayers'] ?? 15}', style: const TextStyle(color: _muted, fontSize: 8)),
    if (!owner && position > 0) ...[const SizedBox(height: 6), Text('SUA POSIÇÃO: $position', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900))],
    if (current.isNotEmpty) ...[
      const SizedBox(height: 8),
      Text('Chamada atual: ${_state?['currentCallerName'] ?? current}', style: const TextStyle(color: _paper, fontSize: 9)),
      Text(fallback ? 'Prazo de 10 segundos encerrado · entrada manual necessária' : 'Tempo da chamada: ${_state?['callSecondsRemaining'] ?? 0}s',
        style: const TextStyle(color: _muted, fontSize: 8)),
    ],
    const SizedBox(height: 12),
    Row(children: [
      Expanded(child: OutlinedButton.icon(onPressed: () => Clipboard.setData(ClipboardData(text: room['lobbyCode']?.toString() ?? '')),
        icon: const Icon(Icons.copy_rounded, size: 15), label: const Text('COPIAR CÓDIGO'))),
      if (owner) ...[const SizedBox(width: 8), Expanded(child: OutlinedButton.icon(
        onPressed: _busy ? null : () => _action('/community/room/close'), icon: const Icon(Icons.close_rounded, size: 15), label: const Text('ENCERRAR')))],
    ]),
    if (myTurn && !owner) const Padding(padding: EdgeInsets.only(top: 9),
      child: Text('É sua vez! Abra o jogo, entre usando o código e confirme a entrada.', style: TextStyle(color: Color(0xFF9CE8BD), fontSize: 9))),
  ]));

  Widget _yourTurnCard(Map<String, dynamic> room) => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('SUA VEZ DE ENTRAR!', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF9CE8BD))),
    const SizedBox(height: 7),
    const Text('Abra o Among Us e use o código. O app ainda não tem confirmação direta do jogo, então confirme manualmente depois que entrar.',
      style: TextStyle(color: _muted, fontSize: 8, height: 1.5)),
    const SizedBox(height: 10),
    Row(children: [
      Expanded(child: OutlinedButton.icon(onPressed: () => Clipboard.setData(ClipboardData(text: room['lobbyCode']?.toString() ?? '')),
        icon: const Icon(Icons.copy_rounded), label: const Text('COPIAR CÓDIGO'))),
      const SizedBox(width: 8),
      Expanded(child: FilledButton.icon(onPressed: _launchGame, icon: const Icon(Icons.play_arrow_rounded), label: const Text('ABRIR JOGO'))),
    ]),
    const SizedBox(height: 8),
    SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : () => _action('/community/queue/confirm', body: {'joined': true}),
      child: const Text('CONFIRMAR QUE ENTREI'))),
    SizedBox(width: double.infinity, child: TextButton(onPressed: _busy ? null : () => _action('/community/queue/confirm', body: {'joined': false}),
      child: const Text('NÃO CONSEGUI ENTRAR · PEDIR AJUDA'))),
  ]));

  Widget _queueCard(List<Map<String, dynamic>> queue, String current) => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [const Expanded(child: Text('FILA DE JOGADORES', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900))),
      Text('${queue.length} NA FILA', style: const TextStyle(color: _muted, fontSize: 7))]),
    const SizedBox(height: 9),
    if (queue.isEmpty) const Text('A fila está vazia.', style: TextStyle(color: _muted, fontSize: 8)),
    ...queue.map((player) {
      final called = player['friendCode']?.toString() == current;
      return Container(margin: const EdgeInsets.only(bottom: 6), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(color: _raised, borderRadius: BorderRadius.circular(10), border: Border.all(color: called ? const Color(0xFF767676) : _line)),
        child: Row(children: [
          Text('#${player['position']}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
          const SizedBox(width: 9),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(player['displayName']?.toString() ?? 'Jogador', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
            Text(player['friendCode']?.toString() ?? '', style: const TextStyle(color: _muted, fontSize: 7)),
          ])),
          if (called) const Text('CHAMADO', style: TextStyle(color: Color(0xFF9CE8BD), fontSize: 7)),
        ]),
      );
    }),
  ]));

  Widget _chatCard(List<Map<String, dynamic>> messages, bool staff) => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('CHAT DA FILA', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
    const SizedBox(height: 8),
    if (messages.isEmpty) const Text('Ainda não há mensagens.', style: TextStyle(color: _muted, fontSize: 8)),
    ...messages.map((message) {
      final system = message['system'] == true || message['friendCode'] == '';
      return Container(margin: const EdgeInsets.only(bottom: 7), padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(color: _raised, borderRadius: BorderRadius.circular(9)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(message['displayName']?.toString() ?? 'Jogador',
              style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: system ? _muted : _paper)),
            const SizedBox(height: 3), Text(message['text']?.toString() ?? '', style: const TextStyle(fontSize: 8, height: 1.4)),
          ])),
          if (!system) PopupMenuButton<String>(
            padding: EdgeInsets.zero, icon: const Icon(Icons.more_horiz, size: 17, color: _muted),
            onSelected: (value) {
              final target = message['friendCode']?.toString() ?? '';
              if (value == 'report') _report(message);
              if (value == 'delete') _moderate('delete', '', messageId: message['id']?.toString() ?? '');
              if (value == 'mute') _moderate('mute', target);
              if (value == 'kick') _moderate('kick', target);
              if (value == 'ban') _moderate('ban', target);
            },
            itemBuilder: (_) => [
              if (staff) const PopupMenuItem(value: 'delete', child: Text('Remover mensagem')),
              if (staff) const PopupMenuItem(value: 'mute', child: Text('Silenciar 10 min')),
              if (staff) const PopupMenuItem(value: 'kick', child: Text('Expulsar da fila')),
              if (staff) const PopupMenuItem(value: 'ban', child: Text('Bloquear do Jogar Comigo')),
              if (!staff) const PopupMenuItem(value: 'report', child: Text('Denunciar')),
            ],
          ),
        ]),
      );
    }),
    const SizedBox(height: 5),
    Row(children: [
      Expanded(child: TextField(controller: _chatInput, maxLength: 280,
        decoration: const InputDecoration(hintText: 'Escreva no chat...', counterText: ''),
        onSubmitted: (_) => _sendMessage())),
      const SizedBox(width: 7),
      IconButton.filled(onPressed: _busy ? null : _sendMessage, icon: const Icon(Icons.send_rounded, size: 17)),
    ]),
  ]));

  Widget _moderatorsCard() => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('MODERADORES DO JOGAR COMIGO', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
    const SizedBox(height: 6),
    const Text('Somente EoUser pode nomear ou remover moderadores. O Friend Code identifica a conta, mas não concede o cargo.', style: TextStyle(color: _muted, fontSize: 8, height: 1.5)),
    const SizedBox(height: 9),
    TextField(controller: _moderatorCode, decoration: const InputDecoration(labelText: 'Friend Code', hintText: 'Nome#1234')),
    const SizedBox(height: 8),
    Row(children: [
      Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _setModerator(true), child: const Text('NOMEAR'))),
      const SizedBox(width: 8),
      Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _setModerator(false), child: const Text('REMOVER'))),
    ]),
    const SizedBox(height: 8),
    ...((_state?['moderators'] as List?) ?? const []).map((value) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text('• $value', style: const TextStyle(color: _muted, fontSize: 8)))),
  ]));

  Widget _auditCard() {
    final audit = (_state?['audit'] as List?) ?? const [];
    final reports = (_state?['reports'] as List?) ?? const [];
    return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('DENÚNCIAS E HISTÓRICO', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
      const SizedBox(height: 7),
      Text('${reports.length} denúncia(s) pendente(s) · ${audit.length} ação(ões)', style: const TextStyle(color: _muted, fontSize: 8)),
      if (reports.isNotEmpty) ...[
        const SizedBox(height: 8),
        const Text('DENÚNCIAS PENDENTES', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800)),
        ...reports.take(8).whereType<Map>().map((raw) {
          final report = Map<String, dynamic>.from(raw);
          final reportId = report['id']?.toString() ?? '';
          final reason = report['reason']?.toString() ?? 'Sem descrição';
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Expanded(child: Text(reason, style: const TextStyle(color: _muted, fontSize: 8))),
              IconButton(
                tooltip: 'Marcar denúncia como revisada',
                visualDensity: VisualDensity.compact,
                onPressed: _busy || reportId.isEmpty
                    ? null
                    : () => _action('/community/reports/review', body: {'reportId': reportId}),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
              ),
            ]),
          );
        }),
      ],
      if (audit.isNotEmpty) ...[
        const SizedBox(height: 8),
        const Text('AÇÕES RECENTES', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800)),
        ...audit.take(8).map((item) => Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            '${item['action']} · ${item['targetFriendCode']} · ${item['reason']}',
            style: const TextStyle(color: _muted, fontSize: 7),
          ),
        )),
      ],
    ]));
  }
}
