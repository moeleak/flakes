# Packages for lp4a that nixpkgs cannot cross-compile, built for riscv64
# itself: on Lab, where riscv64 programs run under QEMU (boot.binfmt in
# hosts/x86_64-linux/biuh-lab). This is nixpkgs as the board evaluates it, so
# what the board has built itself is not built again, except for test suites:
# under QEMU a program takes some ten times as long, and tests that measure
# time fail.
nixpkgs:
import nixpkgs {
  system = "riscv64-linux";
  config = { };
  overlays = [
    (_: prev: {
      # GHC before 9.12 compiles for riscv64 through LLVM 20. Two of its
      # 65000 tests failed, both of lit's own timeouts (googletest-timeout.py
      # and max-time.py), six hours into the build. LLVM 21, which the GHC
      # that nixpkgs starts from compiles through, passed them.
      llvmPackages_20 = prev.llvmPackages_20.overrideScope (
        _: llvmPrev: {
          libllvm = llvmPrev.libllvm.overrideAttrs { doCheck = false; };
        }
      );

      # The Haskell packages that GHC's build system is made of.
      haskell = prev.haskell // {
        packageOverrides = _: haskellPrev: {
          mkDerivation = args: haskellPrev.mkDerivation (args // { doCheck = false; });
        };
      };
    })
  ];
}
