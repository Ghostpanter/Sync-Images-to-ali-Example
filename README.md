# Sync-Images-to-ali-Example

把 Docker 镜像增量同步到阿里云 ACR。触发方是 GitHub API / Actions，不需要自建 server。

## 流程

```
本地列表（image.txt / Flutter 客户端）
        ↓
GitHub 仓库 image.txt（push 或 workflow_dispatch）
        ↓
Actions 分片 + skopeo → registry.cn-hangzhou.aliyuncs.com/<namespace>/…
```

### 一次性准备

1. 安装 [GitHub CLI](https://cli.github.com/)，或使用下方 Flutter 客户端
2. 仓库 Secrets：`DOCKER_USERNAME` / `DOCKER_PASSWORD`（ACR 登录）
3. 本地可选 `GH_TOKEN`（`repo` + `workflow`）

### 命令行

```bash
chmod +x scripts/client.sh scripts/sync-one.sh scripts/sync-all.sh
export GH_TOKEN=ghp_xxx

# 上传本地列表并触发同步
./scripts/client.sh -i image.txt

# 不改列表，只再跑一遍仓库里的 image.txt
./scripts/client.sh --no-upload
```

单镜像也可在 Actions「Run workflow」里填 `image_line`（例如 `nginx:latest`）。

### Flutter 跨端客户端

目录：[`flutter_app/`](flutter_app/)

同一套代码：

- Android APK（`minSdk 28` / `targetSdk 34`，兼容 ColorOS）
- Windows / Linux 桌面

功能：配置 GitHub + ACR 凭证、维护镜像列表、全量同步、勾选/单项同步、查询 Docker tag、列出并删除阿里云 ACR tag（删除前确认）。

```bash
cd flutter_app
export JAVA_HOME=…   # Android 构建需要 JDK 17+
export ANDROID_SDK_ROOT=… 

flutter pub get

# Android
flutter build apk --release
# 产物: build/app/outputs/flutter-apk/app-release.apk

# Linux 桌面（需 clang/cmake/ninja/gtk）
flutter build linux --release

# Windows 桌面（在 Windows 主机）
flutter build windows --release
```

凭证只存在本机（`flutter_secure_storage`），不会写入本仓库。同步仍由 Actions 使用仓库 Secrets 登录 ACR。

## image.txt 格式

一行一个源镜像；`#` 注释；可选第二列指定 ACR 仓库名（可带 tag）：

```
nginx:latest
linuxserver/chromium chromium
ghcr.io/org/name:1.2.3 myname:1.2.3
```
