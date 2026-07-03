#!/usr/bin/env bash
###############################################################################
# lib/clients.sh
# Phase 2: installs and configures AI client applications.
# All clients connect to the LiteLLM proxy at localhost:4000/v1.
#
# Apps: Claude Code, LifeOS, OpenJarvis, OpenCode, Continue, Aider
###############################################################################

# Aliases for shared declarations in common.sh
readonly _LITELLM_CONFIG_YAML="${LITELLM_CONFIG}"
readonly _DEFAULT_LITELLM_KEY="${DEFAULT_LITELLM_KEY}"

# Resolved at runtime by _resolve_litellm_key; used by all config writers.
_LITELLM_KEY=""

###############################################################################
# install_clients
# Public entry point — menu item 10. Presents a sub-menu.
###############################################################################
install_clients() {
    while true; do
        section_header "Install / Configure Clients"

        printf "  ${C_BOLD}1${C_RESET}  Claude Code\n"
        printf "  ${C_BOLD}2${C_RESET}  LifeOS\n"
        printf "  ${C_BOLD}3${C_RESET}  OpenJarvis\n"
        printf "  ${C_BOLD}4${C_RESET}  OpenCode\n"
        printf "  ${C_BOLD}5${C_RESET}  Continue\n"
        printf "  ${C_BOLD}6${C_RESET}  Aider\n"
        printf "  ${C_BOLD}7${C_RESET}  All clients (recommended order)\n"
        printf "  ${C_BOLD}0${C_RESET}  Back\n"
        printf "\n"
        printf "${C_BOLD}Selection:${C_RESET} "
        read -r _CLIENT_SEL

        case "${_CLIENT_SEL}" in
            1) install_claude_code  ; pause ;;
            2) install_lifeos       ; pause ;;
            3) install_openjarvis   ; pause ;;
            4) install_opencode     ; pause ;;
            5) install_continue     ; pause ;;
            6) install_aider        ; pause ;;
            7) _install_all_clients ; pause ;;
            0) return 0 ;;
            *) warn "Invalid selection"; sleep 1 ;;
        esac
    done
}

# _install_all_clients — enforces dependency order
_install_all_clients() {
    section_header "Install All Clients"

    _resolve_litellm_key || return 1

    install_claude_code
    printf "\n"
    install_lifeos
    printf "\n"
    install_openjarvis
    printf "\n"
    install_opencode
    printf "\n"
    install_continue
    printf "\n"
    install_aider

    printf "\n"
    ok "All clients installed"
}

###############################################################################
# _resolve_litellm_key
# Reads the LiteLLM master key from config.yaml. If it's still the default,
# prompts the user to change it. Sets _LITELLM_KEY for all config writers.
###############################################################################
_resolve_litellm_key() {
    if [[ -n "${_LITELLM_KEY}" ]]; then
        return 0
    fi

    local key="${_DEFAULT_LITELLM_KEY}"

    if [[ -f "${_LITELLM_CONFIG_YAML}" ]]; then
        local found
        found="$(grep -E '^\s*master_key:' "${_LITELLM_CONFIG_YAML}" | \
                 sed 's/.*master_key:[[:space:]]*//' | tr -d '"'"'" | head -1)"
        [[ -n "$found" ]] && key="$found"
    fi

    if [[ "$key" == "${_DEFAULT_LITELLM_KEY}" ]]; then
        printf "\n"
        warn "LiteLLM master key is still the default: ${_DEFAULT_LITELLM_KEY}"
        info "All client configs embed this key as their API key."
        warn "Change it in ${_LITELLM_CONFIG_YAML} before exposing to any network."
        printf "\n"
        printf "  Enter a new key, or press Enter to keep the default: "
        read -r _input_key
        if [[ -n "${_input_key}" ]]; then
            # Update the config file (sanitize for sed special chars)
            local _safe_key
            _safe_key="$(printf '%s' "${_input_key}" | sed 's/[&/\|]/\\&/g')"
            if command_exists sed; then
                sed -i.bak "s|master_key:.*|master_key: \"${_safe_key}\"|" \
                    "${_LITELLM_CONFIG_YAML}" && \
                    ok "Updated master_key in ${_LITELLM_CONFIG_YAML}"
            fi
            key="${_input_key}"
        else
            warn "Keeping default key — remember to change it later"
        fi
    fi

    _LITELLM_KEY="$key"
}

###############################################################################
# install_claude_code
###############################################################################
install_claude_code() {
    section_header "Install Claude Code"

    _resolve_litellm_key

    # Install
    if command_exists claude; then
        ok "Claude Code already installed ($(claude --version 2>/dev/null | head -1 || echo 'version unknown'))"
    else
        if ! command_exists brew; then
            fail "Homebrew not found — run step 3 first"
            return 1
        fi

        info "Install channel:"
        printf "  ${C_BOLD}1${C_RESET}  Stable cask  (brew install --cask claude-code)  [default]\n"
        printf "  ${C_BOLD}2${C_RESET}  Latest cask  (brew install --cask claude-code@latest)\n"
        printf "  ${C_BOLD}3${C_RESET}  Curl script  (curl install — always latest)\n"
        printf "\n"
        printf "  Channel [1]: "
        read -r _chan
        case "${_chan:-1}" in
            2) run_step_visible "Installing Claude Code (latest cask)" \
                   brew install --cask claude-code@latest ;;
            3)
                if confirm "Install via curl script?"; then
                    run_step_visible "Installing Claude Code (curl)" \
                        bash -c "curl -fsSL https://claude.ai/install.sh | bash"
                fi
                ;;
            *)
                run_step_visible "Installing Claude Code (stable cask)" \
                    brew install --cask claude-code
                ;;
        esac
    fi

    # Write / merge ~/.claude/settings.json
    _write_claude_code_settings

    # Post-install tips
    printf "\n"
    warn "NOTE: ANTHROPIC_BASE_URL points to LiteLLM (localhost:4000/v1)."
    info "Anthropic-specific features (computer use, extended thinking) require"
    info "  unsetting ANTHROPIC_BASE_URL or pointing Claude Code at Anthropic directly."
    printf "\n"
    info "Unsloth tip: when Claude Code drives Unsloth Studio directly, start Unsloth with:"
    info "  unsloth run --model <model> --disable-tools --reasoning off -p 8888"
    info "  (--disable-tools passes tool calls through to Claude Code instead of Unsloth)"

    ok "Claude Code setup complete"
}

_write_claude_code_settings() {
    local settings_dir="${HOME}/.claude"
    local settings_file="${settings_dir}/settings.json"
    local backup_file="${AI_CONFIGS}/claude-code/settings.json"

    ensure_dir "${settings_dir}"
    ensure_dir "${AI_CONFIGS}/claude-code"

    # Desired settings block
    local desired
    desired="$(cat <<EOF
{
  "env": {
    "ANTHROPIC_BASE_URL": "http://localhost:4000/v1",
    "CLAUDE_CODE_ATTRIBUTION_HEADER": "0",
    "CLAUDE_CODE_ENABLE_TELEMETRY": "0",
    "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1"
  },
  "autoUpdaterChannel": "stable"
}
EOF
)"

    if [[ ! -f "${settings_file}" ]]; then
        printf '%s\n' "${desired}" > "${settings_file}"
        ok "Created ${settings_file}"
    elif command_exists jq; then
        # Merge: deep-merge env keys, set autoUpdaterChannel — do not clobber other keys
        local merged
        merged="$(jq -s '
            .[0] as $existing |
            .[1] as $new |
            $existing
            | .env = (($existing.env // {}) + $new.env)
            | .autoUpdaterChannel = $new.autoUpdaterChannel
        ' "${settings_file}" - <<< "${desired}")" || {
            warn "jq merge failed — settings.json left unchanged"
            return 0
        }
        printf '%s\n' "${merged}" > "${settings_file}"
        ok "Merged settings into ${settings_file}"
    else
        warn "jq not found — cannot safely merge settings.json; leaving unchanged"
        info "Manually add to ${settings_file}:"
        printf '%s\n' "${desired}"
        return 0
    fi

    # Reference backup in ~/AI/configs/
    cp "${settings_file}" "${backup_file}"
    ok "Backup written to ${backup_file}"
}

###############################################################################
# install_lifeos
###############################################################################
install_lifeos() {
    section_header "Install LifeOS"

    # Prereq: Claude Code
    if ! command_exists claude; then
        fail "Claude Code is not installed — run 'Install Claude Code' first (option 1)"
        return 1
    fi
    ok "Claude Code present"

    # Prereq: Bun
    if ! command_exists bun; then
        fail "bun is not installed — run step 3 (Homebrew packages) first"
        return 1
    fi
    ok "bun present"

    # Idempotency: LifeOS installs into ~/.claude/
    if [[ -d "${HOME}/.claude/USER" ]]; then
        ok "LifeOS already installed (~/.claude/USER exists)"
    else
        info "LifeOS installs into ~/.claude/ (Claude Code's config directory)."
        if confirm "Install LifeOS now?"; then
            run_step_visible "Installing LifeOS" \
                bash -c "curl -fsSL https://ourlifeos.ai/install.sh | bash"
        else
            warn "Skipped — run later: curl -fsSL https://ourlifeos.ai/install.sh | bash"
            return 0
        fi
    fi

    printf "\n"
    ok "LifeOS installed"
    info "Next steps:"
    info "  1. Start Claude Code: claude"
    info "  2. Open http://localhost:31337 in your browser"
    info "  3. Run /interview inside Claude Code to populate your TELOS/USER profile"
}

###############################################################################
# install_openjarvis
###############################################################################
install_openjarvis() {
    section_header "Install OpenJarvis"

    _resolve_litellm_key

    # Install OpenJarvis first (it creates ~/.openjarvis/ with its own config)
    if command_exists jarvis; then
        ok "OpenJarvis already installed"
    else
        if confirm "Install OpenJarvis now?"; then
            run_step_visible "Installing OpenJarvis" \
                bash -c "curl -fsSL https://open-jarvis.github.io/OpenJarvis/install.sh | bash"
        else
            warn "Skipped — run later: curl -fsSL https://open-jarvis.github.io/OpenJarvis/install.sh | bash"
            return 0
        fi
    fi

    _write_openjarvis_config

    ok "OpenJarvis setup complete"
    info "LaunchAgent plist template for 'jarvis' was added in step 8 (Configure LaunchAgents)."
    info "To enable auto-start, run step 8 and opt-in to the jarvis service."
}

_write_openjarvis_config() {
    local config_dir="${HOME}/.openjarvis"
    local config_file="${config_dir}/config.toml"
    local ai_config_dir="${AI_CONFIGS}/openjarvis"
    local ai_config_file="${ai_config_dir}/config.toml"

    ensure_dir "${config_dir}"
    ensure_dir "${ai_config_dir}"

    # ponytail: slot order is assumed (slot 1 = MLX); update if _model_slots changes
    local _mlx_model
    _mlx_model="$(_model_slots | head -1 | cut -d'|' -f1)"
    _mlx_model="${_mlx_model:-gemma-4-12b}"

    local content
    content="$(cat <<EOF
[engine]
default = "litellm"

[engine.litellm]
api_base = "http://localhost:4000/v1"
default_model = "${_mlx_model}"
EOF
)"

    # Write the canonical copy in ~/AI/configs/
    printf '%s\n' "${content}" > "${ai_config_file}"
    ok "Written ${ai_config_file}"

    # Back up any existing config the OpenJarvis installer created
    if [[ -f "${config_file}" ]] && [[ ! -L "${config_file}" ]]; then
        mv "${config_file}" "${config_file}.bak"
        ok "Backed up existing config to ${config_file}.bak"
    fi

    # Symlink ~/AI/configs/openjarvis/config.toml → ~/.openjarvis/config.toml
    ln -sf "${ai_config_file}" "${config_file}"
    ok "Symlinked ${config_file} → ${ai_config_file}"
}

###############################################################################
# install_opencode
###############################################################################
install_opencode() {
    section_header "Install OpenCode"

    _resolve_litellm_key

    if command_exists opencode; then
        ok "OpenCode already installed ($(opencode --version 2>/dev/null | head -1 || echo 'version unknown'))"
    else
        if ! command_exists brew; then
            fail "Homebrew not found — run step 3 first"
            return 1
        fi
        run_step_visible "Installing OpenCode" \
            brew install anomalyco/tap/opencode
    fi

    _write_opencode_config

    ok "OpenCode setup complete"
}

_write_opencode_config() {
    local config_dir="${HOME}/.config/opencode"
    local config_file="${config_dir}/opencode.json"
    local ai_config_dir="${AI_CONFIGS}/opencode"
    local ai_config_file="${ai_config_dir}/opencode.json"

    ensure_dir "${config_dir}"
    ensure_dir "${ai_config_dir}"

    local content
    content="$(cat <<EOF
{
  "\$schema": "https://opencode.ai/config.json",
  "provider": {
    "litellm": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "LiteLLM (local)",
      "options": {
        "baseURL": "http://localhost:4000/v1",
        "apiKey": "${_LITELLM_KEY}"
      },
      "models": {
        "gemma-4-12b": { "name": "Gemma 4 12B" },
        "qwen3.6-27b": { "name": "Qwen 3.6 27B" }
      }
    }
  },
  "plugin": ["@dietrichgebert/ponytail"]
}
EOF
)"

    if [[ -f "${config_file}" ]]; then
        ok "opencode.json already exists — leaving unchanged"
        info "To reconfigure, delete ${config_file} and re-run this step"
    else
        printf '%s\n' "${content}" > "${config_file}"
        ok "Written ${config_file}"
        cp "${config_file}" "${ai_config_file}"
        ok "Backup written to ${ai_config_file}"
    fi

    printf "\n"
    info "Ponytail plugin is included in the OpenCode config."
    info "For Claude Code, add the plugin manually inside a Claude Code session:"
    printf "\n"
    printf "  ${C_BOLD}/plugin marketplace add DietrichGebert/ponytail${C_RESET}\n"
    printf "  ${C_BOLD}/plugin install ponytail@ponytail${C_RESET}\n"
    printf "\n"
    info "(Send these as two separate prompts in Claude Code)"
}

###############################################################################
# install_continue
###############################################################################
install_continue() {
    section_header "Install Continue"

    _resolve_litellm_key

    # VS Code extension install
    if command_exists code; then
        run_step "Installing Continue VS Code extension" \
            code --install-extension Continue.continue
    else
        warn "'code' CLI not found in PATH — cannot auto-install the extension"
        info "Install manually in VS Code: Extensions → search 'Continue' → Install"
        info "Or open VS Code and run: code --install-extension Continue.continue"
    fi

    _write_continue_config

    ok "Continue setup complete"
}

_write_continue_config() {
    local config_dir="${HOME}/.continue"
    local config_file="${config_dir}/config.yaml"
    local ai_config_dir="${AI_CONFIGS}/continue"
    local ai_config_file="${ai_config_dir}/config.yaml"

    ensure_dir "${config_dir}"
    ensure_dir "${ai_config_dir}"

    local content
    content="$(cat <<EOF
name: Local LiteLLM
version: 1.0.0
schema: v1
models:
  - name: gemma-4-12b (local)
    provider: openai
    model: gemma-4-12b
    apiBase: http://localhost:4000/v1
    apiKey: ${_LITELLM_KEY}
    roles: [chat, edit, apply]
  - name: qwen3.6-27b (local)
    provider: openai
    model: qwen3.6-27b
    apiBase: http://localhost:4000/v1
    apiKey: ${_LITELLM_KEY}
    roles: [chat, edit, apply]
EOF
)"

    if [[ -f "${config_file}" ]]; then
        ok "~/.continue/config.yaml already exists — leaving unchanged"
        warn "If model names have changed, delete ${config_file} and re-run this step"
    else
        printf '%s\n' "${content}" > "${config_file}"
        ok "Written ${config_file}"
    fi

    cp "${config_file}" "${ai_config_file}"
    ok "Backup written to ${ai_config_file}"
}

###############################################################################
# install_aider
###############################################################################
install_aider() {
    section_header "Install Aider"

    _resolve_litellm_key

    if command_exists aider; then
        ok "Aider already installed ($(aider --version 2>/dev/null | head -1 || echo 'version unknown'))"
    else
        if ! command_exists uv; then
            fail "uv not found — run step 3 first"
            return 1
        fi
        run_step_visible "Installing aider-chat" \
            uv tool install aider-chat
    fi

    _write_aider_config

    ok "Aider setup complete"
}

_write_aider_config() {
    local config_dir="${AI_CONFIGS}/aider"
    local config_file="${config_dir}/.aider.conf.yml"

    ensure_dir "${config_dir}"

    if [[ -f "${config_file}" ]]; then
        ok "Aider config already exists — leaving unchanged"
        warn "If model names have changed, delete ${config_file} and re-run this step"
        return 0
    fi

    cat > "${config_file}" <<EOF
# Aider configuration
# Docs: https://aider.chat/docs/config/aider_conf.html

model: openai/gemma-4-12b
openai-api-base: http://localhost:4000/v1
openai-api-key: ${_LITELLM_KEY}

# Uncomment for heavier coding tasks:
# model: openai/qwen3.6-27b
EOF

    ok "Written ${config_file}"
    info "Aider uses ~/AI/configs/aider/.aider.conf.yml as its config."
    info "Symlink or copy it to your project dirs as needed:"
    info "  ln -sf ${config_file} \${YOUR_PROJECT}/.aider.conf.yml"
}

###############################################################################
# Verify helpers — used by doctor.sh
###############################################################################

verify_claude_code() {
    command_exists claude || return 1
}

verify_claude_code_litellm() {
    local settings="${HOME}/.claude/settings.json"
    [[ -f "${settings}" ]] || return 1
    grep -q '"ANTHROPIC_BASE_URL"' "${settings}" || return 1
}

verify_lifeos() {
    [[ -d "${HOME}/.claude/USER" ]] || return 1
}

verify_openjarvis() {
    command_exists jarvis || return 1
}

verify_opencode() {
    command_exists opencode || return 1
}

verify_continue() {
    [[ -f "${HOME}/.continue/config.yaml" ]] || return 1
}

verify_aider() {
    command_exists aider || return 1
}

verify_clients_reach_litellm() {
    curl -sf --max-time 3 "http://localhost:4000/health" >/dev/null 2>&1 || return 1
}

verify_litellm_model_loaded() {
    local response
    response="$(curl -sf --max-time 5 "http://localhost:4000/v1/models" 2>/dev/null)" || return 1
    # Require at least one model "id" in the response
    printf '%s' "${response}" | grep -q '"id"' || return 1
}
