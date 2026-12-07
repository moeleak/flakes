# A headless DN42 node now: the desktop, development and graphics tools are
# gone, as everything here is cross-compiled for riscv64 on x86_64 and they
# made it thousands of builds. GHC is the exception: it cannot be
# cross-compiled, so it comes from ./native.nix.
{ pkgs, nixpkgs, ... }:
let
  native = import ./native.nix nixpkgs;
in
{
  programs.starship.enable = true;
  programs.direnv.enable = true;

  environment.systemPackages = with pkgs; [
    # network
    mtr
    iperf3
    nmap
    ldns
    socat
    tcpdump
    wireguard-tools

    # system
    btop
    keyd
    e2fsprogs

    # archives
    zip
    xz
    unzip
    zstd
    gnutar

    # shell tools
    file
    which
    tree
    ripgrep
    gnused
    gawk

    # Haskell: 9.12 is the first GHC that generates riscv64 code itself, where
    # the default one (9.10) goes through LLVM.
    native.haskell.compiler.ghc912
  ];
}
