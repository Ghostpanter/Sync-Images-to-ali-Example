import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_config.dart';
import '../services/app_state.dart';
import '../widgets/layout.dart';

class ConfigScreen extends StatefulWidget {
  const ConfigScreen({super.key});

  @override
  State<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends State<ConfigScreen> {
  late final TextEditingController _owner;
  late final TextEditingController _repo;
  late final TextEditingController _branch;
  late final TextEditingController _workflow;
  late final TextEditingController _ghToken;
  late final TextEditingController _acrRegistry;
  late final TextEditingController _acrNs;
  late final TextEditingController _acrUser;
  late final TextEditingController _acrPass;
  late final TextEditingController _dockerUser;
  late final TextEditingController _dockerPass;
  late final TextEditingController _os;
  late final TextEditingController _arch;
  late final TextEditingController _shard;
  late final TextEditingController _jobs;
  bool _obscureGh = true;
  bool _obscureAcr = true;
  bool _obscureDocker = true;

  @override
  void initState() {
    super.initState();
    final c = context.read<AppState>().config;
    _owner = TextEditingController(text: c.githubOwner);
    _repo = TextEditingController(text: c.githubRepo);
    _branch = TextEditingController(text: c.githubBranch);
    _workflow = TextEditingController(text: c.githubWorkflow);
    _ghToken = TextEditingController(text: c.githubToken);
    _acrRegistry = TextEditingController(text: c.acrRegistry);
    _acrNs = TextEditingController(text: c.acrNamespace);
    _acrUser = TextEditingController(text: c.acrUsername);
    _acrPass = TextEditingController(text: c.acrPassword);
    _dockerUser = TextEditingController(text: c.dockerUsername);
    _dockerPass = TextEditingController(text: c.dockerPassword);
    _os = TextEditingController(text: c.syncOs);
    _arch = TextEditingController(text: c.syncArch);
    _shard = TextEditingController(text: c.shardCount);
    _jobs = TextEditingController(text: c.jobsPerShard);
  }

  @override
  void dispose() {
    for (final c in [
      _owner, _repo, _branch, _workflow, _ghToken, _acrRegistry, _acrNs,
      _acrUser, _acrPass, _dockerUser, _dockerPass, _os, _arch, _shard, _jobs,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final next = AppConfig(
      githubOwner: _owner.text,
      githubRepo: _repo.text,
      githubBranch: _branch.text,
      githubWorkflow: _workflow.text,
      githubToken: _ghToken.text,
      acrRegistry: _acrRegistry.text,
      acrNamespace: _acrNs.text,
      acrUsername: _acrUser.text,
      acrPassword: _acrPass.text,
      dockerUsername: _dockerUser.text,
      dockerPassword: _dockerPass.text,
      syncOs: _os.text,
      syncArch: _arch.text,
      shardCount: _shard.text,
      jobsPerShard: _jobs.text,
    );
    await context.read<AppState>().saveConfig(next);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('配置已保存（凭证仅存本机）')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('仓库配置'),
        actions: [
          TextButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined),
            label: const Text('保存'),
          ),
        ],
      ),
      body: ListView(
        padding: AppLayout.of(context).pageInsets,
        children: [
          _section('GitHub（触发同步，对齐 scripts/client.sh）'),
          _field(_owner, 'Owner', hint: 'Ghostpanter'),
          _field(_repo, '仓库名', hint: 'Sync-Images-to-ali-Example'),
          _field(_branch, '分支', hint: 'main'),
          _field(_workflow, 'Workflow 文件名', hint: 'learn-github-actions.yml'),
          _field(
            _ghToken,
            'GitHub Token',
            hint: '需要 repo + workflow 权限',
            obscure: _obscureGh,
            toggle: () => setState(() => _obscureGh = !_obscureGh),
          ),
          const SizedBox(height: 16),
          _section('阿里云 ACR（查询 tag / 删除镜像）'),
          _field(_acrRegistry, 'Registry', hint: 'registry.cn-hangzhou.aliyuncs.com'),
          _field(_acrNs, 'Namespace', hint: 'kkun'),
          _field(_acrUser, 'ACR 用户名'),
          _field(
            _acrPass,
            'ACR 密码 / 固定密码',
            obscure: _obscureAcr,
            toggle: () => setState(() => _obscureAcr = !_obscureAcr),
          ),
          const SizedBox(height: 16),
          _section('Docker Hub（可选，查私有仓库 tag）'),
          _field(_dockerUser, 'Docker Hub 用户名'),
          _field(
            _dockerPass,
            'Docker Hub 密码 / PAT',
            obscure: _obscureDocker,
            toggle: () => setState(() => _obscureDocker = !_obscureDocker),
          ),
          const SizedBox(height: 16),
          _section('同步参数（传给 Action inputs）'),
          if (AppLayout.of(context).width < 360) ...[
            _field(_os, 'OS', hint: 'linux'),
            _field(_arch, 'Arch', hint: 'amd64'),
            _field(_shard, '分片数', hint: '3'),
            _field(_jobs, '每片并发', hint: '3'),
          ] else ...[
            Row(children: [
              Expanded(child: _field(_os, 'OS', hint: 'linux')),
              const SizedBox(width: 12),
              Expanded(child: _field(_arch, 'Arch', hint: 'amd64')),
            ]),
            Row(children: [
              Expanded(child: _field(_shard, '分片数', hint: '3')),
              const SizedBox(width: 12),
              Expanded(child: _field(_jobs, '每片并发', hint: '3')),
            ]),
          ],
          const SizedBox(height: 8),
          Text(
            '凭证只保存在本机（SharedPreferences），不会写入仓库。同步本身仍在 GitHub Actions 里用仓库 Secrets（DOCKER_USERNAME / DOCKER_PASSWORD）登录 ACR。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('保存配置'),
          ),
        ],
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    bool obscure = false,
    VoidCallback? toggle,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        obscureText: obscure,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: toggle == null
              ? null
              : IconButton(
                  onPressed: toggle,
                  icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                ),
        ),
      ),
    );
  }
}
