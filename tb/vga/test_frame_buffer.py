import random

import cocotb
import pytest
from cocotb.clock import Clock
from cocotb.triggers import ReadOnly, RisingEdge

from tools.sim_runner import SimulationSuite, run_simulation

RGB444_MASK = 0xFFF


async def _reset_dut(dut, cycles: int = 2) -> None:
    dut.rst_n.value = 0

    dut.read_request_valid.value = 0
    dut.read_address.value = 0
    dut.read_response_ready.value = 0
    dut.write_request_valid.value = 0
    dut.write_address.value = 0
    dut.write_color.value = 0
    dut.write_done_ready.value = 0
    dut.frame_done_valid.value = 0

    for _ in range(cycles):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


async def _write_pixel(dut, address: int, color: int) -> None:
    dut.write_request_valid.value = 1
    dut.write_address.value = address
    dut.write_color.value = color
    dut.write_done_ready.value = 1
    await RisingEdge(dut.clk)

    dut.write_request_valid.value = 0
    await RisingEdge(dut.clk)
    dut.write_done_ready.value = 0


async def _read_pixel(dut, address: int) -> int:
    dut.read_request_valid.value = 1
    dut.read_address.value = address
    dut.read_response_ready.value = 1
    await RisingEdge(dut.clk)

    dut.read_request_valid.value = 0
    await ReadOnly()
    assert int(dut.read_response_valid.value) == 1
    data = int(dut.read_data.value)

    await RisingEdge(dut.clk)
    dut.read_response_ready.value = 0
    return data


async def _swap_buffers(dut) -> None:
    dut.frame_done_valid.value = 1
    await RisingEdge(dut.clk)
    dut.frame_done_valid.value = 0


@cocotb.test()
async def check_frame_buffer_reset(dut) -> None:
    """Test reset behavior across read, write, and swap handshakes."""
    Clock(dut.clk, 10, unit="ns").start()

    dut.rst_n.value = 0
    dut.read_request_valid.value = 1
    dut.read_address.value = 0
    dut.read_response_ready.value = 0
    dut.write_request_valid.value = 1
    dut.write_address.value = 0
    dut.write_color.value = 0xABC
    dut.write_done_ready.value = 0
    dut.frame_done_valid.value = 1

    await RisingEdge(dut.clk)
    await ReadOnly()

    assert int(dut.read_request_ready.value) == 0
    assert int(dut.read_response_valid.value) == 0
    assert int(dut.write_request_ready.value) == 0
    assert int(dut.write_done_valid.value) == 0
    assert int(dut.frame_done_ready.value) == 0

    await RisingEdge(dut.clk)
    await _reset_dut(dut)
    await ReadOnly()

    assert int(dut.read_request_ready.value) == 1
    assert int(dut.write_request_ready.value) == 1
    assert int(dut.frame_done_ready.value) == 1


@cocotb.test()
async def check_frame_buffer_read_write_and_swap(dut) -> None:
    """Test double-buffer isolation and front/back swapping."""
    Clock(dut.clk, 10, unit="ns").start()
    await _reset_dut(dut)

    pixel_count = int(dut.PIXEL_COUNT.value)
    frame_0 = [random.randint(1, RGB444_MASK) for _ in range(pixel_count)]
    frame_1 = [random.randint(1, RGB444_MASK) for _ in range(pixel_count)]

    for addr in range(pixel_count):
        await _write_pixel(dut, addr, frame_0[addr])
    await _swap_buffers(dut)

    for addr in range(pixel_count):
        data = await _read_pixel(dut, addr)
        assert data == frame_0[addr]

    # Writing frame_1 to back buffer should not change front buffer reads.
    for addr in range(pixel_count):
        await _write_pixel(dut, addr, frame_1[addr])
        data = await _read_pixel(dut, addr)
        assert data == frame_0[addr]

    await _swap_buffers(dut)
    for addr in range(pixel_count):
        data = await _read_pixel(dut, addr)
        assert data == frame_1[addr]


@cocotb.test()
async def check_frame_buffer_backpressure(dut) -> None:
    """Test stalled read/write responses and swap gating while writes are active."""
    Clock(dut.clk, 10, unit="ns").start()
    await _reset_dut(dut)

    test_addr = random.randint(0, int(dut.PIXEL_COUNT.value) - 1)
    front_val = 0x123
    back_val = 0xABC

    await _write_pixel(dut, test_addr, front_val)
    await _swap_buffers(dut)

    # Stall read response (`read_response_ready = 0`) across multiple cycles and a swap.
    dut.read_request_valid.value = 1
    dut.read_address.value = test_addr
    dut.read_response_ready.value = 0
    await RisingEdge(dut.clk)

    dut.read_request_valid.value = 0
    await _swap_buffers(dut)

    for _ in range(2):
        await ReadOnly()
        assert int(dut.read_response_valid.value) == 1
        assert int(dut.read_request_ready.value) == 0
        assert int(dut.read_data.value) == front_val
        await RisingEdge(dut.clk)

    dut.read_response_ready.value = 1
    await RisingEdge(dut.clk)
    dut.read_response_ready.value = 0

    # Stall write completion (`write_done_ready = 0`); swap must stay blocked.
    dut.write_request_valid.value = 1
    dut.write_address.value = test_addr
    dut.write_color.value = back_val
    dut.write_done_ready.value = 0
    dut.frame_done_valid.value = 1

    await ReadOnly()
    assert int(dut.frame_done_ready.value) == 0
    await RisingEdge(dut.clk)

    dut.write_request_valid.value = 0
    for _ in range(2):
        await ReadOnly()
        assert int(dut.write_done_valid.value) == 1
        assert int(dut.write_request_ready.value) == 0
        assert int(dut.frame_done_ready.value) == 0
        await RisingEdge(dut.clk)

    dut.write_done_ready.value = 1
    await RisingEdge(dut.clk)
    dut.write_done_ready.value = 0

    # Now write completion cleared, so frame_done swap completes on this edge.
    await ReadOnly()
    assert int(dut.frame_done_ready.value) == 1
    await RisingEdge(dut.clk)
    dut.frame_done_valid.value = 0

    data = await _read_pixel(dut, test_addr)
    assert data == back_val


@cocotb.test()
async def check_frame_buffer_concurrent_read_write(dut) -> None:
    """Test simultaneous 1-per-cycle read and write streaming."""
    Clock(dut.clk, 10, unit="ns").start()
    await _reset_dut(dut)

    pixel_count = int(dut.PIXEL_COUNT.value)
    front_mem = [random.randint(1, RGB444_MASK) for _ in range(pixel_count)]
    back_mem = [random.randint(1, RGB444_MASK) for _ in range(pixel_count)]

    for addr in range(pixel_count):
        await _write_pixel(dut, addr, front_mem[addr])
    await _swap_buffers(dut)

    dut.read_response_ready.value = 1
    dut.write_done_ready.value = 1
    read_out: list[int] = []

    for addr in range(pixel_count):
        dut.read_request_valid.value = 1
        dut.read_address.value = addr
        dut.write_request_valid.value = 1
        dut.write_address.value = addr
        dut.write_color.value = back_mem[addr]

        if addr > 0:
            await ReadOnly()
            assert int(dut.read_response_valid.value) == 1
            assert int(dut.write_done_valid.value) == 1
            read_out.append(int(dut.read_data.value))

        await RisingEdge(dut.clk)

    dut.read_request_valid.value = 0
    dut.write_request_valid.value = 0
    await ReadOnly()
    read_out.append(int(dut.read_data.value))

    await RisingEdge(dut.clk)
    dut.read_response_ready.value = 0
    dut.write_done_ready.value = 0

    assert read_out == front_mem

    await _swap_buffers(dut)
    for addr in range(pixel_count):
        data = await _read_pixel(dut, addr)
        assert data == back_mem[addr]


@pytest.mark.parametrize("pixel_count", [16, 64])
def test_frame_buffer(pixel_count: int) -> None:
    run_simulation(
        SimulationSuite(
            name=f"frame_buffer_px{pixel_count}",
            top="frame_buffer_tb",
            test_module="tb.vga.test_frame_buffer",
            sources=(
                "rtl/vga/frame_buffer.sv",
                "tb/vga/wrappers/frame_buffer_tb.sv",
            ),
            parameters={"PIXEL_COUNT": pixel_count},
        )
    )
