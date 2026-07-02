# AI Workstation Installer

Interactive, idempotent installer for an Apple Silicon AI workstation.
Manages the `~/AI` workspace, runtimes, models, shell config, and launchd services.

## Quick start

```bash
chmod +x install.sh
./install.sh
```

Or run a single step directly:

```bash
./install.sh doctor       # check current state
./install.sh workspace    # create ~/AI directory structure
./install.sh shell        # configure shell rc file
./install.sh homebrew     # install Homebrew packages
./install.sh python       # install pyenv + Python 3.12 + mlx-lm + LiteLLM
./install.sh node         # install nvm + Node LTS
./install.sh runtimes     # install llama.cpp + Unsloth Studio
./install.sh models       # download first models
./install.sh launchd      # manage LaunchAgent services
```

## Requirements

- macOS 14 (Sonoma) or newer
- Apple Silicon (M-series)
- Internet connection for initial installs

Xcode Command Line Tools are installed automatically if missing.

## Phases

This installer covers **Phase 1 (foundation)** only.

| Phase | Scope |
| ----- | ----- |
| 1 (this) | Runtimes, models, shell, LaunchAgents |
| 2 (future) | LifeOS, OpenJarvis, Claude Code, Continue, Aider |
| 3 (future) | Benchmarks, MTP tuning, MCP servers, automation |

## Structure

```
install.sh        main entry point
lib/
  common.sh       global variables and hardware detection
  ui.sh           colors, menus, status output
  filesystem.sh   ~/AI workspace layout
  shell.sh        shell rc configuration
  homebrew.sh     Homebrew packages
  python.sh       pyenv, Python 3.12, mlx-lm, LiteLLM
  node.sh         nvm, Node LTS
  runtime.sh      llama.cpp, Unsloth Studio
  models.sh       model downloads
  launchd.sh      LaunchAgent management
  doctor.sh       Phase 1 smoke test
```

## AI_HOME

All workspace paths derive from `AI_HOME` (default: `~/AI`).
Override before running:

```bash
AI_HOME=/Volumes/external/AI ./install.sh
```
