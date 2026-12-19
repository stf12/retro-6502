#!/usr/bin/env python3
"""sid2wav.py - render a PSID file to a WAV file, the way a C64 would play it.

The player's own 6502 code runs in py65 (init once, then play once per PAL
frame); every write it makes to the SID registers goes to reSID
(pyresidfp), which produces the sound. So what you hear is what the C64
plays, without VICE.

    sid2wav.py build/merry-christmas-26.sid build/merry-christmas-26.wav [seconds]

Needs py65 and pyresidfp (make setup).
"""

import struct
import sys
import wave
from datetime import timedelta

from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory
from pyresidfp import SoundInterfaceDevice
from pyresidfp.registers import WritableRegister

PAL_CLOCK = 985248
FRAME_CYCLES = 19656            # 312 lines * 63 cycles
RATE = 44100
RETURN = 0xFFF0                 # the address calls return to (holds a BRK)


def load_psid(path):
    data = open(path, "rb").read()
    assert data[:4] in (b"PSID", b"RSID"), "not a PSID file"
    off, load, init, play = struct.unpack(">HHHH", data[6:14])
    body = data[off:]
    if load == 0:                       # the load address is in the data
        load = body[0] | body[1] << 8
        body = body[2:]
    return load, body, init, play


def main():
    src, dst = sys.argv[1], sys.argv[2]
    seconds = float(sys.argv[3]) if len(sys.argv) > 3 else 120.0
    load, body, init, play = load_psid(src)

    mem = ObservableMemory()
    for i, b in enumerate(body):
        mem[load + i] = b
    writes = []

    def on_sid(addr, value):
        writes.append((addr - 0xD400, value))
    mem.subscribe_to_write(range(0xD400, 0xD419), on_sid)
    mpu = MPU(memory=mem)

    def call(addr, a=0):
        # push RETURN-1, so RTS lands on RETURN, then run until there
        mpu.a = a
        mpu.sp = 0xFF
        ret = RETURN - 1
        mem[0x1FF] = ret >> 8
        mem[0x1FE] = ret & 0xFF
        mpu.sp = 0xFD
        mpu.pc = addr
        steps = 0
        while mpu.pc != RETURN:
            mpu.step()
            steps += 1
            if steps > 200000:
                raise RuntimeError("the player does not return from $%04X" % addr)

    sid = SoundInterfaceDevice(clock_frequency=PAL_CLOCK, sampling_frequency=RATE)
    regs = {r.value: r for r in WritableRegister}
    frame = timedelta(seconds=FRAME_CYCLES / PAL_CLOCK)
    out = bytearray()

    call(init, 0)
    for _ in range(int(seconds * PAL_CLOCK / FRAME_CYCLES)):
        call(play)
        for reg, value in writes:
            sid.write_register(regs[reg], value)
        writes.clear()
        samples = sid.clock(frame)
        out += struct.pack("<%dh" % len(samples), *samples)

    with wave.open(dst, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(bytes(out))
    print("Wrote %s (%.0f s)" % (dst, len(out) / 2 / RATE))


if __name__ == "__main__":
    main()
