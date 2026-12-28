"""Paints the inked effect sprites: ring, splat and strand. White where the game tints them, black ink, clear outside.
Usage: python assets/textures/make_fx.py <output folder>     (needs numpy and pillow)
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

N = 256
rng = np.random.default_rng(11)
yy, xx = (np.mgrid[0:N, 0:N] + 0.5) / N * 2 - 1
radius, angle = np.hypot(xx, yy), np.arctan2(yy, xx)


def wave(a, terms, amp):
    """Smooth random function of an angle that closes on itself."""
    return sum(amp / k * np.sin(k * a + rng.uniform(0, 6.28)) * rng.uniform(0.5, 1) for k in terms)


def edge(d, soft=0.02):
    return np.clip(d / soft + 0.5, 0, 1)


def save(path, value, alpha):
    v = (np.clip(value, 0, 1) * 255).astype(np.uint8)
    a = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(np.dstack([v, v, v, a])).save(path, optimize=True)


def ring(path):
    outer = 0.88 + wave(angle, range(5, 14), 0.22)
    inner = 0.66 + wave(angle, range(4, 17), 0.42)
    body = np.minimum(outer - radius, radius - inner)
    fibres = 0.82 + 0.18 * np.sin(radius * 70 + wave(angle, range(2, 9), 6))
    value = np.where(body > 0.035, fibres, 0.06)
    save(path, value, edge(body))


def splat(path):
    d = 0.42 + wave(angle, range(3, 9), 0.3) - radius
    for _ in range(9):
        a, r, s = rng.uniform(0, 6.28), rng.uniform(0.5, 0.86), rng.uniform(0.04, 0.1)
        cx, cy = np.cos(a) * r, np.sin(a) * r
        d = np.maximum(d, s - np.hypot(xx - cx, yy - cy))
        along = np.clip((xx * cx + yy * cy) / r**2, 0, 1)
        d = np.maximum(d, 0.05 * (1 - along) + 0.012 - np.hypot(xx - cx * along, yy - cy * along))
    value = np.where(d > 0.04, 0.72 + 0.4 * np.clip(d, 0, 0.5), 0.06)
    shine = np.hypot(xx + 0.13, (yy + 0.17) * 1.6) < 0.09
    save(path, np.where(shine, 1.0, value), edge(d))


def strand(path):
    """Three twisted fibres running along x; tiles from left to right."""
    x, y = (xx + 1) * np.pi, yy
    value, alpha, front = np.zeros((N, N)), np.zeros((N, N)), np.full((N, N), -2.0)
    for i in range(3):
        phase = i * 2 * np.pi / 3
        centre, depth = 0.5 * np.sin(x + phase), np.cos(x + phase)
        d = 0.26 - np.abs(y - centre)
        here = (d > 0) & (depth > front)
        shade = np.where(d > 0.07, 0.72 + 0.26 * depth, 0.06)
        value, front = np.where(here, shade, value), np.where(here, depth, front)
        alpha = np.maximum(alpha, edge(d, 0.03))
    save(path, value, alpha)


def vignette(path):
    """Flesh closing in from the edges of a 16:9 screen; the middle stays clear."""
    h, w = 576, 1024
    y, x = (np.mgrid[0:h, 0:w] + 0.5) / [[[h / 2]], [[w / 2]]] - 1
    a = np.arctan2(y, x)
    # A box with round corners, 1 at the edge of the screen.
    out = (np.abs(x) ** 5 + np.abs(y) ** 5) ** 0.2
    d = out - (0.9 + wave(a, range(5, 18), 0.16))
    folds = 0.6 + 0.12 * np.sin(d * 55 + wave(a, range(3, 14), 5)) - 0.9 * d
    value = np.where(d > 0.014, folds, np.where(d > 0, 0.12, 0.85))
    alpha = np.where(d > 0, np.clip(0.7 + d * 2.5, 0, 1), 0.62 * np.clip(1 + d / 0.42, 0, 1) ** 2)
    save(path, value, alpha)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    ring(out / "fx_ring.png")
    splat(out / "fx_splat.png")
    strand(out / "fx_strand.png")
    vignette(out / "hurt_vignette.png")
