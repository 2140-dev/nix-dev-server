{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.workstation;
  gpgNoAutostart = pkgs.writeShellScriptBin "gpg2" ''
    exec ${pkgs.gnupg}/bin/gpg2 --no-autostart "$@"
  '';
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
    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      min-free = 20 * 1024 * 1024 * 1024;
      max-free = 100 * 1024 * 1024 * 1024;
    };
    nix.gc = {
      automatic = true;
      dates = "daily";
      options = "--delete-older-than 7d";
    };
    nix.optimise.automatic = true;

    services.journald.settings.Journal.SystemMaxUse = "2G";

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
        ripgrep
        rsync
        time
        tor
        wget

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
        codex
        opencode
        tokei

        # Bitcoin Core guix builds (macOS SDK extraction and codesigning).
        cpio
        pbzx
        rcodesign
        xar
      ])
      ++ cfg.extraPackages;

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
        # Signs with the gpg-agent forwarded from the laptop; a local agent
        # would take over its socket.
        gpg.program = "${gpgNoAutostart}/bin/gpg2";
      };
    };

    # A stable path to the forwarded SSH agent, so tmux panes keep working
    # after a reconnect.
    environment.etc."ssh/sshrc".text = ''
      if [ -S "$SSH_AUTH_SOCK" ]; then
        ${pkgs.coreutils}/bin/mkdir -p "$HOME/.ssh"
        ${pkgs.coreutils}/bin/ln -sfn "$SSH_AUTH_SOCK" "$HOME/.ssh/agent.sock.$$"
        ${pkgs.coreutils}/bin/mv -fT "$HOME/.ssh/agent.sock.$$" "$HOME/.ssh/agent.sock"
      fi
    '';
    environment.extraInit = ''
      if [ -S "$HOME/.ssh/agent.sock" ]; then
        export SSH_AUTH_SOCK="$HOME/.ssh/agent.sock"
      fi
    '';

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

        # Copy to the local clipboard over OSC 52.
        set -g set-clipboard on
        bind -T copy-mode-vi v send -X begin-selection
        bind -T copy-mode-vi y send -X copy-selection-and-cancel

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
        set-environment -g SSH_AUTH_SOCK "$HOME/.ssh/agent.sock"
      '';
    };

    networking = {
      networkmanager.enable = true;
      firewall = {
        enable = true;
        allowPing = true;
      };
    };

    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        PermitRootLogin = "no";
        KbdInteractiveAuthentication = false;
        AllowAgentForwarding = true;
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

    virtualisation.docker.rootless = {
      enable = true;
      setSocketVariable = true;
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
        "networkmanager"
      ];
      openssh.authorizedKeys.keys = cfg.user.sshKeys;
      # Keeps /run/user/<uid> around so the forwarded gpg-agent socket has
      # somewhere to land.
      linger = true;
    };
    systemd.user.tmpfiles.users.${cfg.user.name}.rules = [ "d %t/gnupg 0700 - - -" ];
  };
}
