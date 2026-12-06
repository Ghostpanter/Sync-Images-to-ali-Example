import 'package:flutter/foundation.dart';

import '../models/app_config.dart';
import '../models/sync_progress.dart';
import 'config_store.dart';
import 'github_service.dart';
import 'network_errors.dart';
import 'registry_service.dart';

class AppState extends ChangeNotifier {
  AppState({
    ConfigStore? store,
    GithubService? github,
    RegistryService? registry,
  })  : _store = store ?? ConfigStore(),
        github = github ?? GithubService(),
        registry = registry ?? RegistryService();

  final ConfigStore _store;
  final GithubService github;
  final RegistryService registry;

  AppConfig config = const AppConfig();
  List<ImageLine> images = const [];
  String imageTxtRaw = '';
  bool loading = true;
  String? statusMessage;
  String? errorMessage;
  List<WorkflowRunSummary> recentRuns = const [];
  final Set<int> selectedIndexes = {};
  SyncProgress progress = SyncProgress.idle;

  int _pollGen = 0;

  Future<void> init() async {
    loading = true;
    notifyListeners();
    try {
      config = await _store.load();
      final local = await _store.loadLocalImageList();
      if (local != null && local.trim().isNotEmpty) {
        _setList(local);
      }
      errorMessage = null;
    } catch (e) {
      errorMessage = userFacingError(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _setList(String text) {
    imageTxtRaw = text;
    images = ImageLine.parseList(text);
    selectedIndexes.clear();
  }

  Future<void> saveConfig(AppConfig next) async {
    config = next;
    await _store.save(next);
    statusMessage = '配置已保存';
    errorMessage = null;
    notifyListeners();
  }

  Future<void> saveLocalList(String text) async {
    _setList(text);
    await _store.saveLocalImageList(
      imageTxtRaw.isEmpty ? ImageLine.serialize(images) : text,
    );
    statusMessage = '本地镜像列表已保存（${images.length} 项）';
    notifyListeners();
  }

  void setImages(List<ImageLine> next) {
    images = List.unmodifiable(next);
    imageTxtRaw = ImageLine.serialize(next);
    selectedIndexes.clear();
    notifyListeners();
  }

  void toggleSelect(int index) {
    if (selectedIndexes.contains(index)) {
      selectedIndexes.remove(index);
    } else {
      selectedIndexes.add(index);
    }
    notifyListeners();
  }

  void selectAll() {
    selectedIndexes
      ..clear()
      ..addAll(List.generate(images.length, (i) => i));
    notifyListeners();
  }

  void clearSelection() {
    selectedIndexes.clear();
    notifyListeners();
  }

  void clearStatus() {
    statusMessage = null;
    notifyListeners();
  }

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }

  void dismissProgress() {
    _pollGen++;
    progress = progress.copyWith(active: false, step: SyncStep.idle);
    notifyListeners();
  }

  void _fail(Object e, {int? gen}) {
    if (gen != null && gen != _pollGen) return;
    final msg = userFacingError(e);
    errorMessage = msg;
    final unstable = isUnstableNetwork(e) || msg == kNetworkUnstableMessage;
    if (progress.active) {
      progress = progress.copyWith(
        step: SyncStep.failed,
        networkUnstable: unstable,
        detail: msg,
        active: true,
      );
    }
  }

  Future<void> pullImageTxtFromGithub() async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final text = await github.fetchImageTxt(config);
      _setList(text);
      await _store.saveLocalImageList(text);
      statusMessage = '已从 GitHub 拉取 image.txt（${images.length} 项）';
    } catch (e) {
      errorMessage = userFacingError(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> pushImageTxtToGithub() async {
    await fullSync(uploadFirst: true);
  }

  Future<void> fullSync({bool uploadFirst = true}) async {
    final gen = ++_pollGen;
    final started = DateTime.now();
    loading = true;
    errorMessage = null;
    statusMessage = null;
    progress = SyncProgress(
      active: true,
      mode: SyncMode.full,
      step: uploadFirst ? SyncStep.uploading : SyncStep.dispatching,
      total: images.length,
    );
    notifyListeners();
    try {
      final text =
          imageTxtRaw.trim().isEmpty ? ImageLine.serialize(images) : imageTxtRaw;
      if (uploadFirst) {
        await github.uploadImageTxt(config, text);
        if (gen != _pollGen) return;
        progress = progress.copyWith(
          step: SyncStep.queued,
          detail: '列表已上传，正在等待 Action 启动…',
        );
        notifyListeners();
      } else {
        await github.dispatchFullSync(config);
        if (gen != _pollGen) return;
        progress = progress.copyWith(
          step: SyncStep.queued,
          detail: '已触发工作流，正在等待排队…',
        );
        notifyListeners();
      }
      await _watchRun(gen: gen, started: started, expectedTotal: images.length);
    } catch (e) {
      _fail(e, gen: gen);
    } finally {
      if (gen == _pollGen) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> syncSelected() async {
    if (selectedIndexes.isEmpty) {
      errorMessage = '请先勾选要同步的镜像';
      notifyListeners();
      return;
    }
    final lines = (selectedIndexes.toList()..sort()).map((i) => images[i]).toList();
    if (lines.length == 1) {
      await syncOneLine(lines.first);
      return;
    }
    final gen = ++_pollGen;
    loading = true;
    errorMessage = null;
    statusMessage = null;
    progress = SyncProgress(
      active: true,
      mode: SyncMode.selected,
      step: SyncStep.dispatching,
      total: lines.length,
    );
    notifyListeners();
    var ok = 0;
    var skipped = 0;
    var failed = 0;
    final items = <ImageSyncItem>[];
    try {
      for (var i = 0; i < lines.length; i++) {
        if (gen != _pollGen) return;
        final line = lines[i];
        progress = progress.copyWith(
          step: SyncStep.dispatching,
          currentImage: line.source,
          currentDest: '${config.acrNamespace}/${line.displayDest}',
          completed: i,
          okCount: ok,
          skippedCount: skipped,
          failedCount: failed,
          items: items,
          detail: '正在触发第 ${i + 1} / ${lines.length} 项',
          networkUnstable: false,
        );
        notifyListeners();
        final started = DateTime.now();
        await github.dispatchSingleSync(config, line.toFileLine());
        if (gen != _pollGen) return;
        progress = progress.copyWith(step: SyncStep.queued);
        notifyListeners();
        final result = await _watchRun(
          gen: gen,
          started: started,
          expectedTotal: lines.length,
          baseCompleted: i,
          accumulateItems: items,
        );
        if (gen != _pollGen) return;
        if (result == null) {
          failed++;
          items.add(
            ImageSyncItem(
              source: line.source,
              dest: line.displayDest,
              status: ImageSyncStatus.error,
              detail: '未看到 Action 运行',
            ),
          );
        } else {
          ok += result.ok;
          skipped += result.skipped;
          failed += result.failed;
          if (result.completed == 0 && result.items.isEmpty) {
            // No log lines; count by workflow conclusion stored in progress.step
            if (progress.step == SyncStep.completed) {
              ok++;
              items.add(
                ImageSyncItem(
                  source: line.source,
                  dest: line.displayDest,
                  status: ImageSyncStatus.ok,
                ),
              );
            } else if (progress.step == SyncStep.failed) {
              failed++;
              items.add(
                ImageSyncItem(
                  source: line.source,
                  dest: line.displayDest,
                  status: ImageSyncStatus.error,
                ),
              );
            }
          }
        }
        progress = progress.copyWith(
          completed: i + 1,
          okCount: ok,
          skippedCount: skipped,
          failedCount: failed,
          items: items,
        );
        notifyListeners();
      }
      if (gen != _pollGen) return;
      final step = failed > 0 ? SyncStep.failed : SyncStep.completed;
      progress = progress.copyWith(
        step: step,
        completed: lines.length,
        currentImage: null,
        detail: step == SyncStep.completed ? '所选镜像已全部处理' : '部分镜像同步失败',
        clearCurrent: true,
      );
      statusMessage = progress.detail;
      if (step == SyncStep.failed) {
        errorMessage = progress.detail;
      }
    } catch (e) {
      _fail(e, gen: gen);
    } finally {
      if (gen == _pollGen) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> syncOneLine(ImageLine line) async {
    final gen = ++_pollGen;
    final started = DateTime.now();
    loading = true;
    errorMessage = null;
    statusMessage = null;
    progress = SyncProgress(
      active: true,
      mode: SyncMode.single,
      step: SyncStep.dispatching,
      total: 1,
      currentImage: line.source,
      currentDest: '${config.acrNamespace}/${line.displayDest}',
      detail: '正在触发：${line.toFileLine()}',
    );
    notifyListeners();
    try {
      await github.dispatchSingleSync(config, line.toFileLine());
      if (gen != _pollGen) return;
      progress = progress.copyWith(
        step: SyncStep.queued,
        detail: '已触发，正在等待工作流排队…',
      );
      notifyListeners();
      await _watchRun(gen: gen, started: started, expectedTotal: 1);
    } catch (e) {
      _fail(e, gen: gen);
    } finally {
      if (gen == _pollGen) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Poll the Actions run until it finishes. Returns parsed log stats if any.
  Future<SyncLogParseResult?> _watchRun({
    required int gen,
    required DateTime started,
    required int expectedTotal,
    int baseCompleted = 0,
    List<ImageSyncItem>? accumulateItems,
  }) async {
    WorkflowRunSummary? run;
    var unstableStreak = 0;

    for (var i = 0; i < 30 && gen == _pollGen; i++) {
      try {
        final runs = await github.listRecentRuns(config, perPage: 15);
        recentRuns = runs;
        run = github.pickRunStartedAfter(runs, started);
        if (run != null) break;
        progress = progress.copyWith(
          step: SyncStep.queued,
          networkUnstable: false,
          detail: '等待新的 Action 运行…',
          runUrl: config.actionsUrl,
        );
        notifyListeners();
        unstableStreak = 0;
      } catch (e) {
        if (isUnstableNetwork(e)) {
          unstableStreak++;
          progress = progress.copyWith(
            networkUnstable: true,
            detail: kNetworkUnstableMessage,
          );
          notifyListeners();
          if (unstableStreak >= 5) {
            errorMessage = kNetworkUnstableMessage;
            progress = progress.copyWith(
              step: SyncStep.failed,
              networkUnstable: true,
              detail: kNetworkUnstableMessage,
            );
            notifyListeners();
            return null;
          }
        }
      }
      await Future<void>.delayed(const Duration(seconds: 3));
    }

    if (gen != _pollGen) return null;
    if (run == null) {
      progress = progress.copyWith(
        step: SyncStep.queued,
        detail: '已触发，但尚未看到新的 Action 运行。请到 Actions 页面查看，或确认已应用单镜像 workflow。',
        runUrl: config.actionsUrl,
      );
      statusMessage = progress.detail;
      notifyListeners();
      return null;
    }

    progress = progress.copyWith(
      runId: run.id,
      runUrl: run.htmlUrl,
      step: SyncStep.queued,
      networkUnstable: false,
    );
    notifyListeners();

    SyncLogParseResult? lastParsed;
    while (gen == _pollGen) {
      try {
        final latest = await github.getRun(config, run.id);
        final jobs = await github.listJobs(config, latest.id);
        final jobsDone = jobs.where((j) => j.isCompleted).length;
        lastParsed = await github.collectRunLogs(config, jobs);

        SyncStep step;
        if (latest.isCompleted) {
          step = latest.isSuccess ? SyncStep.completed : SyncStep.failed;
        } else if (jobs.any((j) => j.status == 'in_progress')) {
          step = SyncStep.running;
        } else {
          step = SyncStep.queued;
        }

        final parsedDone = lastParsed?.completed ?? 0;
        final completed = (baseCompleted + parsedDone).clamp(0, expectedTotal);
        final items = lastParsed?.items ?? accumulateItems ?? progress.items;
        final current = lastParsed?.current;

        String? detail;
        if (latest.isCompleted) {
          detail = latest.isSuccess ? '同步完成' : '同步失败（${latest.label}）';
        } else if (current != null) {
          detail = '当前：${current.source}';
        }

        progress = progress.copyWith(
          step: step,
          networkUnstable: false,
          currentImage: current?.source ?? progress.currentImage,
          currentDest: current?.dest ?? progress.currentDest,
          completed: expectedTotal > 0 ? completed : parsedDone,
          total: expectedTotal,
          okCount: (lastParsed?.ok ?? 0),
          skippedCount: lastParsed?.skipped ?? 0,
          failedCount: lastParsed?.failed ?? 0,
          jobsDone: jobsDone,
          jobsTotal: jobs.length,
          items: items,
          runId: latest.id,
          runUrl: latest.htmlUrl,
          detail: detail,
        );
        recentRuns = [
          latest,
          ...recentRuns.where((r) => r.id != latest.id),
        ];
        notifyListeners();

        if (latest.isCompleted) {
          statusMessage = detail;
          if (step == SyncStep.failed) {
            errorMessage = detail;
          }
          return lastParsed;
        }
        unstableStreak = 0;
      } catch (e) {
        if (isUnstableNetwork(e)) {
          unstableStreak++;
          progress = progress.copyWith(
            networkUnstable: true,
            detail: kNetworkUnstableMessage,
          );
          notifyListeners();
          if (unstableStreak >= 8) {
            errorMessage = kNetworkUnstableMessage;
            progress = progress.copyWith(
              networkUnstable: true,
              detail: '当前网络连接不稳定。同步可能仍在服务器上继续，请稍后刷新。',
            );
            notifyListeners();
            return lastParsed;
          }
        }
      }
      await Future<void>.delayed(const Duration(seconds: 4));
    }
    return lastParsed;
  }

  Future<void> refreshRuns() async {
    if (!config.hasGithubAuth) return;
    try {
      recentRuns = await github.listRecentRuns(config);
      errorMessage = null;
      notifyListeners();
    } catch (e) {
      errorMessage = userFacingError(e);
      notifyListeners();
    }
  }

  Future<List<String>> queryTags(String image) {
    return registry.listTags(config: config, image: image);
  }

  Future<List<String>> queryAcrTags(String repoName) {
    return registry.listAcrTags(config: config, repoName: repoName);
  }

  Future<void> deleteAcrTag(String repoName, String tag) {
    return registry.deleteAcrTag(
      config: config,
      repoName: repoName,
      tagOrDigest: tag,
    );
  }
}
