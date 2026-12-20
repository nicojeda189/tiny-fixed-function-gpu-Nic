import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, ReadOnly, RisingEdge

from tb.helpers.functions.handshake import (
    accept_handshake,
    monitor_valid_ready,
    send_handshake,
)
from tb.helpers.functions.reset import reset_n
from tools.sim_runner import SimulationSuite, run_simulation


def clear_inputs(dut):
    dut.start_valid.value = 0
    dut.background_color.value = 0
    dut.clear_start_ready.value = 0
    dut.clear_done_valid.value = 0
    dut.end_frame_accepted.value = 0
    dut.fence_valid.value = 0
    dut.frame_done_ready.value = 0


async def setup_dut(dut):
    dut.clk.value = 0
    clear_inputs(dut)
    Clock(dut.clk, 10, unit="ns").start()
    await reset_n(dut)


async def monitor_controller(dut):
    """Checks basic frame_controller rules on every cycle."""
    while True:
        await FallingEdge(dut.clk)
        await ReadOnly()

        if int(dut.rst_n.value) == 0:
            assert int(dut.start_ready.value) == 0
            assert int(dut.clear_done_ready.value) == 0
            assert int(dut.draw_enable.value) == 0
            assert int(dut.fence_ready.value) == 0
            continue

        clear_active = int(dut.clear_active.value)
        draw_enable = int(dut.draw_enable.value)
        start_ready = int(dut.start_ready.value)
        busy = int(dut.busy.value)

        # Clear and draw can never overlap
        assert not (clear_active and draw_enable)
        # Busy is low only in IDLE
        assert busy == (1 - start_ready)
        # Clear handshakes can only happen while clear owns the buffers
        if int(dut.clear_start_valid.value) or int(dut.clear_done_ready.value):
            assert clear_active == 1
        assert not (int(dut.clear_start_valid.value) and int(dut.clear_done_ready.value))


def start_monitors(dut):
    cocotb.start_soon(
        monitor_valid_ready(
            dut.clk,
            dut.clear_start_valid,
            dut.clear_start_ready,
            payload=(dut.clear_color,),
            rst_n=dut.rst_n,
        )
    )
    cocotb.start_soon(
        monitor_valid_ready(
            dut.clk,
            dut.frame_done_valid,
            dut.frame_done_ready,
            rst_n=dut.rst_n,
        )
    )
    cocotb.start_soon(monitor_controller(dut))


async def run_frame(
    dut,
    color,
    clear_start_stall=0,
    clear_done_stall=0,
    draw_cycles=0,
    fence_stall=0,
    frame_done_stall=0,
    change_bg_after_start=False,
):
    # Start frame
    assert int(dut.start_ready.value) == 1
    assert int(dut.busy.value) == 0

    dut.start_valid.value = 1
    dut.background_color.value = color
    await RisingEdge(dut.clk)
    dut.start_valid.value = 0
    if change_bg_after_start:
        dut.background_color.value = color ^ 0xFFF

    # Clear start
    await ReadOnly()
    assert int(dut.clear_color.value) == color
    await accept_handshake(dut.clk, dut.clear_start_valid, dut.clear_start_ready, clear_start_stall)

    # Wait for clear done
    await send_handshake(dut.clk, dut.clear_done_valid, dut.clear_done_ready, clear_done_stall)

    # Draw phase
    for _ in range(draw_cycles):
        await ReadOnly()
        assert int(dut.draw_enable.value) == 1
        assert int(dut.clear_active.value) == 0
        await RisingEdge(dut.clk)

    await ReadOnly()
    assert int(dut.draw_enable.value) == 1
    await FallingEdge(dut.clk)
    dut.end_frame_accepted.value = 1
    await RisingEdge(dut.clk)
    dut.end_frame_accepted.value = 0

    # Drain until fence arrives
    await send_handshake(dut.clk, dut.fence_valid, dut.fence_ready, fence_stall)

    # Frame done
    await accept_handshake(dut.clk, dut.frame_done_valid, dut.frame_done_ready, frame_done_stall)

    # Back to IDLE
    await FallingEdge(dut.clk)
    assert int(dut.start_ready.value) == 1
    assert int(dut.busy.value) == 0
    assert int(dut.frame_done_valid.value) == 0


@cocotb.test()
async def check_reset(dut):
    """Checks outputs stay low during reset and wake up in IDLE"""
    dut.clk.value = 0
    dut.rst_n.value = 0
    clear_inputs(dut)
    Clock(dut.clk, 10, unit="ns").start()

    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    await ReadOnly()

    assert int(dut.start_ready.value) == 0
    assert int(dut.clear_start_valid.value) == 0
    assert int(dut.clear_done_ready.value) == 0
    assert int(dut.clear_active.value) == 0
    assert int(dut.draw_enable.value) == 0
    assert int(dut.fence_ready.value) == 0
    assert int(dut.frame_done_valid.value) == 0
    assert int(dut.busy.value) == 0

    await FallingEdge(dut.clk)
    dut.rst_n.value = 1
    await ReadOnly()

    assert int(dut.start_ready.value) == 1
    assert int(dut.busy.value) == 0
    assert int(dut.clear_color.value) == 0


@cocotb.test()
async def check_single_frame(dut):
    """Checks one full frame and that background_color is latched on start"""
    await setup_dut(dut)
    start_monitors(dut)

    await run_frame(dut, color=0xA5C, change_bg_after_start=True)


@cocotb.test()
async def check_backpressure(dut):
    """Checks stalling every handshake for multiple cycles"""
    await setup_dut(dut)
    start_monitors(dut)

    await run_frame(
        dut,
        color=0x3F1,
        clear_start_stall=4,
        clear_done_stall=5,
        draw_cycles=3,
        fence_stall=4,
        frame_done_stall=3,
        change_bg_after_start=True,
    )


@cocotb.test()
async def check_ignored_inputs(dut):
    """Checks out-of-order inputs do not skip states"""
    await setup_dut(dut)
    start_monitors(dut)

    # Start frame
    dut.start_valid.value = 1
    dut.background_color.value = 0x123
    await RisingEdge(dut.clk)
    dut.start_valid.value = 0

    # Pulse unrelated inputs during CLEAR_START
    dut.clear_done_valid.value = 1
    dut.end_frame_accepted.value = 1
    dut.fence_valid.value = 1
    dut.frame_done_ready.value = 1
    await RisingEdge(dut.clk)
    await ReadOnly()
    assert int(dut.clear_start_valid.value) == 1
    assert int(dut.draw_enable.value) == 0

    # Move to CLEAR_WAIT; end_frame and fence should still be ignored
    await FallingEdge(dut.clk)
    dut.clear_done_valid.value = 0
    dut.clear_start_ready.value = 1
    await RisingEdge(dut.clk)
    dut.clear_start_ready.value = 0

    await RisingEdge(dut.clk)
    await ReadOnly()
    assert int(dut.clear_done_ready.value) == 1
    assert int(dut.draw_enable.value) == 0

    # Move to DRAW; fence alone should not leave DRAW
    await FallingEdge(dut.clk)
    dut.end_frame_accepted.value = 0
    dut.clear_done_valid.value = 1
    await RisingEdge(dut.clk)
    dut.clear_done_valid.value = 0

    await RisingEdge(dut.clk)
    await ReadOnly()
    assert int(dut.draw_enable.value) == 1
    assert int(dut.fence_ready.value) == 0

    # Finish frame cleanly
    await FallingEdge(dut.clk)
    dut.end_frame_accepted.value = 1
    await RisingEdge(dut.clk)
    dut.end_frame_accepted.value = 0
    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    clear_inputs(dut)
    await ReadOnly()
    assert int(dut.start_ready.value) == 1
    assert int(dut.busy.value) == 0


@cocotb.test()
async def check_mid_frame_reset(dut):
    """Checks resetting mid-DRAW returns to IDLE and next frame still works"""
    await setup_dut(dut)
    start_monitors(dut)

    # Advance to DRAW
    dut.start_valid.value = 1
    dut.background_color.value = 0x777
    await RisingEdge(dut.clk)
    dut.start_valid.value = 0

    dut.clear_start_ready.value = 1
    await RisingEdge(dut.clk)
    dut.clear_start_ready.value = 0

    dut.clear_done_valid.value = 1
    await RisingEdge(dut.clk)
    dut.clear_done_valid.value = 0

    await ReadOnly()
    assert int(dut.draw_enable.value) == 1

    # Reset mid-frame
    await FallingEdge(dut.clk)
    await reset_n(dut, cycles=1)
    assert int(dut.draw_enable.value) == 0
    assert int(dut.busy.value) == 0
    assert int(dut.clear_color.value) == 0

    # Run a normal frame after reset
    await run_frame(dut, color=0xF0E, clear_start_stall=1, draw_cycles=1, fence_stall=1)


@cocotb.test()
async def check_multi_frame(dut):
    """Checks back-to-back frames with random colors and stalls"""
    await setup_dut(dut)
    start_monitors(dut)

    rng = random.Random(2026)
    for _ in range(15):
        await run_frame(
            dut,
            color=rng.randrange(0, 1 << 12),
            clear_start_stall=rng.randrange(0, 5),
            clear_done_stall=rng.randrange(0, 5),
            draw_cycles=rng.randrange(0, 5),
            fence_stall=rng.randrange(0, 5),
            frame_done_stall=rng.randrange(0, 5),
            change_bg_after_start=True,
        )


def test_frame_controller():
    run_simulation(
        SimulationSuite(
            name="frame_controller",
            top="frame_controller",
            test_module="tb.rasterizer.test_frame_controller",
            sources=(
                "rtl/pkg/gpu_pkg.sv",
                "rtl/rasterizer/frame_controller.sv",
            ),
        )
    )
