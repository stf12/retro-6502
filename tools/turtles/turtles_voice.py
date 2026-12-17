#!/usr/bin/env python3
"""Kim's yell for Defender of the Turtles: a recording -> apps/turtles/voice.s.

The C64 plays it as a 4-bit sample through the SID's volume register
($D418), one value per NMI of CIA 2's timer A, VOICE_RATE times a second.

The recording (any format ffmpeg reads) is cut (--start, --length),
filtered (high-pass, low-pass below half the rate), compressed and made
loud, resampled to VOICE_RATE, then quantised to 16 levels (0-15: the
volume register's low nibble). One byte per sample, ready for $D418.

    python3 tools/turtles/turtles_voice.py apps/turtles/kim_voice.m4a \\
        -o apps/turtles/voice.s --wav build/voice.wav

--wav also writes how it should sound on the C64: the 16 steps held for a
sample each, through a gentle low-pass like the C64's audio output. --svg
draws the samples, and 12 ms of them over the recording (docs/turtles-sound.md).
"""
import argparse
import subprocess
import wave

import numpy as np

VOICE_RATE = 7800       # Hz; CIA 2 counts PAL cycles: 985248 / 7800 = 126


def load(path, start, length, rate):
    """The cut, filtered and resampled recording, 16-bit mono."""
    flt = ("highpass=f=180,lowpass=f=%d,"
           "acompressor=threshold=-24dB:ratio=6:attack=2:release=60:makeup=8,"
           "loudnorm=I=-12:TP=-1,afade=t=out:st=%.3f:d=0.06"
           % (rate * 45 // 100, length - 0.06))
    raw = subprocess.run(
        ["ffmpeg", "-loglevel", "error", "-ss", str(start), "-t", str(length),
         "-i", path, "-af", flt, "-ar", str(rate), "-ac", "1",
         "-f", "s16le", "-"], check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.int16).astype(float)


def quantise(x):
    """0-15, the middle of the wave at 7.5."""
    x = x / np.percentile(np.abs(x), 99.5)
    x = np.clip(x, -1, 1)
    return np.clip(np.round((x + 1) * 7.5), 0, 15).astype(int)


def write_wav(path, q, rate):
    t = np.arange(int(len(q) * 44100 / rate))
    y = (q[np.minimum(t * rate // 44100, len(q) - 1)] - 7.5) / 7.5
    a = np.exp(-2 * np.pi * 7000 / 44100)
    out = np.zeros_like(y)
    s = 0.0
    for i, v in enumerate(y):
        s = a * s + (1 - a) * v
        out[i] = s
    out = np.concatenate([np.zeros(8820), out, np.zeros(8820)])
    w = wave.open(path, "wb")
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(44100)
    w.writeframes((out * 0.9 * 32767).astype(np.int16).tobytes())
    w.close()


def write_svg(path, q, rate, recording, start, length):
    """The whole sample, then 12 ms of the "a" over the recording."""
    raw = subprocess.run(
        ["ffmpeg", "-loglevel", "error", "-ss", str(start), "-t", str(length),
         "-i", recording, "-ar", "44100", "-ac", "1", "-f", "s16le", "-"],
        check=True, capture_output=True).stdout
    orig = np.frombuffer(raw, np.int16).astype(float)

    def poly(xs, ys, y0):
        return " ".join("%.1f,%.1f" % (40 + 700 * (x - xs[0]) / (xs[-1] - xs[0]),
                                       y0 + 150 * (1 - y / 15)) for x, y in zip(xs, ys))
    out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 760 430" '
           'font-family="sans-serif" font-size="12">',
           '<rect width="100%" height="100%" fill="white"/>',
           '<text x="20" y="22" font-size="14" fill="#222">"non si fa!": %d samples, '
           '0-15, at %d Hz (%.1f s)</text>' % (len(q), rate, len(q) / rate),
           '<rect x="40" y="35" width="700" height="150" fill="none" stroke="#ccc"/>']
    t = np.arange(len(q)) / rate
    out.append('<polyline fill="none" stroke="#185FA5" stroke-width="0.6" points="%s"/>'
               % poly(t[::4], q[::4], 35))
    for lv in (0, 7.5, 15):
        out.append('<text x="10" y="%.0f" fill="#666">%g</text>' % (35 + 150 * (1 - lv / 15) + 4, lv))
    for word, a, b in (("non", 0.03, 0.27), ("si", 0.30, 0.43), ("fa!", 0.46, 0.78)):
        out.append('<text x="%.0f" y="200" text-anchor="middle" fill="#444">%s</text>'
                   % (40 + 700 * (a + b) / 2 / length, word))
    z0, z1 = 0.55, 0.562
    o = orig[int(z0 * 44100):int(z1 * 44100)]
    o = o / max(1e-9, np.abs(o).max()) * 7.5 + 7.5
    out.append('<text x="20" y="245" font-size="14" fill="#222">12 ms of the "a": the '
               'recording (grey) and the 16 steps the SID plays, one every %d cycles '
               '(blue)</text>' % round(985248 / rate))
    out.append('<rect x="40" y="260" width="700" height="150" fill="none" stroke="#ccc"/>')
    out.append('<polyline fill="none" stroke="#999" stroke-width="1" points="%s"/>'
               % poly(np.arange(len(o)) / 44100 + z0, o, 260))
    xs, ys = [], []
    for j in range(int(z0 * rate), int(z1 * rate) + 1):
        for tt in (max(z0, j / rate), min(z1, (j + 1) / rate)):
            xs.append(tt)
            ys.append(q[j])
    out.append('<polyline fill="none" stroke="#185FA5" stroke-width="1.6" points="%s"/>'
               % poly(xs, ys, 260))
    out.append("</svg>")
    open(path, "w").write("\n".join(out) + "\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("input")
    ap.add_argument("-o", "--output", default="apps/turtles/voice.s")
    ap.add_argument("--start", type=float, default=0.31, help="seconds")
    ap.add_argument("--length", type=float, default=0.80, help="seconds")
    ap.add_argument("--wav", help="a preview of how the C64 plays it")
    ap.add_argument("--svg", help="a figure of the samples")
    args = ap.parse_args()

    q = quantise(load(args.input, args.start, args.length, VOICE_RATE))
    lines = [
        "; Kim's yell: generated by tools/turtles/turtles_voice.py from %s. Do not edit."
        % args.input.split("/")[-1],
        "; %d samples at %d Hz (%.2f s), one byte each: the value for $D418."
        % (len(q), VOICE_RATE, len(q) / VOICE_RATE),
        "",
        "VOICE_RATE = %d" % VOICE_RATE,
        "",
        '        .segment "HIDATA"',
        "",
        "voice:",
    ]
    for k in range(0, len(q), 16):
        lines.append("        .byte " + ", ".join("%d" % v for v in q[k:k + 16]))
    lines.append("voice_end:")
    lines.append("")
    open(args.output, "w").write("\n".join(lines))
    print("Wrote %s: %d samples, %d bytes" % (args.output, len(q), len(q)))
    if args.wav:
        write_wav(args.wav, q, VOICE_RATE)
        print("Wrote", args.wav)
    if args.svg:
        write_svg(args.svg, q, VOICE_RATE, args.input, args.start, args.length)
        print("Wrote", args.svg)


if __name__ == "__main__":
    main()
