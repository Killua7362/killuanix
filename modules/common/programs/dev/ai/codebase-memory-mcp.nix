{
  pkgs,
  lib,
  ...
}: let
  # DeusData/codebase-memory-mcp — code-intelligence knowledge graph MCP
  # (Tree-sitter call chains / blast-radius / structural search).
  #
  # Packaged from the upstream release tarball: the linux `-portable` asset is a
  # fully-static ELF (no patchelf / autoPatchelf needed on NixOS). Since v0.10
  # the graph UI (now "CBM Lens") is embedded in every build — the `ui-*` and
  # plain portable assets are byte-identical — so `--ui=true` serves it at
  # http://localhost:9749 without a separate variant.
  #
  # Bumping: set `version`, then take the new hash from the release's
  # checksums.txt (`nix hash convert --hash-algo sha256 --to sri <hex>`).
  # Minor bumps often change the index format → every project does ONE full
  # reindex on first use (ADRs survive). The built-in `update` subcommand can't
  # work here (read-only store) — bump via nix instead.
  #
  # State lives outside the store and survives bumps: graph store + persisted
  # config (`auto_index`, `ui`, port) in ~/.cache/codebase-memory-mcp. Indexes
  # are per-host — a fresh host needs `index_repository` (or a copied cache).
  version = "0.13.0";

  assets = {
    x86_64-linux = {
      name = "linux-amd64-portable";
      hash = "sha256-HV+qFaGduSN/xcy6WCD5yMCXueUAHijpnfevmGFMdoE=";
    };
  };

  asset = assets.${pkgs.stdenv.hostPlatform.system} or null;

  codebase-memory-mcp = pkgs.stdenvNoCC.mkDerivation {
    pname = "codebase-memory-mcp";
    inherit version;
    src = pkgs.fetchurl {
      url = "https://github.com/DeusData/codebase-memory-mcp/releases/download/v${version}/codebase-memory-mcp-${asset.name}.tar.gz";
      inherit (asset) hash;
    };
    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;
    dontStrip = true; # upstream ships it stripped + static
    installPhase = ''
      runHook preInstall
      install -Dm755 codebase-memory-mcp $out/bin/codebase-memory-mcp
      install -Dm644 LICENSE $out/share/licenses/codebase-memory-mcp/LICENSE
      runHook postInstall
    '';
    meta = {
      description = "Code-intelligence knowledge graph MCP server";
      homepage = "https://github.com/DeusData/codebase-memory-mcp";
      license = lib.licenses.mit;
      mainProgram = "codebase-memory-mcp";
      platforms = builtins.attrNames assets;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    };
  };

  # Wrapper (serena-style) so only `command` is needed in extraMcpServers.
  cbmWrapper = pkgs.writeShellApplication {
    name = "mcp-codebase-memory-mcp";
    text = ''
      # Persist server stderr (panics/errors) — Claude Code discards the MCP
      # subprocess's stderr, so silent crashes leave no trace. Tee to a log while
      # still forwarding to fd 2 so Claude's transport sees it unchanged.
      mkdir -p "$HOME/.cache/codebase-memory-mcp"
      exec ${lib.getExe codebase-memory-mcp} --ui=true "$@" \
        2> >(tee -a "$HOME/.cache/codebase-memory-mcp/server.log" >&2)
    '';
  };
in
  lib.mkIf (asset != null) {
    # CLI on PATH for `config set auto_index true`, `daemon start|status`,
    # `cli <tool>` etc. Do NOT run its `install` subcommand — it rewrites agent
    # configs (~/.claude.json etc.) that nix / claude-kit own.
    home.packages = [codebase-memory-mcp];

    # Registered via the local.extraMcpServers side-channel (same pattern as
    # oracle-sqlcl-mcp.nix / serena-mcp.nix). optional = true keeps it out of the
    # global wiring; opt in per-project via claude-kit.nix:mcp = [ "codebase-memory-mcp" ].
    local.extraMcpServers.codebase-memory-mcp = {
      command = lib.getExe cbmWrapper;
      optional = true;
    };
  }
