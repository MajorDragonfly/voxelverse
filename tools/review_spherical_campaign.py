"""Capture the real spherical creature/editor/water flow in a graphical session."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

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


def capture_timeout(renderer: str, started: float) -> int:
    # Software Vulkan can spend over 600 s on either the encounter or
    # the return to shore. Share 27 minutes across the three sequential
    # passes, leaving the rest of the 30-minute job for setup and upload.
    if renderer != "forward_plus":
        return 600
    remaining = int(27 * 60 - (time.monotonic() - started))
    if remaining <= 0:
        raise TimeoutError("Spherical render budget exhausted before the next capture")
    return min(900, remaining)


def review_water(godot: str, renderer: str, project: Path, output: Path, timeout: int) -> None:
    """Use a fresh save and an independent time step for the four short shots."""
    output.mkdir(exist_ok=False)
    with validation_editor(godot) as editor, tempfile.TemporaryDirectory(prefix="water-review-") as userdata:
        with (output / "runtime.log").open("w", encoding="utf-8") as log:
            result = subprocess.run([
                str(editor), "--path", str(project), "--rendering-method", renderer,
                "--audio-driver", "Dummy", "--resolution", "1280x720", "--fixed-fps", "12",
                "--script", "res://tests/home_group_water_world_test.gd", "--", "--capture", str(output),
            ], env=isolated_env(Path(userdata)), stdout=log, stderr=subprocess.STDOUT, timeout=timeout)
    log = (output / "runtime.log").read_text(encoding="utf-8", errors="replace")
    if result.returncode or ERROR.search(log) or "SPHERICAL_CAMPAIGN_RUNTIME_PASSED" not in log:
        print(log, flush=True)
        raise RuntimeError(f"Shore review failed in {output}")
    views = {f"{view}-{locale}-{width}.png" for view in ("bank", "leaves", "nest", "route")
             for locale in ("de", "en") for width in (1280, 1920)}
    sequence = {f"frame-{n:03d}.jpg" for n in range(96)}
    missing = (views | sequence) - {p.name for p in output.iterdir() if p.is_file() and p.stat().st_size}
    if missing:
        raise RuntimeError(f"Missing water controls or motion captures: {sorted(missing)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--renderer", choices=["forward_plus", "gl_compatibility"], required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    project = Path(__file__).resolve().parents[1]
    started = time.monotonic()
    timeout = capture_timeout(args.renderer, started)
    with validation_editor(args.godot) as editor, tempfile.TemporaryDirectory(prefix="sphere-review-") as userdata:
        try:
            result = subprocess.run([
                str(editor), "--path", str(project), "--rendering-method", args.renderer,
                "--audio-driver", "Dummy", "--resolution", "1280x720",
                "--script", "res://tests/spherical_creature_test.gd", "--", "--capture", str(output),
            ], env=isolated_env(Path(userdata)), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                text=True, encoding="utf-8", errors="replace", timeout=timeout)
        except subprocess.TimeoutExpired as error:
            log = error.stdout or b""
            if isinstance(log, bytes):
                log = log.decode("utf-8", "replace")
            (output / "runtime.log").write_text(log + f"\nSPHERE_REVIEW_TIMEOUT: {timeout} seconds\n", encoding="utf-8")
            raise
    (output / "runtime.log").write_text(result.stdout, encoding="utf-8")
    if result.returncode or ERROR.search(result.stdout) or "SPHERICAL_CREATURE_PASSED" not in result.stdout:
        print(result.stdout, flush=True)
        raise RuntimeError(f"Spherical graphical acceptance failed; inspect {output / 'runtime.log'}")
    check_captures(output)
    chorus = output / "chorus"
    views = {f"{view}-{locale}-{width}.png" for view in ("call", "trust-35", "trust-wait", "trust-refused", "trust-70",
                                                       "homecoming", "nest", "reply", "album")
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
    water_timeout = capture_timeout(args.renderer, started)
    print(f"Shore review in {args.renderer} with {water_timeout} seconds available", flush=True)
    review_water(args.godot, args.renderer, project, output / "water", water_timeout)
    print(f"Spherical graphics passed in {args.renderer}: {output}")


if __name__ == "__main__":
    main()
