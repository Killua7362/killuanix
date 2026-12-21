{...}: {
  # Commenting an import out is the whole off-switch: service-bridge marks the
  # Glance tile "disabled" and glance.nix hides dependent UI (search box,
  # feeds panel) whenever the unit is no longer defined. Uncommenting
  # brings all of it back — no flags to flip.
  imports = [
    ./portainer.nix
    # ./searxng.nix  # disabled 2026-12-20 — Glance tile auto-shows "disabled" while commented out (also hides the Home search box)
    ./litellm.nix
    ./icloud-drive
    ./excalidraw.nix
    ./mermaid-live.nix
    ./glance.nix
    ./karakeep.nix
    ./speedtest-tracker.nix
    # ./rss-bridge.nix  # disabled 2026-12-20 — Glance tile auto-shows "disabled" while commented out
    # ./freshrss  # disabled 2026-12-20 — Glance tile auto-shows "disabled" while commented out (also hides the Home feeds panel); re-enable volumes below too
    # ./cronicle  # disabled 2026-12-19 — re-enable by uncommenting this + the cronicle volumes below.
    ./boeing
    # ./matrix  # Matrix/Synapse/Element/mautrix stack disabled — not built or run.
    #           # Re-enable by uncommenting this + the matrix volumes/network below.
    ./service-bridge
    ./cliphist-viewer
    # ./cockpit.nix  # Cockpit disabled (2026-12-20) — Glance service-bridge tiles cover
    #                # start/stop. Re-enable: uncomment this.
  ];

  # ── quadlet-nix: Rootful container orchestration ──
  virtualisation.quadlet = {
    enable = true;

    # ── Shared volumes ──
    volumes = {
      portainer_data.volumeConfig = {};
      karakeep_data.volumeConfig = {};
      karakeep_meili_data.volumeConfig = {};
      # ── freshrss + rss-bridge disabled (see imports above); podman keeps the volume data ──
      # freshrss_data.volumeConfig = {};
      # freshrss_extensions.volumeConfig = {};
      # rss_bridge_cache.volumeConfig = {};
      speedtest_data.volumeConfig = {};
      # ── cronicle disabled (see ./cronicle import above) ──
      # cronicle_data.volumeConfig = {};
      # cronicle_logs.volumeConfig = {};
      # cronicle_plugins.volumeConfig = {};
      boeing_mongo_data.volumeConfig = {};
      boeing_redis_data.volumeConfig = {};
      boeing_pg_data.volumeConfig = {};
      # ── matrix stack disabled (see ./matrix import above) ──
      # matrix_postgres_data.volumeConfig = {};
      # matrix_synapse_data.volumeConfig = {};
      # mautrix_telegram_data.volumeConfig = {};
      # mautrix_whatsapp_data.volumeConfig = {};
      # mautrix_meta_instagram_data.volumeConfig = {};
      # mautrix_meta_messenger_data.volumeConfig = {};
    };

    # ── Shared networks ──
    networks = {
      portainer-net.networkConfig = {
        subnets = ["10.89.1.0/24"];
      };
      # matrix stack disabled (see ./matrix import above)
      # matrix-net.networkConfig = {
      #   subnets = ["10.89.2.0/24"];
      # };
      karakeep-net.networkConfig = {
        subnets = ["10.89.3.0/24"];
      };
    };
  };
}
