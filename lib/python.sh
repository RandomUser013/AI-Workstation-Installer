#!/usr/bin/env bash
###############################################################################
# lib/python.sh
# Installs pyenv, pins Python 3.12, creates ~/AI/runtimes/mlx venv with
# mlx-lm + huggingface_hub, and installs LiteLLM via uv tool.
###############################################################################

readonly _MLX_VENV="${AI_RUNTIMES}/mlx"

###############################################################################
# install_python
# Public entry point — menu item 4.
###############################################################################
install_python() {
    section_header "Install Python / pyenv"

    _ensure_pyenv
    _ensure_python_version
    _ensure_mlx_venv
    _ensure_litellm

    printf "\n"
    ok "Python setup complete"
}

###############################################################################
# _ensure_pyenv
###############################################################################
_ensure_pyenv() {
    if command_exists pyenv; then
        ok "pyenv already installed ($(pyenv --version))"
        return 0
    fi

    if ! command_exists brew; then
        fail "Homebrew not found — run step 3 first"
        return 1
    fi

    run_step "Installing pyenv via Homebrew" brew install pyenv

    # Make pyenv available in this session
    export PYENV_ROOT="${HOME}/.pyenv"
    export PATH="${PYENV_ROOT}/bin:${PATH}"
    eval "$(pyenv init -)" 2>/dev/null || true

    ok "pyenv installed"
}

###############################################################################
# _ensure_python_version
###############################################################################
_ensure_python_version() {
    if ! command_exists pyenv; then
        warn "pyenv not available — skipping Python ${PYTHON_VERSION} install"
        return 1
    fi

    # Check if already installed
    if pyenv versions --bare 2>/dev/null | grep -q "^${PYTHON_VERSION}"; then
        ok "Python ${PYTHON_VERSION} already installed via pyenv"
    else
        run_step_visible "Install Python ${PYTHON_VERSION}" \
            pyenv install "${PYTHON_VERSION}"
    fi

    # Set as global default if not already
    local current
    current="$(pyenv global 2>/dev/null)"
    if [[ "$current" != "${PYTHON_VERSION}"* ]]; then
        pyenv global "${PYTHON_VERSION}"
        ok "Set Python ${PYTHON_VERSION} as pyenv global"
    else
        ok "Python ${PYTHON_VERSION} already set as global"
    fi
}

###############################################################################
# _ensure_mlx_venv
# Creates ~/AI/runtimes/mlx as a dedicated Python venv for MLX work.
###############################################################################
_ensure_mlx_venv() {
    if ! command_exists uv; then
        warn "uv not found — run step 3 first"
        return 1
    fi

    ensure_dir "${AI_RUNTIMES}"

    if [[ -f "${_MLX_VENV}/bin/python" ]]; then
        ok "MLX venv already exists at ${_MLX_VENV}"
    else
        run_step "Creating MLX venv at ${_MLX_VENV}" \
            uv venv --python "${PYTHON_VERSION}" "${_MLX_VENV}"
    fi

    # Install / upgrade packages in the venv
    local pip="${_MLX_VENV}/bin/pip"

    _venv_install "mlx"              "${_MLX_VENV}" mlx
    _venv_install "mlx-lm"           "${_MLX_VENV}" mlx-lm
    _venv_install "huggingface-hub"  "${_MLX_VENV}" "huggingface_hub[cli]"

    ok "MLX venv packages up to date"
}

# _venv_install <label> <venv_path> <package>
_venv_install() {
    local label="$1" venv="$2" pkg="$3"
    if "${venv}/bin/python" -c "import ${label//-/_}" 2>/dev/null; then
        ok "${label} already installed"
    else
        run_step "Installing ${label}" \
            uv pip install --python "${venv}/bin/python" "${pkg}"
    fi
}

###############################################################################
# _ensure_litellm
# Installs LiteLLM proxy as an isolated uv tool (not inside the MLX venv).
###############################################################################
_ensure_litellm() {
    if ! command_exists uv; then
        warn "uv not found — skipping LiteLLM install"
        return 1
    fi

    if command_exists litellm; then
        ok "LiteLLM already installed ($(litellm --version 2>/dev/null || echo 'version unknown'))"
        return 0
    fi

    run_step_visible "Installing LiteLLM" \
        uv tool install 'litellm[proxy]'

    ok "LiteLLM installed"
}

###############################################################################
# Verify helpers for doctor.sh
###############################################################################
verify_pyenv() {
    command_exists pyenv || return 1
}

verify_python_version() {
    command_exists pyenv || return 1
    pyenv versions --bare 2>/dev/null | grep -q "^${PYTHON_VERSION}" || return 1
}

verify_mlx_lm() {
    [[ -f "${_MLX_VENV}/bin/python" ]] || return 1
    "${_MLX_VENV}/bin/python" -c "import mlx_lm" 2>/dev/null || return 1
}

verify_litellm() {
    command_exists litellm || return 1
}
