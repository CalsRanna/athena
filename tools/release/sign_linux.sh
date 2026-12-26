#!/usr/bin/env bash
# 可选：配置 GPG_PRIVATE_KEY 后为 Linux 归档生成 detached signature；未配置时跳过。
set -euo pipefail
if [ -z "${GPG_PRIVATE_KEY:-}" ]; then
  echo "GPG_PRIVATE_KEY not configured; skipping Linux signing"
  exit 0
fi
if ! command -v gpg >/dev/null 2>&1; then
  echo "gpg not installed; skipping Linux signing"
  exit 0
fi
echo "$GPG_PRIVATE_KEY" | gpg --batch --import
if [ -f athena-linux.tar.gz ]; then
  gpg --batch --yes --detach-sign --armor athena-linux.tar.gz
fi
