"""Tests for the fragment_interpolator rasterizer stage."""

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ReadOnly, ReadWrite, RisingEdge

from tools.sim_runner import SimulationSuite, run_simulation


async def reset_dut(dut):
    """Start the clock and reset fragment_interpolator."""
    dut.clk.value = 0
    dut.rst_n.value = 0
    dut.in_valid.value = 0
    dut.in_data.value = 0
    dut.out_ready.value = 1

    Clock(dut.clk, 10, unit="ns").start()

    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)

    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


def pack_sample(
    *,
    end_frame: int = 0,
    x: int = 0,
    y: int = 0,
    z: int = 0,
    red: int = 0,
    green: int = 0,
    blue: int = 0,
) -> int:
    """Pack raster_sample_t into its 339-bit representation."""
    mask_48 = (1 << 48) - 1

    return (
        (end_frame << 338)
        | (x << 329)
        | (y << 321)
        | ((z & mask_48) << 144)
        | ((red & mask_48) << 96)
        | ((green & mask_48) << 48)
        | (blue & mask_48)
    )


@cocotb.test()
async def check_reset(dut):
    """Check that the interpolator is empty after reset."""
    await reset_dut(dut)
    await ReadOnly()

    assert int(dut.busy.value) == 0
    assert int(dut.out_valid.value) == 0


@cocotb.test()
async def check_rounding_and_conversion(dut):
    """Check fixed-point depth and color conversion."""
    await reset_dut(dut)

    # Q16 fixed-point values:
    # z = 10.25  -> 10
    # r = 1.25   -> 1
    # g = 2.5    -> 3
    # b = 3.75   -> 4
    z = (10 << 16) + (1 << 14)
    red = (1 << 16) + (1 << 14)
    green = (2 << 16) + (1 << 15)
    blue = (3 << 16) + (3 << 14)

    dut.in_data.value = pack_sample(
        x=10,
        y=20,
        z=z,
        red=red,
        green=green,
        blue=blue,
    )
    dut.in_valid.value = 1

    await ReadOnly()
    assert int(dut.in_ready.value) == 1

    # Accept the sample.
    await RisingEdge(dut.clk)
    dut.in_valid.value = 0

    await ReadOnly()

    assert int(dut.out_valid.value) == 1

    # Expected output:
    # x = 10
    # y = 20
    # depth = 10
    # color = RGB444 = 0x134
    expected = (10 << 36) | (20 << 28) | (10 << 12) | 0x134

    assert int(dut.out_data.value) == expected

    # The output is consumed because out_ready is high.
    await RisingEdge(dut.clk)
    await ReadOnly()

    assert int(dut.out_valid.value) == 0
    assert int(dut.busy.value) == 0


@cocotb.test()
async def check_clamping(dut):
    """Check that depth and color values are clamped."""
    await reset_dut(dut)

    # Values:
    # z = -1       -> 0
    # red = -1     -> 0
    # green = 16   -> 15
    # blue = 15    -> 15
    z = -1
    red = -1
    green = 16 << 16
    blue = 15 << 16

    dut.in_data.value = pack_sample(
        x=3,
        y=4,
        z=z,
        red=red,
        green=green,
        blue=blue,
    )
    dut.in_valid.value = 1

    await ReadOnly()
    assert int(dut.in_ready.value) == 1

    await RisingEdge(dut.clk)
    dut.in_valid.value = 0

    await ReadOnly()

    # Expected:
    # x = 3
    # y = 4
    # depth = 0
    # color = RGB444 = 0x0FF
    expected = (3 << 36) | (4 << 28) | 0x0FF

    assert int(dut.out_valid.value) == 1
    assert int(dut.out_data.value) == expected


@cocotb.test()
async def check_output_backpressure(dut):
    """Check that output stays valid while the next stage is not ready."""
    await reset_dut(dut)

    # The next stage is not ready to receive data.
    dut.out_ready.value = 0

    sample = pack_sample(
        x=5,
        y=6,
        z=7 << 16,
        red=1 << 16,
        green=2 << 16,
        blue=3 << 16,
    )

    dut.in_data.value = sample
    dut.in_valid.value = 1

    await ReadOnly()
    assert int(dut.in_ready.value) == 1

    # Accept the input sample.
    await RisingEdge(dut.clk)
    dut.in_valid.value = 0

    await ReadOnly()

    # Output is valid but cannot be consumed yet.
    assert int(dut.out_valid.value) == 1
    saved_output = int(dut.out_data.value)
    assert int(dut.busy.value) == 1

    # It should remain valid and unchanged while stalled.
    await RisingEdge(dut.clk)
    await ReadOnly()

    assert int(dut.out_valid.value) == 1
    assert int(dut.out_data.value) == saved_output
    assert int(dut.busy.value) == 1

    # Move to a writable phase and make the receiver ready.
    await RisingEdge(dut.clk)
    await ReadWrite()
    dut.out_ready.value = 1

    # The output should now be consumed.
    await RisingEdge(dut.clk)
    await ReadOnly()

    assert int(dut.out_valid.value) == 0
    assert int(dut.busy.value) == 0


@cocotb.test()
async def check_end_frame_passthrough(dut):
    """Check that the end-frame marker passes through."""
    await reset_dut(dut)

    dut.in_data.value = pack_sample(end_frame=1)
    dut.in_valid.value = 1

    await ReadOnly()
    assert int(dut.in_ready.value) == 1

    # Accept the end-frame marker.
    await RisingEdge(dut.clk)
    dut.in_valid.value = 0

    await ReadOnly()

    assert int(dut.out_valid.value) == 1
    assert int(dut.busy.value) == 1

    # fragment_t.end_frame is the most-significant bit.
    assert int(dut.out_data.value) == (1 << 45)

    # Consume the output.
    await RisingEdge(dut.clk)
    await ReadOnly()

    assert int(dut.out_valid.value) == 0
    assert int(dut.busy.value) == 0


def test_fragment_interpolator() -> None:
    """Pytest launcher for the Cocotb tests."""
    run_simulation(
        SimulationSuite(
            name="fragment_interpolator",
            top="fragment_interpolator_tb",
            test_module="tb.rasterizer.test_fragment_interpolator",
            sources=(
                "rtl/rasterizer/fragment_interpolator.sv",
                "tb/rasterizer/wrappers/fragment_interpolator_tb.sv",
            ),
        )
    )
