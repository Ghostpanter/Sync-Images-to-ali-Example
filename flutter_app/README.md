# 镜像同步（Flutter）

Sync-Images-to-ali-Example 的跨端客户端。

## 平台

| 平台 | 说明 |
|------|------|
| Android | `minSdk 28`，`targetSdk 34`（ColorOS），`compileSdk 36` |
| Windows | `flutter build windows` |
| Linux | `flutter build linux` |

## 功能

- 配置 GitHub 仓库 / Token、阿里云 ACR、可选 Docker Hub
- 拉取 / 编辑 / 上传 `image.txt`
- 全量同步（上传列表或仅 `workflow_dispatch`）
- 单镜像 / 多选同步（`image_line` 输入）
- 查询 Docker 仓库 tag
- 列出、删除阿里云 ACR tag（删除前中文确认）

## 构建

```bash
flutter pub get
flutter build apk --release
flutter build linux --release    # Linux
flutter build windows --release  # Windows 主机
```

Android 发布签名：本仓库暂无专用 keystore，当前 release 使用 debug 签名便于试装。若要正式签名，在 `android/app/build.gradle.kts` 配置 `signingConfigs`。

## 配置存储

凭证与镜像列表保存在本机 SharedPreferences，不入库。
