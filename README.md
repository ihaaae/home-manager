# Linux user environment

This repository uses Nix and Home Manager to manage one user’s environment across multiple Linux machines. Each machine shares the same command-line tools and terminal settings. A separate installer manages Tailscale system-wide. Home Manager leaves system services, other users’ accounts, and individual projects alone.

This repository has no continuous integration (CI). Pushing changes to GitHub does not run checks or update any machine. Each machine picks up changes when you apply the configuration there.

## Components

| Component | Role |
| --- | --- |
| Nix | Builds the software and configuration described in this repository. |
| Home Manager | Applies the configuration to the user account. It installs everyday tools such as Git, configures Bash and Zsh, and defines background services. |
| mise | Installs the default versions of Python, uv, Node.js, and pnpm. Projects can override these defaults. |
| systemd | Runs Amp Runner, REX, and the personal proxy under the user account. It also schedules proxy updates. |
| Amp Runner | Runs threads on the selected machine and provides Terminal and Portal. It fetches the secrets and environment variables that apply to each thread from Amp and makes them available to shell commands, MCP servers, and plugins. |

## Repository structure

All machines use `home.nix` for common packages, programs such as Git and Vim, and the command search order for shells and agent services. In `flake.nix`, a800, h100, and 3090 use `home`. Assign machines with a graphical desktop to `desktop`, as `pop-os` does, to include `desktop.nix`.

### Default editor

Home Manager installs Emacs without native compilation and sets `EDITOR` and `VISUAL` to `emacs`. On `pop-os`, Emacs uses Pure GTK (PGTK) to connect directly to Wayland. The servers keep the default Nixpkgs build, which supports both terminal sessions and X11 windows.

If `~/.emacs.d` is missing, activation clones [ihaaae/emacs.d](https://github.com/ihaaae/emacs.d) there. When upgrading from the old managed links, activation downloads the repository before removing the links and keeps local files and installed packages. Other existing directories stay untouched. The initial clone and first package installation need network access.

Edit the checkout directly and use `git -C ~/.emacs.d pull --ff-only` to update it. Home Manager does not update or roll back the checkout. Before returning to a generation that managed Emacs files, move the checkout aside to avoid file conflicts.

### Desktop terminal

Home Manager sets [Monstar](https://github.com/rockorager/monstar) as the default terminal in COSMIC. Press Super+T to open it. COSMIC Terminal remains available in the launcher. Each activation sets the two terminal associations in `~/.config/mimeapps.list` without changing other defaults. Rolling back does not undo those associations.

### Desktop keyboard

On `pop-os`, the COSMIC session starts xremap for the Keychron K3 Max in Mac mode. It needs permission to read that keyboard's event device and write to `/dev/uinput`. Home Manager does not grant device access. Without keyboard access the service can be running but waiting for a device.

With the keyboard connected over Bluetooth, run `sudo bash ~/.config/home-manager/install-keychron.sh` once, then `systemctl --user restart xremap.service`. The rule grants every process running as `luke` read access to raw keystrokes from that keyboard, including passwords. It matches the keyboard interface and Bluetooth address, not the mouse interface or other keyboards. A Home Manager rollback leaves this permission in place. To revoke it, stop xremap, remove `/etc/udev/rules.d/99-luke-keychron.rules` as administrator, reload udev rules and reconnect the keyboard.

Right Command keeps the original Super shortcuts, including Super+T. Left Command uses [the application shortcuts](xremap.yml). For example, Command+C copies in Monstar and Helium, while Ctrl+C still interrupts a terminal command. Unassigned left Command combinations do nothing. Ctrl+Left/Right switches workspaces in every application. Use left Option+Left/Right to move by word in supported text fields. Ctrl+Space still switches input methods.

In graphical Emacs, enable `my-mac-keys-mode` for left Command editing shortcuts. xremap sends Super instead of Ctrl so Emacs keeps its own Ctrl bindings. For Command+A, Command+X and Command+arrows, xremap adds Ctrl+Alt to avoid COSMIC shortcuts.

Run `systemctl --user stop xremap.service` to restore native input for the session and `systemctl --user start xremap.service` to resume. If the keyboard disconnects with Command down, tap left Command after reconnecting to release the shortcut mode.

### Desktop browser

On `pop-os`, `switch.sh` installs [Helium](https://github.com/imputnet/helium-linux/releases) under `~/.local/opt` and sets it as the default browser. The first installation and version changes download the official binary archive through sing-box and verify its SHA-256. If the proxy is unavailable, start sing-box and run `switch.sh` again.

The user installation takes precedence over any system copy. It needs no `sudo` and receives updates through this repository, independently of APT. Rolling back Home Manager leaves the browser, launcher and default associations in place.

### Workstation sleep

On `pop-os`, COSMIC keeps the workstation running when idle on AC power so background jobs continue. The display still turns off after 15 minutes by default. Screen locking and manual suspend remain available.

### Personal proxy

The updater adds missing HTTPS rule sets and keeps existing local sources. DMIT publishes the Sukka domestic domain list without a routing rule so older clients can still refresh their subscriptions. In Rule mode, the updated client checks explicit exceptions first, then sends domains on the Sukka list directly before checking the existing mainland China domain and IP lists. Global and Direct modes keep their previous behavior.

`desktop.nix` sets the GNOME proxy settings and the systemd user environment to use sing-box at `127.0.0.1:2081`. Localhost and `*.ts.net` bypass the proxy. Applications that ignore both settings still connect directly. Sign out and back in after the first activation so existing launchers inherit the settings.

The subscription routes all of `tailscale.com` directly. The updater sends only the public website (`tailscale.com`, `www.tailscale.com`, and `wwwv2.tailscale.com`) through the proxy selector. The Tailscale client, daemon, and control servers keep their direct routes.

Unlike the shell, desktop applications keep their proxy settings when sing-box stops. Restore the subscription and start sing-box before relying on desktop network access.

### Chinese fonts and input on desktop machines

On `pop-os`, applications that use Fontconfig fall back to Noto CJK Simplified Chinese for Han characters in English text. Japanese, Korean and Traditional Chinese language tags select regional glyphs. Restart open applications after applying the configuration.

Flatpak shares the host's fonts but not its Fontconfig rules. Each activation copies the same rule into each installed app's `~/.var/app/<app-id>/config/fontconfig/conf.d/50-home-manager-cjk.conf` without granting extra permissions. Run `bash ~/.config/home-manager/switch.sh` after installing a new Flatpak app. Activation skips linked paths and locally edited copies. These are ordinary files, so rolling back to a generation without this activation step leaves them in place.

Fcitx 5 starts with the graphical session. Press Ctrl+Space to switch between the US keyboard and Rime. On `pop-os`, Rime uses 小鹤音形 (Flypy). For example, type `uyu;` to select 实验室.

The repository includes the Flypy configuration, Lua scripts and dictionaries in `flypy/`. A new desktop needs no separate download. Keep the three `build/flypy.*.bin` files: the export lacks the main dictionary source, so Rime cannot rebuild it. Leave `flypy_full全码字.txt` under its original name to keep the optional table disabled.

Home Manager updates each writable binary when its project version changes. It merges changes to `flypy/flypy_user.txt` with words added locally in `~/.local/share/fcitx5/rime/flypy_user.txt`. If the edits conflict, activation stops and leaves the local dictionary intact. Back it up before resolving conflicts. Git and Home Manager generations do not contain your local additions.

### What the account includes

`home.nix` imports four modules and uses a shared shell startup script.

| File | Purpose |
| --- | --- |
| `tools.nix` | Selects the version of mise and the default versions of the tools it installs. |
| `agents.nix` | Defines how systemd starts Amp Runner and REX. All machines share the same Runner options and use their hostnames as Runner IDs. Amp user settings stay at their defaults. |
| `sing-box.nix` | Defines the personal proxy service and schedules `update.py` to run every six hours. |
| `shell.sh` | Sets up Nix, command paths, and the proxy for both shells, including noninteractive SSH commands. It also initializes interactive Bash sessions. |
| `zsh.nix` | Configures Ubuntu’s Zsh with completion, suggestions, syntax highlighting, mise, direnv, and Atuin. |

Home Manager leaves the account’s login shell unchanged. If Ubuntu’s `zsh` package is installed, run `zsh -l` to try it and `exit` to return to Bash. Both shells use Ctrl+R to search the same Atuin history. Each keeps its own native history under `~/.local/state/`.

### How changes take effect

On a new machine, `bootstrap.sh` installs Nix if needed, runs `switch.sh`, and checks whether you have configured your Git identity. Routine updates start at `switch.sh`. Both paths check the agent versions after applying the configuration.

| File | Purpose |
| --- | --- |
| `switch.sh` | Builds the configuration for the current machine and starts `activate.sh` independently of the terminal, so a dropped connection won’t interrupt activation. |
| `activate.sh` | Applies the new configuration and tries to restart Amp Runner or REX if activation stopped a previously running service. |
| `agents/host.sh` | Checks that the machine is supported and converts its short hostname to lowercase for the configuration name and Runner ID. |
| `agents/install.sh` | Installs the selected REX and Pi releases, installs Helium on `pop-os`, and upgrades older copies of Amp. Amp can update itself between deployments. |
| `update.py` | Creates the personal proxy configuration from a subscription. Later updates refresh servers and routing rules while keeping local settings. |

### Supporting files

- `flake.lock` records the exact revisions of Home Manager and the Nix package collection used for builds.
- `nix.conf` enables flakes, the Nix feature that makes `flake.nix` the entry point. It also sets directory and parallel build preferences.
- `.gitignore` tells Git to ignore common private files, downloaded dependencies, and local build results.
- `test_update.py` checks that a new proxy starts safely and leaves existing settings alone.

## Setup on a new machine

Start with an existing user account on a compatible Ubuntu machine. The repository can rebuild the account’s tools, terminal settings, and background service definitions. Initial downloads need network access before the personal proxy is available.

The repository does not restore private settings or data. To complete setup:

- Sign in again or restore credentials.
- Configure your Git identity.
- Restore any projects or history you want to keep.
- Provide the private subscription URL to set up the proxy. Restore a previous configuration only if you want to keep local customizations.

### System-wide Tailscale

REX uses the host’s Tailscale connection. On each machine that needs it, run `bash ~/.config/home-manager/install-tailscale.sh` as `luke`. The script downloads the pinned Ubuntu package, checks its SHA-256, then uses `sudo` to install it and enable `tailscaled` at boot. It starts the service immediately. Existing devices can reconnect with their saved settings.

On a new device, run `sudo tailscale up` and follow the sign-in link privately. Check `tailscale status` before enabling REX separately. The installer does not enable REX, Tailscale SSH, subnet routing or exit node advertising.

Run the same script after a version change. Upgrades can interrupt Tailscale connections, so use a console or an independent SSH connection. Neither `bootstrap.sh` nor `switch.sh` runs this privileged step.

## Rollback

Switching to an earlier Home Manager configuration can restore managed settings. It does not roll back Tailscale, its device identity, the separately installed agent binaries or private files, and it cannot recover lost work.
