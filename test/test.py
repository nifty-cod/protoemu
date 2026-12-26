import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles
PROG = [0x0401,0xA000,0x8008,0x0400,0x4208,0x1400,0x4207,0x6005,0x0401,0x4208,0x5001]
async def send_frame(dut, frame):
    dut.uio_in.value = 0
    await ClockCycles(dut.clk, 6)
    for i in range(23, -1, -1):
        dut.uio_in.value = ((frame >> i) & 1) << 1
        await ClockCycles(dut.clk, 4)
        dut.uio_in.value = (((frame >> i) & 1) << 1) | 1
        await ClockCycles(dut.clk, 4)
    dut.uio_in.value = 0; await ClockCycles(dut.clk, 4)
    dut.uio_in.value = 8; await ClockCycles(dut.clk, 10)
@cocotb.test()
async def uart_tx_gap(dut):
    cocotb.start_soon(Clock(dut.clk, 16.67, units="ns").start())
    dut.ena.value = 1; dut.ui_in.value = 0; dut.uio_in.value = 8; dut.rst_n.value = 0
    await ClockCycles(dut.clk, 4); dut.rst_n.value = 1; await ClockCycles(dut.clk, 2)
    for i, w in enumerate(PROG): await send_frame(dut, (0 << 20) | (i << 16) | w)
    await send_frame(dut, (6 << 20)); await send_frame(dut, (2 << 20) | 0x55); await send_frame(dut, (5 << 20) | (1 << 16))
    prev = int(dut.uo_out.value) & 1; fall = rise = None
    for cyc in range(6000):
        await RisingEdge(dut.clk)
        cur = int(dut.uo_out.value) & 1
        if fall is None and prev == 1 and cur == 0: fall = cyc
        elif fall is not None and rise is None and prev == 0 and cur == 1: rise = cyc
        prev = cur
        if rise is not None: break
    assert fall is not None and rise is not None, "no TX edges"
    assert rise - fall == 521, f"gap {rise-fall} != 521"
