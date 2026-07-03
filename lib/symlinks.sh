#!/usr/bin/env bash
###############################################################################
# lib/symlinks.sh
# Phase 3: Replace app data directories with symlinks into ~/AI/.
#
# Purpose: keep model caches and app data inside the git-tracked AI_HOME
# workspace so they survive reinstalls and are easy to back up.
###############################################################################

# Candidate paths — keyed by name: LIBRARY_PATH | AI_PATH | DESCRIPTION
_symlink_candidates() {
    # Unsloth Studio model cache (path tentative — discover_symlink_candidates
    # confirms at runtime before any action is taken)
    echo "${HOME}/Library/Application Support/Unsloth|${AI_HOME}/models/unsloth-cache|Unsloth Studio model cache"
    # OpenJarvis data directory
    echo "${HOME}/.openjarvis/data|${AI_HOME}/data/openjarvis|OpenJarvis data directory"
}

###############################################################################
# install_symlinks
# Public entry point — menu item 12. Presents a sub-menu.
###############################################################################
install_symlinks() {
    section_header "Symlink Cleanup"

    info "Replaces app data directories with symlinks into ${AI_HOME}/"
    info "This keeps model caches and data inside your git-tracked workspace."
    printf "\n"

    discover_symlink_candidates
    printf "\n"

    local idx=0
    local -a names=()
    local -a lib_paths=()
    local -a ai_paths=()
    local -a descs=()

    while IFS='|' read -r lib_path ai_path desc; do
        idx=$(( idx + 1 ))
        names+=("$idx")
        lib_paths+=("${lib_path}")
        ai_paths+=("${ai_path}")
        descs+=("${desc}")
        printf "  ${C_BOLD}%s${C_RESET}  %s\n" "$idx" "$desc"
    done < <(_symlink_candidates)

    printf "  ${C_BOLD}a${C_RESET}  All of the above\n"
    printf "  ${C_BOLD}0${C_RESET}  Back\n"
    printf "\n"
    printf "${C_BOLD}Selection:${C_RESET} "
    read -r _SYM_SEL

    case "${_SYM_SEL}" in
        0) return 0 ;;
        a)
            local i
            for (( i=0; i < ${#lib_paths[@]}; i++ )); do
                _replace_with_symlink "${lib_paths[$i]}" "${ai_paths[$i]}"
            done
            ;;
        *)
            local n=$(( _SYM_SEL - 1 ))
            if (( n >= 0 && n < ${#lib_paths[@]} )); then
                _replace_with_symlink "${lib_paths[$n]}" "${ai_paths[$n]}"
            else
                warn "Invalid selection"
            fi
            ;;
    esac
}

###############################################################################
# discover_symlink_candidates
# Prints what exists at known candidate paths before any action is taken.
# Helps confirm actual app paths on the target machine (finding H).
###############################################################################
discover_symlink_candidates() {
    printf "${C_BOLD}Candidate directories${C_RESET}\n"
    divider
    while IFS='|' read -r lib_path ai_path desc; do
        printf "  %-45s" "${desc}"
        if [[ -L "${lib_path}" ]]; then
            printf "${C_GREEN}already a symlink${C_RESET}\n"
        elif [[ -d "${lib_path}" ]]; then
            local sz
            sz="$(du -sh "${lib_path}" 2>/dev/null | cut -f1 || echo "?")"
            printf "${C_YELLOW}real dir (${sz})${C_RESET}\n"
        else
            printf "${C_DIM}not found${C_RESET}\n"
        fi
    done < <(_symlink_candidates)
}

###############################################################################
# _replace_with_symlink <library_path> <ai_path>
# Moves library_path into ai_path then creates a symlink back.
# Idempotent — skips if library_path is already a symlink.
###############################################################################
_replace_with_symlink() {
    local lib_path="$1" ai_path="$2"

    # Already a symlink — nothing to do
    if [[ -L "${lib_path}" ]]; then
        ok "Already a symlink: ${lib_path}"
        return 0
    fi

    # Source doesn't exist — nothing to move
    if [[ ! -e "${lib_path}" ]]; then
        info "Source not found — skipping: ${lib_path}"
        return 0
    fi

    ensure_dir "${ai_path}"

    # Move existing content into AI_HOME (rsync preserves content, mv would fail
    # if destination is non-empty)
    if [[ -d "${lib_path}" ]]; then
        run_step "Moving ${lib_path} → ${ai_path}" \
            rsync -a --remove-source-files "${lib_path}/" "${ai_path}/"
        rm -rf "${lib_path}"
    fi

    # Create the symlink
    ln -sfn "${ai_path}" "${lib_path}"
    ok "Symlinked: ${lib_path} → ${ai_path}"
}

###############################################################################
# Verify helpers — used by doctor.sh
###############################################################################
verify_symlinks() {
    local all_ok=0
    while IFS='|' read -r lib_path ai_path _desc; do
        if [[ -d "${ai_path}" ]] && [[ -L "${lib_path}" ]]; then
            (( all_ok += 1 ))
        fi
    done < <(_symlink_candidates)
    (( all_ok > 0 )) || return 1
}
