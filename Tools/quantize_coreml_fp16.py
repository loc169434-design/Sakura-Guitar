#!/usr/bin/env python3
"""Quantize bundled CoreML .mlmodel NeuralNetwork weights (including FP16 CreateML pipelines) to 8-bit linear."""
from __future__ import annotations

import warnings
from pathlib import Path

warnings.filterwarnings("ignore")

import coremltools as ct
import numpy as np
from coremltools.models.neural_network import quantization_utils

# Compatibility shim for protobuf 7.x + numpy 2.x in coremltools conv-bn pre-pass
quantization_utils._optimize_nn = lambda layers: None

ROOT = Path(__file__).resolve().parents[1]
MODELS_DIR = ROOT / "Sakura Guitar" / "MLModels"
TARGETS = ["TabSymbols.mlmodel", "MusicSymbols.mlmodel"]


def promote_fp16_to_fp32_in_spec(spec) -> None:
    kind = spec.WhichOneof("Type")
    if kind == "pipeline":
        for sub in spec.pipeline.models:
            promote_fp16_to_fp32_in_spec(sub)
    elif kind == "neuralNetwork":
        for layer in spec.neuralNetwork.layers:
            ltype = layer.WhichOneof("layer")
            if ltype == "convolution":
                wp = layer.convolution.weights
                if len(wp.floatValue) == 0 and len(wp.float16Value) > 0:
                    arr = np.frombuffer(wp.float16Value, dtype=np.float16).astype(np.float32)
                    wp.ClearField("float16Value")
                    wp.floatValue.extend(arr.tolist())


def main() -> None:
    total_before = 0.0
    total_after = 0.0
    for name in TARGETS:
        path = MODELS_DIR / name
        before_mb = path.stat().st_size / (1024 * 1024)
        total_before += before_mb

        spec = ct.utils.load_spec(str(path))
        promote_fp16_to_fp32_in_spec(spec)
        q_model = quantization_utils.quantize_weights(ct.models.MLModel(spec, skip_model_load=True), nbits=8, quantization_mode="linear")
        if hasattr(q_model, "save"):
            q_model.save(str(path))
        else:
            ct.utils.save_spec(q_model, str(path))

        after_mb = path.stat().st_size / (1024 * 1024)
        total_after += after_mb
        print(f"{name}: {before_mb:.2f} MB -> {after_mb:.2f} MB (saved {before_mb - after_mb:.2f} MB)")
    print(f"Total: {total_before:.2f} MB -> {total_after:.2f} MB (saved {total_before - total_after:.2f} MB)")


if __name__ == "__main__":
    main()
