<div align="center">

# WSL

[![WSL](https://img.shields.io/badge/WSL2-Ubuntu--26.04-498AF2?style=for-the-badge)](https://ubuntu.com/wsl)
[![Version](https://img.shields.io/badge/VERSION-0.1.0-A19654?style=for-the-badge)](https://github.com/geminitt/wsl)
[![License](https://img.shields.io/badge/LICENSE-MIT-6B7F4E?style=for-the-badge)](./LICENSE)

**Workflow for AI**

</div>

---

## Prerequisites

| Requirement | Notes |
| --- | --- |
| Windows 11 | WSL2 support required |
| WSL2 | Ubuntu 26.04 LTS |
| NVIDIA Windows driver | Optional; required only for NVIDIA GPU workloads in WSL |

---

## Architecture

> NOTE: Wezterm will not be used in this architecture because Windows Terminal is better suited to the Windows OS. I'm still waiting for the Ghostty terminal to be released on Windows 🫤~~~

**Roadmap update (2026-10-27):** The Ghostty team has dropped plans for an official Windows GUI, while `libghostty` continues to support Windows. See the [Ghostty 1.4.0 roadmap](https://ghostty.org/docs/install/release-notes/1-4-0#roadmap).

<p align="center">
  <img src="./docs/architecture.packages-manager.png" alt="WSL architecture" width="450">
</p>

**Tooling philosophy:**

- `apt` manages Ubuntu system packages, native libraries, build dependencies, and system-level services.
- `mise` manages developer tools, coding agents, and standalone runtimes used across projects.
- `pixi` manages isolated, reproducible project environments, including language runtimes, dependencies, and CUDA libraries when needed. `pixi global` manages shared CLI tools distributed through conda-forge, without `uv`.

**Principle:** Each tool has one primary package manager. Project dependencies belong to Pixi; shared development tools belong to mise; system-level dependencies belong to APT.

**Exception:** Third-party system services that ship their own installer and updater stay with it and are documented in `docs/`, not added to the APT package list. See [OpenBot Server in WSL](./docs/openbot-server.md).

---

## Setup

### Windows side

Run in PowerShell:

```powershell
wsl --update
wsl --list --online                    # Check the distribution name
wsl --install -d Ubuntu-26.04         # Install the chosen distribution
```

**Optional — WSL resource limits:**

Download [`.wslconfig`](./.wslconfig) to a directory on Windows and adjust its `memory`, `processors`, and `swap` settings for your host. From that directory, run:

```powershell
Copy-Item .\.wslconfig "$env:USERPROFILE\.wslconfig"
wsl --shutdown                       # Stops all WSL distributions
```

The checked-in limits reflect the original machine and are not defaults for every host. The Windows-side NVIDIA driver, when needed, is installed on Windows, not inside Ubuntu WSL.

### WSL side

Open Ubuntu WSL and run:

```bash
sudo apt update && sudo apt install -y git
git clone https://github.com/geminitt/wsl.git ~/wsl
cd ~/wsl
./install.sh
```

The installer starts with an **interactive mode selector** (no CLI flags):

- **Full installation:** configure OS packages and developer tools, asking before Docker/NVIDIA changes, global Pixi sync, and dotfile replacements. On an existing Docker installation, updates are **off by default** to protect running containers.
- **Symlinks only:** update the tracked Zsh, Zellij, mise, and Pixi links without `sudo`, package installation, Docker changes, Zinit installation, or Pixi global synchronization. Existing conflicting files are preserved unless you approve a timestamped backup and replacement.
- **Exit:** make no changes.

Full installation proceeds as follows:

1. Install the APT pin [`no-nvidia-linux-driver.pref`](./packages-manager/apt/preferences.d/no-nvidia-linux-driver.pref), then install Ubuntu packages declared in [`list-packages.txt`](./packages-manager/apt/list-packages.txt).
2. Optionally install Docker Engine from Docker's official APT repository; ask separately about Docker group membership (root-equivalent access).
3. If an NVIDIA GPU is available in WSL, optionally install the CUDA toolkit (`cuda-toolkit` from NVIDIA's `wsl-ubuntu` repo), GPU monitoring, and configure NVIDIA Container Toolkit for Docker.
4. Install mise and the shared tools in [`config.toml`](./packages-manager/mise/config.toml).
5. Install Pixi and ask before synchronizing [`pixi-global.toml`](./packages-manager/pixi/pixi-global.toml). Sync may remove global environments absent from the manifest.
6. Install Zinit, link Zsh/Zellij configuration files, and optionally make Zsh the default shell.
7. Ask for the Git `user.name` and `user.email` when they are not set (leave empty to skip), and clone the [Neovim config](https://github.com/geminitt/neovim) into `~/.config/nvim` over HTTPS.

**NVIDIA drivers in WSL2:** CUDA in WSL2 comes from the Windows NVIDIA driver, which WSL maps in as a stub `libcuda.so`. A Linux NVIDIA driver package overwrites it and breaks GPU access ([NVIDIA CUDA on WSL guide](https://docs.nvidia.com/cuda/wsl-user-guide/index.html)). The APT pin gives `cuda-drivers*`, `nvidia-driver-*`, `nvidia-open*`, `nvidia-dkms-*`, `libnvidia-compute-*` and `xserver-xorg-video-nvidia-*` priority `-1`, so APT refuses to install them, also as dependencies. This also blocks Ubuntu's `nvidia-cuda-toolkit`, which depends on `libnvidia-compute-*`. Do not run `sudo apt install nvidia-cuda-toolkit`: it fails with unsatisfied dependencies by design. The installer instead adds NVIDIA's [`wsl-ubuntu` CUDA repo](https://developer.download.nvidia.com/compute/cuda/repos/wsl-ubuntu/x86_64/) (via `cuda-keyring`) and installs `cuda-toolkit`, which contains no driver; `nvcc` lands in `/usr/local/cuda/bin`, which `.zshenv` adds to `PATH`. Alternatively, keep CUDA inside Pixi environments. The installer warns when a driver package is already installed; remove it manually.

**Pinned tool versions:** Most mise tools track `latest`. `node` follows major version 24, and `neovim` and `zellij` are pinned to exact versions. `zellij/config.kdl` redefines every keybinding, so check its action names against the release notes before you raise the `zellij` version.

Existing conflicting dotfiles are preserved unless you approve their replacement; the original file is then saved with a timestamped `.bak.*` name. Re-running the script skips symlinks already pointing to the correct files. The installer does not remove conflicting Docker packages or manage Windows settings.

**Post-installation:** Reopen WSL if you changed the default shell or joined the Docker group. Authenticate services individually:

```bash
gh auth login
claude                   # Follow the interactive login instructions
hf auth login
```

For NVIDIA Docker support, verify after the runtime is configured:

```bash
sudo docker run --rm --gpus all ubuntu nvidia-smi
```

The installer reports `SUCCESS`, `SKIPPED`, `PENDING`, and `BLOCKED` states; blocked operations return a nonzero exit code. A `SKIPPED` step is not automatically a failure. GPU runtime changes requiring a Docker restart are never applied to the running daemon without confirmation.

Offline regression tests (no system package changes):

```bash
python3 -m unittest discover -s tests -v
```

**Note:** Full installation still requires an end-to-end run on the target Ubuntu WSL machine, including Docker Engine, systemd, NVIDIA GPU access and live tool downloads. Mocked tests do not substitute for a real installation.
