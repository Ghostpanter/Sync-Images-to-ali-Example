import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/app_config.dart';
import '../models/sync_progress.dart';
import 'network_errors.dart';

class GithubException implements Exception {
  GithubException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Mirrors scripts/client.sh: update image.txt and/or dispatch the sync workflow.
class GithubService {
  GithubService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _api = 'https://api.github.com';
  static const _timeout = Duration(seconds: 25);

  Future<http.Response> _send(
    Future<http.Response> Function() request, {
    Duration? timeout,
    bool treatGatewayAsUnstable = true,
  }) async {
    final res = await withNetworkGuard(request, timeout: timeout ?? _timeout);
    if (treatGatewayAsUnstable && isUnstableHttpStatus(res.statusCode)) {
      throw const NetworkUnstableException();
    }
    return res;
  }

  Future<http.Response> _get(Uri uri, Map<String, String> headers, {Duration? timeout}) {
    return _send(() => _client.get(uri, headers: headers), timeout: timeout);
  }

  Future<http.Response> _put(Uri uri, Map<String, String> headers, String body) {
    return _send(() => _client.put(uri, headers: headers, body: body));
  }

  Future<http.Response> _post(Uri uri, Map<String, String> headers, String body) {
    return _send(() => _client.post(uri, headers: headers, body: body));
  }

  Map<String, String> _headers(AppConfig c, {bool json = true}) {
    if (!c.hasGithubAuth) {
      throw GithubException('请先在「仓库配置」中填写 GitHub Token（需 repo + workflow 权限）');
    }
    return {
      'Authorization': 'Bearer ${c.githubToken.trim()}',
      'Accept': 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': 'sync-images-ali-flutter',
      if (json) 'Content-Type': 'application/json',
    };
  }

  Future<String> fetchImageTxt(AppConfig c) async {
    final uri = Uri.parse(
      '$_api/repos/${c.githubFullRepo}/contents/image.txt?ref=${Uri.encodeComponent(c.githubBranch)}',
    );
    final res = await _get(uri, _headers(c));
    if (res.statusCode == 404) {
      throw GithubException('仓库中找不到 image.txt', statusCode: 404);
    }
    if (res.statusCode != 200) {
      throw GithubException(
        '读取 image.txt 失败: HTTP ${res.statusCode} ${res.body}',
        statusCode: res.statusCode,
      );
    }
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final content = (map['content'] as String?)?.replaceAll('\n', '') ?? '';
    final encoding = map['encoding'] as String? ?? 'base64';
    if (encoding != 'base64') {
      throw GithubException('不支持的 encoding: $encoding');
    }
    return utf8.decode(base64.decode(content));
  }

  Future<String?> _imageTxtSha(AppConfig c) async {
    final uri = Uri.parse(
      '$_api/repos/${c.githubFullRepo}/contents/image.txt?ref=${Uri.encodeComponent(c.githubBranch)}',
    );
    final res = await _get(uri, _headers(c));
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) {
      throw GithubException(
        '读取 image.txt sha 失败: HTTP ${res.statusCode}',
        statusCode: res.statusCode,
      );
    }
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    return map['sha'] as String?;
  }

  /// Upload list → push already triggers Action (same as client.sh -i).
  Future<void> uploadImageTxt(AppConfig c, String text, {String message = 'client: update image.txt'}) async {
    final sha = await _imageTxtSha(c);
    final body = <String, dynamic>{
      'message': message,
      'content': base64.encode(utf8.encode(text)),
      'branch': c.githubBranch,
      'sha': ?sha,
    };
    final uri = Uri.parse('$_api/repos/${c.githubFullRepo}/contents/image.txt');
    final res = await _put(uri, _headers(c), jsonEncode(body));
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw GithubException(
        '上传 image.txt 失败: HTTP ${res.statusCode} ${res.body}',
        statusCode: res.statusCode,
      );
    }
  }

  /// Full sync without rewriting the list (client.sh --no-upload).
  Future<void> dispatchFullSync(AppConfig c) async {
    await _dispatchWorkflow(c, inputs: {
      'shard_count': c.shardCount,
      'jobs_per_shard': c.jobsPerShard,
    });
  }

  /// Single-image sync via workflow_dispatch input `image_line`
  /// (requires updated learn-github-actions.yml).
  Future<void> dispatchSingleSync(AppConfig c, String imageLine) async {
    final line = imageLine.trim();
    if (line.isEmpty) {
      throw GithubException('镜像行为空');
    }
    await _dispatchWorkflow(c, inputs: {
      'shard_count': '1',
      'jobs_per_shard': '1',
      'image_line': line,
    });
  }

  Future<void> _dispatchWorkflow(AppConfig c, {required Map<String, String> inputs}) async {
    final uri = Uri.parse(
      '$_api/repos/${c.githubFullRepo}/actions/workflows/${c.githubWorkflow}/dispatches',
    );
    final res = await _post(
      uri,
      _headers(c),
      jsonEncode({
        'ref': c.githubBranch,
        'inputs': inputs,
      }),
    );
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw GithubException(
        '触发工作流失败: HTTP ${res.statusCode} ${res.body}',
        statusCode: res.statusCode,
      );
    }
  }

  /// Upload then rely on push trigger; optionally also force dispatch.
  Future<String> syncFull({
    required AppConfig c,
    required String imageTxt,
    bool upload = true,
    bool alsoDispatch = false,
  }) async {
    if (upload) {
      await uploadImageTxt(c, imageTxt);
      if (!alsoDispatch) {
        return '已上传 image.txt，push 会自动触发 Action\n${c.actionsUrl}';
      }
    }
    await dispatchFullSync(c);
    return '已触发全量同步工作流\n${c.actionsUrl}';
  }

  Future<String> syncOne({
    required AppConfig c,
    required String imageLine,
  }) async {
    await dispatchSingleSync(c, imageLine);
    return '已触发单镜像同步：$imageLine\n${c.actionsUrl}';
  }

  Future<List<WorkflowRunSummary>> listRecentRuns(AppConfig c, {int perPage = 8}) async {
    final uri = Uri.parse(
      '$_api/repos/${c.githubFullRepo}/actions/workflows/${c.githubWorkflow}/runs?per_page=$perPage&branch=${Uri.encodeComponent(c.githubBranch)}',
    );
    final res = await _get(uri, _headers(c));
    if (res.statusCode != 200) {
      throw GithubException(
        '获取运行记录失败: HTTP ${res.statusCode}',
        statusCode: res.statusCode,
      );
    }
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final runs = (map['workflow_runs'] as List<dynamic>? ?? const []);
    return runs.map((e) {
      final m = e as Map<String, dynamic>;
      return WorkflowRunSummary(
        id: m['id'] as int,
        status: m['status'] as String? ?? '',
        conclusion: m['conclusion'] as String?,
        htmlUrl: m['html_url'] as String? ?? c.actionsUrl,
        createdAt: m['created_at'] as String? ?? '',
        displayTitle: m['display_title'] as String? ?? m['name'] as String? ?? '',
      );
    }).toList();
  }

  WorkflowRunSummary? pickRunStartedAfter(
    List<WorkflowRunSummary> runs,
    DateTime started, {
    Duration slack = const Duration(seconds: 30),
  }) {
    final cutoff = started.subtract(slack);
    final fresh = runs.where((r) {
      final t = DateTime.tryParse(r.createdAt);
      if (t == null) return false;
      return t.toUtc().isAfter(cutoff.toUtc()) || t.toUtc().isAtSameMomentAs(cutoff.toUtc());
    }).toList();
    if (fresh.isEmpty) return null;
    fresh.sort((a, b) => b.id.compareTo(a.id));
    return fresh.first;
  }

  Future<WorkflowRunSummary> getRun(AppConfig c, int runId) async {
    final uri = Uri.parse('$_api/repos/${c.githubFullRepo}/actions/runs/$runId');
    final res = await _get(uri, _headers(c));
    if (res.statusCode != 200) {
      throw GithubException(
        '获取运行详情失败: HTTP ${res.statusCode}',
        statusCode: res.statusCode,
      );
    }
    final m = jsonDecode(res.body) as Map<String, dynamic>;
    return WorkflowRunSummary(
      id: m['id'] as int,
      status: m['status'] as String? ?? '',
      conclusion: m['conclusion'] as String?,
      htmlUrl: m['html_url'] as String? ?? c.actionsUrl,
      createdAt: m['created_at'] as String? ?? '',
      displayTitle: m['display_title'] as String? ?? m['name'] as String? ?? '',
    );
  }

  Future<List<WorkflowJob>> listJobs(AppConfig c, int runId) async {
    final uri = Uri.parse(
      '$_api/repos/${c.githubFullRepo}/actions/runs/$runId/jobs?per_page=50',
    );
    final res = await _get(uri, _headers(c));
    if (res.statusCode != 200) {
      throw GithubException(
        '获取任务列表失败: HTTP ${res.statusCode}',
        statusCode: res.statusCode,
      );
    }
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final jobs = (map['jobs'] as List<dynamic>? ?? const []);
    return jobs.map((e) {
      final m = e as Map<String, dynamic>;
      return WorkflowJob(
        id: m['id'] as int,
        name: m['name'] as String? ?? '',
        status: m['status'] as String? ?? '',
        conclusion: m['conclusion'] as String?,
        htmlUrl: m['html_url'] as String? ?? '',
      );
    }).toList();
  }

  /// Job logs (may be empty while the job is still starting).
  Future<String?> fetchJobLogs(AppConfig c, int jobId) async {
    final uri = Uri.parse(
      '$_api/repos/${c.githubFullRepo}/actions/jobs/$jobId/logs',
    );
    try {
      final res = await _send(
        () => _client.get(uri, headers: _headers(c, json: false)),
        timeout: const Duration(seconds: 40),
        treatGatewayAsUnstable: false,
      );
      if (res.statusCode == 404 || res.statusCode == 403) return null;
      if (isUnstableHttpStatus(res.statusCode)) {
        throw const NetworkUnstableException();
      }
      if (res.statusCode != 200) return null;
      return res.body;
    } on NetworkUnstableException {
      rethrow;
    } catch (e) {
      if (isUnstableNetwork(e)) throw const NetworkUnstableException();
      return null;
    }
  }

  Future<SyncLogParseResult?> collectRunLogs(AppConfig c, List<WorkflowJob> jobs) async {
    final buf = StringBuffer();
    var any = false;
    for (final job in jobs) {
      final logs = await fetchJobLogs(c, job.id);
      if (logs == null || logs.trim().isEmpty) continue;
      any = true;
      buf.writeln(logs);
    }
    if (!any) return null;
    return SyncLogParser.parse(buf.toString());
  }
}

class WorkflowJob {
  WorkflowJob({
    required this.id,
    required this.name,
    required this.status,
    required this.conclusion,
    required this.htmlUrl,
  });

  final int id;
  final String name;
  final String status;
  final String? conclusion;
  final String htmlUrl;

  bool get isCompleted => status == 'completed';
  bool get isRunning => status == 'in_progress' || status == 'queued' || status == 'waiting' || status == 'pending' || status == 'requested';

  String get label {
    if (status == 'completed') return conclusion ?? status;
    return status;
  }
}

class WorkflowRunSummary {
  WorkflowRunSummary({
    required this.id,
    required this.status,
    required this.conclusion,
    required this.htmlUrl,
    required this.createdAt,
    required this.displayTitle,
  });

  final int id;
  final String status;
  final String? conclusion;
  final String htmlUrl;
  final String createdAt;
  final String displayTitle;

  String get label {
    if (status == 'completed') {
      return conclusion ?? status;
    }
    return status;
  }

  bool get isCompleted => status == 'completed';

  bool get isSuccess => isCompleted && conclusion == 'success';

  bool get isFailure =>
      isCompleted && conclusion != null && conclusion != 'success' && conclusion != 'cancelled';
}
