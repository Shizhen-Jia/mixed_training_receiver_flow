"""M03 host configuration, matched FIR model and deterministic hardware vectors."""

import cmath
from dataclasses import dataclass, replace
import math
import operator
from pathlib import Path
import random
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from blocks.cordic.cordic_golden import TURN, rotate_iq
from blocks.weighted_combiner.combiner_golden import combine


TAP_COUNT = 96
TAP_SCALE = 1 << 16
MIN_CODE, MAX_CODE = -(1 << 17), (1 << 17) - 1
UINT32_MAX = (1 << 32) - 1
BAD_CONFIG, BAD_CAPTURE, NO_SUPPORT, CLIPPED = 1, 2, 4, 8


@dataclass(frozen=True)
class AlignmentConfig:
    length: int
    integer_delay: int
    phase_step: int
    phase_zero: int
    record_epoch: int
    window_first: int
    window_end: int
    config_id: int
    source_gap: int
    taps: tuple

    @property
    def noise_gain(self):
        """Post-FIR noise power gain for white noise, using the applied coefficients."""
        return sum(h * h for h in self.taps) / TAP_SCALE**2


def kaiser_sinc_taps(fraction):
    """Return real, DC-normalized taps for offsets -47 through +48 around floor(delay)."""
    if not 0 <= fraction < 1:
        raise ValueError("Expected fractional advance in [0, 1)")
    offsets = np.arange(TAP_COUNT) - 47
    taps = np.kaiser(TAP_COUNT, 9.0) * np.sinc(offsets - fraction)
    return taps / taps.sum()


def _register_integer(value, name):
    try:
        return operator.index(value)
    except TypeError as exc:
        raise ValueError(f"{name} must be an integer") from exc


def _record_coordinates(length, record_epoch, phase_zero, window):
    length = _register_integer(length, "length")
    epoch = _register_integer(record_epoch, "record_epoch")
    phase = _register_integer(phase_zero, "phase_zero") % TURN
    try:
        first, end = window
    except (TypeError, ValueError) as exc:
        raise ValueError("window must contain exactly two integer endpoints") from exc
    first = _register_integer(first, "window_first")
    end = _register_integer(end, "window_end")
    if not 1 <= length <= 4096 or not 0 <= epoch <= UINT32_MAX - length + 1:
        raise ValueError("Record length or absolute index exceeds the supported range")
    if (first, end) != (0, 0) and not 0 <= first < end <= length:
        raise ValueError("Invalid half-open local window")
    return length, epoch, phase, (first, end)


def make_config(length, delay, doppler, *, record_epoch=0, phase_zero=0,
                window=(0, 0), config_id=0, source_gap=False):
    """Create register values; delay in samples, Doppler in cycles/sample, phase_zero in ticks."""
    if not -600 <= delay <= 600 or not -0.5 <= doppler < 0.5:
        raise ValueError("Delay or normalized Doppler outside the supported host range")
    length, record_epoch, phase_zero, window = _record_coordinates(length, record_epoch, phase_zero, window)
    config_id = _register_integer(config_id, "config_id")
    if not 0 <= config_id <= UINT32_MAX:
        raise ValueError("Configuration ID must fit an unsigned 32-bit field")
    integer_delay = math.floor(delay)
    taps = kaiser_sinc_taps(delay - integer_delay)
    codes = tuple(int(value) for value in np.floor(taps * TAP_SCALE + 0.5))
    step = math.floor(-doppler * TURN + 0.5) % TURN
    return AlignmentConfig(length, integer_delay, step, phase_zero, record_epoch,
                           *window, config_id, int(source_gap), codes)


def invalid_config(cfg):
    auto = (cfg.window_first, cfg.window_end) == (0, 0)
    return (not 1 <= cfg.length <= 4096 or not -600 <= cfg.integer_delay <= 600
            or cfg.record_epoch + cfg.length - 1 > UINT32_MAX
            or (not auto and not 0 <= cfg.window_first < cfg.window_end <= cfg.length)
            or len(cfg.taps) != TAP_COUNT or any(not MIN_CODE <= h <= MAX_CODE for h in cfg.taps))


def supported_window(length, integer_delay, window):
    lo = max(0, 47 - integer_delay)
    hi = min(length, length - 48 - integer_delay)
    if window[0] or window[1]:
        lo, hi = max(lo, window[0]), min(hi, window[1])
    return lo, hi


def align_candidate(branch1, branch2, delay, doppler, *, record_epoch=0, phase_zero=0, window=(0, 0)):
    """Evaluate the continuous-parameter finite-FIR operator for M02 software refinement.

    Input complex arrays share an absolute record epoch. Doppler is in cycles/sample,
    phase_zero in ticks of 1/2^24 turn. Outputs retain input units. Pass the same
    supported half-open local window for every candidate compared in a refinement.
    Returns (absolute first index, aligned branch 1, aligned branch 2).
    """
    a = np.asarray(branch1, dtype=np.complex128)
    b = np.asarray(branch2, dtype=np.complex128)
    if a.ndim != 1 or a.shape != b.shape or not -600 <= delay <= 600 or not -0.5 <= doppler < 0.5:
        raise ValueError("Invalid candidate or paired record")
    _, record_epoch, phase_zero, window = _record_coordinates(len(a), record_epoch, phase_zero, window)
    integer_delay = math.floor(delay)
    lo, hi = supported_window(len(a), integer_delay, window)
    if lo >= hi:
        return 0, a[:0], b[:0]
    # Remove Doppler at the original sample times, before any fractional advance.
    turns = phase_zero / TURN - doppler * (record_epoch + np.arange(len(b), dtype=np.float64))
    rotated = b * np.exp(1j * math.tau * np.remainder(turns, 1.0))
    begin, end = lo + integer_delay - 47, hi + integer_delay + 48
    aligned = np.correlate(rotated[begin:end], kaiser_sinc_taps(delay - integer_delay), mode="valid")
    return record_epoch + lo, a[lo:hi], aligned


def align_frame(cfg, samples):
    """Return (absolute first index, status flags, aligned IQ pairs), using integer sample codes.

    Each input row contains I1,Q1,I2,Q2 and the two eight-bit AXIS byte enables.
    Each output row contains the four sign-extended M06 component codes.
    """
    flags = BAD_CONFIG if invalid_config(cfg) else 0
    if (cfg.source_gap or len(samples) != cfg.length or len(samples) > 4096
            or any((keep, strb) != (255, 255) for *_, keep, strb in samples)):
        flags |= BAD_CAPTURE
    if flags:
        return 0, flags, []

    lo, hi = supported_window(cfg.length, cfg.integer_delay, (cfg.window_first, cfg.window_end))
    if lo >= hi:
        return 0, NO_SUPPORT, []

    rotated = [rotate_iq(i, q, cfg.phase_zero + cfg.phase_step * (cfg.record_epoch + m))
               for m, (_, _, i, q, _, _) in enumerate(samples)]
    # Sliding dot products in int64 preserve the full 96-term hardware accumulator.
    rotated = np.asarray(rotated, dtype=np.int64)
    taps = np.asarray(cfg.taps, dtype=np.int64)
    begin = lo + cfg.integer_delay - 47
    end = hi + cfg.integer_delay + 48
    pair = rotated[begin:end]
    sums = np.column_stack([np.correlate(pair[:, col], taps, mode="valid") for col in (0, 1)])
    rounded = (sums + TAP_SCALE // 2) // TAP_SCALE
    saturated = np.clip(rounded, MIN_CODE, MAX_CODE)
    if np.any(saturated != rounded):
        flags |= CLIPPED
    rows = [(samples[n][0], samples[n][1], int(i), int(q))
            for n, (i, q) in enumerate(saturated, lo)]
    return cfg.record_epoch + lo, flags, rows


def tone_record(cfg, delay, doppler):
    """Generate a common continuous-time multitone evaluated at the two physical receive times."""
    def waveform(t):
        return (8200 * cmath.exp(1j * math.tau * (0.09375 * t + 0.173))
                + 4100 * cmath.exp(1j * math.tau * (-0.15625 * t - 0.11)))

    raw = []
    for m in range(cfg.record_epoch, cfg.record_epoch + cfg.length):
        z1 = waveform(m)
        z2 = waveform(m - delay) * cmath.exp(1j * math.tau * (doppler * m - cfg.phase_zero / TURN))
        raw.append((round(z1.real), round(z1.imag), round(z2.real), round(z2.imag), 255, 255))
    return raw


def check_known_alignment(cfg, samples, delay, doppler):
    first, flags, rows = align_frame(cfg, samples)
    if flags or not rows:
        raise ValueError("Analytic fixture produced an invalid frame")
    float_first, _, float_aligned = align_candidate(
        [complex(*row[:2]) for row in samples], [complex(*row[2:4]) for row in samples],
        delay, doppler, record_epoch=cfg.record_epoch, phase_zero=cfg.phase_zero)
    fixed_aligned = np.array([complex(*row[2:]) for row in rows])
    finite_error = np.max(np.abs(float_aligned - fixed_aligned))
    if float_first != first or finite_error > 5.0:
        raise ValueError(f"Float/fixed matched-FIR mismatch: {finite_error=}")
    max_error = 0.0
    before = after = 0
    for n, row in enumerate(rows, first - cfg.record_epoch):
        z1 = complex(row[0], row[1])
        z2 = complex(row[2], row[3])
        max_error = max(max_error, abs(z1 - z2))
        before_i, before_q, _ = combine(samples[n][:4], (16384, 0, -16384, 0))
        after_i, after_q, _ = combine(row, (16384, 0, -16384, 0))
        before += before_i**2 + before_q**2
        after += after_i**2 + after_q**2
    improvement = 10 * math.log10(before / after)
    if max_error > 5.0 or improvement < 65.0:
        raise ValueError(f"Analytic alignment failed: {max_error=}, {improvement=}")
    print(f"Multitone cfg {cfg.config_id}: {max_error:.3f} max analytic error, "
          f"{finite_error:.3f} max float/fixed error (complex IQ LSB), "
          f"{improvement:.2f} dB M06 residual power improvement")
    return first, rows


def check_noise_gain():
    cfg = make_config(4096, -0.5, 0.015625)
    rng = random.Random(37591)
    noise_input = noise_output = 0
    count = 0
    for _ in range(8):
        samples = [(0, 0, rng.choice((-4096, 4096)), rng.choice((-4096, 4096)), 255, 255)
                   for _ in range(cfg.length)]
        _, flags, rows = align_frame(cfg, samples)
        if flags:
            raise ValueError(f"Unexpected white-noise test status {flags}")
        noise_output += sum(i * i + q * q for _, _, i, q in rows)
        noise_input += len(rows) * 2 * 4096**2
        count += len(rows)
    measured = noise_output / noise_input
    if abs(measured / cfg.noise_gain - 1.0) > 0.02:
        raise ValueError(f"White-noise gain mismatch: {measured=}, expected {cfg.noise_gain}")
    print(f"White-noise FIR gain: predicted {cfg.noise_gain:.6f}, measured {measured:.6f} "
          f"on {count} retained samples")


def vector_frames():
    delay, doppler = 266.4696, -7875.6 / 585937.5
    cfg = make_config(1536, delay, doppler, record_epoch=913, phase_zero=0x234567, config_id=1)
    raw = tone_record(cfg, delay, doppler)
    absolute, reference = check_known_alignment(cfg, raw, delay, doppler)
    yield cfg, raw

    # Process an identical physical interval using two buffered records with guards.
    for start, end in ((0, 1000), (500, 1536)):
        short = replace(cfg, length=end-start, record_epoch=cfg.record_epoch+start,
                        config_id=2 if start == 0 else 3)
        first, flags, aligned = align_frame(short, raw[start:end])
        offset = first - absolute
        if flags or not aligned or aligned != reference[offset:offset+len(aligned)]:
            raise ValueError("Aligned replay drifted across a guarded record boundary")
        yield short, raw[start:end]

    for delay, doppler, epoch, version in ((-31.625, 0.01953125, 134, 4), (0.5, -0.03125, 711, 5)):
        cfg = make_config(320, delay, doppler, record_epoch=epoch, phase_zero=0x654321, config_id=version)
        raw = tone_record(cfg, delay, doppler)
        check_known_alignment(cfg, raw, delay, doppler)
        yield cfg, raw

    rng = random.Random(562198)
    def random_record(length):
        return [tuple(rng.randrange(-32768, 32768) for _ in range(4)) + (255, 255)
                for _ in range(length)]

    # The hardware vectors also exercise signed end points, long captures and a one-word result.
    for length, delay, window, version in ((3816, -600, (700, 705), 6), (4096, 600, (10, 17), 7),
                                          (96, 0, (0, 0), 8)):
        cfg = make_config(length, delay, 0, window=window, record_epoch=UINT32_MAX-length+1,
                          config_id=version)
        yield cfg, random_record(length)

    raw = random_record(170)
    for shift in (7, -7):
        cfg = make_config(len(raw), shift, 0, config_id=20+shift)
        impulse = [(0, 0, 12000 if m == 85 else 0, 0, 255, 255) for m in range(cfg.length)]
        first, flags, rows = align_frame(cfg, impulse)
        peaks = [first + i for i, row in enumerate(rows) if abs(complex(row[2], row[3])) > 100]
        if flags or peaks != [85 - shift]:
            raise ValueError(f"Integer advance sign failed for {shift=} ({peaks=})")
        yield cfg, impulse

    cfg = make_config(96, 0, 0, config_id=30)
    # Deliberate valid custom taps exercise both rails and positive/negative exact half LSBs.
    yield replace(cfg, taps=(MAX_CODE,) * TAP_COUNT), [(0, 0, 32767, -32768, 255, 255)] * 96
    half = [0] * TAP_COUNT
    half[47] = TAP_SCALE // 2
    yield replace(cfg, taps=tuple(half)), [(0, 0, 1, -1, 255, 255)] * 96

    for invalid, samples in (
        (replace(cfg, length=95), raw[:95]), (replace(cfg, window_first=1, window_end=9), raw[:96]),
        (replace(cfg, window_first=72, window_end=44), raw[:96]),
        (replace(cfg, record_epoch=UINT32_MAX-50), raw[:96]),
        (replace(cfg, integer_delay=601), raw[:96]), (replace(cfg, length=0), raw[:1]),
        (replace(cfg, taps=(MAX_CODE+1,) + cfg.taps[1:]), raw[:96]),
        (replace(cfg, source_gap=1), raw[:96]), (cfg, raw[:90]), (cfg, raw[:101]),
        (cfg, [raw[0][:4] + (127, 255)] + raw[1:96]),
        (cfg, raw[:95] + [raw[95][:4] + (255, 127)]),
        (replace(cfg, length=4097), random_record(4097)),
    ):
        yield invalid, samples
    yield replace(cfg, config_id=UINT32_MAX), raw[:96]


def write_vectors(path):
    check_noise_gain()
    frames = list(vector_frames())
    captured = emitted = 0
    with Path(path).open("w", encoding="ascii") as stream:
        print(len(frames), file=stream)
        for cfg, samples in frames:
            first, flags, rows = align_frame(cfg, samples)
            print(cfg.length, cfg.integer_delay, cfg.phase_step, cfg.phase_zero, cfg.record_epoch,
                  cfg.window_first, cfg.window_end, cfg.config_id, cfg.source_gap, len(samples),
                  first, len(rows), flags, file=stream)
            print(*cfg.taps, file=stream)
            for sample in samples:
                print(*sample, file=stream)
            for row in rows:
                print(*row, file=stream)
            captured += len(samples)
            emitted += len(rows)
    print(f"PASS: {len(frames)} frames, {captured} captured pairs, {emitted} aligned pairs")
