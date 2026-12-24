# Linux user environment

This repository uses Nix and Home Manager to manage one user’s environment across multiple Linux machines. Each machine shares the same command-line tools and terminal settings. The [machine-setup directory](machine-setup/README.md) contains first-time setup and optional system maintenance tools. Routine updates use `switch.sh` and never run those tools.

This repository has no continuous integration (CI). Pushing changes to GitHub does not run checks or update any machine. Each machine picks up changes when you apply the configuration there.

## Components

| Component | Role |
| --- | --- |
| Nix | Builds the software and configuration described in this repository. |
| APT | Updates Git, GitHub CLI, SQLite CLI, ShellCheck and Universal Ctags on all hosts, direnv, Helium, Fcitx 5 and Rime on pop-os and Tailscale where configured. |
| Home Manager | Configures Git, Bash and Zsh, manages user services and installs tools such as Emacs. |
| mise | Installs the default versions of Python, uv, Node.js, and pnpm. Projects can override these defaults. |
| systemd | Runs Amp Runner, REX, and the personal proxy under the user account. It also schedules proxy updates. |
| Amp Runner | Runs threads on the selected machine and provides Terminal and Portal. It fetches the secrets and environment variables that apply to each thread from Amp and makes them available to shell commands, MCP servers, and plugins. |

## Repository structure

All machines use `home.nix` for account settings, shared environment variables, Git, Wget, Ruff and the command search order for shells and agent services. [editors.nix](editors.nix) configures Vim and Emacs and sets up the Emacs configuration on first use. The flake also exports `homeModules.shared` so a NixOS host can import the same modules through the Home Manager NixOS module.

`flake.nix` selects the shared configuration for a800, h100 and 3090 and adds [ubuntu.nix](ubuntu.nix) for the standalone Ubuntu setup. On pop-os it adds the desktop and Inkling modules, selects Wayland Emacs and uses Ubuntu’s direnv. Each host can select Ubuntu’s direnv independently of its desktop configuration.

| Directory | Purpose |
| --- | --- |
| [activation/](activation/) | Identifies the host, checks prerequisites and applies the user configuration without running system setup. |
| [shell/](shell/) | `default.nix` connects Bash, Zsh, Atuin, direnv and mise. `shell.sh` sets up Nix, command paths and the proxy even for noninteractive SSH sessions. `tools.nix` installs missing mise tools, refreshes shims and preserves the uv path used by services. |
| [agents/](agents/) | Installs Pi and REX from their official flakes and defines the Amp Runner and REX user services. All machines share Runner options and use their hostnames as Runner IDs. |
| [proxy/](proxy/) | Runs sing-box and schedules `update.py` every six hours. The updater creates the initial configuration and then refreshes servers and routing rules while keeping local settings. |
| [desktop/](desktop/) | Configures desktop applications, keyboard shortcuts, input methods and desktop proxy settings. Only pop-os loads `inkling.nix` and `niri.nix`. |
| [machine-setup/](machine-setup/README.md) | Contains first-time setup and system maintenance scripts. Home Manager does not run them. |

### NixOS hosts

A NixOS host imports `homeModules.shared` under `home-manager.users.luke` with `useGlobalPkgs` and `useUserPackages` enabled, and passes `wayland = true` through `home-manager.extraSpecialArgs` on a Wayland desktop. The host configuration also enables `programs.nix-ld.enable` so mise can run precompiled Node.js and Python builds; the shared module writes `all_compile = false` to `~/.config/mise/config.toml`. First activation clones the Emacs configuration and installs the mise tools, so the Home Manager service is ordered after `network-online.target`. System packages, desktop services and hardware configuration stay in the NixOS host configuration; Ubuntu hosts keep their system packages and `/usr/bin` paths.

### Local inference on pop-os

Home Manager starts `inkling.service` at login. Strata loads Inkling 2 Mini on the first request and unloads it after 10 idle minutes. Local clients can use OpenAI Chat Completions (`/v1/chat/completions`), OpenAI Responses (`/v1/responses`) or Anthropic Messages (`/v1/messages`) at `http://127.0.0.1:8095` with model ID `inkling-2-mini`. The service requires no API key.

Home Manager manages `~/.pi/agent/models.json` and registers Strata through OpenAI Chat Completions. Select the model with `/model` in Pi or run `pi --model strata/inkling-2-mini`. Pi manages its own default selection, credentials and sessions.

After reinstalling the OS, mount the data disk at `/mnt/data` and restore the Strata runtime (`app`, `engine` and `tokenizer`) under `~/.local/share/inkling/`. Home Manager supplies the inference configuration, not the runtime or weights. If the disk was unavailable at login, run `systemctl --user start inkling` after mounting it. Back up Pi sessions separately from the weights in `/mnt/data/models/thinkingmachines/Inkling-2-Mini/`.

### Default editor

Home Manager installs Emacs without native compilation and sets `EDITOR` and `VISUAL` to `emacs`. On `pop-os`, Emacs uses Pure GTK (PGTK) to connect directly to Wayland. The servers keep the default Nixpkgs build, which supports both terminal sessions and X11 windows.

If `~/.emacs.d` is missing, activation clones [ihaaae/emacs.d](https://github.com/ihaaae/emacs.d) there. When upgrading from the old managed links, activation downloads the repository before removing the links and keeps local files and installed packages. Other existing directories stay untouched. The initial clone and first package installation need network access.

Edit the checkout directly and use `git -C ~/.emacs.d pull --ff-only` to update it. Home Manager does not update or roll back the checkout. Before returning to a generation that managed Emacs files, move the checkout aside to avoid file conflicts.

### Desktop terminal

On `pop-os`, Super+T opens Rex (Wine). Install `~/.local/bin/rex-wine` and `~/.local/share/applications/rex-wine.desktop` separately. Home Manager sets both terminal associations in `~/.config/mimeapps.list` on each activation. Rolling back does not undo those associations.

### Desktop keyboard

On `pop-os`, the Niri session starts `xremap-niri.service` for the Keychron K3 Max in Mac mode using [its keymap](desktop/xremap-niri.yml). xremap needs permission to read that keyboard's event device and write to `/dev/uinput`. Home Manager does not grant device access. Without keyboard access the service can be running but waiting for a device.

See [the setup guide](machine-setup/README.md) for Keychron access and the separate encrypted boot repair and recovery procedure. The keyboard rule allows processes running as `luke` to read raw keystrokes, including passwords. Home Manager cannot revoke that permission or restore boot images.

Right Command keeps the original Super shortcuts, including Super+T. Left Command uses the application shortcuts. For example, Command+C copies in Helium. Unassigned left Command combinations do nothing. Use left Option+Left/Right to move by word in supported text fields. Ctrl+Space still switches input methods. Ctrl+Left/Right and Ctrl+Up/Down send Super+Left/Right and Super+Up/Down, matching Super+arrows; switch Niri workspaces with Super+Page Up/Down or Super+U/I.

In Niri, left Command+Space opens the Noctalia launcher, left Command+Tab switches windows through Noctalia, left Command+Ctrl+Q locks the screen, and left Command+Ctrl+F toggles fullscreen. Niri leaves Super+C and Super+V to Emacs, so Niri's center-column and toggle-window-floating bindings move to Super+Shift+C and Super+Ctrl+V. Super+Tab opens Noctalia instead of Niri's built-in recent-windows switcher.

In graphical Emacs, enable `my-mac-keys-mode` for left Command editing shortcuts. xremap sends Super instead of Ctrl so Emacs keeps its own Ctrl bindings. For Command+A, Command+X and Command+arrows, xremap adds Ctrl+Alt to avoid Niri shortcuts.

Run `systemctl --user stop xremap-niri.service` to restore native input for the session and `systemctl --user start xremap-niri.service` to resume. If the keyboard disconnects with Command down, tap left Command after reconnecting to release the shortcut mode.

### Niri and Noctalia

On `pop-os`, [Niri](https://github.com/niri-wm/niri) and [Noctalia](https://github.com/noctalia-dev/noctalia) provide the desktop. Run `bash ~/.config/home-manager/machine-setup/install-niri-noctalia.sh apply` with approval; the script adds the [Dux Labs PPA](https://launchpad.net/~duxlabs/+archive/ubuntu/dux-repo) and [Noctalia's APT repository](https://docs.noctalia.dev/noctalia/getting-started/installation/) and installs only missing packages without upgrading or removing existing ones. It installs `niri`, `noctalia`, `luciole` (Noctalia's file manager), `xdg-desktop-portal-gnome` for screen sharing (which pulls Nautilus) and `ddcutil` for external monitor brightness. The `cosmic-greeter` package remains installed as a fallback, but Home Manager configures only Niri.

Install Noctalia Greeter separately with `bash ~/.config/home-manager/machine-setup/install-noctalia-greeter.sh apply` after the package sources exist. It creates the `_greetd` system account and `/var/lib/greetd`, installs `noctalia-greeter` from the Noctalia backports suite, sets the default session to Niri and replaces `cosmic-greeter` with `greetd.service` as the display manager. It also pins the greeter compositor to the DRM card that has a connected output through `WLR_DRM_DEVICES`, so the login screen uses the display GPU instead of trying to present on the NVIDIA card. Reboot to switch the login screen; the current session stays on COSMIC Greeter until then.

Home Manager writes `~/.config/niri/config.kdl` and `~/.config/xdg-desktop-portal/niri-portals.conf` (choosing Luciole for file dialogs), starts Noctalia with each Niri session, sets `HDMI-A-2` to 200% scaling (3840×2160 at scale 2) and sets `QT_QPA_PLATFORMTHEME=qt6ct` for Qt applications. Home Manager also makes Luciole the default folder handler once its desktop entry is installed. Noctalia manages its own TOML configuration and state; Home Manager does not restore its polkit agent, theme templates, idle behavior or wallpapers. Fonts, the proxy, Fcitx 5, the default browser and the Mac keyboard shortcuts apply to the Niri session.

### Desktop browser

On `pop-os`, APT installs and updates [Helium](https://helium.computer/download). Home Manager sets the default browser after activation. Back up the old user launcher and symlink before switching so the desktop and shell both open the system browser.

### Workstation sleep

On `pop-os`, Noctalia turns the display off after 15 minutes of idle time and wakes it on input. Automatic locking and suspend stay disabled, so background jobs continue; screen locking and manual suspend remain available.

### Personal proxy

The updater adds missing HTTPS rule sets and keeps existing local sources. DMIT publishes the Sukka domestic domain list without a routing rule so older clients can still refresh their subscriptions. In Rule mode, the updated client checks explicit exceptions first, then sends domains on the Sukka list directly before checking the existing mainland China domain and IP lists. Global and Direct modes keep their previous behavior.

`desktop/default.nix` sets the GNOME proxy settings and the systemd user environment to use sing-box at `127.0.0.1:2081`. Localhost and `*.ts.net` bypass the proxy. Applications that ignore both settings still connect directly. Sign out and back in after the first activation so existing launchers inherit the settings.

The subscription routes all of `tailscale.com` directly. The updater sends only the public website (`tailscale.com`, `www.tailscale.com`, and `wwwv2.tailscale.com`) through the proxy selector. The Tailscale client, daemon, and control servers keep their direct routes.

Unlike the shell, desktop applications keep their proxy settings when sing-box stops. Restore the subscription and start sing-box before relying on desktop network access.

### Chinese fonts and input on desktop machines

On `pop-os`, applications that use Fontconfig fall back to Noto CJK Simplified Chinese for Han characters in English text. Japanese, Korean and Traditional Chinese language tags select regional glyphs. Restart open applications after applying the configuration.

Flatpak shares the host's fonts but not its Fontconfig rules. Each activation copies the same rule into each installed app's `~/.var/app/<app-id>/config/fontconfig/conf.d/50-home-manager-cjk.conf` without granting extra permissions. Run `bash ~/.config/home-manager/switch.sh` after installing a new Flatpak app. Activation skips linked paths and locally edited copies. These are ordinary files, so rolling back to a generation without this activation step leaves them in place.

On `pop-os`, Home Manager starts `/usr/bin/fcitx5` with the graphical session. Ubuntu supplies the daemon, Rime and its Lua plugin. Nix supplies the GTK input module for Nix applications such as Emacs. Press Ctrl+Space to switch between the US keyboard and Rime. In 小鹤音形 (Flypy), type `uyu;` to select 实验室.

Before switching input method packages, stop `fcitx5-daemon.service` in the user session and back up `~/.local/share/fcitx5/rime` privately, including its writable indexes. After switching, sign out and back in to refresh plugin paths. A Home Manager rollback does not restore dictionary edits or regenerated indexes.

The Rime configuration is maintained separately in [ihaaae/rime](https://github.com/ihaaae/rime) and checked out directly at Rime's user directory, `~/.local/share/fcitx5/rime` on pop-os (and `~/Library/Rime` on macOS). It holds the Flypy schemas, Lua scripts, personal dictionary, `lamb` Squirrel theme and precompiled dictionaries. Home Manager configures Fcitx 5 and its Rime input method. If the checkout is missing, or when upgrading from the old managed links, activation clones the private repository with `gh repo clone` before removing the old links and preserves existing local files and runtime indexes. Authenticate `gh` first; the first clone needs network access. Home Manager does not update, copy, merge or roll back Rime files, personal words or generated indexes.

Keep the three `build/flypy.*.bin` files in the checkout: the export lacks the main dictionary source, so Rime cannot rebuild the main table. Leave `flypy_full全码字.txt` under its original name to keep the optional table disabled. Runtime files such as `*.userdb/`, `sync/`, `installation.yaml`, `user.yaml` and generated build output stay untracked. Edit files in the checkout and commit changes there; after changing Rime files, restart Fcitx 5 or redeploy Rime.

### Login shells

Home Manager leaves the account’s login shell unchanged. If Ubuntu’s `zsh` package is installed, run `zsh -l` to try it and `exit` to return to Bash. Both shells use Ctrl+R to search the same Atuin history. Each keeps its own native history under `~/.local/state/`.

### How changes take effect

On pop-os, Bash and Zsh use Ubuntu’s direnv. Servers keep the Nix package until their system versions have been tested. Home Manager provides the nix-direnv extension on every host.

Before the first switch to APT, follow the system package instructions in [the setup guide](machine-setup/README.md). Run `bash activation/check-tools.sh` from this checkout to check prerequisites. Activation stops before changing the account if they are missing. Home Manager cannot roll back system packages.

Prefer APT (including official repositories and PPAs), then Nix, then mise. Ubuntu's `pi` and `rex` packages are unrelated. The vendor's REX Debian package also adds a system account, PAM and SSH configuration. We use only its Nix package to keep the personal server under user control.

For faster shell startup and prompt checks, Ubuntu hosts use the optimized upstream mise binary. Install it once as described in `machine-setup`, then run `mise self-update --no-plugins` to update mise alone. Home Manager does not replace it or update it automatically. On NixOS, Home Manager installs Nixpkgs mise and enables precompiled tool builds with nix-ld.

For the first switch from manually installed Pi and REX, inspect `~/.local/bin/pi` and `~/.local/bin/rex`. After building, back up only those unmanaged entries in place with a `.before-nix` suffix. Keep the old Pi directory. Use an independent connection if REX is running. To update both tools later, run `NIX_CONFIG="$(cat nix.conf)" nix flake update pi rex` and review `flake.lock` before switching. Do not run `pi update` to replace the Nix executable.

Run `bash ~/.config/home-manager/switch.sh` for routine updates. Only the first adoption uses `adopt.sh`, which checks common file conflicts and Git identity before invoking `switch.sh` with a backup suffix. Both paths check agent versions after applying the configuration.

| File | Purpose |
| --- | --- |
| `switch.sh` | Builds the configuration for the current machine and starts `activation/activate.sh` independently of the terminal, so a dropped connection won’t interrupt activation. |
| `activation/activate.sh` | Applies the new configuration and tries to restart Amp Runner or REX if activation stopped a previously running service. On pop-os it sets Helium as the default browser after the agent checks succeed. |
| `activation/host.sh` | Checks that the machine is supported and converts its short hostname to lowercase for the configuration name and Runner ID. |
| `agents/install.sh` | Installs a verified Amp CLI only if missing and checks all three agent versions. Amp updates itself. |

### Supporting files

- `flake.lock` records the exact revisions of Home Manager and the Nix package collection used for builds.
- `nix.conf` enables flakes, the Nix feature that makes `flake.nix` the entry point. It also sets directory and parallel build preferences.
- `.gitignore` tells Git to ignore common private files, downloaded dependencies, and local build results.
- `proxy/test_update.py` checks that a new proxy starts safely and leaves existing settings alone.

## Setup on a new machine

Place this reviewed checkout at `~/.config/home-manager`. For a new Ubuntu account follow [the setup guide](machine-setup/README.md). If the expected single-user Nix profile already works, you can run `bash ~/.config/home-manager/adopt.sh check` and then `bash ~/.config/home-manager/adopt.sh apply` without running `bootstrap.sh`. Review existing files and keep `.before-home-manager` backups until migration is complete. Initial downloads need network access before the personal proxy is available.

If a generation already exists, inspect `journalctl --user -u home-manager-activate.service -e` before retrying. Application installation can fail after activation. Fix the failed step and use `switch.sh` instead of repeating adoption.

The repository does not restore private settings or data. To complete setup:

- Sign in again or restore credentials.
- Configure your Git identity.
- Restore any projects or history you want to keep.
- Provide the private subscription URL to set up the proxy. Restore a previous configuration only if you want to keep local customizations.

### System-wide Tailscale

Tailscale serves the whole host, including REX. Follow [the setup guide](machine-setup/README.md) once to configure the stable APT source. Normal system upgrades then maintain Tailscale. Check `tailscale status` and the access rules before enabling REX separately. Changing REX does not require disconnecting the host.

## Rollback

Switching to an earlier Home Manager generation restores managed settings and its Nix-managed Pi and REX links. For generations before that migration, restore the `.before-nix` entries manually. Before returning to a generation that owns `~/.local/bin/mise`, move the standalone binary aside, then run `mise reshim` after switching. Home Manager cannot roll back APT packages, Amp CLI, standalone mise, its installed tools, Tailscale identity or private files.
