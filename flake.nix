{
  description = "Reusable NixOS modules and home-manager bundles for a bitcoin developer workstation";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nixvim.url = "github:nix-community/nixvim";
    nixvim.inputs.nixpkgs.follows = "nixpkgs";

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
      bitcoinSystems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];

      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      forAllLinux = nixpkgs.lib.genAttrs linuxSystems;

      pkgsFor = system: nixpkgs.legacyPackages.${system};
    in
    {
      nixosModules = {
        workstation = ./modules/workstation.nix;
        hetzner-bare-metal = ./modules/presets/hetzner-bare-metal.nix;

        # workstation plus home-manager with nixvim for the developer user.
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
                users.${config.services.workstation.user.name} = {
                  imports = [ self.homeModules.nixvim ];
                  home.stateVersion = lib.mkDefault "25.05";
                };
              };
            };
          };
      };

      homeModules.nixvim = {
        imports = [
          nixvim.homeModules.nixvim
          ./home-manager/kickstart.nixvim/nixvim.nix
        ];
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

      packages = forAllSystems (system: {
        init = (pkgsFor system).writeShellApplication {
          name = "init";
          runtimeInputs = with (pkgsFor system); [
            coreutils
            gawk
            gnugrep
            gnused
            gum
            nixos-anywhere
            openssh
          ];
          text = ''
            TEMPLATE=${./templates/default}
            STATE_VERSION=${nixpkgs.lib.trivial.release}
          ''
          + builtins.readFile ./init/init.sh;
        };
      });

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

      checks = forAllLinux (system: {
        init = self.packages.${system}.init;
        workstation-vm = import ./test/workstation-vm.nix {
          pkgs = pkgsFor system;
          module = self.nixosModules.default;
        };
      });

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
