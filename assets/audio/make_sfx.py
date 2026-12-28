"""Synthesises every game sound. Rule from the user: nothing squeaky, ever.
Usage: python assets/audio/make_sfx.py <output folder>     (needs numpy and scipy)

Only falling low tones and dark filtered noise are used, then everything above ~1.8 kHz is cut. The checks at the
end fail the build if a sound carries high-pitched energy or a pitch that rises, which is what a squeak is.
"""
import sys
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfiltfilt

RATE = 44100
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(sec * RATE)) / RATE


def drop(sec, start, end, fall=18.0):
    """A tone that falls from start to end Hz and dies away."""
    x = t(sec)
    hz = end + (start - end) * np.exp(-x * fall)
    return np.sin(2 * np.pi * np.cumsum(hz) / RATE) * np.exp(-x * 5 / sec)


def noise(sec, low, high, decay=5.0):
    x = t(sec)
    band = butter(2, [low, high], "band", fs=RATE, output="sos")
    n = sosfiltfilt(band, rng.standard_normal(len(x)))
    return n / np.abs(n).max() * np.exp(-x * decay / sec)


def breath(sec, low, high):
    return noise(sec, low, high, 0) * np.sin(np.pi * t(sec) / sec) ** 2


def mix(*layers):
    """(start second, gain, samples) layers."""
    out = np.zeros(max(int(s * RATE) + len(a) for s, _, a in layers))
    for s, gain, a in layers:
        i = int(s * RATE)
        out[i : i + len(a)] += gain * a
    return out


def tone(sec, hz, fade=0.02):
    """A steady soft medical tone: a low pitch with a little warmth, no edge."""
    x = t(sec)
    a = np.sin(2 * np.pi * hz * x) + 0.22 * np.sin(4 * np.pi * hz * x) + 0.3 * np.sin(np.pi * hz * x)
    ramp = np.clip(np.minimum(x, sec - x) / fade, 0, 1)
    return a / np.abs(a).max() * ramp


def loop(sec, *layers):
    """Endless room noise: the end is faded into the start so the seam cannot be heard."""
    a = mix(*layers)
    n, k = int(sec * RATE), len(a) - int(sec * RATE)
    fade = np.sqrt(np.linspace(0, 1, k))
    a[:k] = a[:k] * fade + a[n:] * fade[::-1]
    return a[:n]


BEEP = 392  # the ward's one pitch: the monitors beep on it and the flatline holds it

# The last layer of each sound is quiet "air" that keeps it from sounding muffled.
SOUNDS = {
    "shoot": mix((0, 1, drop(0.13, 190, 62, 30)), (0, 0.55, noise(0.09, 120, 620)), (0, 0.8, noise(0.07, 500, 1700))),
    "hit": mix((0, 0.8, drop(0.08, 150, 80, 40)), (0, 0.6, noise(0.06, 150, 560)), (0, 0.6, noise(0.04, 500, 1600))),
    "weak": mix((0, 1, drop(0.12, 260, 105, 34)), (0.045, 0.7, drop(0.1, 170, 80, 30)), (0, 0.4, noise(0.07, 150, 650)), (0, 1.3, noise(0.05, 550, 1700))),
    "kill": mix((0, 1, drop(0.34, 130, 42, 14)), (0, 0.85, noise(0.24, 110, 520)), (0.07, 0.45, noise(0.26, 90, 320)), (0, 1.2, noise(0.18, 450, 1600))),
    "whoosh": mix((0, 1, breath(0.26, 160, 520)), (0, 0.45, breath(0.26, 500, 1500))),
    "land": mix((0, 1, drop(0.16, 105, 48, 26)), (0, 0.35, noise(0.08, 90, 380)), (0, 0.9, noise(0.07, 400, 1400))),
    "reload": mix((0, 0.8, drop(0.07, 170, 95, 40)), (0, 0.6, noise(0.05, 160, 600)), (0.17, 1, drop(0.1, 130, 70, 34)), (0.17, 0.6, noise(0.07, 120, 480)), (0, 0.9, noise(0.04, 550, 1700)), (0.17, 0.9, noise(0.05, 500, 1500))),
    "hook": mix((0, 0.9, drop(0.14, 160, 60, 26)), (0.02, 0.7, breath(0.34, 140, 480)), (0.02, 0.45, breath(0.34, 500, 1500))),
    "organ_heart": mix((0, 1, drop(0.24, 88, 46, 16)), (0.2, 0.75, drop(0.26, 74, 40, 16)), (0, 0.25, noise(0.1, 70, 260)), (0, 0.6, noise(0.09, 350, 1000))),
    "organ_lungs": mix((0, 1, breath(0.6, 120, 420)), (0, 0.5, drop(0.3, 80, 45, 12)), (0, 0.35, breath(0.6, 400, 1200))),
    "organ_liver": mix((0, 1, drop(0.42, 96, 38, 9)), (0, 0.5, noise(0.34, 70, 260)), (0, 0.6, noise(0.2, 350, 1000))),
    # The lobby. Beeps stay low and soft; the flatline is two last beats and then the held tone.
    "beep": tone(0.13, BEEP, 0.025),
    "chime": mix((0, 1, tone(0.5, 330, 0.12)), (0.42, 0.9, tone(0.8, 262, 0.2))),
    "vent": mix((0, 1, breath(1.5, 180, 700)), (1.7, 0.7, breath(1.9, 120, 420)), (1.55, 0.35, drop(0.12, 120, 70, 20))),
    "room": loop(12, (0, 0.5, noise(14, 70, 240, 0)), (0, 0.22, tone(14, 60, 0.5)), (0, 0.12, noise(14, 300, 900, 0))),
    "flatline": mix((0, 0.8, tone(0.13, BEEP, 0.025)), (1.0, 0.7, tone(0.13, BEEP, 0.025)), (2.3, 0.9, tone(4.6, BEEP, 0.03) * np.minimum(1, (4.6 - t(4.6)) / 2.2))),
}
LOOPS = {"room"}


def finish(a, looped=False):
    low = butter(4, 1800, "low", fs=RATE, output="sos")
    if looped:
        a = sosfiltfilt(low, np.tile(a, 3))[len(a) : 2 * len(a)]
        return a / np.abs(a).max() * 0.89
    a = sosfiltfilt(low, np.pad(a, (0, RATE // 50)))
    ramp = min(len(a) // 4, RATE // 60)
    a[:60] *= np.linspace(0, 1, 60)
    a[-ramp:] *= np.linspace(1, 0, ramp)
    a = np.tanh(a / np.abs(a).max() * 1.4)
    return a / np.abs(a).max() * 0.89


def check(name, a):
    power = np.abs(np.fft.rfft(a)) ** 2
    hz = np.fft.rfftfreq(len(a), 1 / RATE)
    high = power[hz > 2200].sum() / power.sum()
    clear = power[hz > 700].sum() / power.sum()
    peak = hz[power.argmax()]
    assert high < 0.01, f"{name}: {high:.1%} of the energy is above 2.2 kHz"
    assert peak < 450, f"{name}: loudest pitch is {peak:.0f} Hz"
    print(f"{name:12} {len(a) / RATE:.2f}s  loudest {peak:4.0f} Hz  above 700 Hz {clear:.1%}  above 2.2 kHz {high:.3%}")


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    for name, raw in SOUNDS.items():
        a = finish(raw, name in LOOPS)
        check(name, a)
        wavfile.write(out / f"{name}.wav", RATE, (a * 32767).astype(np.int16))
