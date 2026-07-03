#!/usr/bin/env bash
###############################################################################
# lib/launchd.sh
# Generates LaunchAgent plist templates and manages launchctl load/unload.
#
# Philosophy (from install-guide-phase-1.md):
#   "Don't automate startup immediately. Run everything manually for a week."
#   All installs default to NO. Enable individually once you trust the service.
###############################################################################

readonly _LAUNCHD_CONFIG_DIR="${AI_CONFIGS}/launchd"
readonly _LAUNCHD_AGENTS_DIR="${HOME}/Library/LaunchAgents"

# Service definitions: NAME | LABEL | PROGRAM | ARGS | WORKING_DIR | LOG_SUFFIX
_service_definitions() {
    echo "litellm|ai.workstation.litellm|$(command -v litellm 2>/dev/null || echo litellm)|--config ${AI_CONFIGS}/litellm/config.yaml --port 4000|${AI_HOME}|litellm"
    # ponytail: llama-server needs a --model path; use generated launch script if it exists
    local _llama_script
    _llama_script="$(ls "${AI_SCRIPTS}"/llama-server-*.sh 2>/dev/null | head -1)"
    if [[ -n "${_llama_script}" ]]; then
        echo "llama-server|ai.workstation.llama-server|/usr/bin/env|bash ${_llama_script}|${AI_HOME}|llama-server"
    else
        echo "llama-server|ai.workstation.llama-server|$(command -v llama-server 2>/dev/null || echo llama-server)|--host 127.0.0.1 --port 8080|${AI_HOME}|llama-server"
    fi
    echo "unsloth|ai.workstation.unsloth|$(command -v unsloth 2>/dev/null || echo unsloth)|studio -H 0.0.0.0 -p 8888|${AI_HOME}|unsloth"
    echo "jarvis|ai.workstation.jarvis|$(command -v jarvis 2>/dev/null || echo jarvis)||${HOME}|jarvis"
    # mcp-memory: uses absolute node path stored by install_mcp_memory() (finding I + P)
    local _node_bin
    _node_bin="$(cat "${AI_CONFIGS}/mcp/node-path" 2>/dev/null || command -v node 2>/dev/null || echo node)"
    local _mem_pkg
    _mem_pkg="$(npm root -g 2>/dev/null)/@modelcontextprotocol/server-memory/dist/index.js"
    echo "mcp-memory|ai.workstation.mcp-memory|${_node_bin}|${_mem_pkg}|${AI_HOME}|mcp-memory"
}

###############################################################################
# configure_launchagents
# Public entry point — menu item 8.
###############################################################################
configure_launchagents() {
    section_header "Configure LaunchAgents"

    info "LaunchAgents allow services to start automatically after login."
    warn "Recommendation: run services manually for a week before enabling auto-start."
    printf "\n"

    info "Recommended startup order:"
    info "  1. litellm   2. llama-server   3. unsloth   4. jarvis   5. mcp-memory"
    printf "\n"

    ensure_dir "${_LAUNCHD_CONFIG_DIR}"
    ensure_dir "${_LAUNCHD_AGENTS_DIR}"
    ensure_dir "${AI_LOGS}"

    # Generate templates for all services
    while IFS='|' read -r name label program args workdir log_suffix; do
        _generate_plist "$name" "$label" "$program" "$args" "$workdir" "$log_suffix"
    done < <(_service_definitions)

    printf "\n"
    info "Plist templates written to ${_LAUNCHD_CONFIG_DIR}/"
    printf "\n"

    # Offer opt-in installation for each service
    while IFS='|' read -r name label program args workdir log_suffix; do
        _offer_install_service "$name" "$label"
    done < <(_service_definitions)

    printf "\n"
    ok "LaunchAgent configuration complete"
    _show_launchd_status
}

###############################################################################
# _generate_plist <name> <label> <program> <args> <workdir> <log_suffix>
###############################################################################
_generate_plist() {
    local name="$1" label="$2" program="$3" args="$4" workdir="$5" log_suffix="$6"
    local plist="${_LAUNCHD_CONFIG_DIR}/${label}.plist"

    [[ -f "$plist" ]] && { ok "Plist already exists: ${label}"; return 0; }

    # ponytail: args split on spaces — breaks if paths contain spaces; upgrade to pipe-delimited if needed
    local prog_args_xml=""
    read -r -a arg_array <<< "$args"
    for arg in "${arg_array[@]}"; do
        prog_args_xml+="        <string>${arg}</string>"$'\n'
    done

    # Build PATH dynamically — include AI_HOME/bin, pyenv shims, and node directory
    local _plist_path="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
    _plist_path="${AI_BIN}:${_plist_path}"
    [[ -d "${HOME}/.pyenv/shims" ]] && _plist_path="${HOME}/.pyenv/shims:${_plist_path}"
    local _node_dir
    _node_dir="$(dirname "$(command -v node 2>/dev/null)" 2>/dev/null)" && \
        [[ -n "${_node_dir}" && "${_node_dir}" != "." ]] && \
        _plist_path="${_node_dir}:${_plist_path}"

    cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${label}</string>

    <key>ProgramArguments</key>
    <array>
        <string>${program}</string>
${prog_args_xml}    </array>

    <key>WorkingDirectory</key>
    <string>${workdir}</string>

    <key>StandardOutPath</key>
    <string>${AI_LOGS}/${log_suffix}.log</string>

    <key>StandardErrorPath</key>
    <string>${AI_LOGS}/${log_suffix}.err.log</string>

    <!-- KeepAlive: restart if the process crashes -->
    <key>KeepAlive</key>
    <true/>

    <!-- RunAtLoad: set to true to start at login -->
    <key>RunAtLoad</key>
    <false/>

    <!-- Re-run step 8 after upgrading runtimes to refresh these paths -->
    <key>EnvironmentVariables</key>
    <dict>
        <key>AI_HOME</key>
        <string>${AI_HOME}</string>
        <key>PATH</key>
        <string>${_plist_path}</string>
    </dict>
</dict>
</plist>
EOF

    ok "Generated plist: ${label}"
}

###############################################################################
# _offer_install_service <name> <label>
# Asks whether to symlink the plist to ~/Library/LaunchAgents — default NO.
###############################################################################
_offer_install_service() {
    local name="$1" label="$2"
    local plist="${_LAUNCHD_CONFIG_DIR}/${label}.plist"
    local agent="${_LAUNCHD_AGENTS_DIR}/${label}.plist"

    if [[ -f "$agent" ]] || [[ -L "$agent" ]]; then
        ok "${name}: LaunchAgent already installed"
        return 0
    fi

    if confirm_no "Install ${name} as a LaunchAgent (auto-start at login)?"; then
        ln -sf "$plist" "$agent"
        launchctl load "$agent" 2>/dev/null || true
        ok "${name}: LaunchAgent installed and loaded"
    else
        info "${name}: skipped — to install later:"
        info "  ln -sf ${plist} ${agent}"
        info "  launchctl load ${agent}"
    fi
}

###############################################################################
# launchd_service_status <label>
# Prints running/stopped status for a service label.
###############################################################################
launchd_service_status() {
    local label="$1"
    if launchctl list "$label" >/dev/null 2>&1; then
        local pid
        pid="$(launchctl list "$label" 2>/dev/null | awk 'NR==2{print $1}')"
        if [[ -n "$pid" && "$pid" != "-" ]]; then
            ok_inline "running (PID ${pid})"
        else
            warn_inline "loaded, not running"
        fi
    else
        fail_inline "not loaded"
    fi
}

###############################################################################
# _show_launchd_status — summary table
###############################################################################
_show_launchd_status() {
    printf "\n${C_BOLD}LaunchAgent status${C_RESET}\n"
    divider
    while IFS='|' read -r name label program args workdir log_suffix; do
        printf "  %-20s %s\n" "${name}" "$(launchd_service_status "$label")"
    done < <(_service_definitions)
}

###############################################################################
# verify_launchd_configs — used by doctor.sh
# Returns 0 if plist templates exist (not whether they're loaded).
###############################################################################
verify_launchd_configs() {
    local count=0
    while IFS='|' read -r name label _rest; do
        [[ -f "${_LAUNCHD_CONFIG_DIR}/${label}.plist" ]] && (( count++ ))
    done < <(_service_definitions)
    (( count > 0 )) || return 1
}
