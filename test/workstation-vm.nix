{
  pkgs,
  extraModules ? [ ],
}:

# Boots the full workstation (system preset + home-manager bundle) and
# checks the developer user, core services and the nixvim editor.
pkgs.testers.runNixOSTest {
  name = "workstation-vm";

  # The workstation module sets nixpkgs.config (allowUnfree).
  node.pkgsReadOnly = false;

  nodes.machine =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    {
      imports = extraModules;

      services.workstation = {
        enable = true;
        user = {
          name = "alice";
          sshKeys = [ ];
        };
      };

      virtualisation.cores = 2;
      virtualisation.memorySize = 2048;
    };

  testScript = ''
    machine.wait_for_unit("multi-user.target")

    # Developer user exists with the workstation-preset groups.
    machine.succeed("getent passwd alice")
    machine.succeed("id -nG alice | grep -qw wheel")
    machine.succeed("id -nG alice | grep -qw docker")
    machine.succeed("id -nG alice | grep -qw networkmanager")

    # Core services declared by the preset are running.
    machine.wait_for_unit("sshd.service")
    machine.wait_for_unit("keyd.service")
    machine.wait_for_unit("guix-daemon.service")
    machine.wait_for_unit("earlyoom.service")

    # home-manager activated and nixvim is the user's editor.
    machine.wait_for_unit("home-manager-alice.service")
    machine.succeed("su - alice -c 'command -v nvim'")
  '';
}
