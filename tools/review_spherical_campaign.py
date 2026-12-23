"""Capture the real spherical creature/editor/water flow in a graphical session."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

from flight_clip import encode, record
from validation_support import isolated_env, validation_editor
from validate_godot import ERROR


SCENE_CAPTURES = {
    "creature-and-wildlife.png", "normal-creature-editor.png",
    "shell.png", "hatch.png", "freshwater-on-sphere.png",
}


def check_captures(output: Path) -> None:
    captured = {path.name for path in output.glob("*.png") if path.is_file() and path.stat().st_size}
    if captured != SCENE_CAPTURES:
        raise RuntimeError(
            f"Spherical captures do not match the scene sequence. "
            f"Missing: {sorted(SCENE_CAPTURES - captured)}, unexpected: {sorted(captured - SCENE_CAPTURES)}"
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--renderer", choices=["forward_plus", "gl_compatibility"], required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    project = Path(__file__).resolve().parents[1]
    with validation_editor(args.godot) as editor, tempfile.TemporaryDirectory(prefix="sphere-review-") as userdata:
        try:
            result = subprocess.run([
                str(editor), "--path", str(project), "--rendering-method", args.renderer,
                "--audio-driver", "Dummy", "--resolution", "1280x720",
                "--script", "res://tests/spherical_creature_test.gd", "--", "--capture", str(output),
            ], env=isolated_env(Path(userdata)), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                text=True, encoding="utf-8", errors="replace", timeout=600)
        except subprocess.TimeoutExpired as error:
            log = error.stdout or b""
            if isinstance(log, bytes):
                log = log.decode("utf-8", "replace")
            (output / "runtime.log").write_text(log + "\nSPHERE_REVIEW_TIMEOUT: 600 seconds\n", encoding="utf-8")
            raise
    (output / "runtime.log").write_text(result.stdout, encoding="utf-8")
    if result.returncode or ERROR.search(result.stdout) or "SPHERICAL_CREATURE_PASSED" not in result.stdout:
        print(result.stdout, flush=True)
        raise RuntimeError(f"Spherical graphical acceptance failed; inspect {output / 'runtime.log'}")
    check_captures(output)
    chorus = output / "chorus"
    views = {f"{view}-{locale}-{width}.png" for view in ("nest", "reply", "album")
             for locale in ("de", "en") for width in (1280, 1920)}
    sequence = {f"frame-{n:03d}.jpg" for n in range(70)}
    if not (views | sequence) <= {p.name for p in chorus.glob("*") if p.is_file() and p.stat().st_size}:
        raise RuntimeError(f"Incomplete nest chorus comparison or answer sequence in {chorus}")
    flight = output / "flight"
    flight.mkdir(exist_ok=False)
    with validation_editor(args.godot) as editor, tempfile.TemporaryDirectory(prefix="flight-review-") as userdata:
        engine = subprocess.check_output([str(editor), "--version"], text=True, timeout=30).strip()
        run = subprocess.run([
            str(editor), "--path", str(project), "--rendering-method", args.renderer,
            "--audio-driver", "Dummy", "--resolution", "1280x720",
            "--script", "res://tools/review_test_flight.gd", "--", "--capture", str(flight),
        ], env=isolated_env(Path(userdata)), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, encoding="utf-8", errors="replace", timeout=180)
    (flight / "runtime.log").write_text(run.stdout, encoding="utf-8")
    frames = {p.name for p in flight.glob("*.png") if p.is_file() and p.stat().st_size}
    if run.returncode or ERROR.search(run.stdout) or "FLIGHT_RENDER_PASSED" not in run.stdout or frames != {"coast.png", "upland.png"}:
        print(run.stdout, flush=True)
        raise RuntimeError(f"Flight graphical acceptance failed; inspect {flight / 'runtime.log'}")
    seeds = [int(line.split()[1]) for line in run.stdout.splitlines() if line.startswith("FLIGHT_REVIEW_SEED ")]
    if len(seeds) != 1:
        raise RuntimeError("Missing or ambiguous trial seed")
    record(flight, args.renderer, seeds[0], engine)
    # Hosted images without an encoder retain every validated frame for offline comparison.
    if shutil.which("ffmpeg"):
        encode(flight, flight / "coast.mp4")
    print(f"Spherical graphics passed in {args.renderer}: {output}")


if __name__ == "__main__":
    main()
