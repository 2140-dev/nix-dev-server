{
  # Hetzner UEFI ignores NVRAM boot entries; GRUB installs to the removable
  # EFI path and the EF02 partition so either firmware mode finds it.
  boot.loader = {
    grub = {
      enable = true;
      efiSupport = true;
      efiInstallAsRemovable = true;
    };
    efi.canTouchEfiVariables = false;
  };

  # wait-online never sees the interface come up and stalls boot.
  systemd.network.wait-online.enable = false;
}
