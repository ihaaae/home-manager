# Linux machine maintenance

- Follow `machine-setup/README.md` for host prerequisites and recovery. Use `bootstrap.sh check` before first adoption. Keep host registration, Nix settings, file backups and user activation in the parent directory. Never repair an existing `/nix` by changing ownership.
- Obtain separate approval for host networking, device permissions, boot changes, login shell changes and enabling remote access. Do not infer permission from a host registration or an existing device identity. Keep secrets, subscription URLs and pairing records out of Git, Nix inputs and logs.
- Let normal APT upgrades maintain Tailscale from its official stable source. Verify the signing key before changing its bootstrap digest. Check who manages updates and whether the host is already enrolled. Preserve service state on existing installations and verify connectivity after authorized changes. Never disconnect the host as part of REX maintenance.
- From `machine-setup/`, run `bash test-setup.sh` (requires Bubblewrap) and `python3 -B -m unittest`. The sandbox uses stand-ins for services and builds. Report real host verification separately. Never use a live boot repair as a test.
