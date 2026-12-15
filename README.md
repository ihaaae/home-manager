# Linux user environment

This repository uses Nix and Home Manager to manage one user’s environment across multiple Linux machines. Each machine shares the same command-line tools and terminal settings. The configuration does not change Ubuntu’s system settings, other users’ accounts, or individual projects.

This repository has no continuous integration (CI). Pushing changes to GitHub does not run checks or update any machine. Each machine picks up changes when you apply the configuration there.

## Components

| Component | Role |
| --- | --- |
| Nix | Builds the software and configuration described in this repository. |
| Home Manager | Applies the configuration to the user account. It installs everyday tools such as Git, sets up Bash, and defines background services. |
| mise | Installs the default versions of Python, uv, Node.js, and pnpm. Projects can override these defaults. |
| systemd | Runs Amp Runner, REX, and the personal proxy under the user account. It also schedules proxy updates. |

## Repository structure

Start with `flake.nix`. It points a800, h100, and 3090 to the same Home Manager configuration, `home.nix`. That file lists common packages, configures programs such as Git and Vim, and sets the order in which Bash and the agent services look for commands.

### What the account includes

`home.nix` imports three modules and uses a shared Bash startup script.

| File | Purpose |
| --- | --- |
| `tools.nix` | Selects the version of mise and the default versions of the tools it installs. |
| `agents.nix` | Defines how systemd starts Amp Runner and REX and when it restarts them after a failure. |
| `sing-box.nix` | Defines the personal proxy service and schedules `update.py` to run every six hours. |
| `shell.sh` | Supplies both `.profile` and `.bashrc`. It sets up the tools and proxy for SSH commands and adds history search to interactive Bash sessions. |

### How changes take effect

On a new machine, `bootstrap.sh` installs Nix if needed, runs `switch.sh`, then calls `agents/install.sh`. Routine updates start at `switch.sh` and skip the Nix and agent installers.

| File | Purpose |
| --- | --- |
| `switch.sh` | Builds the configuration for the current machine and starts `activate.sh` independently of the terminal, so a dropped connection won’t interrupt activation. |
| `activate.sh` | Applies the new configuration and tries to restart Amp Runner or REX if activation stopped a previously running service. |
| `agents/host.sh` | Checks that the machine is supported and converts its short hostname to lowercase for the configuration name and Runner ID. |
| `agents/install.sh` | Downloads and verifies missing copies of Amp, REX, and Pi. It leaves existing installations alone. |
| `update.py` | Refreshes proxy servers and routing rules from the subscription while keeping local settings. It checks connectivity and tries to restore the previous configuration if the update fails. |

### Supporting files

- `flake.lock` records the exact revisions of Home Manager and the Nix package collection used for builds.
- `nix.conf` enables flakes, the Nix feature that makes `flake.nix` the entry point. It also sets directory and parallel build preferences.
- `.gitignore` tells Git to ignore common private files, downloaded dependencies, and local build results.

## Setup on a new machine

Start with an existing user account on a compatible Ubuntu machine. The repository can rebuild the account’s tools, terminal settings, and background service definitions. The installer can also download Amp, REX, and Pi if they are missing.

The repository does not restore private settings or data. To complete setup:

- Sign in again or restore credentials.
- Configure your Git identity.
- Restore any projects or history you want to keep.
- Provide a working local configuration for the personal proxy. The proxy needs it before it can refresh servers and routing rules from the subscription.

## Rollback

Switching to an earlier Home Manager configuration can restore managed settings. It cannot undo changes to private files or recover lost work.
