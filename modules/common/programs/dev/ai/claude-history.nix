{
  pkgs,
  lib,
  ...
}: let
  # raine/claude-history — terminal browser for past Claude Code (and Codex /
  # Pi / OMP) sessions: fuzzy search across every ~/.claude/projects/*.jsonl,
  # a viewer with message-to-message jumps (`]`/`J` next, `[`/`K` prev — the
  # same bracket idiom as LazyVim's `]b`/`]h`), resume/fork into Claude Code.
  #
  # Packaged from the upstream release tarball, NOT the repo's flake: the flake
  # is a local buildRustPackage (+ onnxruntime) on every bump — the same cost
  # that got rtk dropped. The tarball holds a glibc-dynamic ELF plus a bundled
  # ONNX Runtime (lib/libonnxruntime.so*, used only by semantic search, loaded
  # via dlopen). autoPatchelf fixes the interpreter/libstdc++ on NixOS and
  # ORT_DYLIB_PATH points the dlopen at the bundled copy (ORT versions must
  # match the binary, so don't swap in pkgs.onnxruntime).
  #
  # Viewer navigation keys are hard-coded upstream (the [keys] table in
  # ~/.config/claude-history/config.toml only covers resume/fork/rename/delete/
  # refresh), so no Colemak remap is possible — `[`/`]` are the layout-neutral
  # pair to use.
  #
  # Bumping: set `version`, then `nix hash file` each new tarball (or flip the
  # hashes to lib.fakeHash and copy the real ones from the build error). Don't
  # run its self-update — the store is read-only.
  version = "0.1.83";

  assets = {
    x86_64-linux = {
      name = "linux-amd64";
      hash = "sha256-Z4lARwByHBV3D2FuR5JRzP/3xbgoOuklFVAH9DyUEdo=";
      ortLib = "libonnxruntime.so";
    };
    aarch64-darwin = {
      name = "darwin-arm64";
      hash = "sha256-Nzl0AsBcaA322MHgoALl/2gVyOWkhp8ulC4Wxj7phwA=";
      ortLib = "libonnxruntime.dylib";
    };
  };

  asset = assets.${pkgs.stdenv.hostPlatform.system} or null;

  claude-history = pkgs.stdenv.mkDerivation {
    pname = "claude-history";
    inherit version;
    src = pkgs.fetchurl {
      url = "https://github.com/raine/claude-history/releases/download/v${version}/claude-history-${asset.name}.tar.gz";
      inherit (asset) hash;
    };
    sourceRoot = ".";
    nativeBuildInputs =
      [pkgs.makeWrapper]
      ++ lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.autoPatchelfHook;
    # libstdc++ / libgcc_s for the bundled libonnxruntime.
    buildInputs = lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.stdenv.cc.cc.lib;
    dontConfigure = true;
    dontBuild = true;
    dontStrip = true; # upstream ships it stripped
    installPhase = ''
      runHook preInstall
      mkdir -p $out/libexec/claude-history $out/bin
      cp -a claude-history lib $out/libexec/claude-history/
      makeWrapper $out/libexec/claude-history/claude-history $out/bin/claude-history \
        --set-default ORT_DYLIB_PATH $out/libexec/claude-history/lib/${asset.ortLib}
      runHook postInstall
    '';
    meta = {
      description = "Fuzzy-search and browse Claude Code conversation history from the terminal";
      homepage = "https://github.com/raine/claude-history";
      license = lib.licenses.mit;
      mainProgram = "claude-history";
      platforms = builtins.attrNames assets;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    };
  };
in
  lib.mkIf (asset != null) {
    home.packages = [claude-history];
  }
