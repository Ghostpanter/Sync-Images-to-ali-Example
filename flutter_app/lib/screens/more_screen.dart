import 'package:flutter/material.dart';

import 'acr_screen.dart';
import 'config_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('更多')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: const Text('阿里云镜像'),
            subtitle: const Text('列出 tag、删除镜像'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AcrScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('仓库配置'),
            subtitle: const Text('GitHub / ACR / Docker Hub 凭证'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ConfigScreen()),
            ),
          ),
          const Divider(),
          const ListTile(
            title: Text('关于'),
            subtitle: Text(
              'Sync-Images-to-ali-Example 跨端客户端\n'
              'Android / Windows / Linux · Flutter\n'
              '同步逻辑对齐仓库 scripts/ 与 GitHub Actions',
            ),
            isThreeLine: true,
          ),
        ],
      ),
    );
  }
}
