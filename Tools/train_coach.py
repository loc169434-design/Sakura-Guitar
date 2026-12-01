"""Train Sakura Guitar's offline one-note / overlapping-notes classifier.

Use GuitarSet v1.1.0 (CC BY 4.0): https://doi.org/10.5281/zenodo.3371780
Pass annotation.zip and audio_mono-mic.zip, or a directory of its WAV files.
Requires NumPy, SciPy and scikit-learn. Splits are fixed by player, not frame.
"""
import argparse
import io
import json
from math import gcd
from pathlib import Path
from zipfile import ZipFile

import numpy as np
from scipy.io import wavfile
from scipy.signal import resample_poly
from sklearn.metrics import average_precision_score, roc_auc_score
from sklearn.neural_network import MLPClassifier

RATE = 12_000
WINDOW = 840
FFT = 2048
BANDS = 96
HOP = 780
EDGES = np.floor(np.geomspace(60, 5_200, BANDS + 1) * FFT / RATE).astype(int)
HANN = np.hanning(WINDOW).astype(np.float32)


def features(frames):
    power = np.abs(np.fft.rfft(frames * HANN, n=FFT, axis=1)) ** 2
    peaks = np.stack([power[:, lo:max(lo + 1, hi)].max(axis=1)
                      for lo, hi in zip(EDGES[:-1], EDGES[1:])], axis=1)
    relative = np.sqrt(peaks / np.maximum(peaks.max(axis=1, keepdims=True), 1e-10))
    return (np.log1p(20 * relative) / np.log1p(20)).astype(np.float32)


def examples(wave, annotation):
    source_rate, audio = wavfile.read(io.BytesIO(wave))
    if audio.ndim != 1 or not np.issubdtype(audio.dtype, np.integer):
        raise ValueError("Expected the integer mono microphone recording")
    divisor = gcd(RATE, source_rate)
    audio = audio.astype(np.float32) / -np.iinfo(audio.dtype).min
    audio = resample_poly(audio, RATE // divisor, source_rate // divisor)
    offsets = np.arange(0, len(audio) - WINDOW, HOP)
    starts = offsets / RATE
    ends = starts + WINDOW / RATE
    # Skip onset/offset transitions where the annotation and the audibly ringing strings may differ.
    stable = np.ones(len(offsets), dtype=bool)
    present = np.zeros((len(offsets), 128), dtype=bool)
    for item in annotation["annotations"]:
        if item["namespace"] != "note_midi" or item["annotation_metadata"]["data_source"] not in list("012345"):
            continue
        for note in item["data"]:
            onset = note["time"]
            offset = onset + note["duration"]
            midi = round(note["value"])
            if not 0 <= midi < 128:
                continue
            inside = (starts >= onset + 0.012) & (ends <= offset - 0.012)
            overlaps = (ends > onset - 0.012) & (starts < offset + 0.012)
            stable &= ~overlaps | inside
            present[inside, midi] = True

    counts = present.sum(axis=1)
    use = stable & (counts > 0)
    frames = audio[offsets[use, None] + np.arange(WINDOW)]
    audible = np.mean(frames * frames, axis=1) > 0.000004
    return features(frames[audible]), (counts[use][audible] > 1).astype(np.int32)


def read_dataset(annotation_path, audio_path):
    groups = {}
    with ZipFile(annotation_path) as annotations:
        if audio_path.is_dir():
            wav_files = sorted(audio_path.glob("*.wav"))
            recordings = ((path.name, path.read_bytes()) for path in wav_files)
            add_recordings(groups, annotations, recordings)
        else:
            with ZipFile(audio_path) as archive:
                names = sorted(name for name in archive.namelist()
                               if name.endswith("_mic.wav") and not name.startswith("__MACOSX"))
                recordings = ((Path(name).name, archive.read(name)) for name in names)
                add_recordings(groups, annotations, recordings)
    if set(groups) != {"00", "01", "02", "03", "04", "05"}:
        raise ValueError("Need recordings from all six players")
    return groups


def add_recordings(groups, annotations, recordings):
    for name, wav in recordings:
        annotation = json.loads(annotations.read(name.removesuffix("_mic.wav") + ".jams"))
        player = name.split("_", 1)[0]
        groups.setdefault(player, []).append((name, *examples(wav, annotation)))


def split(groups, players):
    examples = [item for player in players for item in groups[player]]
    return np.concatenate([item[1] for item in examples]), np.concatenate([item[2] for item in examples])


def metrics(labels, probabilities, threshold):
    predicted = probabilities >= threshold
    return {
        "frames": len(labels),
        "overlapFrames": int(labels.sum()),
        "rocAuc": round(float(roc_auc_score(labels, probabilities)), 4),
        "averagePrecision": round(float(average_precision_score(labels, probabilities)), 4),
        "oneNoteFalseAlarmRate": round(float(predicted[labels == 0].mean()), 4),
        "overlapRecall": round(float(predicted[labels == 1].mean()), 4),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("annotations", type=Path)
    parser.add_argument("audio", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    groups = read_dataset(args.annotations, args.audio)
    train, y_train = split(groups, ["00", "01", "02", "03"])
    validation, y_validation = split(groups, ["04"])
    test, y_test = split(groups, ["05"])
    print(f"Training on {len(train)} windows, validating on {len(validation)}, testing on {len(test)}", flush=True)

    model = MLPClassifier(hidden_layer_sizes=(64, 24), activation="relu", alpha=0.005,
                          max_iter=160, early_stopping=True, n_iter_no_change=18,
                          batch_size=128, random_state=118)
    # Equal class weight while the player-held-out evaluations retain their natural class ratios.
    counts = np.bincount(y_train)
    weights = len(y_train) / (2 * counts[y_train])
    model.fit(train, y_train, sample_weight=weights)
    validation_scores = model.predict_proba(validation)[:, 1]
    test_scores = model.predict_proba(test)[:, 1]
    threshold = min(0.99999, max(0.60, float(np.quantile(validation_scores[y_validation == 0], 0.985)) + 0.00001))
    result = {
        "schemaVersion": 1,
        "threshold": threshold,
        "bands": EDGES.tolist(),
        "layers": [
            {"weights": np.round(coefficients.T.astype(np.float64), 7).tolist(),
             "biases": np.round(biases.astype(np.float64), 7).tolist()}
            for coefficients, biases in zip(model.coefs_, model.intercepts_)
        ],
        "source": "GuitarSet 1.1.0, Xi, Bittner, Pauwels, Ye, and Bello (2019), CC BY 4.0",
        "sourceURL": "https://doi.org/10.5281/zenodo.3371780",
        "recordings": {player: [item[0] for item in items] for player, items in groups.items()},
        "validation": metrics(y_validation, validation_scores, threshold),
        "test": metrics(y_test, test_scores, threshold),
    }
    args.output.write_text(json.dumps(result, separators=(",", ":")) + "\n")
    print(json.dumps({key: result[key] for key in ("threshold", "validation", "test")}, indent=2))


if __name__ == "__main__":
    main()
