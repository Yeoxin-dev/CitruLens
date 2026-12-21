#!/usr/bin/env python3
"""
CitruLens v3 Dedicated Binary Citrus Gatekeeper Trainer (Resumable)
Classes (alphabetical):
  0: citrus      (ALL 5 citrus conditions incl. rotten_mold & greening!)
  1: not_citrus  (998 ImageNet objects excl. orange/lemon + apples + bananas + surfaces)
Architecture: MobileNetV2 (alpha=0.75, 224x224x3) -> FP16 TFLite (~2.8 MB!)
"""
import argparse
import json
import random
from pathlib import Path

import numpy as np
from PIL import Image
from sklearn.metrics import classification_report, confusion_matrix
import tensorflow as tf

SEED = 2026
random.seed(SEED)
np.random.seed(SEED)
tf.random.set_seed(SEED)

BASE = Path("/home/antigravity/citrulens_ml")
DS_GATE = BASE / "dataset_gatekeeper_v3"
OUT_DIR = BASE / "outputs_v3"
OUT_DIR.mkdir(parents=True, exist_ok=True)
CLASSES = ["citrus", "not_citrus"]
IMG_SIZE = 224
BATCH_SIZE = 32


def build_model():
    aug = tf.keras.Sequential([
        tf.keras.layers.RandomFlip("horizontal_and_vertical"),
        tf.keras.layers.RandomRotation(0.20, fill_mode="reflect"),
        tf.keras.layers.RandomZoom(0.15, fill_mode="reflect"),
        tf.keras.layers.RandomContrast(0.20),
        tf.keras.layers.RandomBrightness(0.18),
    ], name="augmentation")
    base = tf.keras.applications.MobileNetV2(
        input_shape=(IMG_SIZE, IMG_SIZE, 3), include_top=False, weights="imagenet", alpha=0.75
    )
    inputs = tf.keras.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="image_rgb")
    x = aug(inputs)
    x = tf.keras.layers.Rescaling(1.0 / 127.5, offset=-1.0, name="gate_rescale")(x)
    x = base(x, training=False)
    x = tf.keras.layers.GlobalAveragePooling2D()(x)
    x = tf.keras.layers.Dropout(0.35)(x)
    x = tf.keras.layers.Dense(96, activation="relu")(x)
    x = tf.keras.layers.Dropout(0.20)(x)
    outputs = tf.keras.layers.Dense(2, activation="softmax", name="probabilities")(x)
    return tf.keras.Model(inputs, outputs, name="citrus_gatekeeper_v3"), base


def make_ds(split, shuffle=False):
    return tf.keras.utils.image_dataset_from_directory(
        DS_GATE / split, labels="inferred", label_mode="categorical",
        class_names=CLASSES, image_size=(IMG_SIZE, IMG_SIZE),
        batch_size=BATCH_SIZE, shuffle=shuffle, seed=SEED,
    ).cache().prefetch(tf.data.AUTOTUNE)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stage", choices=["train", "export"], required=True)
    args = ap.parse_args()

    model, base = build_model()
    ckpt = str(OUT_DIR / "gate_v3_best.weights.h5")

    if args.stage == "train":
        train_ds = make_ds("train", shuffle=True)
        val_ds = make_ds("val", shuffle=False)
        n_cit = len(list((DS_GATE / "train" / "citrus").glob("*.jpg")))
        n_not = len(list((DS_GATE / "train" / "not_citrus").glob("*.jpg")))
        tot = n_cit + n_not
        cw = {0: tot / (2.0 * n_cit), 1: tot / (2.0 * n_not)}
        print(f"Gatekeeper train counts: citrus={n_cit}, not_citrus={n_not}, cw={cw}", flush=True)

        # Stage 1: Head (3 epochs)
        base.trainable = False
        model.compile(
            optimizer=tf.keras.optimizers.Adam(learning_rate=1.2e-3),
            loss="categorical_crossentropy",
            metrics=["accuracy"],
        )
        model.fit(
            train_ds, validation_data=val_ds, epochs=3, class_weight=cw,
            callbacks=[tf.keras.callbacks.ModelCheckpoint(ckpt, monitor="val_accuracy", save_best_only=True, save_weights_only=True)],
            verbose=2,
        )
        model.load_weights(ckpt)

        # Stage 2: Fine-tune top 30 layers (3 epochs)
        base.trainable = True
        for layer in base.layers[:-30]:
            layer.trainable = False
        for layer in base.layers:
            if isinstance(layer, tf.keras.layers.BatchNormalization):
                layer.trainable = False
        model.compile(
            optimizer=tf.keras.optimizers.Adam(learning_rate=1.0e-4),
            loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.04),
            metrics=["accuracy"],
        )
        model.fit(
            train_ds, validation_data=val_ds, epochs=3, class_weight=cw,
            callbacks=[tf.keras.callbacks.ModelCheckpoint(ckpt, monitor="val_accuracy", save_best_only=True, save_weights_only=True)],
            verbose=2,
        )
        print("=== GATEKEEPER V3 TRAINING COMPLETE ===", flush=True)
    else:
        model.load_weights(ckpt)
        base_name = base.name
        inf_in = tf.keras.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="image_rgb")
        y = model.get_layer("gate_rescale")(inf_in)
        y = model.get_layer(base_name)(y, training=False)
        started = False
        for layer in model.layers:
            if layer.name == base_name:
                started = True
                continue
            if started:
                y = layer(y, training=False)
        inf_model = tf.keras.Model(inf_in, y, name="citrus_gatekeeper_v3_inf")

        converter = tf.lite.TFLiteConverter.from_keras_model(inf_model)
        converter.optimizations = [tf.lite.Optimize.DEFAULT]
        converter.target_spec.supported_types = [tf.float16]
        tfl_bytes = converter.convert()
        tfl_path = OUT_DIR / "citrus_gatekeeper_v3.tflite"
        tfl_path.write_bytes(tfl_bytes)
        size_mb = len(tfl_bytes) / (1024 * 1024)
        print(f"Exported Gatekeeper v3 TFLite FP16: {size_mb:.2f} MB", flush=True)

        # Evaluate on holdout test set
        test_ds = make_ds("test", shuffle=False)
        interp = tf.lite.Interpreter(model_path=str(tfl_path))
        interp.allocate_tensors()
        in_d, out_d = interp.get_input_details()[0], interp.get_output_details()[0]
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
        print(f"GATEKEEPER V3 TEST ACCURACY: {acc:.4f}", flush=True)
        print(classification_report(y_true, y_pred, target_names=CLASSES, digits=4), flush=True)
        print("Confusion matrix:\n", confusion_matrix(y_true, y_pred), flush=True)

        def check_img(im_pil):
            arr = np.array(im_pil.convert("RGB").resize((IMG_SIZE, IMG_SIZE)), dtype=np.float32)[None, ...]
            interp.set_tensor(in_d["index"], arr)
            interp.invoke()
            p = interp.get_tensor(out_d["index"])[0]
            return float(p[0])  # P(citrus)

        # Explicit check on ALL 5 disease classes + non_citrus_test apples/bananas + solid surfaces
        dis_test = BASE / "dataset_v3" / "test"
        print("=== Gatekeeper v3 Per-Class Citrus Recall ===", flush=True)
        for cls in ["black_spot", "canker", "greening", "healthy", "rotten_mold"]:
            fs = sorted((dis_test / cls).glob("*.jpg"))[:30]
            ok = sum(1 for f in fs if check_img(Image.open(f)) >= 0.5)
            print(f"  {cls:12s}: {ok}/{len(fs)} ({ok/max(1,len(fs))*100:.1f}%)", flush=True)

        nc_fs = sorted((BASE / "non_citrus_test").glob("*.jpg"))
        nc_rej = sum(1 for f in nc_fs if check_img(Image.open(f)) < 0.5)
        print(f"  non_citrus_test (apples+bananas): {nc_rej}/{len(nc_fs)} rejected", flush=True)

        meta = {
            "model_name": "CitruLens Citrus Gatekeeper v3",
            "architecture": "MobileNetV2 (alpha=0.75, binary citrus vs not_citrus)",
            "file_size_mb": round(size_mb, 2),
            "test_accuracy": round(acc, 4),
            "classification_report": classification_report(y_true, y_pred, target_names=CLASSES, output_dict=True),
        }
        (OUT_DIR / "gatekeeper_metadata_v3.json").write_text(json.dumps(meta, indent=2))
        print("=== GATEKEEPER V3 EXPORT COMPLETE ===", flush=True)


if __name__ == "__main__":
    main()
