{
  description = "Reusable NixOS modules and home-manager bundles for a bitcoin developer workstation";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nixvim.url = "github:nix-community/nixvim";

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      nixvim,
      disko,
    }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      linuxSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      # Subset where the bitcoin-core dev-shell is known to evaluate.
      # Matches the historical eachSystem list from the original
      # home-manager/bitcoin/flake.nix.
      bitcoinSystems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];

      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      forAllLinux = nixpkgs.lib.genAttrs linuxSystems;

      pkgsFor = system: import nixpkgs { inherit system; };
    in
    {
      nixosModules = {
        workstation = ./modules/workstation.nix;
        hetzner-bare-metal = ./modules/presets/hetzner-bare-metal.nix;

        # Batteries-included entry point. Imports home-manager at the
        # system level and wires the developer user with the full
        # homeModules.default bundle when the workstation preset
        # is enabled. Use nixosModules.workstation directly to manage
        # home-manager out of band.
        default =
          { config, lib, ... }:
          {
            imports = [
              home-manager.nixosModules.home-manager
              ./modules/workstation.nix
            ];
            config = lib.mkIf config.services.workstation.enable {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                users.${config.services.workstation.user.name}.imports = [
                  self.homeModules.default
                ];
              };
            };
          };
      };

      homeModules = {
        # Wraps the kickstart nixvim config with the upstream nixvim
        # provider module. Importing ./home-manager/modules/nixvim.nix
        # alone is meaningless — that file only contains the kickstart
        # imports and assumes the provider is already in scope.
        nixvim = {
          imports = [
            nixvim.homeModules.nixvim
            ./home-manager/modules/nixvim.nix
          ];
        };

        # nixvim plus a stateVersion default and a few extra developer
        # packages. Shell, git and tmux are configured system-wide by
        # the workstation module.
        default =
          { lib, pkgs, ... }:
          {
            imports = [ self.homeModules.nixvim ];
            home.packages = with pkgs; [ tokei ];
            home.stateVersion = lib.mkDefault "25.05";
          };
      };

      devShells = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
        in
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.nixos-rebuild
              pkgs.nixos-anywhere
            ];
          };
        }
        // nixpkgs.lib.optionalAttrs (builtins.elem system bitcoinSystems) {
          bitcoin-core = import ./devShells/bitcoin-core.nix { inherit pkgs; };
        }
      );

      templates = {
        default = {
          path = ./templates/default;
          description = "Developer workstation scaffold";
        };
        bitcoin-core = {
          path = ./templates/bitcoin-core;
          description = "Bitcoin Core development shell";
        };
      };

      lib = {
        # VM-based workstation test, parameterized so downstream consumers
        # can layer their own modules and run the same assertions.
        mkWorkstationVMTest =
          {
            pkgs,
            extraModules ? [ ],
          }:
          import ./test/workstation-vm.nix {
            inherit pkgs;
            extraModules = [ self.nixosModules.default ] ++ extraModules;
          };
      };

      checks = forAllLinux (system: {
        workstation-vm = self.lib.mkWorkstationVMTest {
          pkgs = pkgsFor system;
        };
      });

      # The deployment template, built against this checkout.
      nixosConfigurations.template = nixpkgs.lib.nixosSystem {
        modules = [
          disko.nixosModules.disko
          self.nixosModules.default
          self.nixosModules.hetzner-bare-metal
          ./templates/default/disko.nix
          ./templates/default/configuration.nix
        ];
      };

      formatter = forAllSystems (system: (pkgsFor system).nixfmt-tree);
    };
}
