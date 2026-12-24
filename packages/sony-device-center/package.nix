# Sony Device Center — open-source companion for Sony WH/WF headphones over
# Bluetooth RFCOMM (reverse-engineered protocol V1 + V2). WH-1000XM5 is the
# maintainer's own device (verified). Ships:
#   sony-device-center  Qt6/QML GUI
#   sonyctl             CLI
#   sonyd               daemon (+ systemd user unit)
# Not in nixpkgs; built locally (no binary cache) on every nixpkgs bump.
{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  pkg-config,
  qt6,
  bluez,
  dbus,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "sony-device-center";
  version = "0.1.7";

  src = fetchFromGitHub {
    owner = "marconvcm";
    repo = "sony-device-center";
    rev = "v${finalAttrs.version}";
    hash = "sha256-UguKI94ICZJQ+Ns1YkDibQMMQiaFrcy5AoiCzea6J7I=";
  };

  postPatch = ''
    # Skip the legacy ImGui client (needs the imgui submodule + glfw/GL); the
    # top-level CMakeLists only adds it when Client/CMakeLists.txt exists.
    # Client/linux/ stays — sony-transport compiles its BlueZ sources.
    rm Client/CMakeLists.txt

    # Upstream silently builds WITHOUT Bluetooth when dbus/bluez aren't found
    # (QUIET lookups). Make them hard errors so a broken build can't ship a
    # GUI that never sees the headphones.
    substituteInPlace libs/sony-transport/CMakeLists.txt \
      --replace-fail 'find_package(DBus QUIET)' 'find_package(DBus REQUIRED)' \
      --replace-fail 'find_library(BLUETOOTH_LIB NAMES bluetooth)' \
                     'find_library(BLUETOOTH_LIB NAMES bluetooth REQUIRED)'

    substituteInPlace packaging/linux/sonyd.service \
      --replace-fail '/usr/bin/sonyd' "$out/bin/sonyd"
  '';

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    qt6.wrapQtAppsHook
  ];

  buildInputs = [
    qt6.qtbase
    qt6.qtdeclarative
    bluez
    dbus
  ];

  cmakeFlags = [
    (lib.cmakeBool "BUILD_TESTING" false)
    (lib.cmakeBool "SONY_REQUIRE_QT" true)
  ];

  meta = {
    description = "Open-source desktop companion (GUI, CLI, daemon) for Sony headphones and earbuds";
    homepage = "https://github.com/marconvcm/sony-device-center";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "sony-device-center";
  };
})
