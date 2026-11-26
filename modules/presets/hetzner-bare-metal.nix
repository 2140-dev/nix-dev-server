{
  config,
  lib,
  pkgs,
  ...
}:

{
  # GRUB with efiInstallAsRemovable + an EF02 BIOS boot partition is the
  # known-working pattern on Hetzner. systemd-boot's NVRAM-only install
  # (and even its fallback path with canTouchEfiVariables=false) is
  # silently ignored by Hetzner UEFI. GRUB installs to both
  # /EFI/BOOT/BOOTX64.EFI (UEFI removable path) and the EF02 partition
  # (BIOS embed), so the firmware finds it either way.
  boot.loader = {
    grub = {
      enable = true;
      efiSupport = true;
      efiInstallAsRemovable = true;
      # disko auto-populates `devices` from disks with an EF02 partition.
    };
    efi.canTouchEfiVariables = false;
  };

  # Boot hangs until the network-online.target timeout otherwise: the
  # wait-online unit waits for an interface that never reports ready.
  systemd.network.wait-online.enable = false;
}
