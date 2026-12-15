"""Bit-exact M06 reference, frame vectors, and an independent aligned-receiver check."""

import math
import random
from pathlib import Path


INPUT_SCALE = 1 << 15
OUTPUT_SCALE = 1 << 28
INPUT_MIN, INPUT_MAX = -(1 << 17), (1 << 17) - 1
OUTPUT_MIN, OUTPUT_MAX = -(1 << 31), (1 << 31) - 1


def combine(sample, weights):
    """Return (I, Q, clipped) codes. The four weight codes represent w, in branch order."""
    i1, q1, i2, q2 = sample
    wr1, wi1, wr2, wi2 = weights
    real = i1 * wr1 + q1 * wi1 + i2 * wr2 + q2 * wi2
    imag = q1 * wr1 - i1 * wi1 + q2 * wr2 - i2 * wi2
    # Round the full Q30 sum once, including negative halfway cases.
    real = (real + 2) // 4
    imag = (imag + 2) // 4
    out_i = min(max(real, OUTPUT_MIN), OUTPUT_MAX)
    out_q = min(max(imag, OUTPUT_MIN), OUTPUT_MAX)
    return out_i, out_q, int(out_i != real or out_q != imag)


def check_complex_reference(sample, weights, output):
    """Check the integer model against w^H z in physical units, then output quantization."""
    z1 = complex(*sample[:2]) / INPUT_SCALE
    z2 = complex(*sample[2:]) / INPUT_SCALE
    w1 = complex(*weights[:2]) / INPUT_SCALE
    w2 = complex(*weights[2:]) / INPUT_SCALE
    ideal = (w1.conjugate() * z1 + w2.conjugate() * z2) * OUTPUT_SCALE
    rounded = [math.floor(component + 0.5) for component in (ideal.real, ideal.imag)]
    expected = [max(OUTPUT_MIN, min(component, OUTPUT_MAX)) for component in rounded]
    if output != (expected[0], expected[1], int(expected != rounded)):
        raise ValueError(f"Complex reference mismatch: {sample=}, {weights=}, {output=}")


def to_codes(z1, z2):
    components = (z1.real, z1.imag, z2.real, z2.imag)
    codes = tuple(math.floor(x * INPUT_SCALE + 0.5) for x in components)
    if min(codes) < INPUT_MIN or max(codes) > INPUT_MAX:
        raise ValueError(f"Receiver fixture exceeds the M06 input range: {codes}")
    return codes


def learned_weights(training, noise_rms):
    """Solve the 2x2 noise-normalized covariance fixture using its smaller eigenvalue."""
    s1, s2 = noise_rms
    a = sum(abs(z1 / s1) ** 2 for z1, z2 in training) / len(training)
    d = sum(abs(z2 / s2) ** 2 for z1, z2 in training) / len(training)
    b = sum(z1 * z2.conjugate() for z1, z2 in training) / (s1 * s2 * len(training))
    smaller = (a + d - math.hypot(a - d, 2 * abs(b))) / 2
    # [-b, a-lambda] is the well-scaled minimum eigenvector for this fixture.
    norm = math.hypot(abs(b), a - smaller)
    return -b / (norm * s1), (a - smaller) / (norm * s2)


def receiver_frames():
    """Learn from noisy training IQ, then freeze the weights for all test components."""
    noise_rms = (0.5, 1.0)
    gains = (1.5 + 0.625j, -0.75 + 0.875j)
    symbols = (1, 1j, -1, -1j)

    def records(seed, length):
        rng = random.Random(seed)
        for _ in range(length):
            shared = rng.choice(symbols)
            signal = (gains[0] * shared, gains[1] * shared)
            noise = (noise_rms[0] * rng.choice(symbols), noise_rms[1] * rng.choice(symbols))
            yield signal, noise

    training = [(a + n, b + m) for (a, b), (n, m) in records(7639, 1222)]
    weights = to_codes(*learned_weights(training, noise_rms))
    w1 = complex(*weights[:2]) / INPUT_SCALE
    w2 = complex(*weights[2:]) / INPUT_SCALE
    predicted_noise = abs(w1 * noise_rms[0]) ** 2 + abs(w2 * noise_rms[1]) ** 2
    signal_frame, noise_frame, mixed_frame = [], [], []
    signal_power = noise_power = 0.0
    for signal, noise in records(3437, 1536):
        signal_frame.append(to_codes(*signal))
        noise_frame.append(to_codes(*noise))
        mixed_frame.append(to_codes(signal[0] + noise[0], signal[1] + noise[1]))
        si, sq, signal_clip = combine(signal_frame[-1], weights)
        ni, nq, noise_clip = combine(noise_frame[-1], weights)
        if signal_clip or noise_clip or combine(mixed_frame[-1], weights)[2]:
            raise ValueError("Unexpected clipping in the receiver fixture")
        signal_power += (si * si + sq * sq) / OUTPUT_SCALE**2
        noise_power += (ni * ni + nq * nq) / OUTPUT_SCALE**2
    signal_power /= len(signal_frame)
    noise_power /= len(noise_frame)
    residual_inr = signal_power / noise_power
    if (abs(predicted_noise - 1.0) > 1e-4
            or abs(noise_power / predicted_noise - 1.0) > 0.08
            or residual_inr >= 0.01):
        raise ValueError(f"Receiver fixture failed: {predicted_noise=}, {noise_power=}, {residual_inr=}")
    print(f"Independent test: predicted noise {predicted_noise:.6f}, measured {noise_power:.6f}, "
          f"residual INR {10 * math.log10(residual_inr):.2f} dB "
          "(limits: predicted noise within 1e-4 of unity, measured within 8%, INR < -20 dB)")
    return [(0, 99, weights, frame) for frame in (mixed_frame, signal_frame, noise_frame)]


def test_frames():
    # Repeat the same input across an immediate configuration change.
    sample = (12345, -725, -9830, 348)
    yield 0xFFFFFFFF, 0x89ABCDEF, (INPUT_SCALE, 0, 0, 0), [sample]
    yield 7, 4, (0, 0, 0, INPUT_SCALE), [sample]

    # z2 = j*z1 and w2 = -j*w1 must cancel exactly, including complex samples.
    pairs = [(1, 0), (0, 1), (-13000, 31200), (46008, -7222)]
    yield 47, 5, (16384, 0, 0, -16384), [(i, q, -q, i) for i, q in pairs]
    yield 32, 6, (1, 0, 0, 0), [(k, -k, 42, -6) for k in range(-10, 11)]

    # Hit both output rails and the quarter-LSB neighborhoods on either side.
    boundary = []
    for k in range(-7, 8):
        boundary.append((INPUT_MAX, 0, 65536 + k, 0))
        boundary.append((0, INPUT_MIN, 0, k))
    yield 99, 7, (65536, 0, 1, 0), boundary
    extrema = [(INPUT_MIN,) * 4, (INPUT_MAX,) * 4, (INPUT_MIN, INPUT_MAX) * 2,
               (INPUT_MAX, INPUT_MIN) * 2, (0,) * 4]
    yield 8, 8, (INPUT_MIN,) * 4, extrema
    yield 9, 9, (0,) * 4, extrema

    rng = random.Random(664123)
    for config_id in range(10, 14):
        weights = tuple(rng.randint(INPUT_MIN, INPUT_MAX) for _ in range(4))
        samples = [tuple(rng.randint(INPUT_MIN, INPUT_MAX) for _ in range(4)) for _ in range(160)]
        yield config_id, config_id, weights, samples
    yield from receiver_frames()


def write_vectors(path):
    """Write one header per frame followed by input and expected output codes per beat."""
    frames = list(test_frames())
    count = clipped = 0
    with Path(path).open("w", encoding="ascii") as stream:
        print(len(frames), file=stream)
        for first_index, config_id, weights, samples in frames:
            print(first_index, config_id, *weights, len(samples), file=stream)
            for sample in samples:
                output = combine(sample, weights)
                check_complex_reference(sample, weights, output)
                print(*sample, *output, file=stream)
                count += 1
                clipped += output[2]
    print(f"PASS: {len(frames)} frames, {count} bit-exact samples, {clipped} clipped samples")
