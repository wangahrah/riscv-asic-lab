#!/usr/bin/env bash
# Print the pinned toolchain versions. Run inside the flake devShell
# (`make versions` enters it for you when needed).
set -u

show() { # label, command...
  local label="$1"; shift
  local out
  out="$("$@" 2>&1 | grep -m1 .)" || true
  printf '%-28s %s\n' "$label" "${out:-MISSING}"
}

show "librelane"        librelane --version
show "openroad"         openroad -version
show "opensta (sta)"    sta -version
show "yosys"            yosys -V
show "verilator"        verilator --version
show "klayout"          klayout -v
show "magic"            bash -c 'timeout 5 magic -dnull -noconsole </dev/null'
show "netgen"           bash -c 'timeout 5 netgen -noconsole </dev/null'
show "ciel (PDK fetch)" ciel --version
show "nextpnr-ecp5"     nextpnr-ecp5 --version
show "fujprog"          fujprog --version
show "nextpnr-ice40"    nextpnr-ice40 --version
show "iverilog"         iverilog -V
show "surfer"           surfer --version
show "riscv32-none-elf-gcc" riscv32-none-elf-gcc --version
