import 'package:file_picker/file_picker.dart';
import 'profiles_page.dart';
import 'account_page.dart';
import 'virtual_environment_page.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const UserModsApp());
}

const Color ink = Color(0xFF000000);
const Color panel = Color(0xFF111111);
const Color panelLight = Color(0xFF202020);
const Color violet = Color(0xFFFFFFFF);
const Color cyan = Color(0xFFE5E5E5);

class UserModsApp extends StatelessWidget {
  const UserModsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UserMods',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: ink,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.white,
          brightness: Brightness.dark,
          surface: panel,
        ),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const UserModsShell(),
    );
  }
}

class UserModsShell extends StatefulWidget {
  const UserModsShell({super.key});

  @override
  State<UserModsShell> createState() => _UserModsShellState();
}

class _UserModsShellState extends State<UserModsShell> {
  int selectedTab = 0;
  final List<String> importedFiles = [];

  void addImportedFile(String name) {
    setState(() => importedFiles.insert(0, name));
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const ProfilesPage(),
      ModsPage(),
      const OptimizationPage(),
      HomePage(onOpenMods: () => setState(() => selectedTab = 1)),
    ];

    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: selectedTab, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        backgroundColor: const Color(0xFF080808),
        indicatorColor: Colors.white.withValues(alpha: 0.16),
        selectedIndex: selectedTab,
        onDestinationSelected: (index) => setState(() => selectedTab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.folder_special_outlined), selectedIcon: Icon(Icons.folder_special), label: 'Perfis'),
          NavigationDestination(icon: Icon(Icons.extension_outlined), selectedIcon: Icon(Icons.extension), label: 'Mods'),
          NavigationDestination(icon: Icon(Icons.tune_rounded), selectedIcon: Icon(Icons.tune), label: 'Optimizar'),
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Início'),
        ],
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  final VoidCallback onOpenMods;
  const HomePage({super.key, required this.onOpenMods});

  @override
  Widget build(BuildContext context) {
    return AppPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandHeader(),
          const SizedBox(height: 26),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF080808), Color(0xFF202020), Color(0xFF101010)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: .10)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: cyan.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: const Text('SUA CENTRAL DE MODS',
                      style: TextStyle(color: cyan, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                ),
                const SizedBox(height: 18),
                const Text('Mods.\nDo seu jeito.',
                    style: TextStyle(fontSize: 34, height: 1.04, fontWeight: FontWeight.w900, letterSpacing: -.8)),
                const SizedBox(height: 10),
                Text('Organize seus mods e descubra ferramentas para cuidar do seu jogo.',
                    style: TextStyle(color: Colors.white.withValues(alpha: .72), height: 1.45)),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onOpenMods,
                  icon: const Icon(Icons.grid_view_rounded, size: 18),
                  label: const Text('Explorar meus mods'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF17152A),
                    padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VirtualEnvironmentPage())),
                  icon: const Icon(Icons.layers_rounded, size: 18),
                  label: const Text('Abrir ambiente virtual'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                    padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 27),
          const SectionHeading(title: 'Sua biblioteca', action: '2 mods'),
          const SizedBox(height: 13),
          const ModTile(
            name: 'OnePlayer',
            description: 'Mod para partidas com um jogador.',
            icon: Icons.person_rounded,
            color: cyan,
            status: 'Disponível na biblioteca',
          ),
          const SizedBox(height: 11),
          const ModTile(
            name: 'Color',
            description: 'Personalização de cores no jogo.',
            icon: Icons.palette_rounded,
            color: violet,
            status: 'Disponível na biblioteca',
          ),
          const SizedBox(height: 25),
          const SectionHeading(title: 'Acesso rápido'),
          const SizedBox(height: 13),
          Row(
            children: const [
              Expanded(child: QuickTile(icon: Icons.bolt_rounded, title: 'Optimization', subtitle: 'Ferramentas')),
              SizedBox(width: 11),
              Expanded(child: QuickTile(icon: Icons.file_upload_rounded, title: 'Importar', subtitle: 'Adicionar arquivo')),
            ],
          ),
          const SizedBox(height: 18),
          const InfoNote(
            icon: Icons.info_outline_rounded,
            text: 'Esta é a primeira versão do UserMods. Algumas funções serão ativadas nas próximas atualizações.',
          ),
        ],
      ),
    );
  }
}

class ModsPage extends StatelessWidget {
  ModsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          PageTitle(title: 'Meus Mods', subtitle: 'Sua coleção em um só lugar.'),
          SizedBox(height: 22),
          ModTile(
            name: 'OnePlayer',
            description: 'Mod para partidas com um jogador.',
            icon: Icons.person_rounded,
            color: cyan,
            status: 'Biblioteca inicial',
          ),
          SizedBox(height: 12),
          ModTile(
            name: 'Color',
            description: 'Personalização de cores no jogo.',
            icon: Icons.palette_rounded,
            color: violet,
            status: 'Biblioteca inicial',
          ),
          SizedBox(height: 20),
          InfoNote(
            icon: Icons.construction_rounded,
            text: 'A instalação e a execução de mods serão implementadas conforme cada mod e versão do jogo forem preparados para Android.',
          ),
        ],
      ),
    );
  }
}

class ImportPage extends StatefulWidget {
  final List<String> importedFiles;
  final ValueChanged<String> onImported;

  const ImportPage({super.key, required this.importedFiles, required this.onImported});

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  bool picking = false;

  Future<void> pickFile() async {
    setState(() => picking = true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['dll', 'zip', 'apk'],
      );
      if (!mounted) return;
      if (result.isNotEmpty) {
        final file = result.single;
        widget.onImported(file.name);
        final isDll = file.extension?.toLowerCase() == 'dll';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isDll
                ? 'DLL adicionada à lista. DLLs de Windows não executam no Android.'
                : '${file.name} adicionado à lista de importações.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível importar o arquivo: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageTitle(title: 'Importar arquivos', subtitle: 'Adicione arquivos à sua lista.'),
          const SizedBox(height: 22),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: violet.withValues(alpha: .38)),
            ),
            child: Column(
              children: [
                Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    color: violet.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(Icons.file_upload_outlined, color: violet, size: 32),
                ),
                const SizedBox(height: 16),
                const Text('Escolha um arquivo', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 7),
                Text('Formatos aceitos nesta versão: DLL, ZIP e APK',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withValues(alpha: .58), fontSize: 12)),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: picking ? null : pickFile,
                  icon: picking
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.folder_open_rounded),
                  label: Text(picking ? 'Abrindo...' : 'Selecionar arquivo'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const InfoNote(
            icon: Icons.warning_amber_rounded,
            text: 'Importar não significa executar. DLLs são arquivos de Windows e não podem ser carregadas diretamente pelo Android. APKs também exigem instalação e permissões do sistema.',
          ),
          const SizedBox(height: 25),
          const SectionHeading(title: 'Importações recentes'),
          const SizedBox(height: 12),
          if (widget.importedFiles.isEmpty)
            const EmptyState(icon: Icons.inbox_outlined, text: 'Nenhum arquivo importado ainda.')
          else
            ...widget.importedFiles.map((name) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: FileRow(name: name),
                )),
        ],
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
  final Map<String, bool> enabled = {
    'Animações reduzidas no app': false,
    'Atualizações em segundo plano': false,
    'Alertas de manutenção': true,
  };

  @override
  Widget build(BuildContext context) {
    return AppPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageTitle(title: 'Optimization', subtitle: 'Ferramentas e ajustes de desempenho.'),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF173B49), Color(0xFF20234A)]),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Row(
              children: [
                Icon(Icons.speed_rounded, color: cyan, size: 38),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Central de otimização', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                      SizedBox(height: 4),
                      Text('Ajustes seguros do próprio aplicativo.', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeading(title: 'Ajustes disponíveis'),
          const SizedBox(height: 8),
          ...enabled.keys.map((label) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: cyan,
                title: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  label == 'Animações reduzidas no app'
                      ? 'Reduz efeitos visuais dentro do UserMods.'
                      : label == 'Atualizações em segundo plano'
                          ? 'Preferência para futuras verificações automáticas.'
                          : 'Lembretes sobre atualizações e manutenção.',
                  style: TextStyle(color: Colors.white.withValues(alpha: .52), fontSize: 11),
                ),
                value: enabled[label]!,
                onChanged: (value) => setState(() => enabled[label] = value),
              )),
          const SizedBox(height: 12),
          const InfoNote(
            icon: Icons.shield_outlined,
            text: 'No Android, o UserMods não promete aumentar FPS nem limpar a memória de outros apps. Otimizações avançadas dependerão de recursos reais e das permissões permitidas pelo sistema.',
          ),
        ],
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          PageTitle(title: 'Configurações', subtitle: 'Informações e preferências do UserMods.'),
          SizedBox(height: 22),
          SettingsTile(icon: Icons.info_outline_rounded, title: 'Sobre o UserMods', subtitle: 'Versão 1.0.0 • Android primeiro'),
          SettingsTile(icon: Icons.palette_outlined, title: 'Aparência', subtitle: 'Tema escuro'),
          SettingsTile(icon: Icons.system_update_alt_rounded, title: 'Atualizações', subtitle: 'Sistema de atualização em desenvolvimento'),
          SizedBox(height: 18),
          InfoNote(icon: Icons.favorite_border_rounded, text: 'Criado por EoUser. Mais mods e recursos chegarão em futuras atualizações.'),
        ],
      ),
    );
  }
}

class AppPage extends StatelessWidget {
  final Widget child;
  const AppPage({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: child,
    );
  }
}

class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(colors: [Color(0xFFFFFFFF), Color(0xFF777777)]),
          ),
          child: const Icon(Icons.extension_rounded, color: Colors.black, size: 24),
        ),
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('UserMods', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, letterSpacing: -.4)),
            Text('MODS • TOOLS • MORE', style: TextStyle(fontSize: 9, letterSpacing: 1.35, color: Colors.white54, fontWeight: FontWeight.w700)),
          ],
        ),
        const Spacer(),
        IconButton(
          tooltip: 'Meu perfil',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfilePage())),
          icon: const Icon(Icons.account_circle_rounded, color: Colors.white, size: 29),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(30)),
          child: const Row(children: [
            Icon(Icons.circle, color: cyan, size: 7),
            SizedBox(width: 6),
            Text('v1.0.0', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
          ]),
        ),
      ],
    );
  }
}

class PageTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  const PageTitle({super.key, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandHeader(),
          const SizedBox(height: 27),
          Text(title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: -.6)),
          const SizedBox(height: 5),
          Text(subtitle, style: TextStyle(color: Colors.white.withValues(alpha: .55), fontSize: 13)),
        ],
      );
}

class SectionHeading extends StatelessWidget {
  final String title;
  final String? action;
  const SectionHeading({super.key, required this.title, this.action});

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const Spacer(),
          if (action != null) Text(action!, style: const TextStyle(color: cyan, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      );
}

class ModTile extends StatelessWidget {
  final String name;
  final String description;
  final String status;
  final IconData icon;
  final Color color;

  const ModTile({
    super.key,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.status,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: .055)),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: color.withValues(alpha: .14), borderRadius: BorderRadius.circular(15)),
              child: Icon(icon, color: color, size: 25),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 3),
                  Text(description, style: TextStyle(color: Colors.white.withValues(alpha: .58), fontSize: 11)),
                  const SizedBox(height: 6),
                  Text(status, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white38),
          ],
        ),
      );
}

class QuickTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const QuickTile({super.key, required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(17)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: cyan, size: 23),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 3),
          Text(subtitle, style: TextStyle(color: Colors.white.withValues(alpha: .5), fontSize: 10)),
        ]),
      );
}

class InfoNote extends StatelessWidget {
  final IconData icon;
  final String text;
  const InfoNote({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFF202020), borderRadius: BorderRadius.circular(15)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: cyan, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: Colors.white.withValues(alpha: .7), fontSize: 11, height: 1.45))),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Icon(icon, color: Colors.white38, size: 30),
          const SizedBox(height: 9),
          Text(text, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ]),
      );
}

class FileRow extends StatelessWidget {
  final String name;
  const FileRow({super.key, required this.name});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Icon(Icons.insert_drive_file_outlined, color: violet),
          const SizedBox(width: 10),
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
          const Icon(Icons.check_circle_outline, color: cyan, size: 18),
        ]),
      );
}

class SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const SettingsTile({super.key, required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(vertical: 3),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: panelLight, borderRadius: BorderRadius.circular(13)),
          child: Icon(icon, color: cyan),
        ),
        title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.white54)),
      );
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _friendId = TextEditingController(text: 'closesense#5474');
  final _channel = TextEditingController();
  final _channelUrl = TextEditingController();
  final _reason = TextEditingController();
  final _subscribers = TextEditingController();
  String _platform = 'YouTube';
  bool _sent = false;

  @override
  void dispose() {
    _friendId.dispose();
    _channel.dispose();
    _channelUrl.dispose();
    _reason.dispose();
    _subscribers.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    if (!_formKey.currentState!.validate()) return;
    final subscriberCount = int.tryParse(_subscribers.text.trim());
    if (subscriberCount == null || subscriberCount < 1000) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A tag CC exige pelo menos 1.000 inscritos no YouTube.')));
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cc_request_draft', jsonEncode({
      'friendId': _friendId.text.trim(),
      'channel': _channel.text.trim(),
      'platform': _platform,
      'subscribers': subscriberCount,
      'channelUrl': _channelUrl.text.trim(),
      'reason': _reason.text.trim(),
      'savedAt': DateTime.now().toIso8601String(),
    }));
    if (!mounted) return;
    setState(() => _sent = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Solicitação salva neste aparelho. O envio ao painel ainda depende do servidor.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageTitle(title: 'Perfil e verificação', subtitle: 'Identidade, selo e solicitações de criador.'),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountPage())),
              icon: const Icon(Icons.account_circle_outlined),
              label: const Text('Conta Among Us / Login Starlight'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), padding: const EdgeInsets.symmetric(vertical: 13)),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: violet.withValues(alpha: .28))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('PRÉVIA DO PERFIL', style: TextStyle(color: cyan, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              const SizedBox(height: 15),
              Row(children: [
                Container(width: 48, height: 48, decoration: BoxDecoration(gradient: const LinearGradient(colors: [violet, cyan]), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.person_rounded, color: Colors.white, size: 27)),
                const SizedBox(width: 12),
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('Seu nome', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    SizedBox(width: 6),
                    VerifiedMark(color: Color(0xFF42A5F5)),
                  ]),
                  SizedBox(height: 7),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    ProfileTag(label: 'CRIADOR', first: Color(0xFF555555), second: Color(0xFF222222)),
                    SizedBox(width: 6),
                    ProfileTag(label: 'DUAS CORES', first: Color(0xFF777777), second: Color(0xFF333333)),
                  ]),
                ])),
              ]),
              const SizedBox(height: 12),
              Text('Exemplo visual. O selo e as tags reais serão atribuídos pelo painel administrativo.', style: TextStyle(color: Colors.white.withValues(alpha: .55), fontSize: 11, height: 1.4)),
            ]),
          ),
          const SizedBox(height: 22),
          const SectionHeading(title: 'Solicitar tag CC'),
          const SizedBox(height: 7),
          Text('Preencha os dados para solicitar uma análise como criador de conteúdo.', style: TextStyle(color: Colors.white.withValues(alpha: .58), fontSize: 12, height: 1.45)),
          const SizedBox(height: 14),
          Form(key: _formKey, child: Column(children: [
            _profileField(controller: _friendId, label: 'Friend ID', hint: 'Seu Friend Code do Among Us', icon: Icons.tag_rounded),
            const SizedBox(height: 11),
            _profileField(controller: _channel, label: 'Nome do canal', hint: 'Nome do seu canal ou perfil', icon: Icons.account_circle_outlined),
            const SizedBox(height: 11),
            DropdownButtonFormField<String>(
              value: _platform,
              decoration: _fieldDecoration('Plataforma', Icons.video_library_outlined),
              items: const ['YouTube'].map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
              onChanged: (value) => setState(() => _platform = value ?? 'YouTube'),
            ),
            const SizedBox(height: 11),
            _profileField(controller: _subscribers, label: 'Inscritos no YouTube', hint: 'Mínimo: 1000', icon: Icons.people_alt_outlined, keyboardType: TextInputType.number),
            const SizedBox(height: 11),
            _profileField(controller: _channelUrl, label: 'Link do canal', hint: 'https://...', icon: Icons.link_rounded, keyboardType: TextInputType.url),
            const SizedBox(height: 11),
            _profileField(controller: _reason, label: 'Por que deseja a tag CC?', hint: 'Conte um pouco sobre seu conteúdo', icon: Icons.edit_note_rounded, maxLines: 3),
            const SizedBox(height: 15),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: _submitRequest,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Enviar solicitação'),
              style: FilledButton.styleFrom(backgroundColor: violet, padding: const EdgeInsets.symmetric(vertical: 14)),
            )),
            if (_sent) ...[
              const SizedBox(height: 10),
              const InfoNote(icon: Icons.info_outline_rounded, text: 'Seus dados foram validados nesta prévia. O envio real e a análise pelo EoUser Host+ ainda precisam da integração com o servidor.'),
            ],
          ])),
          const SizedBox(height: 18),
          const InfoNote(icon: Icons.verified_user_outlined, text: 'O selo de verificado e as tags oficiais não podem ser escolhidos pelo usuário. Eles serão concedidos ou removidos por você no painel do EoUser Host+, usando o Friend ID.'),
        ],
      ),
    );
  }

  Widget _profileField({required TextEditingController controller, required String label, required String hint, required IconData icon, TextInputType? keyboardType, int maxLines = 1}) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: const TextStyle(fontSize: 13),
      decoration: _fieldDecoration(label, icon).copyWith(hintText: hint),
      validator: (value) => (value == null || value.trim().isEmpty) ? 'Preencha este campo.' : null,
    );
  }

  InputDecoration _fieldDecoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, size: 19),
    filled: true,
    fillColor: panel,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.white.withValues(alpha: .08))),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.white.withValues(alpha: .08))),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: violet)),
  );
}

class VerifiedMark extends StatelessWidget {
  final Color color;
  const VerifiedMark({super.key, required this.color});
  @override
  Widget build(BuildContext context) => Icon(Icons.verified_rounded, color: color, size: 19);
}

class ProfileTag extends StatelessWidget {
  final String label;
  final Color first;
  final Color second;
  const ProfileTag({super.key, required this.label, required this.first, required this.second});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: second, border: Border.all(color: Colors.white24), borderRadius: BorderRadius.circular(6)),
    child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: .5)),
  );
}
