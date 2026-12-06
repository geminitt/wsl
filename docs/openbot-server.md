# OpenBot Server in WSL

Run the [OpenBot](https://github.com/nightly-labs/openbot) self-hosted server inside Ubuntu WSL and
drive it from OpenBot Desktop on Windows. Agents execute in WSL and reuse the coding agents that
mise manages, the existing credentials and the existing projects.

> [!WARNING]
> OpenBot does not support or test WSL2. The self-hosted install is tested on Ubuntu 24.04; this
> setup was installed and verified by hand on Ubuntu 26.04.1 (WSL2, x86_64) with OpenBot 0.82.0.

---

## Architecture

| Component | Where | Managed by |
| --- | --- | --- |
| OpenBot Desktop | Windows | OpenBot Windows installer; client only, all providers off |
| OpenBot Server | WSL, `openbot.service` | OpenBot's own installer and updater (system layer) |
| Server dependencies (Xvfb, Openbox, gnome-keyring, bubblewrap, socat, Electron libraries, …) | WSL | APT, installed by OpenBot's installer, **not** listed in [`list-packages.txt`](../packages-manager/apt/list-packages.txt) |
| Codex, Claude Code | WSL | mise ([`config.toml`](../packages-manager/mise/config.toml)); OpenBot runs them through `OPENBOT_*_PATH` |

OpenBot Server ships no APT repository, mise backend or conda package. It is a system service with
its own installer, like Docker Engine is a system component installed from its vendor's source. Its
APT dependencies change with each OpenBot release and its updater installs them, so they are not
copied into this repository's package list.

Desktop and server connect over WebRTC. Signalling goes through the OpenBot account service
(`api.openbot.run`), so an OpenBot account and Internet access are required. The server listens on
no port. SSH and Tailscale are not needed on a single machine.

---

## Install

Back up the distribution first (PowerShell):

```powershell
wsl --export Ubuntu-26.04 D:\backup\ubuntu-before-openbot.tar
```

In a real WSL terminal (sudo needs a TTY; a `!` command inside Claude Code cannot authenticate):

```bash
curl -fsSL https://raw.githubusercontent.com/nightly-labs/openbot/main/scripts/install-server.sh -o /tmp/openbot-install.sh
less /tmp/openbot-install.sh
sudo bash /tmp/openbot-install.sh --user "$(whoami)"
```

`--user "$(whoami)"` runs OpenBot and its agents as your own user (home `~`) instead of a new
system user `openbot` (home `/var/lib/openbot`). Without it, agents cannot use mise, your
credentials or your projects. The choice is fixed: a reinstall refuses another `--user`.

Before creating any agent, install the [drop-in](../packages-manager/openbot/openbot.service.d/override.conf)
that pins the mise-managed agents:

```bash
sudo install -D -m 0644 packages-manager/openbot/openbot.service.d/override.conf \
  /etc/systemd/system/openbot.service.d/override.conf
sudo systemctl daemon-reload
sudo openbot restart
sudo openbot login --name wsl-g3m
```

Without the drop-in, OpenBot finds the CLIs by running `$SHELL -lic` (the full `.zshrc`, with a
5-second limit) and still offers its own managed copies as updates. On a server it also downloads
its own Codex automatically when it judges the system Codex incomplete.

On Windows, install OpenBot Desktop, sign in with the same email, turn off every provider of the
local Windows host, and open the server.

### Turn off unused providers

OpenBot enables OpenCode by default (its free models need no account) and downloads its own copy to
`~/.config/OpenBot/provider-runtimes/opencode` on first start. Turn it off in Server settings >
Providers. The downloaded copy could not be deleted from the app here; it stays on disk but does not
run while the provider is off. To use OpenCode, add it to mise and set `OPENBOT_OPENCODE_PATH` in
the drop-in instead (OpenBot uses an installed copy only with the same major version as its pin).

`provider-runtimes/bun` is OpenBot's internal tool runtime, not an agent; leave it.

---

## Verify

```bash
openbot status                                   # version, account, "online"
systemctl cat openbot.service | tail -n 4        # the drop-in is loaded
tr '\0' '\n' </proc/"$(pgrep -u "$USER" -f /opt/OpenBot/app/openbot | head -1)"/environ \
  | grep OPENBOT_                                # OPENBOT_SERVER, OPENBOT_CODEX_PATH, OPENBOT_CLAUDE_PATH
openbot logs | grep 'Resolved a provider CLI'    # codex and claude with "source":"system"
ls ~/.config/OpenBot/provider-runtimes           # no codex or claude directory
```

---

## Operations

| Task | Command |
| --- | --- |
| State, logs | `openbot status`, `openbot logs -f` |
| Start, stop, restart | `sudo openbot start\|stop\|restart` |
| Update OpenBot | `sudo openbot update` |
| After `mise upgrade codex claude` | `sudo openbot restart` (the `latest` symlinks move) |
| Limit memory | `sudo systemctl edit openbot.service`, add `MemoryMax=8G`, restart |

- Do not run `mise prune` while agents run: it can remove the binary a running agent uses.
- `openbot-update.timer` stages new releases hourly. A staged release, and the APT packages it
  lists, is applied at the next service start even when automatic updates are off in the app.
- WSL does not start with Windows. Check that the server stays online after all WSL terminals close
  (`.wslconfig` sets `vmIdleTimeout`). If it goes offline, keep the distribution running, for
  example with a logon task running `wsl.exe -d Ubuntu-26.04 --exec sleep infinity`.

---

## Security

Agents run with `danger-full-access` and `approvalPolicy: never` as your user. They therefore have:

- Membership in the `docker` group, which is root-equivalent.
- `~/.ssh` keys and the `gh`, `hf` and other tokens in your home.
- Windows files under `/mnt/c` and Windows executables through WSL interop.

This is the cost of reusing the existing environment. For isolation, install with the default
`openbot` user instead, sign Claude and Codex in again as that user, and share projects through a
group; the drop-in paths then need read and execute access to the mise install directories.

AppArmor is not active in the WSL kernel (`/sys/kernel/security/apparmor` is absent), so the
installer writes `/etc/apparmor.d/openbot-hosted` without loading it.

---

## Footprint and removal

The install creates:

| Path | Content |
| --- | --- |
| `/opt/OpenBot`, `/usr/local/bin/openbot` | Application, server scripts, CLI |
| `/etc/systemd/system/openbot*.{service,timer,path}` | `openbot`, `openbot-update`, `openbot-update-apply`, `openbot-update-request` units, enabled |
| `/etc/systemd/system/openbot.service.d/override.conf` | This repository's drop-in |
| `/etc/apparmor.d/openbot-hosted` | Profile, unused in WSL |
| `/srv/openbot-hosted`, `/srv/openbot-keyring` | Keyring that encrypts OpenBot data, and its root-only copy |
| `~/.config/OpenBot`, `~/.config/openbot-hosted` | Database, settings, provider runtimes |
| `~/OpenBot/Agents/<id>`, `~/OpenBot/Shared` | Agent workspaces and shared files |
| APT packages | From OpenBot's `packages.txt` and `optional-packages.txt` |

Remove:

```bash
sudo openbot uninstall          # signs out; removes /opt/OpenBot, units, profile, command
sudo rm -rf /etc/systemd/system/openbot.service.d /srv/openbot-hosted /srv/openbot-keyring
rm -rf ~/.config/OpenBot ~/.config/openbot-hosted ~/OpenBot
```

The keyring and the data in `~` belong together: keep or delete both. `uninstall` does not remove
the APT packages; review them with `apt-mark showmanual` before removing any. Remove the server from
the server list of the account in the app.
