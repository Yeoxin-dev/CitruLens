#!/usr/bin/env python3
"""
CitruLens Offline Citrus Peel Disease Model Training Pipeline
Architecture: MobileNetV2 (alpha=1.0, 224x224x3) -> LiteRT / TFLite (FP16 & Dynamic Quant)
Classes (alphabetical, matches labels.txt):
  0: black_spot
  1: canker
  2: greening
  3: healthy
  4: rotten_mold
"""
import hashlib
import json
import os
import random
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from PIL import Image
from sklearn.metrics import classification_report, confusion_matrix
import tensorflow as tf

SEED = 42
random.seed(SEED)
np.random.seed(SEED)
tf.random.set_seed(SEED)

BASE = Path("/home/antigravity/citrulens_ml")
DATA_DIR = BASE / "dataset"
OUT_DIR = BASE / "outputs"
HBS_DIR = BASE / "hbs_repo" / "Citrus_dataset - Copie"
FRESH_RAW = BASE / "fresh_oranges_raw"
ROTTEN_RAW = BASE / "rotten_oranges_raw"
ANN_DIR = BASE / "fresh_repo" / "Annotations"

CLASSES = ["black_spot", "canker", "greening", "healthy", "rotten_mold"]
IMG_SIZE = 224
BATCH_SIZE = 32
EPOCHS_HEAD = 10
EPOCHS_FINE = 12


def crop_remove_rotation_border(im: Image.Image, frac: float = 0.80) -> Image.Image:
    """
    Center-crop to square inside the fruit bounding region so diagonal black/white
    triangles left by pre-augmentation rotations don't leak class identity.
    """
    w, h = im.size
    side = int(min(w, h) * frac)
    side = max(side, 64)
    left = (w - side) // 2
    top = (h - side) // 2
    return im.crop((left, top, left + side, top + side)).resize((IMG_SIZE, IMG_SIZE), Image.BILINEAR)


def mask_extreme_corners_mean(im: Image.Image) -> Image.Image:
    """Replace near-pure-black or near-pure-white corner pixels with peel-border neutral color."""
    arr = np.array(im, dtype=np.uint8)
    gray = arr.mean(axis=2)
    mask = (gray < 14) | (gray > 246)
    if 0.02 < mask.mean() < 0.45:
        valid = arr[~mask]
        if len(valid) > 100:
            # Neutral warm gray prevents black-vs-white background shortcutting
            arr[mask] = np.array([128, 128, 128], dtype=np.uint8)
    return Image.fromarray(arr)


def file_md5(path: Path) -> str:
    return hashlib.md5(path.read_bytes()).hexdigest()


def build_dataset():
    if DATA_DIR.exists():
        shutil.rmtree(DATA_DIR)
    for split in ["train", "val", "test"]:
        for cls in CLASSES:
            (DATA_DIR / split / cls).mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # Collect (image_loader_fn, group_id, source_tag) per class
    class_items = {c: [] for c in CLASSES}
    seen_md5 = set()

    # 1. Black spot (HBS fruit jpgs, balanced cap 450)
    bs_files = sorted([
        p for p in (HBS_DIR / "Black spot").iterdir()
        if p.suffix.lower() in (".jpg", ".jpeg") and not p.name.startswith("74") and not p.name.startswith("78")
    ])
    random.shuffle(bs_files)
    for p in bs_files:
        if len(class_items["black_spot"]) >= 450:
            break
        h = file_md5(p)
        if h in seen_md5:
            continue
        seen_md5.add(h)
        class_items["black_spot"].append((("path", p), p.stem))

    # 2. Canker (HBS fruit jpgs, balanced cap 450)
    ck_files = sorted([
        p for p in (HBS_DIR / "Canker").iterdir()
        if p.suffix.lower() in (".jpg", ".jpeg")
    ])
    random.shuffle(ck_files)
    for p in ck_files:
        if len(class_items["canker"]) >= 450:
            break
        h = file_md5(p)
        if h in seen_md5:
            continue
        seen_md5.add(h)
        class_items["canker"].append((("path", p), p.stem))

    # 3. Greening (HBS fruit jpgs, all unique ~385)
    gr_files = sorted([
        p for p in (HBS_DIR / "Greening").iterdir()
        if p.suffix.lower() in (".jpg", ".jpeg")
    ])
    random.shuffle(gr_files)
    for p in gr_files:
        h = file_md5(p)
        if h in seen_md5:
            continue
        seen_md5.add(h)
        class_items["greening"].append((("path", p), p.stem))

    # 4. Healthy (fresh_oranges_raw crops + selected close-up HBS healthy oranges)
    for p in sorted(FRESH_RAW.glob("*.jpg")):
        xml_p = ANN_DIR / f"{p.stem}.xml"
        if not xml_p.exists():
            continue
        try:
            root = ET.parse(xml_p).getroot()
            for idx, obj in enumerate(root.findall("object")):
                if obj.find("name").text != "fresh_orange":
                    continue
                bb = obj.find("bndbox")
                box = tuple(int(float(bb.find(k).text)) for k in ("xmin", "ymin", "xmax", "ymax"))
                if (box[2] - box[0]) < 80 or (box[3] - box[1]) < 80:
                    continue
                class_items["healthy"].append((("crop", p, box), f"fresh_{p.stem}"))
        except Exception:
            pass
    # Also include close-up healthy photos from HBS (exclude distant orchard tree shots)
    closeup_healthy_ids = {
        "Healthy (10).jpg", "Healthy (11).jpg", "Healthy (12).jpg",
        "Healthy (13).jpg", "Healthy (14).jpg", "Healthy (15).jpg",
        "Healthy (16).jpg", "Healthy (17).jpg", "Healthy (19).jpg",
        "Healthy (20).jpg", "Healthy (22).jpg",
    }
    for name in sorted(closeup_healthy_ids):
        p = HBS_DIR / "healthy" / name
        if p.exists():
            class_items["healthy"].append((("path", p), f"hbs_h_{p.stem}"))

    # 5. Rotten / Mold (rotten_oranges_raw crops)
    for p in sorted(ROTTEN_RAW.glob("*.jpg")):
        xml_p = ANN_DIR / f"{p.stem}.xml"
        if not xml_p.exists():
            continue
        try:
            root = ET.parse(xml_p).getroot()
            for idx, obj in enumerate(root.findall("object")):
                if obj.find("name").text != "rotten_orange":
                    continue
                bb = obj.find("bndbox")
                box = tuple(int(float(bb.find(k).text)) for k in ("xmin", "ymin", "xmax", "ymax"))
                if (box[2] - box[0]) < 80 or (box[3] - box[1]) < 80:
                    continue
                class_items["rotten_mold"].append((("crop", p, box), f"rotten_{p.stem}"))
        except Exception:
            pass

    # Group-aware split: 70% train / 15% val / 15% test
    stats = {}
    samples_saved = {c: [] for c in CLASSES}
    for cls in CLASSES:
        items = class_items[cls]
        groups = {}
        for item, gid in items:
            groups.setdefault(gid, []).append(item)
        gkeys = sorted(groups.keys())
        random.shuffle(gkeys)
        n = len(gkeys)
        n_test = max(1, int(round(0.15 * n)))
        n_val = max(1, int(round(0.15 * n)))
        test_g = set(gkeys[:n_test])
        val_g = set(gkeys[n_test:n_test + n_val])

        split_counts = {"train": 0, "val": 0, "test": 0}
        counter = 0
        for gid, gitems in groups.items():
            split = "test" if gid in test_g else ("val" if gid in val_g else "train")
            for entry in gitems:
                try:
                    if entry[0] == "path":
                        im = Image.open(entry[1]).convert("RGB")
                    else:
                        _, p, (x1, y1, x2, y2) = entry
                        im = Image.open(p).convert("RGB")
                        im = im.crop((max(0, x1), max(0, y1), min(im.width, x2), min(im.height, y2)))
                    im = crop_remove_rotation_border(im, frac=0.78)
                    im = mask_extreme_corners_mean(im)
                    out_p = DATA_DIR / split / cls / f"{cls}_{counter:04d}.jpg"
                    im.save(out_p, quality=92)
                    if split == "test" and len(samples_saved[cls]) < 2:
                        samples_saved[cls].append(out_p)
                    split_counts[split] += 1
                    counter += 1
                except Exception:
                    continue
        stats[cls] = split_counts
        print(f"  {cls:14s}: train={split_counts['train']:3d}  val={split_counts['val']:3d}  test={split_counts['test']:3d}")

    # Copy 1 clean test sample per class into Flutter assets/samples for offline quick-test!
    app_samples = Path("/home/antigravity/citrulens/assets/samples")
    app_samples.mkdir(parents=True, exist_ok=True)
    for cls, plist in samples_saved.items():
        if plist:
            shutil.copy2(plist[0], app_samples / f"sample_{cls}.jpg")

    # Build visual sanity check sheet of preprocessed images
    W, H = 112, 112
    sheet = Image.new("RGB", (8 * W + 120, len(CLASSES) * H), (245, 245, 245))
    for r, cls in enumerate(CLASSES):
        files = sorted((DATA_DIR / "train" / cls).glob("*.jpg"))
        random.shuffle(files)
        for c, fp in enumerate(files[:8]):
            sheet.paste(Image.open(fp).resize((W - 4, H - 4)), (120 + c * W + 2, r * H + 2))
    sheet.save(OUT_DIR / "preprocessed_contact_sheet.jpg", quality=88)
    return stats


def make_datasets():
    train_ds = tf.keras.utils.image_dataset_from_directory(
        DATA_DIR / "train",
        labels="inferred",
        label_mode="categorical",
        class_names=CLASSES,
        image_size=(IMG_SIZE, IMG_SIZE),
        batch_size=BATCH_SIZE,
        shuffle=True,
        seed=SEED,
    )
    val_ds = tf.keras.utils.image_dataset_from_directory(
        DATA_DIR / "val",
        labels="inferred",
        label_mode="categorical",
        class_names=CLASSES,
        image_size=(IMG_SIZE, IMG_SIZE),
        batch_size=BATCH_SIZE,
        shuffle=False,
    )
    test_ds = tf.keras.utils.image_dataset_from_directory(
        DATA_DIR / "test",
        labels="inferred",
        label_mode="categorical",
        class_names=CLASSES,
        image_size=(IMG_SIZE, IMG_SIZE),
        batch_size=BATCH_SIZE,
        shuffle=False,
    )
    AUTOTUNE = tf.data.AUTOTUNE
    return (
        train_ds.cache().prefetch(AUTOTUNE),
        val_ds.cache().prefetch(AUTOTUNE),
        test_ds.cache().prefetch(AUTOTUNE),
    )


def build_model():
    # Data augmentation active only during training
    aug = tf.keras.Sequential([
        tf.keras.layers.RandomFlip("horizontal_and_vertical"),
        tf.keras.layers.RandomRotation(0.20, fill_mode="reflect"),
        tf.keras.layers.RandomZoom(0.12, fill_mode="reflect"),
        tf.keras.layers.RandomContrast(0.18),
        tf.keras.layers.RandomBrightness(0.15),
    ], name="augmentation")

    base = tf.keras.applications.MobileNetV2(
        input_shape=(IMG_SIZE, IMG_SIZE, 3),
        include_top=False,
        weights="imagenet",
        alpha=1.0,
    )
    base.trainable = False

    inputs = tf.keras.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="image_rgb")
    x = aug(inputs)
    # Normalize [0..255] -> [-1..1] inside model so runtime preprocessing is foolproof
    x = tf.keras.layers.Rescaling(1.0 / 127.5, offset=-1.0, name="mobilenet_rescale")(x)
    x = base(x, training=False)
    x = tf.keras.layers.GlobalAveragePooling2D()(x)
    x = tf.keras.layers.Dropout(0.35)(x)
    x = tf.keras.layers.Dense(128, activation="relu")(x)
    x = tf.keras.layers.Dropout(0.25)(x)
    outputs = tf.keras.layers.Dense(len(CLASSES), activation="softmax", name="probabilities")(x)

    model = tf.keras.Model(inputs, outputs, name="citrulens_mobilenetv2")
    return model, base


def build_inference_model(trained_model):
    """Strip training-only augmentation layer for crisp, minimal TFLite export."""
    inputs = tf.keras.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="image_rgb")
    x = trained_model.get_layer("mobilenet_rescale")(inputs)
    x = trained_model.get_layer("mobilenetv2_1.00_224")(x, training=False)
    # Re-apply head layers cleanly
    start = False
    for layer in trained_model.layers:
        if layer.name == "mobilenetv2_1.00_224":
            start = True
            continue
        if start:
            x = layer(x, training=False)
    return tf.keras.Model(inputs, x, name="citrulens_inference")


def main():
    print("=== Step 1: Building leak-free, border-cleaned dataset ===")
    stats = build_dataset()

    print("=== Step 2: Loading TF datasets ===")
    train_ds, val_ds, test_ds = make_datasets()

    # Compute class weights for balanced learning
    counts = np.array([stats[c]["train"] for c in CLASSES], dtype=np.float32)
    class_weight = {i: float(counts.sum() / (len(CLASSES) * counts[i])) for i in range(len(CLASSES))}
    print("Class weights:", class_weight)

    print("=== Step 3: Stage 1 - Training classification head ===")
    model, base = build_model()
    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=1e-3),
        loss="categorical_crossentropy",
        metrics=["accuracy"],
    )
    cbs = [
        tf.keras.callbacks.EarlyStopping(monitor="val_loss", patience=4, restore_best_weights=True),
    ]
    hist1 = model.fit(
        train_ds,
        validation_data=val_ds,
        epochs=EPOCHS_HEAD,
        class_weight=class_weight,
        callbacks=cbs,
        verbose=2,
    )

    print("=== Step 4: Stage 2 - Fine-tuning top MobileNetV2 blocks ===")
    base.trainable = True
    # Freeze early layers, fine-tune last 45 layers
    for layer in base.layers[:-45]:
        layer.trainable = False
    # Keep BatchNorm frozen for stability on small-to-medium datasets
    for layer in base.layers:
        if isinstance(layer, tf.keras.layers.BatchNormalization):
            layer.trainable = False

    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=1.2e-4),
        loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.05),
        metrics=["accuracy"],
    )
    cbs2 = [
        tf.keras.callbacks.EarlyStopping(monitor="val_loss", patience=5, restore_best_weights=True),
        tf.keras.callbacks.ReduceLROnPlateau(monitor="val_loss", factor=0.4, patience=2, min_lr=1e-6),
    ]
    hist2 = model.fit(
        train_ds,
        validation_data=val_ds,
        epochs=EPOCHS_FINE,
        class_weight=class_weight,
        callbacks=cbs2,
        verbose=2,
    )

    print("=== Step 5: Evaluating clean inference model on holdout test set ===")
    inf_model = build_inference_model(model)
    inf_model.compile(loss="categorical_crossentropy", metrics=["accuracy"])
    y_true, y_pred = [], []
    for bx, by in test_ds:
        probs = inf_model.predict(bx, verbose=0)
        y_true.extend(np.argmax(by.numpy(), axis=1))
        y_pred.extend(np.argmax(probs, axis=1))
    y_true = np.array(y_true)
    y_pred = np.array(y_pred)
    test_acc = float((y_true == y_pred).mean())
    report = classification_report(y_true, y_pred, target_names=CLASSES, output_dict=True)
    print(f"TEST ACCURACY (Keras): {test_acc:.4f}")
    print(classification_report(y_true, y_pred, target_names=CLASSES, digits=4))

    # Plot confusion matrix
    cm = confusion_matrix(y_true, y_pred)
    fig, ax = plt.subplots(figsize=(6.5, 5.5))
    im = ax.imshow(cm, cmap="YlGn")
    ax.set_xticks(range(len(CLASSES)))
    ax.set_yticks(range(len(CLASSES)))
    ax.set_xticklabels(CLASSES, rotation=30, ha="right")
    ax.set_yticklabels(CLASSES)
    for i in range(len(CLASSES)):
        for j in range(len(CLASSES)):
            ax.text(j, i, str(cm[i, j]), ha="center", va="center",
                    color="white" if cm[i, j] > cm.max() * 0.5 else "black", fontweight="bold")
    ax.set_xlabel("Predicted")
    ax.set_ylabel("True")
    ax.set_title(f"CitruLens Test Confusion Matrix (Acc: {test_acc*100:.1f}%)")
    fig.tight_layout()
    fig.savefig(OUT_DIR / "confusion_matrix.png", dpi=160)
    plt.close(fig)

    # Save Keras model
    inf_model.save(OUT_DIR / "citrulens_mobilenetv2.keras")

    print("=== Step 6: Exporting LiteRT / TFLite (FP16 quantized) ===")
    converter = tf.lite.TFLiteConverter.from_keras_model(inf_model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.target_spec.supported_types = [tf.float16]
    tflite_fp16 = converter.convert()
    tflite_path = OUT_DIR / "citrulens_model.tflite"
    tflite_path.write_bytes(tflite_fp16)
    size_mb = len(tflite_fp16) / (1024 * 1024)
    print(f"Exported TFLite FP16: {tflite_path} ({size_mb:.2f} MB)")

    # Verify TFLite inference matches Keras accuracy on EVERY test image!
    interp = tf.lite.Interpreter(model_path=str(tflite_path))
    interp.allocate_tensors()
    in_det = interp.get_input_details()[0]
    out_det = interp.get_output_details()[0]
    print("TFLite input:", in_det["shape"], in_det["dtype"])
    print("TFLite output:", out_det["shape"], out_det["dtype"])

    tflite_preds = []
    sample_verify = {}
    for bx, by in test_ds:
        arr = bx.numpy().astype(np.float32)
        for k in range(len(arr)):
            interp.set_tensor(in_det["index"], arr[k:k+1])
            interp.invoke()
            out = interp.get_tensor(out_det["index"])[0]
            tflite_preds.append(int(np.argmax(out)))
    tflite_acc = float((y_true == np.array(tflite_preds)).mean())
    print(f"TEST ACCURACY (TFLite FP16): {tflite_acc:.4f}")

    # Test bundled Flutter sample images explicitly
    app_samples = Path("/home/antigravity/citrulens/assets/samples")
    for cls in CLASSES:
        sp = app_samples / f"sample_{cls}.jpg"
        if sp.exists():
            arr = np.array(Image.open(sp).convert("RGB").resize((IMG_SIZE, IMG_SIZE)), dtype=np.float32)[None, ...]
            interp.set_tensor(in_det["index"], arr)
            interp.invoke()
            probs = interp.get_tensor(out_det["index"])[0]
            idx = int(np.argmax(probs))
            sample_verify[cls] = {"pred": CLASSES[idx], "confidence": float(probs[idx])}
            print(f"  Sample {cls:12s} -> {CLASSES[idx]:12s} ({probs[idx]*100:.1f}%)")

    # Copy model & labels directly to Flutter app assets
    app_models = Path("/home/antigravity/citrulens/assets/models")
    app_models.mkdir(parents=True, exist_ok=True)
    shutil.copy2(tflite_path, app_models / "citrulens_model.tflite")
    (app_models / "labels.txt").write_text("\n".join(CLASSES) + "\n")

    # Save metadata JSON for transparency & app info screen
    meta = {
        "model_name": "CitruLens MobileNetV2",
        "version": "1.0.0",
        "architecture": "MobileNetV2 (alpha=1.0, transfer learning + fine-tuning)",
        "format": "TensorFlow Lite / LiteRT (FP16 Quantized)",
        "input_size": [IMG_SIZE, IMG_SIZE, 3],
        "input_range": "RGB float32 [0.0, 255.0] (internal Rescaling to [-1.0, 1.0])",
        "classes": CLASSES,
        "file_size_mb": round(size_mb, 2),
        "test_accuracy_keras": round(test_acc, 4),
        "test_accuracy_tflite": round(tflite_acc, 4),
        "dataset_splits": stats,
        "total_images": sum(sum(v.values()) for v in stats.values()),
        "classification_report": report,
        "sample_verification": sample_verify,
        "confusion_matrix": cm.tolist(),
        "history": {
            "stage1_val_acc": [round(float(x), 4) for x in hist1.history.get("val_accuracy", [])],
            "stage2_val_acc": [round(float(x), 4) for x in hist2.history.get("val_accuracy", [])],
        },
    }
    (OUT_DIR / "model_metadata.json").write_text(json.dumps(meta, indent=2))
    (app_models / "model_metadata.json").write_text(json.dumps(meta, indent=2))
    print("=== DONE! Model & metadata saved to Flutter assets/models/ ===")


if __name__ == "__main__":
    main()
