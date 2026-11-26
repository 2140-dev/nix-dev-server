# Placeholder. The install replaces it with the generated file:
#   nixos-anywhere --generate-hardware-config nixos-generate-config ./hardware-configuration.nix ...
{ modulesPath, ... }:

{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [
    "ahci"
    "nvme"
    "xhci_pci"
  ];

  nixpkgs.hostPlatform = "x86_64-linux";
}
