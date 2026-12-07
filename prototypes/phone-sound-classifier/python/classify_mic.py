#!/usr/bin/env python3
"""Live microphone → MediaPipe YAMNet → bracelet code mapping.

Prints top labels and any mapped bracelet code (1/2/3). Does not talk BLE yet.
Requires: pip install -r prototypes/phone-sound-classifier/requirements.txt
          sh prototypes/phone-sound-classifier/download_model.sh
"""

from __future__ import annotations

import json
import sys
import threading
import time
from pathlib import Path

import numpy as np
import sounddevice as sd

try:
    import mediapipe as mp
except ImportError:
    sys.exit(
        "mediapipe is not installed. Run:\n"
        "  ./venv/bin/pip install -r prototypes/phone-sound-classifier/requirements.txt"
    )

ROOT = Path(__file__).resolve().parents[1]
MODEL_PATH = ROOT / "models" / "yamnet.tflite"
MAP_PATH = ROOT / "labels_map.json"

SAMPLE_RATE = 16000
# ~0.975 s of mono float32, close to one YAMNet window.
CHUNK_SAMPLES = 15600

BaseOptions = mp.tasks.BaseOptions
AudioClassifier = mp.tasks.audio.AudioClassifier
AudioClassifierOptions = mp.tasks.audio.AudioClassifierOptions
AudioRunningMode = mp.tasks.audio.RunningMode
AudioData = mp.tasks.components.containers.AudioData


def load_map() -> dict:
    with MAP_PATH.open(encoding="utf-8") as f:
        return json.load(f)


def map_categories(categories, label_map: dict) -> tuple[int | None, str | None, float]:
    labels = label_map["labels"]
    default_min = float(label_map.get("default_min_score", 0.35))
    best_code = None
    best_name = None
    best_score = 0.0
    for cat in categories:
        name = cat.category_name or cat.display_name or ""
        score = float(cat.score)
        rule = labels.get(name)
        if not rule:
            continue
        min_score = float(rule.get("min_score", default_min))
        if score < min_score:
            continue
        if score > best_score:
            best_score = score
            best_code = int(rule["code"])
            best_name = name
    return best_code, best_name, best_score


def main() -> None:
    if not MODEL_PATH.is_file():
        sys.exit(
            f"Missing model at {MODEL_PATH}\n"
            "Run: sh prototypes/phone-sound-classifier/download_model.sh"
        )

    label_map = load_map()
    cooldown_ms = int(label_map.get("cooldown_ms", 5000))
    last_fire_ms = 0
    lock = threading.Lock()

    def on_result(result, timestamp_ms: int) -> None:
        nonlocal last_fire_ms
        if not result.classifications:
            return
        categories = result.classifications[0].categories
        if not categories:
            return

        top = ", ".join(
            f"{(c.category_name or '?')}:{c.score:.2f}" for c in categories[:3]
        )
        code, name, score = map_categories(categories, label_map)

        with lock:
            now = timestamp_ms
            if code is None:
                print(f"[{now:>8} ms] {top}")
                return
            if now - last_fire_ms < cooldown_ms:
                print(f"[{now:>8} ms] {top}  (cooldown, would send code {code})")
                return
            last_fire_ms = now
            print(f"[{now:>8} ms] ALERT code={code} ({name} {score:.2f}) | {top}")

    options = AudioClassifierOptions(
        base_options=BaseOptions(model_asset_path=str(MODEL_PATH)),
        running_mode=AudioRunningMode.AUDIO_STREAM,
        max_results=5,
        result_callback=on_result,
    )

    print(f"Model: {MODEL_PATH}")
    print(f"Map:   {MAP_PATH}")
    print(f"Mic:   {SAMPLE_RATE} Hz mono, ~{CHUNK_SAMPLES / SAMPLE_RATE:.2f}s chunks")
    print("Listening… Ctrl-C to stop.\n")

    timestamp_ms = 0
    with AudioClassifier.create_from_options(options) as classifier:
        try:
            with sd.InputStream(
                samplerate=SAMPLE_RATE,
                channels=1,
                dtype="float32",
                blocksize=CHUNK_SAMPLES,
            ) as stream:
                while True:
                    frames, overflowed = stream.read(CHUNK_SAMPLES)
                    if overflowed:
                        print("warning: audio overflow", file=sys.stderr)
                    samples = np.asarray(frames[:, 0], dtype=np.float32)
                    audio = AudioData.create_from_array(samples, SAMPLE_RATE)
                    classifier.classify_async(audio, timestamp_ms)
                    timestamp_ms += int(CHUNK_SAMPLES * 1000 / SAMPLE_RATE)
        except KeyboardInterrupt:
            print("\nStopped.")


if __name__ == "__main__":
    main()
