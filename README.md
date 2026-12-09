# RV32I Five-Stage Pipelined Processor

## 1. Project Overview
A documented, synthesizable 5-stage pipelined **RISC-V (RV32I)** processor (`IF -> ID -> EX -> MEM -> WB`) with full data forwarding, load-use hazard stalling, branch/jump pipeline flushing, and an independent Golden Instruction Set Simulator (ISS) scoreboard.

## 2. Problem Statement
Pipelining RV32I instructions introduces Read-After-Write (RAW) data hazards, load-use dependencies that cannot be resolved by forwarding alone, and control hazards on taken branches and jumps.

## 3. Architecture
- **IF (`pc`, `imem_addr`):** Fetches 32-bit instructions and updates `PC` (`pc + 4` or `ex_target_pc` on taken branch/jump).
- **ID (`rv32i_control`, `rv32i_imm_gen`, `rv32i_regfile`):** Decodes opcodes, generates `I/S/B/U/J` immediates, and reads `rs1`/`rs2` with WB-to-ID write-first bypass.
- **EX (`rv32i_alu`, `rv32i_hazard_unit`):** Applies `EX->EX` and `MEM->EX` forwarding, evaluates ALU operations and branch conditions, and computes branch/jump targets.
- **MEM & WB:** Performs word data-memory accesses (`LW`/`SW`) and retires instructions with verification commit ports (`wb_valid`, `wb_pc`, `wb_rd`, `wb_wdata`).

## 4. Block Diagram

```mermaid
flowchart LR
    IF["IF (PC & IMEM)"] --> ID["ID (Decode, ImmGen, RegFile)"]
    ID --> EX["EX (ALU, Branch Comp, Fwd Mux)"]
    EX --> MEM["MEM (DMEM Read/Write)"]
    MEM --> WB["WB (Writeback & Retire)"]
    MEM -->|"EX->EX Forward"| EX
    WB -->|"MEM->EX Forward"| EX
    EX -->|"Load-Use Stall / Branch Flush"| ID
```

## 5. RTL Module Descriptions
- `rtl/rv32i_core.v` — Top-level 5-stage pipeline and commit interface.
- `rtl/rv32i_control.v` — Opcode/funct3/funct7 decoder.
- `rtl/rv32i_alu.v` — 32-bit RV32I ALU.
- `rtl/rv32i_imm_gen.v` — Sign-extended immediate generator.
- `rtl/rv32i_regfile.v` — 32×32-bit register file (`x0` hardwired to `0`).
- `rtl/rv32i_hazard_unit.v` — Forwarding, load-use stall, and flush controller.

## 6. Design Methodology
- Modular RTL decomposition, synchronous pipeline registers, active-low reset (`rst_n`), and Verilator `-Wall` clean coding.

## 7. Verification Methodology
- Cycle-by-cycle architectural comparison: on every `wb_valid` retirement, `tb/rv32i_tb.sv` steps an independent Golden RV32I ISS (`iss_step_and_check`) and checks `wb_pc`, `wb_reg_write`, `wb_rd`, and `wb_wdata`.

## 8. Test Scenarios
- Directed ALU, `LUI`, `AUIPC`, `SW`/`LW` load-use stall, `EX->EX` and `MEM->EX` forwarding, `BEQ`/`BNE` branch flush, `JAL` jump flush, plus 40 randomized R/I-type instructions.

## 9. Simulation Instructions

```bash
verilator --lint-only -Wall -Irtl rtl/rv32i_core.v
iverilog -g2012 -Wall -o sim_rv32i.vvp rtl/*.v tb/rv32i_tb.sv && vvp sim_rv32i.vvp
```

## 10. Actual Results
- **Verilator Lint:** 0 warnings/errors across all 6 RTL modules.
- **Simulation:** `ALL RV32I PIPELINED TESTS PASSED` (directed hazard/branch/jump + 40 randomized instructions matched Golden ISS).

## Simulation Waveforms

![RV32I 5-Stage Pipeline Execution Waveform](docs/waveforms/riscv32i_pipeline_execution.png)

*Captured from genuine Icarus Verilog simulation (`rv32i_tb.vcd`, `20.0–180.0 ns` window):*
- **Pipeline Progression:** `pc` advances through `0x0 → 0x4 → 0x8 → 0xC → 0x10 → 0x14 → 0x18` as `id_pc`, `ex_pc`, and `wb_pc` follow stage-by-stage, retiring results on `wb_valid` / `wb_rd` / `wb_wdata`.
- **Forwarding & Load-Use Stall:** `fwd_a` and `fwd_b` resolve EX→EX (`0x2`) and MEM→EX (`0x1`) RAW hazards, while `stall_if` (`85–95 ns`) holds `pc` on the load-use dependency (`LW` → `ADDI`).
- **Branch Flush:** Taken `BEQ` at `0x18` asserts `flush_id` and `flush_ex` (`115–125 ns`), flushing the speculatively fetched `0x1C` instruction and redirecting `pc` to `0x20`.

## 11. Known Limitations
- Base RV32I word subset: privileged CSRs, `ECALL`/`EBREAK` traps, `FENCE`, and sub-word loads/stores (`LB`/`LH`/`SB`/`SH`) are out of scope.

## 12. Future Improvements
- Add byte/halfword load/store masking (`LB`/`LH`/`SB`/`SH`) and `M`-extension multiplier/divider.

## 13. Tools and Versions
- **Verilator:** `5.032`
- **Icarus Verilog:** `-g2012 -Wall` (Ubuntu CI)

## 14. License
MIT — see [LICENSE](LICENSE).
