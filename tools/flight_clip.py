"""Validate a real coastal pass and optionally encode two comparable passes side by side."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

COUNT = 45
FPS = 15


def sequence(directory):
    frames = [directory / f"coast-{i:03}.jpg" for i in range(COUNT)]
    if sorted(directory.glob("coast-*.jpg")) != frames:
        raise ValueError(f"Expected {COUNT} consecutive coastal frames in {directory}")
    digests = []
    for path in frames:
        data = path.read_bytes()
        if not (data.startswith(b"\xff\xd8") and data.endswith(b"\xff\xd9")):
            raise ValueError(f"Invalid frame {path}")
        digests.append(hashlib.sha256(data).hexdigest())
    if len(set(digests)) < 2:
        raise ValueError("Frozen coastal sequence")
    return digests


def record(directory, renderer, seed, engine):
    recipe = dict(route="trial-coast-v1", renderer=renderer, seed=seed, engine=engine,
                  size=[1280, 720], fps=FPS, frames=COUNT)
    manifest = dict(recipe=recipe, sha256=sequence(directory))
    (directory / "pass.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")


def encode(directory, output, previous=None):
    command = ["ffmpeg", "-nostdin", "-loglevel", "error", "-n"]
    recipe = None
    for folder in ([previous, directory] if previous else [directory]):
        data = json.loads((folder / "pass.json").read_text(encoding="utf-8"))
        if data["sha256"] != sequence(folder):
            raise ValueError("Coastal frames changed since capture")
        if recipe is not None and recipe != data["recipe"]:
            raise ValueError("Flight comparisons need the same route, engine, renderer, seed and format")
        recipe = data["recipe"]
        if recipe["frames"] != COUNT or recipe["fps"] != FPS:
            raise ValueError("Unsupported coastal sequence format")
        command += ["-framerate", str(FPS), "-start_number", "0", "-i", str(folder / "coast-%03d.jpg")]
    if previous:
        command += ["-filter_complex", "[0:v][1:v]hstack=inputs=2"]
    subprocess.run(command + ["-frames:v", str(COUNT), "-c:v", "libx264", "-threads", "2",
                             "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(output)],
                   check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--previous", type=Path, help="Older flight directory for the left panel")
    args = parser.parse_args()
    encode(args.directory, args.output, args.previous)
