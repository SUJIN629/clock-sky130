# SPDX-FileCopyrightText: © 2026 SUJIN629
# SPDX-License-Identifier: Apache-2.0
#
# cocotb system tests for tt_um_clock_sujin629.
# RTL simulation uses small divider/debounce parameters (see test/tb.v).
# Gate-level simulation (GL_TEST) has no internal RTL hierarchy, so the
# time-base / setting cases are skipped there; only reset/IO checks run.

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer, RisingEdge


def is_rtl(dut):
    """True for RTL simulation (u_clk_div hierarchy exists), False for gate netlist."""
    try:
        _ = dut.u_clk_div
        return True
    except AttributeError:
        return False


async def reset(dut):
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await Timer(1, "us")


async def press(dut, bit, hold=20):
    """Drive one active-high key pulse on ui_in[bit]."""
    dut.ui_in.value = (1 << bit)
    await ClockCycles(dut.clk, hold)
    dut.ui_in.value = 0
    await ClockCycles(dut.clk, hold)


@cocotb.test()
async def test_reset(dut):
    """After reset: digit outputs enabled, time is 00:00:00 (RTL)."""
    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())
    await reset(dut)

    # uio_oe is a constant assign: dig[5:0] outputs, uio[7:6] unused.
    assert int(dut.uio_oe.value) == 0b00111111, \
        f"uio_oe={int(dut.uio_oe.value):08b}"

    if is_rtl(dut):
        assert int(dut.hr_tens.value) == 0 and int(dut.hr_units.value) == 0
        assert int(dut.min_tens.value) == 0 and int(dut.min_units.value) == 0
        assert int(dut.sec_tens.value) == 0 and int(dut.sec_units.value) == 0
        assert int(dut.set_hour.value) == 0 and int(dut.set_min.value) == 0
        assert int(dut.run_en.value) == 1


@cocotb.test()
async def test_timebase_60s(dut):
    """60 one-Hz ticks advance minutes by 1 and wrap seconds to 00 (RTL)."""
    if not is_rtl(dut):
        return
    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())
    await reset(dut)

    for _ in range(60):
        await RisingEdge(dut.ce_1hz)
    await ClockCycles(dut.clk, 3)
    await Timer(1, "us")

    assert int(dut.min_tens.value) == 0 and int(dut.min_units.value) == 1, \
        f"min={int(dut.min_tens.value)}{int(dut.min_units.value)}"
    assert int(dut.sec_tens.value) == 0 and int(dut.sec_units.value) == 0, \
        f"sec={int(dut.sec_tens.value)}{int(dut.sec_units.value)}"


@cocotb.test()
async def test_scan_dig_onehot(dut):
    """Dynamic scan drives exactly one digit select at a time (RTL)."""
    if not is_rtl(dut):
        return
    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())
    await reset(dut)

    await ClockCycles(dut.clk, 20)
    await Timer(1, "us")
    dig = int(dut.uio_out.value) & 0x3F
    assert dig != 0, "no digit selected"
    assert (dig & (dig - 1)) == 0, f"dig not one-hot: {dig:06b}"


@cocotb.test()
async def test_seg_code_zero(dut):
    """At reset all BCD digits are 0, so the segment code low bits are 0x3F (RTL)."""
    if not is_rtl(dut):
        return
    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())
    await reset(dut)

    await ClockCycles(dut.clk, 2)
    await Timer(1, "us")
    seg = int(dut.uo_out.value) & 0x7F
    assert seg == 0x3F, f"seg low bits={seg:02X}, expected 3F"


@cocotb.test()
async def test_set_hour_wrap(dut):
    """SET_HOUR: up increments hour and 24 wraps to 00; time base paused (RTL)."""
    if not is_rtl(dut):
        return
    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())
    await reset(dut)

    await press(dut, 0)  # mode -> SET_HOUR
    await ClockCycles(dut.clk, 5)
    assert int(dut.set_hour.value) == 1
    assert int(dut.run_en.value) == 0

    await press(dut, 1)  # up -> 01
    await ClockCycles(dut.clk, 5)
    assert int(dut.hr_units.value) == 1, f"hr_units={int(dut.hr_units.value)}"

    for _ in range(23):  # 01 + 23 = 24 -> wrap 00
        await press(dut, 1)
    await ClockCycles(dut.clk, 5)
    assert int(dut.hr_tens.value) == 0 and int(dut.hr_units.value) == 0, \
        f"hour={int(dut.hr_tens.value)}{int(dut.hr_units.value)}"


@cocotb.test()
async def test_set_min_clear_wrap(dut):
    """SET_MIN: clear resets all counters; 60 up presses wrap minutes to 00 (RTL)."""
    if not is_rtl(dut):
        return
    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())
    await reset(dut)

    await press(dut, 0)  # NORMAL -> SET_HOUR
    await press(dut, 0)  # SET_HOUR -> SET_MIN
    await ClockCycles(dut.clk, 5)
    assert int(dut.set_min.value) == 1

    await press(dut, 2)  # clear
    await ClockCycles(dut.clk, 5)
    assert int(dut.hr_tens.value) == 0 and int(dut.min_tens.value) == 0 \
        and int(dut.sec_tens.value) == 0

    for _ in range(60):  # 00 + 60 -> 60 mod 60 = 00
        await press(dut, 1)
    await ClockCycles(dut.clk, 5)
    assert int(dut.min_tens.value) == 0 and int(dut.min_units.value) == 0, \
        f"min={int(dut.min_tens.value)}{int(dut.min_units.value)}"

    await press(dut, 1)  # 00 -> 01
    await ClockCycles(dut.clk, 5)
    assert int(dut.min_units.value) == 1


@cocotb.test()
async def test_back_to_normal(dut):
    """mode cycles NORMAL -> SET_HOUR -> SET_MIN -> NORMAL and resumes run (RTL)."""
    if not is_rtl(dut):
        return
    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())
    await reset(dut)

    await press(dut, 0)
    await ClockCycles(dut.clk, 3)
    assert int(dut.set_hour.value) == 1

    await press(dut, 0)
    await ClockCycles(dut.clk, 3)
    assert int(dut.set_min.value) == 1

    await press(dut, 0)
    await ClockCycles(dut.clk, 3)
    assert int(dut.run_en.value) == 1
    assert int(dut.set_hour.value) == 0 and int(dut.set_min.value) == 0
