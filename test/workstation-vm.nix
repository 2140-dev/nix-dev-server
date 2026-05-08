{
  pkgs,
  extraModules ? [ ],
}:

# VM test: boot a NixOS VM with the workstation preset enabled, verify
# the developer user is created with the expected groups, sshd is up,
# and the keyd remap service is active. Parameterized so downstream
# consumers can layer their own modules and run the same assertions.
pkgs.testers.runNixOSTest {
  name = "workstation-vm";

  nodes.machine =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    {
      imports = [
        ../modules/workstation.nix
      ]
      ++ extraModules;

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
  '';
}
