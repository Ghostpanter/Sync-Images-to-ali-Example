import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../services/network_errors.dart';
import '../widgets/layout.dart';

class AcrScreen extends StatefulWidget {
  const AcrScreen({super.key});

  @override
  State<AcrScreen> createState() => _AcrScreenState();
}

class _AcrScreenState extends State<AcrScreen> {
  final _repo = TextEditingController();
  List<String> _tags = const [];
  bool _loading = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    final images = context.read<AppState>().images;
    if (images.isNotEmpty) {
      _repo.text = images.first.acrRepoName;
    }
  }

  @override
  void dispose() {
    _repo.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
      _tags = const [];
    });
    try {
      final tags =
          await context.read<AppState>().queryAcrTags(_repo.text.trim());
      setState(() {
        _tags = tags;
        _info = '已加载 ${tags.length} 个 tag';
      });
    } catch (e) {
      setState(() => _error = userFacingError(e));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _delete(String tag) async {
    final state = context.read<AppState>();
    final repo = _repo.text.trim();
    final full =
        '${state.config.acrRegistry}/${state.config.acrNamespace}/$repo:$tag';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除 ACR 镜像？'),
        content: Text(
          '将从阿里云仓库删除：\n\n$full\n\n此操作不可撤销。请确认 tag / digest 无误。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await state.deleteAcrTag(repo, tag);
      setState(() => _info = '已删除 $full');
      await _load();
    } catch (e) {
      setState(() {
        _error = userFacingError(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final suggestions = state.images.map((e) => e.acrRepoName).toSet().toList()
      ..sort();

    return Scaffold(
      appBar: AppBar(title: const Text('阿里云镜像')),
      body: Column(
        children: [
          Padding(
            padding: AppLayout.of(context).pageInsets,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${state.config.acrRegistry}/${state.config.acrNamespace}/…',
                  style: Theme.of(context).textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                AppLayout.of(context).width < 360
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _repo,
                            decoration: const InputDecoration(
                              labelText: 'ACR 仓库名（不含 namespace）',
                              hintText: 'nginx',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onSubmitted: (_) => _load(),
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: _loading ? null : _load,
                            child: const Text('列出 Tag'),
                          ),
                        ],
                      )
                    : Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _repo,
                        decoration: const InputDecoration(
                          labelText: 'ACR 仓库名（不含 namespace）',
                          hintText: 'nginx',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _load(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _loading ? null : _load,
                      child: const Text('列出 Tag'),
                    ),
                  ],
                ),
                if (suggestions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: suggestions.take(AppLayout.of(context).chipWrapLimit).map((name) {
                      return ActionChip(
                        label: Text(name),
                        onPressed: () {
                          _repo.text = name;
                          _load();
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          if (_info != null)
            ListTile(
              dense: true,
              title: Text(_info!),
              leading: const Icon(Icons.info_outline),
            ),
          if (_error != null)
            ListTile(
              dense: true,
              title: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              leading: Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
            ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: ListView.builder(
              itemCount: _tags.length,
              itemBuilder: (_, i) {
                final tag = _tags[i];
                return ListTile(
                  title: Text(tag),
                  trailing: IconButton(
                    tooltip: '删除此 tag',
                    icon: Icon(Icons.delete_outline,
                        color: Theme.of(context).colorScheme.error),
                    onPressed: _loading ? null : () => _delete(tag),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
