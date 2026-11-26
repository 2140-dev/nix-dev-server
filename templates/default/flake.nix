{
  description = "Developer workstation";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    nix-dev-server.url = "github:2140-dev/nix-dev-server";
    nix-dev-server.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      nixpkgs,
      disko,
      nix-dev-server,
      ...
    }:
    {
      nixosConfigurations.workstation = nixpkgs.lib.nixosSystem {
        modules = [
          disko.nixosModules.disko
          nix-dev-server.nixosModules.default
          nix-dev-server.nixosModules.hetzner-bare-metal
          ./disko.nix
          ./configuration.nix
        ];
      };
    };
}
