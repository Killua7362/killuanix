# Firefox Module

Home Manager configuration for Firefox, using Firefox Nightly with the Arkenfox user.js hardening profile and the Natsumi Browser custom CSS theme.

## Custom Chrome

The module builds a merged `chrome/` directory from two sources:

- **natsumi-browser** -- custom CSS theme providing a translucent, colorful UI
- **fx-autoconfig** (MrOtherGuy) -- enables userChrome.js script loading via a patched `config.js` injected through `extraPrefsFiles`

A custom `chrome.manifest` wires natsumi's scripts, CSS, and icons into the fx-autoconfig loader.

## Extensions

Extensions are installed through two mechanisms. Enable/disable state is seeded once on first profile init via the `firefoxSeedDisabledExtensions` activation script (see below) — after that user toggles in `about:addons` persist, **except** for the add-ons in `enforcedDisabledExtensionIds`, which are forced off on every start (see *Enforced-disabled extensions*). `extensions.autoDisableScopes = 0` in `extraConfig` so newly-installed addons come up enabled by default.

- **`policies.ExtensionSettings`** -- installed via Mozilla enterprise policy (`installation_mode = "normal_installed"`, user can disable/uninstall). Two helpers:
  - `extension shortId uuid` — builds the AMO `/latest/<shortId>/latest.xpi` URL.
  - `extensionUrl url uuid` — pins to a specific XPI URL when `/latest/` is unreliable (themes, single-version uploads).
  - Currently: Tree Style Tab, uBlock Origin, Bitwarden, Tabliss, uMatrix, LibreRedirect, ClearURLs, Pywalfox, Audio Selector, ColorPick Eyedropper, Song ID, Video Speed Controller (patched local build, see below), Full Screen, Font Finder, YouTube Playlist Duration Calculator, insta-viewer (version-pinned).
- **`extensions.packages`** (NUR) -- installed into the default profile from `pkgs.nur.repos.rycee.firefox-addons`:
  - Privacy/QoL: uBlock Origin, SponsorBlock, ClearURLs, Old Reddit Redirect, YouTube Redux, Return YouTube Dislikes, Reddit Enhancement Suite, Dark Reader, FastForward, Violentmonkey, Web Clipper Obsidian, DeArrow.
  - Power-user: Multi-Account Containers, Temporary Containers, CanvasBlocker, Consent-O-Matic, LibRedirect, Header Editor, User-Agent String Switcher, Hoppscotch, Refined GitHub, SingleFile, Stylus.
  - Added from live-profile inventory: Firefox Color, FoxyProxy, Keepa, nightTab, OneTab, React Developer Tools, Userchrome Toggle, Download with JDownloader, Shortkeys.
  - Karakeep (`addon@karakeep.app`, paired with the karakeep container at http://localhost:9090). Configure the server URL + API key once in the extension UI (Karakeep → Settings → API Keys).
  - Themes (Browser Zen Dark, Dark Space, GF-S Tamayori, Kazuha, Matte Black (Red), Zen Theme, Zhongli, Black) are installed manually and all disabled — left out because AMO `/latest/` redirects are flaky for themes; pin a specific XPI via `extensionUrl` if you want one declarative.
- **Blocked** (`installation_mode = "blocked"` in `ExtensionSettings`) -- Firefox uninstalls these on start and refuses reinstalls: the third-party "Obsidian Clipper" (`j@jplattel.nl`; the official Obsidian Web Clipper `clipper@obsidian.md` stays) and Greasemonkey (Violentmonkey is the userscript manager — both active would run a script twice).

### Video Speed Controller blacklist

VSC only reads `chrome.storage.sync` (no managed-storage/policy hook), so its blacklist is made declarative by **patching the extension**. `videoSpeedXpi` fetches the pinned AMO XPI (0.6.3.3), strips `META-INF` (the signature no longer matches; loads because `xpinstall.signatures.required = false` on Nightly), and patches `inject.js` so the `videoSpeedBlacklist` list in `default.nix` is **appended** to whatever blacklist is stored. Edits in VSC's options page still apply on top of it. It is installed via `extensionUrl "file://${videoSpeedXpi}"`; storage (speeds, keybindings) survives the swap.

- **Version bump is mandatory.** Firefox's policy installer cancels an install whose manifest version equals the installed one ("versions are the same"), so a patched build reusing the AMO version `0.6.3.3` never replaces the stock copy and the blacklist silently does nothing. The build rewrites the manifest version to `0.6.3.<vscPatchRev>` (currently `30`). **Bump `vscPatchRev` whenever `videoSpeedBlacklist` changes.**

- Entries are plain substrings of `location.href`. Don't use `/regex/` entries: this VSC version passes them to `new RegExp()` with the slashes still on, so they never match.
- Why it exists: VSC hooking Prime Video's DRM `<video>` gives a black picture while audio plays. The list covers DRM streamers (Prime, Netflix, Disney+/Hotstar, Max, ...), live streams (Twitch, Kick), video-call apps (Meet, Zoom, Discord, WhatsApp, Slack) and short-form feeds (x.com, TikTok).
- Bumping VSC means updating the pinned URL and hash. `--replace-fail` breaks the build if upstream changed the patched line.

## Enforced-disabled extensions

`enforcedDisabledExtensionIds` (insta-viewer, Old Reddit Redirect, Return YouTube Dislike) are installed but forced **off on every Firefox start** — re-enabling one in about:addons only lasts until the next restart. Mechanism: `enforceDisabledScript` is copied into the merged chrome as `natsumi/scripts/enforce-disabled-addons.sys.mjs`; fx-autoconfig loads every `.sys.mjs` in that scripts dir as a background module once per app start, and the module waits for `AddonManager.readyPromise` and calls `addon.disable()` on any listed add-on that is enabled. Not done in the activation script because Firefox rewrites `extensions.json` on exit, so a patch made while Firefox is open during a switch is lost. To stop enforcing one, remove its ID from the list (it then stays in whatever state it was last in).

## nightTab (new-tab page)

nightTab (NUR) replaces the new-tab page. All of its settings and bookmark groups live in its `moz-extension://<uuid>` **localStorage** under the key `nightTab` (plus `nightTabStyle`), in the same JSON shape as nightTab's own Export/Import backup. That JSON is versioned as `nighttab.json` (captured from the live profile 2026-12-20).

- `nightTabSeedScript` → `natsumi/scripts/nighttab-seed.sys.mjs` (fx-autoconfig background module, runs once per Firefox start). It compares the sha256 of `nighttab.json` with the pref `nix.nighttab.appliedHash`; if they differ it resolves nightTab's internal UUID from `extensions.webextensions.uuids`, writes the JSON into its localStorage via `Services.domStorageManager.createStorage(null, principal, …)`, and records the hash. So UI tweaks survive restarts **until `nighttab.json` changes** — then the file wins. To force a re-apply, reset `nix.nighttab.appliedHash` in about:config and restart.
- Changes apply at Firefox start; a new-tab page already open shows the old state until reloaded.
- **Updating the file:** nightTab → Settings → Data → Export, overwrite `nighttab.json`, switch.
- The same file is linked to `~/.mozilla/firefox/default/nighttab-backup.json` for a manual Import if the seed script ever fails (check the browser console for `nighttab-seed:`).
- The captured state is essentially nightTab's first-run defaults (written ~30 s after install and never changed): bookmark groups "Cool stuff" and "Dev sites", dark style.

## One-shot `userDisabled` seed

`home.activation.firefoxSeedDisabledExtensions` patches `~/.mozilla/firefox/default/extensions.json` once to set `userDisabled = true` + `active = false` for IDs listed in the top-of-file `initiallyDisabledExtensionIds` attribute. Behavior:

- Gated by sentinel `~/.mozilla/firefox/default/.hm-extensions-disabled-seeded`. Present → no-op.
- Skips (without writing the sentinel) if `extensions.json` is missing (profile not yet initialized — re-runs on next switch after first Firefox launch).
- Skips if Firefox is running (`pgrep -x firefox` / `firefox-bin`) — Firefox would clobber the patch on exit. Re-runs on next switch.
- Uses `jq` to merge in-place via tmpfile + `mv` (atomic), so it never partially-wrecks the file.

To re-seed (e.g. you reset the profile or want a new addon added to the disabled set): delete the sentinel, ensure Firefox is closed, run `home-manager switch`. To extend the list, edit `initiallyDisabledExtensionIds` in `default.nix` *and* delete the sentinel.

This is the only place HM touches `extensions.json` — `extensions.force` stays off so manually-installed addons (e.g. Karakeep) are preserved across switches per [`feedback_firefox_bookmarks`].

## Bitwarden Desktop Integration

`pkgs.bitwarden-desktop` is added to `home.packages`, and a Mozilla native-messaging manifest is generated via `pkgs.writeTextFile` (the upstream nix package ships `libexec/desktop_proxy` but no manifest). The manifest is wired in via `programs.firefox.nativeMessagingHosts`, landing at `~/.mozilla/native-messaging-hosts/com.8bit.bitwarden.json` and pointing at the desktop_proxy binary. Allowed extension is locked to Bitwarden's UUID `{446900e4-71c2-419f-a6a7-df9c091e268b}`.

After first run: open the desktop app, log in, then **Settings → Allow browser integration** (and **Allow browser communication over WebSockets** if needed). In the Firefox extension: **Settings → Biometrics → Use browser integration**. Enables biometric/PIN unlock from the extension via the desktop app.

**Vault timeout / lock action cannot be set declaratively.** It is per-account state in the extension's IndexedDB and the desktop app's encrypted `data.json`. The Bitwarden browser-extension managed-storage schema only exposes `environment`, `enableBrowserIntegration`, `enableBrowserIntegrationFingerprint`, and `disablePersonalVaultExport` -- timeout is not in there. Only Bitwarden Enterprise org policies (server-side, paid plan) can enforce timeout. Set it once via the extension UI: **Account security → Vault timeout (15 min) + Vault timeout action (Lock)**. Aggressive auto-lock is the main mitigation for the WebExtensions process growing to 1+ GB on long sessions.

## Bookmarks

**User bookmarks are NOT managed declaratively.** The HM `profiles.<name>.bookmarks` option with `force = true` overwrites `places.sqlite` on every switch and wipes user-added bookmarks -- never use it.

Shared/declarative entries go through `policies.ManagedBookmarks` instead. This is a Firefox enterprise policy that produces a read-only **Managed Bookmarks** toolbar folder backed by a separate store from `places.sqlite`, so it does not touch user-managed bookmarks. Currently seeded with two subfolders:

- **Self-hosted** -- toolbar shortcuts to local container UIs (Dashboard, Portainer, SearXNG, LiteLLM, MCP Hub, Excalidraw, Mermaid Live)
- **Userscripts** -- direct links to `*.user.js` URLs on greasyfork.org; Violentmonkey auto-prompts to install on click. Violentmonkey stores installed scripts in IndexedDB which cannot be materialized from the Nix store, so this curated link list is the realistic declarative path. If a URL 404s after a Greasyfork slug update, strip to `/scripts/<id>` and Greasyfork will redirect; update the pin afterwards.

## Vendored userscripts

`scripts/` holds Violentmonkey-style `*.user.js` files vendored into the repo (Greasy Fork scripts, gists, etc.). Violentmonkey can't load them from the Nix store directly -- install by opening the file in Firefox (`file://...`) or pasting its contents into Violentmonkey's editor. Currently:

- `medium-paywall-bypass.user.js` -- redirects medium.com articles via freedium-mirror.cfd (originally a [gist by mathix420](https://gist.github.com/mathix420/e0604ab0e916622972372711d2829555)).

## Stylus styles

Stylus stores user styles in its WebExtension IndexedDB, which can't be materialized from the Nix store (same constraint already documented for Violentmonkey scripts and Karakeep). The realistic declarative path is a curated Stylus **backup JSON** that ships in the repo and is imported once via the Stylus UI.

- `stylus-styles.json` -- Stylus backup format (array of style objects with `name`, `sections`, `enabled`, etc.). Currently seeds one style: `Global Dark — Invert`, a `filter: invert(1) hue-rotate(180deg)` page-wide dark mode with an inner re-invert on media (`img, picture, video, iframe, canvas, svg, embed, object, [style*="background-image"]`) so photos and logos render normally. Applies to all `http://` and `https://` URLs.
- The JSON is symlinked into the profile at `~/.mozilla/firefox/default/stylus-styles.json` via a `home.file` entry next to the chrome wiring, so the import file picker can reach it without typing a Nix-store path.

**Import** (one-time, after a switch on a fresh profile): Stylus toolbar icon → **Manage** → top-right gear → **Backup → Import** → pick `~/.mozilla/firefox/default/stylus-styles.json`. Stylus reports `imported 1 style`.

**Overlap with Dark Reader.** Dark Reader (also in `extensions.packages`) covers the same "global dark for all sites" use case and does a better job on photo-heavy and custom-themed pages. The Stylus style is provided as an alternative -- if both are active the page is over-darkened, so disable one. Disable Dark Reader per-site from its popup, or disable the Stylus style from Stylus's popup toggle; deleting the Stylus style only removes the IndexedDB copy, the JSON in the Nix store stays.

**Editing the bundled set.** Add or tweak styles via the Stylus UI, then export the full backup (Manage → Backup → Export) and overwrite `stylus-styles.json` in the repo. The Nix store path changes on the next switch and the symlink follows.

## uBlock Origin Policy

uBlock Origin is configured via managed storage with a dark UI theme, cloud storage disabled, and custom filter lists including OISD, YouTube Shorts hiding, and a custom `ytbetter` list. Standard lists (EasyList, EasyPrivacy, AdGuard, uBlock built-ins, URLhaus) are also enabled.

## Search Engines

Default search is Google. Custom engines defined: Nix Packages (`@np`, local nixos-icons snowflake), NixOS Wiki (`@nw`, official `wiki.nixos.org` — the old unofficial `nixos.wiki` returns 403), Searx (`@searx`, `searx.aicampground.com`). Bing is hidden. Icon paths are plain `"${pkgs...}"` interpolations — an `''${` escape inside a normal string leaves a literal `''` prefix and breaks the icon.

## Arkenfox Profile

The default profile enables Arkenfox with selective section overrides. arkenfox-nixos semantics: a **section** emits nothing unless `enable = true`; inside an enabled section every **subsection** defaults on; each **pref** defaults to arkenfox's own active/commented state, so setting `.value` on a pref arkenfox ships commented out does nothing without `enable = true` on that pref.

- **0000/0100** -- about:config warning off; `browser.startup.page = 3` (restore previous session on every launch, incl. a normal manual quit); new tab page re-enabled. `extraConfig` adds `browser.sessionstore.max_resumed_crashes = -1` so an unclean exit (reboot/crash) auto-restores instead of showing the `about:sessionrestore` page. The Glance homepage (`browser.startup.homepage`) now only appears for new windows / Home button
- **0300** -- quiet Fox (disable update checks, telemetry)
- **2400** -- DOM/API restrictions
- **2600** -- 2603 only (temp files opened with external apps go to tmp, deleted on exit); every other 2600 subsection is switched off via `lib.genAttrs`
- **2800** -- section **not enabled** (no sanitize-on-shutdown); the `2815` line is inert
- **4000** -- only 4002 `privacy.fingerprintingProtection.overrides = "+AllTargets,-CSSPrefersColorScheme"` (pref-level `enable = true`). Applies where FPP is active: private windows, and normal windows only under ETP Strict
- **4500** -- section disabled (no RFP / letterboxing); sub-overrides are inert

## Extra Preferences

Extensive `extraConfig` block covering:

- Natsumi theme prefs (`natsumi.theme.type = "default"`, translucency disabled, non-floating URL bar)
- `natsumi.updater.disabled = true` -- Natsumi is pinned by `fetchGit` rev; its in-browser updater compares the feed's `releasedAt` against a `natsumi.updater.last-update` timestamp in `prefs.js` (not the version), so it shows "Update available" even when the pin is current. It also can't write into the nix-store chrome dir. Update by bumping the rev instead.
- Native vertical tabs via `sidebar.verticalTabs`
- Picture-in-picture always enabled
- Fullscreen warning suppressed
- Dark mode forced across UI and content
- Custom scrollbar styling, selection/highlight colors, spell-check underline
- Tab behavior: insert after current, don't close window with last tab, ctrl+tab sorts by recency
- fx-autoconfig/userChromeJS support prefs
- `ui.infobackground` is a hex colour (`#121426`); a `#hsl(...)` value is invalid and silently ignored
- Signature requirement disabled for unsigned extensions

Prefs Firefox 164 no longer reads were pruned (2026-12-20): Windows/ClearType font prefs, aminomancer `userChrome.*` prefs (that theme is not used), and removed prefs such as `browser.proton.places-tooltip.enabled`, `browser.tabs.tabmanager.enabled`, `layout.css.moz-document.content.enabled`, `widget.content.allow-gtk-dark-theme`, `prompts.contentPromptSubDialog`, `ui.tooltipDelay`, `browser.display.use_system_colors`. `widget.macos.native-context-menus` is kept (macOS-only, can't be checked from a Linux build).

**No Betterfox.** A former `settings = { fastfox…; peskyfox…; }` block was removed (2026-12-20): plain HM `settings` wrote it as two meaningless prefs, not Betterfox. Real Betterfox would need the `betterfox-nix` flake module; deliberately not added — Arkenfox covers privacy, and Betterfox's Securefox would clash with it. If ever wanted, use Peskyfox only.
