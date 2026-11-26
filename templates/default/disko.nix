{ lib, ... }:

# Starting-point disko layout: GPT with EF02 BIOS boot + ESP, single LVM
# volume group with ext4 root. Compatible with both EFI and BIOS systems
# (matches the hetzner-bare-metal preset's GRUB-removable bootloader).
#
# Adapt to your target hardware. See https://github.com/nix-community/disko/tree/master/example
# for ZFS, btrfs, mirrored, and encrypted variants.
{
  disko.devices = {
    disk.disk1 = {
      # FIXME: set to the target disk on your hardware. Check with `lsblk`.
      device = lib.mkDefault "/dev/sda";
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          boot = {
            name = "boot";
            size = "1M";
            type = "EF02";
          };
          esp = {
            name = "ESP";
            size = "500M";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
            };
          };
          root = {
            name = "root";
            size = "100%";
            content = {
              type = "lvm_pv";
              vg = "pool";
            };
          };
        };
      };
    };
    lvm_vg.pool = {
      type = "lvm_vg";
      lvs.root = {
        size = "100%FREE";
        content = {
          type = "filesystem";
          format = "ext4";
          mountpoint = "/";
          mountOptions = [ "defaults" ];
        };
      };
    };
  };
}
