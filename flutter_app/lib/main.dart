import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/acr_screen.dart';
import 'screens/config_screen.dart';
import 'screens/images_screen.dart';
import 'screens/more_screen.dart';
import 'screens/sync_screen.dart';
import 'screens/tags_screen.dart';
import 'services/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SyncImagesApp());
}

class SyncImagesApp extends StatelessWidget {
  const SyncImagesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState()..init(),
      child: MaterialApp(
        title: '镜像同步',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1565C0),
            brightness: Brightness.light,
          ),
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF90CAF9),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: const HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  int index = 0;
  bool get isWide => MediaQuery.sizeOf(context).width >= 900;

  void go(int i) => setState(() => index = i);

  void openConfig() {
    if (isWide) {
      go(5);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ConfigScreen()),
      );
    }
  }

  void openAcr() {
    if (isWide) {
      go(4);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AcrScreen()),
      );
    }
  }

  static const _railPages = <Widget>[
    HomeDashboard(),
    ImagesScreen(),
    SyncScreen(),
    TagsScreen(),
    AcrScreen(),
    ConfigScreen(),
  ];

  static const _phonePages = <Widget>[
    HomeDashboard(),
    ImagesScreen(),
    SyncScreen(),
    TagsScreen(),
    MoreScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: index.clamp(0, _railPages.length - 1),
              onDestinationSelected: go,
              labelType: NavigationRailLabelType.all,
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: Text('首页'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.list_alt_outlined),
                  selectedIcon: Icon(Icons.list_alt),
                  label: Text('镜像'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.sync_outlined),
                  selectedIcon: Icon(Icons.sync),
                  label: Text('同步'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.sell_outlined),
                  selectedIcon: Icon(Icons.sell),
                  label: Text('查 Tag'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.cloud_outlined),
                  selectedIcon: Icon(Icons.cloud),
                  label: Text('阿里云'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings),
                  label: Text('配置'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _railPages[index.clamp(0, _railPages.length - 1)]),
          ],
        ),
      );
    }

    final phoneIndex = index.clamp(0, _phonePages.length - 1);
    return Scaffold(
      body: _phonePages[phoneIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: phoneIndex,
        onDestinationSelected: go,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: '首页',
          ),
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt),
            label: '镜像',
          ),
          NavigationDestination(
            icon: Icon(Icons.sync_outlined),
            selectedIcon: Icon(Icons.sync),
            label: '同步',
          ),
          NavigationDestination(
            icon: Icon(Icons.sell_outlined),
            selectedIcon: Icon(Icons.sell),
            label: 'Tag',
          ),
          NavigationDestination(
            icon: Icon(Icons.more_horiz),
            selectedIcon: Icon(Icons.more_horiz),
            label: '更多',
          ),
        ],
      ),
    );
  }
}

class HomeDashboard extends StatelessWidget {
  const HomeDashboard({super.key});

  HomeShellState? _shell(BuildContext context) =>
      context.findAncestorStateOfType<HomeShellState>();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final shell = _shell(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('镜像同步'),
        actions: [
          IconButton(
            tooltip: '仓库配置',
            onPressed: () => shell?.openConfig(),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '把 Docker 镜像同步到阿里云 ACR',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            '流程与仓库 scripts/client.sh 一致：本机维护 image.txt → 上传/触发 GitHub Actions → skopeo 增量拷到 ACR。',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: Icon(
                  Icons.settings,
                  size: 18,
                  color: state.config.hasGithubAuth ? Colors.green : null,
                ),
                label: Text(
                  state.config.hasGithubAuth ? 'GitHub 已配置' : '配置 GitHub Token',
                ),
                onPressed: () => shell?.openConfig(),
              ),
              ActionChip(
                avatar: Icon(
                  Icons.cloud,
                  size: 18,
                  color: state.config.hasAcrAuth ? Colors.green : null,
                ),
                label: Text(state.config.hasAcrAuth ? 'ACR 已配置' : '配置 ACR 账号'),
                onPressed: () => shell?.openConfig(),
              ),
              ActionChip(
                avatar: const Icon(Icons.list_alt, size: 18),
                label: Text('镜像 ${state.images.length} 项'),
                onPressed: () => shell?.go(1),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('快捷操作', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 3 : 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.6,
            children: [
              _actionCard(
                context,
                Icons.cloud_download,
                '拉取列表',
                '从 GitHub 读 image.txt',
                () => state.pullImageTxtFromGithub(),
              ),
              _actionCard(
                context,
                Icons.cloud_sync,
                '全量同步',
                '上传列表并触发 Action',
                () => state.fullSync(uploadFirst: true),
              ),
              _actionCard(
                context,
                Icons.sell,
                '查询 Tag',
                'Docker Hub / 其他仓库',
                () => shell?.go(3),
              ),
              _actionCard(
                context,
                Icons.delete_outline,
                '阿里云管理',
                '列出 / 删除 ACR tag',
                () => shell?.openAcr(),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!state.config.hasGithubAuth)
            Card(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: const ListTile(
                leading: Icon(Icons.key),
                title: Text('尚未配置 GitHub Token'),
                subtitle: Text('同步、上传列表需要带 repo + workflow 权限的 PAT。'),
              ),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('目标 ACR'),
            subtitle: Text(
              '${state.config.acrRegistry}/${state.config.acrNamespace}',
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('GitHub 仓库'),
            subtitle: Text(state.config.githubFullRepo),
          ),
        ],
      ),
    );
  }

  Widget _actionCard(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const Spacer(),
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
