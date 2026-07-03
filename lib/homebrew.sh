#!/usr/bin/env bash
###############################################################################
# lib/homebrew.sh
# Installs Homebrew, Xcode CLT, and the full Phase 1 package list.
###############################################################################

# Version managers — installed first so python.sh / node.sh can use them
readonly _BREW_VERSION_MANAGERS=(
    pyenv
    nvm
)

# Core dev / shell utilities (Linux-familiar toolset)
readonly _BREW_CORE=(
    git
    gh
    wget
    curl
    jq
    yq
    cmake
    ripgrep
    fd
    fzf
    htop
    btop
    tree
    watch
    tmux
)

# AI-specific binaries
readonly _BREW_AI=(
    llama.cpp
    uv
    huggingface-cli
    bun
)

###############################################################################
# install_homebrew_packages
# Public entry point — menu item 3.
###############################################################################
install_homebrew_packages() {
    section_header "Install Homebrew Packages"

    _ensure_xcode_clt
    _ensure_homebrew
    _brew_install_list "Version managers" "${_BREW_VERSION_MANAGERS[@]}"
    _brew_install_list "Core utilities"   "${_BREW_CORE[@]}"
    _brew_install_list "AI tooling"       "${_BREW_AI[@]}"

    printf "\n"
    ok "Homebrew packages complete"
}

###############################################################################
# _ensure_xcode_clt
###############################################################################
_ensure_xcode_clt() {
    if xcode-select -p >/dev/null 2>&1; then
        ok "Xcode Command Line Tools already installed"
        return 0
    fi

    info "Installing Xcode Command Line Tools..."
    info "A dialog may appear — click Install when prompted."
    xcode-select --install 2>/dev/null || true

    # Wait up to 5 minutes for the install to complete
    local elapsed=0
    while ! xcode-select -p >/dev/null 2>&1; do
        sleep 10
        (( elapsed += 10 ))
        if (( elapsed >= 300 )); then
            fail "Xcode CLT install timed out. Run 'xcode-select --install' manually."
            return 1
        fi
        printf "."
    done
    printf "\n"
    ok "Xcode Command Line Tools installed"
}

###############################################################################
# _ensure_homebrew
###############################################################################
_ensure_homebrew() {
    if command_exists brew; then
        ok "Homebrew already installed ($(brew --version | head -1))"
        run_step "brew update" brew update
        return 0
    fi

    info "Installing Homebrew..."
    run_step_visible "Homebrew install" \
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    # Add Homebrew to PATH for this session (Apple Silicon path)
    local brew_prefix
    if [[ -f /opt/homebrew/bin/brew ]]; then
        brew_prefix=/opt/homebrew
    else
        brew_prefix=/usr/local
    fi
    eval "$("${brew_prefix}/bin/brew" shellenv)"

    ok "Homebrew installed"

    if confirm_no "Disable Homebrew analytics?"; then
        brew analytics off
        ok "Analytics disabled"
    fi
}

###############################################################################
# _brew_install_list <label> <pkg> [<pkg>...]
# Installs each package if not already present.
###############################################################################
_brew_install_list() {
    local label="$1"; shift
    printf "\n  ${C_BOLD}%s${C_RESET}\n" "${label}"

    for pkg in "$@"; do
        if brew list --formula "$pkg" >/dev/null 2>&1; then
            ok "${pkg} already installed"
        else
            run_step "Installing ${pkg}" brew install "$pkg"
        fi
    done
}

###############################################################################
# verify_homebrew
# Used by doctor.sh.
###############################################################################
verify_homebrew() {
    command_exists brew || return 1
}

verify_xcode_clt() {
    xcode-select -p >/dev/null 2>&1 || return 1
}
