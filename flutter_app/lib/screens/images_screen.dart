import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_config.dart';
import '../models/sync_progress.dart';
import '../services/app_state.dart';
import '../widgets/layout.dart';
import '../widgets/sync_progress_card.dart';

class ImagesScreen extends StatefulWidget {
  const ImagesScreen({super.key});

  @override
  State<ImagesScreen> createState() => _ImagesScreenState();
}

class _ImagesScreenState extends State<ImagesScreen> {
  final _editor = TextEditingController();
  bool _editing = false;

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  Future<void> _addImage(AppState state) async {
    final source = TextEditingController();
    final dest = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加镜像'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: source,
              decoration: const InputDecoration(
                labelText: '源镜像',
                hintText: 'nginx:latest 或 ghcr.io/org/name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: dest,
              decoration: const InputDecoration(
                labelText: 'ACR 目标名（可选）',
                hintText: '第二列，可含 tag',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('添加')),
        ],
      ),
    );
    if (ok != true || source.text.trim().isEmpty) return;
    final next = [
      ...state.images,
      ImageLine(
        source: source.text.trim(),
        destName: dest.text.trim().isEmpty ? null : dest.text.trim(),
      ),
    ];
    await state.saveLocalList(ImageLine.serialize(next));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final layout = AppLayout.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('镜像列表（${state.images.length}）'),
        actions: [
          IconButton(
            tooltip: '从 GitHub 拉取',
            onPressed: state.loading ? null : () => state.pullImageTxtFromGithub(),
            icon: const Icon(Icons.cloud_download_outlined),
          ),
          IconButton(
            tooltip: '上传到 GitHub（会触发同步）',
            onPressed: state.loading ? null : () => state.pushImageTxtToGithub(),
            icon: const Icon(Icons.cloud_upload_outlined),
          ),
          IconButton(
            tooltip: _editing ? '完成编辑' : '编辑原文',
            onPressed: () async {
              if (_editing) {
                await state.saveLocalList(_editor.text);
                setState(() => _editing = false);
              } else {
                _editor.text = state.imageTxtRaw.isEmpty
                    ? ImageLine.serialize(state.images)
                    : state.imageTxtRaw;
                setState(() => _editing = true);
              }
            },
            icon: Icon(_editing ? Icons.check : Icons.edit_note),
          ),
        ],
      ),
      floatingActionButton: _editing
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _addImage(state),
              icon: const Icon(Icons.add),
              label: const Text('添加'),
            ),
      body: Column(
        children: [
          if (state.errorMessage != null)
            Material(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                dense: true,
                title: Text(state.errorMessage!),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: state.clearError,
                ),
              ),
            ),
          if (state.statusMessage != null)
            Material(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: ListTile(
                dense: true,
                title: Text(state.statusMessage!),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: state.clearStatus,
                ),
              ),
            ),
          if (state.progress.active || state.progress.step != SyncStep.idle)
            Padding(
              padding: layout.pageInsets.copyWith(top: 4, bottom: 4),
              child: SyncProgressCard(
                progress: state.progress,
                onDismiss: state.dismissProgress,
              ),
            ),
          Expanded(
            child: _editing
                ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextField(
                      controller: _editor,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: 'image.txt 格式：一行一个源镜像，可选第二列目标名',
                      ),
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                    ),
                  )
                : state.images.isEmpty
                    ? const Center(
                        child: Text('暂无镜像。可从 GitHub 拉取，或点右下角添加。'),
                      )
                    : ListView.builder(
                        itemCount: state.images.length,
                        itemBuilder: (ctx, i) {
                          final line = state.images[i];
                          final selected = state.selectedIndexes.contains(i);
                          return CheckboxListTile(
                            dense: layout.isCompact,
                            value: selected,
                            onChanged: (_) => state.toggleSelect(i),
                            title: Text(line.source, maxLines: 2, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              '→ ACR ${state.config.acrNamespace}/${line.displayDest}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            secondary: IconButton(
                              tooltip: '仅同步此项',
                              icon: const Icon(Icons.sync),
                              onPressed: state.loading
                                  ? null
                                  : () => state.syncOneLine(line),
                            ),
                          );
                        },
                      ),
          ),
          if (!_editing && state.images.isNotEmpty)
            SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(layout.isCompact ? 8 : 12, 0, layout.isCompact ? 8 : 12, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: state.selectAll,
                          child: const Text('全选'),
                        ),
                        TextButton(
                          onPressed: state.clearSelection,
                          child: const Text('清除'),
                        ),
                      ],
                    ),
                    FilledButton.tonalIcon(
                      onPressed: state.loading || state.selectedIndexes.isEmpty
                          ? null
                          : () => state.syncSelected(),
                      icon: const Icon(Icons.play_arrow),
                      label: Text('同步所选（${state.selectedIndexes.length}）'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
