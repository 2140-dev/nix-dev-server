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
      # FIXME: the target disk, by id (`ls -l /dev/disk/by-id`). /dev/nvmeXn1
      # names can swap between boots.
      device = lib.mkDefault "/dev/disk/by-id/nvme-FIXME";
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
