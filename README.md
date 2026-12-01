# 6-digit Digital Clock with Setting FSM (Tiny Tapeout SKY130)

A 24-hour **HH:MM:SS digital clock** implemented as a small integrated system on the Tiny Tapeout SKY130 platform: clock divider, BCD counters, key debounce, setting FSM, 7-segment decoder and 6-digit dynamic scan.

- Top module: `tt_um_clock_sujin629`
- PDK: SkyWater SKY130A (`sky130_fd_sc_hd`)
- Tile: `1x1`
- Author: SUJIN629

## Pinout

| Pin | Direction | Function |
|---|---|---|
| `ui_in[0]` | in | `mode`: NORMAL -> SET_HOUR -> SET_MIN -> NORMAL |
| `ui_in[1]` | in | `up`: increment hour/minute while setting |
| `ui_in[2]` | in | `clear`: reset HH:MM:SS to 00:00:00 |
| `uo_out[7:0]` | out | `seg[7:0]` 7-segment segments a..g + dp (active high) |
| `uio_out[5:0]` | out | `dig[5:0]` six one-hot digit selects (active high) |
| `uio_oe[5:0]` | out enable | `1` for digit selects |

## Files

- `src/project.v` — all RTL blocks and the top module.
- `info.yaml` — Tiny Tapeout project metadata and pinout.
- `test/tb.v` — cocotb wrapper (RTL parameter overrides; GL_TEST guard).
- `test/test.py` — seven cocotb system tests.
- `test/Makefile` — RTL / gate-level cocotb build (Tiny Tapeout standard).
- `docs/info.md` — generated datasheet / how it works and how to test.

## Local simulation

Requires Icarus Verilog and cocotb 2.1.0:

```bash
cd test
make clean
make
```

A standalone Icarus self-check bench is also provided at `tb/tb_clock.v`:

```bash
iverilog -g2012 -s tb_clock -o sim_clock.vvp src/project.v tb/tb_clock.v
vvp sim_clock.vvp
```

## CI

Pushing to `main` triggers the Tiny Tapeout GitHub Actions:

- `test`: RTL cocotb tests.
- `docs`: build the datasheet.
- `gds`: synthesize, place & route, precheck, gate-level test and online viewer.

See `docs/info.md` for the full functional description and external hardware notes.
