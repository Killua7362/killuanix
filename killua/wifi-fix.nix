# Intel BE200 WiFi suspend fix
# The BE200 fails to resume from D3cold after suspend.
# Source: https://community.intel.com/t5/Wireless/Wifi-be200-not-working-after-suspend/m-p/1694272
{
  config,
  lib,
  pkgs,
  ...
}: {
  # ── Disable D3cold for the Intel BE200/BE201 WiFi ──
  # Prevents WiFi from dying after suspend/resume. On the Claw 8 AI+ it's the
  # Lunar Lake CNVi part at 00:14.3, PCI ID 8086:a840 — NOT the discrete
  # BE200's 0x272b, which this rule used to match (so it never applied).
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x8086", ATTR{device}=="0xa840", ATTR{d3cold_allowed}="0"
  '';

  # ── Fallback: reload WiFi modules on suspend/resume ──
  # Kept until the D3cold rule above is confirmed working on its own (it was
  # never actually active before 2026-12-20). If WiFi survives a few
  # suspend cycles with these two services disabled, drop them.
  systemd.services.wifi-resume-fix = {
    description = "Reload Intel WiFi modules after resume";
    after = ["suspend.target" "hibernate.target" "hybrid-sleep.target"];
    wantedBy = ["suspend.target" "hibernate.target" "hybrid-sleep.target"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.kmod}/bin/modprobe iwlwifi";
    };
  };

  systemd.services.wifi-suspend-unload = {
    description = "Unload Intel WiFi modules before suspend";
    before = ["sleep.target"];
    wantedBy = ["sleep.target"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.bash}/bin/bash -c '${pkgs.kmod}/bin/modprobe -r iwlmvm iwlwifi || true'";
    };
  };
}
