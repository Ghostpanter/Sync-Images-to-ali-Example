/// Persisted repository / registry settings. Secrets live in secure storage.
class AppConfig {
  const AppConfig({
    this.githubOwner = 'Ghostpanter',
    this.githubRepo = 'Sync-Images-to-ali-Example',
    this.githubBranch = 'main',
    this.githubWorkflow = 'learn-github-actions.yml',
    this.githubToken = '',
    this.acrRegistry = 'registry.cn-hangzhou.aliyuncs.com',
    this.acrNamespace = 'kkun',
    this.acrUsername = '',
    this.acrPassword = '',
    this.dockerUsername = '',
    this.dockerPassword = '',
    this.syncOs = 'linux',
    this.syncArch = 'amd64',
    this.shardCount = '3',
    this.jobsPerShard = '3',
  });

  final String githubOwner;
  final String githubRepo;
  final String githubBranch;
  final String githubWorkflow;
  final String githubToken;
  final String acrRegistry;
  final String acrNamespace;
  final String acrUsername;
  final String acrPassword;
  final String dockerUsername;
  final String dockerPassword;
  final String syncOs;
  final String syncArch;
  final String shardCount;
  final String jobsPerShard;

  String get githubFullRepo => '$githubOwner/$githubRepo';

  String get actionsUrl =>
      'https://github.com/$githubOwner/$githubRepo/actions';

  bool get hasGithubAuth => githubToken.trim().isNotEmpty;

  bool get hasAcrAuth =>
      acrUsername.trim().isNotEmpty && acrPassword.trim().isNotEmpty;

  AppConfig copyWith({
    String? githubOwner,
    String? githubRepo,
    String? githubBranch,
    String? githubWorkflow,
    String? githubToken,
    String? acrRegistry,
    String? acrNamespace,
    String? acrUsername,
    String? acrPassword,
    String? dockerUsername,
    String? dockerPassword,
    String? syncOs,
    String? syncArch,
    String? shardCount,
    String? jobsPerShard,
  }) {
    return AppConfig(
      githubOwner: githubOwner ?? this.githubOwner,
      githubRepo: githubRepo ?? this.githubRepo,
      githubBranch: githubBranch ?? this.githubBranch,
      githubWorkflow: githubWorkflow ?? this.githubWorkflow,
      githubToken: githubToken ?? this.githubToken,
      acrRegistry: acrRegistry ?? this.acrRegistry,
      acrNamespace: acrNamespace ?? this.acrNamespace,
      acrUsername: acrUsername ?? this.acrUsername,
      acrPassword: acrPassword ?? this.acrPassword,
      dockerUsername: dockerUsername ?? this.dockerUsername,
      dockerPassword: dockerPassword ?? this.dockerPassword,
      syncOs: syncOs ?? this.syncOs,
      syncArch: syncArch ?? this.syncArch,
      shardCount: shardCount ?? this.shardCount,
      jobsPerShard: jobsPerShard ?? this.jobsPerShard,
    );
  }
}

/// One line from image.txt: source ref + optional ACR dest name.
class ImageLine {
  ImageLine({required this.source, this.destName, this.raw});

  final String source;
  final String? destName;
  final String? raw;

  String get displayDest {
    if (destName != null && destName!.isNotEmpty) return destName!;
    return source.contains('/') ? source.split('/').last : source;
  }

  String get acrRepoName {
    final d = displayDest;
    return d.contains(':') ? d.split(':').first : d;
  }

  String get acrTag {
    final d = displayDest;
    return d.contains(':') ? d.split(':').last : 'latest';
  }

  String toFileLine() {
    if (destName != null && destName!.isNotEmpty) {
      return '$source $destName';
    }
    return source;
  }

  static ImageLine? parse(String line) {
    final cleaned = line.split('#').first.trim();
    if (cleaned.isEmpty) return null;
    final parts = cleaned.split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return null;
    return ImageLine(
      source: parts.first,
      destName: parts.length > 1 ? parts[1] : null,
      raw: line,
    );
  }

  static List<ImageLine> parseList(String text) {
    final out = <ImageLine>[];
    for (final line in text.split('\n')) {
      final parsed = parse(line);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  static String serialize(List<ImageLine> lines, {String? header}) {
    final buf = StringBuffer();
    buf.writeln(header ??
        '# 一行一个源镜像。空行和 # 开头忽略。\n'
            '# 可选第二列指定 ACR 仓库名（不含 registry/namespace）。');
    buf.writeln();
    for (final line in lines) {
      buf.writeln(line.toFileLine());
    }
    return buf.toString();
  }
}
