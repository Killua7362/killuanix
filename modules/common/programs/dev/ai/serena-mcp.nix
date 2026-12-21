{
  pkgs,
  lib,
  ...
}: let
  # oraios/serena — LSP-backed semantic code MCP. Unlike Claude Code's native
  # LSP (passive diagnostics only), Serena exposes symbol tools the model can
  # CALL: find_symbol, find_referencing_symbols, go-to-definition, and
  # symbol-level edits (rename / insert / replace-body). Fills the gap the
  # `jdtls-lsp` plugin could not — callable type-exact navigation + editing.
  #
  # No PyPI release we pin here; upstream ships via git, run with uv's tool
  # runner: `uvx --from git+… serena start-mcp-server`. `--context ide-assistant`
  # is Serena's Claude-Code-optimised toolset; `--project-from-cwd` scopes it to
  # the dir Claude Code launches the server in (= the project root).
  #
  # Java uses Serena's **upstream-jdtls mode** (activated when both `jdtls_path`
  # and `lombok_path` are set) with the nixpkgs jdtls + lombok, so nothing is
  # downloaded (no ~500MB vscode-java VSIX) and no per-host mason install is
  # needed. jdtls needs JDK 21+ to *run*; it still compiles/indexes older
  # targets (Java 8 ATG code) via the project's own source/target level, so the
  # runtime JDK (pkgs.jdk25) can be newer than the code.
  #
  # Where the paths go: Serena reads `ls_specific_settings` from the global
  # ~/.serena/serena_config.yml, then shallow-merges each project's
  # `.serena/project.yml` on top **per language key** — a project that defines
  # its own `java:` block replaces these defaults entirely (it must then set
  # jdtls_path + lombok_path itself, or Serena falls back to the VSIX download).
  # The global file can't be a HM-managed symlink: Serena rewrites it (project
  # list, auth secret, migrations, chmod 0600). So the wrapper sets just the two
  # nix-owned keys in it via yq at every launch, writing only when they differ
  # (store paths change on nixpkgs bumps). Comments + all other keys survive.
  jdtlsPath = "${pkgs.jdt-language-server}/share/java/jdtls"; # plugins/ + config_linux/
  lombokPath = "${pkgs.lombok}/share/java/lombok.jar";

  serenaWrapper = pkgs.writeShellApplication {
    name = "mcp-serena";
    runtimeInputs = [pkgs.uv pkgs.yq-go];
    text = ''
      export UV_CACHE_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/mcp-uvx/uv-cache"
      export UV_PYTHON=${pkgs.python3.interpreter}
      export UV_PYTHON_DOWNLOADS=never
      mkdir -p "$UV_CACHE_DIR"

      # JDK 25 runtime for jdtls — same pkgs.jdk25 the shells / programs.java
      # use, via nix so it exists on every host. A project.yml java_home wins.
      export JAVA_HOME="${pkgs.jdk25.home}"

      # Point the global Java settings at the nixpkgs jdtls + lombok (see the
      # comment at the top of serena-mcp.nix for why this isn't a HM file).
      serena_home="''${SERENA_HOME:-$HOME/.serena}"
      cfg="$serena_home/serena_config.yml"
      export SERENA_JDTLS_PATH="${jdtlsPath}"
      export SERENA_LOMBOK_PATH="${lombokPath}"
      if [ ! -e "$cfg" ]; then
        # Minimal seed — `projects` is the only key Serena requires; it fills
        # in every other default (and saves them) on its first load.
        mkdir -p "$serena_home"
        printf 'projects: []\n' > "$cfg"
        chmod 600 "$cfg"
      fi
      cur_jdtls=$(yq '.ls_specific_settings.java.jdtls_path // ""' "$cfg")
      cur_lombok=$(yq '.ls_specific_settings.java.lombok_path // ""' "$cfg")
      if [ "$cur_jdtls" != "$SERENA_JDTLS_PATH" ] || [ "$cur_lombok" != "$SERENA_LOMBOK_PATH" ]; then
        yq -i '
          .ls_specific_settings.java.jdtls_path = strenv(SERENA_JDTLS_PATH) |
          .ls_specific_settings.java.lombok_path = strenv(SERENA_LOMBOK_PATH)
        ' "$cfg"
      fi
      unset SERENA_JDTLS_PATH SERENA_LOMBOK_PATH

      exec uvx --from serena-agent \
        serena start-mcp-server \
        --context ide-assistant \
        --project-from-cwd "$@"
    '';
  };
in {
  # Registered via the `local.extraMcpServers` side-channel (same pattern as
  # oracle-sqlcl-mcp.nix / kindly-web-search.nix). `optional = true` keeps it
  # out of the global mcpServers wiring; opt in per-project via
  #   claude-kit.nix:mcp = [ "serena" ];
  # then `claude-kit project sync` mirrors it into ./.mcp.json.
  #
  # Per-project: a `.serena/project.yml` with `languages: [ java ]` is enough —
  # jdtls/lombok/JDK come from the wrapper. Only add an
  # `ls_specific_settings.java` block to override them (and then set
  # jdtls_path + lombok_path there too — the per-language merge is shallow).
  local.extraMcpServers.serena = {
    command = lib.getExe serenaWrapper;
    optional = true;
  };
}
