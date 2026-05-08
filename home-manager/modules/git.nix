{
  config,
  lib,
  pkgs,
  ...
}:

{
  programs.git = {
    enable = true;
    package = pkgs.git;
    extraConfig = {
      init.defaultBranch = "main";
      pull.rebase = true;
      push.autoSetupRemote = true;
      core.editor = "${pkgs.neovim}/bin/nvim";
      gpg.program = "${pkgs.gnupg}/bin/gpg2";
    };
  };

  programs.lazygit.enable = true;
}
