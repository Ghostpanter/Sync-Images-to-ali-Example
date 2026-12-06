import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/sync_progress.dart';
import '../services/app_state.dart';
import '../widgets/layout.dart';
import '../widgets/sync_progress_card.dart';

class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final layout = AppLayout.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('同步'),
        actions: [
          IconButton(
            tooltip: '刷新运行记录',
            onPressed: state.loading ? null : () => state.refreshRuns(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: layout.pageInsets,
        children: [
          if (state.progress.active || state.progress.step != SyncStep.idle) ...[
            SyncProgressCard(
              progress: state.progress,
              onDismiss: state.dismissProgress,
            ),
            const SizedBox(height: 12),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('全量同步', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text(
                    '与 scripts/client.sh -i 一致：把本地镜像列表上传为仓库 image.txt，'
                    'push 后自动跑 GitHub Actions（skopeo → ACR）。',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: state.loading
                            ? null
                            : () => state.fullSync(uploadFirst: true),
                        icon: const Icon(Icons.cloud_sync),
                        label: const Text('上传列表并全量同步'),
                      ),
                      OutlinedButton.icon(
                        onPressed: state.loading
                            ? null
                            : () => state.fullSync(uploadFirst: false),
                        icon: const Icon(Icons.play_circle_outline),
                        label: const Text('仅触发 Action（不改列表）'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('单镜像 / 多选同步', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    '在「镜像列表」勾选后点「同步所选」，或点单项旁的同步按钮。'
                    '将通过 workflow_dispatch 的 image_line 输入触发（需仓库已更新 workflow）。'
                    '\n当前已选 ${state.selectedIndexes.length} 项。',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: state.loading || state.selectedIndexes.isEmpty
                        ? null
                        : () => state.syncSelected(),
                    icon: const Icon(Icons.done_all),
                    label: const Text('同步所选'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (state.statusMessage != null) ...[
            Text('最近操作', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            SelectableText(state.statusMessage!),
            const SizedBox(height: 12),
          ],
          if (state.errorMessage != null) ...[
            Text('错误', style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                )),
            const SizedBox(height: 8),
            SelectableText(
              state.errorMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('打开 Actions 页面'),
            subtitle: Text(state.config.actionsUrl),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => launchUrl(
              Uri.parse(state.config.actionsUrl),
              mode: LaunchMode.externalApplication,
            ),
          ),
          const Divider(),
          Text('最近运行', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (state.recentRuns.isEmpty)
            const Text('暂无记录。配置 Token 后点右上角刷新。')
          else
            ...state.recentRuns.map((r) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_iconFor(r.label)),
                  title: Text(r.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${r.label} · ${r.createdAt}'),
                  onTap: () => launchUrl(
                    Uri.parse(r.htmlUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                )),
          if (state.loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  IconData _iconFor(String label) {
    switch (label) {
      case 'success':
        return Icons.check_circle_outline;
      case 'failure':
      case 'timed_out':
        return Icons.error_outline;
      case 'cancelled':
        return Icons.cancel_outlined;
      case 'in_progress':
      case 'queued':
      case 'pending':
      case 'requested':
      case 'waiting':
        return Icons.timelapse;
      default:
        return Icons.circle_outlined;
    }
  }
}
