{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [ ./hardware-configuration.nix ];

  # FIXME: hostname for this machine.
  networking.hostName = "workstation";

  # Set once at install; never change it afterwards.
  system.stateVersion = "26.05";

  # claude-code is unfree.
  nixpkgs.config.allowUnfree = true;

  services.workstation = {
    enable = true;

    # FIXME: your username and SSH public keys.
    user = {
      name = "alice";
      sshKeys = [
        "ssh-ed25519 AAAA... alice@laptop"
      ];
    };

    # FIXME: this repository, so the machine pulls your changes hourly.
    autoUpgrade.flake = "github:alice/dev-server#workstation";

    # Optional; UTC and en_US.UTF-8 are the defaults.
    # timeZone = "Europe/London";
    # locale = "en_GB.UTF-8";
    # extraPackages = with pkgs; [ go ];
  };

  # FIXME: your git identity.
  home-manager.users.${config.services.workstation.user.name}.programs.git = {
    enable = true;
    settings.user = {
      name = "Alice";
      email = "alice@example.com";
    };
    # signing = {
    #   key = "<gpg key id>";
    #   signByDefault = true;
    # };
  };
}
