#!/usr/bin/env bash
###############################################################################
# lib/runtime.sh
# Installs AI inference runtimes: llama.cpp (via brew), Unsloth Studio
# (official curl installer), and writes the LiteLLM config template.
###############################################################################

# _LITELLM_CONFIG: alias for shared LITELLM_CONFIG from common.sh
readonly _LITELLM_CONFIG="${LITELLM_CONFIG}"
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
    _upgrade_litellm_config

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
# Uses slot-derived model names so client configs match from the start.
###############################################################################
_ensure_litellm_config() {
    ensure_dir "${AI_CONFIGS}/litellm"

    if [[ -f "${_LITELLM_CONFIG}" ]]; then
        ok "LiteLLM config already exists at ${_LITELLM_CONFIG}"
        return 0
    fi

    # ponytail: slot order is assumed (slot 1 = MLX, slot 2 = GGUF); update if _model_slots changes
    local mlx_model gguf_model
    mlx_model="$(  _model_slots | head -1  | cut -d'|' -f1)"
    gguf_model="$( _model_slots | sed -n '2p' | cut -d'|' -f1)"
    mlx_model="${mlx_model:-gemma-4-12b}"
    gguf_model="${gguf_model:-qwen3.6-27b}"

    cat > "${_LITELLM_CONFIG}" <<EOF
# LiteLLM Proxy Configuration
# Edit model names and ports to match your actual setup.
# Docs: https://docs.litellm.ai/docs/proxy/configs

model_list:
  # --- Unsloth Studio (primary runtime) ---
  - model_name: ${mlx_model}
    litellm_params:
      model: openai/${mlx_model}
      api_base: http://localhost:8888/v1
      api_key: "dummy"

  # --- llama-server (reference / fallback) ---
  - model_name: ${gguf_model}
    litellm_params:
      model: openai/${gguf_model}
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
    info "Edit ${_LITELLM_CONFIG} to adjust model names or add backends"
}

###############################################################################
# _upgrade_litellm_config
# Migrates an existing Phase 1 config.yaml to the Phase 3 config-driven routing
# template (adds router_settings fallback chain, named model slots).
# Idempotent — skips if router_settings already present.
# Preserves the user's master_key if it was changed from the default.
###############################################################################
_upgrade_litellm_config() {
    if [[ ! -f "${_LITELLM_CONFIG}" ]]; then
        return 0  # _ensure_litellm_config hasn't run yet; nothing to upgrade
    fi

    if grep -q 'router_settings' "${_LITELLM_CONFIG}" 2>/dev/null; then
        ok "LiteLLM config already has router_settings — skipping upgrade"
        return 0
    fi

    # Resolve model names from slot definitions (slot 1 = MLX, slot 2 = GGUF)
    local mlx_model gguf_model
    mlx_model="$(  _model_slots | head -1 | cut -d'|' -f1)"
    gguf_model="$( _model_slots | sed -n '2p' | cut -d'|' -f1)"
    mlx_model="${mlx_model:-gemma-4-12b}"
    gguf_model="${gguf_model:-qwen3.6-27b}"

    # Preserve any custom master_key the user already set
    local master_key
    master_key="$(grep -E '^\s*master_key:' "${_LITELLM_CONFIG}" | \
                  sed 's/.*master_key:[[:space:]]*//' | tr -d '"'"'" | head -1)"
    master_key="${master_key:-sk-local-change-me}"

    # Back up existing config
    cp "${_LITELLM_CONFIG}" "${_LITELLM_CONFIG}.bak"
    ok "Backed up existing LiteLLM config to ${_LITELLM_CONFIG}.bak"

    cat > "${_LITELLM_CONFIG}" <<EOF
# LiteLLM Proxy Configuration — Phase 3 config-driven routing
# Edit model names and ports to match your actual setup.
# Docs: https://docs.litellm.ai/docs/proxy/configs

router_settings:
  fallback_models: ["${gguf_model}"]   # used if MLX backend (port 8888) fails
  num_retries: 2
  timeout: 30

model_list:
  # --- MLX / Unsloth Studio (primary runtime, port 8888) ---
  - model_name: ${mlx_model}
    litellm_params:
      model: openai/${mlx_model}
      api_base: http://localhost:8888/v1
      api_key: "dummy"

  # --- llama-server (GGUF / fallback, port 8080) ---
  - model_name: ${gguf_model}
    litellm_params:
      model: openai/${gguf_model}
      api_base: http://localhost:8080/v1
      api_key: "dummy"

  # --- Cloud fallback (optional — requires ANTHROPIC_API_KEY env var) ---
  # - model_name: claude-opus
  #   litellm_params:
  #     model: anthropic/claude-opus-4-5
  #     api_key: os.environ/ANTHROPIC_API_KEY

general_settings:
  master_key: "${master_key}"

litellm_settings:
  drop_params: true
  set_verbose: false
EOF

    ok "Upgraded LiteLLM config with routing (${mlx_model} → fallback ${gguf_model})"
    info "Edit ${_LITELLM_CONFIG} to adjust model names or add backends"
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

verify_litellm_routing() {
    [[ -f "${_LITELLM_CONFIG}" ]] || return 1
    grep -q 'router_settings' "${_LITELLM_CONFIG}" 2>/dev/null || return 1
}
