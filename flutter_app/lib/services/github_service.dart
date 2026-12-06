import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/app_config.dart';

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
    final res = await _client.get(uri, headers: _headers(c));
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
    final res = await _client.get(uri, headers: _headers(c));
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
    final res = await _client.put(
      uri,
      headers: _headers(c),
      body: jsonEncode(body),
    );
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
    final res = await _client.post(
      uri,
      headers: _headers(c),
      body: jsonEncode({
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
    final res = await _client.get(uri, headers: _headers(c));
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
}
