{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    # FIXME: generate this on first install with
    # `nixos-anywhere --generate-hardware-config nixos-generate-config ./hardware-configuration.nix`
    ./hardware-configuration.nix
  ];

  # FIXME: hostname for this machine.
  networking.hostName = "workstation";

  # FIXME: pin once at install. Controls migration semantics for stateful
  # services across NixOS releases. Never bump after initial deploy.
  system.stateVersion = "25.05";

  services.workstation = {
    enable = true;

    # FIXME: developer user details.
    user = {
      name = "alice";
      sshKeys = [
        "ssh-ed25519 AAAA... your-key-here"
      ];
    };

    # Optional overrides; UTC + en_US.UTF-8 are the defaults.
    # timeZone = "Europe/London";
    # locale = "en_GB.UTF-8";
  };
}
