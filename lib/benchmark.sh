#!/usr/bin/env bash
###############################################################################
# lib/benchmark.sh
# Phase 3: Writes ~/AI/scripts/benchmark.sh — a standalone script for
# benchmarking LiteLLM model performance over time.
###############################################################################

readonly _BENCHMARK_SCRIPT="${AI_SCRIPTS}/benchmark.sh"
readonly _BENCHMARK_RESULTS="${AI_HOME}/benchmarks/results"

###############################################################################
# install_benchmark
# Public entry point — menu item 13.
###############################################################################
install_benchmark() {
    section_header "Install Benchmark Script"

    ensure_dir "${AI_SCRIPTS}"
    ensure_dir "${_BENCHMARK_RESULTS}"

    if [[ -f "${_BENCHMARK_SCRIPT}" ]]; then
        ok "Benchmark script already exists at ${_BENCHMARK_SCRIPT}"
        info "Delete it and re-run this step to regenerate"
        return 0
    fi

    _write_benchmark_script

    ok "Benchmark script written to ${_BENCHMARK_SCRIPT}"
    info "Run it any time:  bash ${_BENCHMARK_SCRIPT}"
    info "Compare results:  bash ${_BENCHMARK_SCRIPT} --diff <dir1> <dir2>"
    info "Target a model:   bash ${_BENCHMARK_SCRIPT} --model <name>"
}

###############################################################################
# _write_benchmark_script
# Writes the standalone runtime script as a heredoc.
###############################################################################
_write_benchmark_script() {
    cat > "${_BENCHMARK_SCRIPT}" <<'BENCHMARK_EOF'
#!/usr/bin/env bash
###############################################################################
# benchmark.sh — AI model benchmark harness
# Runs a fixed prompt set against LiteLLM and records latency + tokens.
#
# Usage:
#   bash benchmark.sh                          # run all prompts, first model
#   bash benchmark.sh --model <name>           # target a specific model
#   bash benchmark.sh --diff <dir1> <dir2>     # compare two result sets
###############################################################################

set -euo pipefail

LITELLM_BASE="${LITELLM_BASE:-http://localhost:4000}"
RESULTS_DIR="${AI_HOME:-$HOME/AI}/benchmarks/results"
TARGET_MODEL=""

###############################################################################
# Parse args
###############################################################################
_parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --model) TARGET_MODEL="$2"; shift 2 ;;
            --diff)  _run_diff "$2" "$3"; exit 0 ;;
            *) printf "Unknown arg: %s\n" "$1" >&2; exit 1 ;;
        esac
    done
}

###############################################################################
# Prompt set — 10 fixed prompts across 5 categories
###############################################################################
_prompts() {
    # FORMAT: id|category|prompt
    echo "01|code-gen|Write a bash function that recursively finds all .log files older than 7 days and deletes them."
    echo "02|code-gen|Write a Python function that parses a CSV file and returns rows where a given column exceeds a threshold."
    echo "03|reasoning|A bat and a ball cost \$1.10 in total. The bat costs \$1.00 more than the ball. How much does the ball cost?"
    echo "04|reasoning|Three missionaries and three cannibals must cross a river using a boat that holds at most two people. How?"
    echo "05|reasoning|If all Bloops are Razzies and all Razzies are Lazzies, are all Bloops definitely Lazzies? Explain."
    echo "06|instruction|Summarise the following in exactly 3 bullet points: The mitochondria is the powerhouse of the cell. It produces ATP through cellular respiration, converting glucose and oxygen into energy. Without mitochondria, complex life as we know it would not exist."
    echo "07|instruction|Rewrite this sentence in passive voice: 'The engineer fixed the bug.'"
    echo "08|factual|What is the capital of New Zealand, and what is its approximate population?"
    echo "09|factual|Name the three laws of thermodynamics in one sentence each."
    echo "10|summarise|In 2 sentences, explain what a transformer neural network architecture is and why it matters."
}

###############################################################################
# Resolve model to use
###############################################################################
_resolve_model() {
    if [[ -n "${TARGET_MODEL}" ]]; then
        printf '%s' "${TARGET_MODEL}"
        return
    fi
    # Default: first model from /v1/models
    local first
    first="$(curl -sf --max-time 5 "${LITELLM_BASE}/v1/models" | \
             grep -o '"id":"[^"]*"' | head -1 | sed 's/"id":"//;s/"//')"
    printf '%s' "${first:-unknown}"
}

###############################################################################
# Run benchmark
###############################################################################
_run_benchmark() {
    local model
    model="$(_resolve_model)"

    if [[ "${model}" == "unknown" ]]; then
        printf "ERROR: Could not resolve model from %s/v1/models\n" "${LITELLM_BASE}" >&2
        printf "Is LiteLLM running? Try: litellm --config ~/AI/configs/litellm/config.yaml\n" >&2
        exit 1
    fi

    local run_dir
    run_dir="${RESULTS_DIR}/$(date '+%Y-%m-%d_%H-%M')"
    mkdir -p "${run_dir}"

    printf "\nModel:    %s\n" "${model}"
    printf "Output:   %s\n" "${run_dir}"
    printf "Prompts:  10\n\n"

    local pass=0 fail=0
    while IFS='|' read -r id category prompt; do
        printf "  [%s] %-16s " "${id}" "${category}..."
        local t_start t_end latency_ms response
        t_start="$(_now_ms)"

        response="$(curl -sf --max-time 60 \
            -X POST "${LITELLM_BASE}/v1/chat/completions" \
            -H "Content-Type: application/json" \
            -d "$(printf '{"model":"%s","messages":[{"role":"user","content":%s}],"max_tokens":512}' \
                 "${model}" "$(_json_escape "${prompt}")" )" 2>/dev/null)" || true

        t_end="$(_now_ms)"
        latency_ms=$(( t_end - t_start ))

        if [[ -z "${response}" ]]; then
            printf "${C_RED:-}FAILED${C_RESET:-}\n"
            (( fail++ ))
            printf '{"id":"%s","category":"%s","model":"%s","latency_ms":%d,"error":"no response"}\n' \
                "${id}" "${category}" "${model}" "${latency_ms}" > "${run_dir}/${id}.json"
            continue
        fi

        local tokens_out
        tokens_out="$(printf '%s' "${response}" | grep -o '"completion_tokens":[0-9]*' | grep -o '[0-9]*' || echo 0)"

        printf "%dms / %s tok\n" "${latency_ms}" "${tokens_out}"
        (( pass++ ))

        printf '%s\n' "${response}" | \
            python3 -c "
import json,sys
d=json.load(sys.stdin)
prompt_text=sys.argv[1]
out={
  'id':sys.argv[2],'category':sys.argv[3],'model':sys.argv[4],
  'latency_ms':int(sys.argv[5]),
  'prompt':prompt_text,
  'response':d.get('choices',[])[0].get('message',{}).get('content','') if d.get('choices') else '',
  'tokens_out':d.get('usage',{}).get('completion_tokens',0),
  'tokens_in':d.get('usage',{}).get('prompt_tokens',0)
}
print(json.dumps(out,indent=2))
" "${prompt}" "${id}" "${category}" "${model}" "${latency_ms}" \
            > "${run_dir}/${id}.json" 2>/dev/null || \
            printf '{"id":"%s","category":"%s","model":"%s","latency_ms":%d,"raw":true}\n' \
                "${id}" "${category}" "${model}" "${latency_ms}" > "${run_dir}/${id}.json"

    done < <(_prompts)

    printf "\nResults: %d passed, %d failed — saved to %s\n" "${pass}" "${fail}" "${run_dir}"
}

###############################################################################
# Diff two result directories
###############################################################################
_run_diff() {
    local dir1="$1" dir2="$2"

    if [[ ! -d "${dir1}" ]] || [[ ! -d "${dir2}" ]]; then
        printf "ERROR: both arguments must be result directories\n" >&2
        exit 1
    fi

    printf "\nComparing:\n  A: %s\n  B: %s\n\n" "${dir1}" "${dir2}"
    printf "  %-6s %-16s %12s %12s %10s\n" "ID" "Category" "Latency A" "Latency B" "Delta"
    printf "  %s\n" "$(printf '%0.s-' {1..60})"

    for f in "${dir1}"/*.json; do
        local id
        id="$(basename "${f}" .json)"
        local f2="${dir2}/${id}.json"
        [[ -f "${f2}" ]] || continue

        local lat_a lat_b cat_a delta
        lat_a="$(grep -o '"latency_ms":[0-9]*' "${f}"  | grep -o '[0-9]*' || echo 0)"
        lat_b="$(grep -o '"latency_ms":[0-9]*' "${f2}" | grep -o '[0-9]*' || echo 0)"
        cat_a="$(grep -o '"category":"[^"]*"' "${f}" | sed 's/"category":"//;s/"//' || echo '-')"
        delta=$(( lat_b - lat_a ))

        local sign=""
        [[ ${delta} -gt 0 ]] && sign="+"
        printf "  %-6s %-16s %9dms %9dms %+9dms\n" \
            "${id}" "${cat_a}" "${lat_a}" "${lat_b}" "${delta}"
    done
    printf "\n"
}

###############################################################################
# Helpers
###############################################################################

# _now_ms — millisecond timestamp, macOS-compatible
_now_ms() {
    # gdate (Homebrew coreutils) supports %N; fallback to python3
    if command -v gdate >/dev/null 2>&1; then
        gdate +%s%3N
    else
        python3 -c 'import time; print(int(time.time()*1000))'
    fi
}

# _json_escape — shell-safe JSON string encoding
_json_escape() {
    python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"
}

###############################################################################
# Color stubs (work even outside installer context)
###############################################################################
if [[ -t 1 ]]; then
    C_RED='\033[0;31m'; C_RESET='\033[0m'
else
    C_RED=''; C_RESET=''
fi

_parse_args "$@"
_run_benchmark
BENCHMARK_EOF

    chmod +x "${_BENCHMARK_SCRIPT}"
}

###############################################################################
# Verify helpers — used by doctor.sh
###############################################################################
verify_benchmark_script() {
    [[ -x "${_BENCHMARK_SCRIPT}" ]] || return 1
}
