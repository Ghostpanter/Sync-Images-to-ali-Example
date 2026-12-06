import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/app_config.dart';
import 'network_errors.dart';

class RegistryException implements Exception {
  RegistryException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Docker Registry HTTP API v2 helpers for Docker Hub + Aliyun ACR.
class RegistryService {
  RegistryService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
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

  Future<http.Response> _httpGet(Uri uri, {Map<String, String>? headers}) {
    return _client.get(uri, headers: headers);
  }

  Future<http.Response> _httpPost(Uri uri, {Map<String, String>? headers, Object? body}) {
    return _client.post(uri, headers: headers, body: body);
  }

  Future<http.Response> _httpDelete(Uri uri, {Map<String, String>? headers}) {
    return _client.delete(uri, headers: headers);
  }

  /// Parse user input like `nginx`, `library/nginx`, `nginx:latest`,
  /// `ghcr.io/org/name`, `registry.cn-hangzhou.aliyuncs.com/ns/name:tag`.
  ParsedImageRef parseRef(String input, {String defaultRegistry = 'docker.io'}) {
    var raw = input.trim();
    if (raw.isEmpty) {
      throw RegistryException('镜像名为空');
    }
    String? tag;
    // Split tag only on last path segment.
    final lastSlash = raw.lastIndexOf('/');
    final lastColon = raw.lastIndexOf(':');
    if (lastColon > lastSlash) {
      tag = raw.substring(lastColon + 1);
      raw = raw.substring(0, lastColon);
    }

    String registry;
    String repository;
    if (raw.contains('.') || raw.startsWith('localhost') || raw.contains(':')) {
      final slash = raw.indexOf('/');
      if (slash < 0) {
        throw RegistryException('缺少仓库路径: $input');
      }
      registry = raw.substring(0, slash);
      repository = raw.substring(slash + 1);
    } else {
      registry = defaultRegistry;
      repository = raw.contains('/') ? raw : 'library/$raw';
    }
    return ParsedImageRef(
      registry: registry,
      repository: repository,
      tag: tag,
    );
  }

  Future<List<String>> listTags({
    required AppConfig config,
    required String image,
  }) async {
    final ref = parseRef(image);
    if (_isDockerHub(ref.registry)) {
      return _listDockerHubTags(ref, config);
    }
    return _listRegistryV2Tags(ref, config);
  }

  Future<List<String>> listAcrTags({
    required AppConfig config,
    required String repoName,
  }) async {
    final name = repoName.trim();
    if (name.isEmpty) throw RegistryException('ACR 仓库名为空');
    final ref = ParsedImageRef(
      registry: config.acrRegistry,
      repository: '${config.acrNamespace}/$name',
    );
    return _listRegistryV2Tags(ref, config, forceAcr: true);
  }

  /// Delete a tag (or digest) from Aliyun ACR. Destructive.
  Future<void> deleteAcrTag({
    required AppConfig config,
    required String repoName,
    required String tagOrDigest,
  }) async {
    if (!config.hasAcrAuth) {
      throw RegistryException('请先在「仓库配置」填写阿里云 ACR 用户名和密码');
    }
    final repository = '${config.acrNamespace}/${repoName.trim()}';
    final ref = ParsedImageRef(
      registry: config.acrRegistry,
      repository: repository,
    );
    final token = await _registryToken(
      registry: ref.registry,
      repository: ref.repository,
      config: config,
      forceAcr: true,
      actions: const ['pull', 'delete', '*'],
    );
    if (token == null || token.isEmpty) {
      throw RegistryException('无法获取 ACR 删除权限 token');
    }

    var reference = tagOrDigest.trim();
    if (!reference.startsWith('sha256:')) {
      final digest = await _manifestDigest(
        registry: ref.registry,
        repository: ref.repository,
        reference: reference,
        token: token,
      );
      if (digest == null || digest.isEmpty) {
        throw RegistryException('找不到 tag 对应的 digest: $reference');
      }
      reference = digest;
    }

    final uri = Uri.https(ref.registry, '/v2/${ref.repository}/manifests/$reference');
    final res = await _send(() => _httpDelete(uri, headers: {
      'Authorization': 'Bearer $token',
      'Accept': 'application/vnd.docker.distribution.manifest.v2+json, '
          'application/vnd.oci.image.manifest.v1+json, '
          'application/vnd.docker.distribution.manifest.list.v2+json, '
          'application/vnd.oci.image.index.v1+json',
      'User-Agent': 'sync-images-ali-flutter',
    }));
    if (res.statusCode != 202 && res.statusCode != 200 && res.statusCode != 204) {
      throw RegistryException(
        '删除失败: HTTP ${res.statusCode} ${res.body}',
        statusCode: res.statusCode,
      );
    }
  }

  bool _isDockerHub(String registry) {
    return registry == 'docker.io' ||
        registry == 'index.docker.io' ||
        registry == 'registry-1.docker.io';
  }

  Future<List<String>> _listDockerHubTags(ParsedImageRef ref, AppConfig config) async {
    // Prefer Hub HTTP API (paginated, no auth needed for public).
    final repo = ref.repository; // e.g. library/nginx or user/name
    final tags = <String>[];
    var url = Uri.parse(
      'https://hub.docker.com/v2/repositories/$repo/tags?page_size=100&ordering=last_updated',
    );
    final headers = <String, String>{
      'User-Agent': 'sync-images-ali-flutter',
      'Accept': 'application/json',
    };
    // Optional Hub JWT if user configured docker creds.
    if (config.dockerUsername.isNotEmpty && config.dockerPassword.isNotEmpty) {
      final token = await _dockerHubLogin(config.dockerUsername, config.dockerPassword);
      if (token != null) {
        headers['Authorization'] = 'JWT $token';
      }
    }

    var pages = 0;
    while (pages < 20) {
      final res = await _send(() => _httpGet(url, headers: headers));
      if (res.statusCode != 200) {
        // Fall back to registry-1.docker.io v2.
        return _listRegistryV2Tags(
          ParsedImageRef(
            registry: 'registry-1.docker.io',
            repository: ref.repository,
            tag: ref.tag,
          ),
          config,
        );
      }
      final map = jsonDecode(res.body) as Map<String, dynamic>;
      final results = map['results'] as List<dynamic>? ?? const [];
      for (final item in results) {
        final name = (item as Map<String, dynamic>)['name'] as String?;
        if (name != null && name.isNotEmpty) tags.add(name);
      }
      final next = map['next'] as String?;
      if (next == null || next.isEmpty) break;
      url = Uri.parse(next);
      pages++;
    }
    return tags;
  }

  Future<String?> _dockerHubLogin(String user, String pass) async {
    final res = await _send(() => _httpPost(
      Uri.parse('https://hub.docker.com/v2/users/login/'),
      headers: {
        'Content-Type': 'application/json',
        'User-Agent': 'sync-images-ali-flutter',
      },
      body: jsonEncode({'username': user, 'password': pass}),
    ));
    if (res.statusCode != 200) return null;
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    return map['token'] as String?;
  }

  Future<List<String>> _listRegistryV2Tags(
    ParsedImageRef ref,
    AppConfig config, {
    bool forceAcr = false,
  }) async {
    final token = await _registryToken(
      registry: ref.registry,
      repository: ref.repository,
      config: config,
      forceAcr: forceAcr,
      actions: const ['pull'],
    );
    final uri = Uri.https(ref.registry, '/v2/${ref.repository}/tags/list');
    var res = await _send(() => _httpGet(uri, headers: {
      if (token != null) 'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      'User-Agent': 'sync-images-ali-flutter',
    }));
    // Some ACR setups accept HTTP Basic on the registry endpoints.
    if (res.statusCode == 401 && forceAcr && config.hasAcrAuth) {
      final basic = base64.encode(
        utf8.encode('${config.acrUsername}:${config.acrPassword}'),
      );
      res = await _send(() => _httpGet(uri, headers: {
        'Authorization': 'Basic $basic',
        'Accept': 'application/json',
        'User-Agent': 'sync-images-ali-flutter',
      }));
    }
    if (res.statusCode != 200) {
      throw RegistryException(
        '查询 tag 失败 (${ref.registry}/${ref.repository}): HTTP ${res.statusCode} ${res.body}',
        statusCode: res.statusCode,
      );
    }
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final tags = (map['tags'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    tags.sort();
    return tags;
  }

  Future<String?> _manifestDigest({
    required String registry,
    required String repository,
    required String reference,
    required String token,
  }) async {
    final uri = Uri.https(registry, '/v2/$repository/manifests/$reference');
    final res = await _send(() => _httpGet(uri, headers: {
      'Authorization': 'Bearer $token',
      'Accept':
          'application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.oci.image.index.v1+json',
      'User-Agent': 'sync-images-ali-flutter',
    }));
    if (res.statusCode != 200) return null;
    return res.headers['docker-content-digest'] ??
        res.headers['Docker-Content-Digest'];
  }

  Future<String?> _registryToken({
    required String registry,
    required String repository,
    required AppConfig config,
    bool forceAcr = false,
    List<String> actions = const ['pull'],
  }) async {
    // Probe unauthorized to learn auth realm, or build known endpoints.
    final probe = await _send(() => _httpGet(
      Uri.https(registry, '/v2/$repository/tags/list'),
      headers: {'User-Agent': 'sync-images-ali-flutter'},
    ));
    if (probe.statusCode == 200) {
      return null; // public, no token needed
    }

    String? realm;
    String? service;
    final www = probe.headers['www-authenticate'] ?? probe.headers['WWW-Authenticate'];
    if (www != null) {
      realm = _authParam(www, 'realm');
      service = _authParam(www, 'service');
    }

    final isAcr = forceAcr || registry.contains('aliyuncs.com');
    final user = isAcr ? config.acrUsername : config.dockerUsername;
    final pass = isAcr ? config.acrPassword : config.dockerPassword;

    if (isAcr && (user.isEmpty || pass.isEmpty)) {
      throw RegistryException('查询/操作 ACR 需要填写阿里云仓库账号密码');
    }

    // Docker Hub default auth.
    realm ??= _isDockerHub(registry)
        ? 'https://auth.docker.io/token'
        : (isAcr ? 'https://$registry/v2/auth' : null);
    service ??= _isDockerHub(registry)
        ? 'registry.docker.io'
        : (isAcr ? 'registry.aliyuncs.com:cn-hangzhou:26842' : registry);

    if (realm == null) {
      // Basic auth fallback for some private registries.
      if (user.isNotEmpty && pass.isNotEmpty) {
        return base64.encode(utf8.encode('$user:$pass'));
      }
      throw RegistryException('无法确定认证地址: $registry (HTTP ${probe.statusCode})');
    }

    final scope = 'repository:$repository:${actions.join(',')}';
    final authUri = Uri.parse(realm).replace(queryParameters: {
      'service': service,
      'scope': scope,
    });

    final headers = <String, String>{
      'User-Agent': 'sync-images-ali-flutter',
      if (user.isNotEmpty && pass.isNotEmpty)
        'Authorization':
            'Basic ${base64.encode(utf8.encode('$user:$pass'))}',
    };
    final res = await _send(() => _httpGet(authUri, headers: headers));
    if (res.statusCode != 200) {
      throw RegistryException(
        '获取 registry token 失败: HTTP ${res.statusCode} ${res.body}',
        statusCode: res.statusCode,
      );
    }
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    return (map['token'] ?? map['access_token']) as String?;
  }

  String? _authParam(String www, String key) {
    final re = RegExp('$key="([^"]*)"');
    final m = re.firstMatch(www);
    return m?.group(1);
  }
}

class ParsedImageRef {
  ParsedImageRef({
    required this.registry,
    required this.repository,
    this.tag,
  });

  final String registry;
  final String repository;
  final String? tag;

  @override
  String toString() =>
      tag == null ? '$registry/$repository' : '$registry/$repository:$tag';
}
