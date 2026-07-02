#!/usr/bin/env bash
###############################################################################
# lib/models.sh
# Guided model downloads via huggingface-cli.
# Format-first naming: models/mlx/<name>/ and models/gguf/<publisher>/<files>
###############################################################################

###############################################################################
# Model slot definitions
# Each entry: SLOT_NAME | HF_REPO | FILENAME_GLOB | LOCAL_SUBDIR | FORMAT | DESC
#
# FILENAME_GLOB: passed to --include for GGUF single-file downloads.
#                Empty string means download the whole repo (MLX).
# LOCAL_SUBDIR:  relative to AI_MODELS, e.g. mlx/gemma-4-12b
###############################################################################
_model_slots() {
    # Slot 1 — Daily reasoning (MLX)
    echo "gemma-4-12b|mlx-community/gemma-3-12b-it-4bit||mlx/gemma-4-12b|mlx|Gemma 4 12B (MLX 4-bit) — daily driver"
    # Slot 2 — Heavy coding (GGUF, Bartowski)
    echo "qwen3.6-30b-gguf|bartowski/Qwen3-30B-A3B-GGUF|Qwen3-30B-A3B-UD-Q4_K_XL.gguf|gguf/bartowski|gguf|Qwen 3.6 30B UD-Q4_K_XL (GGUF) — coding"
    # Slot 2 fallback — MLX variant if available
    # echo "qwen3.6-30b-mlx|mlx-community/Qwen3-30B-A3B-4bit||mlx/qwen3.6-30b|mlx|Qwen 3.6 30B (MLX 4-bit) — coding fallback"
    # Slot 3 — Deep reasoning / experimental
    echo "glm-5.2|mlx-community/GLM-Z1-32B-0414-4bit||mlx/glm-5.2|mlx|GLM 5.2 (MLX 4-bit) — deep reasoning"
    # Slot 4 — Tiny utility model
    echo "gemma-3-4b|mlx-community/gemma-3-4b-it-4bit||mlx/gemma-3-4b|mlx|Gemma 3 4B (MLX 4-bit) — utility / background tasks"
}

###############################################################################
# install_models
# Public entry point — menu item 7.
###############################################################################
install_models() {
    section_header "Download Models"

    if ! command_exists huggingface-cli; then
        fail "huggingface-cli not found — run step 3 (Homebrew) first"
        return 1
    fi

    info "Models are downloaded to ${AI_MODELS}/"
    info "Each slot can be skipped individually."
    printf "\n"

    local slot_num=0
    while IFS='|' read -r slot_name hf_repo filename local_subdir format desc; do
        (( slot_num++ ))
        _offer_model_download "$slot_num" "$slot_name" "$hf_repo" \
            "$filename" "$local_subdir" "$format" "$desc"
    done < <(_model_slots)

    printf "\n"
    ok "Model download step complete"
    _show_model_inventory
}

###############################################################################
# _offer_model_download
###############################################################################
_offer_model_download() {
    local num="$1" name="$2" repo="$3" filename="$4" subdir="$5" fmt="$6" desc="$7"
    local dest="${AI_MODELS}/${subdir}"

    printf "\n  ${C_BOLD}Slot %s${C_RESET}  %s\n" "$num" "$desc"
    printf "  %-14s %s\n" "Repo:"   "$repo"
    printf "  %-14s %s\n" "Format:" "$fmt"
    printf "  %-14s %s\n" "Dest:"   "$dest"

    # Already downloaded?
    if _model_present "$dest" "$filename"; then
        ok "Already downloaded — skipping"
        return 0
    fi

    # Estimate size
    _show_size_estimate "$fmt" "$filename"

    printf "\n"
    if ! confirm_no "Download this model?"; then
        info "Skipped slot $num"
        return 0
    fi

    ensure_dir "$dest"
    _run_download "$repo" "$filename" "$dest"
}

###############################################################################
# _model_present <dest_dir> <filename_glob>
# Returns 0 if model files already exist in dest_dir.
###############################################################################
_model_present() {
    local dest="$1" filename="$2"
    [[ -d "$dest" ]] || return 1
    if [[ -n "$filename" ]]; then
        # GGUF single-file check
        [[ -f "${dest}/${filename}" ]] || return 1
    else
        # MLX whole-repo check — look for any .safetensors or config.json
        local count
        count="$(find "$dest" -maxdepth 1 \( -name "*.safetensors" -o -name "config.json" \) 2>/dev/null | wc -l)"
        (( count > 0 )) || return 1
    fi
    return 0
}

###############################################################################
# _show_size_estimate
# Rough guidance; actual sizes vary by quantization.
###############################################################################
_show_size_estimate() {
    local fmt="$1" filename="$2"
    local estimate="unknown"

    case "$filename" in
        *Q4_K_XL*|*Q4_K_M*) estimate="~18–22 GB" ;;
        *Q4*)                estimate="~15–20 GB" ;;
        *Q8*)                estimate="~30–40 GB" ;;
        *4bit*)              estimate="~6–12 GB"  ;;
        *8bit*)              estimate="~12–24 GB" ;;
    esac

    # MLX whole-repo fallbacks by known model
    if [[ "$fmt" == "mlx" && "$estimate" == "unknown" ]]; then
        case "$filename" in
            *gemma*12b*)  estimate="~8 GB"  ;;
            *gemma*4b*)   estimate="~3 GB"  ;;
            *qwen*30b*)   estimate="~18 GB" ;;
            *glm*32b*)    estimate="~20 GB" ;;
            *glm*5*)      estimate="~18 GB" ;;
        esac
    fi

    printf "  %-14s %s\n" "Est. size:" "$estimate"
}

###############################################################################
# _run_download <repo> <filename> <dest>
###############################################################################
_run_download() {
    local repo="$1" filename="$2" dest="$3"

    if [[ -n "$filename" ]]; then
        # Single-file GGUF download
        run_step_visible "Downloading ${filename}" \
            huggingface-cli download "$repo" "$filename" \
                --local-dir "$dest" \
                --local-dir-use-symlinks False
    else
        # Full MLX repo download
        run_step_visible "Downloading ${repo}" \
            huggingface-cli download "$repo" \
                --local-dir "$dest" \
                --local-dir-use-symlinks False
    fi
}

###############################################################################
# _show_model_inventory
# Prints a summary of what's currently in models/
###############################################################################
_show_model_inventory() {
    printf "\n${C_BOLD}Model inventory${C_RESET}\n"
    divider

    local mlx_count gguf_count
    mlx_count="$(find "${AI_MODELS}/mlx"  -mindepth 1 -maxdepth 1 -type d 2>/dev/null | grep -vc '\.gitkeep' || echo 0)"
    gguf_count="$(find "${AI_MODELS}/gguf" -name '*.gguf' 2>/dev/null | wc -l | tr -d ' ')"

    printf "  %-20s %s\n" "MLX models:"  "${mlx_count} directories"
    printf "  %-20s %s\n" "GGUF files:"  "${gguf_count} files"
    printf "  %-20s %s\n" "Location:"    "${AI_MODELS}"
}

###############################################################################
# Verify helpers for doctor.sh
###############################################################################
verify_has_mlx_model() {
    local count
    count="$(find "${AI_MODELS}/mlx" -mindepth 2 -name "config.json" 2>/dev/null | wc -l | tr -d ' ')"
    (( count > 0 )) || return 1
}

verify_has_gguf_model() {
    local count
    count="$(find "${AI_MODELS}/gguf" -name "*.gguf" 2>/dev/null | wc -l | tr -d ' ')"
    (( count > 0 )) || return 1
}
