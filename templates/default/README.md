# dev server

NixOS configuration for a developer workstation, built on
[nix-dev-server](https://github.com/2140-dev/nix-dev-server).

## Your settings

Edit `configuration.nix` and fill in every `FIXME`: hostname, username,
SSH keys, this repository's flake reference, and your git identity.
CI builds the system on every push, so mistakes show up there first.

## Install (once)

`nix run github:2140-dev/nix-dev-server#init` does all of this from an
empty directory. By hand: the install wipes the target disks.

```
nix run github:nix-community/nixos-anywhere -- \
  --flake .#workstation \
  --generate-hardware-config nixos-generate-config ./hardware-configuration.nix \
  --target-host root@<host>
```

Commit the generated `hardware-configuration.nix`.

## Connecting

SSH and GPG agents are forwarded from your laptop, so keys stay there.
Add to `~/.ssh/config` on the laptop (check the uid with `id -u` on the
server, and the local socket with `gpgconf --list-dirs agent-extra-socket`):

```
Host dev
  HostName <host>
  User <user>
  ForwardAgent yes
  RemoteForward /run/user/1000/gnupg/S.gpg-agent <local agent-extra-socket>
  ExitOnForwardFailure yes
```

To sign commits, import your public key on the server once and trust it:

```
gpg --import <key.asc>
echo "<fingerprint>:6:" | gpg --import-ownertrust
```

Don't run `gpgconf --kill all` on the server: the agent socket there is the
laptop's, so it stops the laptop's agent.

## Updates

The machine pulls `main` every hour and switches to it. To change
anything, push to `main`. To pick up library updates, run
`nix flake update` and push the new `flake.lock`.
