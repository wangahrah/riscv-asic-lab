{
  description = "riscv-asic-lab: pinned open-source EDA env — LibreLane 3.1.1 devShell (OpenROAD/Yosys/OpenSTA/KLayout/Magic/Netgen/ciel) plus FPGA/sim extras and a bare-metal RISC-V GCC";

  inputs = {
    # Official LibreLane pin. Exact immutable release tag; flake.lock is
    # the reproducibility record. Its devShell is the ASIC toolchain.
    librelane.url = "github:librelane/librelane/3.1.1";
    # Only for the extras upstream's shell doesn't carry
    # (nextpnr, iverilog, surfer, RISC-V cross GCC).
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  # FOSSi binary cache for LibreLane's EDA tools. Without it, Nix builds
  # OpenROAD et al. from source (hours). Apply with --accept-flake-config
  # (the Makefile does) or trust it in your own nix.conf.
  nixConfig = {
    extra-substituters = [ "https://nix-cache.fossi-foundation.org" ];
    extra-trusted-public-keys = [
      "nix-cache.fossi-foundation.org:3+K59iFwXqKsL7BNu6Guy0v+uTlwsxYQxjspXzqLYQs="
    ];
    extra-experimental-features = "nix-command flakes";
  };

  outputs =
    { self, librelane, nixpkgs }:
    let
      forEachSystem = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
      ];

      riscvFor =
        pkgs:
        let
          # riscv32 (not 64): the rv64-none-elf GCC ships no RV32 multilibs,
          # so -march=rv32imc firmware fails to link (ELF64 libgcc picked).
          cross = pkgs.pkgsCross.riscv32-embedded;
        in
        [
          cross.buildPackages.gcc
          cross.buildPackages.binutils
        ];
    in
    {
      devShells = forEachSystem (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          upstream = librelane.devShells.${system}.default;
          extras = [
            pkgs.nextpnr
            pkgs.iverilog
            pkgs.surfer
            pkgs.fujprog # ULX3S programmer (rv-7 flashing; ecppack still TBD)
          ] ++ riscvFor pkgs;
        in
        {
          # Inherit LibreLane's whole shell (tools + env), add our extras.
          # (Upstream's shell derivation has no overrideAttrs in this
          # nixpkgs generation; inputsFrom is the supported composition.)
          default = pkgs.mkShell {
            inputsFrom = [ upstream ];
            packages = extras;
            shellHook = ''
              echo "riscv-asic-lab dev shell — run 'make versions' to print the pinned toolchain."
            '';
          };
        }
      );
    };
}
