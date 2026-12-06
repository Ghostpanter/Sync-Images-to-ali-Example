import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/sync_progress.dart';
import '../services/network_errors.dart';
import 'layout.dart';

/// Full progress panel used on the Sync page.
class SyncProgressCard extends StatelessWidget {
  const SyncProgressCard({
    super.key,
    required this.progress,
    this.onDismiss,
  });

  final SyncProgress progress;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    if (!progress.active && progress.step == SyncStep.idle) {
      return const SizedBox.shrink();
    }
    final layout = AppLayout.of(context);
    final scheme = Theme.of(context).colorScheme;
    final unstable = progress.networkUnstable;
    final color = unstable
        ? scheme.error
        : progress.step == SyncStep.failed
            ? scheme.error
            : progress.step == SyncStep.completed
                ? scheme.primary
                : scheme.secondary;

    return Card(
      color: unstable ? scheme.errorContainer : null,
      child: Padding(
        padding: EdgeInsets.all(layout.isCompact ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  unstable
                      ? Icons.wifi_off
                      : progress.step == SyncStep.completed
                          ? Icons.check_circle_outline
                          : progress.step == SyncStep.failed
                              ? Icons.error_outline
                              : Icons.sync,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${progress.modeLabel} · ${progress.stepLabel}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  progress.percentLabel,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                if (onDismiss != null &&
                    (progress.step == SyncStep.completed ||
                        progress.step == SyncStep.failed ||
                        !progress.active))
                  IconButton(
                    tooltip: '关闭',
                    onPressed: onDismiss,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress.step == SyncStep.queued ||
                      progress.step == SyncStep.dispatching ||
                      progress.step == SyncStep.uploading
                  ? null
                  : progress.percent,
              color: color,
            ),
            const SizedBox(height: 10),
            if (unstable)
              Text(
                kNetworkUnstableMessage,
                style: TextStyle(
                  color: scheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (progress.currentImage != null) ...[
              Text(
                '当前镜像：${progress.currentImage}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (progress.currentDest != null)
                Text(
                  '目标：${progress.currentDest}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
            if (progress.countsLabel.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(progress.countsLabel),
              ),
            if (progress.jobsTotal > 0)
              Text(
                '任务：${progress.jobsDone} / ${progress.jobsTotal}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (progress.detail != null &&
                progress.detail != kNetworkUnstableMessage &&
                progress.detail != progress.countsLabel)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  progress.detail!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (progress.items.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...progress.items.take(layout.isCompact ? 6 : 12).map((item) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(_icon(item.status), size: 16, color: _itemColor(scheme, item.status)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item.tag.isEmpty
                              ? item.source
                              : '${item.source}  (${item.tag})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              if (progress.items.length > (layout.isCompact ? 6 : 12))
                Text(
                  '…另有 ${progress.items.length - (layout.isCompact ? 6 : 12)} 项',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
            if (progress.runUrl != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse(progress.runUrl!),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('查看 Action 运行'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  IconData _icon(ImageSyncStatus s) {
    switch (s) {
      case ImageSyncStatus.ok:
        return Icons.check;
      case ImageSyncStatus.skipped:
        return Icons.remove_circle_outline;
      case ImageSyncStatus.error:
        return Icons.close;
      case ImageSyncStatus.running:
        return Icons.more_horiz;
    }
  }

  Color _itemColor(ColorScheme scheme, ImageSyncStatus s) {
    switch (s) {
      case ImageSyncStatus.ok:
        return scheme.primary;
      case ImageSyncStatus.skipped:
        return scheme.outline;
      case ImageSyncStatus.error:
        return scheme.error;
      case ImageSyncStatus.running:
        return scheme.secondary;
    }
  }
}

/// Slim bar for the shell, so progress stays visible on any page.
class SyncProgressBar extends StatelessWidget {
  const SyncProgressBar({
    super.key,
    required this.progress,
    this.onTap,
  });

  final SyncProgress progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (!progress.active && progress.step == SyncStep.idle) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final unstable = progress.networkUnstable;
    final bg = unstable ? scheme.errorContainer : scheme.secondaryContainer;
    final fg = unstable ? scheme.onErrorContainer : scheme.onSecondaryContainer;
    final label = unstable
        ? kNetworkUnstableMessage
        : [
            progress.modeLabel,
            if (progress.currentImage != null) progress.currentImage!,
            if (progress.total > 0) '${progress.completed}/${progress.total}',
            progress.percentLabel,
          ].join('  ·  ');

    return Material(
      color: bg,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: Row(
                children: [
                  Icon(
                    unstable ? Icons.wifi_off : Icons.sync,
                    size: 18,
                    color: fg,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: fg, fontSize: 13),
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 18, color: fg),
                ],
              ),
            ),
            LinearProgressIndicator(
              value: unstable ||
                      progress.step == SyncStep.queued ||
                      progress.step == SyncStep.dispatching ||
                      progress.step == SyncStep.uploading
                  ? null
                  : progress.percent,
              minHeight: 2,
              color: unstable ? scheme.error : scheme.primary,
              backgroundColor: Colors.transparent,
            ),
          ],
        ),
      ),
    );
  }
}
