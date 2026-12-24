{
  nixConfig = {
    extra-substituters = [
      "https://hyprland.cachix.org"
      "https://vicinae.cachix.org"
      "https://nix-community.cachix.org"
      "https://nyx-cache.chaotic.cx/"
      "https://yazi.cachix.org"
      "https://cache.lantian.pub/lantian"
      "https://nix-cache.duxlabs.dev" # DMS (dms-shell from the dms flake's own nixpkgs)
    ];
    extra-trusted-public-keys = [
      "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
      "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk="
      "yazi.cachix.org-1:Dcdz63NZKfvUCbDGngQDAZq6kOroIrFoyO064uvLh8k="
      "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
      "dux-1:lrBykuzHKu9F6WsCbK83C9/uOrfqUY1kflRZtrUcMF0="
    ];
  };

  inputs = {
    # nixos-unstable (not nixpkgs-unstable / master): only advances after Hydra
    # has built the full NixOS jobset + passed the NixOS tests, so a
    # `nix flake update` lands on a rev fully substitutable from cache.nixos.org
    # for chrollo/killua instead of forcing local rebuilds.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    nixpkgs-master.url = "github:NixOS/nixpkgs/master";
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixpkgs-24.11-darwin";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    homemanager = {
      url = "github:rycee/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";
    emacs.url = "github:nix-community/emacs-overlay";
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    darwin.url = "github:nix-darwin/nix-darwin/master";
    darwin.inputs.nixpkgs.follows = "nixpkgs-unstable";

    flake-compat = {
      url = "github:edolstra/flake-compat";
      flake = false;
    };

    flake-utils.url = "github:numtide/flake-utils";
    mk-darwin-system.url = "github:vic/mk-darwin-system/main";
    spacebar.url = "github:cmacrae/spacebar/v1.3.0";
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";

    nonNixosGpu = {
      url = "github:exzombie/non-nixos-gpu";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # nixos specific packages
    nixospkgs.url = "github:nixos/nixpkgs/nixos-25.11";
    nixospkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    quickshell = {
      url = "git+https://git.outfoxxed.me/outfoxxed/quickshell";

      # THIS IS IMPORTANT
      # Mismatched system dependencies will lead to crashes and other issues.
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # MUST follow our nixpkgs. Without it dms-shell + dux-qt-runtime link the
    # dms flake's own Qt (e.g. 6.12.0) while QT_QPA_PLATFORMTHEME_QT6=qt6ct
    # pulls in qt6ct/Kvantum built on OUR Qt (e.g. 6.12.1). Two qtbase copies
    # in one process → QProxyStyle::standardPalette infinite recursion →
    # SIGSEGV crash loop, no bar (2026-12-19). Cost: no nix-cache.duxlabs.dev
    # hit — dms-shell + dux-qt-runtime build locally on each bump.
    dms = {
      url = "github:AvengeMedia/DankMaterialShell/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Community + first-party DMS plugins/themes. Daily-updated package set;
    # its homeModule registers every plugin disabled-by-default, flip
    # `.enable = true` per plugin. See dms/default.nix.
    dms-plugin-registry = {
      url = "github:AvengeMedia/dms-plugin-registry";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hyprland.url = "github:hyprwm/Hyprland";
    portainer-on-nixos.url = "gitlab:cbleslie/portainer-on-nixos";
    portainer-on-nixos.inputs.nixpkgs.follows = "nixpkgs";

    globalprotect-openconnect.url = "github:yuezk/GlobalProtect-openconnect";

    vicinae-extensions.url = "github:vicinaehq/extensions";
    vicinae.url = "github:vicinaehq/vicinae";

    nixCats.url = "github:BirdeeHub/nixCats-nvim";

    opencode-flake.url = "github:aodhanhayter/opencode-flake";

    chaotic = {
      url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
      inputs.home-manager.follows = "home-manager";
    };

    arkenfox = {
      url = "github:dwarfmaster/arkenfox-nixos";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database.url = "github:nix-community/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

    hyprland-plugins = {
      url = "github:hyprwm/hyprland-plugins";
      inputs.hyprland.follows = "hyprland";
    };

    yazi.url = "github:sxyazi/yazi";
    nix-yazi-plugins = {
      url = "github:lordkekz/nix-yazi-plugins?ref=yazi-v0.2.5";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-yazi-flavors.url = "github:aguirre-matteo/nix-yazi-flavors";
    firefox.url = "github:nix-community/flake-firefox-nightly";
    firefox.inputs.nixpkgs.follows = "nixpkgs";
    zed-editor-flake.url = "github:Rishabh5321/zed-editor-flake";
    nixgl = {
      url = "github:nix-community/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    system-manager = {
      url = "github:numtide/system-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    quadlet-nix = {
      url = "github:SEIAROTg/quadlet-nix";
    };

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    # Determinate Nix — replaces upstream nix daemon on chrollo + killua.
    # Ships lazy-trees (skips fetching unused flake inputs) and parallel
    # marshalling (faster daemon round-trips on big closures). Module is
    # imported in nixosConfigurations.chrollo / killua below; experimental
    # features enabled in each host's `nix.settings.experimental-features`.
    # NOT applied to archnix (system-manager) or macnix.
    determinate.url = "github:DeterminateSystems/determinate";
    spicetify-nix.url = "github:Gerg-L/spicetify-nix";
    claude-code.url = "github:sadjow/claude-code-nix";

    # iloader — Tauri iOS sideloader (install SideStore / import IPAs + pairing
    # files). Ships its own flake exposing packages.<system>.default.
    # CURRENTLY UNUSED: the package refs in chrollo/killua configuration.nix are
    # commented out because iloader builds bun2nix via IFD, and bun2nix's
    # Cargo.lock has a git dep (apple-codesign) with no outputHashes — it can't
    # build from source, only from a cached drv, which flake updates invalidate.
    # Input kept (lazy: not fetched/built while unused) so re-enabling is a
    # one-line uncomment. Re-enable once upstream bun2nix fixes outputHashes.
    iloader = {
      url = "github:nab138/iloader";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ghgrab = {
      url = "github:abhixdd/ghgrab";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Something X — GTK4 companion app for Nothing / CMF earbuds (CMF Buds
    # Pro 2 = model B172): battery, ANC, listening modes over RFCOMM.
    # Consumed in modules/common/programs/audio/shared.nix (Linux only).
    something-x = {
      url = "github:SoaOaoS/something-x";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
    };

    # Declarative MCP server catalog (Home Manager integration)
    mcp-servers-nix = {
      url = "github:natsukium/mcp-servers-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Obsidian community plugins/themes overlay — exposes pkgs.obsidianPlugins.*
    nixpille-obsidian-community-plugins = {
      url = "github:cjavad/nixpille-obsidian-community-plugins";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Official Anthropic skills repository — consumed as plain source
    anthropics-skills = {
      url = "github:anthropics/skills";
      flake = false;
    };

    # agentient/vibekit — cherry-picked skills (see modules/common/programs/dev/claude.nix)
    vibekit = {
      url = "github:agentient/vibekit";
      flake = false;
    };

    # karanb192/algo-sensei — DSA/algorithms mentor skill. Wired only into
    # the `claude-algo` launcher (see modules/common/programs/dev/claude-launchers.nix),
    # so plain `claude` sessions don't see it.
    algo-sensei = {
      url = "github:karanb192/algo-sensei";
      flake = false;
    };

    # ruvnet/ruflo — Claude Flow v3.5 (agents, commands, skills, CLI).
    # Wired in via modules/common/programs/dev/claude-resources.nix and
    # modules/common/programs/dev/ruflo-cli.nix.
    ruflo = {
      url = "github:ruvnet/ruflo/9c032d260830b225d9c75e995d664b1a8cdfe625";
      flake = false;
    };

    # the-nix-way/dev-templates — collection of Nix dev-shell templates
    # (Python, Go, Rust, Node, Java, …). Source path is exposed to `den`
    # as DEN_DEV_TEMPLATES_DIR; `den new --devshell <lang>` copies the
    # matching subdir into a new project's files/. See
    # modules/common/programs/dev/ai/den/.
    dev-templates = {
      url = "github:the-nix-way/dev-templates";
      flake = false;
    };

    # wshobson/agents — Claude Code plugin marketplace (78 plugins, 184 agents,
    # 98 commands, 150 skills). Flattened into ~/.claude/ by claude-resources.nix.
    wshobson-agents = {
      url = "github:wshobson/agents/ec7a90c03fcb6a453bf79e14de611b23d04c1c53";
      flake = false;
    };

    # garrytan/gstack — opinionated Claude Code skill bundle (46 sub-skills +
    # bin/lib/scripts/docs). Wired in via claude-resources/ as a monolithic
    # single-skill catalog (skills/gstack/ ships the whole tree); opt-in per
    # project via `claude-kit lazy add skill gstack`.
    gstack = {
      url = "github:garrytan/gstack/5f8995cc2232539f9e991e1f7c05064f63d2663a";
      flake = false;
    };

    # mattpocock/skills — cherry-pick `grill-me` + `handoff` into the
    # always-on set via `extraSkills` in claude.nix. Skills are
    # self-contained (single SKILL.md each, no cross-skill path refs), so
    # standalone install is safe — no umbrella needed.
    mattpocock-skills = {
      url = "github:mattpocock/skills/349eb107553f051004ac8fb48323ba4e0e804193";
      flake = false;
    };

    # glebis/claude-skills — 60+ flat skill dirs at repo root (agency,
    # research, telegram, etc.) + a `.claude-plugin/marketplace.json`.
    # Wired in via claude-resources/ as a per-source catalog; opt-in per
    # project via `claude-kit lazy add skill <name>`.
    glebis-claude-skills = {
      url = "github:glebis/claude-skills";
      flake = false;
    };

    # Handheld / MSI Claw
    # Pinned to a specific rev (not the floating `release` branch) so that
    # `nix flake update` does not bump the cachyos kernel. Bumping can rename/
    # remove upstream variant attrs (e.g. plain `bore` → `bore-lto-x86_64-v3`),
    # risking an unbootable config, so bump explicitly by changing the rev here.
    # The `overlays.pinned` overlay pins the kernel to xddxdd's own nixpkgs, so
    # the built kernel matches the author's binary cache regardless of our
    # nixpkgs — the built variants are substitutable from the Lantian cache
    # (`https://cache.lantian.pub/lantian`, in nixConfig above + both hosts'
    # nix.settings), so a rev bump downloads rather than compiles.
    # 2026-12-11: migrated off the old `attic.xuyh0120.win/lantian` attic
    # ("Binary cache migrated") and rotated to the new signing key after the
    # maintainer reported a server compromise (nix-cachyos-kernel#110).
    #
    # 2026-08-10: bumped ae5bc76 → d3fe12a. The nixpkgs `nix flake update`
    # (main nixpkgs f61125a → 70ce234) changed the kernel builder so the old
    # overlay no longer exposed `kernel.target`, breaking
    # `config.boot.kernelPackages.kernel.target` eval on killua. d3fe12a is
    # compatible with the new nixpkgs. The new kernel rev is UNTESTED on
    # hardware — keep a known-good boot generation to roll back to.
    #
    # 2026-12-14: bumped d3fe12a (7.1.6) → bd6bee8 (7.3.8, upstream release
    # HEAD). The migrated cache.lantian.pub only holds current builds — d3fe12a
    # had no cached variants, so killua compiled the kernel. bd6bee8's deckify
    # (+ bore-lto-x86_64-v3, latest, lts) is cached; `-lto` deckify never is.
    # Re-pin to upstream `release` HEAD whenever bumping to stay cacheable.
    #
    # 2026-12-19: bumped bd6bee8 (7.3.8) → a726b8d (7.3.9, upstream release
    # HEAD, 2026-12-17) in lockstep with main nixpkgs moving to nixos-unstable.
    nix-cachyos-kernel = {
      url = "github:xddxdd/nix-cachyos-kernel/a726b8df98985e8b8c4f6a5e962d290e7b4504f2";
    };
    jovian = {
      url = "github:Jovian-Experiments/Jovian-NixOS";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Declarative Decky plugins (`jovian.decky-loader.plugins` + pkgs.decky-plugins).
    # Temporary standalone extraction of Jovian PR #500 — drop this input and
    # its module import once the PR merges upstream (option names stay).
    decky-plugins = {
      url = "github:anna-oake/decky-plugins";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Only `nixosModules.pipewireLowLatency` is used (killua). Do NOT import
    # `platformOptimizations` — it duplicates jovian.steamos.enableSysctlConfig.
    nix-gaming = {
      url = "github:fufexan/nix-gaming";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Declarative Steam launch options / compat tools / non-Steam shortcuts
    # (Home Manager module, killua/home.nix).
    steam-config-nix = {
      url = "github:different-name/steam-config-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    pyproject-nix = {
      url = "github:pyproject-nix/pyproject.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    uv2nix = {
      url = "github:pyproject-nix/uv2nix";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pyproject-build-systems = {
      url = "github:pyproject-nix/build-system-pkgs";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.uv2nix.follows = "uv2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs @ {
    self,
    flake-utils,
    homemanager,
    home-manager,
    nixpkgs,
    neovim-nightly-overlay,
    nur,
    emacs,
    darwin,
    mk-darwin-system,
    nix-flatpak,
    nixospkgs,
    nixgl,
    system-manager,
    ...
  }: let
    inherit (darwin.lib) darwinSystem;
    inherit
      (inputs.nixpkgs-unstable.lib)
      attrValues
      makeOverridable
      optionalAttrs
      singleton
      ;

    systems = [
      "aarch64-linux"
      "i686-linux"
      "x86_64-linux"
      "aarch64-darwin"
      "x86_64-darwin"
    ];

    forAllSystems = nixpkgs.lib.genAttrs systems;
  in {
    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.alejandra);
    customOverlays = import ./overlays {inherit inputs;};
    nixosModules = import ./modules/nixos;
    homeManagerModules = import ./modules/home-manager;
    commonModules = import ./modules/common;
    crossPlatformModules = import ./modules/cross-platform;

    nixosConfigurations = {
      chrollo = nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs;};
        modules = [
          ./chrollo/configuration.nix
          inputs.quadlet-nix.nixosModules.quadlet
          inputs.determinate.nixosModules.default
        ];
      };
    };

    nixosConfigurations.killua = nixpkgs.lib.nixosSystem {
      specialArgs = {inherit inputs;};
      modules = [
        ./killua/configuration.nix
        inputs.quadlet-nix.nixosModules.quadlet
        inputs.jovian.nixosModules.jovian
        inputs.decky-plugins.nixosModules.default
        inputs.nix-gaming.nixosModules.pipewireLowLatency
        inputs.determinate.nixosModules.default
        ({
          inputs,
          pkgs,
          ...
        }: {
          nixpkgs.overlays = [
            inputs.nix-cachyos-kernel.overlays.pinned
            # Skip openldap's flaky test017-syncreplication-refresh on the
            # i686 build only. cache.nixos.org has the x86_64 openldap
            # (and its Qt/KDE reverse-deps) — touching `prev.openldap`
            # cascaded through cyrus-sasl → Qt and rehashed every KDE pkg.
            # The 32-bit variant pulled in by lutris-fhsenv via
            # pkgsi686Linux.apr-util is NOT cached (hydra doesn't fully
            # build 32-bit closures), so it builds locally and trips the
            # 7-second-sleep replication test under CPU load. Scoping the
            # override to `pkgsi686Linux` keeps the x86_64 closure untouched.
            (final: prev: {
              pkgsi686Linux = prev.pkgsi686Linux.extend (_: pPrev: {
                openldap = pPrev.openldap.overrideAttrs (_: {doCheck = false;});
              });
            })
          ];
        })
      ];
    };

    darwinConfigurations = rec {
      macnix = darwinSystem {
        system = "aarch64-darwin";
        modules = [
          homemanager.darwinModules.home-manager
          ./macnix/packages/nix-index.nix
          ./macnix/settings.nix
          ./macnix/brew.nix
          ./macnix/packages
          ./macnix
        ];
      };
    };

    systemConfigs.default = system-manager.lib.makeSystemConfig {
      modules = [
        ./archnix/system-manager.nix
      ];
    };

    homeManagerConfigurations = {
      archnix = home-manager.lib.homeManagerConfiguration {
        pkgs = inputs.nixpkgs-unstable.legacyPackages.x86_64-linux;
        extraSpecialArgs = {
          inherit inputs nixgl;
        };
        modules = [
          inputs.chaotic.homeManagerModules.default
          inputs.nix-flatpak.homeManagerModules.nix-flatpak
          inputs.vicinae.homeManagerModules.default
          inputs.nixCats.homeModule
          inputs.dms.homeModules.dank-material-shell
          inputs.dms-plugin-registry.homeModules.default
          inputs.nix-index-database.homeModules.default
          # inputs.nix-yazi-plugins.legacyPackages.x86_64-linux.homeManagerModules.default # TODO: Revisit in future
          ./archnix/home.nix
        ];
      };

      # Standalone Home Manager for the chrollo NixOS host.
      # Apply with: home-manager switch --flake .#chrollo
      chrollo = home-manager.lib.homeManagerConfiguration {
        pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
        extraSpecialArgs = {
          inherit inputs;
          hostName = "chrollo";
        };
        modules = [
          ./chrollo/home-manager/home.nix
        ];
      };

      # Standalone Home Manager for the killua NixOS host (MSI Claw).
      # Apply with: home-manager switch --flake .#killua
      killua = home-manager.lib.homeManagerConfiguration {
        pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
        extraSpecialArgs = {
          inherit inputs;
          hostName = "killua";
        };
        modules = [
          ./killua/home.nix
        ];
      };
    };

    # Alias so `nh home switch -c <host>` and `home-manager switch --flake .#<host>`
    # (both look up `homeConfigurations.<name>`) resolve to the same configs as
    # the canonical `homeManagerConfigurations` attrset above.
    homeConfigurations = self.homeManagerConfigurations;
  };
}
