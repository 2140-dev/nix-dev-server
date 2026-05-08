{
  description = "Reusable NixOS modules and home-manager bundles for a bitcoin developer workstation";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nixvim.url = "github:nix-community/nixvim";
    nixvim.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      nixvim,
    }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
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
        hetzner-ax102 = ./modules/presets/hetzner-ax102.nix;

        # Batteries-included entry point. Imports home-manager at the
        # system level and wires the developer user with the full
        # homeManagerModules.default bundle when the workstation preset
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
                  self.homeManagerModules.default
                ];
              };
            };
          };
      };

      homeManagerModules = {
        terminal = ./home-manager/modules/terminal.nix;
        git = ./home-manager/modules/git.nix;

        # Wraps the kickstart nixvim config with the upstream nixvim
        # provider module. Importing ./home-manager/modules/nixvim.nix
        # alone is meaningless — that file only contains the kickstart
        # imports and assumes the provider is already in scope.
        nixvim = {
          imports = [
            nixvim.homeManagerModules.nixvim
            ./home-manager/modules/nixvim.nix
          ];
        };

        # Full bundle: nixvim + terminal + git, plus a stateVersion
        # default and a few extra developer packages.
        default =
          { lib, pkgs, ... }:
          {
            imports = [
              self.homeManagerModules.nixvim
              self.homeManagerModules.terminal
              self.homeManagerModules.git
            ];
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
          import ./test/workstation-vm.nix { inherit pkgs extraModules; };
      };

      checks = forAllLinux (system: {
        workstation-vm = self.lib.mkWorkstationVMTest {
          pkgs = pkgsFor system;
        };
      });

      formatter = forAllSystems (system: (pkgsFor system).nixfmt-tree);
    };
}
