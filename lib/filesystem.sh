#!/usr/bin/env bash
###############################################################################
# lib/filesystem.sh
# Creates the ~/AI workspace directory tree and workspace README.
# Safe to run multiple times — all operations are idempotent.
###############################################################################

###############################################################################
# Full directory list
# Includes Phase 2/3 dirs so structure never needs to change later.
###############################################################################
_ai_directories() {
    cat <<EOF
${AI_HOME}
${AI_BIN}
${AI_MODELS}
${AI_MODELS}/mlx
${AI_MODELS}/mlx/gemma-4-12b
${AI_MODELS}/mlx/glm-5.2
${AI_MODELS}/gguf
${AI_MODELS}/gguf/bartowski
${AI_MODELS}/gguf/unsloth
${AI_MODELS}/gguf/mlx-community
${AI_MODELS}/embeddings
${AI_MODELS}/rerankers
${AI_MODELS}/archive
${AI_RUNTIMES}
${AI_RUNTIMES}/mlx
${AI_RUNTIMES}/llama.cpp
${AI_RUNTIMES}/litellm
${AI_RUNTIMES}/unsloth
${AI_CONFIGS}
${AI_CONFIGS}/litellm
${AI_CONFIGS}/lifeos
${AI_CONFIGS}/openjarvis
${AI_CONFIGS}/claude-code
${AI_CONFIGS}/continue
${AI_CONFIGS}/aider
${AI_CONFIGS}/launchd
${AI_CONFIGS}/mcp
${AI_CONFIGS}/opencode
${AI_PROMPTS}
${AI_PROMPTS}/system
${AI_PROMPTS}/benchmark
${AI_PROMPTS}/experiments
${AI_MCP}
${AI_MCP}/filesystem
${AI_MCP}/git
${AI_MCP}/browser
${AI_MCP}/custom
${AI_LOGS}
${AI_SCRIPTS}
${AI_BENCHMARKS}
${AI_BENCHMARKS}/coding
${AI_BENCHMARKS}/writing
${AI_BENCHMARKS}/planning
${AI_BENCHMARKS}/lifeos
${AI_BENCHMARKS}/openjarvis
${AI_BENCHMARKS}/latency
${AI_BENCHMARKS}/results
${AI_SCRATCH}
${AI_DATA}
${AI_DATA}/conversations
${AI_DATA}/embeddings
${AI_DATA}/indexes
${AI_DATA}/cache
EOF
}

###############################################################################
# create_workspace
# Public entry point called from install.sh menu item 1.
###############################################################################
create_workspace() {
    section_header "Bootstrap Workspace"

    info "Creating directory structure under ${AI_HOME}"
    printf "\n"

    local created=0 existed=0

    while IFS= read -r dir; do
        [[ -z "$dir" ]] && continue
        if [[ -d "$dir" ]]; then
            (( existed++ ))
        else
            mkdir -p "$dir"
            (( created++ ))
        fi
    done < <(_ai_directories)

    ok "Directories: ${created} created, ${existed} already existed"

    _place_gitkeeps
    _write_workspace_readme
    _init_workspace_git

    printf "\n"
    ok "Workspace ready at ${AI_HOME}"
}

###############################################################################
# _place_gitkeeps
# Git won't track empty dirs; .gitkeep files make them visible in the repo.
###############################################################################
_place_gitkeeps() {
    local count=0
    while IFS= read -r dir; do
        [[ -z "$dir" ]] && continue
        local keep="${dir}/.gitkeep"
        if [[ ! -f "$keep" ]] && [[ -z "$(ls -A "$dir" 2>/dev/null)" ]]; then
            touch "$keep"
            (( count++ ))
        fi
    done < <(_ai_directories)
    [[ $count -gt 0 ]] && ok "Placed ${count} .gitkeep files"
}

###############################################################################
# _write_workspace_readme
###############################################################################
_write_workspace_readme() {
    local readme="${AI_HOME}/README.md"
    [[ -f "$readme" ]] && return 0

    cat > "$readme" <<EOF
# AI Workstation

Root workspace for local AI infrastructure.

## Layout

\`\`\`
bin/           Helper scripts (added to PATH)
configs/       Configuration files (tracked in git)
models/        Downloaded model weights (git-ignored)
  mlx/         MLX format models
  gguf/        GGUF format models
  embeddings/  Embedding models
  rerankers/   Reranker models
  archive/     Old / experimental models
runtimes/      Runtime virtual environments
prompts/       System prompts and templates
mcp/           MCP server configs
logs/          Runtime logs (git-ignored)
scripts/       Utility scripts
benchmarks/    Benchmark prompts and results
scratch/       Temporary experiments (git-ignored)
data/          Conversations, caches, indexes (git-ignored)
\`\`\`

## Environment

    export AI_HOME="${AI_HOME}"

## Managed by

    $(dirname "$(dirname "${BASH_SOURCE[0]}")")/install.sh
EOF

    ok "Created workspace README"
}

###############################################################################
# _init_workspace_git
# Initialises a git repo in AI_HOME if one doesn't already exist.
# The repo's .gitignore (from the installer) excludes models, logs, etc.
###############################################################################
_init_workspace_git() {
    if [[ -d "${AI_HOME}/.git" ]]; then
        ok "Git repository already initialized"
        return 0
    fi

    if ! command_exists git; then
        warn "git not found — skipping repo init (install Xcode CLT first)"
        return 1
    fi

    git -C "${AI_HOME}" init -q
    ok "Initialized git repository in ${AI_HOME}"

    _write_workspace_gitignore
    _write_workspace_gitattributes

    git -C "${AI_HOME}" add -A
    git -C "${AI_HOME}" commit -q -m "Initial workspace structure"
    ok "Created initial commit"
}

###############################################################################
# _write_workspace_gitignore
# This .gitignore lives in ~/AI itself (separate from the installer repo).
###############################################################################
_write_workspace_gitignore() {
    local gi="${AI_HOME}/.gitignore"
    [[ -f "$gi" ]] && return 0

    cat > "$gi" <<'EOF'
# Models — large binary files, never commit
models/
!models/**/.gitkeep

# Runtime data
data/
!data/.gitkeep
logs/
!logs/.gitkeep
scratch/
!scratch/.gitkeep

# Benchmark raw results
benchmarks/results/
benchmarks/**/*.csv
benchmarks/**/*.json
benchmarks/**/*.jsonl

# Python
.venv/
__pycache__/
*.py[cod]

# Secrets
.env
.env.*
!.env.example
*.pem
*.key

# LiteLLM state
litellm.db
litellm_logs/

# macOS
.DS_Store
._*

# Editors
.vscode/settings.json
.idea/
EOF

    ok "Created workspace .gitignore"
}

###############################################################################
# _write_workspace_gitattributes
###############################################################################
_write_workspace_gitattributes() {
    local ga="${AI_HOME}/.gitattributes"
    [[ -f "$ga" ]] && return 0

    cat > "$ga" <<'EOF'
* text=auto
*.sh   text eol=lf
*.yaml text eol=lf
*.yml  text eol=lf
*.json text eol=lf
*.md   text eol=lf
*.plist text eol=lf
*.gguf        binary
*.safetensors binary
*.bin         binary
EOF

    ok "Created workspace .gitattributes"
}

###############################################################################
# verify_workspace
# Used by doctor.sh — returns 0 if workspace looks healthy.
###############################################################################
verify_workspace() {
    [[ -d "${AI_HOME}" ]] || return 1
    [[ -d "${AI_MODELS}" ]] || return 1
    [[ -d "${AI_CONFIGS}" ]] || return 1
    [[ -d "${AI_RUNTIMES}" ]] || return 1
    return 0
}
