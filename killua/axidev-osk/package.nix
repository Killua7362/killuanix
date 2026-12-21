# Axidev OSK — Lua-configured PySide6 on-screen keyboard that types through
# /dev/uinput (axidev-io native extension). Not in nixpkgs; built from the
# upstream repos pinned below. Local patch (./patches/touch-input.patch) adds
# multi-touch key holding and a space-bar trackpad — see ./CLAUDE.md.
{
  lib,
  python3Packages,
  fetchFromGitHub,
  pkg-config,
  libinput,
  systemdLibs,
  libxkbcommon,
  qt6,
  kdePackages,
}: let
  axidev-io-src = fetchFromGitHub {
    owner = "axide-dev";
    repo = "axidev-io";
    rev = "v0.7.9";
    hash = "sha256-QeGbCgLGjkghTlLnNTaHtyvaKABCKb59skDuDXcahw8=";
  };

  axidev-io = python3Packages.buildPythonPackage {
    pname = "axidev-io";
    version = "0.7.9";
    pyproject = true;
    src = fetchFromGitHub {
      owner = "axide-dev";
      repo = "axidev-io-python";
      rev = "v0.7.9";
      hash = "sha256-HAWtrNylPAB3DufEaM4ddgfumRbkqlGHrqIjDS8JenE=";
    };
    # The C library is a git submodule (SSH URL upstream) — drop it in place.
    postUnpack = ''
      rm -rf "$sourceRoot/vendor/axidev-io"
      cp -r ${axidev-io-src} "$sourceRoot/vendor/axidev-io"
      chmod -R u+w "$sourceRoot/vendor/axidev-io"
    '';
    build-system = [python3Packages.setuptools python3Packages.wheel];
    nativeBuildInputs = [pkg-config];
    buildInputs = [libinput systemdLibs libxkbcommon];
    pythonImportsCheck = ["axidev_io"];
  };
in
  python3Packages.buildPythonApplication {
    pname = "axidev-osk";
    version = "0.21.0-unstable-2026-12-18";
    pyproject = true;

    src = fetchFromGitHub {
      owner = "axide-dev";
      repo = "axidev-osk";
      rev = "a7b4b8e48e5e0b6870d7d0f14456a4b79d5c4146";
      hash = "sha256-hjbCx/xilqfYcPnnp3lMqAdVoryDvARP9Gd0TLIoaFU=";
    };

    # touch-input: multi-touch (each finger holds its own key) + space-bar
    # trackpad. dock: AXIDEV_OSK_DOCK=bottom pins the keyboard full-width to
    # the bottom edge with an exclusive zone (wvkbd-style). See ./CLAUDE.md.
    patches = [./patches/touch-input.patch ./patches/dock.patch];

    build-system = [python3Packages.setuptools];
    nativeBuildInputs = [qt6.wrapQtAppsHook];
    buildInputs = [qt6.qtbase qt6.qtwayland kdePackages.layer-shell-qt];
    dependencies = [python3Packages.pyside6 python3Packages.lupa axidev-io];

    # PySide6's own pin (>=6.7,<7) is fine; nixpkgs ships 6.12.
    pythonRelaxDeps = ["PySide6" "lupa"];

    # Python entry points aren't ELF: let makeWrapper carry the Qt env
    # (QT_PLUGIN_PATH incl. layer-shell-qt's wayland-shell-integration plugin).
    dontWrapQtApps = true;
    preFixup = ''
      makeWrapperArgs+=("''${qtWrapperArgs[@]}")
    '';

    pythonImportsCheck = ["axidev_osk"];

    meta = {
      description = "Lua-configurable on-screen keyboard (uinput, layer-shell)";
      homepage = "https://github.com/axide-dev/axidev-osk";
      license = lib.licenses.gpl3Only;
      mainProgram = "axidev-osk";
      platforms = lib.platforms.linux;
    };
  }
