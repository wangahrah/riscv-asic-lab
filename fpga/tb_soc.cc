// Verilator harness for picorv32_soc: prints IO chars as they happen,
// exits 0 when the firmware writes the finish value, 3 on timeout.
#include "Vpicorv32_soc.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>

int main(int argc, char **argv)
{
    Verilated::commandArgs(argc, argv);
    Vpicorv32_soc *top = new Vpicorv32_soc;

    const long MAX_CYCLES = 20000000L; // soc FSM adds latency vs rv-2 bench
    long cycles = 0;
    top->clk = 0;
    top->resetn = 0;
    while (!Verilated::gotFinish()) {
        if (cycles > 100) top->resetn = 1;
        top->clk = !top->clk;
        top->eval();
        if (top->clk) {
            cycles++;
            if (top->dbg_valid) {
                putchar(top->dbg_char);
                fflush(stdout);
            }
            if (top->done) {
                printf("\nDONE after %ld cycles\n", cycles);
                delete top;
                return 0;
            }
            if (cycles > MAX_CYCLES) {
                printf("\nTIMEOUT after %ld cycles\n", cycles);
                delete top;
                return 3;
            }
        }
    }
    delete top;
    return 0;
}
