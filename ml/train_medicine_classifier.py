"""Train the medicine-pack classifier (Module 10, ML component) and export it for the phone.

Transfer learning: MobileNetV3-Small pre-trained on ImageNet, new classification head,
then fine-tuning of the top layers. Output: TFLite model + labels + accuracy report and
confusion matrix for the project report.

Run on Google Colab (free GPU): Runtime -> Change runtime type -> T4 GPU, upload the
dataset zip, then:
    !python train_medicine_classifier.py --data /content/dataset --out /content/out

Dataset layout (see ml/README.md for how to photograph it):
    dataset/
      dolo_650/      img001.jpg ...   (60+ photos per class)
      pan_40/        ...
      ...
"""
from __future__ import annotations

import argparse
import json
import os
import random
from pathlib import Path

IMG_SIZE = 224
SEED = 42


def split_files(data_dir: Path, val: float, test: float) -> dict[str, list[tuple[str, int]]]:
    """Stratified split per class, so every class is in train, validation and test."""
    classes = sorted(d.name for d in data_dir.iterdir() if d.is_dir())
    if len(classes) < 2:
        raise SystemExit(f"Need at least 2 class folders in {data_dir}")
    rng = random.Random(SEED)
    splits = {"train": [], "val": [], "test": []}
    for idx, name in enumerate(classes):
        files = sorted(str(p) for p in (data_dir / name).iterdir()
                       if p.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp"))
        if len(files) < 10:
            raise SystemExit(f"Class '{name}' has only {len(files)} photos; collect at least 10 (60+ recommended)")
        rng.shuffle(files)
        n_test, n_val = max(1, round(len(files) * test)), max(1, round(len(files) * val))
        splits["test"] += [(f, idx) for f in files[:n_test]]
        splits["val"] += [(f, idx) for f in files[n_test:n_test + n_val]]
        splits["train"] += [(f, idx) for f in files[n_test + n_val:]]
    splits["classes"] = classes
    return splits


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True, type=Path)
    parser.add_argument("--out", default="out", type=Path)
    parser.add_argument("--epochs", type=int, default=15)
    parser.add_argument("--fine_tune_epochs", type=int, default=10)
    parser.add_argument("--batch", type=int, default=32)
    args = parser.parse_args()

    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    import numpy as np
    import tensorflow as tf
    from sklearn.metrics import classification_report, confusion_matrix

    tf.keras.utils.set_random_seed(SEED)
    args.out.mkdir(parents=True, exist_ok=True)
    splits = split_files(args.data, val=0.15, test=0.15)
    classes = splits.pop("classes")
    print({k: len(v) for k, v in splits.items()}, "images,", len(classes), "classes")

    def load(path, label):
        img = tf.io.decode_image(tf.io.read_file(path), channels=3, expand_animations=False)
        img = tf.image.resize(img, (IMG_SIZE, IMG_SIZE))
        return tf.cast(img, tf.float32), label

    augment = tf.keras.Sequential([
        tf.keras.layers.RandomRotation(0.08),
        tf.keras.layers.RandomZoom(0.15),
        tf.keras.layers.RandomTranslation(0.1, 0.1),
        tf.keras.layers.RandomBrightness(0.2),
        tf.keras.layers.RandomContrast(0.2),
    ])  # no flips: printed text must not be mirrored

    def dataset(items, training):
        paths, labels = zip(*items)
        ds = tf.data.Dataset.from_tensor_slices((list(paths), list(labels)))
        if training:
            ds = ds.shuffle(len(items), seed=SEED)
        ds = ds.map(load, num_parallel_calls=tf.data.AUTOTUNE).batch(args.batch)
        if training:
            ds = ds.map(lambda x, y: (augment(x, training=True), y), num_parallel_calls=tf.data.AUTOTUNE)
        return ds.prefetch(tf.data.AUTOTUNE)

    train_ds, val_ds, test_ds = (dataset(splits["train"], True), dataset(splits["val"], False),
                                 dataset(splits["test"], False))

    # MobileNetV3 includes its own input scaling (expects 0-255 pixels).
    base = tf.keras.applications.MobileNetV3Small(input_shape=(IMG_SIZE, IMG_SIZE, 3), include_top=False,
                                                  weights="imagenet", include_preprocessing=True)
    base.trainable = False
    inputs = tf.keras.Input((IMG_SIZE, IMG_SIZE, 3))
    x = base(inputs, training=False)
    x = tf.keras.layers.GlobalAveragePooling2D()(x)
    x = tf.keras.layers.Dropout(0.3)(x)
    outputs = tf.keras.layers.Dense(len(classes), activation="softmax")(x)
    model = tf.keras.Model(inputs, outputs)

    callbacks = [tf.keras.callbacks.EarlyStopping(patience=4, restore_best_weights=True)]
    model.compile(tf.keras.optimizers.Adam(1e-3), "sparse_categorical_crossentropy", ["accuracy"])
    h1 = model.fit(train_ds, validation_data=val_ds, epochs=args.epochs, callbacks=callbacks)

    # Fine-tune the top of the backbone with a small learning rate.
    base.trainable = True
    for layer in base.layers[:-30]:
        layer.trainable = False
    model.compile(tf.keras.optimizers.Adam(1e-5), "sparse_categorical_crossentropy", ["accuracy"])
    h2 = model.fit(train_ds, validation_data=val_ds, epochs=args.fine_tune_epochs, callbacks=callbacks)

    # --- evaluation on the untouched test split ---
    y_true = np.concatenate([y.numpy() for _, y in test_ds])
    y_prob = model.predict(test_ds)
    y_pred = y_prob.argmax(axis=1)
    accuracy = float((y_pred == y_true).mean())
    report = classification_report(y_true, y_pred, labels=range(len(classes)), target_names=classes,
                                   digits=3, zero_division=0)
    print(f"\nTest accuracy: {accuracy:.3f}\n{report}")
    (args.out / "report.txt").write_text(f"Test accuracy: {accuracy:.4f}\n\n{report}")

    cm = confusion_matrix(y_true, y_pred, labels=range(len(classes)))
    fig, ax = plt.subplots(figsize=(max(6, len(classes) * 0.45), max(5, len(classes) * 0.4)))
    ax.imshow(cm, cmap="Blues")
    ax.set_xticks(range(len(classes)), classes, rotation=90, fontsize=8)
    ax.set_yticks(range(len(classes)), classes, fontsize=8)
    for i in range(len(classes)):
        for j in range(len(classes)):
            if cm[i, j]:
                ax.text(j, i, cm[i, j], ha="center", va="center", fontsize=7,
                        color="white" if cm[i, j] > cm.max() / 2 else "black")
    ax.set_xlabel("Predicted")
    ax.set_ylabel("Actual")
    ax.set_title(f"Medicine pack classifier — test accuracy {accuracy:.1%}")
    fig.tight_layout()
    fig.savefig(args.out / "confusion_matrix.png", dpi=150)

    hist = {k: h1.history[k] + h2.history.get(k, []) for k in ("accuracy", "val_accuracy", "loss", "val_loss")}
    fig, ax = plt.subplots(1, 2, figsize=(10, 4))
    for i, metric in enumerate(("accuracy", "loss")):
        ax[i].plot(hist[metric], label="train")
        ax[i].plot(hist[f"val_{metric}"], label="validation")
        ax[i].axvline(len(h1.history["loss"]) - 0.5, color="grey", linestyle="--", linewidth=1)
        ax[i].set_title(metric)
        ax[i].set_xlabel("epoch")
        ax[i].legend()
    fig.tight_layout()
    fig.savefig(args.out / "training_curves.png", dpi=150)

    # --- export for the phone ---
    model.save(args.out / "medicine_classifier.keras")
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.target_spec.supported_types = [tf.float16]
    (args.out / "medicine_classifier.tflite").write_bytes(converter.convert())
    (args.out / "labels.txt").write_text("\n".join(classes))
    (args.out / "metadata.json").write_text(json.dumps({
        "input_size": IMG_SIZE, "input_scale": "0-255 RGB", "classes": classes, "test_accuracy": accuracy,
        "train_images": len(splits["train"]), "val_images": len(splits["val"]), "test_images": len(splits["test"]),
    }, indent=2))
    size_kb = os.path.getsize(args.out / "medicine_classifier.tflite") / 1024
    print(f"Saved to {args.out} (TFLite model {size_kb:.0f} KB)")


if __name__ == "__main__":
    main()
