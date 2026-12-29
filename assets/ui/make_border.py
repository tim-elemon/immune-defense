"""Draws the stand-in for the screen border: wet folded flesh in grey-white (the game tints it) with ink lines.
Usage: python make_border.py <outdir> [1]. Writes border_left.png and border_right.png, 960 x 1080 each; together they fill
the screen. Replace them with drawings of the same size and nothing else has to change."""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

W, H = 1920, 1080
SS = int(sys.argv[2]) if len(sys.argv) > 2 else 2  # drawn at twice the size; 1 for a quick look
rng = np.random.default_rng(7)
h, w = H * SS, W * SS
y, x = np.mgrid[0:h, 0:w].astype(np.float32) / SS


def noise(size, amount=1.0):
    n = gaussian_filter(rng.standard_normal((H // 4, W // 4)), size / 4, mode="wrap")
    n = map_coordinates(n / n.std(), [y / 4 % (H // 4 - 1), x / 4 % (W // 4 - 1)], order=1)
    return n * amount


def step(edge, soft, v):
    t = np.clip((v - edge) / soft + 0.5, 0, 1)
    return t * t * (3 - 2 * t)


# Distance from the edge of the screen, rounded at the corners.
dx, dy = np.minimum(x, W - x), np.minimum(y, H - y)
R = 210
cx, cy = np.maximum(R - dx, 0), np.maximum(R - dy, 0)
d = np.where((cx > 0) & (cy > 0), R - np.hypot(cx, cy), np.minimum(dx, dy))

big, mid, small = noise(75, 16), noise(30, 9), noise(10, 1.2)
rim = 84 + big + mid + small  # how far the flesh reaches in
inside = rim - d  # above 0: flesh
alpha = step(0, 2.2, inside)

# Folds run along the edge like gut wall, bent by the noise.
fold = d * 0.034 + noise(60, 0.55) + noise(24, 0.16)
wave = 0.5 + 0.5 * np.cos(fold * 2 * np.pi)
body = 0.50 + 0.42 * wave ** 0.55 + noise(12, 0.03)
sheen = step(0.95, 0.05, wave) * step(0.35, 0.2, noise(22)) * 0.5  # wet highlights on the ridges
crease = 1 - step(0.022 + 0.018 * np.clip(noise(22), -1, 2), 0.022, wave)  # thick and thin ink in the valleys
# Pale beads of fat with an ink ring.
beads = np.zeros_like(d)
rings = np.zeros_like(d)
for _ in range(46):
    side = rng.integers(4)
    along, deep = rng.random(), rng.uniform(44, 74)
    px, py = [(along * W, deep), (along * W, H - deep), (deep, along * H), (W - deep, along * H)][side]
    r = rng.uniform(4, 11)
    q = np.hypot((x - px) * rng.uniform(0.75, 1.2), y - py)
    beads = np.maximum(beads, 1 - step(r, 1.6, q))
    rings = np.maximum(rings, 1 - step(1.1, 1.4, np.abs(q - r - 0.6)))
value = np.clip(body + sheen, 0, 1)
value *= 1 - 0.88 * crease
value = value * (1 - beads) + beads * 1.0
value *= 1 - 0.85 * rings
value *= 1 - 0.90 * (1 - step(6 + 3 * np.clip(noise(16), -1, 1.5), 3, inside))  # the ink outline
value *= 0.72 + 0.28 * step(20, 50, d)  # darker towards the glass

shadow = np.clip(1 + inside / 30, 0, 1) ** 2 * 0.42  # what the flesh throws on the picture
a = np.maximum(alpha, shadow)
v = value * alpha
rgb = np.clip(v / np.maximum(a, 1e-4) * np.where(alpha > 0.999, 1, 1), 0, 1)
out = np.stack([rgb * 255, rgb * 247, rgb * 243, a * 255], -1).clip(0, 255).astype(np.uint8)
image = Image.fromarray(out, "RGBA").resize((W, H), Image.LANCZOS)
where = sys.argv[1]
image.crop((0, 0, W // 2, H)).save(f"{where}/border_left.png")
image.crop((W // 2, 0, W, H)).save(f"{where}/border_right.png")
