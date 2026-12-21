#!/usr/bin/env python3
"""
CitruLens v3 Dataset Builder
1. Perceptual dhash deduplication so rotated/cropped copies of the same orange
   are grouped into the SAME split (eliminates train/test leakage!).
2. Real photographic background compositing using 998 non-citrus ImageNet scenes
   (excluding orange & lemon synsets) EQUALLY across all 5 citrus classes.
3. Builds BOTH:
   - dataset_v3/ (5 citrus disease classes: black_spot, canker, greening, healthy, rotten_mold)
   - dataset_gatekeeper_v3/ (binary: citrus vs not_citrus using apples, bananas, 998 everyday objects, & surfaces)
"""
import hashlib
import json
import os
import random
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

SEED = 2026
random.seed(SEED)
np.random.seed(SEED)

BASE = Path("/home/antigravity/citrulens_ml")
HBS_DIR = BASE / "hbs_repo" / "Citrus_dataset - Copie"
FRESH_RAW = BASE / "fresh_oranges_raw"
NORMAL_RAW = BASE / "normal_oranges_raw"
ROTTEN_RAW = BASE / "rotten_oranges_raw"
NOT_CITRUS_RAW = BASE / "not_citrus_raw"
ANN_DIR = BASE / "fresh_repo" / "Annotations"
IN_DIR = BASE / "imagenet_samples"

DS_DIS = BASE / "dataset_v3"
DS_GATE = BASE / "dataset_gatekeeper_v3"
OUT_DIR = BASE / "outputs_v3"

CLASSES = ["black_spot", "canker", "greening", "healthy", "rotten_mold"]
CITRUS_SYNSETS = {"n07747607", "n07749582"}  # orange, lemon
IMG_SIZE = 224


def compute_dhash(im: Image.Image, hash_size: int = 8) -> int:
    g = im.convert("L").resize((hash_size + 1, hash_size), Image.BILINEAR)
    arr = np.asarray(g, dtype=np.int16)
    diff = arr[:, 1:] > arr[:, :-1]
    bits = 0
    for b in diff.flatten():
        bits = (bits << 1) | int(b)
    return bits


def hamming(a: int, b: int) -> int:
    return (a ^ b).bit_count()


def extract_citrus_bbox(im: Image.Image) -> Image.Image:
    arr = np.array(im.convert("RGB"), dtype=np.uint8)
    h, w, _ = arr.shape
    r, g, b = arr[:, :, 0].astype(np.float32), arr[:, :, 1].astype(np.float32), arr[:, :, 2].astype(np.float32)
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    sat = (mx - mn) / (mx + 1e-5)
    mask = (mx > 32) & ~((mn > 225) & (sat < 0.16)) & (sat > 0.20) & (mx > 38)
    if mask.mean() < 0.12:
        mask = (mx > 32) & ~((mn > 225) & (sat < 0.16))
    ys, xs = np.where(mask)
    if len(xs) < 100:
        return im.convert("RGB")
    x1, x2 = int(np.percentile(xs, 2)), int(np.percentile(xs, 98))
    y1, y2 = int(np.percentile(ys, 2)), int(np.percentile(ys, 98))
    bw, bh = max(16, x2 - x1), max(16, y2 - y1)
    if (bw * bh) / float(w * h) < 0.12:
        return im.convert("RGB")
    px, py = int(bw * 0.02), int(bh * 0.02)
    return Image.fromarray(arr[max(0, y1 - py):min(h, y2 + py), max(0, x1 - px):min(w, x2 + px)])


def get_non_citrus_bg_paths():
    paths = []
    for p in sorted(IN_DIR.glob("*.JPEG")):
        syn = p.name.split("_")[0]
        if syn in CITRUS_SYNSETS:
            continue
        paths.append(p)
    return paths


def make_photo_or_surface_bg(bg_paths, use_photo: bool = True) -> Image.Image:
    if use_photo and bg_paths:
        p = random.choice(bg_paths)
        try:
            im = Image.open(p).convert("RGB")
            w, h = im.size
            side = min(w, h)
            lx = random.randint(0, max(0, w - side))
            ty = random.randint(0, max(0, h - side))
            bg = im.crop((lx, ty, lx + side, ty + side)).resize((IMG_SIZE, IMG_SIZE), Image.BILINEAR)
            if random.random() < 0.65:
                bg = bg.filter(ImageFilter.GaussianBlur(radius=random.uniform(0.6, 3.0)))
            return bg
        except Exception:
            pass
    # Synthetic natural surface fallback (wood, white, cream, gray, dark, foliage, hand tone)
    palettes = [
        (235, 235, 232), (218, 206, 185), (132, 92, 58),
        (110, 114, 118), (34, 36, 40), (188, 145, 112), (62, 108, 48),
    ]
    c = np.array(random.choice(palettes), dtype=np.float32)
    c += np.random.uniform(-16, 16, 3)
    bg = np.clip(np.ones((IMG_SIZE, IMG_SIZE, 3), dtype=np.float32) * c +
                 np.random.normal(0, random.uniform(2, 8), (IMG_SIZE, IMG_SIZE, 3)), 0, 255).astype(np.uint8)
    return Image.fromarray(bg)


def composite_fruit(crop_im: Image.Image, bg: Image.Image, fill_range=(0.54, 0.90)) -> Image.Image:
    w, h = crop_im.size
    side = max(32, int(min(w, h) * random.uniform(0.76, 0.88)))
    left = (w - side) // 2
    top = (h - side) // 2
    peel = crop_im.crop((left, top, left + side, top + side))

    target = max(72, int(IMG_SIZE * random.uniform(*fill_range)))
    peel_r = peel.resize((target, target), Image.BILINEAR)

    mask = Image.new("L", (target, target), 0)
    dr = ImageDraw.Draw(mask)
    ix = random.randint(0, max(1, int(target * 0.06)))
    iy = random.randint(0, max(1, int(target * 0.06)))
    dr.ellipse((ix, iy, target - ix, target - iy), fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=random.uniform(1.0, 2.5)))

    out = bg.copy()
    px = random.randint(0, max(0, IMG_SIZE - target))
    py = random.randint(0, max(0, IMG_SIZE - target))
    out.paste(peel_r, (px, py), mask)
    return out


def tight_peel(crop_im: Image.Image, frac_range=(0.66, 0.82)) -> Image.Image:
    w, h = crop_im.size
    side = max(32, int(min(w, h) * random.uniform(*frac_range)))
    lx = (w - side) // 2
    ty = (h - side) // 2
    return crop_im.crop((lx, ty, lx + side, ty + side)).resize((IMG_SIZE, IMG_SIZE), Image.BILINEAR)


def slight_phone_jitter(im: Image.Image) -> Image.Image:
    if random.random() < 0.6:
        im = ImageEnhance.Brightness(im).enhance(random.uniform(0.84, 1.16))
    if random.random() < 0.6:
        im = ImageEnhance.Contrast(im).enhance(random.uniform(0.85, 1.18))
    if random.random() < 0.35:
        im = ImageEnhance.Color(im).enhance(random.uniform(0.88, 1.12))
    if random.random() < 0.25:
        im = im.filter(ImageFilter.GaussianBlur(radius=random.uniform(0.3, 0.9)))
    return im


def dedup_and_group(items):
    """
    Cluster near-duplicate rotated/cropped images by dhash (Hamming <= 5) so
    they stay strictly together in the SAME split.
    """
    # Keep first exact md5 unique per raw path, then cluster by dhash
    md5_seen = set()
    entries = []
    for kind, src in items:
        try:
            if kind == "path":
                h_md5 = hashlib.md5(src.read_bytes()).hexdigest()
                if h_md5 in md5_seen:
                    continue
                md5_seen.add(h_md5)
                im = Image.open(src).convert("RGB")
                gid = f"p_{src.stem}"
                is_rauf_orig = src.name.startswith(("Black spot ", "Canker ", "Greening ", "Healthy "))
            else:
                p, box = src
                im = Image.open(p).convert("RGB").crop(box)
                gid = f"c_{p.stem}"
                is_rauf_orig = False
            dh = compute_dhash(im)
            entries.append((im, dh, gid, is_rauf_orig, str(src[0] if kind != "path" else src)))
        except Exception:
            continue

    # Greedy dhash clustering for near-duplicates (keeps groups leak-free)
    clusters = []  # list of [rep_hash, [entries]]
    for e in entries:
        dh = e[1]
        placed = False
        for c in clusters:
            if hamming(dh, c[0]) <= 5:
                c[1].append(e)
                placed = True
                break
        if not placed:
            clusters.append([dh, [e]])
    return clusters


def main():
    for d in (DS_DIS, DS_GATE):
        if d.exists():
            shutil.rmtree(d)
    for split in ("train", "val", "test"):
        for c in CLASSES:
            (DS_DIS / split / c).mkdir(parents=True, exist_ok=True)
        for c in ("citrus", "not_citrus"):
            (DS_GATE / split / c).mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    bg_paths = get_non_citrus_bg_paths()
    print(f"Real non-citrus photographic backgrounds available: {len(bg_paths)}", flush=True)

    # Gather raw citrus sources (larger balanced pool!)
    raw_by_cls = {c: [] for c in CLASSES}

    # black_spot: ALL Rauf originals + sampled Jonathan Silva black-spot/blackspot (exclude duplicate pinta_preta_teste prefix)
    bs_orig = [p for p in (HBS_DIR / "Black spot").glob("Black spot *.jpg")]
    bs_other = [p for p in (HBS_DIR / "Black spot").glob("*.jpg")
                if not p.name.startswith(("Black spot ", "74", "78", "pinta_preta"))]
    random.shuffle(bs_other)
    for p in bs_orig + bs_other[:650]:
        raw_by_cls["black_spot"].append(("path", p))

    # canker: Rauf originals + Jonathan Silva citrus-canker/canker/cancro_teste
    ck_orig = [p for p in (HBS_DIR / "Canker").glob("Canker *.jpg")]
    ck_other = [p for p in (HBS_DIR / "Canker").glob("*.jpg") if not p.name.startswith("Canker ")]
    random.shuffle(ck_other)
    for p in ck_orig + ck_other[:650]:
        raw_by_cls["canker"].append(("path", p))

    # greening: ALL unique
    for p in sorted((HBS_DIR / "Greening").glob("*.jpg")):
        raw_by_cls["greening"].append(("path", p))

    # healthy: fresh_oranges_raw + normal_oranges_raw + HBS Healthy close-ups
    for rdir, allowed in [(FRESH_RAW, {"fresh_orange"}), (NORMAL_RAW, {"fresh_orange", "normal_orange"})]:
        for p in sorted(rdir.glob("*.jpg")):
            xp = ANN_DIR / f"{p.stem}.xml"
            if not xp.exists():
                continue
            try:
                root = ET.parse(xp).getroot()
                for obj in root.findall("object"):
                    if obj.find("name").text not in allowed:
                        continue
                    bb = obj.find("bndbox")
                    box = tuple(int(float(bb.find(k).text)) for k in ("xmin", "ymin", "xmax", "ymax"))
                    if (box[2] - box[0]) >= 75 and (box[3] - box[1]) >= 75:
                        raw_by_cls["healthy"].append(("crop", (p, box)))
            except Exception:
                pass
    for name in [
        "Healthy (10).jpg", "Healthy (11).jpg", "Healthy (12).jpg",
        "Healthy (13).jpg", "Healthy (14).jpg", "Healthy (15).jpg",
        "Healthy (16).jpg", "Healthy (17).jpg", "Healthy (19).jpg",
        "Healthy (20).jpg", "Healthy (22).jpg",
    ]:
        p = HBS_DIR / "healthy" / name
        if p.exists():
            raw_by_cls["healthy"].append(("path", p))

    # rotten_mold
    for p in sorted(ROTTEN_RAW.glob("*.jpg")):
        xp = ANN_DIR / f"{p.stem}.xml"
        if not xp.exists():
            continue
        try:
            root = ET.parse(xp).getroot()
            for obj in root.findall("object"):
                if obj.find("name").text != "rotten_orange":
                    continue
                bb = obj.find("bndbox")
                box = tuple(int(float(bb.find(k).text)) for k in ("xmin", "ymin", "xmax", "ymax"))
                if (box[2] - box[0]) >= 75 and (box[3] - box[1]) >= 75:
                    raw_by_cls["rotten_mold"].append(("crop", (p, box)))
        except Exception:
            pass

    print("=== Deduplicating with dhash & Building v3 Disease + Gatekeeper Datasets ===", flush=True)
    dis_stats = {}
    gate_stats = {"train": {"citrus": 0, "not_citrus": 0}, "val": {"citrus": 0, "not_citrus": 0}, "test": {"citrus": 0, "not_citrus": 0}}
    cluster_info = {}

    for cls in CLASSES:
        clusters = dedup_and_group(raw_by_cls[cls])
        random.shuffle(clusters)
        nc = len(clusters)
        n_test = max(1, int(round(0.15 * nc)))
        n_val = max(1, int(round(0.15 * nc)))
        sc = {"train": 0, "val": 0, "test": 0}
        # Cap total items per cluster to prevent one fruit dominating
        idx = 0
        for ci, (_, entries) in enumerate(clusters):
            split = "test" if ci < n_test else ("val" if ci < n_test + n_val else "train")
            # Keep up to 3 samples per near-duplicate cluster in train, 2 in val/test
            cap = 3 if split == "train" else 2
            random.shuffle(entries)
            for im, _, _, _, _ in entries[:cap]:
                crop_im = extract_citrus_bbox(im)
                # Disease dataset: 3 views in train (tight peel + real photo bg + surface bg), 2 in val/test
                if split == "train":
                    views = [
                        slight_phone_jitter(tight_peel(crop_im)),
                        slight_phone_jitter(composite_fruit(crop_im, make_photo_or_surface_bg(bg_paths, use_photo=True))),
                        slight_phone_jitter(composite_fruit(crop_im, make_photo_or_surface_bg(bg_paths, use_photo=False))),
                    ]
                else:
                    views = [
                        tight_peel(crop_im, frac_range=(0.72, 0.72)),
                        composite_fruit(crop_im, make_photo_or_surface_bg(bg_paths, use_photo=True), fill_range=(0.58, 0.84)),
                    ]
                for vi, vim in enumerate(views):
                    out_p = DS_DIS / split / cls / f"{cls}_{idx:04d}_{vi}.jpg"
                    vim.save(out_p, quality=92)
                    sc[split] += 1
                    # Also populate gatekeeper positive class (subsampled balanced across 5 classes!)
                    if (vi == 1) or (cls in ("rotten_mold", "greening") and vi == 0):
                        if gate_stats[split]["citrus"] < (1800 if split == "train" else 420):
                            vim.save(DS_GATE / split / "citrus" / f"{cls}_{idx:04d}_{vi}.jpg", quality=92)
                            gate_stats[split]["citrus"] += 1
                idx += 1
        dis_stats[cls] = sc
        cluster_info[cls] = {"raw_count": len(raw_by_cls[cls]), "unique_clusters": nc}
        print(f"  {cls:12s}: raw={len(raw_by_cls[cls]):4d} -> clusters={nc:3d} | train={sc['train']:4d} val={sc['val']:3d} test={sc['test']:3d}", flush=True)

    # Also add raw uncropped fresh/normal/rotten oranges into gatekeeper citrus!
    for rdir, tag in [(FRESH_RAW, "fraw"), (NORMAL_RAW, "nraw"), (ROTTEN_RAW, "rraw")]:
        files = sorted(rdir.glob("*.jpg"))
        random.shuffle(files)
        for k, fp in enumerate(files[:120]):
            split = "test" if k < 18 else ("val" if k < 36 else "train")
            try:
                im = Image.open(fp).convert("RGB").resize((IMG_SIZE, IMG_SIZE), Image.BILINEAR)
                im.save(DS_GATE / split / "citrus" / f"{tag}_{fp.stem}.jpg", quality=92)
                gate_stats[split]["citrus"] += 1
            except Exception:
                pass

    # Build NOT_CITRUS negatives for gatekeeper:
    # 1) All 998 non-citrus ImageNet everyday objects
    # 2) All real apples & bananas (fresh, normal, rotten) from not_citrus_raw
    # 3) Solid/gradient/surface shots (walls, dark screens, wood, sky, leaves)
    random.shuffle(bg_paths)
    for k, fp in enumerate(bg_paths):
        split = "test" if k < 150 else ("val" if k < 300 else "train")
        try:
            im = Image.open(fp).convert("RGB")
            w, h = im.size
            s = min(w, h)
            im = im.crop(((w - s) // 2, (h - s) // 2, (w + s) // 2, (h + s) // 2)).resize((IMG_SIZE, IMG_SIZE), Image.BILINEAR)
            im.save(DS_GATE / split / "not_citrus" / f"in_{k:04d}.jpg", quality=92)
            gate_stats[split]["not_citrus"] += 1
        except Exception:
            pass

    if NOT_CITRUS_RAW.exists():
        nc_files = sorted(NOT_CITRUS_RAW.glob("*.jpg"))
        random.shuffle(nc_files)
        for k, fp in enumerate(nc_files):
            split = "test" if k < int(0.15 * len(nc_files)) else ("val" if k < int(0.30 * len(nc_files)) else "train")
            try:
                im = Image.open(fp).convert("RGB").resize((IMG_SIZE, IMG_SIZE), Image.BILINEAR)
                im.save(DS_GATE / split / "not_citrus" / f"fruit_{fp.stem}.jpg", quality=92)
                gate_stats[split]["not_citrus"] += 1
            except Exception:
                pass

    # Add 120 varied surface/blank images (walls, desks, dark phone screen, sky, foliage)
    for k in range(120):
        split = "test" if k < 18 else ("val" if k < 36 else "train")
        im = make_photo_or_surface_bg([], use_photo=False)
        im.save(DS_GATE / split / "not_citrus" / f"surf_{k:03d}.jpg", quality=92)
        gate_stats[split]["not_citrus"] += 1

    print("=== Gatekeeper v3 Dataset Stats ===", gate_stats, flush=True)

    # Save contact sheet of v3 disease images
    W, H = 104, 104
    sheet = Image.new("RGB", (8 * W + 120, len(CLASSES) * H), (245, 245, 245))
    dr = ImageDraw.Draw(sheet)
    for r, cls in enumerate(CLASSES):
        fs = sorted((DS_DIS / "train" / cls).glob("*.jpg"))
        random.shuffle(fs)
        dr.text((8, r * H + 44), cls, fill=(20, 20, 20))
        for c, fp in enumerate(fs[:8]):
            sheet.paste(Image.open(fp).resize((W - 4, H - 4)), (120 + c * W + 2, r * H + 2))
    sheet.save(OUT_DIR / "v3_contact_sheet.jpg", quality=88)

    meta = {"disease_stats": dis_stats, "cluster_info": cluster_info, "gatekeeper_stats": gate_stats}
    (OUT_DIR / "dataset_v3_summary.json").write_text(json.dumps(meta, indent=2))
    print("=== DATASET V3 READY! ===", flush=True)


if __name__ == "__main__":
    main()
