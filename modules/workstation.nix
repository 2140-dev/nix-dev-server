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
        description = "Primary developer user.";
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

    autoUpgrade.flake = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "github:alice/dev-server#workstation";
      description = ''
        Flake output to pull and switch to every hour. `null` disables
        automatic upgrades.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];

    # claude-code is unfree.
    nixpkgs.config.allowUnfree = true;

    time.timeZone = cfg.timeZone;
    i18n.defaultLocale = cfg.locale;

    environment.systemPackages =
      (with pkgs; [
        bat
        btop
        curl
        eza
        fd
        fzf
        gh
        gnupg
        htop
        hyperfine
        jq
        just
        magic-wormhole
        ncdu
        nettools
        pinentry-curses
        pinentry-tty
        ripgrep
        rsync
        time
        tor
        wget
        wl-clipboard
        yubikey-manager
        yubikey-personalization

        delta
        difftastic
        doxygen
        gcc
        lazygit
        lua
        python3
        rustup
        uv
        zellij

        claude-code
        opencode

        # Bitcoin Core guix builds (macOS SDK extraction and codesigning).
        cpio
        pbzx
        rcodesign
        xar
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

    programs.bash.shellAliases = {
      l = "eza -alh";
      ll = "eza -l";
      ls = "eza";
    };

    programs.git = {
      enable = true;
      config = {
        init.defaultBranch = "master";
        pull.rebase = true;
        push.autoSetupRemote = true;
        core.editor = "nvim";
        gpg.program = "${pkgs.gnupg}/bin/gpg2";
      };
    };

    programs.gnupg.agent = {
      enable = true;
      enableSSHSupport = true;
    };

    programs.direnv = {
      enable = true;
      nix-direnv.enable = true;
    };

    programs.starship = {
      enable = true;
      settings = {
        directory.truncation_length = 3;
        gcloud.disabled = true;
        aws.disabled = true;
        memory_usage.disabled = true;
        shlvl.disabled = true;
      };
    };

    programs.zoxide.enable = true;

    programs.mosh.enable = true;

    programs.tmux = {
      enable = true;
      shortcut = "a";
      baseIndex = 1;
      historyLimit = 50000;
      terminal = "tmux-256color";
      keyMode = "vi";
      extraConfig = ''
        # Pass through ghostty capabilites
        set -ga terminal-overrides ",xterm-ghostty:*"

        # copy to clipboard
        bind -T copy-mode-vi v send -X begin-selection
        bind -T copy-mode-vi y send-keys -X copy-pipe 'wl-copy &> /dev/null'
        bind -T copy-mode-vi Enter send-keys -X cancel

        # Avoid ESC delay
        set -s escape-time 0

        # Fix titlebar
        set -g set-titles on
        set -g set-titles-string "#T"

        # Mouse friendly
        set -g mouse on

        # Move between panes with vi keys
        bind h select-pane -L
        bind j select-pane -D
        bind k select-pane -U
        bind l select-pane -R

        # Avoid date/time taking up space
        set -g status-right ""
        set -g status-right-length 0

        set-option -g focus-events on

        # Switch to last window
        bind-key L last-window

        # Avoid env vars mangling with tmux and direnv
        # https://github.com/direnv/direnv/wiki/Tmux
        set-option -g update-environment "DIRENV_DIFF DIRENV_DIR DIRENV_WATCHES"
        set-environment -gu DIRENV_DIFF
        set-environment -gu DIRENV_DIR
        set-environment -gu DIRENV_WATCHES
        set-environment -gu DIRENV_LAYOUT
      '';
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
        AllowAgentForwarding = true;
        # Lets a forwarded gpg-agent socket replace a stale one on reconnect.
        StreamLocalBindUnlink = true;
      };
    };

    services.guix.enable = true;

    # Heavy builds (bitcoin core + functional tests) have locked up 64 GB
    # boxes with no swap.
    zramSwap = {
      enable = true;
      algorithm = "zstd";
      memoryPercent = 25;
    };
    services.earlyoom = {
      enable = true;
      freeMemThreshold = 10;
      freeSwapThreshold = 10;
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

    system.autoUpgrade = lib.mkIf (cfg.autoUpgrade.flake != null) {
      enable = true;
      flake = cfg.autoUpgrade.flake;
      flags = [ "-L" ];
      dates = "hourly";
      randomizedDelaySec = "10min";
    };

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
