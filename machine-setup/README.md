# Linux machine setup

`bootstrap.sh` prepares single-user Nix and hands the account to Home Manager. It never installs Tailscale, grants keyboard access, modifies boot images or enables remote access. Each maintenance command below requires a separate decision. Run these scripts as `luke` unless a command explicitly uses `sudo`.

## Prepare a new account

Use Ubuntu or an Ubuntu derivative on x86_64 with `/home/luke`, a systemd user session, Bash, Git, curl, CA certificates, tar, xz and iproute2. If Nix is absent, ask the administrator for an empty `/nix` owned by `luke`. Never take over an existing installation. Ask separately about lingering if user services must survive logout.

Clone the [Home Manager repository](../README.md) into `~/.config/home-manager` or reuse the existing checkout without resetting it. This directory is part of that checkout. Register new hosts in `flake.nix` and `activation/host.sh` at the repository root. Review the revision and local edits before running setup.

### Prepare system packages before adoption or migration

Prefer APT (Ubuntu, official sources and PPAs), then Nix, then mise. For faster shell hooks, install the [optimized upstream mise binary](https://mise.jdx.dev/installing-mise.html) as `luke` before adoption. On a fresh account, review `https://mise.run` and run `curl -qfsSL https://mise.run | sh`. Home Manager already configures both shells. Use `~/.local/bin/mise self-update --no-plugins` for later upgrades.

When replacing a Home Manager symlink, first build the new generation. Stage the upstream installer in a temporary directory with `MISE_INSTALL_PATH` set to an unused path ending in `/mise`. Verify its version, back up the old link and atomically replace it with the executable. Check that `~/.local/bin/mise` is a regular file owned by `luke`. Home Manager refreshes the shims on activation. Follow its README for the separate Pi and REX link migration.

Run `bash ~/.config/home-manager/machine-setup/install-tools.sh check` to simulate installing missing packages. After reviewing the plan, run `bash ~/.config/home-manager/machine-setup/install-tools.sh apply`. Ubuntu maintains Git, ShellCheck, Universal Ctags and the SQLite CLI through normal upgrades. On pop-os the script also installs direnv, Fcitx 5, its desktop frontends and configuration tool, Rime and the Lua plugin for Flypy. Servers still use Nix for direnv. If `/usr/bin/ctags` points elsewhere, review `update-alternatives --display ctags` before changing the system-wide selection. Home Manager does not change alternatives.

Run `bash ~/.config/home-manager/machine-setup/install-gh.sh check` to verify [GitHub's official APT repository](https://github.com/cli/cli/blob/trunk/docs/install_linux.md). With approval, run `bash ~/.config/home-manager/machine-setup/install-gh.sh apply` to add its dedicated keyring and source and install `gh`. Check `apt-cache policy gh` before switching. Existing installations wait for normal APT upgrades. Git uses `/usr/bin/gh` for GitHub and Gist credentials.

On **pop-os only**, run `bash ~/.config/home-manager/machine-setup/install-helium.sh check` to verify the [official repository](https://helium.computer/download) and its signing key (`BE677C1989D35EAB2C5F26C9351601AD01D6378E`). With approval, run `bash ~/.config/home-manager/machine-setup/install-helium.sh apply`. This adds a third-party APT source with a dedicated keyring and installs `helium-bin`, including its AppArmor profile. Review the candidate and package changes at the APT prompt. Future versions follow normal APT upgrades.

Check `/usr/bin/helium --version` and the system launcher before migrating an existing browser. Close Helium. Rename the old `~/.local/bin/helium` symlink, `~/.local/share/applications/helium.desktop` and `~/.local/share/icons/hicolor/256x256/apps/helium.png` in place with a `.before-apt` suffix if present. Inspect conflicts first. Keep the old installation under `~/.local/opt` and leave the browser profile untouched. To restore the old launchers, reverse the renames. Home Manager generations do not restore APT packages or these files.

On **pop-os only**, run `bash ~/.config/home-manager/machine-setup/install-niri-noctalia.sh check` to verify the [Dux Labs PPA](https://launchpad.net/~duxlabs/+archive/ubuntu/dux-repo) (`6354D7C7146C2DD8F98892895ABFA2A5F21E824E`) and the [Noctalia APT repository](https://docs.noctalia.dev/noctalia/getting-started/installation/) (`C2A7E07FB3D746BDF2A245CD683B67D7BC99A9B7`) and their packages for Ubuntu 26.04 (resolute). With approval, run `bash ~/.config/home-manager/machine-setup/install-niri-noctalia.sh apply` to add both sources with dedicated keyrings and install `niri`, `noctalia`, `luciole`, `xdg-desktop-portal-gnome` and `ddcutil` using `--no-upgrade --no-remove --no-install-recommends`. The Noctalia source includes the `resolute-backports` suite for `noctalia-greeter` and its wlroots dependency. Review the package changes at the APT prompt. The install pulls Nautilus for the GNOME portal, leaves COSMIC installed, creates `/usr/share/wayland-sessions/niri.desktop` and makes Luciole the default folder handler. It skips alternative terminals and GNOME session components. Future versions follow normal APT upgrades from the added sources. Run `switch.sh` to install the Niri configuration.

Then run `bash ~/.config/home-manager/machine-setup/install-noctalia-greeter.sh check` and, with approval, `bash ~/.config/home-manager/machine-setup/install-noctalia-greeter.sh apply`. It creates the `_greetd` system account and `/var/lib/greetd` home, installs `noctalia-greeter` from the Noctalia backports suite, creates `/etc/pam.d/greetd` and `/etc/pam.d/greetd-greeter`, initializes `/var/lib/noctalia-greeter` with Niri as the default session, copies the COSMIC dconf profile into the default user database, disables `cosmic-greeter.service` and `cosmic-greeter-daemon.service`, and points `display-manager.service` at `greetd.service`. On dual-GPU systems it pins the greeter compositor to the DRM card with a connected output through `/etc/greetd/noctalia-greeter-local.toml` and a `greetd.service` drop-in (`WLR_DRM_DEVICES`), preventing wlroots from choosing a GPU without a powered display. The current session keeps running; reboot to switch the login screen. Keep a TTY or SSH session available during the cutover. If Noctalia Greeter fails to start, restore the previous login screen from a TTY or SSH with `sudo ln -sfn /usr/lib/systemd/system/cosmic-greeter.service /etc/systemd/system/display-manager.service && sudo systemctl enable cosmic-greeter-daemon.service && printf '/usr/bin/cosmic-greeter\n' | sudo tee /etc/X11/default-display-manager >/dev/null` and reboot.

Run `bash ~/.config/home-manager/activation/check-tools.sh` on every target. For an existing Home Manager installation, continue with `switch.sh` instead of first adoption.

### Adopt a new account

```bash
bash ~/.config/home-manager/machine-setup/bootstrap.sh check
```

This checks local prerequisites, reports the Home Manager revision and changes, and checks for common file conflicts. It does not test downloads or predict every change. Arrange connectivity for APT, Nix, mise and Emacs before relying on the personal proxy. Save private Git settings in `~/.config/git/local.conf` (0600). Keep an independent connection during activation.

```bash
bash ~/.config/home-manager/machine-setup/bootstrap.sh apply
```

The installer checks the pinned Nix download and uses Home Manager's XDG settings. It removes only a duplicate legacy profile link created during installation. Home Manager builds the selected configuration, backs up conflicting regular files with `.before-home-manager` and applies it. Review the backups and verify a fresh login, noninteractive SSH and installed applications. Restore personal files and credentials separately. Enable remote services only as requested, following Home Manager's instructions.

## Resume after a failure

- If Nix is incomplete or has another layout, inspect the profile and `/nix` with the administrator. Do not remove the store, change ownership or reinstall over it.
- If a build fails before activation, fix the cause and repeat the check. A working Nix profile is reused. Preserve and merge conflicting backups manually.
- If disconnected, first read `journalctl --user -u home-manager-activate.service -e`. Wait for any running job. A generation may already exist even when the proxy or application installation failed. Fix the failed stage, then run `bash ~/.config/home-manager/switch.sh` for an adopted account. Do not repeat first-time backups.
- Routine updates only need the Home Manager checkout. Its generations do not restore external binaries, private data or the system changes below.

## Maintain host networking separately

Tailscale serves the whole host. Neither stopping REX nor removing a user configuration authorizes disconnecting the machine. If an administrator supplies Tailscale, leave updates to them. Otherwise check the package and service first:

```bash
bash ~/.config/home-manager/machine-setup/install-tailscale.sh check
```

Check enrollment privately and keep a console or SSH connection independent of Tailscale. With approval, run `bash ~/.config/home-manager/machine-setup/install-tailscale.sh apply` once. It configures the [official stable Ubuntu source](https://pkgs.tailscale.com/stable/) with a dedicated signing key and refreshes its index. Review conflicting sources manually. For an existing installation, including a manually installed `.deb`, this leaves the installed version and service state unchanged. For a new installation it installs Tailscale and enables `tailscaled` immediately and at boot. Sign in privately with `sudo tailscale up` if needed. Verify `tailscale status` and the intended clients. This does not authorize REX, Tailscale SSH, exit nodes or subnet routes.

Normal system upgrades now select the Tailscale version. Check `apt-cache policy tailscale` for the stable source and candidate. No separate upgrade script, client auto-update or unattended-upgrades policy change is required. **Package upgrades can restart networking.** Keep an independent connection when upgrading.

## Grant keyboard access on pop-os

Connect the trusted Keychron K3 Max over Bluetooth. Review `bash ~/.config/home-manager/machine-setup/install-keychron.sh` as `luke`. Installing the rule lets every process running as `luke` read raw keystrokes, including passwords, from the matched keyboard interface and Bluetooth address. With approval run `sudo bash ~/.config/home-manager/machine-setup/install-keychron.sh`, check `/dev/uinput` write access separately and restart `xremap-niri.service` as a user service. To revoke access, stop xremap, remove `/etc/udev/rules.d/99-luke-keychron.rules` as administrator, reload udev rules and reconnect the keyboard.

## Repair encrypted boot on pop-os

Connect the trusted Keychron K3 Max over Bluetooth. Run `sudo ~/.config/home-manager/machine-setup/repair_i915.py check` to build a temporary image with Intel graphics, NVIDIA and Bluetooth. Run `apply` instead of `check` to install it, then `verify` to check the images and recovery files. Run these commands separately from Home Manager and kernel updates. The script does not reboot.

**The unencrypted EFI partition will contain the keyboard pairing keys and Bluetooth adapter state.** The script rejects images containing other devices' BlueZ records. Keep a USB cable handy for the boot menu and recovery. Test the unlock prompt with the monitor connected to the motherboard and the keyboard in Bluetooth mode. Re-pairing the keyboard can invalidate the copy in the boot image.

If the new image fails, reconnect the display to NVIDIA, hold Space at power-on and choose **Pop!_OS before i915 repair**. Run `sudo ~/.config/home-manager/machine-setup/repair_i915.py rollback` to restore the original images and remove the extra boot entry and dracut setting. The backup stays under `/var/backups/`. Test before updating the kernel: the recovery entry is a snapshot, and rollback refuses to overwrite later kernel or image changes. Home Manager cannot undo this repair.
