#!/usr/bin/env bash
# 可选：配置 Apple 证书 Secret 后签名并公证 macOS 构建产物；未配置时跳过。
set -euo pipefail
if [ -z "${APPLE_CERTIFICATE:-}" ]; then
  echo "APPLE_CERTIFICATE not configured; skipping macOS signing"
  exit 0
fi
if [ -z "${APPLE_SIGNING_IDENTITY:-}" ]; then
  echo "APPLE_SIGNING_IDENTITY not configured; skipping macOS signing"
  exit 0
fi
KEYCHAIN=athena-signing.keychain-db
KEYCHAIN_PASSWORD="$(openssl rand -base64 24)"
echo "$APPLE_CERTIFICATE" | base64 --decode > "$RUNNER_TEMP/cert.p12"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security default-keychain -s "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$RUNNER_TEMP/cert.p12" -k "$KEYCHAIN" -P "${APPLE_CERTIFICATE_PASSWORD:-}" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
APP_PATH="$(find apps/desktop/build/macos/Build/Products/Release -maxdepth 1 -name '*.app' | head -n 1)"
if [ -z "$APP_PATH" ]; then
  echo "No .app bundle found"
  exit 1
fi
codesign --deep --force --options runtime --timestamp --sign "$APPLE_SIGNING_IDENTITY" "$APP_PATH"
if [ -n "${APPLE_ID:-}" ] && [ -n "${APPLE_TEAM_ID:-}" ] && [ -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]; then
  ditto -c -k --keepParent "$APP_PATH" "$RUNNER_TEMP/notarize.zip"
  xcrun notarytool submit "$RUNNER_TEMP/notarize.zip" \
    --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_APP_SPECIFIC_PASSWORD" --wait
  xcrun stapler staple "$APP_PATH"
fi
