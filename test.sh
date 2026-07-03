#!/usr/bin/env bash
###############################################################################
# test.sh — Lightweight regression tests for the AI Workstation Installer.
#
# Tests pure functions and script syntax without requiring a live system.
# Safe to run anywhere — uses a temp directory, never touches ~/AI.
#
# Usage:
#   bash test.sh            # run all tests
#   bash test.sh --syntax   # syntax-check only
###############################################################################

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/lib"

_PASS=0
_FAIL=0
_SKIP=0

###############################################################################
# Test helpers
###############################################################################
_assert() {
    local label="$1"; shift
    if "$@" 2>/dev/null; then
        printf "  %-50s \033[32mPASS\033[0m\n" "${label}"
        (( _PASS += 1 ))
    else
        printf "  %-50s \033[31mFAIL\033[0m\n" "${label}"
        (( _FAIL += 1 ))
    fi
}

_assert_eq() {
    local label="$1" expected="$2" actual="$3"
    if [[ "${expected}" == "${actual}" ]]; then
        printf "  %-50s \033[32mPASS\033[0m\n" "${label}"
        (( _PASS += 1 ))
    else
        printf "  %-50s \033[31mFAIL\033[0m\n" "${label}"
        printf "    expected: %s\n    actual:   %s\n" "${expected}" "${actual}"
        (( _FAIL += 1 ))
    fi
}

_skip() {
    local label="$1"
    printf "  %-50s \033[33mSKIP\033[0m\n" "${label}"
    (( _SKIP += 1 ))
}

_section() {
    printf "\n\033[1m%s\033[0m\n" "$1"
}

###############################################################################
# 1. Syntax checks — bash -n on every script
###############################################################################
_test_syntax() {
    _section "Syntax checks"
    for f in "${SCRIPT_DIR}/install.sh" "${LIB_DIR}"/*.sh; do
        local name
        name="$(basename "$f")"
        _assert "bash -n ${name}" bash -n "$f"
    done
}

###############################################################################
# 2. Pure function tests — source common.sh in a sandbox
###############################################################################
_test_pure_functions() {
    _section "Pure functions (common.sh)"

    # Create isolated sandbox
    local tmpdir
    tmpdir="$(mktemp -d)"
    trap "rm -rf '${tmpdir}'" EXIT

    # Source common.sh with AI_HOME pointed at sandbox
    (
        export AI_HOME="${tmpdir}/AI"

        # Stub functions that common.sh expects to exist at source time
        detect_hardware() { :; }
        detect_shell() { :; }

        # Source
        source "${LIB_DIR}/common.sh"

        # --- ensure_dir ---
        ensure_dir "${tmpdir}/testdir"
        if [[ -d "${tmpdir}/testdir" ]]; then
            printf "  %-50s \033[32mPASS\033[0m\n" "ensure_dir creates directory"
        else
            printf "  %-50s \033[31mFAIL\033[0m\n" "ensure_dir creates directory"
            exit 1
        fi

        # ensure_dir is idempotent
        ensure_dir "${tmpdir}/testdir"
        printf "  %-50s \033[32mPASS\033[0m\n" "ensure_dir idempotent"

        # --- command_exists ---
        if command_exists bash; then
            printf "  %-50s \033[32mPASS\033[0m\n" "command_exists bash = true"
        else
            printf "  %-50s \033[31mFAIL\033[0m\n" "command_exists bash = true"
            exit 1
        fi

        if ! command_exists __nonexistent_cmd_xyzzy__; then
            printf "  %-50s \033[32mPASS\033[0m\n" "command_exists bogus = false"
        else
            printf "  %-50s \033[31mFAIL\033[0m\n" "command_exists bogus = false"
            exit 1
        fi

        # --- rc_contains ---
        echo "export AI_HOME=~/AI" > "${tmpdir}/testrc"
        if rc_contains "${tmpdir}/testrc" "AI_HOME"; then
            printf "  %-50s \033[32mPASS\033[0m\n" "rc_contains finds pattern"
        else
            printf "  %-50s \033[31mFAIL\033[0m\n" "rc_contains finds pattern"
            exit 1
        fi

        if ! rc_contains "${tmpdir}/testrc" "NONEXISTENT_VAR"; then
            printf "  %-50s \033[32mPASS\033[0m\n" "rc_contains rejects missing"
        else
            printf "  %-50s \033[31mFAIL\033[0m\n" "rc_contains rejects missing"
            exit 1
        fi

        if ! rc_contains "${tmpdir}/nosuchfile" "anything"; then
            printf "  %-50s \033[32mPASS\033[0m\n" "rc_contains handles missing file"
        else
            printf "  %-50s \033[31mFAIL\033[0m\n" "rc_contains handles missing file"
            exit 1
        fi

        # --- Derived paths ---
        if [[ "${AI_BIN}" == "${tmpdir}/AI/bin" ]]; then
            printf "  %-50s \033[32mPASS\033[0m\n" "AI_BIN derives from AI_HOME"
        else
            printf "  %-50s \033[31mFAIL\033[0m\n" "AI_BIN derives from AI_HOME"
            exit 1
        fi

        # --- Shared declarations ---
        if [[ "${LITELLM_CONFIG}" == "${AI_CONFIGS}/litellm/config.yaml" ]]; then
            printf "  %-50s \033[32mPASS\033[0m\n" "LITELLM_CONFIG path correct"
        else
            printf "  %-50s \033[31mFAIL\033[0m\n" "LITELLM_CONFIG path correct"
            exit 1
        fi

        if [[ "${DEFAULT_LITELLM_KEY}" == "sk-local-change-me" ]]; then
            printf "  %-50s \033[32mPASS\033[0m\n" "DEFAULT_LITELLM_KEY correct"
        else
            printf "  %-50s \033[31mFAIL\033[0m\n" "DEFAULT_LITELLM_KEY correct"
            exit 1
        fi
    )

    local rc=$?
    if (( rc == 0 )); then
        # Count passes from subshell (9 tests)
        (( _PASS += 9 ))
    else
        (( _FAIL += 1 ))
    fi
}

###############################################################################
# 3. Arithmetic safety — verify (( x += 1 )) doesn't fail under set -e
###############################################################################
_test_arithmetic_safety() {
    _section "Arithmetic safety (set -e)"

    _assert "counter += 1 from 0 is safe" bash -c '
        set -e
        x=0
        (( x += 1 ))
        [[ $x -eq 1 ]]
    '

    _assert "counter++ from 1 is safe" bash -c '
        set -e
        x=1
        (( x++ ))
        [[ $x -eq 2 ]]
    '

    # This documents the bug that B4/B9 fixed:
    # (( 0++ )) returns 1 (falsy) and kills the script under set -e
    _assert "(( 0++ )) is dangerous under set -e" bash -c '
        set -e
        x=0
        ! (( x++ )) 2>/dev/null
    '
}

###############################################################################
# 4. Model slot format sanity
###############################################################################
_test_model_slots() {
    _section "Model slots (models.sh)"

    # Source just enough to get _model_slots
    local slot_output
    slot_output="$(
        export AI_HOME="/tmp/test-ai"
        source "${LIB_DIR}/common.sh" 2>/dev/null
        source "${LIB_DIR}/models.sh" 2>/dev/null
        _model_slots
    )" || true

    if [[ -n "${slot_output}" ]]; then
        local slot1
        slot1="$(echo "${slot_output}" | head -1 | cut -d'|' -f1)"
        _assert "slot 1 name is non-empty" test -n "${slot1}"
        _assert_eq "slot 1 name is gemma-4-12b" "gemma-4-12b" "${slot1}"

        local slot2
        slot2="$(echo "${slot_output}" | sed -n '2p' | cut -d'|' -f1)"
        _assert "slot 2 name is non-empty" test -n "${slot2}"
        _assert_eq "slot 2 name is qwen3.6-27b" "qwen3.6-27b" "${slot2}"
    else
        _skip "model slots (could not source models.sh)"
    fi
}

###############################################################################
# Dispatch
###############################################################################
main() {
    printf "\n\033[1m=== AI Workstation Installer Test Suite ===\033[0m\n"

    case "${1:-all}" in
        --syntax) _test_syntax ;;
        *)
            _test_syntax
            _test_pure_functions
            _test_arithmetic_safety
            _test_model_slots
            ;;
    esac

    printf "\n\033[1mResults:\033[0m  \033[32m%d passed\033[0m  " "${_PASS}"
    if (( _FAIL > 0 )); then
        printf "\033[31m%d failed\033[0m  " "${_FAIL}"
    else
        printf "0 failed  "
    fi
    if (( _SKIP > 0 )); then
        printf "\033[33m%d skipped\033[0m" "${_SKIP}"
    fi
    printf "\n\n"

    (( _FAIL == 0 ))
}

main "$@"
