#!/usr/bin/env bash
# ==============================================================================
# 局域网一键分发服务：启动本机临时 HTTP 服务，生成可直接复制的一键安装命令
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="${1:-8090}"

if [[ ! -f "$SCRIPT_DIR/terminator-bundle.tar.gz" ]]; then
    bash "$SCRIPT_DIR/build-bundle.sh"
fi

# 自动获取本机主要局域网 IP
LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
if [[ -z "$LAN_IP" ]]; then
    LAN_IP="<本机IP>"
fi

SERVE_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "$SERVE_DIR"
}
trap cleanup EXIT

BASE_URL="http://${LAN_IP}:${PORT}"
# 生成一份已填好局域网 BASE_URL 的 install.sh 副本供 wget 直接执行
sed "s|^DEFAULT_BUNDLE_BASE_URL=.*|DEFAULT_BUNDLE_BASE_URL=\"${BASE_URL}\"|" \
    "$SCRIPT_DIR/install.sh" > "$SERVE_DIR/install.sh"
chmod +x "$SERVE_DIR/install.sh"
ln -s "$SCRIPT_DIR/terminator-bundle.tar.gz" "$SERVE_DIR/terminator-bundle.tar.gz"

echo "============================================================"
echo " 局域网 Terminator 美化分发服务已就绪"
echo " 在其他 Ubuntu 电脑上运行以下任一命令即可一键部署："
echo ""
echo "   wget -qO install.sh ${BASE_URL}/install.sh && bash install.sh"
echo ""
echo " 或使用 curl："
echo "   curl -fsSL ${BASE_URL}/install.sh -o install.sh && bash install.sh"
echo ""
echo " 按 Ctrl+C 停止服务"
echo "============================================================"

if command -v python3 >/dev/null 2>&1; then
    cd "$SERVE_DIR" && python3 -m http.server "$PORT"
else
    echo "错误: 未找到 python3，无法启动 HTTP 服务。" >&2
    exit 1
fi
