# LicheePi 4A (RISC-V), cross-compiled on x86_64 and deployed with colmena.
# It is built from its own nixpkgs (the nixos-licheepi4a input), so it keeps
# its own nix settings; of the user's Home Manager environment it has fish's.
{
  inputs,
  lib,
  nixpkgs,
  ...
}:
{
  imports = [
    (inputs.nixos-licheepi4a + "/modules/licheepi4a.nix")
    (inputs.nixos-licheepi4a + "/modules/sd-image/sd-image-lp4a.nix")
    ./boot.nix
    ./keyd.nix
    ./packages.nix
    ./services.nix
    ./users.nix
  ];

  networking.hostName = "lp4a";
  nixpkgs.crossSystem.system = "riscv64-linux";

  my = {
    # systemd-networkd below instead of NetworkManager.
    system.network = null;
    # A DN42 node (lib/dn42.nix); it connects to an4 and as3, which wait for it.
    services.dn42.name = "lp4a";

    # Of the user's Home Manager environment (my.home), only fish's settings,
    # with its colors, starship, zoxide and fzf, as on the PC. The rest is
    # mostly packages, which would all be cross-compiled here.
    packages.cli = null;
    packages.dev = null;
    programs.direnv = null;
    programs.git = null;
    programs.pi = null;
    system.nix = null;
  };

  nix = {
    settings = {
      auto-optimise-store = true;
      builders-use-substitutes = true;
      experimental-features = [
        "nix-command"
        "flakes"
        "pipe-operators"
      ];
      # A native build takes days here (microfetch's, which needs LLVM and
      # rustc, has run since 2026-12-01), and a garbage collection such as
      # `nh clean all` keeps only what a root reaches: the result, not what
      # it was built with. With these it also keeps the outputs of the
      # derivations behind each root, so a root on a derivation, or on its
      # output, keeps its whole build. Such roots, made by hand, are in
      # /nix/var/nix/gcroots/lp4a-native; nh leaves them alone.
      keep-outputs = true;
      keep-derivations = true;
    };
    # `nix shell nixpkgs#...` and <nixpkgs> use the nixpkgs this system is built from
    registry.nixpkgs.flake = nixpkgs;
    nixPath = [ "/etc/nix/inputs" ];
  };
  environment.etc."nix/inputs/nixpkgs".source = "${nixpkgs}";

  # Headless: what licheepi4a.nix adds for a desktop stays out, as it is all
  # cross-compiled. Without graphics, no Mesa. fastfetch (which licheepi4a.nix
  # adds) is always built against EFL, ImageMagick, X11 and Wayland, and with
  # them GTK, GStreamer and PipeWire: here it is built with only what a
  # headless system has, and detects the rest as missing.
  hardware.graphics.enable = lib.mkForce false;
  nixpkgs.overlays = [
    (_: prev: {
      fastfetch = prev.fastfetch-unwrapped.overrideAttrs {
        buildInputs = with prev; [
          dbus
          libdrm
          libelf
          pcre2
          sqlite
          util-linux
          yyjson
          zlib
        ];
      };
    })
  ];

  time.timeZone = "Asia/Shanghai";
  services.timesyncd.enable = true;
  i18n.defaultLocale = "en_US.UTF-8";

  # Swap, compressed and in RAM, so that the eMMC gets none of it. A native
  # Nix build runs four linkers at once, and those of gcc take about 4 GiB
  # each, a little more than the 16 GiB there are: without swap the kernel
  # killed one of them.
  zramSwap = {
    enable = true;
    memoryPercent = 100;
  };

  networking = {
    useNetworkd = true;
    useDHCP = false;
    # Off, as my.system.network had it.
    firewall.enable = false;
    wireless.enable = true;
  };

  # Wired, or Wi-Fi through wpa_supplicant (networking.wireless), each with
  # DHCP and, though the DN42 node forwards, router advertisements. Either
  # one up is online.
  systemd.network = {
    wait-online.anyInterface = true;
    networks = {
      "30-end0" = {
        matchConfig.Name = "end0";
        networkConfig = {
          DHCP = "yes";
          IPv6AcceptRA = true;
        };
        linkConfig.RequiredForOnline = "routable";
      };
      "30-wlan" = {
        matchConfig.Type = "wlan";
        networkConfig = {
          DHCP = "yes";
          IPv6AcceptRA = true;
        };
        linkConfig.RequiredForOnline = "routable";
      };
    };
  };

  home-manager.backupFileExtension = "hm-backup";
}
