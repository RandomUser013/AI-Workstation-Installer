# AI Workstation Installer — Detailed Guide

This guide walks through every step of the installer, explains the defaults, and points you to upstream documentation for each piece of software. Read this if you want to understand what each step does before (or instead of) running the interactive menu.

For quick setup, see [README.md](README.md).

---

## Table of contents

1. [Before you start](#1-before-you-start)
2. [Step 1 — Workspace](#2-step-1--workspace)
3. [Step 2 — Shell](#3-step-2--shell)
4. [Step 3 — Homebrew](#4-step-3--homebrew)
5. [Step 4 — Python](#5-step-4--python)
6. [Step 5 — Node](#6-step-5--node)
7. [Step 6 — Runtimes](#7-step-6--runtimes)
8. [Step 7 — Models](#8-step-7--models)
9. [Step 8 — LaunchAgents](#9-step-8--launchagents)
10. [Step 9 — Doctor](#10-step-9--doctor)
11. [Step 10 — Clients](#11-step-10--clients)
12. [Step 11 — MCP servers](#12-step-11--mcp-servers)
13. [Step 12 — Symlinks](#13-step-12--symlinks)
14. [Step 13 — Benchmark](#14-step-13--benchmark)
15. [Architecture overview](#15-architecture-overview)
16. [Day-to-day usage](#16-day-to-day-usage)
17. [Customisation](#17-customisation)
18. [Upstream references](#18-upstream-references)

---

## 1. Before you start

**Hardware.** This installer targets Apple Silicon Macs. It has been developed for a Mac Studio M4 Max with 36 GB unified memory. The default model selection (~13–20 GB per model) assumes at least 32 GB. If you have 16 GB, skip the larger models (slots 2 and 3) and stick with slot 1 and slot 4.

**Operating system.** macOS 14 (Sonoma) or newer. The installer uses `launchctl` APIs and Homebrew paths specific to Apple Silicon (`/opt/homebrew`).

**Disk space.** Plan for roughly 60–80 GB total:

- ~50 GB for models (if you download all default slots)
- ~5 GB for Homebrew packages, Python, Node
- ~2 GB for runtimes (Unsloth Studio, llama.cpp)

**Network.** An internet connection is required for the first run (Homebrew, pip, npm, model downloads from Hugging Face). After that, everything runs locally.

**What to have ready:**

- Your macOS user password (for Xcode CLT and Homebrew)
- A Hugging Face account if you want gated models (optional — the defaults are all public)
- About 30–60 minutes for a full first run (model downloads dominate the time)

---

## 2. Step 1 — Workspace

```bash
./install.sh workspace
```

**What it does:** Creates the `~/AI` directory tree that every other step depends on. Also initialises a Git repository inside `~/AI` so you can version-track your configs.

**Default location:** `~/AI`. Override with `AI_HOME`:

```bash
AI_HOME=/Volumes/fast-ssd/AI ./install.sh workspace
```

**Directories created:**

| Directory | Purpose |
| --------- | ------- |
| `~/AI/models/mlx/` | MLX-format models (used by Unsloth Studio) |
| `~/AI/models/gguf/` | GGUF-format models (used by llama-server) |
| `~/AI/models/embeddings/` | Embedding models (future use) |
| `~/AI/configs/` | All application config files — LiteLLM, clients, launchd, MCP |
| `~/AI/runtimes/` | Python virtual environments (mlx venv, litellm) |
| `~/AI/scripts/` | Generated launch scripts and benchmark harness |
| `~/AI/logs/` | LaunchAgent stdout/stderr logs |
| `~/AI/benchmarks/` | Benchmark result sets |
| `~/AI/prompts/` | System prompts and experiments |
| `~/AI/mcp/` | MCP server working directories |
| `~/AI/data/` | Application data (e.g. OpenJarvis) |
| `~/AI/bin/` | Optional local binaries, added to PATH |
| `~/AI/scratch/` | Temporary/experimental workspace |

A `.gitignore` is created to exclude large files (models, logs, runtimes) from version control while tracking configs and scripts.

**Source:** `lib/filesystem.sh`

---

## 3. Step 2 — Shell

```bash
./install.sh shell
```

**What it does:** Appends environment configuration to your shell rc file (`~/.zshrc` for zsh, `~/.bash_profile` for bash). Specifically:

- Exports `AI_HOME=~/AI`
- Adds `~/AI/bin` to `PATH`
- Adds `pyenv init` and `nvm` initialisation blocks

**Idempotent:** Each block is guarded by a grep check — re-running won't duplicate entries.

**After running:** Open a new terminal (or `source ~/.zshrc`) to pick up the changes. Many subsequent steps depend on this.

**Source:** `lib/shell.sh`

---

## 4. Step 3 — Homebrew

```bash
./install.sh homebrew
```

**What it does:** Installs Homebrew (if missing), then installs packages in three categories:

**Version managers:**

- `pyenv` — Python version management ([github.com/pyenv/pyenv](https://github.com/pyenv/pyenv))
- `nvm` — Node.js version management ([github.com/nvm-sh/nvm](https://github.com/nvm-sh/nvm))

**Core utilities:**

- `git`, `jq`, `wget`, `curl`, `cmake` — standard dev tools
- `bash` — Homebrew's bash 5.x (macOS ships with bash 3.2)

**AI-specific:**

- `llama.cpp` — CPU/GPU inference engine for GGUF models ([github.com/ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp))
- `uv` — Fast Python package installer ([github.com/astral-sh/uv](https://github.com/astral-sh/uv))
- `huggingface-cli` — Model downloads from Hugging Face Hub ([huggingface.co/docs/huggingface_hub](https://huggingface.co/docs/huggingface_hub))
- `bun` — JavaScript runtime for MCP servers ([bun.sh](https://bun.sh))

**Analytics:** The installer offers to disable Homebrew analytics (`brew analytics off`). This is optional.

**Source:** `lib/homebrew.sh`

---

## 5. Step 4 — Python

```bash
./install.sh python
```

**What it does:**

1. Installs Python **3.12** via `pyenv` and sets it as the global default
2. Creates a dedicated virtual environment at `~/AI/runtimes/mlx/` with:
   - `mlx-lm` — Apple's MLX framework for running language models on Metal ([github.com/ml-explore/mlx-lm](https://github.com/ml-explore/mlx-lm))
   - `huggingface_hub` — Model download and caching library
3. Installs **LiteLLM** as an isolated `uv tool` (doesn't pollute the global Python) ([docs.litellm.ai](https://docs.litellm.ai))

**Why Python 3.12?** It's the latest stable version with full `mlx` support. The installer pins it to avoid compatibility surprises.

**Source:** `lib/python.sh`

---

## 6. Step 5 — Node

```bash
./install.sh node
```

**What it does:** Loads `nvm` (installed by Homebrew in step 3) and installs the current Node.js LTS version. Sets it as the default.

**Why Node?** MCP servers (`@modelcontextprotocol/server-*`) are npm packages that require Node.js. Some client tools also use it.

**Source:** `lib/node.sh`

---

## 7. Step 6 — Runtimes

```bash
./install.sh runtimes
```

**What it does:**

1. **Verifies llama.cpp** — Confirms `llama-server` is available from step 3. This is the inference backend for GGUF models.
2. **Installs Unsloth Studio** — An inference UI for MLX models, installed via `curl -fsSL https://unsloth.ai/install.sh | sh`. Runs on port 8888. ([unsloth.ai](https://unsloth.ai))
3. **Writes LiteLLM config** — Creates `~/AI/configs/litellm/config.yaml` with pre-wired model entries matching your model slots.

**LiteLLM** is the central proxy. All client apps connect to `localhost:4000/v1` and LiteLLM routes requests to the appropriate backend (Unsloth on 8888, llama-server on 8080). This means you configure models once in LiteLLM and every client automatically sees them.

**Default LiteLLM config:**

```yaml
model_list:
  - model_name: gemma-4-12b          # from model slot 1
    litellm_params:
      model: openai/gemma-4-12b
      api_base: http://localhost:8888/v1
      api_key: "dummy"

  - model_name: qwen3.6-27b          # from model slot 2
    litellm_params:
      model: openai/qwen3.6-27b
      api_base: http://localhost:8080/v1
      api_key: "dummy"

general_settings:
  master_key: "sk-local-change-me"    # CHANGE THIS
```

**Source:** `lib/runtime.sh`

---

## 8. Step 7 — Models

```bash
./install.sh models
```

**What it does:** Walks you through each model slot and offers to download it. Every slot is individually skippable.

**Default model slots:**

| Slot | Name | Format | Size | What it is |
| ---- | ---- | ------ | ---- | ---------- |
| 1 | `gemma-4-12b` | MLX 8-bit | ~13 GB | Google's Gemma 4 12B. Your daily driver for chat, reasoning, and general tasks. Runs on Unsloth Studio (port 8888). |
| 2 | `qwen3.6-27b` | GGUF Q4_K_XL | ~18 GB | Alibaba's Qwen 3.6 27B with multi-token prediction. Best for heavy coding tasks. Runs on llama-server (port 8080). |
| 3 | `glm-5.2` | MLX 4-bit | ~20 GB | Zhipu's GLM Z1 32B. Deep reasoning and chain-of-thought. Runs on Unsloth Studio. |
| 4 | `gemma-3-4b` | MLX 4-bit | ~3 GB | Tiny utility model for background tasks, quick lookups, or when memory is tight. |

**Alternative slots** (commented out in `lib/models.sh`):

- **Slot 1b:** `gemma-4-12B-it-qat-mxfp8` — QAT-quantised variant optimised specifically for Apple Silicon Metal. Same quality, potentially faster.
- **Slot 2b:** `Qwen3-30B-A3B-GGUF` — Mixture-of-Experts with only 3B active parameters. Much faster inference, lower memory, but less capable than the dense 27B.

**Where models go:**

- MLX models → `~/AI/models/mlx/<slot-name>/` (full directory download)
- GGUF models → `~/AI/models/gguf/<publisher>/` (single `.gguf` file)

**llama-server launch scripts:** For each GGUF model downloaded, the installer writes a launch script to `~/AI/scripts/llama-server-<slot>.sh` with tuned sampling parameters (temperature 0.6, top-p 0.95, top-k 20). Edit these to taste.

**To change models later:** Edit the slot definitions in `lib/models.sh`, re-run step 7 to download, then re-run step 6 to update the LiteLLM config.

**Source:** `lib/models.sh`

---

## 9. Step 8 — LaunchAgents

```bash
./install.sh launchd
```

**What it does:** Generates macOS LaunchAgent `.plist` files for each service and optionally installs them into `~/Library/LaunchAgents/`. All services default to **not** starting at login — you opt in per service.

**Services managed:**

| Service | Label | What runs | When to enable |
| ------- | ----- | --------- | -------------- |
| LiteLLM | `ai.workstation.litellm` | `litellm --config .../config.yaml --port 4000` | Always (it's the central proxy) |
| llama-server | `ai.workstation.llama-server` | Your generated launch script (or bare `llama-server`) | If you use GGUF models regularly |
| Unsloth Studio | `ai.workstation.unsloth` | `unsloth studio -H 0.0.0.0 -p 8888` | If you use MLX models regularly |
| OpenJarvis | `ai.workstation.jarvis` | `jarvis` | If you use OpenJarvis |
| MCP memory | `ai.workstation.mcp-memory` | `node .../server-memory/dist/index.js` | If you want persistent memory for Claude Code |

**Recommendation:** Run everything manually for a week before enabling auto-start. Get comfortable with the services and their resource usage first.

**Manual service control:**

```bash
# Start a service
launchctl load ~/Library/LaunchAgents/ai.workstation.litellm.plist

# Stop a service
launchctl unload ~/Library/LaunchAgents/ai.workstation.litellm.plist

# Check status
launchctl list | grep ai.workstation
```

**Logs:** `~/AI/logs/<service>.log` and `~/AI/logs/<service>.err.log`

**Generated plists are stored in:** `~/AI/configs/launchd/` (canonical copies) and `~/Library/LaunchAgents/` (active copies).

**Source:** `lib/launchd.sh`

---

## 10. Step 9 — Doctor

```bash
./install.sh doctor
```

**What it does:** Runs a comprehensive smoke test across all installed components and prints a pass/fail table. This is the quickest way to verify your setup is working.

**What it checks:**

- Shell config (AI_HOME, PATH)
- Workspace structure and Git repo
- Homebrew, pyenv, Python 3.12, nvm, Node
- llama.cpp, Unsloth Studio, LiteLLM config
- Model files on disk
- LaunchAgent plists
- Client app installations and configs
- MCP server packages
- Symlinks
- Benchmark script

**When to run:** After initial setup, after any upgrades, or whenever something seems off.

**Source:** `lib/doctor.sh`

---

## 11. Step 10 — Clients

```bash
./install.sh clients
```

**What it does:** Installs AI coding assistants and configures each one to use LiteLLM at `localhost:4000/v1`. Presents a sub-menu so you can install them individually.

### Claude Code

- **What:** Anthropic's official CLI coding assistant
- **Install:** Homebrew cask or `curl -fsSL https://claude.ai/install.sh | bash`
- **Config:** `~/.claude/settings.json` — sets `apiUrl` to `http://localhost:4000` and embeds the LiteLLM key
- **Docs:** [docs.anthropic.com/en/docs/claude-code](https://docs.anthropic.com/en/docs/claude-code)

### LifeOS

- **What:** A personal knowledge system built on top of Claude Code
- **Install:** `curl -fsSL https://ourlifeos.ai/install.sh | bash`
- **Config:** Files placed in `~/.claude/USER/`
- **Docs:** [ourlifeos.ai](https://ourlifeos.ai)

### OpenJarvis

- **What:** Open-source AI assistant with conversation and tool capabilities
- **Install:** `curl -fsSL https://open-jarvis.github.io/OpenJarvis/install.sh | bash`
- **Config:** `~/AI/configs/openjarvis/config.toml` (symlinked from `~/.openjarvis/config.toml`)
- **Docs:** [github.com/open-jarvis/OpenJarvis](https://github.com/open-jarvis/OpenJarvis)

### OpenCode

- **What:** Terminal-based AI coding assistant
- **Install:** `brew install anomalyco/tap/opencode`
- **Config:** `~/.config/opencode/opencode.json`
- **Docs:** [opencode.ai](https://opencode.ai)

### Continue

- **What:** VS Code / JetBrains extension for AI-assisted development
- **Install:** The installer writes config only — install the extension from your IDE's marketplace
- **Config:** `~/.continue/config.yaml` — wires both the MLX and GGUF models as available providers
- **Docs:** [continue.dev/docs](https://continue.dev/docs)

### Aider

- **What:** AI pair programming tool that works with git
- **Install:** `uv tool install aider-chat`
- **Config:** `~/AI/configs/aider/.aider.conf.yml`
- **Docs:** [aider.chat](https://aider.chat)

### LiteLLM master key

The first time you run step 10, you'll be prompted to set a LiteLLM master key. This key is embedded in every client config as the API key. The default is `sk-local-change-me`.

**Change it** if your machine is on a shared network. All traffic stays on localhost, but the key prevents accidental access.

**Source:** `lib/clients.sh`

---

## 12. Step 11 — MCP servers

```bash
./install.sh mcp
```

**What it does:** Installs Model Context Protocol (MCP) servers and wires them into Claude Code and OpenJarvis. MCP servers give AI assistants the ability to interact with your filesystem, remember context across sessions, fetch web content, and work with git.

**Servers installed:**

| Server | What it does | Package | Docs |
| ------ | ------------ | ------- | ---- |
| filesystem | Read/write files in allowed directories | `@modelcontextprotocol/server-filesystem` | [github.com/modelcontextprotocol/servers](https://github.com/modelcontextprotocol/servers/tree/main/src/filesystem) |
| memory | Persistent memory store (knowledge graph) | `@modelcontextprotocol/server-memory` | [github.com/modelcontextprotocol/servers](https://github.com/modelcontextprotocol/servers/tree/main/src/memory) |
| fetch | Fetch and convert web pages to markdown | `@modelcontextprotocol/server-fetch` | [github.com/modelcontextprotocol/servers](https://github.com/modelcontextprotocol/servers/tree/main/src/fetch) |
| git | Git operations (log, diff, status, etc.) | `mcp-server-git` | [github.com/modelcontextprotocol/servers](https://github.com/modelcontextprotocol/servers/tree/main/src/git) |

**Configuration locations:**

- Claude Code: `~/.claude/settings.json` — `mcpServers` section
- OpenJarvis: `~/.openjarvis/config.toml` — `[mcp]` section

**Filesystem access:** The filesystem MCP server is configured with a list of allowed directories. By default this includes `~/AI`, `~/Documents`, `~/Desktop`, and your home directory. Edit the `args` in Claude Code's settings to change this.

**Source:** `lib/mcp.sh`

---

## 13. Step 12 — Symlinks

```bash
./install.sh symlinks
```

**What it does:** Replaces scattered application data directories with symlinks pointing into `~/AI`. This centralises all AI-related data for easier backup, migration, and disk space tracking.

**Current symlink candidates:**

| Original location | Linked to | Why |
| ------------------ | --------- | --- |
| `~/Library/Application Support/Unsloth/` | `~/AI/models/unsloth-cache` | Unsloth's model cache can grow large |
| `~/.openjarvis/data/` | `~/AI/data/openjarvis` | Conversation history and data |

**Optional step.** Skip this if you prefer applications to manage their own data directories.

**Source:** `lib/symlinks.sh`

---

## 14. Step 13 — Benchmark

```bash
./install.sh benchmark
```

**What it does:** Writes a standalone benchmarking script to `~/AI/scripts/benchmark.sh`. This script sends 10 fixed prompts (across code generation, reasoning, instruction following, factual recall, and summarisation) to LiteLLM and records latency and token counts.

**Usage:**

```bash
# Run against the first available model
bash ~/AI/scripts/benchmark.sh

# Target a specific model
bash ~/AI/scripts/benchmark.sh --model qwen3.6-27b

# Compare two result sets
bash ~/AI/scripts/benchmark.sh --diff ~/AI/benchmarks/results/2025-01-01_10-00 ~/AI/benchmarks/results/2025-01-02_10-00
```

**Results format:** Each prompt produces a JSON file in `~/AI/benchmarks/results/<timestamp>/` with latency, token counts, prompt text, and response text.

**Source:** `lib/benchmark.sh`

---

## 15. Architecture overview

```text
┌─────────────────────────────────────────────────────────┐
│                    Client applications                   │
│   Claude Code · OpenCode · Continue · Aider · Jarvis    │
│                          │                               │
│                   localhost:4000/v1                       │
│                          │                               │
│                  ┌───────┴────────┐                      │
│                  │    LiteLLM     │  ← central proxy     │
│                  │  (port 4000)   │                      │
│                  └───┬────────┬───┘                      │
│                      │        │                          │
│              :8888   │        │   :8080                  │
│         ┌────────────┴─┐  ┌──┴───────────┐              │
│         │   Unsloth    │  │ llama-server  │              │
│         │   Studio     │  │              │              │
│         │  (MLX models)│  │(GGUF models) │              │
│         └──────────────┘  └──────────────┘              │
│                                                          │
│   ~/AI/models/mlx/          ~/AI/models/gguf/           │
└─────────────────────────────────────────────────────────┘
```

**Key design decisions:**

- **Single proxy.** All clients talk to LiteLLM. You swap models by editing one config file, not six.
- **Two runtimes.** MLX (via Unsloth) for Apple Silicon-optimised inference. GGUF (via llama.cpp) for the widest model compatibility.
- **Idempotent steps.** Every step checks before acting. Re-running is always safe.
- **Opt-in services.** Nothing starts at login unless you explicitly enable it.

---

## 16. Day-to-day usage

### Starting everything manually

```bash
# 1. Start LiteLLM (required)
litellm --config ~/AI/configs/litellm/config.yaml --port 4000 &

# 2. Start your preferred runtime
#    For MLX models:
unsloth studio -H 0.0.0.0 -p 8888 &
#    For GGUF models:
bash ~/AI/scripts/llama-server-qwen3.6-27b.sh &

# 3. Verify
curl -s http://localhost:4000/v1/models | jq '.data[].id'
```

### Checking what's running

```bash
launchctl list | grep ai.workstation
```

### Viewing logs

```bash
tail -f ~/AI/logs/litellm.log
tail -f ~/AI/logs/llama-server.err.log
```

### Updating models

1. Edit slot definitions in `lib/models.sh`
2. Run `./install.sh models` to download
3. Run `./install.sh runtimes` to update LiteLLM config
4. Restart LiteLLM

### Updating runtimes

```bash
brew upgrade llama.cpp
# Then regenerate LaunchAgent plists with updated binary paths:
./install.sh launchd
```

### Running doctor

```bash
./install.sh doctor
```

---

## 17. Customisation

### Using different models

Edit `lib/models.sh` — the `_model_slots()` function. Each line follows this format:

```text
SLOT_NAME|HF_REPO|FILENAME_GLOB|LOCAL_SUBDIR|FORMAT|DESCRIPTION
```

- **SLOT_NAME** — Short identifier, used in LiteLLM config and client configs
- **HF_REPO** — Hugging Face repository (e.g. `mlx-community/gemma-4-12B-it-8bit`)
- **FILENAME_GLOB** — For GGUF: the specific file to download. Empty for MLX (downloads whole repo)
- **LOCAL_SUBDIR** — Path relative to `~/AI/models/`
- **FORMAT** — `mlx` or `gguf`

### Using a cloud fallback

Uncomment the cloud fallback section in `~/AI/configs/litellm/config.yaml`:

```yaml
  - model_name: claude-opus
    litellm_params:
      model: anthropic/claude-opus-4-5
      api_key: os.environ/ANTHROPIC_API_KEY
```

Then set `export ANTHROPIC_API_KEY=sk-ant-...` in your shell.

### Changing the LiteLLM port

Edit `~/AI/configs/litellm/config.yaml` and update the launchd plist. All client configs hardcode `localhost:4000` — you'll need to regenerate them (delete configs, re-run step 10).

### Custom AI_HOME

```bash
export AI_HOME=/Volumes/external/AI
./install.sh          # all steps will use the new location
```

---

## 18. Upstream references

Quick links to documentation for every major piece of software this installer manages.

| Software | What it is | Docs |
| -------- | ---------- | ---- |
| Homebrew | macOS package manager | [brew.sh](https://brew.sh) |
| pyenv | Python version manager | [github.com/pyenv/pyenv](https://github.com/pyenv/pyenv) |
| nvm | Node.js version manager | [github.com/nvm-sh/nvm](https://github.com/nvm-sh/nvm) |
| uv | Python package installer | [docs.astral.sh/uv](https://docs.astral.sh/uv/) |
| llama.cpp | GGUF model inference engine | [github.com/ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp) |
| mlx-lm | Apple MLX language model framework | [github.com/ml-explore/mlx-lm](https://github.com/ml-explore/mlx-lm) |
| Unsloth Studio | MLX inference UI | [unsloth.ai](https://unsloth.ai) |
| LiteLLM | OpenAI-compatible proxy | [docs.litellm.ai](https://docs.litellm.ai) |
| Hugging Face Hub | Model hosting and downloads | [huggingface.co/docs/huggingface_hub](https://huggingface.co/docs/huggingface_hub) |
| Claude Code | Anthropic CLI coding assistant | [docs.anthropic.com/en/docs/claude-code](https://docs.anthropic.com/en/docs/claude-code) |
| LifeOS | Personal knowledge system | [ourlifeos.ai](https://ourlifeos.ai) |
| OpenJarvis | Open-source AI assistant | [github.com/open-jarvis/OpenJarvis](https://github.com/open-jarvis/OpenJarvis) |
| OpenCode | Terminal AI coding assistant | [opencode.ai](https://opencode.ai) |
| Continue | IDE AI extension (VS Code / JetBrains) | [continue.dev/docs](https://continue.dev/docs) |
| Aider | AI pair programming with git | [aider.chat](https://aider.chat) |
| MCP | Model Context Protocol | [modelcontextprotocol.io](https://modelcontextprotocol.io) |
| MCP servers | Reference server implementations | [github.com/modelcontextprotocol/servers](https://github.com/modelcontextprotocol/servers) |
