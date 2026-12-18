# Jupyter MCP stack — two cooperating servers:
#
#   jupyter-env  — local custom MCP. Owns Python env provisioning (uv-managed
#                  venvs registered as ipykernels) and the JupyterLab process
#                  lifecycle. Source under packages/jupyter-env-mcp/.
#
#   jupyter      — datalayer/jupyter-mcp-server upstream (git-pinned). Reads/
#                  writes/executes notebook cells in the running JupyterLab.
#                  Reads JUPYTER_URL / JUPYTER_TOKEN from the runtime config
#                  file (~/.cache/jupyter-mcp/server.json) that jupyter-env's
#                  start_jupyter tool writes.
#
# Both are registered directly here (outside mcp-servers.nix) because the
# pair shares lifecycle wiring that the registry's catalog/git-source schema
# doesn't model — same precedent as kindly-web-search.nix.
#
# To bump datalayer rev:
#   git ls-remote https://github.com/datalayer/jupyter-mcp-server HEAD
#   nix-prefetch-github datalayer jupyter-mcp-server --rev <sha>
{
  pkgs,
  lib,
  inputs,
  ...
}: let
  jupyter-env-mcp = import ../../../../../packages/jupyter-env-mcp/package.nix {
    inherit pkgs;
    inherit (pkgs) lib;
    inherit (inputs) uv2nix pyproject-nix pyproject-build-systems;
  };

  datalayerSrc = pkgs.fetchFromGitHub {
    owner = "datalayer";
    repo = "jupyter-mcp-server";
    rev = "205215c2be5390e40ba99b93ff726bf14c5ff32c"; # 2026-12-16 HEAD
    hash = "sha256-2S8WFlZ2ZYDVuHrOR4jytZeT33y6mIIwdY4UJq8gRYU=";
  };

  # Key the writable workdir on the store-path hash, so rev bumps invalidate
  # the cached venv (same pattern as mkGitServer in claude.nix).
  srcKey = builtins.substring 0 12 (baseNameOf "${datalayerSrc}");

  # Wrapper for the upstream datalayer server. Sources JUPYTER_URL/TOKEN from
  # the runtime config jupyter-env writes. uv resolves deps into a writable
  # cache dir on first run.
  #
  # Claude Code spawns every MCP server at startup, before anyone can call
  # `jupyter-env.start_jupyter` to materialise the runtime config. If we exit
  # on missing config the server is marked failed and never recovers. Boot
  # with placeholders instead so tools register; calls fail later if Jupyter
  # still isn't running by tool-invocation time.
  jupyter-mcp-wrapper = pkgs.writeShellApplication {
    name = "mcp-jupyter";
    runtimeInputs = with pkgs; [uv jq];
    text = ''
      cfg="''${XDG_CACHE_HOME:-$HOME/.cache}/jupyter-mcp/server.json"
      if [ -f "$cfg" ]; then
        JUPYTER_URL="$(jq -r .url "$cfg")"
        JUPYTER_TOKEN="$(jq -r .token "$cfg")"
      else
        JUPYTER_URL="http://127.0.0.1:0"
        JUPYTER_TOKEN="pending-start_jupyter"
      fi
      export JUPYTER_URL JUPYTER_TOKEN
      export UV_PYTHON=${pkgs.python3.interpreter}
      export UV_PYTHON_DOWNLOADS=never

      workdir="''${XDG_CACHE_HOME:-$HOME/.cache}/mcp-servers/jupyter-${srcKey}"
      if [ ! -e "$workdir/.ready" ]; then
        mkdir -p "$workdir"
        cp -rL --no-preserve=mode,ownership "${datalayerSrc}/." "$workdir/"
        touch "$workdir/.ready"
      fi
      cd "$workdir"
      # Console script renamed upstream (jupyter-mcp-server -> jupyter-mcp);
      # bare invocation = stdio transport, reads JUPYTER_URL / JUPYTER_TOKEN.
      exec uv run jupyter-mcp "$@"
    '';
  };

  # JupyterLab bundled with jupyter-collaboration (RTC) and a curated set of
  # extensions. RTC is required so the Datalayer `jupyter` MCP's on-disk
  # notebook edits propagate to any open browser tab live — without collab,
  # the frontend only picks up changes on reload.
  jupyterlab-rtc = pkgs.python3.withPackages (ps: [
    ps.jupyterlab
    # jupyter-collaboration's checkPhase fails under nixpkgs 70ce234: its tests
    # call `UndoManager(doc=...)` but the bundled pycrdt dropped that kwarg
    # (upstream API drift) → 32 test failures. Runtime is unaffected; skip the
    # stale tests. Drop the override once nixpkgs fixes the test suite.
    (ps.jupyter-collaboration.overridePythonAttrs (_: {doCheck = false;}))
    ps.ipykernel
    ps.jupyterlab-lsp
    ps.python-lsp-server
  ]);

  # Dir containing overrides.json (dark theme + 60s autosave). LabApp reads
  # this directly from `app_settings_dir`, which we redirect via the config
  # file below — can't use $JUPYTERLAB_DIR because the nixpkgs jupyter-lab
  # wrapper force-exports it to its own store path, clobbering anything we
  # set.
  jupyterlab-settings-dir = pkgs.writeTextFile {
    name = "jupyterlab-settings-dir";
    destination = "/overrides.json";
    text = builtins.toJSON {
      "@jupyterlab/apputils-extension:themes" = {
        theme = "JupyterLab Dark";
      };
      "@jupyterlab/docmanager-extension:plugin" = {
        autosave = true;
        autosaveInterval = 60;
      };
    };
  };

  # jupyter_lab_config.py pointing LabApp.app_settings_dir at the overrides
  # dir. Placed in a dir exposed via $JUPYTER_CONFIG_PATH so jupyter_core
  # discovers it at startup.
  jupyterlab-config-dir = pkgs.writeTextFile {
    name = "jupyterlab-config-dir";
    destination = "/jupyter_lab_config.py";
    text = ''
      c.LabApp.app_settings_dir = "${jupyterlab-settings-dir}"
    '';
  };

  # Wrapper for jupyter-env: ensures uv (env provisioning), jupyter (lab
  # launch + kernelspec mgmt, with RTC), and xdg-open (browser) are on PATH.
  # JUPYTER_CONFIG_PATH lets jupyter_core pick up our lab config so the dark
  # theme and autosave defaults apply to every lab instance.
  jupyter-env-wrapper = pkgs.writeShellApplication {
    name = "mcp-jupyter-env";
    runtimeInputs = [pkgs.uv jupyterlab-rtc pkgs.xdg-utils];
    text = ''
      # create_env defaults to this interpreter (no per-env Python pin).
      export UV_PYTHON=${pkgs.python3.interpreter}
      export UV_PYTHON_DOWNLOADS=never
      export JUPYTER_CONFIG_PATH="${jupyterlab-config-dir}''${JUPYTER_CONFIG_PATH:+:$JUPYTER_CONFIG_PATH}"
      exec ${jupyter-env-mcp}/bin/jupyter-env-mcp "$@"
    '';
  };
in {
  # Routed through claude.nix's `local.extraMcpServers` side-channel so the
  # `optional = true` flag gates both global wiring and the all-mcp-servers.json
  # catalog the same way registry-defined servers are gated.
  local.extraMcpServers = {
    jupyter-env = {
      command = lib.getExe jupyter-env-wrapper;
      optional = true;
    };
    jupyter = {
      command = lib.getExe jupyter-mcp-wrapper;
      optional = true;
    };
  };
}
