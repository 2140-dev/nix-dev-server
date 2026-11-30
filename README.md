# nix-dev-server

Reusable NixOS modules and home-manager bundles for a bitcoin developer
workstation. Curated dev tooling, guix, sshd with SSH and GPG agent
forwarding, rootless docker, an opinionated tmux/starship/git setup,
a nixvim editor, and a cross-platform Bitcoin Core dev-shell.

## Status

Alpha. The public API may change.

## What it provides

- `nixosModules.default` — the workstation preset plus home-manager,
  with nixvim for the developer user.
- `nixosModules.workstation` — the bare workstation preset. Typed
  options (`services.workstation.user`, `timeZone`, `locale`,
  `extraPackages`), curated dev tools, git/tmux/starship/direnv/zoxide,
  agent forwarding, mosh, guix, zram + earlyoom, nix store cleanup,
  sshd hardening, rootless docker. No home-manager wiring.
- `nixosModules.hetzner-bare-metal` — bootloader and `network-online`
  workarounds for Hetzner bare metal.
- `homeModules.nixvim` — the nixvim editor.
- `devShells.<system>.bitcoin-core` — Bitcoin Core development
  environment. Available on `x86_64-linux` and `aarch64-darwin`.
- `templates.default` — workstation deployment scaffold.
- `templates.bitcoin-core` — Bitcoin Core dev-shell scaffold (flake +
  .envrc + justfile).

## Quick start

Add `nix-dev-server` to your flake inputs:

```nix
inputs = {
  nixpkgs.url    = "github:NixOS/nixpkgs/nixos-unstable";
  disko.url      = "github:nix-community/disko";
  disko.inputs.nixpkgs.follows = "nixpkgs";
  nix-dev-server.url = "github:2140-dev/nix-dev-server";
  nix-dev-server.inputs.nixpkgs.follows = "nixpkgs";
};
```

Import `nixosModules.default` (and an env preset, if applicable):

```nix
{
  imports = [
    nix-dev-server.nixosModules.default
    nix-dev-server.nixosModules.hetzner-bare-metal
  ];

  # claude-code is unfree.
  nixpkgs.config.allowUnfree = true;

  services.workstation = {
    enable = true;
    user = {
      name = "alice";
      sshKeys = [
        "ssh-ed25519 AAAA... alice@laptop"
      ];
    };
  };
}
```

That's the whole deployment: dev tools, shell setup, guix, sshd,
docker, and nixvim wired for `alice`. Set the
developer's git identity per user with
`home-manager.users.alice.programs.git` (see the template).

## Onboarding a developer

Admin, once per machine: order the server, boot it into the Hetzner
rescue system with the developer's SSH key, and send them its IP.

Developer, from their laptop:

```
mkdir dev-server && cd dev-server
nix run github:2140-dev/nix-dev-server#init
```

`init` reads the disks, CPU and RAM from the rescue system and proposes
a layout (the smallest disk for the system, any others as `/data`,
`/data2`, ...). It asks for the hostname, username, SSH keys, git
identity, signing key, time zone and an optional flake to auto-upgrade
from, offering defaults from the laptop. It then writes and commits
`configuration.nix` and `disko.nix` to a local git repository, installs
NixOS with `nixos-anywhere`, imports the GPG key on the server and adds
a `Host` entry with agent forwarding to `~/.ssh/config`. It creates
nothing remotely; `init --dry-run` stops after writing the files.

Pushing the repository wherever the auto-upgrade flake points makes the
machine pull it every hour (`services.workstation.autoUpgrade.flake`).
Library updates arrive when the developer runs `nix flake update` and
pushes the lock file.

To set things up by hand instead, use `nix flake init -t
github:2140-dev/nix-dev-server` and fill in the `FIXME`s.

## Bring your own home-manager

If you manage home-manager out of band (or want a different
per-developer configuration), use `nixosModules.workstation` instead.
The preset asserts nothing about home-manager and leaves user-level
configuration to you.

```nix
{
  imports = [
    home-manager.nixosModules.home-manager
    nix-dev-server.nixosModules.workstation
  ];

  services.workstation = {
    enable = true;
    user.name = "alice";
    user.sshKeys = [ ... ];
  };

  home-manager.users.alice = {
    # your own composition — e.g. nix-dev-server.homeModules.nixvim
    # or roll your own.
  };
}
```

## Bitcoin Core dev-shell

Use the dev-shell directly without setting up a workstation:

```bash
# in your bitcoin clone:
echo "use flake github:2140-dev/nix-dev-server#bitcoin-core" > .envrc
direnv allow
```

Or scaffold a local flake (with a pinnable `flake.lock`) and a Bitcoin
Core build justfile:

```
nix flake init -t github:2140-dev/nix-dev-server#bitcoin-core
direnv allow
just --list
```

The shell ships clang+mold, cmake+ninja, gdb, the python deps used by
the functional tests, and (on Linux) bcc/bpftrace/systemtap for the
USDT test runner.

## Tests

```
nix flake check
```

runs `workstation-vm`: boots a NixOS VM with `nixosModules.default`
and asserts the developer user has the expected groups, the core
services (sshd, guix, earlyoom, nix-gc) come up, agent forwarding is
set up, and home-manager installs nvim.

CI also builds `nixosConfigurations.template`, the deployment template
evaluated against the current checkout.

## License

MIT. See [LICENSE](LICENSE).
