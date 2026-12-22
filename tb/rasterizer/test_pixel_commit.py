import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ReadOnly, RisingEdge

from tools.sim_runner import SimulationSuite, run_simulation

RENDER_WIDTH = 320
RENDER_HEIGHT = 240
DEPTH_CLEAR = 0xFFFF


def _pack_fragment(
    *,
    end_frame: int = 0,
    x: int = 0,
    y: int = 0,
    z: int = 0,
    color: int = 0,
) -> int:
    return (end_frame << 45) | (x << 36) | (y << 28) | (z << 12) | color


async def _reset_dut(dut, cycles: int = 2) -> None:
    dut.rst_n.value = 0

    dut.in_valid.value = 0
    dut.in_data.value = 0
    dut.fence_ready.value = 0
    dut.depth_request_ready.value = 0
    dut.depth_response_valid.value = 0
    dut.depth_data.value = 0
    dut.depth_write_request_ready.value = 0
    dut.depth_write_done_valid.value = 0
    dut.color_write_request_ready.value = 0
    dut.color_write_done_valid.value = 0

    for _ in range(cycles):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


async def _send_fragment(
    dut,
    *,
    end_frame: int = 0,
    x: int = 0,
    y: int = 0,
    z: int = 0,
    color: int = 0,
) -> None:
    dut.in_data.value = _pack_fragment(end_frame=end_frame, x=x, y=y, z=z, color=color)
    dut.in_valid.value = 1
    await ReadOnly()
    assert int(dut.in_ready.value) == 1

    await RisingEdge(dut.clk)
    dut.in_valid.value = 0


async def _respond_depth_read(dut, expected_addr: int, stored_z: int) -> None:
    dut.depth_request_ready.value = 1
    await ReadOnly()
    assert int(dut.depth_request_valid.value) == 1
    assert int(dut.depth_address.value) == expected_addr

    await RisingEdge(dut.clk)
    dut.depth_request_ready.value = 0
    dut.depth_data.value = stored_z
    dut.depth_response_valid.value = 1

    await ReadOnly()
    assert int(dut.depth_response_ready.value) == 1

    await RisingEdge(dut.clk)
    dut.depth_response_valid.value = 0


@cocotb.test()
async def check_pixel_commit_reset(dut) -> None:
    """Test reset holds all handshakes inactive and wakes up ready in S_IDLE."""
    Clock(dut.clk, 10, unit="ns").start()

    dut.rst_n.value = 0
    dut.in_valid.value = 1
    dut.in_data.value = _pack_fragment(x=5, y=5, z=10, color=0x123)
    dut.fence_ready.value = 0
    dut.depth_request_ready.value = 1
    dut.depth_response_valid.value = 0
    dut.depth_data.value = 0
    dut.depth_write_request_ready.value = 1
    dut.depth_write_done_valid.value = 0
    dut.color_write_request_ready.value = 1
    dut.color_write_done_valid.value = 0

    await RisingEdge(dut.clk)
    await ReadOnly()

    assert int(dut.in_ready.value) == 0
    assert int(dut.fence_valid.value) == 0
    assert int(dut.busy.value) == 0
    assert int(dut.depth_request_valid.value) == 0
    assert int(dut.depth_response_ready.value) == 0
    assert int(dut.depth_write_request_valid.value) == 0
    assert int(dut.depth_write_done_ready.value) == 0
    assert int(dut.color_write_request_valid.value) == 0
    assert int(dut.color_write_done_ready.value) == 0

    await RisingEdge(dut.clk)
    await _reset_dut(dut)
    await ReadOnly()

    assert int(dut.in_ready.value) == 1
    assert int(dut.busy.value) == 0
    assert int(dut.fence_valid.value) == 0


@cocotb.test()
async def check_pixel_commit_closer_fragment(dut) -> None:
    """Test closer fragment writes updated depth and color."""
    Clock(dut.clk, 10, unit="ns").start()
    await _reset_dut(dut)

    addr = 2 * RENDER_WIDTH + 10
    await _send_fragment(dut, x=10, y=2, z=50, color=0xABC)
    await _respond_depth_read(dut, expected_addr=addr, stored_z=100)

    dut.depth_write_request_ready.value = 1
    dut.color_write_request_ready.value = 1
    await ReadOnly()
    assert int(dut.depth_write_request_valid.value) == 1
    assert int(dut.color_write_request_valid.value) == 1
    assert int(dut.depth_write_data.value) == ((addr << 16) | 50)
    assert int(dut.color_write_data.value) == ((addr << 12) | 0xABC)

    await RisingEdge(dut.clk)
    dut.depth_write_request_ready.value = 0
    dut.color_write_request_ready.value = 0
    dut.depth_write_done_valid.value = 1
    dut.color_write_done_valid.value = 1

    await ReadOnly()
    assert int(dut.depth_write_done_ready.value) == 1
    assert int(dut.color_write_done_ready.value) == 1

    await RisingEdge(dut.clk)
    dut.depth_write_done_valid.value = 0
    dut.color_write_done_valid.value = 0
    await ReadOnly()

    assert int(dut.busy.value) == 0
    assert int(dut.fence_valid.value) == 0
    assert int(dut.in_ready.value) == 1


@cocotb.test()
async def check_pixel_commit_farther_fragment(dut) -> None:
    """Test farther fragment is rejected without writing depth or color."""
    Clock(dut.clk, 10, unit="ns").start()
    await _reset_dut(dut)

    addr = 2 * RENDER_WIDTH + 10
    await _send_fragment(dut, x=10, y=2, z=100, color=0xABC)
    await _respond_depth_read(dut, expected_addr=addr, stored_z=50)

    await ReadOnly()
    assert int(dut.depth_write_request_valid.value) == 0
    assert int(dut.color_write_request_valid.value) == 0
    assert int(dut.busy.value) == 0


@cocotb.test()
async def check_pixel_commit_equal_and_clear_depth(dut) -> None:
    """Test strict `<` rejects equal depth and DEPTH_CLEAR."""
    Clock(dut.clk, 10, unit="ns").start()
    await _reset_dut(dut)

    addr = 2 * RENDER_WIDTH + 10
    for z_val in (50, DEPTH_CLEAR):
        await _send_fragment(dut, x=10, y=2, z=z_val, color=0xABC)
        await _respond_depth_read(dut, expected_addr=addr, stored_z=z_val)

        await ReadOnly()
        assert int(dut.depth_write_request_valid.value) == 0
        assert int(dut.color_write_request_valid.value) == 0
        assert int(dut.busy.value) == 0
        await RisingEdge(dut.clk)


@cocotb.test()
async def check_pixel_commit_out_of_bounds(dut) -> None:
    """Test out-of-bounds X and Y fragments are dropped without memory reads or writes."""
    Clock(dut.clk, 10, unit="ns").start()
    await _reset_dut(dut)

    for x_oob, y_oob in ((RENDER_WIDTH, 10), (10, RENDER_HEIGHT)):
        await _send_fragment(dut, x=x_oob, y=y_oob, z=50, color=0xABC)

        await ReadOnly()
        assert int(dut.depth_request_valid.value) == 0
        assert int(dut.depth_write_request_valid.value) == 0
        assert int(dut.color_write_request_valid.value) == 0
        assert int(dut.busy.value) == 0
        await RisingEdge(dut.clk)


@cocotb.test()
async def check_pixel_commit_backpressure(dut) -> None:
    """Test stalled depth read and asymmetric depth/color write completions."""
    Clock(dut.clk, 10, unit="ns").start()
    await _reset_dut(dut)

    addr = 239 * RENDER_WIDTH + 319
    await _send_fragment(dut, x=319, y=239, z=25, color=0x5A3)

    # Stall depth_read request for 2 cycles.
    for _ in range(2):
        await ReadOnly()
        assert int(dut.depth_request_valid.value) == 1
        assert int(dut.depth_address.value) == addr
        assert int(dut.in_ready.value) == 0
        await RisingEdge(dut.clk)

    dut.depth_request_ready.value = 1
    await RisingEdge(dut.clk)
    dut.depth_request_ready.value = 0

    # Stall depth_read response for 2 cycles.
    for _ in range(2):
        await ReadOnly()
        assert int(dut.depth_response_ready.value) == 1
        assert int(dut.depth_write_request_valid.value) == 0
        await RisingEdge(dut.clk)

    dut.depth_data.value = DEPTH_CLEAR
    dut.depth_response_valid.value = 1
    await RisingEdge(dut.clk)
    dut.depth_response_valid.value = 0

    # Accept and finish depth_write while color_write stays stalled.
    dut.depth_write_request_ready.value = 1
    await ReadOnly()
    assert int(dut.depth_write_request_valid.value) == 1
    assert int(dut.color_write_request_valid.value) == 1

    await RisingEdge(dut.clk)
    dut.depth_write_request_ready.value = 0
    dut.depth_write_done_valid.value = 1

    await ReadOnly()
    assert int(dut.depth_write_request_valid.value) == 0
    assert int(dut.color_write_request_valid.value) == 1
    assert int(dut.busy.value) == 1

    await RisingEdge(dut.clk)
    dut.depth_write_done_valid.value = 0

    await ReadOnly()
    assert int(dut.depth_write_done_ready.value) == 0
    assert int(dut.color_write_request_valid.value) == 1
    assert int(dut.in_ready.value) == 0

    # Now accept and finish color_write.
    await RisingEdge(dut.clk)
    dut.color_write_request_ready.value = 1
    await RisingEdge(dut.clk)
    dut.color_write_request_ready.value = 0
    dut.color_write_done_valid.value = 1

    await ReadOnly()
    assert int(dut.color_write_request_valid.value) == 0
    assert int(dut.color_write_done_ready.value) == 1

    await RisingEdge(dut.clk)
    dut.color_write_done_valid.value = 0
    await ReadOnly()

    assert int(dut.busy.value) == 0
    assert int(dut.in_ready.value) == 1


@cocotb.test()
async def check_pixel_commit_end_frame_fence(dut) -> None:
    """Test end_frame marker holds fence_valid until fence_ready."""
    Clock(dut.clk, 10, unit="ns").start()
    await _reset_dut(dut)

    await _send_fragment(dut, end_frame=1, x=400, y=250)

    for _ in range(2):
        await ReadOnly()
        assert int(dut.fence_valid.value) == 1
        assert int(dut.busy.value) == 1
        assert int(dut.in_ready.value) == 0
        await RisingEdge(dut.clk)

    dut.fence_ready.value = 1
    await RisingEdge(dut.clk)
    dut.fence_ready.value = 0
    await ReadOnly()

    assert int(dut.fence_valid.value) == 0
    assert int(dut.busy.value) == 0
    assert int(dut.in_ready.value) == 1


def test_pixel_commit() -> None:
    run_simulation(
        SimulationSuite(
            name="pixel_commit",
            top="pixel_commit_tb",
            test_module="tb.rasterizer.test_pixel_commit",
            sources=(
                "rtl/rasterizer/pixel_commit.sv",
                "tb/rasterizer/wrappers/pixel_commit_tb.sv",
            ),
        )
    )
