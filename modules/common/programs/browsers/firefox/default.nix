{
  pkgs,
  lib,
  config,
  inputs,
  self,
  ...
}: let
  firefoxCSS = builtins.fetchGit {
    url = "https://github.com/greeeen-dev/natsumi-browser.git";
    rev = "c78d2c0c57986464ed9258c7a0eb82d8e7da69fb"; # natsumi v6.12.6 (2026-12-13)
  };

  fschromeconfig = builtins.fetchGit {
    url = "https://github.com/MrOtherGuy/fx-autoconfig";
    rev = "dfdab5684faffc112b76ccb1d8cab7f75da0102c";
  };

  # Bitwarden desktop app native-messaging manifest. Bitwarden's desktop
  # package ships `desktop_proxy` at libexec/ but does not ship the Mozilla
  # manifest that points Firefox at it, so build one here. Wired into
  # `programs.firefox.nativeMessagingHosts` below.
  #
  # Vault timeout / lock action is per-account state stored in the extension's
  # IndexedDB and the desktop app's encrypted data.json -- it cannot be set
  # declaratively for personal Bitwarden. Set it once via:
  #   Extension -> Settings -> Account security -> Vault timeout (15 min) +
  #   Vault timeout action (Lock).
  # Only Bitwarden Enterprise server-side org policies can enforce it.
  bitwardenFirefoxManifest = pkgs.writeTextFile {
    name = "bitwarden-firefox-native-messaging-manifest";
    destination = "/lib/mozilla/native-messaging-hosts/com.8bit.bitwarden.json";
    text = builtins.toJSON {
      name = "com.8bit.bitwarden";
      description = "Bitwarden desktop <-> browser bridge";
      path = "${pkgs.bitwarden-desktop}/libexec/desktop_proxy";
      type = "stdio";
      allowed_extensions = ["{446900e4-71c2-419f-a6a7-df9c091e268b}"];
    };
  };

  # Extensions whose userDisabled flag should be true on first profile init.
  # Sentinel-gated so subsequent toggles in about:addons stick. After the seed
  # runs once, Firefox owns extensions.json and we never touch it again.
  # IDs cross-referenced against ~/.mozilla/firefox/default/extensions.json.
  initiallyDisabledExtensionIds = [
    "{74145f27-f039-47ce-a470-a662b129930a}" # ClearURLs
    "7esoorv3@alefvanoon.anonaddy.me" # LibRedirect
    "extension@tabliss.io" # Tabliss
    "treestyletab@piro.sakura.ne.jp" # Tree Style Tab
    "uMatrix@raymondhill.net" # uMatrix
    "{2d4c0962-e9ff-4cad-8039-9a8b80d9b8b6}" # YouTube Redux
    "{36d78ab3-8f38-444a-baee-cb4a0cadbf98}" # YouTube Playlist Duration Calculator
  ];

  # Extensions forced OFF on every Firefox start (unlike the one-shot seed
  # above, re-enabling one in about:addons only lasts until the next restart).
  # Enforced by `enforceDisabledScript`, an fx-autoconfig background module,
  # not by the activation script: Firefox rewrites extensions.json on exit, so
  # patching it during a switch is lost whenever Firefox is open.
  enforcedDisabledExtensionIds = [
    "{6e93c3e7-69c3-4ac6-a88d-873148baccdd}" # insta-viewer
    "{9063c2e9-e07c-4c2c-9646-cfe7ca8d0498}" # Old Reddit Redirect
    "{762f9885-5a13-4abd-9c77-433dcd38b8fd}" # Return YouTube Dislike
  ];

  # `.sys.mjs` files in the fx-autoconfig scripts dir (natsumi/scripts, per the
  # chrome.manifest below) load once per app start as background modules.
  enforceDisabledScript = pkgs.writeText "enforce-disabled-addons.sys.mjs" ''
    // ==UserScript==
    // @name           Enforce disabled add-ons (nix)
    // @description    Disables add-ons listed in firefox/default.nix on every start
    // ==/UserScript==
    import { AddonManager } from "resource://gre/modules/AddonManager.sys.mjs";

    const IDS = ${builtins.toJSON enforcedDisabledExtensionIds};

    (async () => {
      try {
        await AddonManager.readyPromise;
        const addons = await AddonManager.getAddonsByIDs(IDS);
        for (const addon of addons) {
          if (addon && !addon.userDisabled) {
            await addon.disable();
          }
        }
      } catch (e) {
        console.error("enforce-disabled-addons:", e);
      }
    })();
  '';

  # nightTab (new-tab page) state, declarative. nightTab keeps everything in
  # its moz-extension:// localStorage under the key "nightTab", in the same
  # JSON shape as its own Export/Import backup file — so `nighttab.json` can
  # be refreshed with nightTab's Settings -> Data -> Export.
  # `nightTabSeedScript` (fx-autoconfig background module) writes it on Firefox
  # start, but only when the file's hash differs from the last applied one
  # (pref `nix.nighttab.appliedHash`): UI tweaks survive restarts until
  # nighttab.json changes, then the file wins.
  nightTabId = "{47bf427e-c83d-457d-9b3d-3db4118574bd}";
  nightTabJson = builtins.toJSON (builtins.fromJSON (builtins.readFile ./nighttab.json));
  nightTabSeedScript = pkgs.writeText "nighttab-seed.sys.mjs" ''
    // ==UserScript==
    // @name           nightTab declarative seed (nix)
    // @description    Writes nighttab.json into nightTab's localStorage when it changed
    // ==/UserScript==
    import { AddonManager } from "resource://gre/modules/AddonManager.sys.mjs";

    const ID = ${builtins.toJSON nightTabId};
    const DATA = ${builtins.toJSON nightTabJson};
    const HASH = ${builtins.toJSON (builtins.hashString "sha256" nightTabJson)};
    const PREF = "nix.nighttab.appliedHash";

    (async () => {
      try {
        if (Services.prefs.getStringPref(PREF, "") === HASH) return;
        await AddonManager.readyPromise;
        if (!(await AddonManager.getAddonByID(ID))) return;
        const uuids = JSON.parse(Services.prefs.getStringPref("extensions.webextensions.uuids", "{}"));
        const uuid = uuids[ID];
        if (!uuid) return;
        const principal = Services.scriptSecurityManager.createContentPrincipal(
          Services.io.newURI(`moz-extension://''${uuid}/`), {});
        const storage = Services.domStorageManager.createStorage(null, principal, principal, "");
        storage.setItem("nightTab", DATA);
        storage.setItem("nightTabStyle", JSON.parse(DATA).state.theme.style);
        Services.prefs.setStringPref(PREF, HASH);
        console.log("nighttab-seed: applied nighttab.json");
      } catch (e) {
        console.error("nighttab-seed:", e);
      }
    })();
  '';

  # Video Speed Controller: sites where the controller must NOT attach.
  # Each entry is a plain substring matched against location.href. Don't use
  # `/regex/` entries: VSC 0.6.3.3 hands them to `new RegExp()` with the
  # slashes still attached, so they never match.
  # Prime Video renders a black picture (audio keeps playing) when VSC hooks
  # its DRM <video>, so both Prime front-ends are listed (`www.amazon.` covers
  # every storefront: .com, .in, .co.uk, ...).
  # The extension's own defaults (instagram, twitter, vine, imgur, teams)
  # stay in storage and still apply; this list is added on top.
  videoSpeedBlacklist = [
    # DRM streaming: VSC hooking the encrypted <video> gives black video,
    # stalls or player errors after seeking.
    "primevideo.com"
    "www.amazon."
    "netflix.com"
    "disneyplus.com"
    "hotstar.com" # also matches jiohotstar.com
    "hulu.com"
    "play.max.com"
    "peacocktv.com"
    "paramountplus.com"
    "tv.apple.com"
    "sonyliv.com"
    "zee5.com"
    # Live streams: speeding up a live feed desyncs it from the live edge.
    "twitch.tv"
    "kick.com"
    # Video calls: the overlay lands on participant tiles and the hotkeys
    # (S/D/R/G/V) fire while typing in chat.
    "meet.google.com"
    "zoom.us"
    "discord.com"
    "web.whatsapp.com"
    "app.slack.com"
    # Short-form feeds, same reasoning as the built-in twitter entry.
    "x.com"
    "tiktok.com"
  ];

  # VSC only reads chrome.storage.sync (no storage.managed / policy hook), so
  # the list is baked into the extension: the pinned AMO XPI is unpacked and
  # inject.js appends `videoSpeedBlacklist` to whatever blacklist is stored,
  # so UI edits in the options page still work on top of it. META-INF is
  # dropped (the AMO signature would no longer match) — loads because
  # `xpinstall.signatures.required = false` (Nightly). Installed via a file://
  # install_url below. Storage (speeds, keybindings) survives the swap.
  #
  # Firefox's policy installer CANCELS an install whose manifest version equals
  # the installed one ("versions are the same"), so the patched build must carry
  # a strictly higher version than whatever is in the profile — otherwise the
  # stock AMO 0.6.3.3 stays and the blacklist never applies. The manifest is
  # rewritten to "0.6.3.<vscPatchRev>": BUMP vscPatchRev whenever
  # `videoSpeedBlacklist` changes, or the new list won't be picked up.
  vscPatchRev = 30;
  videoSpeedXpi = pkgs.stdenvNoCC.mkDerivation {
    pname = "videospeed-patched";
    version = "0.6.3.${toString vscPatchRev}";
    src = pkgs.fetchurl {
      url = "https://addons.mozilla.org/firefox/downloads/file/3756025/videospeed-0.6.3.3.xpi";
      hash = "sha256-3qIl81IN2Stas+8wUV83+9EnqhkcfrP6JUfS3q5SECo=";
    };
    nativeBuildInputs = [pkgs.unzip pkgs.zip pkgs.jq];
    unpackPhase = "unzip -q $src -d ext";
    buildPhase = ''
      rm -rf ext/META-INF
      jq --arg v "0.6.3.${toString vscPatchRev}" '.version = $v' ext/manifest.json > manifest.tmp
      mv manifest.tmp ext/manifest.json
      substituteInPlace ext/inject.js --replace-fail \
        'tc.settings.blacklist = String(storage.blacklist);' \
        'tc.settings.blacklist = String(storage.blacklist) + "\n" + ${builtins.toJSON (lib.concatStringsSep "\n" videoSpeedBlacklist)};'
    '';
    installPhase = ''
      cd ext && zip -qrX $out .
    '';
  };

  mergedChrome = pkgs.runCommand "merged-firefox-chrome" {} ''
    mkdir -p $out

    # Copy fx-autoconfig files
    cp -r ${fschromeconfig}/profile/chrome/* $out/

    # Copy your custom firefoxCSS files (overwrites conflicts)
    cp -r ${firefoxCSS}/* $out/

    # Make files writable
    chmod -R u+w $out

    cp ${enforceDisabledScript} $out/natsumi/scripts/enforce-disabled-addons.sys.mjs
    cp ${nightTabSeedScript} $out/natsumi/scripts/nighttab-seed.sys.mjs

    # Replace the manifest file
    cat > $out/utils/chrome.manifest << 'EOF'
    content userchromejs ./
    content userscripts ../natsumi/scripts/
    skin userstyles classic/1.0 ../CSS/
    content userchrome ../resources/
    content natsumi ../natsumi/
    content natsumi-icons ../natsumi/icons/
    EOF
  '';
in {
  imports = [
    inputs.arkenfox.hmModules.default
  ];

  # home.sessionVariables.DEFAULT_BROWSER = "${Firefox-custom}/bin/firefox";

  home.packages = [pkgs.bitwarden-desktop];

  home.file.".mozilla/firefox/default/chrome" = {
    source = mergedChrome;
    recursive = true;
  };

  home.file.".mozilla/firefox/default/stylus-styles.json".source = ./stylus-styles.json;
  # Same data as the seed script, reachable from nightTab's Import file picker.
  home.file.".mozilla/firefox/default/nighttab-backup.json".source = ./nighttab.json;

  # One-shot seed of `userDisabled = true` for the extensions in
  # `initiallyDisabledExtensionIds`. Gated by a sentinel under the profile
  # so it only fires the very first time the profile exists; user toggles in
  # `about:addons` thereafter are never clobbered. No-op (with a warning) if
  # Firefox is currently running, because Firefox rewrites extensions.json on
  # exit and would undo the patch.
  # NOTE: HM inline activation entries are concatenated into the top-level
  # activate script under `set -eu`. A bare `exit 0` from here aborts the
  # WHOLE activation, skipping every later entry (linkGeneration, the unit
  # symlink step, etc). Use guard branches that fall through to the next
  # `_iNote` block instead of early-exiting.
  home.activation.firefoxSeedDisabledExtensions = lib.hm.dag.entryAfter ["writeBoundary"] ''
    PROFILE="$HOME/.mozilla/firefox/default"
    SENTINEL="$PROFILE/.hm-extensions-disabled-seeded"
    EXTJSON="$PROFILE/extensions.json"

    if [ -e "$SENTINEL" ]; then
      :
    elif [ ! -f "$EXTJSON" ]; then
      : # Profile not initialized yet — re-run on next switch after first Firefox launch.
    elif ${pkgs.procps}/bin/pgrep -x firefox >/dev/null 2>&1 \
         || ${pkgs.procps}/bin/pgrep -x firefox-bin >/dev/null 2>&1; then
      echo "firefoxSeedDisabledExtensions: Firefox is running, skipping (will retry next switch)" >&2
    else
      IDS=${lib.escapeShellArg (builtins.toJSON initiallyDisabledExtensionIds)}
      TMP="$(${pkgs.coreutils}/bin/mktemp "$PROFILE/.extensions.json.XXXXXX")"
      if ${pkgs.jq}/bin/jq --argjson ids "$IDS" '
        .addons |= map(
          if (.id as $id | $ids | index($id)) then
            .userDisabled = true | .active = false
          else . end
        )
      ' "$EXTJSON" > "$TMP"; then
        ${pkgs.coreutils}/bin/mv "$TMP" "$EXTJSON"
        ${pkgs.coreutils}/bin/touch "$SENTINEL"
        echo "firefoxSeedDisabledExtensions: seeded userDisabled flags, sentinel written" >&2
      else
        ${pkgs.coreutils}/bin/rm -f "$TMP"
        echo "firefoxSeedDisabledExtensions: jq failed, leaving extensions.json untouched" >&2
      fi
    fi
  '';

  programs.firefox = {
    enable = true;
    nativeMessagingHosts = [bitwardenFirefoxManifest];
    configPath = ".mozilla/firefox";
    arkenfox = {
      enable = true;
    };
    package = inputs.firefox.packages.${pkgs.stdenv.hostPlatform.system}.firefox-nightly-bin.override {
      extraPrefsFiles = [
        (builtins.fetchurl {
          url = "https://raw.githubusercontent.com/MrOtherGuy/fx-autoconfig/master/program/config.js";
          sha256 = "1mx679fbc4d9x4bnqajqx5a95y1lfasvf90pbqkh9sm3ch945p40";
        })
      ];
    };
    policies = let
      Lists = [
        "https://big.oisd.nl/"
        "http://sbc.io/hosts/hosts"
        "https://github.com/DandelionSprout/adfilt/raw/master/LegitimateURLShortener.txt"
        "https://gist.githubusercontent.com/Icey-Glitch/d7e365b793bfae21759b750e316d3744/raw/63a1661f3c7e0aac85a8fbb9499fa305d4507e91/ytbetter.txt"
        "https://raw.githubusercontent.com/gijsdev/ublock-hide-yt-shorts/master/list.txt"
      ];
    in {
      "3rdparty".Extensions = {
        # https://github.com/gorhill/uBlock/blob/master/platform/common/managed_storage.json
        "uBlock0@raymondhill.net".adminSettings = {
          userSettings = {
            uiTheme = "dark";
            uiAccentCustom = true;
            cloudStorageEnabled = lib.mkForce false; # Security liability?
            importedLists = Lists;
            externalLists = lib.concatStringsSep "\n" Lists;
          };
          selectedFilterLists =
            Lists
            ++ [
              "CZE-0"
              "adguard-generic"
              "adguard-annoyance"
              "adguard-social"
              "adguard-spyware-url"
              "easylist"
              "easyprivacy"
              "plowe-0"
              "ublock-abuse"
              "ublock-badware"
              "ublock-filters"
              "ublock-privacy"
              "ublock-quick-fixes"
              "ublock-unbreak"
              "urlhaus-1"
            ];
        };
      };
      Preferences = {};
      # Read-only "Managed Bookmarks" toolbar folder. This is a Firefox
      # enterprise policy that lives in a separate store from places.sqlite
      # and does NOT touch user-managed bookmarks.
      ManagedBookmarks = [
        {toplevel_name = "Managed";}
        {
          name = "Self-hosted";
          children = [
            {
              name = "Dashboard";
              url = "http://localhost:8880";
            }
            {
              name = "Excalidraw";
              url = "http://localhost:8899";
            }
            {
              name = "Mermaid Live";
              url = "http://localhost:8898";
            }
            {
              name = "Portainer";
              url = "https://localhost:9443";
            }
            {
              name = "SearXNG";
              url = "http://localhost:8888";
            }
            {
              name = "LiteLLM";
              url = "http://localhost:4000";
            }
            {
              name = "MCP Hub";
              url = "http://localhost:31415";
            }
            {
              name = "Karakeep";
              url = "http://localhost:9090";
            }
          ];
        }
        {
          name = "Userscripts";
          children = [
            {
              name = "Bypass Paywalls Clean";
              url = "https://greasyfork.org/scripts/438684/code/Bypass%20Paywalls%20Clean.user.js";
            }
            {
              name = "AdsBypasser";
              url = "https://greasyfork.org/scripts/9254/code/AdsBypasser.user.js";
            }
            {
              name = "Old Reddit Always";
              url = "https://greasyfork.org/scripts/407165/code/Old%20Reddit%20Always.user.js";
            }
            {
              name = "Reddit Expando";
              url = "https://greasyfork.org/scripts/19849/code/Reddit%20Expando.user.js";
            }
            {
              name = "GitHub Code Folding";
              url = "https://greasyfork.org/scripts/389615/code/Github%20Code%20Folding.user.js";
            }
            {
              name = "Hide Google AI Overviews";
              url = "https://greasyfork.org/scripts/494261/code/Hide%20Google%20AI%20Overviews.user.js";
            }
            {
              name = "DuckDuckGo No AI";
              url = "https://greasyfork.org/scripts/486324/code/DuckDuckGo%20No%20AI.user.js";
            }
            {
              name = "Control Panel for Twitter";
              url = "https://greasyfork.org/scripts/450093/code/Control%20Panel%20for%20Twitter.user.js";
            }
            {
              name = "Twitter Media Downloader";
              url = "https://greasyfork.org/scripts/36434/code/Twitter%20Media%20Downloader.user.js";
            }
            {
              name = "Direct Download from Google Images";
              url = "https://greasyfork.org/scripts/14108/code/Direct%20Download%20from%20Google%20Image%20Search.user.js";
            }
            {
              name = "Anti-Adblock Killer";
              url = "https://greasyfork.org/scripts/735/code/Anti-Adblock%20Killer.user.js";
            }
          ];
        }
      ];
      ExtensionSettings =
        with builtins;
        let
          extension = shortId: uuid: {
            name = uuid;
            value = {
              install_url = "https://addons.mozilla.org/en-US/firefox/downloads/latest/${shortId}/latest.xpi";
              installation_mode = "normal_installed";
            };
          };
          # Direct XPI URL (used when AMO `/latest/` redirect is unreliable, e.g. version-pinned themes / addons).
          extensionUrl = url: uuid: {
            name = uuid;
            value = {
              install_url = url;
              installation_mode = "normal_installed";
            };
          };
        in
          listToAttrs [
            (extension "tree-style-tab" "treestyletab@piro.sakura.ne.jp")
            (extension "ublock-origin" "uBlock0@raymondhill.net")
            (extension "bitwarden-password-manager" "{446900e4-71c2-419f-a6a7-df9c091e268b}")
            (extension "tabliss" "extension@tabliss.io")
            (extension "umatrix" "uMatrix@raymondhill.net")
            (extension "libredirect" "7esoorv3@alefvanoon.anonaddy.me")
            (extension "clearurls" "{74145f27-f039-47ce-a470-a662b129930a}")
            # Pywalfox: dynamic theming from wallpaper via DMS/matugen.
            # Requires `pywalfox install` once after first run to register the
            # native-messaging host. The native app is provided by
            # pkgs.pywalfox-native (declared in theming/matugen.nix).
            (extension "pywalfox" "pywalfox@frewacom.org")
            # Addons not in NUR — installed from AMO via policy.
            (extension "audio-selector" "audioSelector@ctoinside.you")
            (extension "colorpicker" "jid1-kCS67LPIOiGf2Q@jetpack")
            (extension "song-id" "song-id@losnappas")
            # Patched local build with a declarative blacklist — see videoSpeedXpi.
            (extensionUrl "file://${videoSpeedXpi}" "{7be2ba16-0f1e-4d93-9ebc-5164397477a9}")
            (extension "full_screen" "fullscreen@stefanvd.net")
            (extension "font-finder" "{a658a273-612e-489e-b4f1-5344e672f4f5}")
            (extension "youtube-playlist-duration-calc" "{36d78ab3-8f38-444a-baee-cb4a0cadbf98}")
            # insta-viewer has no stable `/latest/` slug — pin to the version XPI.
            (extensionUrl
              "https://addons.mozilla.org/firefox/downloads/file/3988716/insta_viewer-1.0.xpi"
              "{6e93c3e7-69c3-4ac6-a88d-873148baccdd}")
          ]
          # Blocked: Firefox uninstalls these on start and refuses reinstall.
          // listToAttrs (map (uuid: {
              name = uuid;
              value.installation_mode = "blocked";
            }) [
              "j@jplattel.nl" # third-party "Obsidian Clipper" (official clipper@obsidian.md stays)
              "{e4a8a97b-f2ed-450b-b12d-ee082ba24781}" # Greasemonkey (Violentmonkey stays)
            ]);
      # To add additional extensions, find it on addons.mozilla.org, find
      # the short ID in the url (like https://addons.mozilla.org/en-US/firefox/addon/!SHORT_ID!/)
      # Then, download the XPI by filling it in to the install_url template, unzip it,
      # run `jq .browser_specific_settings.gecko.id manifest.json` or
      # `jq .applications.gecko.id manifest.json` to get the UUID
    };

    profiles = {
      default = {
        name = "default";
        isDefault = true;
        extensions.packages = with pkgs.nur.repos.rycee.firefox-addons; [
          ublock-origin
          sponsorblock
          clearurls
          old-reddit-redirect
          youtube-redux
          return-youtube-dislikes
          reddit-enhancement-suite
          darkreader
          fastforwardteam
          violentmonkey
          web-clipper-obsidian
          multi-account-containers
          temporary-containers
          canvasblocker
          consent-o-matic
          libredirect
          header-editor
          user-agent-string-switcher
          hoppscotch
          refined-github
          single-file
          stylus
          dearrow
          firefox-color
          foxyproxy-standard
          # greasemonkey: dropped — Violentmonkey is the userscript manager;
          # both active runs a script twice. Blocked in ExtensionSettings.
          keepa
          nighttab
          onetab
          react-devtools
          userchrome-toggle
          download-with-jdownloader
          shortkeys
          karakeep # pairs with the karakeep container (http://localhost:9090); API key set in the extension UI
        ];

        search = {
          force = true;
          default = "google";
          order = ["google" "Searx"];
          engines = {
            "Nix Packages" = {
              urls = [
                {
                  template = "https://search.nixos.org/packages";
                  params = [
                    {
                      name = "type";
                      value = "packages";
                    }
                    {
                      name = "query";
                      value = "{searchTerms}";
                    }
                  ];
                }
              ];
              icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
              definedAliases = ["@np"];
            };
            "NixOS Wiki" = {
              urls = [
                {
                  # nixos.wiki is the old unofficial wiki (403s); wiki.nixos.org is official.
                  template = "https://wiki.nixos.org/w/index.php?search={searchTerms}";
                }
              ];
              icon = "https://wiki.nixos.org/favicon.ico";
              definedAliases = ["@nw"];
            };
            "Searx" = {
              urls = [
                {
                  template = "https://searx.aicampground.com/search?q={searchTerms}";
                }
              ];
              icon = "https://searx.aicampground.com/favicon.ico";
              definedAliases = ["@searx"];
            };
            "bing".metaData.hidden = true;
            "google".metaData.alias = "@g"; # builtin engines only support specifying one additional alias
          };
        };

        arkenfox = {
          enable = true;
          "0000".enable = true;
          "0100" = {
            enable = true;
            "0102"."browser.startup.page".value = 3; # 3 = restore previous session
            "0104"."browser.newtabpage.enabled".value = true;
          };
          "0300" = {
            enable = true;
          };
          "2400" = {
            enable = true;
          };
          # Sections are off unless `enable = true`, and every subsection in an
          # enabled section defaults ON. To get 2603 alone, enable the section
          # and switch every other subsection off.
          "2600" =
            {
              enable = true;
              "2603".enable = true; # temp files opened with external apps -> tmp dir, deleted on exit
            }
            // lib.genAttrs [
              "2606"
              "2608"
              "2615"
              "2616"
              "2619"
              "2620"
              "2624"
              "2630"
              "2635"
              "2640"
              "2651"
              "2652"
              "2653"
              "2654"
              "2660"
              "2661"
              "2662"
            ] (_: {enable = false;});
          "2800" = {
            "2815".enable = false;
          };
          "4000" = {
            enable = true;
            "4002".enable = true;
            # Per-pref enable is needed too: 4002 ships disabled in arkenfox, and
            # setting `.value` alone does not emit it. Applies wherever FPP is
            # active (private windows; normal windows only under ETP Strict).
            "4002"."privacy.fingerprintingProtection.overrides" = {
              enable = true;
              value = "+AllTargets,-CSSPrefersColorScheme";
            };
          };
          "4500" = {
            enable = false;
            "4501".enable = true;
            "4504".enable = false; # letter box
            "4510"."browser.display.use_system_colors".value = true; # sys color
            "4520".enable = false; # webgl
          };
        };

        extraConfig = ''
          user_pref("userChromeJS.persistent_domcontent_callback", true);

          //// homepage — self-hosted dashboard container (modules/containers/glance.nix).
          //// browser.startup.page = 3 (arkenfox 0102) restores the last session on
          //// launch instead, so this only shows for new windows / the Home button.
          user_pref("browser.startup.homepage", "http://localhost:8880");

          //// session restore: always restore silently, never show about:sessionrestore.
          //// -1 disables the "Restore Session" page that otherwise appears after an
          //// unclean exit (reboot/crash) when crashes > max or the session is >6h old.
          user_pref("browser.sessionstore.resume_from_crash", true);
          user_pref("browser.sessionstore.max_resumed_crashes", -1);

          ////// ⚠️ REQUIRED PREFS

          // only required if you're using any of my scripts that use eval().
          user_pref("security.allow_unsafe_dangerous_privileged_evil_eval", true);
          //// disable telemetry since we're modding firefox
          user_pref("toolkit.telemetry.enabled", false);
          user_pref("browser.discovery.enabled", false);
          user_pref("app.shield.optoutstudies.enabled", false);
          user_pref("datareporting.healthreport.documentServerURI", "http://%(server)s/healthreport/");
          user_pref("datareporting.healthreport.uploadEnabled", false);
          user_pref("datareporting.policy.dataSubmissionPolicyBypassNotification", true);
          user_pref("browser.crashReports.unsubmittedCheck.autoSubmit2", false);
          //// make the theme work properly
          user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
          user_pref("userChromeJS.enabled", true);  // Add this if missing
          //// eliminate the blank white window during startup
          user_pref("browser.startup.blankWindow", false);
          user_pref("browser.startup.preXulSkeletonUI", false);
          ////
          // required for icons with data URLs
          user_pref("svg.context-properties.content.enabled", true);
          // required for acrylic gaussian blur
          user_pref("layout.css.backdrop-filter.enabled", true);
          // enable browser dark mode
          user_pref("ui.systemUsesDarkTheme", 1);
          // enable content dark mode
          user_pref("layout.css.prefers-color-scheme.content-override", 0);
          // make sure the tab bar is in the titlebar on Linux
          user_pref("browser.tabs.inTitlebar", 1);
          ////
          // avoid custom menulist/select styling
          user_pref("dom.forms.select.customstyling", false);
          // disable urlbar result group labels since we don't use them
          user_pref("browser.urlbar.groupLabels.enabled", false);
          // allow urlbar result menu buttons without slowing down tabbing through results
          user_pref("browser.urlbar.resultMenu.keyboardAccessible", false);
          // Background for selected <option> elements and others
          user_pref("ui.selecteditem", "#2F3456");
          // Text color for selected <option> elements and others
          user_pref("ui.selecteditemtext", "#FFFFFFCC");
          //// Tooltip colors (only relevant if userChrome.ag.css somehow fails to apply,
          //// but doesn't hurt)
          user_pref("ui.infotext", "#FFFFFF");
          user_pref("ui.infobackground", "#121426"); // hsl(233, 36%, 11%)
          ////

          // ⚠️ REQUIRED on macOS
          user_pref("widget.macos.native-context-menus", false);

          ////// ✨ RECOMMENDED PREFS

          //// allow installing the unsigned search extensions. the localized search
          //// extensions currently can't be signed because of
          //// https://github.com/mozilla/addons-linter/issues/3911 so to use them, we
          //// must disable the signature requirement and go to about:addons > gear icon >
          //// install addon from file > find the .zip file
          user_pref("xpinstall.signatures.required", false);
          user_pref("extensions.autoDisableScopes", 0);
          //// functionality oriented prefs
          user_pref("browser.shell.checkDefaultBrowser", false);
          user_pref("browser.startup.homepage_override.mstone", "ignore");
          user_pref("accessibility.mouse_focuses_formcontrol", 0);
          user_pref("browser.tabs.tabMinWidth", 90);
          user_pref("browser.urlbar.accessibility.tabToSearch.announceResults", false);
          // disable large urlbar suggestions for now. they are styled so this is not
          // required, but I don't find them useful since they only seem to appear when
          // the urlbar is empty and search engine is set to google.
          user_pref("browser.urlbar.richSuggestions.featureGate", false);
          // but enable the rich one-line suggestions that appear when typing long search
          // terms and guess an end to the sentence
          user_pref("browser.urlbar.richSuggestions.tail", false);
          user_pref("browser.urlbar.suggest.quicksuggest.nonsponsored", false);
          user_pref("browser.urlbar.suggest.quicksuggest.sponsored", false);
          user_pref("browser.urlbar.trimURLs", false);
          // hide fullscreen enter/exit warning
          user_pref("full-screen-api.transition-duration.enter", "0 0");
          user_pref("full-screen-api.transition-duration.leave", "0 0");
          user_pref("full-screen-api.warning.delay", -1);
          user_pref("full-screen-api.warning.timeout", 0);
          // when using the keyboard to navigate menus, skip past disabled items
          user_pref("ui.skipNavigatingDisabledMenuItem", 1);
          user_pref("ui.prefersReducedMotion", 0);
          // reduce the delay before showing submenus (e.g. View > Toolbars)
          user_pref("ui.submenuDelay", 100);
          // should pressing the Alt key alone focus the menu bar?
          user_pref("ui.key.menuAccessKeyFocuses", false);
          // reduce update frequency
          user_pref("app.update.suppressPrompts", true);
          ////

          //// style oriented prefs
          // use GTK style for in-content scrollbars
          user_pref("widget.non-native-theme.scrollbar.style", 2);
          //// set the scrollbar style and width
          user_pref("widget.non-native-theme.win.scrollbar.use-system-size", false);
          user_pref("widget.non-native-theme.scrollbar.size.override", 11);
          user_pref("widget.non-native-theme.gtk.scrollbar.thumb-size", "0.818");
          //// base color scheme prefs
          user_pref("browser.theme.content-theme", 0);
          user_pref("browser.theme.toolbar-theme", 0);
          // set the default background color for color-scheme: dark. see it for example
          // on about:blank
          user_pref("browser.display.background_color.dark", "#19191b");
          //// selection/highlight colors
          user_pref("ui.highlight", "hsla(245, 100%, 70%, 0.55)");
          user_pref("ui.highlighttext", "#ffffff");
          // window inactive selection/highlight colors
          user_pref("ui.textSelectDisabledBackground", "hsla(243, 35%, 65%, 0.45)");
          //// findbar highlight and selection colors, match --global-selection-bgcolor
          user_pref("ui.textHighlightBackground", "hsla(245, 100%, 70%, 0.55)");
          user_pref("ui.textHighlightForeground", "#FFFFFF");
          user_pref("ui.textSelectAttentionBackground", "hsla(335, 100%, 60%, 0.65)");
          user_pref("ui.textSelectAttentionForeground", "#FFFFFF");
          //// spell check style
          user_pref("ui.SpellCheckerUnderline", "#E2467A");
          user_pref("ui.SpellCheckerUnderlineStyle", 1);
          //// IME style (for example when typing pinyin or hangul)
          user_pref("ui.IMERawInputBackground", "#000000");
          user_pref("ui.IMESelectedRawTextBackground", "hsla(245, 100%, 70%, 0.55)");
          ////
          // about:reader dark mode
          user_pref("reader.color_scheme", "dark");

          //// font settings
          user_pref("layout.css.font-visibility.private", 3);
          user_pref("layout.css.font-visibility.resistFingerprinting", 3);
          ////


          // natsumi browser
          user_pref("natsumi.theme.disable-translucency", true);
          // Natsumi is pinned via fetchGit above; its in-browser updater
          // compares feed releasedAt vs a stale prefs.js last-update timestamp
          // (not the version) and nags even when up to date. It also can't
          // write into the nix-store chrome dir. Bump the rev instead.
          user_pref("natsumi.updater.disabled", true);

          user_pref("general.config.obscure_value", 0);
          user_pref("general.config.filename", "config.js");
          // Sandbox needs to be disabled in release and Beta versions
          user_pref("general.config.sandbox_enabled", false);
          user_pref("accessibility.force_disabled",1);
          user_pref("natsumi.theme.type", "default");
          user_pref("natsumi.urlbar.do-not-float", true);
          user_pref("natsumi.urlbar.always-expanded", true);
          user_pref("sidebar.verticalTabs", true);
          user_pref("sidebar.verticalTabs.dragToPinPromo.dismissed", true);
          user_pref("browser.link.open_newwindow", 3);
          user_pref("browser.ctrlTab.sortByRecentlyUsed", true);
          user_pref("browser.tabs.insertAfterCurrent", true);
          user_pref("browser.tabs.insertAfterCurrentExceptPinned", true);
          user_pref("browser.tabs.closeWindowWithLastTab", false);
          user_pref("media.videocontrols.picture-in-picture.video-toggle.always-show", true);
          user_pref("media.videocontrols.picture-in-picture.video-toggle.enabled", true);
          user_pref("media.videocontrols.picture-in-picture.video-toggle.has-used", true);
          user_pref("media.videocontrols.picture-in-picture.enable-when-switching-tabs.enabled", false);
        '';
      };
    };
  };
}
