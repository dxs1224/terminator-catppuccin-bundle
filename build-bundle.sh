#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_FILE="$SCRIPT_DIR/terminator-bundle.tar.gz"

echo "正在打包 payload/ -> $OUT_FILE ..."
tar -czf "$OUT_FILE" -C "$SCRIPT_DIR" payload
ls -lh "$OUT_FILE"
echo "打包完成！可将 install.sh 与 terminator-bundle.tar.gz 一并上传到仓库或服务器。"
