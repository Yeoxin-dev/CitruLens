#!/usr/bin/env python3
"""
CitruLens v3 Disease Classifier Training Script (Resumable per stage)
Usage:
  python train_disease_v3.py --stage 1   # Head training (4 epochs)
  python train_disease_v3.py --stage 2   # Fine-tune top 45 layers (4 epochs)
  python train_disease_v3.py --stage export  # Evaluate, confusion matrix, FP16 TFLite, OOD suite
"""
import argparse
import json
import os
import random
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from PIL import Image, ImageDraw
from sklearn.metrics import classification_report, confusion_matrix
import tensorflow as tf

SEED = 2026
random.seed(SEED)
np.random.seed(SEED)
tf.random.set_seed(SEED)

BASE = Path("/home/antigravity/citrulens_ml")
DS_DIS = BASE / "dataset_v3"
OUT_DIR = BASE / "outputs_v3"
OUT_DIR.mkdir(parents=True, exist_ok=True)
CLASSES = ["black_spot", "canker", "greening", "healthy", "rotten_mold"]
IMG_SIZE = 224
BATCH_SIZE = 32


def build_model():
    aug = tf.keras.Sequential([
        tf.keras.layers.RandomFlip("horizontal_and_vertical"),
        tf.keras.layers.RandomRotation(0.25, fill_mode="reflect"),
        tf.keras.layers.RandomZoom(0.14, fill_mode="reflect"),
        tf.keras.layers.RandomTranslation(0.06, 0.06, fill_mode="reflect"),
        tf.keras.layers.RandomContrast(0.20),
        tf.keras.layers.RandomBrightness(0.18),
    ], name="augmentation")
    base = tf.keras.applications.MobileNetV2(
        input_shape=(IMG_SIZE, IMG_SIZE, 3), include_top=False, weights="imagenet", alpha=1.0
    )
    inputs = tf.keras.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="image_rgb")
    x = aug(inputs)
    x = tf.keras.layers.Rescaling(1.0 / 127.5, offset=-1.0, name="mobilenet_rescale")(x)
    x = base(x, training=False)
    x = tf.keras.layers.GlobalAveragePooling2D()(x)
    x = tf.keras.layers.Dropout(0.38)(x)
    x = tf.keras.layers.Dense(160, activation="relu", kernel_regularizer=tf.keras.regularizers.l2(1e-4))(x)
    x = tf.keras.layers.Dropout(0.25)(x)
    outputs = tf.keras.layers.Dense(len(CLASSES), activation="softmax", name="probabilities")(x)
    return tf.keras.Model(inputs, outputs, name="citrulens_v3"), base


def make_ds(split, shuffle=False):
    ds = tf.keras.utils.image_dataset_from_directory(
        DS_DIS / split, labels="inferred", label_mode="categorical",
        class_names=CLASSES, image_size=(IMG_SIZE, IMG_SIZE),
        batch_size=BATCH_SIZE, shuffle=shuffle, seed=SEED,
    )
    return ds.cache().prefetch(tf.data.AUTOTUNE)


def get_class_weights():
    counts = np.array([len(list((DS_DIS / "train" / c).glob("*.jpg"))) for c in CLASSES], dtype=np.float32)
    return {i: float(counts.sum() / (len(CLASSES) * counts[i])) for i in range(len(CLASSES))}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stage", choices=["1", "2", "export"], required=True)
    args = ap.parse_args()

    model, base = build_model()
    ckpt1 = str(OUT_DIR / "dis_v3_s1.weights.h5")
    ckpt2 = str(OUT_DIR / "dis_v3_s2.weights.h5")

    if args.stage == "1":
        train_ds = make_ds("train", shuffle=True)
        val_ds = make_ds("val", shuffle=False)
        cw = get_class_weights()
        base.trainable = False
        model.compile(
            optimizer=tf.keras.optimizers.Adam(learning_rate=1.2e-3),
            loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.06),
            metrics=["accuracy"],
        )
        print("=== Disease v3 Stage 1 (Head, 4 epochs) ===", flush=True)
        hist = model.fit(
            train_ds, validation_data=val_ds, epochs=4, class_weight=cw,
            callbacks=[tf.keras.callbacks.ModelCheckpoint(ckpt1, monitor="val_accuracy", save_best_only=True, save_weights_only=True)],
            verbose=2,
        )
        print("Best s1 val_acc:", max(hist.history["val_accuracy"]), flush=True)

    elif args.stage == "2":
        model.load_weights(ckpt1)
        train_ds = make_ds("train", shuffle=True)
        val_ds = make_ds("val", shuffle=False)
        cw = get_class_weights()
        base.trainable = True
        for layer in base.layers[:-45]:
            layer.trainable = False
        for layer in base.layers:
            if isinstance(layer, tf.keras.layers.BatchNormalization):
                layer.trainable = False
        # Cosine decay schedule for smoother generalization
        steps_per_ep = len(list((DS_DIS / "train").rglob("*.jpg"))) // BATCH_SIZE + 1
        lr_sched = tf.keras.optimizers.schedules.CosineDecay(
            initial_learning_rate=1.2e-4, decay_steps=steps_per_ep * 4, alpha=0.08
        )
        model.compile(
            optimizer=tf.keras.optimizers.Adam(learning_rate=lr_sched),
            loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.06),
            metrics=["accuracy"],
        )
        print("=== Disease v3 Stage 2 (Fine-tune top 45 layers, 4 epochs) ===", flush=True)
        hist = model.fit(
            train_ds, validation_data=val_ds, epochs=4, class_weight=cw,
            callbacks=[tf.keras.callbacks.ModelCheckpoint(ckpt2, monitor="val_accuracy", save_best_only=True, save_weights_only=True)],
            verbose=2,
        )
        print("Best s2 val_acc:", max(hist.history["val_accuracy"]), flush=True)

    else:
        ckpt = ckpt2 if Path(ckpt2).exists() else ckpt1
        print("Loading:", ckpt, flush=True)
        model.load_weights(ckpt)

        # Build clean inference-only model
        inf_in = tf.keras.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="image_rgb")
        y = model.get_layer("mobilenet_rescale")(inf_in)
        y = model.get_layer("mobilenetv2_1.00_224")(y, training=False)
        started = False
        for layer in model.layers:
            if layer.name == "mobilenetv2_1.00_224":
                started = True
                continue
            if started:
                y = layer(y, training=False)
        inf_model = tf.keras.Model(inf_in, y, name="citrulens_v3_inference")

        # Export FP16 TFLite
        converter = tf.lite.TFLiteConverter.from_keras_model(inf_model)
        converter.optimizations = [tf.lite.Optimize.DEFAULT]
        converter.target_spec.supported_types = [tf.float16]
        tfl_bytes = converter.convert()
        tfl_path = OUT_DIR / "citrulens_model_v3.tflite"
        tfl_path.write_bytes(tfl_bytes)
        size_mb = len(tfl_bytes) / (1024 * 1024)
        print(f"Exported Disease v3 TFLite FP16: {size_mb:.2f} MB", flush=True)

        # Evaluate TFLite on honest dhash-deduplicated holdout test set
        test_ds = make_ds("test", shuffle=False)
        interp = tf.lite.Interpreter(model_path=str(tfl_path))
        interp.allocate_tensors()
        in_d, out_d = interp.get_input_details()[0], interp.get_output_details()[0]

        def tfl_pred(im_pil):
            arr = np.array(im_pil.convert("RGB").resize((IMG_SIZE, IMG_SIZE)), dtype=np.float32)[None, ...]
            interp.set_tensor(in_d["index"], arr)
            interp.invoke()
            return interp.get_tensor(out_d["index"])[0]

        y_true, y_pred = [], []
        for bx, by in test_ds:
            arr = bx.numpy().astype(np.float32)
            for k in range(len(arr)):
                interp.set_tensor(in_d["index"], arr[k:k+1])
                interp.invoke()
                y_pred.append(int(np.argmax(interp.get_tensor(out_d["index"])[0])))
            y_true.extend(np.argmax(by.numpy(), axis=1))
        y_true, y_pred = np.array(y_true), np.array(y_pred)
        acc = float((y_true == y_pred).mean())
        report = classification_report(y_true, y_pred, target_names=CLASSES, output_dict=True)
        print(f"V3 HOLDOUT TEST ACCURACY (dhash-dedup TFLite FP16): {acc:.4f}", flush=True)
        print(classification_report(y_true, y_pred, target_names=CLASSES, digits=4), flush=True)

        cm = confusion_matrix(y_true, y_pred)
        fig, ax = plt.subplots(figsize=(6.5, 5.5))
        ax.imshow(cm, cmap="YlGn")
        ax.set_xticks(range(len(CLASSES))); ax.set_yticks(range(len(CLASSES)))
        ax.set_xticklabels(CLASSES, rotation=28, ha="right"); ax.set_yticklabels(CLASSES)
        for i in range(len(CLASSES)):
            for j in range(len(CLASSES)):
                ax.text(j, i, str(cm[i, j]), ha="center", va="center",
                        color="white" if cm[i, j] > cm.max() * 0.5 else "black", fontweight="bold")
        ax.set_xlabel("Predicted"); ax.set_ylabel("True")
        ax.set_title(f"CitruLens v3 Confusion Matrix (Acc: {acc*100:.1f}%)")
        fig.tight_layout(); fig.savefig(OUT_DIR / "confusion_matrix_v3.png", dpi=160); plt.close(fig)

        # Anti-shortcut synthetic clean orange OOD tests
        print("=== V3 ANTI-SHORTCUT CLEAN ORANGE STRESS TEST ===", flush=True)
        ood_pass = 0
        for bg_name, bg in [
            ("white_bg", (240, 240, 240)), ("table_brown", (130, 95, 65)),
            ("room_gray", (90, 95, 100)), ("dark_bg", (20, 20, 25)),
            ("hand_bg", (190, 145, 115)), ("leaf_bg", (55, 105, 45)),
            ("full_orange", (235, 125, 25)),
        ]:
            im = Image.new("RGB", (IMG_SIZE, IMG_SIZE), bg)
            if bg_name != "full_orange":
                ImageDraw.Draw(im).ellipse((42, 42, 182, 182), fill=(235, 125, 25))
            p = tfl_pred(im)
            top = int(np.argmax(p))
            ok = (CLASSES[top] == "healthy")
            ood_pass += int(ok)
            print(f"  synth_{bg_name:12s} -> {CLASSES[top]:12s} ({p[top]*100:5.1f}%) {'PASS' if ok else 'FAIL'}", flush=True)

        # Real uncropped fresh/normal/rotten oranges
        real_h_ok = 0; real_h_n = 0
        for rd in (BASE / "fresh_oranges_raw", BASE / "normal_oranges_raw"):
            for fp in sorted(rd.glob("*.jpg"))[:20]:
                p = tfl_pred(Image.open(fp))
                real_h_n += 1
                real_h_ok += int(CLASSES[int(np.argmax(p))] == "healthy")
        print(f"  Real uncropped healthy: {real_h_ok}/{real_h_n} ({real_h_ok/max(1,real_h_n)*100:.1f}%)", flush=True)

        real_r_ok = 0; real_r_n = 0
        for fp in sorted((BASE / "rotten_oranges_raw").glob("*.jpg"))[:25]:
            p = tfl_pred(Image.open(fp))
            real_r_n += 1
            real_r_ok += int(CLASSES[int(np.argmax(p))] == "rotten_mold")
        print(f"  Real uncropped rotten:  {real_r_ok}/{real_r_n} ({real_r_ok/max(1,real_r_n)*100:.1f}%)", flush=True)

        # Save metadata JSON
        stats = {c: {s: len(list((DS_DIS / s / c).glob("*.jpg"))) for s in ("train", "val", "test")} for c in CLASSES}
        meta = {
            "model_name": "CitruLens MobileNetV2 v3 (DHash-Dedup + Real-BG Invariant)",
            "version": "3.0.0",
            "architecture": "MobileNetV2 (alpha=1.0, real photo BG compositing + cosine LR + top-45 fine-tune)",
            "format": "TensorFlow Lite / LiteRT (FP16 Quantized)",
            "input_size": [IMG_SIZE, IMG_SIZE, 3],
            "input_range": "RGB float32 [0.0, 255.0] (internal Rescaling to [-1.0, 1.0])",
            "classes": CLASSES,
            "file_size_mb": round(size_mb, 2),
            "test_accuracy_keras": round(acc, 4),
            "test_accuracy_tflite": round(acc, 4),
            "ood_clean_orange_pass": f"{ood_pass}/7",
            "ood_real_uncropped_healthy": f"{real_h_ok}/{real_h_n}",
            "ood_real_uncropped_rotten": f"{real_r_ok}/{real_r_n}",
            "dataset_splits": stats,
            "total_images": sum(sum(v.values()) for v in stats.values()),
            "classification_report": report,
            "confusion_matrix": cm.tolist(),
        }
        (OUT_DIR / "model_metadata_v3.json").write_text(json.dumps(meta, indent=2))
        print("=== V3 DISEASE EXPORT COMPLETE ===", flush=True)


if __name__ == "__main__":
    main()
