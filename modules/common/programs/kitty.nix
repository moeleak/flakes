# Host-specific key bindings are set by the hosts (see their keyd.nix).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.my.programs.kitty;
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
in
{
  options.my.programs.kitty = lib.mkOption {
    type = lib.types.nullOr (lib.types.submodule { });
    default = if config.my.home != null && config.my.variant == "desktop" then { } else null;
  };

  config = lib.mkIf (cfg != null) {
    nixpkgs.overlays = [ (import ../../../overlays/kitty-circled-digits.nix) ];

    home-manager.users.${config.my.user} = {
      programs.kitty = {
        enable = true;
        font.name = "Maple Mono NF CN";
        font.size = if isLinux then 14 else 18;
        font.package = pkgs.maple-mono.NF-CN;
        settings = {
          macos_option_as_alt = true;
          # Match Fish and kitten's width calculations to the patched terminal.
          env = "KITTY_CIRCLED_DIGITS_WIDE=1";
          # Private-use glyphs in Kitty's bundled Nerd Fonts 3.5.0.
          symbol_map =
            (lib.concatStringsSep "," [
              "U+E000-U+E00A,U+E0A0-U+E0A3,U+E0B0-U+E0C8,U+E0CA"
              "U+E0CC-U+E0D2,U+E0D4,U+E0D6-U+E0D7,U+E200-U+E2A9,U+E300-U+E3E3"
              "U+E5FA-U+E6BB,U+E700-U+E8EF,U+EA60-U+EA88,U+EA8A-U+EA8C"
              "U+EA8F-U+EAC7,U+EAC9,U+EACC-U+EB09,U+EB0B-U+EB4E"
              "U+EB50-U+EC5E,U+EC60-U+EC84,U+ED00-U+EFCF,U+F000-U+F385"
              "U+F400-U+F533,U+F0001-U+F1AF0"
            ])
            + " Symbols Nerd Font Mono";
        };
        themeFile = "Nord";
      };
    };
  };
}
