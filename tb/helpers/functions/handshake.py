from cocotb.triggers import FallingEdge, ReadOnly, RisingEdge


async def monitor_valid_ready(clk, valid, ready, payload=(), rst_n=None):
    """Checks that valid and payload stay stable while waiting for ready."""
    stalled = False
    saved_payload = ()

    while True:
        await FallingEdge(clk)
        await ReadOnly()

        if rst_n is not None and int(rst_n.value) == 0:
            stalled = False
            continue

        cur_valid = int(valid.value)
        cur_ready = int(ready.value)
        cur_payload = tuple(int(sig.value) for sig in payload)

        if stalled:
            assert cur_valid == 1
            assert cur_payload == saved_payload

        stalled = bool(cur_valid and not cur_ready)
        saved_payload = cur_payload


async def accept_handshake(clk, valid, ready, stall_cycles: int = 0):
    """Wait through stall_cycles while valid is high, then pulse ready for 1 cycle."""
    for _ in range(stall_cycles):
        await FallingEdge(clk)
        assert int(valid.value) == 1
        await RisingEdge(clk)

    await FallingEdge(clk)
    assert int(valid.value) == 1
    ready.value = 1
    await RisingEdge(clk)
    ready.value = 0


async def send_handshake(clk, valid, ready, stall_cycles: int = 0):
    """Wait through stall_cycles while ready is high, then pulse valid for 1 cycle."""
    for _ in range(stall_cycles):
        await FallingEdge(clk)
        assert int(ready.value) == 1
        await RisingEdge(clk)

    await FallingEdge(clk)
    assert int(ready.value) == 1
    valid.value = 1
    await RisingEdge(clk)
    valid.value = 0
