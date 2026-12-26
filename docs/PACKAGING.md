# 打包与发布

Athena 桌面端基于 Flutter，每个平台的构建目录在 `apps/desktop` 下。

## 本地构建

```bash
flutter pub get
cd apps/desktop
flutter build macos --release    # macOS: build/macos/Build/Products/Release/
flutter build linux --release    # Linux: build/linux/x64/release/bundle/
flutter build windows --release  # Windows: build/windows/x64/runner/Release/
```

macOS 沙盒 entitlement 已关闭 `app-sandbox`（桌面端需要读取 `~/.athena`、启动本地
daemon）。三平台构建产物由 `.github/workflows/release.yml` 在打 `v*` tag 或手动触发时
生成并上传 artifact。

## 签名与公证（手动配置）

签名证书与密钥不进入仓库，需要在 CI Secret 或本机钥匙串中配置：

- **macOS**：导入 Developer ID Application 证书，`flutter build macos --release` 后
  使用 `codesign --deep --force --options runtime --sign "Developer ID Application: …"`
  对 `.app` 签名，再用 `xcrun notarytool submit` 公证并 `xcrun stapler staple`。
  `APPLE_ID` / `APPLE_TEAM_ID` / `APPLE_APP_SPECIFIC_PASSWORD` 放入 CI Secret。
- **Windows**：使用 `signtool sign /fd SHA256 /tr <timestamp> /td SHA256 /f cert.pfx`
  为 `.exe` 签名，证书转为 CI Secret（base64）在构建后导入。
- **Linux**：生成 AppImage / tar.gz；如需签名，使用 `gpg --detach-sign` 生成 `.asc`。

发布工作流中的签名步骤会检测对应 Secret，未配置时自动跳过并产出未签名构建：

| 平台 | Secret | 对应脚本 |
|---|---|---|
| macOS | `APPLE_CERTIFICATE`、`APPLE_CERTIFICATE_PASSWORD`、`APPLE_SIGNING_IDENTITY`、`APPLE_ID`、`APPLE_TEAM_ID`、`APPLE_APP_SPECIFIC_PASSWORD` | `tools/release/sign_macos.sh`（codesign + notarytool + stapler） |
| Windows | `WINDOWS_CERTIFICATE`、`WINDOWS_CERTIFICATE_PASSWORD` | `tools/release/sign_windows.ps1`（signtool） |
| Linux | `GPG_PRIVATE_KEY` | `tools/release/sign_linux.sh`（gpg detached signature） |

签名脚本只做密钥导入与签名/公证，不在仓库或 CI 日志中保存任何密钥。

## 自动更新

daemon 的 `update.check` RPC 读取更新源（`ATHENA_UPDATE_FEED` 环境变量、daemon 启动参数
`updateFeedPath` 或 `<athenaHome>/update_feed.json`，也可以是以 `http(s)://` 开头的 URL），
更新源 JSON 格式：

```json
{ "version": "0.2.0", "notes": "更新说明", "url": "https://example.com/download" }
```

桌面端命令面板「检查更新」打开更新对话框：显示新版本与说明，可点击「下载更新」调用
`update.download` 把更新文件保存到 `<athenaHome>/updates/`，随后「打开更新文件」通过 `update.apply` 调用系统默认打开方式；静默安装与自动重启尚未实现。
