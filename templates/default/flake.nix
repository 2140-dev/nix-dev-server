{
  description = "Developer workstation";

  inputs = {
    nix-dev-server.url = "github:2140-dev/nix-dev-server";
    nixpkgs.follows = "nix-dev-server/nixpkgs";
    disko.follows = "nix-dev-server/disko";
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
