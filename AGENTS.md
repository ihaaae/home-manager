# Maintaining Luke’s Linux environment

Keep one reproducible user environment across a800, h100, and 3090, and expose the shared modules to NixOS hosts through `homeModules.shared`. A change to the shared configuration affects every host the next time it is applied. Deploy only to the hosts Luke asked you to update.

## Principles for deciding what to change

- Manage Luke’s account. Leave system services, other users’ settings, and project dependencies alone unless Luke explicitly expands the scope. If a prerequisite needs an administrator, identify it separately.
- Prefer upstream defaults. Override a setting only for a current requirement. Leave default values unset so upgrades can pick up upstream changes.
- Use the same configuration on every host by default. When migrating existing settings, trace each difference to a current requirement. If you cannot find one, propose a shared setting. Document the reason for any necessary exception next to the code that implements it.
- Before a change removes a capability or expands access, tell Luke what each affected host would gain or lose and get his approval. Approval to unify the configuration does not settle which permissions to grant.
- Make lasting changes in the repository. Edit the source that generates a file, then apply it. If a temporary repair was necessary, reconcile it with the source before calling the repair complete.
- Give each tool one owner for each scope. Prefer an existing Home Manager module or a program’s native settings before adding a script. Keep project-specific versions in the project’s control.
- Follow the XDG conventions for configuration, data, state, and caches. Keep credentials, subscription URLs, and private configurations out of Git, the Nix store, command arguments, and logs. A Nix build can copy an input into the store even if the resulting file has restrictive permissions.
- Fix generated data at its source when possible. If a subscription produces incorrect routes, check the upstream generator before adding a local rewrite. Keep local safety checks even when upstream data looks correct.
- Remove obsolete setup paths once you have checked their consumers. Preserve a compatibility path while a live service still uses it. Do not extend a temporary workaround to new hosts by default.
- Prefer APT (Ubuntu, official repositories and PPAs), then Nix, then mise. Use mise for project-specific toolchains. Check package identity and host-wide side effects before switching sources. Ubuntu's `pi` and `rex` are unrelated programs.

## Constraints on configuration changes

- Keep Amp user settings at their defaults. Configure Terminal, Portal, and Secrets & Env Vars (`--amp-env`) in the shared Runner command in `agents/default.nix`. Do not duplicate these options in user settings or set `amp.proxy`: it can break local requests and Portal forwarding. `shell/shell.sh` handles the login shell’s proxy.
- Update `flake.lock` only when changing dependencies intentionally. Do not bump `home.stateVersion` as part of a package upgrade.
- Keep the base `PATH` for Bash, Zsh, and agent services in `home.nix`. Both shells source `shell/shell.sh`. Preserve Nix and proxy access for noninteractive SSH commands, load interactive hooks only in the corresponding interactive shell, and keep an active Python virtual environment first on `PATH`.
- Use Ubuntu’s Zsh on Ubuntu hosts and Nixpkgs Zsh on NixOS. Before activation, check for conflicts in `~/.zshenv` and `~/.config/zsh/`. Changing the login shell requires separate approval. Keep login Bash working because `activation/activate.sh` uses it to install agents.
- Keep shared modules free of Ubuntu-only paths. `homeModules.shared` is the NixOS entry point; `ubuntu.nix` owns `nix.conf`, `nix.assumeXdg`, the Home Manager CLI and `check-tools.sh`. Pass platform differences through `isNixOS`, `wayland` and `systemDirenv`. NixOS hosts enable `programs.nix-ld.enable` for mise’s precompiled tools and order first activation after `network-online.target`; the shared module sets `all_compile = false` for mise there.
- When changing versions in `shell/tools.nix`, check project constraints without editing project files. Activation needs network access to download missing versions. Before removing old versions, review `mise prune --dry-run` and check virtual environments. Preserve `~/.local/bin/mise` and `~/.local/bin/uv` while services call them directly. On NixOS, Home Manager installs Nixpkgs mise instead of the upstream binary and keeps the uv symlink.
- On `pop-os`, use Niri and Noctalia as the desktop. Keep COSMIC installed for `cosmic-greeter` and as a fallback, but do not add COSMIC desktop settings. Niri, Noctalia, `luciole`, `noctalia-greeter`, `xdg-desktop-portal-gnome` and `ddcutil` come from APT sources added by `machine-setup/install-niri-noctalia.sh`; install only missing packages without upgrades or removals. `machine-setup/install-noctalia-greeter.sh` owns the `_greetd` account and `/var/lib/greetd`, the `greetd` PAM files, the greeter's DRM device drop-in and the display-manager link when switching from COSMIC Greeter. Home Manager manages `~/.config/niri/config.kdl`, the Niri portal configuration and `xremap-niri.service` in `desktop/niri.nix`; Noctalia's TOML settings and state stay unmanaged.
- Rime's schemas, Lua scripts, `lamb` theme, personal dictionary and precompiled binaries live in the private `ihaaae/rime` checkout used as Rime's user directory, at `~/.local/share/fcitx5/rime` on pop-os and `~/Library/Rime` on macOS. Home Manager configures Fcitx 5 and bootstraps that checkout with `gh repo clone` only when it is missing or replacing old managed links; it preserves existing files and does not update, copy, merge or roll back Rime files. Do not put Rime assets or per-generation file links back into this repository.
- Check `amp --version`, `rex version`, and `pi --version` before an upgrade. Update Pi and REX through their official stable flakes with `NIX_CONFIG="$(cat nix.conf)" nix flake update pi rex` (name only the requested inputs). Keep the REX user service and its access rules in `agents/default.nix`. Amp updates itself. Change the verified first-install binary and SHA-256 together only when the bootstrap needs replacing.

## Apply a change without losing remote access

This repository has no CI. Run the relevant checks locally before pushing or deploying, including `python3 -B -m unittest` for proxy changes. If you cannot run a check, report what remains unverified.

1. Confirm the target with `hostname -s`. Check the checkout, local changes, and current service state. Record the last known working revision and whether `amp-runner.service` and `rex.service` are active. If the change could stop your only connection, arrange an independent SSH session first. Restarting a service can end active sessions.
2. Check the affected scripts with `bash -n` individually and use ShellCheck where applicable. Add new Nix source files and referenced assets to Git so the flake can see them. To build without activating, run this from the repository root:

```bash
host=$(hostname -s)
NIX_CONFIG="$(cat nix.conf)" nix build --no-write-lock-file --no-link --print-out-paths \
  ".#homeConfigurations.\"luke@${host,,}\".activationPackage"
```

3. To deploy, run `bash ~/.config/home-manager/switch.sh` as `luke`. Use this entry point instead of a direct `home-manager switch`. It builds first, then runs `activation/activate.sh` in an independent systemd user service. The wrapper attempts to restore only the remote services that were running before activation.
4. Verify the changed behavior on that host. For a multi-host rollout, verify one host before proceeding with the same revision on the others. Stop the rollout if a check fails.

### Check what actually runs

Run `bash activation/check-tools.sh` before switching. Prepare missing packages through `machine-setup` with approval. Verify that Git, gh, sqlite3, ShellCheck and Universal Ctags resolve to their `/usr/bin` executables. Use the optimized upstream mise binary at `~/.local/bin/mise` for faster shell hooks. Update it with `mise self-update --no-plugins` and verify that its shims resolve to that binary. On `pop-os`, check that `helium` resolves to `/usr/bin/helium`, the system launcher opens the same browser and `xdg-settings check default-web-browser helium.desktop` prints `yes`.

- For shell or tool changes, check executable paths and versions in fresh Bash and Zsh login sessions where installed. Test a noninteractive SSH command if startup changed. Check project overrides and an active virtual environment after changing directories and returning to the prompt.
- For service changes, compare `systemctl --user is-active` for each affected unit with its expected state. Check that the running process uses the intended executable and that the remote connection actually works. Leave previously disabled remote access disabled.
- For proxy changes, run the connectivity check below and verify proxy settings in a new Bash session. A successful build cannot establish connectivity.
- Report which revision you built, which hosts you activated, and what you verified on each. Mark untested hosts explicitly. A simulated hostname only tests the selection logic.

### If activation fails or the connection drops

Reconnect and read `journalctl --user -u home-manager-activate.service -e` before retrying. Look for the final activation status and service checks. If the task is still running, let it finish. If the log is incomplete, inspect the active services and managed files before deciding what to repeat.

If the new configuration is faulty, preserve unrelated work, restore the last known working configuration and lock file in the checkout, then run `switch.sh` and repeat the affected checks. Restore private files separately. Home Manager cannot undo subscription updates, restore deleted history, or reconnect an interrupted session.

## Set up or adopt a machine

- Register the lowercase short hostname in `flake.nix` and `activation/host.sh`. Reject unknown hosts. Use the hostname only to identify the Runner. Check that `tmux` is on the Runner’s `PATH` before enabling the service. After deployment, verify all three options on the running process, open Terminal, and preview a local web app in Portal on each updated host.
- For a new machine, follow `machine-setup/README.md`. Keep Nix installation and privileged maintenance in that directory. Routine builds and activation must work without it. After changing `activation/host.sh`, `nix.conf` or `adopt.sh`, run `bash machine-setup/test-setup.sh` from the repository root.
- Place the repository at `~/.config/home-manager`. Before activation, inspect existing files and services. Preserve personal Git settings in `~/.config/git/local.conf` with mode `0600`. Edit that file with `git config --file ~/.config/git/local.conf`; Home Manager generates the main Git configuration.
- With the expected single-user Nix profile, run `bash ~/.config/home-manager/adopt.sh check` as `luke` before first adoption, then `adopt.sh apply` through Bash. Use `switch.sh` for an existing generation. Check `.before-home-manager` backups for settings that still need migration. Resolve Git identity warnings with Luke’s own settings. Check a fresh interactive login for Nix warnings.
- When adopting hand-written agent units on an existing installation, inspect conflicts first. From an independent SSH session, use `HOME_MANAGER_BACKUP_EXT=before-agents bash ~/.config/home-manager/switch.sh` to retain conflicting regular files. Keep the backups until you verify the replacement.

## Enable remote services only on request

- Host Tailscale has consumers beyond REX. Leave its lifecycle to the administrator or the separate `machine-setup` procedure. Never disconnect the host as part of user service maintenance.

Sign in to Amp before enabling Runner. For REX, first confirm the Tailscale network and the access allowed by `agents/default.nix`. Run the following for the requested service only, substituting `rex.service` for `amp-runner.service` when appropriate. The relative link follows the managed unit across generations.

```bash
units=$HOME/.config/systemd/user
unit=amp-runner.service
mkdir -p "$units/default.target.wants"
ln -sfn "../$unit" "$units/default.target.wants/$unit"
systemctl --user daemon-reload
systemctl --user restart "$unit"
systemctl --user is-active "$unit"
```

## Restore and verify the personal proxy

Use the user service only. Keep `~/.config/sing-box/` at `0700` and its private files at `0600`. Place one HTTPS URL in `subscription`. When `config.json` is absent, activation starts the updater to create it from the subscription, start the proxy, and check connectivity. Restore an existing `config.json` first if local preferences matter. Without a subscription, the proxy can still use an existing configuration but automatic updates are skipped.

Keep a single mixed listener on `127.0.0.1:2081` and a default route pointing to a subscription selector. Leave TUN and control ports disabled. Loopback still allows access from other accounts on the same machine.

To initialize or refresh after adding the subscription outside activation, run:

```bash
if [[ -f ~/.config/sing-box/config.json ]]; then systemctl --user start sing-box.service; fi
systemctl --user start sing-box-update.timer
systemctl --user start sing-box-update.service
systemctl --user list-timers sing-box-update.timer
curl -qfsS --proxy http://127.0.0.1:2081 --noproxy '' --max-time 10 \
  -o /dev/null -w '%{http_code}\n' https://www.gstatic.com/generate_204
```

Expect HTTP 204. The timer runs at 00:00, 06:00, 12:00, and 18:00 local time with up to five minutes of jitter. The updater replaces outbounds and route rules while preserving local listeners, DNS, rule sets, the default route, and valid selector defaults. An unchanged subscription should cause no write or reload.

If a reload or connectivity check fails, verify whether the updater restored the original configuration. On first startup it removes the failed candidate if unchanged, so the next attempt can start fresh. Inspect backups under `~/.local/state/sing-box/` privately; successful updates retain the five most recent backups. After recovery, repeat the connectivity check.

## Keep the two documents distinct

Update `README.md` when the architecture, host differences, or recovery limits change. Keep it readable without Nix knowledge. Update this guide when a maintenance decision, command, or verification requirement changes. Keep temporary incidents and per-host deployment status out of both documents.
