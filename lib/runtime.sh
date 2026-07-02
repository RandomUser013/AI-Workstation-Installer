#!/usr/bin/env bash
###############################################################################
# lib/runtime.sh
# Installs AI inference runtimes: llama.cpp (via brew), Unsloth Studio
# (official curl installer), and writes the LiteLLM config template.
###############################################################################

readonly _LITELLM_CONFIG="${AI_CONFIGS}/litellm/config.yaml"
readonly _UNSLOTH_CMD="${HOME}/.local/bin/unsloth"

###############################################################################
# install_runtimes
# Public entry point — menu item 6.
###############################################################################
install_runtimes() {
    section_header "Install AI Runtimes"

    _ensure_llama_cpp
    _ensure_unsloth_studio
    _ensure_litellm_config

    printf "\n"
    ok "AI runtimes setup complete"
}

###############################################################################
# _ensure_llama_cpp
# llama.cpp is installed via Homebrew in step 3; here we just verify and
# surface a helpful message if it's missing.
###############################################################################
_ensure_llama_cpp() {
    if command_exists llama-server; then
        ok "llama.cpp (llama-server) available"
        return 0
    fi

    if command_exists brew && brew list --formula llama.cpp >/dev/null 2>&1; then
        # Installed but not on PATH — Homebrew may need shell restart
        warn "llama.cpp installed but llama-server not on PATH"
        info "Try: brew link llama.cpp  or open a new terminal"
        return 0
    fi

    if command_exists brew; then
        run_step "Installing llama.cpp" brew install llama.cpp
    else
        fail "Homebrew not found — run step 3 first, then rerun this step"
        return 1
    fi
}

###############################################################################
# _ensure_unsloth_studio
# Uses the official Unsloth one-line installer.
# Self-contained: manages its own Python via uv, does not touch pyenv.
###############################################################################
_ensure_unsloth_studio() {
    if _unsloth_installed; then
        ok "Unsloth Studio already installed"
        return 0
    fi

    info "Unsloth Studio installs via its own curl script."
    info "It manages an isolated Python env — separate from your pyenv setup."
    printf "\n"

    if ! confirm "Install Unsloth Studio now?"; then
        warn "Skipped — run this step again or install manually:"
        info "  curl -fsSL https://unsloth.ai/install.sh | sh"
        return 0
    fi

    run_step_visible "Installing Unsloth Studio" \
        bash -c "curl -fsSL https://unsloth.ai/install.sh | sh"

    if _unsloth_installed; then
        ok "Unsloth Studio installed"
        info "Launch with:  unsloth studio -H 0.0.0.0 -p 8888"
    else
        warn "Unsloth Studio installer ran — verify manually with: unsloth --version"
    fi
}

# _unsloth_installed — returns 0 if unsloth command is available
_unsloth_installed() {
    command_exists unsloth || [[ -x "${_UNSLOTH_CMD}" ]] || \
        [[ -x "${HOME}/.local/bin/unsloth" ]]
}

###############################################################################
# _ensure_litellm_config
# Writes a starter config.yaml for the LiteLLM proxy if one doesn't exist.
# Pre-wires Unsloth Studio (port 8888) and llama-server (port 8080).
###############################################################################
_ensure_litellm_config() {
    ensure_dir "${AI_CONFIGS}/litellm"

    if [[ -f "${_LITELLM_CONFIG}" ]]; then
        ok "LiteLLM config already exists at ${_LITELLM_CONFIG}"
        return 0
    fi

    cat > "${_LITELLM_CONFIG}" <<'EOF'
# LiteLLM Proxy Configuration
# Edit model names and ports to match your actual setup.
# Docs: https://docs.litellm.ai/docs/proxy/configs

model_list:
  # --- Unsloth Studio (primary runtime) ---
  - model_name: unsloth-active
    litellm_params:
      model: openai/unsloth-active
      api_base: http://localhost:8888/v1
      api_key: "dummy"

  # --- llama-server (reference / fallback) ---
  - model_name: llama-active
    litellm_params:
      model: openai/llama-active
      api_base: http://localhost:8080/v1
      api_key: "dummy"

  # --- Cloud fallback (optional — requires ANTHROPIC_API_KEY env var) ---
  # - model_name: claude-opus
  #   litellm_params:
  #     model: anthropic/claude-opus-4-5
  #     api_key: os.environ/ANTHROPIC_API_KEY

general_settings:
  # Master key for the proxy — change this before exposing to any network
  master_key: "sk-local-change-me"

litellm_settings:
  drop_params: true
  set_verbose: false
EOF

    ok "Created LiteLLM config at ${_LITELLM_CONFIG}"
    info "Edit ${_LITELLM_CONFIG} to match your actual model names"
}

###############################################################################
# Verify helpers for doctor.sh
###############################################################################
verify_llama_server() {
    command_exists llama-server || return 1
}

verify_unsloth() {
    _unsloth_installed || return 1
}

verify_litellm_config() {
    [[ -f "${_LITELLM_CONFIG}" ]] || return 1
}
