#!/usr/bin/env bash
###############################################################################
# lib/ui.sh
# All terminal output lives here. Logic modules return 0/1 and never echo.
###############################################################################

###############################################################################
# Colors — disabled automatically when not a TTY
###############################################################################
if [[ -t 1 ]]; then
    C_RESET='\033[0m'
    C_BOLD='\033[1m'
    C_GREEN='\033[0;32m'
    C_YELLOW='\033[0;33m'
    C_RED='\033[0;31m'
    C_BLUE='\033[0;34m'
    C_CYAN='\033[0;36m'
    C_DIM='\033[2m'
else
    C_RESET=''; C_BOLD=''; C_GREEN=''; C_YELLOW=''
    C_RED=''; C_BLUE=''; C_CYAN=''; C_DIM=''
fi

###############################################################################
# Status helpers — used by all modules
###############################################################################
ok()   { printf "  ${C_GREEN}✓${C_RESET}  %s\n" "$*"; }
warn() { printf "  ${C_YELLOW}!${C_RESET}  %s\n" "$*"; }
fail() { printf "  ${C_RED}✗${C_RESET}  %s\n" "$*"; }
info() { printf "  ${C_BLUE}→${C_RESET}  %s\n" "$*"; }
dim()  { printf "${C_DIM}%s${C_RESET}\n" "$*"; }

###############################################################################
# Section divider
###############################################################################
divider() {
    printf "${C_DIM}%s${C_RESET}\n" \
        "────────────────────────────────────────────────────────"
}

###############################################################################
# draw_header
###############################################################################
draw_header() {
    printf "\n"
    printf "${C_BOLD}${C_CYAN}"
    printf "╔══════════════════════════════════════════════════════╗\n"
    printf "║         AI Workstation Installer  v%-17s║\n" "${INSTALLER_VERSION}"
    printf "╚══════════════════════════════════════════════════════╝"
    printf "${C_RESET}\n\n"
}

###############################################################################
# draw_system_summary
###############################################################################
draw_system_summary() {
    printf "${C_BOLD}System${C_RESET}\n"
    divider
    printf "  %-18s %s\n" "OS"      "${INSTALLER_OS:-unknown}"
    printf "  %-18s %s\n" "Chip"    "${INSTALLER_CHIP:-unknown}"
    printf "  %-18s %s GB\n" "Memory" "${INSTALLER_RAM_GB:-?}"
    printf "\n"

    printf "${C_BOLD}Workspace${C_RESET}\n"
    divider
    printf "  %-18s %s\n" "AI_HOME" "${AI_HOME}"
    if [[ -d "${AI_HOME}/.git" ]]; then
        printf "  %-18s %s\n" "Git" "$(ok_inline "initialized")"
    else
        printf "  %-18s %s\n" "Git" "$(fail_inline "not initialized")"
    fi
    printf "\n"

    printf "${C_BOLD}Shell${C_RESET}\n"
    divider
    printf "  %-18s %s\n" "Login shell"  "${USER_SHELL:-unknown}"
    if [[ -n "${USER_RC_FILE:-}" ]]; then
        printf "  %-18s %s\n" "RC file" "${USER_RC_FILE}"
    else
        printf "  %-18s %s\n" "RC file" "$(warn_inline "unsupported shell")"
    fi
    printf "\n"
}

# Inline variants that return a string (for embedding in printf)
ok_inline()   { printf "${C_GREEN}✓ %s${C_RESET}" "$*"; }
warn_inline() { printf "${C_YELLOW}! %s${C_RESET}" "$*"; }
fail_inline() { printf "${C_RED}✗ %s${C_RESET}" "$*"; }

###############################################################################
# draw_menu
###############################################################################
draw_menu() {
    printf "${C_BOLD}Menu${C_RESET}\n"
    divider
    printf "  ${C_BOLD}1${C_RESET}  Bootstrap Workspace\n"
    printf "  ${C_BOLD}2${C_RESET}  Configure Shell\n"
    printf "  ${C_BOLD}3${C_RESET}  Install Homebrew Packages\n"
    printf "  ${C_BOLD}4${C_RESET}  Install Python / pyenv\n"
    printf "  ${C_BOLD}5${C_RESET}  Install Node / NVM\n"
    printf "  ${C_BOLD}6${C_RESET}  Install AI Runtimes\n"
    printf "  ${C_BOLD}7${C_RESET}  Download Models\n"
    printf "  ${C_BOLD}8${C_RESET}  Configure LaunchAgents\n"
    printf "  ${C_BOLD}9${C_RESET}  Doctor\n"
    printf "  ${C_BOLD}10${C_RESET} Install / Configure Clients\n"
    printf "  ${C_BOLD}11${C_RESET} Install / Configure MCP Servers\n"
    printf "  ${C_BOLD}12${C_RESET} Symlink Cleanup\n"
    printf "  ${C_BOLD}13${C_RESET} Install Benchmark Script\n"
    printf "  ${C_BOLD}0${C_RESET}  Quit\n"
    printf "\n"
}

###############################################################################
# read_menu_choice — sets MENU_SELECTION
###############################################################################
read_menu_choice() {
    printf "${C_BOLD}Selection:${C_RESET} "
    read -r MENU_SELECTION
}

###############################################################################
# run_step <label> <command...>
# Runs a command, printing a labeled pass/fail line.
# Returns the command's exit code.
###############################################################################
run_step() {
    local label="$1"; shift
    printf "  %-42s" "${label}..."
    if "$@" >/dev/null 2>&1; then
        printf "${C_GREEN}done${C_RESET}\n"
        return 0
    else
        printf "${C_RED}FAILED${C_RESET}\n"
        return 1
    fi
}

# run_step_visible — like run_step but streams output (for long installs)
run_step_visible() {
    local label="$1"; shift
    printf "\n${C_BOLD}→ %s${C_RESET}\n" "${label}"
    divider
    "$@"
    local rc=$?
    divider
    if [[ $rc -eq 0 ]]; then
        ok "${label} complete"
    else
        fail "${label} failed (exit ${rc})"
    fi
    return $rc
}

###############################################################################
# pause — wait for Enter
###############################################################################
pause() {
    printf "\n${C_DIM}Press Enter to continue...${C_RESET}"
    read -r
}

###############################################################################
# confirm <prompt> — returns 0 for yes, 1 for no. Default yes.
###############################################################################
confirm() {
    local prompt="${1:-Continue?}"
    printf "  %s ${C_DIM}[Y/n]${C_RESET} " "${prompt}"
    read -r reply
    case "${reply:-Y}" in
        [Yy]*) return 0 ;;
        *)     return 1 ;;
    esac
}

###############################################################################
# confirm_no <prompt> — returns 0 for yes, 1 for no. Default NO.
###############################################################################
#confirm_no() {
#    local prompt="${1:-Continue?}"
#    printf "  %s ${C_DIM}[y/N]${C_RESET} " "${prompt}"
#    read -r reply
#    case "${reply:-N}" in
#        [Yy]*) return 0 ;;
#        *)     return 1 ;;
#    esac
#}

confirm_no() {
    local prompt="${1:-Continue?}"
    local reply

    printf "  %s ${C_DIM}[y/N]${C_RESET} " "$prompt" >/dev/tty
    read -r reply </dev/tty

    case "${reply:-N}" in
        [Yy]*) return 0 ;;
        *)     return 1 ;;
    esac
}

###############################################################################
# section_header <title>
###############################################################################
section_header() {
    printf "\n${C_BOLD}${C_CYAN}▸ %s${C_RESET}\n" "$*"
    divider
}
