import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'eouser_br_page.dart';

const Color _settingsInk = Color(0xFF050505);
const Color _settingsPanel = Color(0xFF111111);
const Color _settingsLine = Color(0xFF303030);
const Color _settingsMuted = Color(0xFF999999);

class _SettingDefinition {
  final String key;
  final String title;
  final String description;
  final String category;
  final bool initialValue;

  const _SettingDefinition(this.key, this.title, this.description, this.category, {this.initialValue = false});
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _storageKey = 'usermods_settings_50_v1';
  static const _roomKey = 'usermods_open_room_enabled';
  static const _favoritesKey = 'usermods_favorite_settings_v1';
  static const _bridge = MethodChannel('com.eouser.usermods/among');
  static const List<_SettingDefinition> _definitions = [
    _SettingDefinition('popup_notifications', 'Permitir notificações popup', 'Permite que o UserMods mostre avisos do sistema.', 'Notificações'),
    _SettingDefinition('notify_eouser_room', 'Notificar quando EoUser abrir sala', 'Receber um aviso quando a sala de EoUser for anunciada.', 'Notificações'),
    _SettingDefinition('notify_queue_call', 'Avisar quando chegar minha vez', 'Alerta quando você for chamado na fila.', 'Notificações'),
    _SettingDefinition('notify_queue_position', 'Avisar mudança de posição', 'Informa quando sua posição na fila mudar.', 'Notificações'),
    _SettingDefinition('notify_room_almost_full', 'Avisar quando a sala estiver quase cheia', 'Recebe um aviso quando restarem poucas vagas.', 'Notificações'),
    _SettingDefinition('notify_room_closed', 'Avisar quando a sala fechar', 'Informa quando uma sala acompanhada for encerrada.', 'Notificações'),
    _SettingDefinition('notify_app_updates', 'Notificar atualizações do UserMods', 'Recebe novidades sobre versões do aplicativo.', 'Notificações'),
    _SettingDefinition('notify_mod_updates', 'Notificar novos mods', 'Avisa quando um mod novo for publicado.', 'Notificações'),
    _SettingDefinition('notification_sound', 'Som nas notificações', 'Reproduz o som padrão dos avisos.', 'Notificações'),
    _SettingDefinition('notification_vibration', 'Vibração nas notificações', 'Usa vibração quando o Android permitir.', 'Notificações'),
    _SettingDefinition('queue_show_position', 'Mostrar posição na fila', 'Exibe sua posição atual na sala de espera.', 'Fila'),
    _SettingDefinition('queue_preview_players', 'Mostrar jogadores aguardando', 'Exibe a lista de participantes da fila.', 'Fila'),
    _SettingDefinition('queue_chat_enabled', 'Permitir chat da fila', 'Permite conversar com os outros jogadores na espera.', 'Fila'),
    _SettingDefinition('queue_join_leave_alerts', 'Avisar entradas e saídas', 'Mostra quando jogadores entram ou saem da fila.', 'Fila'),
    _SettingDefinition('queue_skip_alert', 'Avisar quando alguém pular a vez', 'Informa quando uma chamada for pulada.', 'Fila'),
    _SettingDefinition('queue_rejoin_after_error', 'Tentar voltar à fila após falha', 'Guarda a preferência de retorno após erro de conexão.', 'Fila'),
    _SettingDefinition('queue_confirm_exit', 'Confirmar antes de sair da fila', 'Evita sair da fila por toque acidental.', 'Fila', initialValue: true),
    _SettingDefinition('queue_eta', 'Mostrar tempo estimado', 'Exibe uma estimativa quando o servidor fornecer dados.', 'Fila', initialValue: true),
    _SettingDefinition('chat_filter', 'Filtro automático de linguagem', 'Oculta mensagens que violem as regras do chat.', 'Chat', initialValue: true),
    _SettingDefinition('chat_block_links', 'Bloquear links no chat', 'Impede a exibição de links no chat da fila.', 'Chat', initialValue: true),
    _SettingDefinition('chat_duplicate_filter', 'Ocultar mensagens repetidas', 'Reduz spam de mensagens iguais.', 'Chat', initialValue: true),
    _SettingDefinition('chat_timestamps', 'Mostrar horário das mensagens', 'Exibe o horário de cada mensagem.', 'Chat', initialValue: true),
    _SettingDefinition('chat_system_messages', 'Mostrar mensagens do sistema', 'Exibe avisos automáticos da fila.', 'Chat', initialValue: true),
    _SettingDefinition('chat_private_messages', 'Permitir mensagens privadas', 'Permite mensagens diretas se o serviço oferecer esse recurso.', 'Chat'),
    _SettingDefinition('chat_sounds', 'Som do chat', 'Reproduz um aviso ao receber mensagens.', 'Chat'),
    _SettingDefinition('chat_confirm_reports', 'Confirmar antes de denunciar', 'Pede confirmação antes de enviar uma denúncia.', 'Chat', initialValue: true),
    _SettingDefinition('privacy_show_friend_code', 'Mostrar Friend Code no perfil', 'Exibe seu Friend Code no perfil público.', 'Privacidade', initialValue: true),
    _SettingDefinition('privacy_search_friend_code', 'Permitir busca pelo Friend Code', 'Permite que outros encontrem seu perfil pelo código.', 'Privacidade', initialValue: true),
    _SettingDefinition('privacy_online_status', 'Mostrar status online', 'Exibe quando você estiver disponível.', 'Privacidade', initialValue: true),
    _SettingDefinition('privacy_share_stats', 'Compartilhar estatísticas de partidas', 'Permite exibir estatísticas no perfil público.', 'Privacidade'),
    _SettingDefinition('privacy_allow_invites', 'Permitir convites para salas', 'Permite receber convites de outros jogadores.', 'Privacidade', initialValue: true),
    _SettingDefinition('privacy_allow_messages', 'Permitir mensagens de jogadores', 'Controla o recebimento de mensagens da comunidade.', 'Privacidade', initialValue: true),
    _SettingDefinition('privacy_telemetry', 'Permitir diagnóstico anônimo', 'Compartilha dados técnicos mínimos para diagnóstico, se ativado.', 'Privacidade'),
    _SettingDefinition('privacy_confirm_account', 'Confirmar ações da conta', 'Pede confirmação para desvincular ou alterar a conta.', 'Privacidade', initialValue: true),
    _SettingDefinition('ui_compact_cards', 'Cartões compactos', 'Usa cartões menores nas listas.', 'Interface'),
    _SettingDefinition('ui_tips', 'Mostrar dicas', 'Exibe dicas de uso nas páginas do aplicativo.', 'Interface', initialValue: true),
    _SettingDefinition('ui_smooth_animations', 'Animações suaves', 'Ativa transições visuais do UserMods.', 'Interface', initialValue: true),
    _SettingDefinition('ui_high_contrast', 'Alto contraste', 'Aumenta o contraste dos elementos.', 'Interface'),
    _SettingDefinition('ui_keep_screen_awake', 'Manter tela ligada no chat', 'Evita apagar a tela enquanto você acompanha a fila.', 'Interface'),
    _SettingDefinition('ui_connection_status', 'Mostrar estado da conexão', 'Exibe o estado do servidor na interface.', 'Interface', initialValue: true),
    _SettingDefinition('ui_active_profile', 'Mostrar perfil ativo', 'Exibe o perfil selecionado na tela inicial.', 'Interface', initialValue: true),
    _SettingDefinition('ui_game_status', 'Mostrar estado do jogo', 'Exibe se o Among Us foi encontrado no aparelho.', 'Interface', initialValue: true),
    _SettingDefinition('perf_reduce_animations', 'Reduzir animações', 'Reduz animações do próprio UserMods.', 'Desempenho'),
    _SettingDefinition('perf_background_battery', 'Economizar bateria em segundo plano', 'Prefere verificações menos frequentes em segundo plano.', 'Desempenho', initialValue: true),
    _SettingDefinition('perf_catalog_refresh', 'Atualizar catálogo automaticamente', 'Atualiza o catálogo quando houver conexão.', 'Desempenho'),
    _SettingDefinition('perf_auto_mod_updates', 'Verificar atualizações de mods', 'Consulta versões novas de mods quando disponível.', 'Desempenho'),
    _SettingDefinition('perf_lazy_images', 'Carregar imagens sob demanda', 'Evita carregar imagens que não estão visíveis.', 'Desempenho', initialValue: true),
    _SettingDefinition('perf_clear_cache', 'Limpar cache ao sair', 'Solicita a limpeza do cache local temporário.', 'Desempenho'),
    _SettingDefinition('perf_basic_logs', 'Guardar logs básicos', 'Mantém registros técnicos para diagnóstico.', 'Desempenho', initialValue: true),
    _SettingDefinition('perf_startup_tips', 'Dicas na inicialização', 'Mostra uma dica curta ao abrir o UserMods.', 'Desempenho'),
  ];

  final Map<String, bool> _values = {
    for (final item in _definitions) item.key: item.initialValue,
  };
  final TextEditingController _search = TextEditingController();
  bool _loading = true;
  bool _openRoom = false;
  bool _favoritesOnly = false;
  final Set<String> _favorites = <String>{};
  String _category = 'Todas';

  static const _categories = ['Todas', 'Notificações', 'Fila', 'Chat', 'Privacidade', 'Interface', 'Desempenho'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null) {
      try {
        final saved = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        for (final item in _definitions) {
          if (saved[item.key] is bool) _values[item.key] = saved[item.key] as bool;
        }
      } catch (_) {}
    }
    _openRoom = prefs.getBool(_roomKey) ?? false;
    _favorites.addAll(prefs.getStringList(_favoritesKey) ?? const <String>[]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(_values));
    await prefs.setBool(_roomKey, _openRoom);
  }

  Future<void> _toggleFavorite(String key) async {
    setState(() {
      if (_favorites.contains(key)) {
        _favorites.remove(key);
      } else {
        _favorites.add(key);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoritesKey, _favorites.toList());
  }

  Future<void> _setSetting(_SettingDefinition item, bool value) async {
    if (item.key == 'popup_notifications' && value) {
      try {
        final allowed = await _bridge.invokeMethod<bool>('requestNotificationPermission') ?? false;
        if (!allowed) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Permissão de notificações não concedida no Android.')));
          return;
        }
      } on PlatformException {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível solicitar a permissão de notificações.')));
        return;
      } on MissingPluginException {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Atualize o UserMods para solicitar notificações popup.')));
        return;
      }
    }
    setState(() => _values[item.key] = value);
    await _save();
  }

  Future<void> _setOpenRoom(bool value) async {
    setState(() => _openRoom = value);
    await _save();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(value
        ? 'Disponibilidade salva neste aparelho. O anúncio online depende do serviço de salas.'
        : 'Disponibilidade desativada neste aparelho.'),
    ));
  }

  Future<void> _reset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('RESTAURAR AJUSTES?'),
        content: const Text('Os 50 ajustes gerais e a disponibilidade de sala voltarão aos valores padrão.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('CANCELAR')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('RESTAURAR')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      for (final item in _definitions) {
        _values[item.key] = item.initialValue;
      }
      _openRoom = false;
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final visible = _definitions.where((item) {
      final categoryMatch = _favoritesOnly
          ? _favorites.contains(item.key)
          : (_category == 'Todas' || item.category == _category);
      final queryMatch = query.isEmpty ||
        item.title.toLowerCase().contains(query) ||
        item.description.toLowerCase().contains(query);
      return categoryMatch && queryMatch;
    }).toList();
    final enabledCount = _values.values.where((value) => value).length;

    return Scaffold(
      backgroundColor: _settingsInk,
      appBar: AppBar(
        title: const Text('CONFIGURAÇÕES'),
        actions: [
          IconButton(tooltip: 'Restaurar padrões', onPressed: _loading ? null : _reset,
            icon: const Icon(Icons.restart_alt_rounded)),
        ],
      ),
      body: _loading
        ? const Center(child: CircularProgressIndicator(color: Colors.white))
        : ListView(
          padding: const EdgeInsets.fromLTRB(17, 9, 17, 28),
          children: [
            const Text('USERMODS / PREFERÊNCIAS',
                style: TextStyle(color: _settingsMuted, fontSize: 8, letterSpacing: 1)),
            const SizedBox(height: 7),
            const Text('50 ajustes + sala',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(enabledCount.toString() + ' de 50 ajustes ativados',
                style: const TextStyle(color: _settingsMuted, fontSize: 9)),
            const SizedBox(height: 15),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _settingsPanel,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: _settingsLine),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.meeting_room_outlined, size: 21),
                  const SizedBox(width: 10),
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ABRIR SALA PARA JOGAR COMIGO',
                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
                    SizedBox(height: 4),
                    Text('Opção extra 51 · Disponibilidade do anfitrião',
                        style: TextStyle(color: _settingsMuted, fontSize: 8)),
                  ])),
                  Switch(
                    value: _openRoom,
                    activeColor: Colors.white,
                    onChanged: _setOpenRoom,
                  ),
                ]),
                const Text(
                  'Esta opção salva sua disponibilidade local. O anúncio para todos os jogadores será conectado quando a API de salas tiver o endpoint de publicação e a conta estiver autenticada.',
                  style: TextStyle(color: _settingsMuted, fontSize: 8, height: 1.5),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: _settingsPanel,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: _settingsLine),
              ),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded, size: 19),
                  hintText: 'Pesquisar ajustes',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
            const SizedBox(height: 11),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                selected: _favoritesOnly,
                avatar: Icon(_favoritesOnly ? Icons.star_rounded : Icons.star_border_rounded, size: 15),
                label: Text(_favoritesOnly ? 'MOSTRANDO FAVORITOS' : 'FILTRAR FAVORITOS', style: const TextStyle(fontSize: 8)),
                onSelected: (value) => setState(() => _favoritesOnly = value),
              ),
            ),
            const SizedBox(height: 5),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: _categories.map((category) => Padding(
                padding: const EdgeInsets.only(right: 7),
                child: ChoiceChip(
                  selected: _category == category,
                  label: Text(category, style: const TextStyle(fontSize: 8)),
                  onSelected: (_) => setState(() => _category = category),
                ),
              )).toList()),
            ),
            const SizedBox(height: 14),
            if (visible.isEmpty)
              const Center(child: Padding(
                padding: EdgeInsets.all(22),
                child: Text('Nenhum ajuste encontrado.', style: TextStyle(color: _settingsMuted, fontSize: 9)),
              ))
            else
              ...visible.map((item) => Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
                decoration: BoxDecoration(
                  color: _settingsPanel,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _settingsLine),
                ),
                child: Material(
                  color: _settingsPanel,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: Row(children: [
                    Expanded(child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeThumbColor: Colors.white,
                      title: Text(item.title, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
                      subtitle: Text(item.category + ' · ' + item.description,
                          style: const TextStyle(color: _settingsMuted, fontSize: 7, height: 1.45)),
                      value: _values[item.key] ?? item.initialValue,
                      onChanged: (value) => _setSetting(item, value),
                    )),
                    IconButton(
                      tooltip: _favorites.contains(item.key) ? 'Remover dos favoritos' : 'Adicionar aos favoritos',
                      onPressed: () => _toggleFavorite(item.key),
                      icon: Icon(_favorites.contains(item.key) ? Icons.star_rounded : Icons.star_border_rounded,
                        color: _favorites.contains(item.key) ? Colors.white : _settingsMuted, size: 18),
                    ),
                  ]),
                ),
              )),
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _settingsPanel,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _settingsLine),
              ),
              child: Row(children: [
                const Icon(Icons.dns_outlined, size: 22),
                const SizedBox(width: 10),
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('SERVIDOR EOUSER-BR', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
                  SizedBox(height: 4),
                  Text('Conectar, desativar ou remover a integração.', style: TextStyle(color: _settingsMuted, fontSize: 8)),
                ])),
                IconButton(
                  tooltip: 'Configurar EoUser-BR',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const EoUserBrPage())),
                  icon: const Icon(Icons.arrow_forward_ios_rounded, size: 17),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            const Text(
              'As 50 preferências são salvas localmente. Recursos que exigem sincronização, notificações remotas ou alterações internas no jogo precisam do serviço e do suporte correspondente.',
              style: TextStyle(color: _settingsMuted, fontSize: 8, height: 1.5),
            ),
          ],
        ),
    );
  }
}
