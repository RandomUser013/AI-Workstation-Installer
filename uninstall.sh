#!/usr/bin/env bash
###############################################################################
# uninstall.sh — Multi-tiered uninstaller for the AI Workstation.
#
# Provides granular removal from lightest (stop services) to full nuke.
# Supports --dry-run to preview without making changes.
#
# Usage:
#   bash uninstall.sh              # interactive menu
#   bash uninstall.sh --dry-run    # preview only
###############################################################################

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AI_HOME="${AI_HOME:-$HOME/AI}"
DRY_RUN=false

###############################################################################
# Color helpers
###############################################################################
if [[ -t 1 ]]; then
    C_BOLD='\033[1m'  C_GREEN='\033[32m'  C_YELLOW='\033[33m'
    C_RED='\033[31m'  C_DIM='\033[2m'     C_RESET='\033[0m'
else
    C_BOLD='' C_GREEN='' C_YELLOW='' C_RED='' C_DIM='' C_RESET=''
fi

ok()   { printf "  ${C_GREEN}✓${C_RESET} %s\n" "$*"; }
warn() { printf "  ${C_YELLOW}!${C_RESET} %s\n" "$*"; }
fail() { printf "  ${C_RED}✗${C_RESET} %s\n" "$*"; }
info() { printf "  ${C_DIM}→${C_RESET} %s\n" "$*"; }

_run() {
    if [[ "${DRY_RUN}" == "true" ]]; then
        info "[dry-run] $*"
    else
        "$@"
    fi
}

###############################################################################
# Parse args
###############################################################################
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        *) printf "Unknown arg: %s\n" "$arg" >&2; exit 1 ;;
    esac
done

###############################################################################
# Tier functions
###############################################################################

# Tier 1: Stop all LaunchAgent services
_tier_1_stop_services() {
    printf "\n${C_BOLD}Tier 1: Stop LaunchAgent services${C_RESET}\n"
    local labels=(
        ai.workstation.litellm
        ai.workstation.llama-server
        ai.workstation.unsloth
        ai.workstation.jarvis
        ai.workstation.mcp-memory
    )
    for label in "${labels[@]}"; do
        if launchctl list "$label" >/dev/null 2>&1; then
            _run launchctl bootout "gui/$(id -u)" "$label" 2>/dev/null || true
            ok "Stopped ${label}"
        else
            info "${label} not loaded — skipping"
        fi
    done
}

# Tier 2: Unload and remove LaunchAgent plists
_tier_2_remove_plists() {
    printf "\n${C_BOLD}Tier 2: Remove LaunchAgent plist files${C_RESET}\n"
    _tier_1_stop_services
    local plist_dir="${HOME}/Library/LaunchAgents"
    local config_dir="${AI_HOME}/configs/launchd"
    for dir in "${plist_dir}" "${config_dir}"; do
        for f in "${dir}"/ai.workstation.*.plist; do
            [[ -f "$f" ]] || continue
            _run rm -f "$f"
            ok "Removed ${f}"
        done
    done
}

# Tier 3: Remove client configs
_tier_3_remove_client_configs() {
    printf "\n${C_BOLD}Tier 3: Remove client configurations${C_RESET}\n"
    local configs=(
        "${HOME}/.claude/settings.json"
        "${HOME}/.openjarvis/config.toml"
        "${HOME}/.config/opencode/opencode.json"
        "${HOME}/.continue/config.yaml"
        "${AI_HOME}/configs/aider/.aider.conf.yml"
    )
    for f in "${configs[@]}"; do
        if [[ -f "$f" ]]; then
            _run rm -f "$f"
            ok "Removed ${f}"
        fi
    done
}

# Tier 4: Uninstall MCP servers
_tier_4_remove_mcp() {
    printf "\n${C_BOLD}Tier 4: Uninstall MCP servers${C_RESET}\n"
    local npm_pkgs=(
        @modelcontextprotocol/server-filesystem
        @modelcontextprotocol/server-memory
        @modelcontextprotocol/server-fetch
    )
    for pkg in "${npm_pkgs[@]}"; do
        if command -v npm >/dev/null 2>&1 && npm list -g "$pkg" >/dev/null 2>&1; then
            _run npm uninstall -g "$pkg"
            ok "Uninstalled ${pkg}"
        fi
    done
    if command -v uv >/dev/null 2>&1 && uv tool list 2>/dev/null | grep -q 'mcp-server-git'; then
        _run uv tool uninstall mcp-server-git
        ok "Uninstalled mcp-server-git"
    fi
}

# Tier 5: Uninstall client apps
_tier_5_remove_clients() {
    printf "\n${C_BOLD}Tier 5: Uninstall client applications${C_RESET}\n"
    if command -v brew >/dev/null 2>&1; then
        for cask in claude-code; do
            if brew list --cask "$cask" >/dev/null 2>&1; then
                _run brew uninstall --cask "$cask"
                ok "Uninstalled ${cask}"
            fi
        done
    fi
    if command -v uv >/dev/null 2>&1; then
        for tool in aider-chat litellm; do
            if uv tool list 2>/dev/null | grep -q "$tool"; then
                _run uv tool uninstall "$tool"
                ok "Uninstalled ${tool}"
            fi
        done
    fi
    # OpenCode
    if command -v brew >/dev/null 2>&1 && brew list anomalyco/tap/opencode >/dev/null 2>&1; then
        _run brew uninstall anomalyco/tap/opencode
        ok "Uninstalled opencode"
    fi
}

# Tier 6: Undo symlink replacements
_tier_6_undo_symlinks() {
    printf "\n${C_BOLD}Tier 6: Undo symlink replacements${C_RESET}\n"
    local candidates=(
        "${HOME}/Library/Application Support/Unsloth|${AI_HOME}/models/unsloth-cache"
        "${HOME}/.openjarvis/data|${AI_HOME}/data/openjarvis"
    )
    for entry in "${candidates[@]}"; do
        local lib_path="${entry%%|*}"
        local ai_path="${entry##*|}"
        if [[ -L "${lib_path}" ]]; then
            _run rm -f "${lib_path}"
            if [[ -d "${ai_path}" ]]; then
                _run mv "${ai_path}" "${lib_path}"
                ok "Restored ${lib_path}"
            else
                ok "Removed symlink ${lib_path} (no data to restore)"
            fi
        fi
    done
}

# Tier 7: Remove shell rc modifications
_tier_7_remove_shell_config() {
    printf "\n${C_BOLD}Tier 7: Remove shell configuration${C_RESET}\n"
    local rc_files=("${HOME}/.zshrc" "${HOME}/.bash_profile")
    for rc in "${rc_files[@]}"; do
        [[ -f "$rc" ]] || continue
        if grep -q 'AI_HOME' "$rc"; then
            if [[ "${DRY_RUN}" == "true" ]]; then
                info "[dry-run] Would remove AI_HOME lines from ${rc}"
            else
                # Remove the AI_HOME block (between markers if present, or grep-based)
                local tmp="${rc}.uninstall.bak"
                cp "$rc" "$tmp"
                grep -v 'AI_HOME\|# >>> AI workstation\|# <<< AI workstation' "$rc" > "${rc}.tmp" || true
                mv "${rc}.tmp" "$rc"
                ok "Cleaned AI_HOME entries from ${rc} (backup: ${tmp})"
            fi
        fi
    done
}

# Tier 8: Remove ~/AI workspace
_tier_8_remove_workspace() {
    printf "\n${C_BOLD}Tier 8: Remove ~/AI workspace${C_RESET}\n"
    if [[ -d "${AI_HOME}" ]]; then
        local size
        size="$(du -sh "${AI_HOME}" 2>/dev/null | cut -f1 || echo "?")"
        warn "This will delete ${AI_HOME} (${size}), including all models and configs."
        printf "  Type 'DELETE' to confirm: "
        read -r confirm
        if [[ "${confirm}" == "DELETE" ]]; then
            _run rm -rf "${AI_HOME}"
            ok "Removed ${AI_HOME}"
        else
            warn "Skipped — ${AI_HOME} preserved"
        fi
    else
        info "${AI_HOME} does not exist"
    fi
}

###############################################################################
# Interactive menu
###############################################################################
_show_menu() {
    printf "\n${C_BOLD}AI Workstation Uninstaller${C_RESET}\n"
    if [[ "${DRY_RUN}" == "true" ]]; then
        printf "  ${C_YELLOW}DRY-RUN MODE — no changes will be made${C_RESET}\n"
    fi
    printf "\n"
    printf "  ${C_BOLD}1${C_RESET}  Stop LaunchAgent services\n"
    printf "  ${C_BOLD}2${C_RESET}  Remove LaunchAgent plists (includes 1)\n"
    printf "  ${C_BOLD}3${C_RESET}  Remove client configs\n"
    printf "  ${C_BOLD}4${C_RESET}  Uninstall MCP servers\n"
    printf "  ${C_BOLD}5${C_RESET}  Uninstall client apps\n"
    printf "  ${C_BOLD}6${C_RESET}  Undo symlink replacements\n"
    printf "  ${C_BOLD}7${C_RESET}  Remove shell config (AI_HOME from rc)\n"
    printf "  ${C_BOLD}8${C_RESET}  ${C_RED}Remove ~/AI workspace (DESTRUCTIVE)${C_RESET}\n"
    printf "  ${C_BOLD}a${C_RESET}  ${C_RED}All of the above (full uninstall)${C_RESET}\n"
    printf "  ${C_BOLD}0${C_RESET}  Quit\n"
    printf "\n"
    printf "${C_BOLD}Selection:${C_RESET} "
}

main() {
    while true; do
        _show_menu
        read -r sel

        case "${sel}" in
            1) _tier_1_stop_services ;;
            2) _tier_2_remove_plists ;;
            3) _tier_3_remove_client_configs ;;
            4) _tier_4_remove_mcp ;;
            5) _tier_5_remove_clients ;;
            6) _tier_6_undo_symlinks ;;
            7) _tier_7_remove_shell_config ;;
            8) _tier_8_remove_workspace ;;
            a)
                _tier_1_stop_services
                _tier_2_remove_plists
                _tier_3_remove_client_configs
                _tier_4_remove_mcp
                _tier_5_remove_clients
                _tier_6_undo_symlinks
                _tier_7_remove_shell_config
                _tier_8_remove_workspace
                printf "\n"
                ok "Full uninstall complete"
                exit 0
                ;;
            0)
                printf "\n"
                ok "Goodbye!"
                exit 0
                ;;
            *)
                warn "Invalid selection"
                sleep 1
                ;;
        esac

        printf "\n  Press Enter to continue..."
        read -r
    done
}

main
