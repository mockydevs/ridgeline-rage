"""Cloth for the bakes: paint.py <out folder> <name> <picture name> <shirt r,g,b> <trousers r,g,b> <denim 0..1> <stripes 0..1>; colours as seen (sRGB, 0 to 1)"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter
O, N, PIC, SH, TR, DEN, STR = sys.argv[1:8]; SH = np.array([float(x) for x in SH.split(",")]); TR = np.array([float(x) for x in TR.split(",")]); DEN = float(DEN); STR = float(STR)
b = {k: v.astype(np.float32) for k, v in np.load(os.path.join(O, N + "_bakes.npz")).items()}
S = b["ao"].shape[0]; rng = np.random.default_rng(7)
def blur(a, r):
    lo, hi = a.min(), a.max(); im = Image.fromarray(((a - lo) / max(hi - lo, 1e-6) * 65535).astype(np.int32).astype(np.float32), "F")
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)) if False else _g(np.asarray(im), r)) / 65535 * (hi - lo) + lo
def _g(a, r):
    k = np.exp(-0.5 * (np.arange(-int(3 * r) - 1, int(3 * r) + 2) / r) ** 2); k /= k.sum(); n = len(k) // 2
    f = np.fft.rfft2(np.pad(a, n, mode="edge")); s = (a.shape[0] + 2 * n, a.shape[1] + 2 * n); K = np.zeros(s); K[:len(k), :len(k)] = np.outer(k, k); K = np.roll(K, (-n, -n), (0, 1))
    return np.fft.irfft2(f * np.fft.rfft2(K), s)[n:-n, n:-n]
m = lambda x, a, w: np.exp(-((x - a) / w) ** 2)   # a line at a, w wide
rim, seam, collar = (np.clip(b["marks"][..., i], 0, 1) * 0.08 for i in range(3)); jeans = np.clip(b["which"][..., 0], 0, 1) > 0.5
nm = b["normal"] * 2 - 1; bad = blur((nm[..., 2] < 0.55).astype(np.float32), 5) > 0.02; nm[bad] = (0, 0, 1)
ao = np.clip(b["ao"][..., 0], 0, 1); ao = np.where(jeans & (rim < 0.03) & (ao > 0.97), 1, ao); y, x = np.mgrid[0:S, 0:S].astype(np.float32)
flat = blur(nm[..., 0], 14); cav = np.gradient(blur(nm[..., 0], 2.5), axis=1) - np.gradient(blur(nm[..., 1], 2.5), axis=0) * -1
cav = np.clip(cav / (np.percentile(np.abs(cav), 98) + 1e-6), -1, 1)
speck = rng.standard_normal((S, S)).astype(np.float32); cloud = blur(speck, 45); cloud /= cloud.std(); tufts = blur(speck, 1.2); tufts /= tufts.std()
down = blur(np.repeat(rng.standard_normal((S // 32, S)), 32, 0).astype(np.float32), 1.0); down /= down.std()
h = np.zeros((S, S), np.float32)  # height in thousandths of a metre
stitch = (np.sin((x + y) * 1.15) > -0.3)
h += -0.35 * m(seam, 0.0, 0.0022) + 0.18 * m(seam, 0.006, 0.004)
h += np.where(rim < 0.022, 0.30, 0) * (1 - np.clip((rim - 0.019) / 0.003, 0, 1)) - 0.25 * m(rim, 0.020, 0.0012)
rib = collar < 0.020
h += np.where(rib, 0.55 + 0.10 * np.sin(x * 1.3), 0) - 0.4 * m(collar, 0.021, 0.0013)
h += np.where(jeans, 0.05 * down * DEN + 0.03 * tufts, 0.022 * tufts)
gx, gy = np.gradient(h, axis=1), np.gradient(h, axis=0); nm[..., 0] -= gx * 0.9; nm[..., 1] -= gy * 0.9
nm /= np.linalg.norm(nm, axis=2, keepdims=True)
lin = lambda c: np.asarray(c, np.float32) ** 2.2
col = np.where(jeans[..., None], lin(TR), lin(SH)).astype(np.float32)
if STR > 0:
    band = (np.sin(y * 0.105) > 0.55) & ~jeans & ~rib; col = np.where(band[..., None], col * (1 - STR) + lin((0.93, 0.90, 0.83)) * STR, col)
fold = np.where(jeans, 0.42 + 0.58 * ao ** 1.4, 0.68 + 0.32 * ao ** 1.2); tone = fold * (1 + 0.05 * cav) * (1 + 0.035 * cloud) * (1 + np.where(jeans, 0.05 * down * DEN + 0.02 * tufts, 0.022 * tufts))
wear = np.where(jeans, DEN * np.clip((0.13 + 0.05 * np.clip(cloud, -1, 1)) * m(seam, 0.080, 0.035) + 0.45 * m(rim, 0.001, 0.003) + 0.03 * np.maximum(cav, 0) + 0.16 * m(seam, 0.006, 0.003), 0, 0.7), 0.10 * m(rim, 0.0, 0.003))
pale = np.where(jeans[..., None], lin((0.62, 0.70, 0.78)), np.minimum(col * 1.6, 1)); col = col * (1 - wear[..., None]) + pale * wear[..., None]
col *= tone[..., None]; col *= (1 - 0.42 * m(seam, 0.0, 0.0018) - 0.3 * m(collar, 0.021, 0.0015))[..., None]
thread = np.where(jeans, m(seam, 0.0055, 0.0009) * (DEN > 0.3) + m(rim, 0.017, 0.0009), 0.35 * m(rim, 0.019, 0.0009)) * stitch
col = col * (1 - 0.75 * thread[..., None]) + np.where(jeans[..., None], lin((0.72, 0.52, 0.27)), col * 0.55) * 0.75 * thread[..., None]
dirt = np.clip(1 - rim / 0.05, 0, 1) * jeans * (0.5 + 0.5 * np.clip(cloud, -1, 1)); col = col * (1 - 0.22 * dirt[..., None]) + lin((0.45, 0.36, 0.27)) * 0.22 * dirt[..., None]
rough = np.clip(np.where(jeans, 0.86, 0.93) + 0.05 * cloud * 0.5 - 0.06 * np.maximum(cav, 0) * jeans, 0.6, 1)
def save(a, name, size, q):
    im = Image.fromarray((np.clip(a[::-1], 0, 1) * 255 + 0.5).astype(np.uint8)).resize((size, size), Image.LANCZOS); im.save(os.path.join(O, name), quality=q, subsampling=0)
save(np.clip(col, 0, 1) ** (1 / 2.2), PIC + "_clothes.jpg", 2048, 90); save(nm * 0.5 + 0.5, "tailored_" + N + "_normal.jpg", 2048, 92); save(rough, "tailored_" + N + "_rough.jpg", 1024, 88)
print("PAINTED", PIC)
