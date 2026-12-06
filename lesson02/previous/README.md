# Lesson 01 — AXI4-Lite Register Slave (simulation only)

## Scope
Pure Verilog-2005 AXI4-Lite slave and directed testbench. This is **not** a Zynq PS simulation and does not require a board.

Register map (byte addresses):

| Offset | Name | Access | Reset/value |
|---|---|---|---|
| 0x00 | CONTROL | RW | 0 |
| 0x04 | STATUS | RO | constant 1 (mock ready) |
| 0x08 | DATA | RW | 0 |

32-bit data bus, 8-bit address bus, byte strobes supported. Single outstanding write/read; AW and W buffered independently. Reserved writes ignored and reserved reads return zero with OKAY (simplified teaching policy). No accelerator attached yet.

## Run with Icarus Verilog
```bash
iverilog -g2012 -s tb_axi_lite_regs -o sim.vvp axi_lite_regs.v tb_axi_lite_regs.v
vvp sim.vvp
```
Expected final line: `ALL TESTS PASSED`. Open `wave.vcd` in GTKWave.

## Run with Vivado XSim
From Vivado Tcl Console in this folder:
```tcl
xvlog axi_lite_regs.v tb_axi_lite_regs.v
xelab tb_axi_lite_regs -s tb_sim
xsim tb_sim -runall
```
The testbench creates `wave.vcd` where the simulator runs. Use `xsim tb_sim -gui` for waveform inspection if desired.

## Checkpoints
- Observe VALID && READY on AW/W/AR channels.
- Check write response BVALID/BREADY and read response RVALID/RREADY.
- Check WSTRB byte masking: 0x12345678 -> 0x1234AB78.
- Verify STATUS ignores writes.

## Challenges
1. Send AW and W in different cycles and both arrival orders.
2. Hold BREADY/RREADY low for 5 cycles and assert payload remains stable.
3. Return SLVERR for unaligned or unmapped addresses (document behavior).
4. Add an AXI-controlled `start` bit and `done` status in Lesson 02.

## Limits
This is a directed testbench, not protocol compliance certification. It does not cover all backpressure, concurrent traffic, reset-during-transaction, or illegal-address corner cases. Do not claim hardware validation or complete AXI compliance.
