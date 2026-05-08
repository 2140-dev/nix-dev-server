{
  description = "Bitcoin Core development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nix-dev-server.url = "github:2140-dev/nix-dev-server";
    nix-dev-server.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      nixpkgs,
      nix-dev-server,
      ...
    }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-darwin"
      ];
    in
    {
      devShells = forAllSystems (system: {
        default = nix-dev-server.devShells.${system}.bitcoin-core;
      });
    };
}
