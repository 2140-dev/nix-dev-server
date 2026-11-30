# dev server

NixOS configuration for a developer server, built on [nix-dev-server](https://github.com/2140-dev/nix-dev-server).

## Files

| File | Contents |
|---|---|
| `configuration.nix` | Hostname, user, SSH keys, git identity, time zone, locale. |
| `disko.nix` | Disk layout. Only used at install time. |
| `hardware-configuration.nix` | Generated during install. Do not edit. |
| `flake.nix` | Inputs. `nixpkgs` and `disko` follow `nix-dev-server`. |

## Commands

Run in this directory on the server.

| Task | Command |
|---|---|
| Apply a change | `sudo nixos-rebuild switch --flake .#workstation` |
| Update nix-dev-server and nixpkgs | `nix flake update`, then apply |
| Roll back | `sudo nixos-rebuild switch --rollback` |

Commit changes to this repository. Pushing it to a remote is optional.

If the repository is pushed to GitHub, `.github/workflows/check.yml` builds the system on every push.

## Commit signing

Commits on the server are signed by the GPG agent on the laptop, forwarded over SSH.

Requirements:
- **SSH config:** the laptop's `Host` entry must have the `RemoteForward ... S.gpg-agent` line.
- **Laptop pinentry:** the laptop needs a graphical pinentry, such as `pinentry-mac` on macOS.

Setup steps are in the [nix-dev-server README](https://github.com/2140-dev/nix-dev-server#commit-signing).

Do not run `gpgconf --kill all` on the server. It stops the laptop's agent.

## Installing by hand

`nix run github:2140-dev/nix-dev-server#init` writes this repository and installs it.

To install without the wizard, from a laptop with the server in rescue mode:
1. Fill in the `FIXME`s in `configuration.nix` and `disko.nix`.
2. Run:
   ```
   nix run github:nix-community/nixos-anywhere -- \
     --flake .#workstation \
     --generate-hardware-config nixos-generate-config ./hardware-configuration.nix \
     --target-host root@<ip>
   ```
   This erases the disks listed in `disko.nix`.
3. Commit the generated `hardware-configuration.nix`.
