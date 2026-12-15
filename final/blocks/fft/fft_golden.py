"""Generate bit-exact FFT frames and check the receiver's signed lag convention."""

import numpy as np
from waveflow.vitis_l1.fft import fft_general


LENGTH = 4096
RECORD = 1536
IQ_SCALE = 2**15


def transform(samples, inverse=False):
    """Accept complex integer codes and return complex integer codes."""
    padded = np.zeros(LENGTH, dtype=complex)
    padded[:len(samples)] = samples
    i = padded.real.astype(np.int64)
    q = padded.imag.astype(np.int64)
    if inverse:
        i, q = q, i
    i, q, _ = fft_general(i, q, LENGTH, in_w=17, in_i=2, tw_w=18, tw_i=2)
    return q + 1j * i if inverse else i + 1j * q


def write_vectors(path):
    rng = np.random.default_rng(17)
    frames = []

    def frame(samples, inverse=False):
        expected = transform(samples, inverse)
        # Compare in unnormalized output codes for both directions.
        ideal = (np.fft.ifft(samples, LENGTH) * LENGTH if inverse
                 else np.fft.fft(samples, LENGTH))
        np.testing.assert_allclose(expected, ideal, rtol=0.0002, atol=0.5 * LENGTH)
        frames.append((inverse, samples, expected))
        return expected / (IQ_SCALE * (LENGTH if inverse else 1))

    frame(np.array([0j]))
    frame(np.array([-65536 + 65535j, 65535 - 65536j, -2 + 3j]), inverse=True)
    n = np.arange(LENGTH)
    tones = 40000 * np.exp(2j * np.pi * 23 * n / LENGTH)
    tones += 17000 * np.exp(-2j * np.pi * 37 * n / LENGTH)
    spectrum = frame(np.rint(tones))
    np.testing.assert_array_equal(np.argsort(abs(spectrum))[-2:], [LENGTH - 37, 23])

    m = np.arange(RECORD)
    r1 = rng.integers(-6000, 6001, RECORD) + 1j * rng.integers(-6000, 6001, RECORD)
    x = r1 / IQ_SCALE
    spectrum1 = frame(r1)
    for delay, doppler_bin in [(29, -17), (-41, 13)]:
        # Generate branch two on the original sample clock with finite record overlap.
        valid = (m - delay >= 0) & (m - delay < RECORD)
        r2 = np.zeros(RECORD, dtype=complex)
        r2[valid] = np.rint(r1[m[valid] - delay]
                            * np.exp(2j * np.pi * doppler_bin * m[valid] / RECORD))
        scores = []
        for hypothesis in (doppler_bin - 1, doppler_bin, doppler_bin + 1):
            rotation = np.exp(-2j * np.pi * hypothesis * m / RECORD)
            b = np.rint(r2 * rotation)
            spectrum2 = frame(b)
            product = spectrum1 * spectrum2.conj()
            # Use a shared power of two to fit this spectrum in the input format.
            peak = max(abs(product.real).max(), abs(product.imag).max())
            exponent = int(np.ceil(np.log2(max(peak, 1))))
            product_codes = np.rint(product * IQ_SCALE / 2**exponent)
            correlation = frame(product_codes, inverse=True) * 2**exponent
            # numpy.correlate(x,b)[N-1-d] sums x[n] * conj(b[n+d]).
            lags = np.arange(-600, 601)
            direct = np.correlate(x, (r2 / IQ_SCALE) * rotation, mode="full")[RECORD - 1 - lags]
            result = correlation[(-lags) % LENGTH]
            np.testing.assert_allclose(result, direct, rtol=0, atol=0.003 * np.vdot(x, x).real)
            best = np.argmax(abs(result))
            scores.append((abs(result[best])**2, hypothesis, lags[best]))
        assert max(scores)[1:] == (doppler_bin, delay)
        print(f"M01 PASS: delay {delay:+d}, Doppler {doppler_bin:+d} record-bins")

    with path.open("w", encoding="ascii") as stream:
        for inverse, samples, expected in frames:
            print(int(inverse), len(samples), file=stream)
            for values in (samples, expected):
                np.savetxt(stream, np.column_stack((values.real, values.imag)), fmt="%d")
    print(f"PASS: {len(frames)} frames, {len(frames) * LENGTH} expected outputs", flush=True)
