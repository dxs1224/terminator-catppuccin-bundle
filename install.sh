#!/usr/bin/env bash
# ==============================================================================
# Terminator Catppuccin Mocha 一键移植部署脚本
# 支持：
#   1) 本地目录直接运行: bash install.sh
#   2) 远程/局域网一键运行: wget -qO install.sh <URL>/install.sh && bash install.sh
#   3) 兼容 Ubuntu 16.04 / 18.04 / 20.04 / 22.04 / 24.04 (自动检测版本并做兼容降级)
# ==============================================================================

# 若用户使用 `. install.sh` 方式调用，转为子 shell 执行以免污染/退出当前会话
if (return 0 2>/dev/null); then
    bash "${BASH_SOURCE[0]}" "$@"
    return $?
fi

set -euo pipefail

# 如托管在 GitHub / Gitee / 自建服务器，可修改此地址，或运行时通过环境变量覆盖：
#   TERMINATOR_BUNDLE_URL="https://gitee.com/<user>/<repo>/raw/master" bash install.sh
DEFAULT_BUNDLE_BASE_URL="https://raw.githubusercontent.com/dxs1224/terminator-catppuccin-bundle/main"
BUNDLE_BASE_URL="${TERMINATOR_BUNDLE_URL:-$DEFAULT_BUNDLE_BASE_URL}"
BUNDLE_ARCHIVE_NAME="terminator-bundle.tar.gz"

AUTO_YES=0
ACTION="install"

# ------------------------------------------------------------------------------
# 终端输出辅助
# ------------------------------------------------------------------------------
if [[ -t 1 ]]; then
    C_RESET=$'\033[0m'
    C_BOLD=$'\033[1m'
    C_BLUE=$'\033[1;34m'
    C_GREEN=$'\033[1;32m'
    C_YELLOW=$'\033[1;33m'
    C_RED=$'\033[1;31m'
    C_MAUVE=$'\033[1;35m'
else
    C_RESET="" C_BOLD="" C_BLUE="" C_GREEN="" C_YELLOW="" C_RED="" C_MAUVE=""
fi

info() { printf '%s[信息]%s %s\n' "$C_BLUE" "$C_RESET" "$*"; }
ok()   { printf '%s[完成]%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '%s[注意]%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
err()  { printf '%s[错误]%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }

prompt_yn() {
    local question="$1"
    local default_ans="${2:-Y}"
    local hint="[Y/n]"
    [[ "$default_ans" == "N" ]] && hint="[y/N]"

    if (( AUTO_YES )); then
        [[ "$default_ans" == "Y" ]] && return 0 || return 1
    fi

    local reply=""
    if [[ -r /dev/tty ]]; then
        printf '%s %s ' "$question" "$hint" > /dev/tty
        IFS= read -r reply < /dev/tty || true
    elif [[ -t 0 ]]; then
        printf '%s %s ' "$question" "$hint"
        IFS= read -r reply || true
    else
        reply="$default_ans"
    fi

    reply="${reply:-$default_ans}"
    case "$reply" in
        [yY]|[yY][eE][sS]) return 0 ;;
        *) return 1 ;;
    esac
}

usage() {
    cat <<EOF
用法: bash install.sh [选项]

选项:
  -y, --yes       全部交互默认选择 Yes（适合自动化部署）
  --uninstall     移除本脚本注入的配置块与插件（不删除备份）
  -h, --help      显示帮助信息

环境变量:
  TERMINATOR_BUNDLE_URL   指定远端资源包基础 URL（需包含 ${BUNDLE_ARCHIVE_NAME}）
EOF
}

parse_args() {
    while (( $# > 0 )); do
        case "$1" in
            -y|--yes) AUTO_YES=1 ;;
            --uninstall) ACTION="uninstall" ;;
            -h|--help) usage; exit 0 ;;
            *) err "未知参数: $1"; usage; exit 1 ;;
        esac
        shift
    done
}

# ------------------------------------------------------------------------------
# 版本与标记块工具函数
# ------------------------------------------------------------------------------
version_lt() {
    local v1="$1" v2="$2"
    if command -v dpkg >/dev/null 2>&1; then
        dpkg --compare-versions "$v1" lt "$v2"
        return $?
    fi
    [[ "$(printf '%s\n%s\n' "$v1" "$v2" | sort -V | head -n1)" == "$v1" && "$v1" != "$v2" ]]
}

# 幂等写入带起止标记的内容块（重复执行不会重复追加）
upsert_marked_block() {
    local target_file="$1"
    local start_mark="$2"
    local end_mark="$3"
    local block_content="$4"

    mkdir -p "$(dirname "$target_file")"
    touch "$target_file"

    local tmp_file
    tmp_file="$(mktemp)"
    awk -v s="$start_mark" -v e="$end_mark" '
        $0 == s { skip = 1; next }
        $0 == e { skip = 0; next }
        !skip { print }
    ' "$target_file" > "$tmp_file"

    # 去掉文件末尾多余空行后再追加标记块
    awk '
        { lines[NR] = $0 }
        END {
            last = NR
            while (last > 0 && lines[last] ~ /^[[:space:]]*$/) last--
            for (i = 1; i <= last; i++) print lines[i]
        }
    ' "$tmp_file" > "${tmp_file}.trimmed"

    {
        cat "${tmp_file}.trimmed"
        [[ -s "${tmp_file}.trimmed" ]] && printf '\n'
        printf '%s\n' "$start_mark"
        printf '%s\n' "$block_content"
        printf '%s\n' "$end_mark"
    } > "$target_file"

    rm -f "$tmp_file" "${tmp_file}.trimmed"
}

remove_marked_block() {
    local target_file="$1"
    local start_mark="$2"
    local end_mark="$3"
    [[ -f "$target_file" ]] || return 0

    local tmp_file
    tmp_file="$(mktemp)"
    awk -v s="$start_mark" -v e="$end_mark" '
        $0 == s { skip = 1; next }
        $0 == e { skip = 0; next }
        !skip { print }
    ' "$target_file" > "$tmp_file"
    mv "$tmp_file" "$target_file"
}

run_sudo() {
    if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        err "需要 root 权限或 sudo 才能执行: $*"
        return 1
    fi
}

# ------------------------------------------------------------------------------
# 检查并安装 Terminator
# ------------------------------------------------------------------------------
ensure_terminator() {
    if command -v terminator >/dev/null 2>&1; then
        local ver
        ver="$(terminator --version 2>/dev/null | awk '{print $2}' | head -n1 || true)"
        ok "检测到已安装 Terminator (${ver:-未知版本})"
        return 0
    fi

    warn "当前系统未检测到 Terminator 终端。"
    if ! prompt_yn "是否现在自动安装 Terminator？" "Y"; then
        warn "你选择了暂不安装 Terminator。脚本将继续部署配置文件，待你稍后安装 Terminator 后即可生效。"
        return 0
    fi

    if command -v apt-get >/dev/null 2>&1; then
        info "正在更新软件源并安装 terminator..."
        run_sudo apt-get update
        run_sudo apt-get install -y terminator
        ok "Terminator 安装完成"
    else
        err "未检测到 apt-get，请手动使用系统包管理器安装 terminator 后重新运行本脚本。"
        exit 1
    fi
}

# ------------------------------------------------------------------------------
# 定位或下载 payload 资源目录
# ------------------------------------------------------------------------------
TEMP_WORK_DIR=""
cleanup() {
    if [[ -n "$TEMP_WORK_DIR" && -d "$TEMP_WORK_DIR" ]]; then
        rm -rf "$TEMP_WORK_DIR"
    fi
}
trap cleanup EXIT

PAYLOAD_DIR=""
resolve_payload_dir() {
    local script_dir=""
    if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
        script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    fi

    if [[ -n "$script_dir" && -d "$script_dir/payload" ]]; then
        PAYLOAD_DIR="$script_dir/payload"
        return 0
    fi

    if [[ -n "$script_dir" && -f "$script_dir/$BUNDLE_ARCHIVE_NAME" ]]; then
        TEMP_WORK_DIR="$(mktemp -d)"
        info "检测到同目录压缩包 $BUNDLE_ARCHIVE_NAME，正在解压..."
        tar -xzf "$script_dir/$BUNDLE_ARCHIVE_NAME" -C "$TEMP_WORK_DIR"
        if [[ -d "$TEMP_WORK_DIR/payload" ]]; then
            PAYLOAD_DIR="$TEMP_WORK_DIR/payload"
            return 0
        fi
    fi

    if [[ -z "$BUNDLE_BASE_URL" ]]; then
        err "未在本地找到 payload/ 或 $BUNDLE_ARCHIVE_NAME，且未配置 BUNDLE_BASE_URL。"
        err "请将完整仓库克隆到本地运行，或通过环境变量指定下载地址："
        err "  TERMINATOR_BUNDLE_URL=\"http://<服务器IP>:8000\" bash install.sh"
        exit 1
    fi

    TEMP_WORK_DIR="$(mktemp -d)"
    local archive_url="${BUNDLE_BASE_URL%/}/${BUNDLE_ARCHIVE_NAME}"
    local archive_path="$TEMP_WORK_DIR/$BUNDLE_ARCHIVE_NAME"
    info "正在从远端拉取配置资源包: $archive_url"

    if command -v curl >/dev/null 2>&1; then
        curl -fL --progress-bar "$archive_url" -o "$archive_path"
    elif command -v wget >/dev/null 2>&1; then
        wget -O "$archive_path" "$archive_url"
    else
        err "系统缺少 curl 或 wget，无法下载资源包。"
        exit 1
    fi

    tar -xzf "$archive_path" -C "$TEMP_WORK_DIR"
    if [[ ! -d "$TEMP_WORK_DIR/payload" ]]; then
        err "解压后未找到 payload/ 目录，请检查资源包格式。"
        exit 1
    fi
    PAYLOAD_DIR="$TEMP_WORK_DIR/payload"
}

# ------------------------------------------------------------------------------
# 卸载与还原
# ------------------------------------------------------------------------------
do_uninstall() {
    info "正在移除 Terminator Catppuccin 注入项..."
    remove_marked_block "$HOME/.bashrc" \
        "# >>> Catppuccin zero-overhead capsule prompt & command highlight >>>" \
        "# <<< Catppuccin zero-overhead capsule prompt & command highlight <<<"
    remove_marked_block "$HOME/.config/gtk-3.0/gtk.css" \
        "/* >>> Terminator Catppuccin Mocha >>> */" \
        "/* <<< Terminator Catppuccin Mocha <<< */"
    rm -f "$HOME/.config/terminator/catppuccin_prompt.sh"
    rm -f "$HOME/.config/terminator/plugins/catppuccin_dark_ui.py"
    ok "已移除提示符脚本、GTK3 样式块与插件。如有需要，可从 ~/.config/terminator/backup-before-migrate-* 手动恢复原 config。"
}

# ------------------------------------------------------------------------------
# 主安装流程
# ------------------------------------------------------------------------------
do_install() {
    printf '\n%s============================================================%s\n' "$C_MAUVE" "$C_RESET"
    printf '%s   Terminator Catppuccin Mocha 一键配置与美化部署工具%s\n' "$C_MAUVE" "$C_RESET"
    printf '%s============================================================%s\n\n' "$C_MAUVE" "$C_RESET"

    ensure_terminator

    resolve_payload_dir
    local payload_dir="$PAYLOAD_DIR"

    # 1. 检测 Terminator 与 Bash 版本兼容性
    local is_legacy_gtk2=0
    local term_ver=""
    if command -v terminator >/dev/null 2>&1; then
        term_ver="$(terminator --version 2>/dev/null | awk '{print $2}' | head -n1 || true)"
        if [[ -n "$term_ver" ]] && version_lt "$term_ver" "1.90"; then
            is_legacy_gtk2=1
            warn "检测到旧版 Terminator ($term_ver, GTK2/Python2，常见于 Ubuntu 16.04)："
            warn "  将自动跳过 GTK3 插件与 gtk.css，并过滤不兼容字段（如 line_height），其余配色与快捷键正常保留。"
        fi
    fi

    if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
        warn "检测到 Bash ${BASH_VERSION} (< 4.4，常见于 Ubuntu 16.04)："
        warn "  提示符脚本将自动启用兼容模式（关闭输入命令高亮，防止输出串色）。"
    fi

    # 2. 备份现有配置
    local ts backup_dir
    ts="$(date +%Y%m%d-%H%M%S)"
    backup_dir="$HOME/.config/terminator/backup-before-migrate-$ts"
    mkdir -p "$backup_dir"
    local backed_up=0
    for f in \
        "$HOME/.config/terminator/config" \
        "$HOME/.config/terminator/catppuccin_prompt.sh" \
        "$HOME/.config/terminator/plugins/catppuccin_dark_ui.py" \
        "$HOME/.config/gtk-3.0/gtk.css" \
        "$HOME/.bashrc"; do
        if [[ -f "$f" ]]; then
            cp -a "$f" "$backup_dir/"
            backed_up=1
        fi
    done
    if (( backed_up )); then
        info "已将原配置备份至: $backup_dir"
    else
        rmdir "$backup_dir" 2>/dev/null || true
    fi

    # 3. 部署 Terminator 主配置与插件
    mkdir -p "$HOME/.config/terminator/plugins"
    if (( is_legacy_gtk2 )); then
        # 过滤旧版 Terminator 0.98 不支持的配置项
        grep -vE '^[[:space:]]*line_height[[:space:]]*=' "$payload_dir/config/terminator/config" \
            | sed 's/, *CatppuccinDarkUI//g; s/CatppuccinDarkUI, *//g; s/CatppuccinDarkUI//g' \
            > "$HOME/.config/terminator/config"
    else
        cp -a "$payload_dir/config/terminator/config" "$HOME/.config/terminator/config"
        cp -a "$payload_dir/config/terminator/plugins/catppuccin_dark_ui.py" \
              "$HOME/.config/terminator/plugins/catppuccin_dark_ui.py"
    fi
    ok "Terminator 配置已部署: ~/.config/terminator/config"

    # 4. 部署 GTK3 样式（仅 GTK3 版 Terminator 需要，幂等追加，不覆盖目标机原有样式）
    if (( ! is_legacy_gtk2 )); then
        local gtk_css_content
        gtk_css_content="$(cat "$payload_dir/config/gtk-3.0/gtk.css")"
        upsert_marked_block "$HOME/.config/gtk-3.0/gtk.css" \
            "/* >>> Terminator Catppuccin Mocha >>> */" \
            "/* <<< Terminator Catppuccin Mocha <<< */" \
            "$gtk_css_content"
        ok "GTK3 终端微调样式已写入: ~/.config/gtk-3.0/gtk.css"
    fi

    # 5. 部署 Bash 提示符脚本并幂等挂载到 ~/.bashrc
    cp -a "$payload_dir/config/terminator/catppuccin_prompt.sh" \
          "$HOME/.config/terminator/catppuccin_prompt.sh"
    upsert_marked_block "$HOME/.bashrc" \
        "# >>> Catppuccin zero-overhead capsule prompt & command highlight >>>" \
        "# <<< Catppuccin zero-overhead capsule prompt & command highlight <<<" \
        '[ -f "$HOME/.config/terminator/catppuccin_prompt.sh" ] && . "$HOME/.config/terminator/catppuccin_prompt.sh"'
    ok "Bash 提示符美化已配置: ~/.config/terminator/catppuccin_prompt.sh & ~/.bashrc"

    # 6. 安装 Maple Mono NF CN 字体并刷新字体缓存
    if [[ -d "$payload_dir/fonts/MapleMono" ]]; then
        mkdir -p "$HOME/.local/share/fonts/MapleMono"
        cp -a "$payload_dir/fonts/MapleMono/"*.ttf "$HOME/.local/share/fonts/MapleMono/"
        if command -v fc-cache >/dev/null 2>&1; then
            info "正在刷新字体缓存 (fc-cache)..."
            fc-cache -f "$HOME/.local/share/fonts" || true
        else
            warn "未找到 fc-cache 命令，字体文件已复制到 ~/.local/share/fonts/MapleMono/，可能需要注销重登生效。"
        fi
        ok "字体 Maple Mono NF CN 已安装"
    fi

    printf '\n%s全部部署完成！%s\n' "$C_GREEN" "$C_RESET"
    printf '  1. 运行 %ssource ~/.bashrc%s 让当前终端立即加载新提示符\n' "$C_BOLD" "$C_RESET"
    printf '  2. 重新打开 Terminator 即可应用完整配色、字体、内边距与快捷键\n'
    printf '  3. 如需卸载注入项，可运行 %sbash install.sh --uninstall%s\n\n' "$C_BOLD" "$C_RESET"
}

main() {
    parse_args "$@"
    case "$ACTION" in
        install) do_install ;;
        uninstall) do_uninstall ;;
    esac
}

main "$@"
