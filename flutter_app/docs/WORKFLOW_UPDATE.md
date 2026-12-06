# 启用「单镜像同步」需要更新 Actions workflow

当前 GitHub OAuth 推送无法改 `.github/workflows/*`（需要 `workflow` scope）。

请把仓库里的 `.github/workflows/learn-github-actions.yml` 换成同目录旁的建议稿：

- `flutter_app/docs/learn-github-actions.with-image-line.yml`

或手动增加 `workflow_dispatch` 输入 `image_line`，并在 sync job 里传入环境变量 `IMAGE_LINE`（`scripts/sync-all.sh` 已支持）。

在更新 workflow 之前：
- **全量同步**（上传 image.txt / 仅 dispatch）可用
- **单镜像 / 多选同步**会因缺少 `image_line` 输入而失败
