{pkgs, ...}: {
  boot.loader.systemd-boot.enable = false;
  boot.loader.grub = {
    enable = true;
    efiSupport = true;
    device = "nodev";
    useOSProber = false;
    configurationLimit = 15;
    default = "saved";
    timeoutStyle = "menu";
    splashImage = null;
    gfxmodeEfi = "1920x1080";
    #    theme = "${pkgs.distro-grub-themes}/nixos";
    extraEntries = ''
      menuentry "Windows Boot Manager (on /dev/nvme0n1p1)" --class windows --class os {
        savedefault
        insmod part_gpt
        insmod fat
        search --no-floppy --fs-uuid --set=root 3E7B-8C61
        chainloader /EFI/Microsoft/Boot/bootmgfw-original.efi
      }
      menuentry "Reboot" --class restart {
        reboot
      }
      menuentry "Shutdown" --class shutdown {
        halt
      }
    '';
    # The firmware only ever launches \EFI\Microsoft\Boot\bootmgfw.efi, so that
    # file (and the fallback bootx64.efi) are copies of GRUB. They must be
    # refreshed on every install, or a GRUB upgrade leaves an old core loading
    # new modules ("symbol 'grub_memcpy' not found").
    extraInstallCommands = ''
      ${pkgs.coreutils}/bin/cp -f /boot/EFI/NixOS-boot/grubx64.efi /boot/EFI/Microsoft/Boot/bootmgfw.efi
      ${pkgs.coreutils}/bin/cp -f /boot/EFI/NixOS-boot/grubx64.efi /boot/EFI/Boot/bootx64.efi
    '';
  };
  boot.loader.efi.canTouchEfiVariables = true;
}
