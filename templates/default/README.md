# dev server

NixOS configuration for a developer workstation, built on
[nix-dev-server](https://github.com/2140-dev/nix-dev-server).

## Your settings

Edit `configuration.nix` and fill in every `FIXME`: hostname, username,
SSH keys, this repository's flake reference, and your git identity.
CI builds the system on every push, so mistakes show up there first.

## Install (admin, once)

The install wipes the target disks.

```
nix run github:nix-community/nixos-anywhere -- \
  --flake .#workstation \
  --generate-hardware-config nixos-generate-config ./hardware-configuration.nix \
  --target-host root@<host>
```

Commit the generated `hardware-configuration.nix`.

## Updates

The machine pulls `main` every hour and switches to it. To change
anything, push to `main`. To pick up library updates, run
`nix flake update` and push the new `flake.lock`.
