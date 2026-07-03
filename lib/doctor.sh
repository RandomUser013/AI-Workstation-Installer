#!/usr/bin/env bash
###############################################################################
# lib/doctor.sh
# Smoke test for all installed components (Phase 1 + Phase 2 + Phase 3).
# Checks every component and prints a pass/fail table.
###############################################################################

###############################################################################
# run_doctor
# Public entry point — menu item 9.
###############################################################################
run_doctor() {
    section_header "Doctor — AI Workstation Smoke Test"

    _check_section "Prerequisites"
    _check "Xcode CLT"         verify_xcode_clt
    _check "Homebrew"          verify_homebrew
    _check "git"               command_exists git
    _check "uv"                command_exists uv
    _check "huggingface-cli"   command_exists huggingface-cli

    _check_section "Shell"
    _check "AI_HOME set in rc" verify_shell_config
    _check "AI_HOME/bin in PATH" _check_ai_bin_in_path

    _check_section "Workspace"
    _check "~/AI exists"       verify_workspace
    _check "~/AI git repo"     _check_workspace_git

    _check_section "Python / pyenv"
    _check "pyenv"             verify_pyenv
    _check "Python ${PYTHON_VERSION}" verify_python_version
    _check "mlx-lm (venv)"    verify_mlx_lm
    _check "LiteLLM"           verify_litellm

    _check_section "Node / NVM"
    _check "nvm"               verify_nvm
    _check "node"              verify_node

    _check_section "AI Runtimes"
    _check "llama-server"      verify_llama_server
    _check "Unsloth Studio"    verify_unsloth
    _check "LiteLLM config"    verify_litellm_config

    _check_section "Models"
    _check "MLX model present" verify_has_mlx_model
    _check "GGUF model present" verify_has_gguf_model

    _check_section "LaunchAgents"
    _check "Plist templates"   verify_launchd_configs
    _check_launchd_running

    _check_section "Clients"
    _check "Claude Code"                   verify_claude_code
    _check "Claude Code → LiteLLM"        verify_claude_code_litellm
    _check "LifeOS"                        verify_lifeos
    _check "OpenJarvis"                    verify_openjarvis
    _check "OpenCode"                      verify_opencode
    _check "Continue config (config.yaml)" verify_continue
    _check "Aider"                         verify_aider
    _check "LiteLLM reachable (port 4000)" verify_clients_reach_litellm
    _check "LiteLLM ≥1 model loaded"       verify_litellm_model_loaded
    _check "LiteLLM routing configured"    verify_litellm_routing

    _check_section "MCP Servers"
    _check "filesystem npm package"        verify_mcp_filesystem
    _check "memory npm package"            verify_mcp_memory
    _check "fetch npm package"             verify_mcp_fetch
    _check "git uv tool"                   verify_mcp_git
    _check "Claude Code mcpServers config" verify_mcp_claude_config
    _check "OpenJarvis MCP wired"          verify_mcp_openjarvis

    _check_section "Symlinks"
    _check "Symlink cleanup"               verify_symlinks

    _check_section "Benchmarks"
    _check "benchmark script installed"    verify_benchmark_script

    _doctor_summary
}

###############################################################################
# Internal helpers
###############################################################################

# Counters need to be visible outside _check — use globals
_DOCTOR_PASS=0
_DOCTOR_FAIL=0

_check_section() {
    printf "\n  ${C_BOLD}%s${C_RESET}\n" "$1"
}

_check() {
    local label="$1"; shift
    printf "    %-36s" "${label}"
    if "$@" 2>/dev/null; then
        printf "${C_GREEN}✓${C_RESET}\n"
        (( _DOCTOR_PASS += 1 ))
    else
        printf "${C_RED}✗${C_RESET}\n"
        (( _DOCTOR_FAIL += 1 ))
    fi
}

_check_ai_bin_in_path() {
    echo "$PATH" | grep -q "${AI_HOME}/bin"
}

_check_workspace_git() {
    [[ -d "${AI_HOME}/.git" ]]
}

_check_launchd_running() {
    local all_labels=()
    while IFS='|' read -r name label _rest; do
        all_labels+=("$label")
    done < <(_service_definitions)

    for label in "${all_labels[@]}"; do
        local short="${label##*.}"
        printf "    %-36s" "${short} (LaunchAgent)"
        if launchctl list "$label" >/dev/null 2>&1; then
            local pid
            pid="$(launchctl list "$label" 2>/dev/null | awk 'NR==2{print $1}')"
            if [[ -n "$pid" && "$pid" != "-" && "$pid" != "0" ]]; then
                printf "${C_GREEN}running${C_RESET} (PID %s)\n" "$pid"
            else
                printf "${C_YELLOW}loaded, not running${C_RESET}\n"
            fi
        else
            printf "${C_DIM}not loaded${C_RESET}\n"
        fi
    done
}

_doctor_summary() {
    printf "\n"
    divider
    printf "  ${C_BOLD}Results${C_RESET}   "
    printf "${C_GREEN}%d passed${C_RESET}  " "${_DOCTOR_PASS}"
    if (( _DOCTOR_FAIL > 0 )); then
        printf "${C_RED}%d failed${C_RESET}" "${_DOCTOR_FAIL}"
    else
        printf "${C_DIM}0 failed${C_RESET}"
    fi
    printf "\n\n"

    if (( _DOCTOR_FAIL == 0 )); then
        ok "All checks passed — workstation is healthy"
    else
        warn "${_DOCTOR_FAIL} item(s) need attention"
        info "Run the relevant installer steps to resolve failures"
    fi

    # Reset for next run
    _DOCTOR_PASS=0
    _DOCTOR_FAIL=0
}
