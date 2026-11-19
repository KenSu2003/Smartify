#!/bin/sh
# Download the MediaPipe YAMNet Audio Classifier model next to this script.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
DEST="$ROOT/models/yamnet.tflite"
URL='https://storage.googleapis.com/mediapipe-models/audio_classifier/yamnet/float32/latest/yamnet.tflite'

mkdir -p "$ROOT/models"
if [ -f "$DEST" ]; then
  echo "Already present: $DEST"
  exit 0
fi

echo "Downloading YAMNet → $DEST"
curl -fsSL -o "$DEST" "$URL"
ls -lh "$DEST"
