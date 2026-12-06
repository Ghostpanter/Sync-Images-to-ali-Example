import 'package:flutter/foundation.dart';

import '../models/app_config.dart';
import 'config_store.dart';
import 'github_service.dart';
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
      errorMessage = e.toString();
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
    await _store.saveLocalImageList(imageTxtRaw.isEmpty
        ? ImageLine.serialize(images)
        : text);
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
      errorMessage = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> pushImageTxtToGithub() async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final text = imageTxtRaw.trim().isEmpty
          ? ImageLine.serialize(images)
          : imageTxtRaw;
      final msg = await github.syncFull(
        c: config,
        imageTxt: text,
        upload: true,
        alsoDispatch: false,
      );
      statusMessage = msg;
      await refreshRuns();
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> fullSync({bool uploadFirst = true}) async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final text = imageTxtRaw.trim().isEmpty
          ? ImageLine.serialize(images)
          : imageTxtRaw;
      if (uploadFirst) {
        // Match client.sh -i : upload triggers Action via push.
        final msg = await github.syncFull(
          c: config,
          imageTxt: text,
          upload: true,
          alsoDispatch: false,
        );
        statusMessage = msg;
      } else {
        final msg = await github.syncFull(
          c: config,
          imageTxt: text,
          upload: false,
          alsoDispatch: true,
        );
        statusMessage = msg;
      }
      await refreshRuns();
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> syncSelected() async {
    if (selectedIndexes.isEmpty) {
      errorMessage = '请先勾选要同步的镜像';
      notifyListeners();
      return;
    }
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final lines = selectedIndexes.toList()..sort();
      final messages = <String>[];
      for (final i in lines) {
        final line = images[i].toFileLine();
        final msg = await github.syncOne(c: config, imageLine: line);
        messages.add(msg);
      }
      statusMessage = messages.join('\n\n');
      await refreshRuns();
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> syncOneLine(ImageLine line) async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      statusMessage =
          await github.syncOne(c: config, imageLine: line.toFileLine());
      await refreshRuns();
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshRuns() async {
    if (!config.hasGithubAuth) return;
    try {
      recentRuns = await github.listRecentRuns(config);
      notifyListeners();
    } catch (_) {
      // non-fatal
    }
  }

  void clearStatus() {
    statusMessage = null;
    notifyListeners();
  }

  void clearError() {
    errorMessage = null;
    notifyListeners();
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
