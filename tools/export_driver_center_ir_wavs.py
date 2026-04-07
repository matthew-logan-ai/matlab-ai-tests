#!/usr/bin/env python3
"""
Export per-speaker impulse responses (WAV) from a Calibration Workbench mono
recording at driver_center, using the same ESS deconvolution as analyze_recordings.py.

Requires: numpy, scipy, soundfile.

Imports sweep helpers from spatial-audio-demo calibration_script. Set environment
variable SPATIAL_AUDIO_DEMO_ROOT to the repo root if it is not next to ai-tests
(i.e. .../applied/spatial-audio-demo).
"""

from __future__ import annotations

import json
import os
import shutil
import sys
from pathlib import Path

import numpy as np
import soundfile as sf
_THIS = Path(__file__).resolve()
_AI_TESTS_ROOT = _THIS.parents[1]
_DEFAULT_SPATIAL = _AI_TESTS_ROOT.parent.parent / "spatial-audio-demo"
_SCRIPT_DIR = Path(os.environ.get("SPATIAL_AUDIO_DEMO_ROOT", str(_DEFAULT_SPATIAL))).resolve() / (
    "tools/calibration_workbench/calibration_script"
)
if not _SCRIPT_DIR.is_dir():
    raise SystemExit(
        f"calibration_script not found at {_SCRIPT_DIR}. "
        "Set SPATIAL_AUDIO_DEMO_ROOT to your spatial-audio-demo checkout."
    )
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))

from analyze_recordings_mls import extract_impulse_response_ess  # noqa: E402
from generate_hybrid_test import (  # noqa: E402
    generate_exponential_sweep,
    generate_inverse_sweep,
)


def _build_ess_inverse_sweeps(metadata: dict, sample_rate: int) -> dict[str, np.ndarray]:
    sweep_cfg = metadata["sweep"]
    duration_s = sweep_cfg["duration_s"]
    main_f1 = sweep_cfg["main_speakers"]["f1_hz"]
    main_f2 = sweep_cfg["main_speakers"]["f2_hz"]
    lfe_f1 = sweep_cfg["lfe"]["f1_hz"]
    lfe_f2 = sweep_cfg["lfe"]["f2_hz"]
    out: dict[str, np.ndarray] = {}
    for sp in metadata["speakers"]:
        name = sp["speaker"]
        if name == "LFE":
            sweep_fwd = generate_exponential_sweep(
                lfe_f1, lfe_f2, duration_s, sample_rate, amplitude=1.0
            )
            out[name] = generate_inverse_sweep(
                lfe_f1, lfe_f2, duration_s, sample_rate, sweep_forward=sweep_fwd
            )
        else:
            sweep_fwd = generate_exponential_sweep(
                main_f1, main_f2, duration_s, sample_rate, amplitude=1.0
            )
            out[name] = generate_inverse_sweep(
                main_f1, main_f2, duration_s, sample_rate, sweep_forward=sweep_fwd
            )
    return out


def _load_mono_take(
    wav_path: Path, metadata_path: Path
) -> tuple[np.ndarray, int, dict]:
    audio, sr = sf.read(wav_path, dtype="float64")
    if audio.ndim > 1:
        audio = np.mean(audio, axis=1)
    with open(metadata_path) as f:
        meta = json.load(f)
    expected_sr = int(meta["sample_rate"])
    if sr != expected_sr:
        raise ValueError(f"WAV sr {sr} != metadata {expected_sr}")
    take_samples = int(meta["total_duration_s"] * expected_sr)
    n_full = audio.shape[0] // take_samples
    if n_full < 1:
        raise ValueError(f"Audio shorter than one take ({take_samples} samples)")
    if audio.shape[0] >= 2 * take_samples:
        takes = np.stack(
            [audio[i * take_samples : (i + 1) * take_samples] for i in range(n_full)],
            axis=0,
        )
        audio = np.mean(takes, axis=0)
        print(f"Averaged {n_full} take(s) in time domain -> one take ({take_samples} samples).")
    elif audio.shape[0] > take_samples:
        audio = audio[:take_samples]
        print(f"Trimmed input to first take ({take_samples} samples).")
    return audio, expected_sr, meta


def export_irs(
    wav_path: Path,
    metadata_path: Path,
    out_dir: Path,
    ir_length_samples: int = 48000,
) -> None:
    audio, sample_rate, meta = _load_mono_take(wav_path, metadata_path)
    inverse_by_sp = _build_ess_inverse_sweeps(meta, sample_rate)
    out_dir.mkdir(parents=True, exist_ok=True)

    for sp in meta["speakers"]:
        name = sp["speaker"]
        start = int(sp["sweep_start_sample"])
        end = int(sp["sweep_end_sample"])
        seg = np.ascontiguousarray(audio[start:end], dtype=np.float64)
        inv = inverse_by_sp[name]
        ir_full = extract_impulse_response_ess(seg, inv)
        valid_start = len(inv) - 1
        sl = slice(valid_start, valid_start + ir_length_samples)
        ir = ir_full[sl].astype(np.float32)
        if ir.size < ir_length_samples:
            ir = np.pad(ir, (0, ir_length_samples - ir.size), mode="constant")

        out_wav = out_dir / f"{name}.wav"
        sf.write(out_wav, ir, sample_rate, subtype="FLOAT")
        print(f"Wrote {out_wav}  ({ir.size} samples)")


def main() -> int:
    cache = Path.home() / (
        "Library/Caches/com.example.calibrationWorkbench/calibration_workbench_calibration"
    )
    wav = cache / "calibration_driver_center_averaged_2026-03-27_07-50-59.wav"
    meta_src = cache / "calibration_test_hybrid_metadata.json"
    if not wav.is_file():
        wav = cache / "calibration_driver_center_2026-03-27_07-50-59.wav"
        print(f"Using multi-take source: {wav}")

    out_base = _AI_TESTS_ROOT / "data" / "ir" / "driver_center"
    cal_dir = _AI_TESTS_ROOT / "data" / "calibration"
    cal_dir.mkdir(parents=True, exist_ok=True)
    meta_dst = cal_dir / "calibration_test_hybrid_metadata.json"
    if meta_src.is_file():
        shutil.copy2(meta_src, meta_dst)
        print(f"Copied metadata -> {meta_dst}")

    if not wav.is_file():
        print(f"Missing WAV: {wav}", file=sys.stderr)
        return 1
    if not meta_src.is_file():
        print(f"Missing metadata: {meta_src}", file=sys.stderr)
        return 1

    export_irs(wav, meta_src, out_base, ir_length_samples=48000)
    print(f"Done. IRs in {out_base}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
