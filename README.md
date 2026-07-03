# AI Workstation Installer

Interactive, idempotent installer for an Apple Silicon AI workstation.
Manages the `~/AI` workspace, runtimes, models, shell config, launchd services, MCP servers, and client apps.

All steps are safe to re-run — each checks before acting.

For a detailed walkthrough of every step, defaults, and upstream docs, see **[GUIDE.md](GUIDE.md)**.

## Requirements

- macOS 14 (Sonoma) or newer
- Apple Silicon (M-series chip)
- 36 GB unified memory recommended for default model sizes
- Internet connection for initial installs

Xcode Command Line Tools are installed automatically if missing.

## Quick start

```bash
chmod +x install.sh
./install.sh          # interactive menu (recommended for first run)
```

For a fresh machine, run steps in order via the menu or CLI:

```bash
./install.sh workspace    # 1. create ~/AI directory structure
./install.sh shell        # 2. configure shell rc file (AI_HOME, PATH)
./install.sh homebrew     # 3. install Homebrew packages (llama.cpp, jq, git, etc.)
./install.sh python       # 4. pyenv + Python 3.12 + mlx-lm + LiteLLM
./install.sh node         # 5. nvm + Node LTS
./install.sh runtimes     # 6. llama.cpp verify + Unsloth Studio + LiteLLM config
./install.sh models       # 7. download models (prompted per slot, skippable)
./install.sh launchd      # 8. configure LaunchAgent auto-start services
./install.sh doctor       # 9. smoke test — verify everything is working
./install.sh clients      # 10. install + configure AI client apps
./install.sh mcp          # 11. install MCP servers + wire Claude Code + OpenJarvis
./install.sh symlinks     # 12. replace app data dirs with ~/AI symlinks (optional)
./install.sh benchmark    # 13. write ~/AI/scripts/benchmark.sh
```

## Models

Default model slots (configured in `lib/models.sh`):

| Slot | Model | Size | Runtime | Purpose |
| ---- | ----- | ---- | ------- | ------- |
| 1 (default) | `mlx-community/gemma-4-12B-it-8bit` | ~13 GB | Unsloth Studio (port 8888) | Daily reasoning / chat |
| 1b (alt) | `mlx-community/gemma-4-12B-it-qat-mxfp8` | ~13 GB | Unsloth Studio | Apple Silicon optimised (QAT + mxfp8) |
| 2 (default) | `unsloth/Qwen3.6-27B-MTP-GGUF` — Q4_K_XL | ~18 GB | llama-server (port 8080) | Heavy coding / fallback |
| 2b (alt) | `unsloth/Qwen3-30B-A3B-GGUF` — Q4_K_XL | ~18 GB | llama-server | MoE alternative (3B active params) |
| 3 | `mlx-community/GLM-Z1-32B-0414-4bit` | ~20 GB | Unsloth Studio | Deep reasoning |
| 4 | `mlx-community/gemma-3-4b-it-4bit` | ~3 GB | Unsloth Studio | Utility / background tasks |

Uncomment alternative slots in `lib/models.sh` to use them instead.

## Services

All clients connect through LiteLLM at `http://localhost:4000/v1`.

| Service | Port | LaunchAgent label |
| ------- | ---- | ----------------- |
| LiteLLM proxy | 4000 | `ai.workstation.litellm` |
| llama-server (GGUF) | 8080 | `ai.workstation.llama-server` |
| Unsloth Studio (MLX) | 8888 | `ai.workstation.unsloth` |
| OpenJarvis | — | `ai.workstation.jarvis` |
| MCP memory server | — | `ai.workstation.mcp-memory` |

LaunchAgents are opt-in — run step 8 (`launchd`) to enable the ones you want.
Recommended startup order: LiteLLM → llama-server → Unsloth → jarvis → mcp-memory.

## Client apps

Installed by step 10 (`clients`). All pre-configured to use LiteLLM:

| App | Config location |
| --- | --------------- |
| Claude Code | `~/.claude/settings.json` |
| LifeOS | `~/.claude/USER/` |
| OpenJarvis | `~/AI/configs/openjarvis/config.toml` |
| OpenCode | `~/.config/opencode/opencode.json` |
| Continue | `~/.continue/config.yaml` |
| Aider | `~/AI/configs/aider/.aider.conf.yml` |

## MCP servers

Installed by step 11 (`mcp`). Configured in Claude Code's `~/.claude/settings.json`:

| Server | Package | Invocation |
| ------ | ------- | ---------- |
| filesystem | `@modelcontextprotocol/server-filesystem` | `npx -y` |
| memory | `@modelcontextprotocol/server-memory` | `npx -y` + LaunchAgent |
| fetch | `@modelcontextprotocol/server-fetch` | `npx -y` |
| git | `mcp-server-git` | `uvx` |

## Benchmark

After running step 13, a standalone benchmark script is available:

```bash
bash ~/AI/scripts/benchmark.sh                       # run 10-prompt set against first model
bash ~/AI/scripts/benchmark.sh --model qwen3.6-27b   # target a specific model
bash ~/AI/scripts/benchmark.sh --diff <dir1> <dir2>  # compare two result sets
```

Results are saved to `~/AI/benchmarks/results/<YYYY-MM-DD_HH-MM>/`.

Environment variable overrides:

- `LITELLM_BASE` — proxy URL (default: `http://localhost:4000`)
- `AI_HOME` — workspace root (default: `~/AI`)

## Testing

```bash
bash test.sh            # run all tests (syntax + pure functions)
bash test.sh --syntax   # syntax-check only
```

Tests run in a temp directory — safe to execute anywhere without side effects.

## Uninstall

```bash
bash uninstall.sh             # interactive tier menu
bash uninstall.sh --dry-run   # preview without changes
```

Tiers (run individually or all at once):

1. Stop LaunchAgent services
2. Remove LaunchAgent plist files
3. Remove client configurations
4. Uninstall MCP servers
5. Uninstall client applications
6. Undo symlink replacements
7. Remove shell config (AI_HOME from rc)
8. Remove `~/AI` workspace (destructive — requires typing `DELETE`)

## Troubleshooting

- **LiteLLM not starting** — Ensure `litellm` is on PATH: `command -v litellm`. If installed via `uv tool`, open a new terminal. Check `~/AI/logs/litellm.err.log`.
- **nvm not found after install** — Open a new terminal to pick up shell rc changes. Verify with `type nvm`.
- **LaunchAgent not running** — Run `launchctl list | grep ai.workstation` to check status. Re-run step 8 after upgrading runtimes to regenerate plists with updated paths.
- **Benchmark shows wrong latency** — macOS `date` lacks millisecond precision. The benchmark script uses `gdate` (Homebrew coreutils) or falls back to `python3`. Ensure Homebrew is installed.
- **Model names don't match client configs** — If you changed models after initial setup, delete the write-once config files (Continue, Aider, OpenCode) and re-run step 10.

## Security notes

- **LiteLLM master key**: The default key `sk-local-change-me` is embedded in all client configs. Change it in `~/AI/configs/litellm/config.yaml` before exposing to any network, then delete and regenerate client configs.
- **curl | bash**: Homebrew, Unsloth Studio, LifeOS, and OpenJarvis install via `curl | bash`. Each is gated behind a confirmation prompt. Review the install scripts at their source URLs before confirming.
- **LaunchAgent paths**: Plist files snapshot binary paths at generation time. After upgrading runtimes (e.g., `brew upgrade llama.cpp`), re-run step 8 to refresh plists.

## Phases

| Phase | Status | Scope |
| ----- | ------ | ----- |
| 1 | ✅ complete | Runtimes, models, shell, LaunchAgents |
| 2 | ✅ complete | LifeOS, OpenJarvis, Claude Code, OpenCode, Continue, Aider |
| 3 | ✅ complete | MCP servers, config-driven LiteLLM routing, benchmarks, symlink cleanup |

## Structure

```text
install.sh          main entry point (menu + CLI dispatch)
test.sh             lightweight regression tests (syntax + pure functions)
uninstall.sh        multi-tiered interactive uninstaller
lib/
  common.sh         global variables, AI_HOME paths, hardware detection
  ui.sh             colors, menus, status output helpers
  filesystem.sh     ~/AI workspace directory layout
  shell.sh          shell rc configuration (AI_HOME, PATH exports)
  homebrew.sh       Homebrew package installs
  python.sh         pyenv, Python 3.12, mlx-lm, LiteLLM
  node.sh           nvm, Node LTS
  runtime.sh        llama.cpp, Unsloth Studio, LiteLLM config + routing upgrade
  models.sh         model slots, downloads, llama-server starter scripts
  launchd.sh        LaunchAgent plist generation and management
  doctor.sh         smoke test for all phases (pass/fail table)
  clients.sh        AI client installs + configs (Phase 2)
  mcp.sh            MCP server installs + Claude Code/OpenJarvis config (Phase 3)
  symlinks.sh       replace app data dirs with ~/AI symlinks (Phase 3)
  benchmark.sh      writes ~/AI/scripts/benchmark.sh (Phase 3)
```

## AI_HOME

All workspace paths derive from `AI_HOME` (default: `~/AI`).
Override before running:

```bash
AI_HOME=/Volumes/external/AI ./install.sh
```

Key subdirectories created by step 1:

```text
~/AI/
  models/           downloaded model files (mlx/ and gguf/ subdirs)
  configs/          all app config files (git-tracked)
  scripts/          generated launcher and benchmark scripts
  logs/             service log output
  benchmarks/       benchmark results
  bin/              optional local binaries
```
