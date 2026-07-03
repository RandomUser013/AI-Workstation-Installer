#!/usr/bin/env bash
###############################################################################
# lib/node.sh
# Installs nvm (via Homebrew) and Node LTS.
###############################################################################

###############################################################################
# install_node
# Public entry point — menu item 5.
###############################################################################
install_node() {
    section_header "Install Node / NVM"

    _ensure_nvm
    _ensure_node_lts

    printf "\n"
    ok "Node setup complete"
}

###############################################################################
# _ensure_nvm
###############################################################################
_ensure_nvm() {
    # nvm is a shell function, not a binary — check for the script file
    local nvm_script
    nvm_script="$(_nvm_script_path)"

    if [[ -s "$nvm_script" ]]; then
        ok "nvm already installed"
        _load_nvm
        return 0
    fi

    if ! command_exists brew; then
        fail "Homebrew not found — run step 3 first"
        return 1
    fi

    run_step "Installing nvm via Homebrew" brew install nvm

    # Create NVM_DIR and load for this session
    export NVM_DIR="${HOME}/.nvm"
    ensure_dir "${NVM_DIR}"
    _load_nvm

    ok "nvm installed"
}

###############################################################################
# _ensure_node_lts
###############################################################################
_ensure_node_lts() {
    _load_nvm 2>/dev/null || true

    if ! command_exists nvm 2>/dev/null && ! type nvm >/dev/null 2>&1; then
        warn "nvm not available in this session — restart terminal after setup"
        info "Then run:  nvm install --lts && nvm alias default lts/*"
        return 0
    fi

    local nvm_script
    nvm_script="$(_nvm_script_path)"

    local current_node
    current_node="$(node --version 2>/dev/null || echo '')"

    if [[ -n "$current_node" ]]; then
        ok "Node ${current_node} already installed"
    else
        run_step_visible "Installing Node LTS" \
            bash -c "source \"${nvm_script}\" && nvm install --lts"
        ok "Node LTS installed"
    fi

    # Set default alias
    bash -c "source \"${nvm_script}\" 2>/dev/null; nvm alias default lts/* 2>/dev/null" || true
    ok "nvm default set to lts/*"
}

###############################################################################
# _nvm_script_path — echoes the path to nvm.sh regardless of brew prefix
###############################################################################
_nvm_script_path() {
    local prefix
    prefix="$(brew --prefix nvm 2>/dev/null)" && echo "${prefix}/nvm.sh" && return
    # Fallback to NVM_DIR
    echo "${NVM_DIR:-$HOME/.nvm}/nvm.sh"
}

###############################################################################
# _load_nvm — sources nvm into the current bash session
###############################################################################
_load_nvm() {
    local script
    script="$(_nvm_script_path)"
    [[ -s "$script" ]] || return 1
    # shellcheck source=/dev/null
    . "$script"
}

###############################################################################
# Verify helpers for doctor.sh
###############################################################################
verify_nvm() {
    local script
    script="$(_nvm_script_path)"
    [[ -s "$script" ]] || return 1
}

verify_node() {
    command_exists node || return 1
}
