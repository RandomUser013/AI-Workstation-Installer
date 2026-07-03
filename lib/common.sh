#!/usr/bin/env bash
###############################################################################
# lib/common.sh
# Global variables, hardware detection, and low-level helpers.
# Sourced by install.sh before any other library.
###############################################################################

###############################################################################
# Installer version
###############################################################################
readonly INSTALLER_VERSION="0.1.0"

###############################################################################
# Workspace root — override with AI_HOME env var before running
###############################################################################
AI_HOME="${AI_HOME:-$HOME/AI}"

# Derived paths — all scripts reference these, never hardcode
AI_BIN="${AI_HOME}/bin"
AI_CONFIGS="${AI_HOME}/configs"
AI_MODELS="${AI_HOME}/models"
AI_RUNTIMES="${AI_HOME}/runtimes"
AI_LOGS="${AI_HOME}/logs"
AI_SCRIPTS="${AI_HOME}/scripts"
AI_DATA="${AI_HOME}/data"
AI_BENCHMARKS="${AI_HOME}/benchmarks"
AI_PROMPTS="${AI_HOME}/prompts"
AI_MCP="${AI_HOME}/mcp"
AI_SCRATCH="${AI_HOME}/scratch"

# Shared config paths — used by runtime.sh and clients.sh
readonly LITELLM_CONFIG="${AI_CONFIGS}/litellm/config.yaml"
readonly DEFAULT_LITELLM_KEY="sk-local-change-me"

###############################################################################
# Pinned versions
###############################################################################
PYTHON_VERSION="3.12"
NODE_VERSION="lts"   # resolved by nvm at install time

###############################################################################
# Hardware detection
###############################################################################
detect_hardware() {
    INSTALLER_OS="$(sw_vers -productName 2>/dev/null) $(sw_vers -productVersion 2>/dev/null)"
    INSTALLER_CHIP="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo 'Unknown')"
    # Unified memory in GB
    local mem_bytes
    mem_bytes="$(sysctl -n hw.memsize 2>/dev/null || echo 0)"
    INSTALLER_RAM_GB=$(( mem_bytes / 1024 / 1024 / 1024 ))
}

###############################################################################
# Shell detection — called once at startup, results stored in USER_SHELL /
# USER_RC_FILE for shell.sh and doctor.sh to consume.
###############################################################################
detect_shell() {
    USER_SHELL="$(basename "${SHELL:-}")"
    case "${USER_SHELL}" in
        zsh)  USER_RC_FILE="${HOME}/.zshrc" ;;
        bash) USER_RC_FILE="${HOME}/.bash_profile" ;;
        *)    USER_RC_FILE="" ;;   # unsupported — shell.sh will handle
    esac
}

###############################################################################
# Low-level helpers
###############################################################################

# ensure_dir <path>
# Creates directory if it doesn't exist. Returns 0 always.
ensure_dir() {
    local dir="$1"
    [[ -d "$dir" ]] || mkdir -p "$dir"
}

# command_exists <name>
# Returns 0 if command is on PATH.
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# rc_contains <file> <pattern>
# Returns 0 if file exists and contains pattern (grep -q).
rc_contains() {
    local file="$1" pattern="$2"
    [[ -f "$file" ]] && grep -q "$pattern" "$file"
}

###############################################################################
# Init — call once from install.sh
###############################################################################
init_installer() {
    detect_hardware
    detect_shell
}
