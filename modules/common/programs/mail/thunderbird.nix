{
  pkgs,
  lib,
  ...
}: let
  buildXpi = pkgs.nur.repos.rycee.firefox-addons.buildFirefoxXpiAddon;

  tbAddons = {
    thunderbird-conversations = buildXpi {
      pname = "thunderbird-conversations";
      version = "4.3.18";
      addonId = "gconversation@xulforum.org";
      url = "https://addons.thunderbird.net/thunderbird/downloads/file/1054602/thunderbird_conversations-4.3.18-tb.xpi";
      sha256 = "0h88sym36vjyipqxj2fn6mcz62vjs0id6wk0zyrqr8s3mdpvr8rl";
      meta = {};
    };

    filtaquilla = buildXpi {
      pname = "filtaquilla";
      version = "6.3.4";
      addonId = "filtaquilla@mesquilla.com";
      url = "https://addons.thunderbird.net/thunderbird/downloads/file/1057284/filtaquilla-6.3.4-tb.xpi";
      sha256 = "1icky22n5k7f42pblpx0jf96v6lryxni989p218ypz6cnig6ad3m";
      meta = {};
    };

    quicktext = buildXpi {
      pname = "quicktext";
      version = "7.0.3";
      addonId = "{8845E3B3-E8FB-40E2-95E9-EC40294818C4}";
      url = "https://addons.thunderbird.net/thunderbird/downloads/file/1055914/quicktext-7.0.3-tb.xpi";
      sha256 = "0b38ck9y63xx6z1zwl2wyqw1qz6n5xkfha39f8cpri57d59j36xg";
      meta = {};
    };

    mailmindr = buildXpi {
      pname = "mailmindr";
      version = "1.7.1";
      addonId = "mailmindr@arndissler.net";
      url = "https://addons.thunderbird.net/thunderbird/downloads/file/1031426/mailmindr-1.7.1-tb.xpi";
      sha256 = "16660j77d3pqlv8bi845b5fsnga8v781rd5dkx95j0iq27g6qwyr";
      meta = {};
    };

    send-later = buildXpi {
      pname = "send-later";
      version = "10.8.2";
      addonId = "sendlater3@kamens.us";
      url = "https://addons.thunderbird.net/thunderbird/downloads/file/1057142/send_later-10.8.2-tb.xpi";
      sha256 = "1baizsmamxf6ndrhzv9rb3id04w9240vp17w7rlw6zzblxr5lgw5";
      meta = {};
    };

    minimizetotray-reanimated = buildXpi {
      pname = "minimizetotray-reanimated";
      version = "1.4.11";
      addonId = "mintray-reanimated@ysard";
      url = "https://addons.thunderbird.net/thunderbird/downloads/file/1012680/minimizetotray_reanimated-1.4.11-sm+tb.xpi";
      sha256 = "159fsvsv58n6p1sl9vh2xas93qxaqpllq35psm4ca9nh8w7djs2c";
      meta = {};
    };

    removedupes = buildXpi {
      pname = "removedupes";
      version = "0.6.9";
      addonId = "{a300a000-5e21-4ee0-a115-9ec8f4eaa92b}";
      url = "https://addons.thunderbird.net/thunderbird/downloads/file/1054189/remove_duplicate_messages-0.6.9-tb.xpi";
      sha256 = "0s0rajrczzn4z7lhccladsac7s2wd5ch83qxsx6qb7p2a3yqqhm3";
      meta = {};
    };

    header-tools-lite = buildXpi {
      pname = "header-tools-lite";
      version = "2.5.4";
      addonId = "headerToolsLite@kaosmos.nnp";
      url = "https://addons.thunderbird.net/thunderbird/downloads/file/1051215/header_tools_lite-2.5.4-tb.xpi";
      sha256 = "0s21ljyc82wpxyihw1wmngrx92ay26ak1v2n983j4xz0hl9ibj4a";
      meta = {};
    };
  };
in {
  programs.thunderbird = {
    enable = lib.mkDefault (pkgs.stdenv.hostPlatform.isLinux || pkgs.stdenv.hostPlatform.isDarwin);

    profiles.default = {
      isDefault = true;

      extensions = builtins.attrValues tbAddons;

      settings = {
        "extensions.autoDisableScopes" = 0;
        "mail.pane_config.dynamic" = 2;
        "mailnews.default_sort_order" = 2;
        "mail.biff.alert.show_preview" = false;
        "privacy.donottrackheader.enabled" = true;
        "mail.compose.default_to_paragraph" = true;
        "mailnews.start_page.enabled" = false;
        "app.update.auto" = false;
      };
    };
  };
}
