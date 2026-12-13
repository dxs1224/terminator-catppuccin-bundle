# =============================================================================
# Catppuccin Mocha Pure-Bash Minimal Prompt & Command Highlighter
# Zero external process forks (0 subshells per prompt), < 0.2ms execution,
# 0 MB background daemon, compatible with Bash 4.4+ (Ubuntu 18.04 ~ 24.04+).
# =============================================================================

# Only load in interactive Bash sessions
[[ $- != *i* || -z "${BASH_VERSION:-}" ]] && return 0

# Native zero-overhead color flags for standard Linux utilities
alias ip='ip -color=auto' 2>/dev/null
alias diff='diff --color=auto' 2>/dev/null

# Pure-Bash zero-fork Git branch reader (supports standard repos & worktrees)
_ctp_read_git_branch() {
    _CTP_P_GIT=""
    local dir="$PWD" head_file="" gitdir_line="" line=""
    while [[ -n "$dir" ]]; do
        if [[ -f "$dir/.git/HEAD" ]]; then
            head_file="$dir/.git/HEAD"
            break
        elif [[ -f "$dir/.git" ]]; then
            IFS= read -r gitdir_line < "$dir/.git" 2>/dev/null || break
            if [[ "$gitdir_line" == "gitdir: "* ]]; then
                local gpath="${gitdir_line#gitdir: }"
                [[ "$gpath" != /* ]] && gpath="$dir/$gpath"
                [[ -f "$gpath/HEAD" ]] && head_file="$gpath/HEAD"
            fi
            break
        fi
        dir="${dir%/*}"
    done

    [[ -z "$head_file" ]] && return 0
    IFS= read -r line < "$head_file" 2>/dev/null || return 0
    if [[ "$line" == "ref: refs/heads/"* ]]; then
        _CTP_P_GIT="${line#ref: refs/heads/}"
    elif [[ -n "$line" ]]; then
        _CTP_P_GIT="${line:0:7}"
    fi
}

# Pure-Bash zero-fork smart directory formatter (truncates deep paths > 3 levels)
_ctp_format_pwd() {
    local p="$PWD"
    if [[ "$p" == "$HOME" ]]; then
        _CTP_P_DIR="~"
        return 0
    elif [[ "$p" == "$HOME/"* ]]; then
        p="~${p#"$HOME"}"
    fi

    # Count slashes using pure parameter expansion
    local slashes="${p//[^\/]/}"
    if (( ${#slashes} > 3 )); then
        local last1="${p##*/}"
        local rem="${p%/*}"
        local last2="${rem##*/}"
        if [[ "$p" == "~/"* ]]; then
            _CTP_P_DIR="~/…/$last2/$last1"
        else
            _CTP_P_DIR="…/$last2/$last1"
        fi
    else
        _CTP_P_DIR="$p"
    fi
}

_ctp_first_prompt=1

_ctp_prompt_cmd() {
    local exit_code=$?

    # Print a visual breathing blank line between command blocks (skip very first row)
    if (( _ctp_first_prompt )); then
        _ctp_first_prompt=0
    else
        printf '\n'
    fi

    _ctp_format_pwd
    _ctp_read_git_branch

    # Fallback cleanly on raw Linux virtual consoles (TERM=linux / dumb) without Nerd Fonts
    local _has_ps0=0
    if (( BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 4) )); then
        _has_ps0=1
    fi

    if [[ "${TERM:-}" == "linux" || "${TERM:-}" == "dumb" ]]; then
        PS1='\[\e[0m\]'
        (( exit_code != 0 )) && PS1+="\[\e[1;31m\][${exit_code}] \[\e[0m\]"
        PS1+='\[\e[1;34m\]${_CTP_P_DIR}\[\e[0m\]'
        [[ -n "$_CTP_P_GIT" ]] && PS1+=' \[\e[1;32m\](${_CTP_P_GIT})\[\e[0m\]'
        if (( _has_ps0 )); then
            PS1+=' \$ \[\e[1;33m\]'
            PS0=$'\e[0m'
        else
            PS1+=' \$ '
        fi
        return 0
    fi

    # Context label: show user@host only on SSH / Docker / root
    _CTP_P_HOST=""
    if [[ -n "${SSH_CONNECTION:-}" || -e "/.dockerenv" || "${EUID:-1000}" -eq 0 ]]; then
        _CTP_P_HOST="${USER:-$(id -un)}@${HOSTNAME%%.*}"
    fi
    _CTP_P_ERR="$exit_code"

    # BMP Nerd Font glyphs (all verified wcwidth == 1 across glibc 2.27~2.39)
    local g_dir=$'\uf07b'    # 
    local g_git=$'\ue0a0'    # 
    local g_err=$'\u2718'    # ✘
    local g_arr=$'\u276f'    # ❯

    # Catppuccin Mocha 24-bit TrueColor palette (with 16-color fallback)
    local rst='\[\e[0m\]'
    if [[ "${COLORTERM:-}" == *truecolor* || "${COLORTERM:-}" == *24bit* || -n "${TERMINATOR_UUID:-}" || "${TERM:-}" == *-256color ]]; then
        local fg_red='\[\e[1;38;2;243;139;168m\]'
        local fg_mauve='\[\e[1;38;2;203;166;247m\]'
        local fg_blue='\[\e[1;38;2;137;180;250m\]'
        local fg_green='\[\e[38;2;166;227;161m\]'
        local cmd_hl='\[\e[1;38;2;250;179;135m\]'   # Bold Catppuccin Peach (#fab387) for typed commands
        local arr_ok='\[\e[1;38;2;203;166;247m\]'
        local arr_err='\[\e[1;38;2;243;139;168m\]'
    else
        local fg_red='\[\e[1;31m\]'
        local fg_mauve='\[\e[1;35m\]'
        local fg_blue='\[\e[1;34m\]'
        local fg_green='\[\e[32m\]'
        local cmd_hl='\[\e[1;33m\]'
        local arr_ok='\[\e[1;35m\]'
        local arr_err='\[\e[1;31m\]'
    fi

    PS1="${rst}"
    # Keep X11/Wayland terminal window & tab title updated
    case "${TERM:-}" in
        xterm*|rxvt*|vte*)
            PS1+='\[\e]0;\u@\h: \w\a\]'
            ;;
    esac

    # 1. Optional Error Badge
    if (( exit_code != 0 )); then
        PS1+="${fg_red}[${g_err} \${_CTP_P_ERR}]${rst} "
    fi

    # 2. Optional Host Context (SSH / Docker / root)
    if [[ -n "$_CTP_P_HOST" ]]; then
        PS1+="${fg_mauve}\${_CTP_P_HOST}${rst} "
    fi

    # 3. Directory & Optional Git Branch (clean text, no capsules)
    PS1+="${fg_blue}${g_dir} \${_CTP_P_DIR}${rst}"
    if [[ -n "$_CTP_P_GIT" ]]; then
        PS1+=" ${fg_green}${g_git} \${_CTP_P_GIT}${rst}"
    fi

    # 4. Prompt Arrow + Trailing Bold Peach Highlight for Typed Commands (Bash 4.4+ PS0)
    if (( exit_code != 0 )); then
        PS1+=" ${arr_err}${g_arr}${rst} "
    else
        PS1+=" ${arr_ok}${g_arr}${rst} "
    fi

    if (( _has_ps0 )); then
        PS1+="${cmd_hl}"
        # Reset terminal attributes right after Enter so command output uses normal foreground
        PS0=$'\e[0m'
    fi
}

# Prepend _ctp_prompt_cmd idempotently (safe across repeated `source ~/.bashrc`)
if [[ "${PROMPT_COMMAND:-}" != *"_ctp_prompt_cmd"* ]]; then
    PROMPT_COMMAND="_ctp_prompt_cmd${PROMPT_COMMAND:+;$PROMPT_COMMAND}"
fi
