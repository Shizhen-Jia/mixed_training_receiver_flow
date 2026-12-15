"""Bit-exact reference and deterministic test frames for the 16-stage rotator."""

import cmath
import math
import random


TURN = 1 << 24
STAGES = 16
ANGLES = [round(math.atan(2.0**-s) * TURN / math.tau) for s in range(STAGES)]
GAIN = math.prod(math.hypot(1, 2.0**-s) for s in range(STAGES))
INV_GAIN = round((1 << 24) / GAIN)


def rotate_iq(i, q, phase):
    """Inputs and outputs are integer codes. Phase is in ticks of 1/2^24 turn."""
    x = (i * INV_GAIN + (1 << 15)) >> 16
    y = (q * INV_GAIN + (1 << 15)) >> 16
    quarter = TURN // 4
    phase %= TURN
    turns = (phase + quarter // 2) // quarter
    z = phase - turns * quarter
    quadrant = turns % 4
    if quadrant == 1:
        x, y = -y, x
    elif quadrant == 2:
        x, y = -x, -y
    elif quadrant == 3:
        x, y = y, -x

    for stage, angle in enumerate(ANGLES):
        x_shift = x >> stage
        y_shift = y >> stage
        if z >= 0:
            x, y, z = x - y_shift, y + x_shift, z - angle
        else:
            x, y, z = x + y_shift, y - x_shift, z + angle
    return (x + 128) >> 8, (y + 128) >> 8


def test_frames():
    # Two one-word frames test consecutive starts and immediate TLAST.
    yield [(0, 0, 0)]
    yield [(-32768, -32768, TURN // 8)]

    # Positive-frequency tone, with the opposite phase on each sample.
    tone = []
    for m in range(8):
        sample = 16384 * cmath.exp(1j * math.tau * m / 8)
        tone.append((round(sample.real), round(sample.imag), (-m * TURN // 8) % TURN))
    yield tone

    # Half-sample advance at bins +1 and -1 of an 8-point FFT.
    yield [(16384, 0, TURN // 16), (16384, 0, TURN - TURN // 16)]

    edges = []
    for i, q in [(1, 0), (0, -1), (32767, 32767), (-32768, 32767), (0, -32768)]:
        for sector in range(8):
            for offset in (-1, 0, 1):
                edges.append((i, q, (sector * TURN // 8 + offset) % TURN))
    yield edges

    rng = random.Random(20261202)
    yield [(rng.randrange(-32768, 32768), rng.randrange(-32768, 32768), rng.randrange(TURN))
           for _ in range(1024)]


def write_vectors(path):
    max_error = 0.0
    count = 0
    with path.open("w", encoding="ascii") as stream:
        for frame in test_frames():
            print(len(frame), file=stream)
            for i, q, phase in frame:
                out_i, out_q = rotate_iq(i, q, phase)
                ideal = complex(i, q) * cmath.exp(1j * math.tau * phase / TURN)
                error = abs(complex(out_i, out_q) - ideal)
                if error > 3.0:
                    raise ValueError(f"input {(i, q, phase)}: error {error:.3f} LSB")
                max_error = max(max_error, error)
                print(i, q, phase, out_i, out_q, file=stream)
                count += 1
    print(f"{count} samples, max complex error {max_error:.4f} output LSB", flush=True)
