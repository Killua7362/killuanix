# Claude Code — declarative skills + MCP server configuration (Home Manager).
#
# ── Skills ────────────────────────────────────────────────────────────────
# Two registration paths, no SHA256 hashes on either:
#
#   1. Local hand-authored, always-on — live out-of-store symlinks.
#      Skills under Notes/claude/skills/ are listed by name in the
#      `skillNames` array (in the `home.file` block far below) and wired via
#      `mkOutOfStoreSymlink` → ~/.claude/skills/<name>/. Content edits to an
#      existing skill are live with no rebuild; *adding* a skill means dropping
#      the dir into the vault AND appending its name to `skillNames`, then
#      `nix_switch`. The list is explicit (NOT `builtins.readDir` on the vault)
#      because readDir on that out-of-tree path forces `nix --impure`, which
#      disables eval-cache and re-evaluates the whole config on every switch.
#
#   2. Nix-store-pinned, always-on, cherry-picked from flake inputs — the
#      `extraSkills` attrset (below), passed through `programs.claude-code.skills`.
#      Key = skill name, value = nix-store path (e.g. "${inputs.my-skills}/foo").
#      Add a `flake = false` input in flake.nix, add an `extraSkills` entry, then
#      `nix_switch`. Read-only; requires a rebuild to update. Currently empty.
#
# Upstream bundles (anthropics/skills, ruflo, wshobson) are NOT always-on —
# they live in per-project lazy sub-catalogs under Notes/claude/lazy/ and are
# opted in via `claude-kit lazy add skill <name>`.
#
# ── MCP servers ──────────────────────────────────────────────────────────
# Servers come from the canonical registry at modules/common/mcp-servers.nix.
# Binaries are provided by natsukium/mcp-servers-nix (no hashes to manage).
# Custom non-catalog servers (needing pkgs/sops in scope) live alongside, e.g.
# ./jupyter-env-mcp.nix, ./kindly-web-search.nix.
{
  inputs,
  config,
  lib,
  pkgs,
  ...
}: let
  registry = inputs.self.commonModules.mcpServers;
  mcpRaw = inputs.mcp-servers-nix.packages.${pkgs.stdenv.hostPlatform.system};
  # Repo-wide runtime policy: Node = `nodejs_latest`, Python = `python3` (the
  # newest of each that cache.nixos.org builds). natsukium pins its TS servers
  # to a specific `nodejs_NN` callPackage arg; re-point any such arg at
  # nodejs_latest. Only args the package actually declares are passed, so an
  # upstream rename (nodejs_24 → nodejs_26) can't break eval — it just stops
  # overriding until this list is extended.
  nodeArgs = lib.genAttrs ["nodejs" "nodejs_22" "nodejs_24" "nodejs_26"] (_: pkgs.nodejs_latest);
  mcp =
    builtins.mapAttrs (
      _: p: let
        wanted = lib.intersectAttrs (p.override.__functionArgs or {}) nodeArgs;
      in
        if wanted != {}
        then p.override wanted
        else p
    )
    mcpRaw;

  # Pin every uv/uvx-launched MCP to the same nix Python instead of letting uv
  # pick (or download) its own interpreter. Exported from each uv wrapper.
  uvPythonEnv = ''
    export UV_PYTHON=${pkgs.python3.interpreter}
    export UV_PYTHON_DOWNLOADS=never
  '';

  # Cherry-pick individual skills from larger flake-input repos where you
  # don't want the whole tree. Key = skill name (becomes ~/.claude/skills/<key>/),
  # value = nix-store path. These are nix-managed (read-only) and require
  # `nix_switch` to update.
  #
  # Upstream bundles (anthropics/skills, ruflo, wshobson) live in per-source
  # lazy sub-catalogs (Notes/claude/lazy/{anthropics-skills,ruflo,wshobson}/)
  # — opt in per-project via `claude-kit lazy add skill <name>`.
  #
  # Local hand-authored always-on skills live in Notes/claude/skills/ and are
  # wired as out-of-store symlinks under `config.home.file` below (same
  # live-edit pattern as Notes/claude/{global.md,memory,commands}).
  # All disabled globally. Re-enable by uncommenting an entry.
  extraSkills = {
    # garrytan/gstack — `office-hours` + `plan-eng-review`. Their SKILL.md
    # bodies reference `~/.claude/skills/gstack/bin/...` and other sibling
    # sub-skills under `~/.claude/skills/gstack/<name>/`, so the umbrella tree
    # must be present alongside. Without it the preamble falls back to defaults
    # but loses telemetry, config, learnings, update-check, upgrade-flow, and
    # any cross-skill jumps.
    # gstack = "${inputs.gstack}";
    # office-hours = "${inputs.gstack}/office-hours";
    # plan-eng-review = "${inputs.gstack}/plan-eng-review";

    # mattpocock/skills — `grill-me` (interview-style code review) +
    # `handoff` (session-handoff doc generator). Self-contained, no
    # external path refs.
    # grill-me = "${inputs.mattpocock-skills}/skills/productivity/grill-me";
    # handoff = "${inputs.mattpocock-skills}/skills/productivity/handoff";

    # glebis/claude-skills — `balanced` (cognitive-balance response-style
    # skill). Self-contained single SKILL.md, no cross-skill refs.
    # balanced = "${inputs.glebis-claude-skills}/balanced";
  };

  # Wrapper for git-sourced MCP servers. The fetched source lives in the Nix
  # store (read-only), but uv/pipx/npm need a writable project dir to create
  # .venv / node_modules / etc. On first run we copy the repo into
  # $XDG_CACHE_HOME/mcp-servers/<name>-<rev>/ and run the launcher from there.
  # The rev is part of the path, so bumping gitSource.rev triggers a fresh copy.
  #
  # To add a new runtime (pipx-run, npm-run, …), extend the `launcher` branch.
  mkGitServer = {
    name,
    gitSource,
    runtime,
    entrypoint,
    patches ? [],
  }: let
    rawSrc = pkgs.fetchFromGitHub gitSource;
    src =
      if patches == []
      then rawSrc
      else
        pkgs.applyPatches {
          name = "${gitSource.repo}-${gitSource.rev}-patched";
          src = rawSrc;
          inherit patches;
        };
    # Key the writable workdir on the store-path hash of `src`, so patch
    # edits (not just rev bumps) invalidate stale copies.
    srcKey = builtins.substring 0 12 (baseNameOf "${src}");
    runtimeInputs =
      if runtime == "uv-run"
      then [pkgs.uv]
      else throw "claude.nix: unsupported git-source runtime '${runtime}' for MCP server '${name}'";
  in
    pkgs.writeShellApplication {
      name = "mcp-${name}";
      inherit runtimeInputs;
      text = ''
        export MCP_NAME=${lib.escapeShellArg name}
        export MCP_SRCKEY=${lib.escapeShellArg srcKey}
        export MCP_SRC=${src}
        export MCP_RUNTIME=${lib.escapeShellArg runtime}
        export MCP_ENTRYPOINT=${lib.escapeShellArg entrypoint}
        ${uvPythonEnv}
        exec bash ${./claude/scripts/mcp-git-server.sh} "$@"
      '';
    };

  # Wrapper for `npxDirect` MCP servers — lazy `npx --yes <pkg>` invocation,
  # mirroring the ruflo-cli.nix pattern. No Nix-level version pinning; npm
  # resolves on first call and caches under $XDG_CACHE_HOME. Used for
  # Node-based MCP servers that aren't in natsukium's catalog yet.
  #
  # `cacheNamespace` chooses the $XDG_CACHE_HOME/<ns>/ subdir for npm cache
  # and prefix. Default is "mcp-npx" (isolated from other tools). Set this
  # to "ruflo" on a server that runs the same npm package as ruflo-cli.nix
  # so the on-disk install is shared — otherwise Claude Code's MCP connect
  # probe times out on cold start while npx downloads the dep tree.
  mkNpxDirectServer = {
    name,
    package,
    cacheNamespace ? "mcp-npx",
  }:
    pkgs.writeShellApplication {
      name = "mcp-${name}";
      runtimeInputs = [pkgs.nodejs_latest];
      text = ''
        export NPM_CONFIG_CACHE="''${XDG_CACHE_HOME:-$HOME/.cache}/${cacheNamespace}/npm-cache"
        export NPM_CONFIG_PREFIX="''${XDG_CACHE_HOME:-$HOME/.cache}/${cacheNamespace}/npm-prefix"
        mkdir -p "$NPM_CONFIG_CACHE" "$NPM_CONFIG_PREFIX/lib" "$NPM_CONFIG_PREFIX/bin"
        exec npx --yes ${lib.escapeShellArg package} "$@"
      '';
    };

  # Wrapper for `uvxDirect` MCP servers — lazy `uvx <pkg>` invocation for
  # Python MCP servers published to PyPI but not yet in natsukium's catalog.
  # Mirrors `mkNpxDirectServer` but uses uv's tool runner. uv caches resolved
  # envs under $UV_CACHE_DIR, so first call is slow and subsequent calls hit
  # cache. `cacheNamespace` lets multiple servers share an env prefix where
  # useful (default "mcp-uvx" — isolated).
  mkUvxDirectServer = {
    name,
    package,
    cacheNamespace ? "mcp-uvx",
  }:
    pkgs.writeShellApplication {
      name = "mcp-${name}";
      runtimeInputs = [pkgs.uv];
      text = ''
        export UV_CACHE_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/${cacheNamespace}/uv-cache"
        ${uvPythonEnv}
        mkdir -p "$UV_CACHE_DIR"
        exec uvx ${lib.escapeShellArg package} "$@"
      '';
    };

  # Per-server environment overrides for registry entries whose env values
  # depend on Nix-store paths (e.g. a chromium binary for puppeteer). These
  # can't live in modules/common/mcp-servers.nix because that file is a plain
  # attrset with no `pkgs` in scope.
  mcpEnvOverrides = {
    mermaid = {
      PUPPETEER_EXECUTABLE_PATH = "${pkgs.chromium}/bin/chromium";
      PUPPETEER_SKIP_CHROMIUM_DOWNLOAD = "true";
    };
  };

  # Map each registry entry to a Claude Code mcpServers spec. Catalog entries
  # resolve to the natsukium binary; git-sourced entries resolve to a wrapper
  # script (see mkGitServer); npxDirect entries resolve to a lazy npx shim
  # (see mkNpxDirectServer); uvxDirect entries resolve to a lazy uvx shim
  # (see mkUvxDirectServer). `env`/`args` passthrough when set, merged with
  # any Nix-path-dependent overrides from mcpEnvOverrides.
  mkClaudeServer = name: def: let
    mergedEnv = (def.env or {}) // (mcpEnvOverrides.${name} or {});
  in
    (
      if def ? gitSource
      then {
        command = lib.getExe (mkGitServer ({
            inherit name;
            inherit (def) gitSource runtime entrypoint;
          }
          // lib.optionalAttrs (def ? patches) {inherit (def) patches;}));
      }
      else if def ? npxDirect
      then {
        command = lib.getExe (mkNpxDirectServer {
          inherit name;
          inherit (def.npxDirect) package;
          cacheNamespace = def.npxDirect.cacheNamespace or "mcp-npx";
        });
      }
      else if def ? uvxDirect
      then {
        command = lib.getExe (mkUvxDirectServer {
          inherit name;
          inherit (def.uvxDirect) package;
          cacheNamespace = def.uvxDirect.cacheNamespace or "mcp-uvx";
        });
      }
      else {
        command = lib.getExe mcp.${def.mcpServerNix};
      }
    )
    // lib.optionalAttrs (def ? args && !(def ? gitSource)) {inherit (def) args;}
    // lib.optionalAttrs (mergedEnv != {}) {env = mergedEnv;};

  # ── /effort overlay wrapper ───────────────────────────────────────────────
  # `~/.claude/settings.json` is a HM-symlink into the read-only nix store, so
  # Claude Code's `/effort medium|auto|low|xhigh` commands (which open the file
  # O_RDWR to mutate-in-place) hit EACCES before they touch JSON. `/effort max`
  # works only because Claude treats max as a transient session boost (no
  # write); `/model` works because it writes to ~/.claude.json (a separate
  # file Claude owns, mode 0600).
  #
  # Boot every `claude` process through this wrapper: per-PID overlay dir
  # under $XDG_RUNTIME_DIR mirrors ~/.claude/ as symlinks for everything
  # except settings.json, which gets a fresh writable copy from the
  # nix-managed source. CLAUDE_CONFIG_DIR points Claude at the overlay, so
  # `/effort medium` mutates the overlay copy — declarative source untouched,
  # changes evaporate at next launch.
  #
  # If a caller (e.g. claude-launchers.nix' claude-algo) already prepared a
  # CLAUDE_CONFIG_DIR, we don't replace it — we just rewrite that dir's
  # settings.json from symlink-into-store into a writable copy. One conditional
  # covers both code paths so the launchers don't need parallel logic.
  # Option B secret-dir isolation (bwrap mount namespace hiding
  # ~/killuanix/secrets + ~/.config/sops/age from claude and its children).
  # DISABLED 2026-12-19 by user choice — flip to `true` to restore. With it
  # off, claude runs unsandboxed; claudeExtraPath/claudeExtraEnv are still
  # applied as plain exports (pkexec broker shim, read-only git creds).
  maskSecretDirs = false;

  overlayClaude = pkgs.writeShellApplication {
    name = "claude";
    runtimeInputs = [pkgs.coreutils pkgs.findutils pkgs.inotify-tools pkgs.procps];
    text = ''
      src="$HOME/.claude"

      # Which claude to run inside the sandbox: the newest native build
      # (kept current by Claude Code's own updater under
      # ~/.local/share/claude/versions/) when present, else the nix-pinned
      # pkgs.claude-code. Never via ~/.local/bin/claude — that symlink is the
      # updater's, and running it directly would skip this wrapper (and so
      # the bwrap secret mask + sandbox-only env). Name filter skips partial
      # downloads.
      claude_bin=${pkgs.claude-code}/bin/claude
      _native=$(find "$HOME/.local/share/claude/versions" -maxdepth 1 -type f -perm -u+x 2>/dev/null \
        | grep -E '/[0-9]+(\.[0-9]+)+$' | sort -V | tail -n1 || true)
      [ -n "$_native" ] && claude_bin=$_native

      if [ -n "''${CLAUDE_CONFIG_DIR:-}" ] && [ -d "$CLAUDE_CONFIG_DIR" ]; then
        if [ -e "$CLAUDE_CONFIG_DIR/settings.json" ] \
           && { [ -L "$CLAUDE_CONFIG_DIR/settings.json" ] || [ ! -w "$CLAUDE_CONFIG_DIR/settings.json" ]; }; then
          _real=$(readlink -f "$CLAUDE_CONFIG_DIR/settings.json")
          rm -f "$CLAUDE_CONFIG_DIR/settings.json"
          install -m 0644 "$_real" "$CLAUDE_CONFIG_DIR/settings.json"
        fi
      else
        state_dir="$(mktemp -d "''${XDG_RUNTIME_DIR:-/tmp}/claude-session.XXXXXX")"
        # Claude Code refreshes OAuth tokens via atomic write (tmp + rename),
        # which replaces the symlinked `.credentials.json` with a real file
        # inside the overlay. Two persistence layers:
        #   1. Live inotify mirror — `inotifywait -m` on the overlay catches
        #      every MOVED_TO/CLOSE_WRITE on `.credentials.json` and copies
        #      back to `$HOME/.claude/.credentials.json` immediately. Without
        #      this, in-session refresh leaves the canonical path stale and
        #      any subprocess (hook, MCP server, helper) that reads the
        #      canonical path direct (not via $CLAUDE_CONFIG_DIR) hits a 401
        #      → mid-session re-login prompt.
        #   2. EXIT-trap copy-back — defensive; covers the race where the
        #      session ends before inotify drains its event queue.
        # Concurrent sessions race last-writer-wins, fine for refresh tokens
        # (any valid refresh works).
        (
          inotifywait -m -q \
            -e close_write -e moved_to \
            --format '%f' "$state_dir" 2>/dev/null \
          | while IFS= read -r fname; do
              [ "$fname" = .credentials.json ] || continue
              [ -f "$state_dir/.credentials.json" ] || continue
              [ -L "$state_dir/.credentials.json" ] && continue
              install -m 0600 "$state_dir/.credentials.json" \
                "$HOME/.claude/.credentials.json" 2>/dev/null || true
            done
        ) </dev/null >/dev/null 2>&1 &
        # stdio detached from the tty: a surviving watcher must never hold
        # the pty open (terminal `exit` would hang waiting for it).
        creds_watcher_pid=$!
        trap '
          if [ -n "''${creds_watcher_pid:-}" ]; then
            # Killing the subshell alone orphans its pipeline children
            # (inotifywait + while-loop) — kill them first.
            pkill -P "$creds_watcher_pid" 2>/dev/null || true
            kill "$creds_watcher_pid" 2>/dev/null || true
            wait "$creds_watcher_pid" 2>/dev/null || true
          fi
          if [ -f "$state_dir/.credentials.json" ] && [ ! -L "$state_dir/.credentials.json" ]; then
            install -m 0600 "$state_dir/.credentials.json" "$HOME/.claude/.credentials.json" || true
          fi
          rm -rf "$state_dir"
        ' EXIT INT TERM HUP
        # Caveman state files that must not be symlinked into the overlay.
        # Each session's `.caveman-statusline-suffix` is *per-session* (the
        # statusline badge tracks the current claude run, not lifetime), so
        # both files must live inside the overlay where they're isolated
        # from other concurrent sessions. Symlinking either one through to
        # `~/.claude/` would (a) let every session's Stop hook follow the
        # symlink and write through to one shared real file (badges
        # converge), and (b) trigger upstream symlink-refusal guards.
        #   - `.caveman-active` — caveman's SessionStart hook
        #     (caveman-activate.js) writes it via `safeWriteFlag`, which
        #     silently aborts on existing symlinks (caveman-config.js:
        #     122-141 — defence against an attacker pointing the flag at
        #     ~/.ssh/id_rsa). Symlinking it would block activation and
        #     leave the statusline with no `[CAVEMAN]` badge at all.
        #   - `.caveman-statusline-suffix` — caveman-statusline.sh refuses
        #     to render the badge if this file is a symlink (same
        #     anti-ANSI-injection defence).
        # Neither file is pre-copied — caveman-activate.js creates the
        # active flag fresh on SessionStart, and the Stop hook fills the
        # suffix after the first assistant turn. Suffix is empty in
        # between, which renders nothing (caveman-statusline.sh only
        # emits the `⛏ N` tail when the file is non-empty).
        caveman_skip_symlink=(.caveman-active .caveman-statusline-suffix)
        if [ -d "$src" ]; then
          while IFS= read -r -d "" entry; do
            base="$(basename "$entry")"
            [ "$base" = settings.json ] && continue
            _skip=0
            for _cf in "''${caveman_skip_symlink[@]}"; do
              [ "$base" = "$_cf" ] && _skip=1 && break
            done
            [ "$_skip" -eq 1 ] && continue
            ln -sfn "$entry" "$state_dir/$base"
          done < <(find "$src" -mindepth 1 -maxdepth 1 -print0)
        fi
        if [ -e "$src/settings.json" ]; then
          install -m 0644 "$src/settings.json" "$state_dir/settings.json"
        fi
        # Auth + onboarding state lives at $HOME/.claude.json (sibling of
        # ~/.claude/, NOT inside it). With CLAUDE_CONFIG_DIR set, Claude reads
        # this file from that dir — symlink it through so writes (token
        # refresh, onboarding flags) persist back to the real file instead of
        # evaporating with the per-PID state_dir.
        if [ -e "$HOME/.claude.json" ]; then
          ln -sfn "$HOME/.claude.json" "$state_dir/.claude.json"
        fi
        export CLAUDE_CONFIG_DIR="$state_dir"
      fi

      ${
        if pkgs.stdenv.hostPlatform.isLinux && maskSecretDirs
        then ''
          # ── Option B: mask the secret dirs via a mount namespace ────────
          # Every `claude` on this host (bare, ccmanager, or a launcher)
          # resolves to this wrapper, so running claude under bwrap here makes
          # /home/killua/killuanix/secrets and ~/.config/sops/age
          # kernel-inaccessible to claude AND every child it spawns (bash, bun,
          # MCP servers, hooks) — adversary-resistant and same-UID-proof, since
          # no passwordless-root command exists to tear the namespace down.
          # `--dev-bind / /` keeps every OTHER file reachable; an empty tmpfs
          # over each secret dir hides it. NOT `exec`, so the EXIT trap above
          # (credentials copy-back) still fires when claude quits. Requires
          # unprivileged user namespaces (NixOS default); if bwrap ever fails
          # to start, claude fails closed rather than exposing the dirs.
          _mask_args=(--dev-bind / / --die-with-parent --chdir "$PWD")
          for _d in "$HOME/killuanix/secrets" "$HOME/.config/sops/age"; do
            [ -d "$_d" ] && _mask_args+=(--tmpfs "$_d")
          done
          ${lib.optionalString (config.local.claudeExtraPath != []) ''
            # Prepend sandbox-only dirs (e.g. the pkexec broker shim) to PATH so
            # `pkexec` inside the sandbox resolves to the client that forwards to
            # the out-of-namespace broker. Only affects claude, not the user shell.
            _mask_args+=(--setenv PATH "${lib.concatStringsSep ":" config.local.claudeExtraPath}:$PATH")
          ''}
          ${lib.concatStrings (lib.mapAttrsToList (name: value: ''
              _mask_args+=(--setenv ${lib.escapeShellArg name} ${lib.escapeShellArg value})
            '')
            config.local.claudeExtraEnv)}
          ${pkgs.bubblewrap}/bin/bwrap "''${_mask_args[@]}" -- "$claude_bin" "$@"
        ''
        else if pkgs.stdenv.hostPlatform.isLinux
        then ''
          # Sandbox disabled (maskSecretDirs = false): no mount namespace, the
          # secret dirs are visible. Still apply the claude-only PATH/env
          # (pkexec broker shim, read-only git creds) so those keep working.
          ${lib.optionalString (config.local.claudeExtraPath != []) ''
            export PATH="${lib.concatStringsSep ":" config.local.claudeExtraPath}:$PATH"
          ''}
          ${lib.concatStrings (lib.mapAttrsToList (name: value: ''
              export ${name}=${lib.escapeShellArg value}
            '')
            config.local.claudeExtraEnv)}
          "$claude_bin" "$@"
        ''
        else ''"$claude_bin" "$@"''
      }
    '';
  };

  # Wrap upstream claude-code so its bin/claude resolves to overlayClaude.
  # `cp -as` mirrors the upstream tree as symlinks so future additions to the
  # package (man pages, completions, …) flow through; only bin/claude is
  # swapped. Inherits version/meta so `claude --version` and any other consumer
  # reading cfg.finalPackage.{version,meta} stay accurate.
  claudeWithOverlay =
    pkgs.runCommand "claude-code-${pkgs.claude-code.version}-overlay" {
      inherit (pkgs.claude-code) version meta;
    } ''
      mkdir -p $out
      cp -as ${pkgs.claude-code}/. $out/
      chmod -R +w $out/bin
      rm -f $out/bin/claude
      ln -s ${overlayClaude}/bin/claude $out/bin/claude
    '';
in {
  # Side-channel for MCP server stanzas defined outside mcp-servers.nix
  # (servers that need `pkgs` / sops in scope, e.g. jupyter-env, jupyter,
  # kindly-web-search). Each entry may include `optional = true` — same semantics as
  # the registry: excluded from global wiring, still resolvable through
  # `claude-kit project sync` via the all-mcp-servers.json catalog below.
  options.local.extraMcpServers = lib.mkOption {
    type = lib.types.attrsOf (lib.types.attrsOf lib.types.unspecified);
    default = {};
    description = "Pre-resolved MCP server stanzas defined outside mcp-servers.nix.";
  };

  # Per-event Claude Code hook entries contributed by sibling modules. Each
  # event key (PreToolUse, PostToolUse, Stop, …) maps to a list of
  # `{ matcher?, hooks }` blocks. The `listOf` element type means multiple
  # files can each define `local.extraHooks.<Event> = [ … ]` and the module
  # system concatenates the lists — no clobbering. Aggregated below into
  # `programs.claude-code.settings.hooks`.
  options.local.extraHooks = lib.mkOption {
    type = lib.types.attrsOf (lib.types.listOf lib.types.attrs);
    default = {};
    description = "Claude Code hook entries contributed by sibling modules, keyed by event name.";
  };

  # Dirs prepended to PATH *inside Claude's bwrap sandbox only* (via
  # overlayClaude's --setenv PATH), never the user's global PATH. Used by
  # pkexec-broker to shadow `pkexec` with its client shim for claude alone.
  options.local.claudeExtraPath = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [];
    description = "Dirs prepended to PATH inside Claude's bwrap sandbox only.";
  };

  # Env vars set *inside Claude's bwrap sandbox only* (via overlayClaude's
  # --setenv), never in the user's shell. Used by git.nix to give claude
  # read-only git credentials that the user's own git never sees.
  options.local.claudeExtraEnv = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = {};
    description = "Env vars set inside Claude's bwrap sandbox only.";
  };

  config = {
    programs.claude-code = {
      enable = true;
      package = claudeWithOverlay;

      # Cherry-picked skills from flake-input repos. Local always-on skills
      # are wired separately via home.file mkOutOfStoreSymlink (see below) so
      # they live-edit out of Notes/claude/skills/.
      skills = extraSkills;

      # Optional entries (`optional = true` in mcp-servers.nix) are excluded
      # from the global wiring — they're per-project tools that should only
      # load when a project's claude-kit.nix opts in via `mcp = [ "name" ]`.
      # The full resolved registry (including optionals) is emitted to
      # $XDG_DATA_HOME/claude-kit/all-mcp-servers.json below so
      # `claude-kit project sync` can still mirror their stanzas into a
      # project's ./.mcp.json on demand.
      mcpServers =
        (lib.mapAttrs mkClaudeServer
          (lib.filterAttrs (_: v: !(v.optional or false)) registry))
        // (lib.mapAttrs (_: v: builtins.removeAttrs v ["optional"])
          (lib.filterAttrs (_: v: !(v.optional or false)) config.local.extraMcpServers));

      # ~/.claude/settings.json contents. `bypassPermissions` is the default
      # mode so new project folders (including ccmanager bindfs mounts) are
      # trusted without a prompt — flip via `/permissions` per-session when
      # you want stricter behavior. `skip*PermissionPrompt` suppress the
      # first-run opt-in dialogs for auto and bypass modes.
      settings = {
        model = "claude-opus-5-5";
        effortLevel = "high";
        skipAutoPermissionPrompt = true;
        skipDangerousModePermissionPrompt = true;
        permissions.defaultMode = "bypassPermissions";

        # Disable Claude Code 2.x's built-in Bash command sandbox (bubblewrap
        # on Linux). On NixOS it blocks recursive `find`/`grep -r` traversal
        # (esp. `find -L` symlink follows) → Claude falls back to absolute
        # `/usr/bin/find`, which does NOT exist on NixOS (no FHS) → the error
        # is swallowed by `2>/dev/null` and the command silently returns 0
        # matches, so Claude wrongly concludes "recursion is broken / no files
        # exist" when the files are right there. Turning the sandbox off means
        # Claude uses the bare (bundled) `find`/`grep`, which traverse fine.
        # Isolation is provided by the overlayClaude bwrap mount namespace
        # (secret-dir mask), not this per-command sandbox.
        sandbox.enabled = false;

        # Strip Claude's git attribution: no `Co-Authored-By: Claude` trailer
        # and no "Generated with Claude Code" line on commits/PRs.
        includeCoAuthoredBy = false;
        gitAttribution = false;
        attribution.commit = "";

        # Defense-in-depth over the bwrap mount namespace (overlayClaude
        # above), which is the real wall. `deny` is highest-precedence and
        # applies even under bypassPermissions, so the Read/Grep/Glob tool
        # surface is blocked from the secret dirs regardless of mode. Absolute
        # + repo-relative forms; the namespace covers the Bash surface the
        # tool-path globs can't.
        #
        # DISABLED 2026-12-19 by user choice (with the bwrap mask —
        # `maskSecretDirs` — and the deny-secrets.ts hook). Uncomment to restore.
        # permissions.deny = [
        #   "Read(/home/killua/killuanix/secrets/**)"
        #   "Edit(/home/killua/killuanix/secrets/**)"
        #   "Read(/home/killua/.config/sops/age/**)"
        #   "Edit(/home/killua/.config/sops/age/**)"
        #   "Read(secrets/**)"
        #   "Edit(secrets/**)"
        # ];

        # NB: does NOT stop the native updater — ~/.claude.json's
        # `autoUpdatesProtectedForNative` keeps it installing new builds
        # into ~/.local/share/claude/versions/ (+ a ~/.local/bin/claude
        # symlink). That's fine: overlayClaude runs the newest native build
        # inside bwrap, and the shells put ~/.local/bin *after*
        # ~/.nix-profile/bin so bare `claude` always hits this wrapper.
        autoUpdates = false;

        # Use the flicker-free alt-screen renderer so the live conversation
        # doesn't get mirrored into the terminal's normal scrollback. Use
        # `Ctrl+O` then `[` inside Claude Code to dump the transcript into
        # scrollback on demand.
        tui = "fullscreen";

        # Plugin userConfig answers, keyed by plugin ID. Normally Claude Code
        # writes these into settings.json from /config or /plugin, but the
        # per-PID overlay copy of settings.json is thrown away when the session
        # ends, so a choice made in the UI lasts one session. Set them here.
        # prompt-rail `mode`: off | horizontal (bars above the prompt) |
        # vertical (pane beside the transcript) | below (under the hint line).
        # `/prompt-rail <mode>` still switches it for the current session.
        pluginConfigs."prompt-rail@oikon48".options = {
          mode = "vertical";
          classicHooks = true;
        };

        # Status line — a two-row bash script defined in `claude-statusline/`
        # (no npm/bun runtime; one jq call per render). PATH lookup works for
        # plain `claude` and for `claude-launchers.nix` wrappers.
        # `refreshInterval` honoured on Claude Code >= 2.1.97.
        statusLine = {
          type = "command";
          command = "claude-statusline";
          padding = 0;
          refreshInterval = 10;
        };

        # (Stop hook for the per-session caveman savings badge — now
        # commented out, badge removed — lives at `local.extraHooks.Stop`
        # below, so that claudio +
        # cc-hooks-ts can co-contribute hook entries for the same events
        # without clobbering one another.)

        # Declaratively register the ruflo marketplace. Equivalent to running
        # `/plugin marketplace add ruvnet/ruflo` once, but reproducible across
        # machines. Claude Code resolves the source on first launch into
        # ~/.claude/plugins/marketplaces/ruflo/.
        extraKnownMarketplaces.ruflo.source = {
          source = "github";
          repo = "ruvnet/ruflo";
        };

        # JuliusBrussee/caveman — communication-style plugin that compresses
        # assistant output ~75% via "caveman-speak". Bundles companion skills
        # (caveman, compress, cavecrew, caveman-{commit,review,help,stats})
        # and Node-based SessionStart/UserPromptSubmit hooks that auto-activate
        # the mode. The upstream `caveman-shrink` MCP proxy is intentionally
        # not registered — it's a stdio wrapper for compressing *another* MCP
        # server's output, not a standalone server, and bare registration
        # (the way upstream's install.sh does it) fails with "missing upstream
        # command" on every session start.
        extraKnownMarketplaces.caveman.source = {
          source = "github";
          repo = "JuliusBrussee/caveman";
        };

        # JasonGDG/claude-zsh-compat — `zsh-compat` plugin. A SessionStart hook
        # appends one line to $CLAUDE_ENV_FILE that sources lib/compat.zsh
        # before every Bash tool command when the tool shell is zsh: setopt
        # NO_NOMATCH NO_EQUALS SH_WORD_SPLIT (bash-like unmatched globs,
        # `=word`, word splitting) + a `timeout` shim only if none exists.
        # Fixes silent `(eval):1: no matches found: --include=*.nix` failures.
        # Equivalent to `claude plugin marketplace add JasonGDG/claude-zsh-compat`
        # + `claude plugin install zsh-compat@claude-zsh-compat`.
        extraKnownMarketplaces.claude-zsh-compat.source = {
          source = "github";
          repo = "JasonGDG/claude-zsh-compat";
        };

        # obra/superpowers-marketplace — Jesse Vincent's Superpowers plugin.
        # Enforces a seven-phase dev pipeline (Brainstorm → Spec → Plan → TDD
        # → Subagent Dev → Review → Finalize) with mandatory test-first
        # discipline. Marketplace key must stay `superpowers-marketplace` so
        # the `superpowers@superpowers-marketplace` plugin ref below resolves.
        # Equivalent to `/plugin marketplace add obra/superpowers-marketplace`.
        extraKnownMarketplaces.superpowers-marketplace.source = {
          source = "github";
          repo = "obra/superpowers-marketplace";
        };

        # hahmjuntae/claude-mods-image-preview — function-hook mod that draws
        # thumbnails of pasted images above the prompt (instead of bare
        # `[Image #N]`). Real pixels via Claude's kitty-graphics blit in
        # kitty/Ghostty — inside zellij only thanks to the XTVERSION patch in
        # `../../terminal/zellij.nix`; colored quadrant blocks elsewhere.
        # Reviewed at 6b58fb1 (2026-12-23): reads the session images dir only,
        # no network; only spawns `xdg-open` when `open` != "off" (default
        # off). Pinned to that commit so updates need a re-review.
        # Equivalent to `/plugin marketplace add hahmjuntae/claude-mods-image-preview`.
        extraKnownMarketplaces.mods-image-preview.source = {
          source = "github";
          repo = "hahmjuntae/claude-mods-image-preview";
          ref = "6b58fb1c8733160cbaf53d7ebbe35178ba6b4d81";
        };

        # oikon48/prompt-rail — mod (TypeScript function hooks, Claude Code
        # >=2.1.287) that draws a rail of the session's prompts and adds
        # `/prompt-rail-{prev,next,toggle}` for prompt-to-prompt jumps in the
        # live transcript. Keys for those live in ~/.claude/keybindings.json
        # (home.file block below). Equivalent to
        # `claude plugin marketplace add oikon48/prompt-rail` +
        # `claude plugin install prompt-rail@oikon48`.
        extraKnownMarketplaces.oikon48.source = {
          source = "github";
          repo = "oikon48/prompt-rail";
        };

        # Plugins are disabled by default — every enabled entry adds its
        # skills/agents/commands to the always-on startup blob. Flip a single
        # plugin to `true` only when you actively need it; re-run
        # `nix_switch` afterwards. The flat ruflo/wshobson bundles
        # under ~/.claude/{agents,commands,skills}/ are governed separately
        # by `claude-resources.nix` — see the cleanup notes there.
        enabledPlugins = {
          "frontend-design@claude-plugins-official" = false;
          "ruflo-core@ruflo" = false; # MCP server + base agents
          "ruflo-swarm@ruflo" = false; # Swarm coordination + Monitor
          "ruflo-autopilot@ruflo" = false; # Autonomous /loop completion
          "ruflo-loop-workers@ruflo" = false; # Background workers + CronCreate
          "ruflo-security-audit@ruflo" = false; # Security scanning
          "ruflo-rag-memory@ruflo" = false; # HNSW memory + AgentDB
          "ruflo-testgen@ruflo" = false; # Test gap detection + TDD
          "ruflo-docs@ruflo" = false; # Doc generation + drift detection
          "caveman@caveman" = true; # Token-compressed response style + Shrink MCP
          "zsh-compat@claude-zsh-compat" = true; # bash-like zsh opts for the Bash tool
          "prompt-rail@oikon48" = true; # prompt rail + prev/next prompt jumps (keys in keybindings.json)
          "mods-image-preview@mods-image-preview" = true; # pasted-image thumbnails above the prompt
          "superpowers@superpowers-marketplace" = false; # per-project; opt in via `claude-kit lazy add plugin superpowers@superpowers-marketplace`
        };
      };
    };

    # Aggregate every sibling module's `local.extraHooks` contribution into
    # the real `programs.claude-code.settings.hooks` attr. The `listOf` element
    # type on the option means duplicate event keys from different files (e.g.
    # claudio + cc-hooks-ts both defining `PreToolUse`) are list-concatenated
    # by the module system — no clobbering. This is the only writer to
    # `settings.hooks`; everything else feeds the side-channel.
    programs.claude-code.settings.hooks = config.local.extraHooks;

    # Caveman per-session savings badge — relocated from the inline `settings`
    # literal above into the shared `local.extraHooks` side-channel so other
    # modules (claudio, cc-hooks-ts) can co-register Stop entries without
    # overwriting this one. Reads the Stop hook stdin payload (Claude Code
    # passes `{transcript_path, session_id, …}`), parses *only that session's*
    # jsonl to sum output tokens, looks up the live mode from the overlay's
    # `.caveman-active`, and writes `$CLAUDE_CONFIG_DIR/.caveman-statusline-suffix`
    # of the form `⛏ Nk`. Bypasses upstream `caveman-stats.js` (which would
    # render the same lifetime total in every concurrent session). Lifetime /
    # 5h-block aggregation lives separately in `caveman`. `node`
    # resolves from PATH (provided by nodejs_latest in ruflo-cli.nix /
    # claude-flow-cli.nix). Savings ratio: caveman `full`-mode benchmark
    # (~65% mean per-task token reduction; only mode with benchmark data).
    # DISABLED (2026-12-19): caveman badge dropped from the statusline, so this
    # Stop hook (sole writer of `.caveman-statusline-suffix`) is commented out.
    # Re-enable by uncommenting the block below + restoring the badge segment in
    # claude-statusline/scripts/statusline.sh.
    #    local.extraHooks.Stop = [
    #      {
    #        hooks = [
    #          {
    #            type = "command";
    #            command = ''
    #              node -e '
    #              const fs = require("fs");
    #              const path = require("path");
    #              const os = require("os");
    #              const COMPRESSION = { full: 0.65 };
    #
    #              let input = "";
    #              process.stdin.on("data", d => input += d);
    #              process.stdin.on("end", () => {
    #                let payload = {};
    #                try { payload = JSON.parse(input); } catch {}
    #                const transcript = payload.transcript_path;
    #                const claudeDir = process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), ".claude");
    #                const suffixPath = path.join(claudeDir, ".caveman-statusline-suffix");
    #
    #                let mode = null;
    #                try {
    #                  mode = fs.readFileSync(path.join(claudeDir, ".caveman-active"), "utf8")
    #                    .trim().toLowerCase().replace(/[^a-z0-9-]/g, "");
    #                } catch {}
    #                const ratio = COMPRESSION[mode];
    #
    #                function safeWrite(s) {
    #                  try {
    #                    try { if (fs.lstatSync(suffixPath).isSymbolicLink()) return; } catch (e) { if (e.code !== "ENOENT") return; }
    #                    fs.writeFileSync(suffixPath, s, { mode: 0o600 });
    #                  } catch {}
    #                }
    #
    #                if (!ratio || !transcript || !fs.existsSync(transcript)) {
    #                  safeWrite("");
    #                  return;
    #                }
    #
    #                let outTokens = 0;
    #                try {
    #                  for (const line of fs.readFileSync(transcript, "utf8").split("\n")) {
    #                    if (!line.trim()) continue;
    #                    try {
    #                      const e = JSON.parse(line);
    #                      if (e.type !== "assistant" || !e.message || !e.message.usage) continue;
    #                      outTokens += e.message.usage.output_tokens || 0;
    #                    } catch {}
    #                  }
    #                } catch {}
    #
    #                const saved = Math.round(outTokens / (1 - ratio)) - outTokens;
    #                const humanize = n => n >= 1e6 ? (n / 1e6).toFixed(1) + "M"
    #                                  : n >= 1e3 ? (n / 1e3).toFixed(1) + "k"
    #                                  : String(n);
    #                safeWrite(saved > 0 ? "⛏ " + humanize(saved) : "");
    #              });
    #              ' 2>/dev/null || true
    #            '';
    #            timeout = 5;
    #          }
    #        ];
    #      }
    #    ];

    # Full MCP registry catalog (including `optional = true` entries excluded
    # from the global wiring above). Read by `claude-kit project sync` to
    # resolve server stanzas requested via a project's claude-kit.nix `mcp`
    # list. Read-only nix-store symlink; never hand-edit.
    xdg.dataFile."claude-kit/all-mcp-servers.json".source =
      pkgs.writeText "all-mcp-servers.json"
      (builtins.toJSON
        ((lib.mapAttrs mkClaudeServer registry)
          // (lib.mapAttrs (_: v: builtins.removeAttrs v ["optional"])
            config.local.extraMcpServers)));

    # Memory centralisation — Notes/claude/ is the single source of truth.
    #
    # Global instructions, per-project auto-memory, always-on local skills,
    # and user-defined slash commands all live as committed markdown in the
    # Notes submodule. mkOutOfStoreSymlink points at the live path (not the
    # Nix store), so content edits flow bidirectionally and Claude's
    # auto-memory writes land in the vault for the user to commit via
    # Obsidian's `Obsidian Git: Create backup` command (auto-intervals are
    # intentionally 0).
    #
    # Skills and commands are listed EXPLICITLY below (not auto-discovered via
    # builtins.readDir) so this whole HM evaluation stays PURE. readDir on the
    # out-of-tree live vault path would force `nix --impure`, which disables
    # eval-cache — every `nix_switch` would then re-evaluate the entire config
    # from scratch instead of reusing the persisted eval. Trade-off: adding a
    # new skill/command means dropping the dir/file into the vault AND adding
    # its name to `skillNames`/`commandFiles` here, then `nix_switch`. Content
    # edits inside existing entries still need no rebuild (mkOutOfStoreSymlink
    # points at the live path).
    home.file = let
      # Live vault base — a plain string, never coerced to a Nix `path` value,
      # so nothing here reads outside the flake source tree at eval time.
      # mkOutOfStoreSymlink resolves it at activation, not eval, keeping the
      # symlink targets live while the eval stays pure.
      liveBase = "${config.home.homeDirectory}/killuanix/Notes/claude";

      # ── Always-on local resources (keep in sync with the vault dirs) ──
      skillNames = [
        # "memory-load"
        "editor-pad" # nvim pads in a zellij split (DotFiles/scripts/personal/claude-pad)
      ];
      commandFiles = [
        # "save-chat.md"
      ];

      mkSkill = name:
        lib.nameValuePair ".claude/skills/${name}" {
          source = config.lib.file.mkOutOfStoreSymlink "${liveBase}/skills/${name}";
        };
      mkCommand = name:
        lib.nameValuePair ".claude/commands/${name}" {
          source = config.lib.file.mkOutOfStoreSymlink "${liveBase}/commands/${name}";
        };
    in
      {
        ".claude/CLAUDE.md".source =
          config.lib.file.mkOutOfStoreSymlink "${liveBase}/global.md";
        ".claude/projects/-home-killua-killuanix/memory".source =
          config.lib.file.mkOutOfStoreSymlink "${liveBase}/memory";

        # Claude Code custom keys (read-only store file — `/keybindings` edits
        # won't save; change them here). Prompt jumps for prompt-rail:
        #   ctrl+up / ctrl+down   prev / next prompt — single chord, holdable.
        #     Free everywhere: WezTerm/Hyprland don't bind it, and Claude only
        #     uses it in the diff-panel / agent-view contexts, not Chat.
        #   ctrl+x [ / ctrl+x ]   prev / next — LazyVim `[x`/`]x` mnemonic, and
        #     the same `[`/`]` pair claude-history's viewer uses.
        #   ctrl+x r              hide / show the rail.
        # Colemak neio isn't usable here: Alt+n/e/i/o is WezTerm pane nav,
        # Ctrl+i is Tab, Ctrl+e is end-of-line.
        ".claude/keybindings.json".text = builtins.toJSON {
          bindings = [
            {
              context = "Chat";
              bindings = {
                "ctrl+up" = "command:prompt-rail-prev";
                "ctrl+down" = "command:prompt-rail-next";
                "ctrl+x [" = "command:prompt-rail-prev";
                "ctrl+x ]" = "command:prompt-rail-next";
                "ctrl+x r" = "command:prompt-rail-toggle";
              };
            }
          ];
        };
      }
      // builtins.listToAttrs (map mkSkill skillNames)
      // builtins.listToAttrs (map mkCommand commandFiles);

    # One-shot cleanup: HM activation refuses to replace a real file/dir with
    # a symlink. Pre-2026-04-29:
    #   - ~/.claude/projects/-home-killua-killuanix/memory was a real dir of
    #     auto-memory files (now migrated into Notes/claude/memory/).
    #   - ~/.claude/CLAUDE.md was a 4-line file generated by ruflo init (now
    #     replaced by Notes/claude/global.md).
    # Both stale artefacts are removed before checkLinkTargets runs. Idempotent
    # — only acts when the target is NOT already a symlink.
    home.activation.cleanupOldClaudeMemoryDir = lib.hm.dag.entryBefore ["checkLinkTargets"] ''
      _memdir="$HOME/.claude/projects/-home-killua-killuanix/memory"
      if [ -d "$_memdir" ] && [ ! -L "$_memdir" ]; then
        echo "claude.nix: removing stale auto-memory dir at $_memdir (migrated to Notes/claude/memory/)"
        rm -rf "$_memdir"
      fi

      _claudemd="$HOME/.claude/CLAUDE.md"
      if [ -e "$_claudemd" ] && [ ! -L "$_claudemd" ]; then
        echo "claude.nix: removing stale ~/.claude/CLAUDE.md (replaced by Notes/claude/global.md)"
        rm -f "$_claudemd"
      fi
    '';

    # Patch ruflo plugin settings after Claude Code materializes the marketplace
    # clone. Disables the daemon scheduler so background workers don't linger
    # after sessions end.
    home.activation.patchRufloPluginSettings = lib.hm.dag.entryAfter ["writeBoundary"] ''
      _ruflo_settings="$HOME/.claude/plugins/marketplaces/ruflo/.claude/settings.json"
      if [ -f "$_ruflo_settings" ]; then
        ${lib.getExe pkgs.jq} '
          .claudeFlow.daemon.autoStart = false |
          .claudeFlow.daemon.workers = [] |
          .claudeFlow.daemon.schedules = {}
        ' "$_ruflo_settings" > "$_ruflo_settings.tmp" && mv "$_ruflo_settings.tmp" "$_ruflo_settings"
        echo "claude.nix: patched ruflo daemon settings (autoStart=false, no scheduled workers)"
      fi
    '';
  }; # config
}
