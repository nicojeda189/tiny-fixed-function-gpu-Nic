from cocotb.triggers import FallingEdge, ReadOnly, RisingEdge


async def reset(dut):
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    ReadOnly()


async def reset_n(dut, cycles: int = 2):
    """Hold active-low rst_n low for a few cycles, then release."""
    dut.rst_n.value = 0
    for _ in range(cycles):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await FallingEdge(dut.clk)
