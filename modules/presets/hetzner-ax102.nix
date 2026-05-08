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

  # Boot was hanging up to network-online.target timeout on the AX102.
  # systemd-networkd's wait-online unit sits there waiting for an
  # interface that never reports ready in time; disabling it lets boot
  # proceed. Same workaround used in roost's hetzner-bare-metal preset.
  systemd.network.wait-online.enable = false;
}
