#!/usr/bin/env python3
"""Capture the real workshop with isolated saves and strict runtime diagnostics."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import struct
import subprocess
import tempfile

from validate_godot import ERROR


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--renderer", choices=["gl_compatibility", "forward_plus"], default="gl_compatibility")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    project = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="creature-review-user-") as userdir:
        environment = dict(os.environ, XDG_DATA_HOME=userdir)
        command = [args.godot, "--path", str(project), "--rendering-method", args.renderer,
                   "--audio-driver", "Dummy", "--script", "res://tools/capture_creature_studio.gd",
                   "--", str(output)]
        run = subprocess.run(command, env=environment, capture_output=True, text=True, timeout=180)
    log = run.stdout + run.stderr
    (output / "render.log").write_text(log)
    if run.returncode or ERROR.search(log):
        raise RuntimeError(log[-10000:])
    images = []
    names = ["round_body", "grazer_parts", "upright_paint", "crawler_test",
             "spike_symmetry", "hand_controls", "four_leg_feet", "scales_surface", "fur_surface",
             "rotate_handles", "joint_controls", "elbow_controls", "slope_walk", "steps_run"]
    views = {f"{joint}_{lang}_{width}": (width, width * 9 // 16)
             for joint in ("elbow", "knee", "stance_high", "stance_low") for lang in ("de", "en") for width in (1280, 1920)}
    names.extend(views)
    for name in names:
        path = output / f"{name}.png"
        data = path.read_bytes()
        if data[:8] != b"\x89PNG\r\n\x1a\n":
            raise RuntimeError(f"Invalid screenshot: {path}")
        width, height = struct.unpack(">II", data[16:24])
        if width < 1280 or height < 720:
            raise RuntimeError(f"Unexpected review resolution: {width}x{height}")
        if name in views and (width, height) != views[name]:
            raise RuntimeError(f"Wrong viewport for {name}: {width}x{height}")
        images.append({"file": path.name, "width": width, "height": height,
                       "sha256": hashlib.sha256(data).hexdigest()})
    if len({image["sha256"] for image in images}) != len(names):
        raise RuntimeError("Workshop modes produced duplicate screenshots.")
    frames = [(output / "movement" / f"frame-{i:03d}.jpg").read_bytes() for i in range(148)]
    if not all(data.startswith(b"\xff\xd8") and data.endswith(b"\xff\xd9") for data in frames):
        raise RuntimeError("Incomplete limb motion capture")
    for start, end in [(0, 30), (30, 60), (60, 104), (104, 148)]:
        if len(set(frames[start:end])) < 20:
            raise RuntimeError(f"Frozen limb sequence starting at {start}")
    result = {"renderer": args.renderer, "screenshots": images, "runtime_errors": 0,
              "motion": {"frames": len(frames), "fps": 20}}
    (output / "review.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))


if __name__ == "__main__":
    main()
