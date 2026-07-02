#!/usr/bin/env bash
###############################################################################
# lib/shell.sh
# Configures the user's shell rc file with AI_HOME, PATH, pyenv, and nvm.
# These scripts run under bash but write to the user's actual login shell rc.
###############################################################################

###############################################################################
# configure_shell
# Public entry point called from install.sh menu item 2.
###############################################################################
configure_shell() {
    section_header "Configure Shell"

    _show_shell_info

    # Determine which rc file to write
    local rc_file
    rc_file="$(_resolve_rc_file)" || return 1

    [[ -f "$rc_file" ]] || touch "$rc_file"

    printf "\n"
    _append_ai_home    "$rc_file"
    _append_ai_bin     "$rc_file"
    _append_pyenv_init "$rc_file"
    _append_nvm_init   "$rc_file"

    printf "\n"
    ok "Shell configuration complete"
    info "Run:  source ${rc_file}  (or open a new terminal)"
}

###############################################################################
# _show_shell_info
# Prints detected shell and asks user to confirm / override rc file path.
# Sets USER_RC_FILE to the confirmed path.
###############################################################################
_show_shell_info() {
    printf "  %-20s %s\n" "Detected shell:"  "${USER_SHELL:-unknown}"

    if [[ -z "${USER_RC_FILE:-}" ]]; then
        warn "Shell '${USER_SHELL}' is not directly supported."
        warn "Supported: zsh, bash"
        printf "\n"
        printf "  Enter path to your rc file (or press Enter to skip): "
        read -r custom_rc
        if [[ -z "$custom_rc" ]]; then
            info "Skipping shell configuration."
            info "Add the following manually to your shell's rc file:"
            _print_manual_instructions
            return 1
        fi
        USER_RC_FILE="$custom_rc"
    fi

    printf "  %-20s %s\n" "RC file:" "${USER_RC_FILE}"
    printf "\n"

    printf "  Configure this file? ${C_DIM}[Y/n/custom path]${C_RESET} "
    read -r reply

    case "${reply:-Y}" in
        [Yy]*|"")
            ;;
        [Nn]*)
            info "Skipping shell configuration."
            return 1
            ;;
        *)
            # Treat any other input as a custom path
            USER_RC_FILE="${reply/#\~/$HOME}"
            printf "  %-20s %s\n" "Using:" "${USER_RC_FILE}"
            ;;
    esac
}

###############################################################################
# _resolve_rc_file
# Echoes the confirmed USER_RC_FILE or returns 1 to abort.
###############################################################################
_resolve_rc_file() {
    if [[ -z "${USER_RC_FILE:-}" ]]; then
        return 1
    fi
    echo "${USER_RC_FILE}"
}

###############################################################################
# Individual snippet appenders — all idempotent
###############################################################################

_append_ai_home() {
    local rc="$1"
    if rc_contains "$rc" 'AI_HOME'; then
        ok "AI_HOME already in ${rc}"
        return 0
    fi
    {
        printf '\n# AI Workstation\n'
        printf 'export AI_HOME="%s"\n' "${AI_HOME}"
    } >> "$rc"
    ok "Added AI_HOME to ${rc}"
}

_append_ai_bin() {
    local rc="$1"
    if rc_contains "$rc" 'AI_HOME/bin'; then
        ok "AI_HOME/bin already in PATH"
        return 0
    fi
    printf 'export PATH="${AI_HOME}/bin:${PATH}"\n' >> "$rc"
    ok "Added \$AI_HOME/bin to PATH"
}

_append_pyenv_init() {
    local rc="$1"
    if rc_contains "$rc" 'pyenv init'; then
        ok "pyenv init already in ${rc}"
        return 0
    fi
    if ! command_exists pyenv; then
        info "pyenv not installed yet — skipping (run step 4 first)"
        return 0
    fi
    {
        printf '\n# pyenv\n'
        printf 'export PYENV_ROOT="${HOME}/.pyenv"\n'
        printf 'export PATH="${PYENV_ROOT}/bin:${PATH}"\n'
        printf 'eval "$(pyenv init -)"\n'
    } >> "$rc"
    ok "Added pyenv init to ${rc}"
}

_append_nvm_init() {
    local rc="$1"
    if rc_contains "$rc" 'NVM_DIR'; then
        ok "nvm already in ${rc}"
        return 0
    fi
    if ! command_exists brew; then
        info "Homebrew not installed yet — skipping nvm init (run step 3 first)"
        return 0
    fi
    local nvm_prefix
    nvm_prefix="$(brew --prefix nvm 2>/dev/null)" || {
        info "nvm Homebrew prefix not found — skipping (install nvm first)"
        return 0
    }
    {
        printf '\n# nvm\n'
        printf 'export NVM_DIR="${HOME}/.nvm"\n'
        printf '[ -s "%s/nvm.sh" ] && \. "%s/nvm.sh"\n' \
            "${nvm_prefix}" "${nvm_prefix}"
        printf '[ -s "%s/etc/bash_completion.d/nvm" ] && \. "%s/etc/bash_completion.d/nvm"\n' \
            "${nvm_prefix}" "${nvm_prefix}"
    } >> "$rc"
    ok "Added nvm init to ${rc}"
}

###############################################################################
# _print_manual_instructions
# Shown when the user's shell is unsupported or they skip configuration.
###############################################################################
_print_manual_instructions() {
    printf "\n"
    info "Add these lines to your shell's rc file:\n"
    cat <<EOF

  # AI Workstation
  export AI_HOME="${AI_HOME}"
  export PATH="\${AI_HOME}/bin:\${PATH}"

  # pyenv
  export PYENV_ROOT="\${HOME}/.pyenv"
  export PATH="\${PYENV_ROOT}/bin:\${PATH}"
  eval "\$(pyenv init -)"

  # nvm
  export NVM_DIR="\${HOME}/.nvm"
  [ -s "\$(brew --prefix nvm)/nvm.sh" ] && \. "\$(brew --prefix nvm)/nvm.sh"

EOF
}

###############################################################################
# verify_shell_config
# Used by doctor.sh — returns 0 if AI_HOME is in the rc file.
###############################################################################
verify_shell_config() {
    [[ -n "${USER_RC_FILE:-}" ]] || return 1
    rc_contains "${USER_RC_FILE}" 'AI_HOME' || return 1
    return 0
}
