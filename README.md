# RV32I Five-Stage Pipelined Processor

**Project 02 of the Advanced VLSI Engineering Portfolio 2027**

A documented, synthesizable 5-stage pipelined **RISC-V (RV32I)** processor (`IF -> ID -> EX -> MEM -> WB`) with full data forwarding, load-use hazard stalling, branch/jump pipeline flushing, and an independent Golden ISS verification environment.

## Unsupported ISA Features (Documented Scope)
- Privileged CSRs, `ECALL`/`EBREAK` traps, `FENCE`, and byte/halfword loads & stores (`LB`/`LH`/`SB`/`SH`) are out of scope for this base RV32I pipeline; `LW`/`SW` word accesses and all base RV32I ALU, `LUI`, `AUIPC`, `JAL`, `JALR`, and branch instructions are implemented.

## Running Simulation & Lint

```bash
verilator --lint-only -Wall -Irtl rtl/rv32i_core.v
iverilog -g2012 -Wall -o sim_rv32i.vvp rtl/*.v tb/rv32i_tb.sv && vvp sim_rv32i.vvp
```

## License
MIT — see [LICENSE](LICENSE).
