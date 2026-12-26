from machine import Pin, SPI
import time
spi = SPI(0, baudrate=1_000_000, polarity=0, phase=0, sck=Pin(2), mosi=Pin(3), miso=Pin(4))
cs = Pin(5, Pin.OUT, value=1)
def xfer(frame):
    tx=frame.to_bytes(3,"big"); rx=bytearray(3)
    cs(0); spi.write_readinto(tx,rx); cs(1); time.sleep_us(2)
    return int.from_bytes(rx,"big")
def load(prog):
    for i,w in enumerate(prog): xfer((0<<20)|(i<<16)|w)
def run(): xfer((5<<20)|(1<<16))
PROG=[0x0401,0xA000,0x8008,0x0400,0x4208,0x1400,0x4207,0x6005,0x0401,0x4208,0x5001]
if __name__=="__main__": load(PROG); xfer((6<<20)); xfer((2<<20)|0x55); run()
