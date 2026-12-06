import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_config.dart';

/// Local prefs for settings and credentials.
/// Credentials stay on-device only (never committed). For stronger protection
/// on desktop, OS keychain can be wired later; Android EncryptedSharedPreferences
/// was avoided here because its current plugin pull requires a full NDK/jni build.
class ConfigStore {
  ConfigStore({SharedPreferences? prefs}) : _prefsOverride = prefs;

  final SharedPreferences? _prefsOverride;
  SharedPreferences? _prefs;

  static const _kOwner = 'github_owner';
  static const _kRepo = 'github_repo';
  static const _kBranch = 'github_branch';
  static const _kWorkflow = 'github_workflow';
  static const _kAcrRegistry = 'acr_registry';
  static const _kAcrNamespace = 'acr_namespace';
  static const _kSyncOs = 'sync_os';
  static const _kSyncArch = 'sync_arch';
  static const _kShard = 'shard_count';
  static const _kJobs = 'jobs_per_shard';
  static const _kLocalList = 'local_image_list';

  static const _sGithubToken = 'github_token';
  static const _sAcrUser = 'acr_username';
  static const _sAcrPass = 'acr_password';
  static const _sDockerUser = 'docker_username';
  static const _sDockerPass = 'docker_password';

  Future<SharedPreferences> _p() async {
    return _prefs ??= _prefsOverride ?? await SharedPreferences.getInstance();
  }

  Future<AppConfig> load() async {
    final p = await _p();
    return AppConfig(
      githubOwner: p.getString(_kOwner) ?? 'Ghostpanter',
      githubRepo: p.getString(_kRepo) ?? 'Sync-Images-to-ali-Example',
      githubBranch: p.getString(_kBranch) ?? 'main',
      githubWorkflow: p.getString(_kWorkflow) ?? 'learn-github-actions.yml',
      githubToken: p.getString(_sGithubToken) ?? '',
      acrRegistry:
          p.getString(_kAcrRegistry) ?? 'registry.cn-hangzhou.aliyuncs.com',
      acrNamespace: p.getString(_kAcrNamespace) ?? 'kkun',
      acrUsername: p.getString(_sAcrUser) ?? '',
      acrPassword: p.getString(_sAcrPass) ?? '',
      dockerUsername: p.getString(_sDockerUser) ?? '',
      dockerPassword: p.getString(_sDockerPass) ?? '',
      syncOs: p.getString(_kSyncOs) ?? 'linux',
      syncArch: p.getString(_kSyncArch) ?? 'amd64',
      shardCount: p.getString(_kShard) ?? '3',
      jobsPerShard: p.getString(_kJobs) ?? '3',
    );
  }

  Future<void> save(AppConfig c) async {
    final p = await _p();
    await p.setString(_kOwner, c.githubOwner.trim());
    await p.setString(_kRepo, c.githubRepo.trim());
    await p.setString(_kBranch, c.githubBranch.trim());
    await p.setString(_kWorkflow, c.githubWorkflow.trim());
    await p.setString(_kAcrRegistry, c.acrRegistry.trim());
    await p.setString(_kAcrNamespace, c.acrNamespace.trim());
    await p.setString(_kSyncOs, c.syncOs.trim());
    await p.setString(_kSyncArch, c.syncArch.trim());
    await p.setString(_kShard, c.shardCount.trim());
    await p.setString(_kJobs, c.jobsPerShard.trim());
    await p.setString(_sGithubToken, c.githubToken.trim());
    await p.setString(_sAcrUser, c.acrUsername.trim());
    await p.setString(_sAcrPass, c.acrPassword);
    await p.setString(_sDockerUser, c.dockerUsername.trim());
    await p.setString(_sDockerPass, c.dockerPassword);
  }

  Future<String?> loadLocalImageList() async {
    final p = await _p();
    return p.getString(_kLocalList);
  }

  Future<void> saveLocalImageList(String text) async {
    final p = await _p();
    await p.setString(_kLocalList, text);
  }
}
