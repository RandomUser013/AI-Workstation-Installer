#!/usr/bin/env bash
###############################################################################
# lib/mcp.sh
# Phase 3: Install and configure Model Context Protocol (MCP) servers.
#
# Servers: filesystem, memory, fetch, git
# Config targets: ~/.claude/settings.json (mcpServers), OpenJarvis config.toml
###############################################################################

readonly _MCP_NODE_PATH_FILE="${AI_CONFIGS}/mcp/node-path"

###############################################################################
# install_mcp
# Public entry point — menu item 11. Presents a sub-menu.
###############################################################################
install_mcp() {
    while true; do
        section_header "Install / Configure MCP Servers"

        printf "  ${C_BOLD}1${C_RESET}  Filesystem server\n"
        printf "  ${C_BOLD}2${C_RESET}  Memory server\n"
        printf "  ${C_BOLD}3${C_RESET}  Fetch server\n"
        printf "  ${C_BOLD}4${C_RESET}  Git server\n"
        printf "  ${C_BOLD}5${C_RESET}  All servers + Claude Code config + OpenJarvis wiring\n"
        printf "  ${C_BOLD}0${C_RESET}  Back\n"
        printf "\n"
        printf "${C_BOLD}Selection:${C_RESET} "
        read -r _MCP_SEL

        case "${_MCP_SEL}" in
            1) install_mcp_filesystem ; pause ;;
            2) install_mcp_memory     ; pause ;;
            3) install_mcp_fetch      ; pause ;;
            4) install_mcp_git        ; pause ;;
            5) _install_all_mcp       ; pause ;;
            0) return 0 ;;
            *) warn "Invalid selection"; sleep 1 ;;
        esac
    done
}

_install_all_mcp() {
    section_header "Install All MCP Servers"
    install_mcp_filesystem
    printf "\n"
    install_mcp_memory
    printf "\n"
    install_mcp_fetch
    printf "\n"
    install_mcp_git
    printf "\n"
    _write_mcp_claude_config
    printf "\n"
    _write_mcp_openjarvis
    printf "\n"
    ok "All MCP servers installed and configured"
    info "Restart Claude Code for mcpServers config to take effect"
}

###############################################################################
# install_mcp_filesystem
###############################################################################
install_mcp_filesystem() {
    section_header "MCP Filesystem Server"

    if ! command_exists npm; then
        fail "npm not found — run step 5 (Node / NVM) first"
        return 1
    fi

    if npm list -g @modelcontextprotocol/server-filesystem >/dev/null 2>&1; then
        ok "@modelcontextprotocol/server-filesystem already installed"
        return 0
    fi

    run_step "Installing @modelcontextprotocol/server-filesystem" \
        npm install -g @modelcontextprotocol/server-filesystem
}

###############################################################################
# install_mcp_memory
# Also resolves the absolute node path and writes it for launchd use.
###############################################################################
install_mcp_memory() {
    section_header "MCP Memory Server"

    if ! command_exists npm; then
        fail "npm not found — run step 5 (Node / NVM) first"
        return 1
    fi

    if npm list -g @modelcontextprotocol/server-memory >/dev/null 2>&1; then
        ok "@modelcontextprotocol/server-memory already installed"
    else
        run_step "Installing @modelcontextprotocol/server-memory" \
            npm install -g @modelcontextprotocol/server-memory
    fi

    # Resolve and store absolute node path for launchd plist (finding I + P)
    local node_bin
    node_bin="$(command -v node 2>/dev/null || echo "")"
    if [[ -n "${node_bin}" ]]; then
        ensure_dir "${AI_CONFIGS}/mcp"
        printf '%s\n' "${node_bin}" > "${_MCP_NODE_PATH_FILE}"
        ok "Node path stored: ${node_bin}"
    else
        warn "node binary not found — mcp-memory LaunchAgent may not start correctly"
    fi
}

###############################################################################
# install_mcp_fetch
###############################################################################
install_mcp_fetch() {
    section_header "MCP Fetch Server"

    if ! command_exists npm; then
        fail "npm not found — run step 5 (Node / NVM) first"
        return 1
    fi

    if npm list -g @modelcontextprotocol/server-fetch >/dev/null 2>&1; then
        ok "@modelcontextprotocol/server-fetch already installed"
        return 0
    fi

    run_step "Installing @modelcontextprotocol/server-fetch" \
        npm install -g @modelcontextprotocol/server-fetch
}

###############################################################################
# install_mcp_git
###############################################################################
install_mcp_git() {
    section_header "MCP Git Server"

    if ! command_exists uv; then
        fail "uv not found — run step 4 (Python / pyenv) first"
        return 1
    fi

    if uv tool list 2>/dev/null | grep -q 'mcp-server-git'; then
        ok "mcp-server-git already installed"
        return 0
    fi

    run_step "Installing mcp-server-git" \
        uv tool install mcp-server-git
}

###############################################################################
# _write_mcp_claude_config
# Merges mcpServers block into ~/.claude/settings.json via jq.
# Paths are expanded at heredoc time — not stored as literal strings (finding C).
###############################################################################
_write_mcp_claude_config() {
    local settings_file="${HOME}/.claude/settings.json"

    if [[ ! -f "${settings_file}" ]]; then
        warn "~/.claude/settings.json not found — run 'Install Claude Code' first"
        return 1
    fi

    if ! command_exists jq; then
        warn "jq not found — cannot merge mcpServers config; leaving unchanged"
        info "Manually add mcpServers to ${settings_file}"
        return 1
    fi

    local mcp_block
    mcp_block="$(cat <<EOF
{
  "mcpServers": {
    "filesystem": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-filesystem",
               "${AI_HOME}", "${HOME}/Documents", "${HOME}/Projects"]
    },
    "memory": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-memory"]
    },
    "fetch": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-fetch"]
    },
    "git": {
      "command": "uvx",
      "args": ["mcp-server-git"]
    }
  }
}
EOF
)"

    local merged
    merged="$(jq -s '
        .[0] as $existing |
        .[1] as $new |
        $existing | .mcpServers = (($existing.mcpServers // {}) + $new.mcpServers)
    ' "${settings_file}" - <<< "${mcp_block}")" || {
        warn "jq merge failed — settings.json left unchanged"
        return 1
    }

    printf '%s\n' "${merged}" > "${settings_file}"
    ok "Merged mcpServers into ${settings_file}"

    # Keep AI_CONFIGS backup in sync
    ensure_dir "${AI_CONFIGS}/claude-code"
    cp "${settings_file}" "${AI_CONFIGS}/claude-code/settings.json"
    ok "Backup updated at ${AI_CONFIGS}/claude-code/settings.json"
}

###############################################################################
# _write_mcp_openjarvis
# Appends [mcp] block to OpenJarvis config.toml.
# Idempotent — skips if [mcp] section already present (finding K).
###############################################################################
_write_mcp_openjarvis() {
    local config_file="${AI_CONFIGS}/openjarvis/config.toml"

    if [[ ! -f "${config_file}" ]]; then
        warn "OpenJarvis config not found at ${config_file} — run 'Install OpenJarvis' first"
        return 1
    fi

    if grep -q '^\[mcp\]' "${config_file}" 2>/dev/null; then
        ok "OpenJarvis MCP config already present — skipping"
        return 0
    fi

    cat >> "${config_file}" <<EOF

[mcp]
enabled = true
servers = ["filesystem"]

[mcp.filesystem]
command = "npx"
args = ["-y", "@modelcontextprotocol/server-filesystem", "${HOME}/Documents", "${HOME}/Projects"]
EOF

    ok "Appended [mcp] block to ${config_file}"
    info "Define automation workflows in ${HOME}/.openjarvis/workflows/"
}

###############################################################################
# Verify helpers — used by doctor.sh
###############################################################################
verify_mcp_filesystem() {
    npm list -g @modelcontextprotocol/server-filesystem >/dev/null 2>&1 || return 1
}

verify_mcp_memory() {
    npm list -g @modelcontextprotocol/server-memory >/dev/null 2>&1 || return 1
}

verify_mcp_fetch() {
    npm list -g @modelcontextprotocol/server-fetch >/dev/null 2>&1 || return 1
}

verify_mcp_git() {
    uv tool list 2>/dev/null | grep -q 'mcp-server-git' || return 1
}

verify_mcp_claude_config() {
    local settings="${HOME}/.claude/settings.json"
    [[ -f "${settings}" ]] || return 1
    grep -q '"mcpServers"' "${settings}" 2>/dev/null || return 1
}

verify_mcp_openjarvis() {
    local config="${AI_CONFIGS}/openjarvis/config.toml"
    [[ -f "${config}" ]] || return 1
    grep -q '^\[mcp\]' "${config}" 2>/dev/null || return 1
}
