#!/usr/bin/env python3
"""
Fast CitruLens MobileNetV2 training reusing prepared border-cleaned dataset/.
Saves best checkpoint after every epoch, evaluates on holdout test set,
exports FP16 TFLite/LiteRT model, verifies parity, and copies to Flutter assets.
"""
import json
import random
import shutil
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
OUT_DIR.mkdir(parents=True, exist_ok=True)

CLASSES = ["black_spot", "canker", "greening", "healthy", "rotten_mold"]
IMG_SIZE = 224
BATCH_SIZE = 32
EPOCHS_HEAD = 4
EPOCHS_FINE = 5


def main():
    train_ds = tf.keras.utils.image_dataset_from_directory(
        DATA_DIR / "train",
        labels="inferred",
        label_mode="categorical",
        class_names=CLASSES,
        image_size=(IMG_SIZE, IMG_SIZE),
        batch_size=BATCH_SIZE,
        shuffle=True,
        seed=SEED,
    ).cache().prefetch(tf.data.AUTOTUNE)

    val_ds = tf.keras.utils.image_dataset_from_directory(
        DATA_DIR / "val",
        labels="inferred",
        label_mode="categorical",
        class_names=CLASSES,
        image_size=(IMG_SIZE, IMG_SIZE),
        batch_size=BATCH_SIZE,
        shuffle=False,
    ).cache().prefetch(tf.data.AUTOTUNE)

    test_ds = tf.keras.utils.image_dataset_from_directory(
        DATA_DIR / "test",
        labels="inferred",
        label_mode="categorical",
        class_names=CLASSES,
        image_size=(IMG_SIZE, IMG_SIZE),
        batch_size=BATCH_SIZE,
        shuffle=False,
    ).cache().prefetch(tf.data.AUTOTUNE)

    stats = {}
    for cls in CLASSES:
        stats[cls] = {
            s: len(list((DATA_DIR / s / cls).glob("*.jpg")))
            for s in ("train", "val", "test")
        }
    counts = np.array([stats[c]["train"] for c in CLASSES], dtype=np.float32)
    class_weight = {i: float(counts.sum() / (len(CLASSES) * counts[i])) for i in range(len(CLASSES))}
    print("Dataset stats:", stats, flush=True)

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
    x = tf.keras.layers.Rescaling(1.0 / 127.5, offset=-1.0, name="mobilenet_rescale")(x)
    x = base(x, training=False)
    x = tf.keras.layers.GlobalAveragePooling2D()(x)
    x = tf.keras.layers.Dropout(0.35)(x)
    x = tf.keras.layers.Dense(128, activation="relu")(x)
    x = tf.keras.layers.Dropout(0.25)(x)
    outputs = tf.keras.layers.Dense(len(CLASSES), activation="softmax", name="probabilities")(x)
    model = tf.keras.Model(inputs, outputs, name="citrulens_mobilenetv2")

    # Stage 1: Head warmup
    print("=== Stage 1: Head Warmup ===", flush=True)
    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=1.2e-3),
        loss="categorical_crossentropy",
        metrics=["accuracy"],
    )
    ckpt1 = str(OUT_DIR / "best_stage1.weights.h5")
    hist1 = model.fit(
        train_ds,
        validation_data=val_ds,
        epochs=EPOCHS_HEAD,
        class_weight=class_weight,
        callbacks=[
            tf.keras.callbacks.ModelCheckpoint(ckpt1, monitor="val_accuracy", save_best_only=True, save_weights_only=True),
        ],
        verbose=2,
    )
    model.load_weights(ckpt1)

    # Stage 2: Fine-tune top 35 layers (BN frozen)
    print("=== Stage 2: Fine-Tuning ===", flush=True)
    base.trainable = True
    for layer in base.layers[:-35]:
        layer.trainable = False
    for layer in base.layers:
        if isinstance(layer, tf.keras.layers.BatchNormalization):
            layer.trainable = False

    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=1.0e-4),
        loss=tf.keras.losses.CategoricalCrossentropy(label_smoothing=0.05),
        metrics=["accuracy"],
    )
    ckpt2 = str(OUT_DIR / "best_stage2.weights.h5")
    hist2 = model.fit(
        train_ds,
        validation_data=val_ds,
        epochs=EPOCHS_FINE,
        class_weight=class_weight,
        callbacks=[
            tf.keras.callbacks.ModelCheckpoint(ckpt2, monitor="val_accuracy", save_best_only=True, save_weights_only=True),
        ],
        verbose=2,
    )
    if Path(ckpt2).exists():
        model.load_weights(ckpt2)

    # Build clean inference-only model (strips Random* augmentation layers)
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
    inf_model = tf.keras.Model(inf_in, y, name="citrulens_inference")

    # Evaluate on holdout test set
    print("=== Evaluating Keras Inference Model ===", flush=True)
    y_true, y_pred = [], []
    for bx, by in test_ds:
        probs = inf_model.predict(bx, verbose=0)
        y_true.extend(np.argmax(by.numpy(), axis=1))
        y_pred.extend(np.argmax(probs, axis=1))
    y_true = np.array(y_true)
    y_pred = np.array(y_pred)
    test_acc = float((y_true == y_pred).mean())
    report = classification_report(y_true, y_pred, target_names=CLASSES, output_dict=True)
    print(f"TEST ACCURACY (Keras): {test_acc:.4f}", flush=True)
    print(classification_report(y_true, y_pred, target_names=CLASSES, digits=4), flush=True)

    # Confusion matrix PNG
    cm = confusion_matrix(y_true, y_pred)
    fig, ax = plt.subplots(figsize=(6.5, 5.5))
    ax.imshow(cm, cmap="YlGn")
    ax.set_xticks(range(len(CLASSES)))
    ax.set_yticks(range(len(CLASSES)))
    ax.set_xticklabels(CLASSES, rotation=28, ha="right")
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

    # Export Keras & FP16 LiteRT / TFLite
    inf_model.save(OUT_DIR / "citrulens_mobilenetv2.keras")
    print("=== Exporting FP16 TFLite Model ===", flush=True)
    converter = tf.lite.TFLiteConverter.from_keras_model(inf_model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.target_spec.supported_types = [tf.float16]
    tflite_bytes = converter.convert()
    tflite_path = OUT_DIR / "citrulens_model.tflite"
    tflite_path.write_bytes(tflite_bytes)
    size_mb = len(tflite_bytes) / (1024 * 1024)
    print(f"Exported TFLite FP16: {tflite_path} ({size_mb:.2f} MB)", flush=True)

    # Verify TFLite runtime parity on every holdout test image
    interp = tf.lite.Interpreter(model_path=str(tflite_path))
    interp.allocate_tensors()
    in_det = interp.get_input_details()[0]
    out_det = interp.get_output_details()[0]
    print(f"TFLite input={in_det['shape']} {in_det['dtype']} output={out_det['shape']} {out_det['dtype']}", flush=True)

    tflite_preds = []
    for bx, _ in test_ds:
        arr = bx.numpy().astype(np.float32)
        for k in range(len(arr)):
            interp.set_tensor(in_det["index"], arr[k:k+1])
            interp.invoke()
            tflite_preds.append(int(np.argmax(interp.get_tensor(out_det["index"])[0])))
    tflite_acc = float((y_true == np.array(tflite_preds)).mean())
    print(f"TEST ACCURACY (TFLite FP16): {tflite_acc:.4f}", flush=True)

    # Verify bundled Flutter sample images
    app_samples = Path("/home/antigravity/citrulens/assets/samples")
    sample_verify = {}
    for cls in CLASSES:
        sp = app_samples / f"sample_{cls}.jpg"
        if sp.exists():
            arr = np.array(Image.open(sp).convert("RGB").resize((IMG_SIZE, IMG_SIZE)), dtype=np.float32)[None, ...]
            interp.set_tensor(in_det["index"], arr)
            interp.invoke()
            probs = interp.get_tensor(out_det["index"])[0]
            idx = int(np.argmax(probs))
            sample_verify[cls] = {"pred": CLASSES[idx], "confidence": round(float(probs[idx]), 4)}
            print(f"  Sample {cls:12s} -> {CLASSES[idx]:12s} ({probs[idx]*100:.1f}%)", flush=True)

    # Copy into Flutter assets/models/
    app_models = Path("/home/antigravity/citrulens/assets/models")
    app_models.mkdir(parents=True, exist_ok=True)
    shutil.copy2(tflite_path, app_models / "citrulens_model.tflite")
    (app_models / "labels.txt").write_text("\n".join(CLASSES) + "\n")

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
    print("=== COMPLETE! ===", flush=True)


if __name__ == "__main__":
    main()
