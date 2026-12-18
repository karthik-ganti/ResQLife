# Medicine pack classifier (Module 10, ML component)

The app identifies medicines mainly by **reading the printed name** (on-device OCR + catalogue
match, with AI reading as a fallback). This classifier is the project's **trained ML model**:
it recognises the most common packs straight from the photo, works offline, and its accuracy
and confusion matrix go into the report.

## 1. Collect the dataset (team task, about 1–2 weeks)

- Pick **25–40 common medicines** (Dolo 650, Pan 40, Crocin, Azithral 500, Glycomet 500,
  Telma 40, Shelcal 500, …). Empty strips and boxes from family and friends are fine.
- One folder per medicine, named in lower case with underscores: `dolo_650`, `pan_40`.
- **60+ photos per class** (more is better), taken with different phones if possible:
  - front and back of the strip, the box, partly torn strips;
  - different backgrounds (table, hand, bedsheet), lighting (daylight, tube light, dim);
  - different angles and distances; some slightly blurred.
- Add one extra folder **`not_medicine`** with 100+ photos of other things (hands, tables,
  phones, food) so the model can say "not a known pack".
- Do not put the same photo in two folders. Do not include photos with people's faces.

```
dataset/
  dolo_650/      IMG_0001.jpg …
  pan_40/        …
  not_medicine/  …
```

## 2. Train on Google Colab (free)

1. Zip the `dataset` folder and upload it to Colab with `train_medicine_classifier.py`.
2. Runtime → Change runtime type → **T4 GPU**.
3. Run:

```
!unzip -q dataset.zip -d /content
!python train_medicine_classifier.py --data /content/dataset --out /content/out
```

Training takes about 10–20 minutes. The script:

- splits each class 70 / 15 / 15 into train / validation / test (stratified, fixed seed);
- trains a new head on **MobileNetV3-Small** (ImageNet weights), then fine-tunes the top
  30 layers with a small learning rate; augmentation: rotation, zoom, shift, brightness,
  contrast (no flips, because printed text must not be mirrored);
- reports **test accuracy, per-class precision/recall/F1** (`report.txt`), and saves
  `confusion_matrix.png` and `training_curves.png` for the report;
- exports `medicine_classifier.tflite` (float16, about 2 MB), `labels.txt` and `metadata.json`.

## 3. Put it in the app

Copy `medicine_classifier.tflite` and `labels.txt` to `mobile/assets/ml/`. The Identify
screen then runs the classifier first and falls back to OCR when its confidence is below
0.8 or the answer is `not_medicine` (integration step listed in the README progress table).
