<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This project implements a 24-hour **HH:MM:SS digital clock** as a small integrated system on the Tiny Tapeout SKY130 platform. It is built from several cooperating blocks in `src/project.v`:

- `clk_div`: divides the 50 MHz on-chip clock into a 1 Hz enable (`ce_1hz`) and a ~1 kHz scan enable (`ce_scan`).
- `key_debounce`: two-stage synchronizer plus stable-level debounce, producing a one-cycle rising-edge pulse for each button.
- `cnt60` / `cnt24`: BCD mod-60 counters for seconds/minutes and a BCD mod-24 counter for hours, with carry outputs.
- `seg7_decoder`: BCD to common-cathode 7-segment code (active high).
- `scan_mux`: 6-digit time-multiplexed dynamic scan, setting-mode blinking and `HH.MM.SS` decimal points.
- `set_fsm`: `NORMAL -> SET_HOUR -> SET_MIN -> NORMAL` mode controller; the time base is paused while setting and the selected hour/minute is incremented by the `up` key.

The fixed Tiny Tapeout top-level interface is used. The dedicated inputs are:

- `ui_in[0]` = `mode`: cycles the operating mode (`NORMAL -> SET_HOUR -> SET_MIN -> NORMAL`).
- `ui_in[1]` = `up`: increments the hour in `SET_HOUR` or the minute in `SET_MIN`.
- `ui_in[2]` = `clear`: synchronous reset of HH:MM:SS to `00:00:00`.
- `ui_in[7:3]` are unused and tied to 0.

The dedicated outputs are:

- `uo_out[7:0]` = `seg[7:0]`: 7-segment segments `a..g` plus decimal point `dp`, active high.
- `uio_out[5:0]` = `dig[5:0]`: six one-hot digit selects (active high), driven as outputs (`uio_oe[5:0] = 1`).
- `uio_out[7:6]` and `uio_oe[7:6]` are unused.

In normal mode the seconds counter advances on each 1 Hz tick; its carry advances minutes and the minute carry advances hours. In a setting mode the time base is paused, the selected hour/minute pair blinks, and each `up` press increments that counter with wrap-around (hour 23 -> 00, minute 59 -> 00). The six digits are scanned continuously so that a 6-digit common-cathode display shows `HH.MM.SS`.

The RTL is synthesized with Yosys to the SkyWater SKY130 HD standard-cell library, placed and routed with OpenROAD/OpenLane, and verified with Magic DRC, KLayout checks and Netgen LVS.

## How to test

1. Open the Tiny Tapeout board / web test interface and connect the clock and reset.
2. Pulse `rst_n` low and release it: the internal time resets to `00:00:00` and `uio_oe` drives `dig[5:0]` as outputs.
3. In `NORMAL` mode the seconds advance once per second; after 60 seconds the minutes increment and seconds wrap to 00, and after 60 minutes the hours increment.
4. Press `mode` (`ui_in[0] = 1` pulse): the design enters `SET_HOUR`; the hour pair blinks and the time base pauses. Each `up` pulse (`ui_in[1]`) increments the hour, wrapping 23 -> 00.
5. Press `mode` again to enter `SET_MIN`; the minute pair blinks and `up` increments minutes, wrapping 59 -> 00. Press `mode` once more to return to `NORMAL`.
6. Press `clear` (`ui_in[2]`) to synchronously reset HH:MM:SS to `00:00:00`.
7. Connect a 6-digit common-cathode 7-segment display: `seg[7:0]` to the segment lines (with current-limiting resistors) and `dig[5:0]` to the digit common enables (active high, via suitable drivers). The decimal points on the units digits show `HH.MM.SS`.

The same behavior is covered by a cocotb testbench (`test/test.py`) with seven self-checking tests: `test_reset`, `test_timebase_60s`, `test_scan_dig_onehot`, `test_seg_code_zero`, `test_set_hour_wrap`, `test_set_min_clear_wrap` and `test_back_to_normal`. The RTL simulation uses small divider/debounce parameters overridden in `test/tb.v`; the gate-level test only runs the reset/IO check because the internal RTL hierarchy is not present in the synthesized netlist.

## External hardware

A 6-digit common-cathode 7-segment display is optional for physical demonstration. Segment lines connect to `uo_out[7:0]` and digit selects to `uio_out[5:0]`; the exact digit-enable polarity and driver topology depend on the chosen display module and board. The design itself is fully verifiable in simulation and through the online GDS viewer without external hardware.
