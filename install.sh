#!/usr/bin/env bash
###############################################################################
# AI Workstation Installer
#
# Interactive, idempotent installer for an Apple Silicon AI workstation.
# Covers Phases 1–3: runtimes, models, shell config, LaunchAgents,
# clients, MCP servers, symlinks, and benchmarks.
#
# Usage:
#   ./install.sh              # interactive menu
#   ./install.sh <command>    # run one step directly
#
# Commands:
#   workspace  shell  homebrew  python  node  runtimes  models  launchd  doctor  clients  mcp  symlinks  benchmark
###############################################################################

set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/lib"

###############################################################################
# Load libraries
###############################################################################
# shellcheck source=lib/common.sh
source "${LIB_DIR}/common.sh"
# shellcheck source=lib/ui.sh
source "${LIB_DIR}/ui.sh"
# shellcheck source=lib/filesystem.sh
source "${LIB_DIR}/filesystem.sh"
# shellcheck source=lib/shell.sh
source "${LIB_DIR}/shell.sh"
# shellcheck source=lib/homebrew.sh
source "${LIB_DIR}/homebrew.sh"
# shellcheck source=lib/python.sh
source "${LIB_DIR}/python.sh"
# shellcheck source=lib/node.sh
source "${LIB_DIR}/node.sh"
# shellcheck source=lib/runtime.sh
source "${LIB_DIR}/runtime.sh"
# shellcheck source=lib/models.sh
source "${LIB_DIR}/models.sh"
# shellcheck source=lib/launchd.sh
source "${LIB_DIR}/launchd.sh"
# shellcheck source=lib/doctor.sh
source "${LIB_DIR}/doctor.sh"
# shellcheck source=lib/clients.sh
source "${LIB_DIR}/clients.sh"
# shellcheck source=lib/mcp.sh
source "${LIB_DIR}/mcp.sh"
# shellcheck source=lib/symlinks.sh
source "${LIB_DIR}/symlinks.sh"
# shellcheck source=lib/benchmark.sh
source "${LIB_DIR}/benchmark.sh"

###############################################################################
# Startup
###############################################################################
init_installer

###############################################################################
# CLI dispatch — allow running a single step without the menu
###############################################################################
if [[ $# -gt 0 ]]; then
    case "$1" in
        workspace) create_workspace ;;
        shell)     configure_shell ;;
        homebrew)  install_homebrew_packages ;;
        python)    install_python ;;
        node)      install_node ;;
        runtimes)  install_runtimes ;;
        models)    install_models ;;
        launchd)   configure_launchagents ;;
        doctor)    run_doctor ;;
        clients)   install_clients   ;;
        mcp)       install_mcp        ;;
        symlinks)  install_symlinks   ;;
        benchmark) install_benchmark  ;;
        *)
            printf "Unknown command: %s\n" "$1" >&2
            printf "Usage: %s [workspace|shell|homebrew|python|node|runtimes|models|launchd|doctor|clients|mcp|symlinks|benchmark]\n" \
                "$(basename "$0")" >&2
            exit 1
            ;;
    esac
    exit 0
fi

###############################################################################
# Interactive menu loop
###############################################################################
while true; do
    clear
    draw_header
    draw_system_summary
    draw_menu

    read_menu_choice

    case "${MENU_SELECTION}" in
        1) create_workspace          ; pause ;;
        2) configure_shell           ; pause ;;
        3) install_homebrew_packages ; pause ;;
        4) install_python            ; pause ;;
        5) install_node              ; pause ;;
        6) install_runtimes          ; pause ;;
        7) install_models            ; pause ;;
        8) configure_launchagents    ; pause ;;
        9) run_doctor                ; pause ;;
        10) install_clients          ; pause ;;
        11) install_mcp               ; pause ;;
        12) install_symlinks          ; pause ;;
        13) install_benchmark         ; pause ;;
        0)
            printf "\n"
            ok "Goodbye!"
            printf "\n"
            exit 0
            ;;
        *)
            warn "Invalid selection — enter 0–13"
            sleep 1
            ;;
    esac
done
