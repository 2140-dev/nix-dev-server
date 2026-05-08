{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.workstation;
in
{
  options.services.workstation = with lib; {
    enable = mkEnableOption "the developer workstation preset";

    user = {
      name = mkOption {
        type = types.str;
        example = "alice";
        description = ''
          Primary developer user. Created with `wheel`, `docker`, and
          `networkmanager` group membership and sudo without password. If
          a user with this name is already configured elsewhere (e.g. by
          a consumer's `common.nix`), NixOS list-merging extends them
          rather than replacing — extra ssh keys and groups accumulate.
        '';
      };

      sshKeys = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "SSH public keys authorized for this user.";
      };
    };

    timeZone = mkOption {
      type = types.str;
      default = "UTC";
      example = "Europe/London";
      description = "System time zone.";
    };

    locale = mkOption {
      type = types.str;
      default = "en_US.UTF-8";
      example = "en_GB.UTF-8";
      description = "Default locale.";
    };

    extraPackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Additional packages on top of the curated dev-tools list.";
    };
  };

  config = lib.mkIf cfg.enable {
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];

    time.timeZone = cfg.timeZone;
    i18n.defaultLocale = cfg.locale;

    environment.systemPackages =
      (with pkgs; [
        bat
        curl
        direnv
        eza
        fd
        fzf
        gh
        git
        gnupg
        htop
        jq
        just
        magic-wormhole
        mosh
        ncdu
        nettools
        pinentry-curses
        pinentry-tty
        ripgrep
        rsync
        starship
        time
        tor
        wget
        wl-clipboard
        yubikey-manager
        yubikey-personalization
        zoxide

        delta
        difftastic
        doxygen
        lazygit
        lua
        python3
        rustup
        uv
      ])
      ++ cfg.extraPackages;

    fonts = {
      packages = with pkgs; [
        dejavu_fonts
        font-awesome
        nerd-fonts.jetbrains-mono
        noto-fonts
        noto-fonts-color-emoji
      ];
      fontconfig.defaultFonts = {
        monospace = [ "JetBrainsMono Nerd Font" ];
        sansSerif = [ "DejaVu Sans" ];
        serif = [ "DejaVu Serif" ];
      };
    };

    # Lightweight system-wide aliases benefit any user (operator + dev).
    # Personal shell config lives in homeManagerModules.terminal.
    programs.bash.shellAliases = {
      l = "eza -alh";
      ll = "eza -l";
      ls = "eza";
    };

    networking = {
      networkmanager.enable = true;
      firewall = {
        enable = true;
        allowPing = true;
        allowedTCPPorts = [ 22 ];
      };
    };

    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        PermitRootLogin = "no";
        KbdInteractiveAuthentication = false;
      };
    };

    # YubiKey support: smartcard daemon + udev rules so a non-root user
    # can talk to the device.
    services.pcscd.enable = true;
    services.udev.packages = [
      pkgs.yubikey-personalization
      pkgs.libu2f-host
    ];

    services.keyd = {
      enable = true;
      keyboards.default = {
        ids = [ "*" ];
        settings.main."capslock" = "esc";
      };
    };

    virtualisation.docker = {
      enable = true;
      rootless = {
        enable = true;
        setSocketVariable = true;
      };
    };

    # Only path in is ssh key auth — no password to prompt under sudo.
    security.sudo.wheelNeedsPassword = false;

    users.users.${cfg.user.name} = {
      isNormalUser = lib.mkDefault true;
      extraGroups = [
        "wheel"
        "docker"
        "networkmanager"
      ];
      openssh.authorizedKeys.keys = cfg.user.sshKeys;
    };
  };
}
