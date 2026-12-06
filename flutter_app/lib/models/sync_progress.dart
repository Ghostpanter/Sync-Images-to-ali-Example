/// Live progress of a full / single / multi-image sync (client + Actions).
class SyncProgress {
  const SyncProgress({
    this.active = false,
    this.mode = SyncMode.full,
    this.step = SyncStep.idle,
    this.currentImage,
    this.currentDest,
    this.completed = 0,
    this.total = 0,
    this.okCount = 0,
    this.skippedCount = 0,
    this.failedCount = 0,
    this.jobsDone = 0,
    this.jobsTotal = 0,
    this.runId,
    this.runUrl,
    this.detail,
    this.items = const [],
    this.networkUnstable = false,
  });

  final bool active;
  final SyncMode mode;
  final SyncStep step;
  final String? currentImage;
  final String? currentDest;
  final int completed;
  final int total;
  final int okCount;
  final int skippedCount;
  final int failedCount;
  final int jobsDone;
  final int jobsTotal;
  final int? runId;
  final String? runUrl;
  final String? detail;
  final List<ImageSyncItem> items;
  final bool networkUnstable;

  static const idle = SyncProgress();

  double get percent {
    if (total > 0) {
      return (completed.clamp(0, total) / total).clamp(0.0, 1.0);
    }
    if (jobsTotal > 0) {
      return (jobsDone.clamp(0, jobsTotal) / jobsTotal).clamp(0.0, 1.0);
    }
    switch (step) {
      case SyncStep.uploading:
        return 0.08;
      case SyncStep.dispatching:
        return 0.15;
      case SyncStep.queued:
        return 0.22;
      case SyncStep.running:
        return 0.35;
      case SyncStep.completed:
        return 1.0;
      case SyncStep.failed:
      case SyncStep.idle:
        return 0;
    }
  }

  String get percentLabel => '${(percent * 100).round()}%';

  String get modeLabel {
    switch (mode) {
      case SyncMode.full:
        return '全量同步';
      case SyncMode.single:
        return '单镜像同步';
      case SyncMode.selected:
        return '多选同步';
    }
  }

  String get stepLabel {
    if (networkUnstable) return kUnstableStep;
    switch (step) {
      case SyncStep.idle:
        return '空闲';
      case SyncStep.uploading:
        return '正在上传镜像列表';
      case SyncStep.dispatching:
        return '正在触发同步工作流';
      case SyncStep.queued:
        return '等待工作流排队';
      case SyncStep.running:
        return '正在同步';
      case SyncStep.completed:
        return '同步完成';
      case SyncStep.failed:
        return '同步失败';
    }
  }

  static const kUnstableStep = '当前网络连接不稳定';

  String get countsLabel {
    if (total > 0) {
      return '已处理 $completed / $total（成功 $okCount，跳过 $skippedCount，失败 $failedCount）';
    }
    if (jobsTotal > 0) {
      return '工作流任务 $jobsDone / $jobsTotal';
    }
    return '';
  }

  SyncProgress copyWith({
    bool? active,
    SyncMode? mode,
    SyncStep? step,
    String? currentImage,
    String? currentDest,
    int? completed,
    int? total,
    int? okCount,
    int? skippedCount,
    int? failedCount,
    int? jobsDone,
    int? jobsTotal,
    int? runId,
    String? runUrl,
    String? detail,
    List<ImageSyncItem>? items,
    bool? networkUnstable,
    bool clearCurrent = false,
    bool clearDetail = false,
    bool clearRun = false,
  }) {
    return SyncProgress(
      active: active ?? this.active,
      mode: mode ?? this.mode,
      step: step ?? this.step,
      currentImage: clearCurrent ? null : (currentImage ?? this.currentImage),
      currentDest: clearCurrent ? null : (currentDest ?? this.currentDest),
      completed: completed ?? this.completed,
      total: total ?? this.total,
      okCount: okCount ?? this.okCount,
      skippedCount: skippedCount ?? this.skippedCount,
      failedCount: failedCount ?? this.failedCount,
      jobsDone: jobsDone ?? this.jobsDone,
      jobsTotal: jobsTotal ?? this.jobsTotal,
      runId: clearRun ? null : (runId ?? this.runId),
      runUrl: clearRun ? null : (runUrl ?? this.runUrl),
      detail: clearDetail ? null : (detail ?? this.detail),
      items: items ?? this.items,
      networkUnstable: networkUnstable ?? this.networkUnstable,
    );
  }
}

enum SyncMode { full, single, selected }

enum SyncStep {
  idle,
  uploading,
  dispatching,
  queued,
  running,
  completed,
  failed,
}

class ImageSyncItem {
  const ImageSyncItem({
    required this.source,
    required this.dest,
    required this.status,
    this.detail,
  });

  final String source;
  final String dest;
  final ImageSyncStatus status;
  final String? detail;

  String get tag {
    final d = dest.contains(':') ? dest.split(':').last : '';
    final s = source.contains(':') ? source.split(':').last : '';
    return d.isNotEmpty ? d : s;
  }
}

enum ImageSyncStatus { running, ok, skipped, error }

/// Parse skopeo / scripts/sync-one.sh output from Actions logs.
class SyncLogParser {
  static final _start = RegExp(
    r'^====\s+(.+?)\s+->\s+(.+?)\s+\([^)]*\)\s+====\s*$',
  );
  static final _ok = RegExp(r'^OK\s+\S+\s+->\s+(.+)\s*$');
  static final _skip = RegExp(r'^SKIP\s+');
  static final _error = RegExp(r'^ERROR:\s*(.*)$');
  static final _shard = RegExp(r'shard\s+\d+/\d+\s+images=(\d+)');

  static SyncLogParseResult parse(String logs) {
    final items = <ImageSyncItem>[];
    String? currentSrc;
    String? currentDest;
    var shardImages = 0;

    void finish(ImageSyncStatus status, {String? detail}) {
      final src = currentSrc;
      if (src == null) return;
      final dest = currentDest ?? src;
      final idx = items.lastIndexWhere(
        (e) => e.source == src && e.dest == dest && e.status == ImageSyncStatus.running,
      );
      final item = ImageSyncItem(
        source: src,
        dest: dest,
        status: status,
        detail: detail,
      );
      if (idx >= 0) {
        items[idx] = item;
      } else {
        items.add(item);
      }
    }

    for (final raw in logs.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final shard = _shard.firstMatch(line);
      if (shard != null) {
        shardImages += int.tryParse(shard.group(1) ?? '') ?? 0;
        continue;
      }
      final start = _start.firstMatch(line);
      if (start != null) {
        final src = start.group(1)?.trim() ?? '';
        final dest = start.group(2)?.trim() ?? '';
        currentSrc = src;
        currentDest = dest;
        items.add(
          ImageSyncItem(
            source: src,
            dest: dest,
            status: ImageSyncStatus.running,
          ),
        );
        continue;
      }
      if (_skip.hasMatch(line)) {
        finish(ImageSyncStatus.skipped, detail: line);
        continue;
      }
      final ok = _ok.firstMatch(line);
      if (ok != null) {
        finish(ImageSyncStatus.ok, detail: line);
        continue;
      }
      final err = _error.firstMatch(line);
      if (err != null) {
        finish(ImageSyncStatus.error, detail: err.group(1));
      }
    }

    ImageSyncItem? current;
    for (var i = items.length - 1; i >= 0; i--) {
      if (items[i].status == ImageSyncStatus.running) {
        current = items[i];
        break;
      }
    }
    current ??= items.isEmpty ? null : items.last;

    final ok = items.where((e) => e.status == ImageSyncStatus.ok).length;
    final skipped = items.where((e) => e.status == ImageSyncStatus.skipped).length;
    final failed = items.where((e) => e.status == ImageSyncStatus.error).length;
    final done = ok + skipped + failed;

    return SyncLogParseResult(
      items: items,
      current: current,
      ok: ok,
      skipped: skipped,
      failed: failed,
      completed: done,
      shardImageHint: shardImages,
    );
  }
}

class SyncLogParseResult {
  const SyncLogParseResult({
    required this.items,
    required this.current,
    required this.ok,
    required this.skipped,
    required this.failed,
    required this.completed,
    required this.shardImageHint,
  });

  final List<ImageSyncItem> items;
  final ImageSyncItem? current;
  final int ok;
  final int skipped;
  final int failed;
  final int completed;
  final int shardImageHint;
}
