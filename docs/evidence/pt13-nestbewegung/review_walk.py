#!/usr/bin/env python3
"""Replay the same fresh slot through alternating source checkouts and the normal autosave timer."""
import argparse
import json
import math
from pathlib import Path
import shutil
import statistics
import subprocess
import sys
import tempfile

PROJECT = Path(__file__).resolve().parents[3]
PROBE = Path(__file__).resolve().with_name("nest_walk.gd")
sys.path.insert(0, str(PROJECT / "tools"))
from validate_godot import ERROR
from validation_support import isolated_env, validation_editor


def source(project):
    def git(*args):
        return subprocess.check_output(["git", "-C", project, *args], text=True).strip()
    return {"commit": git("rev-parse", "HEAD"), "tree": git("rev-parse", "HEAD^{tree}"),
            "dirty": bool(git("status", "--porcelain"))}


def distribution(values):
    ordered = sorted(values)
    return {"count": len(ordered), "median_ms": statistics.median(ordered),
            "p95_ms": ordered[math.ceil(0.95 * len(ordered)) - 1],
            "p99_ms": ordered[math.ceil(0.99 * len(ordered)) - 1], "max_ms": ordered[-1]}


def summarize(data):
    summary = {k: data[k] for k in ("body", "seed", "physics_hz", "wait_ticks", "walk_ticks", "displacement_m", "starts")}
    for walking, name in [(False, "wait"), (True, "walk")]:
        values = [frame[2] / 1000 for frame in data["frames"] if frame[0] == walking]
        summary[name] = {**distribution(values), "over_100_ms": sum(value > 100 for value in values)}
    receipts = data["receipts"]
    summary["save_main"] = distribution([r["main_thread_ms"] for r in receipts])
    summary["save_capture"] = distribution([r["capture_ms"] for r in receipts])
    summary["first_save_main_ms"] = receipts[0]["main_thread_ms"]
    return summary


def execute(engine, project, profile, args, log, renderer, timeout):
    env = isolated_env(profile)
    env["VOXELVERSE_WALK_PROFILE"] = str(profile.resolve())
    display = ["--headless"] if renderer == "headless" else ["--rendering-method", renderer, "--windowed", "--resolution", "1600x900"]
    command = [str(engine), "--path", str(project), *display, "--audio-driver", "Dummy",
               "--script", str(PROBE), "--", *map(str, args)]
    with log.open("w", encoding="utf-8") as handle:
        result = subprocess.run(command, env=env, stdout=handle, stderr=subprocess.STDOUT, timeout=timeout)
    message = log.read_text(encoding="utf-8", errors="replace")
    if result.returncode or ERROR.search(message) or (args[0] == "walk" and "NEST_WALK_PASSED" not in message):
        raise RuntimeError(f"Check {log}\n{message[-1000:]}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--candidate", type=Path, default=PROJECT)
    parser.add_argument("--baseline", type=Path, help="Imported comparison checkout")
    parser.add_argument("--runs", type=int, default=2, choices=range(1, 7), metavar="1..6")
    parser.add_argument("--output", type=Path, required=True, help="New or empty result directory")
    parser.add_argument("--renderer", choices=["headless", "gl_compatibility", "forward_plus"], default="headless")
    parser.add_argument("--timeout", type=int, help="Seconds per process (default: 360 headless or 900 rendered)")
    parser.add_argument("--screenshots", action="store_true", help="Save the final rendered frame after recording timings")
    args = parser.parse_args()
    if args.timeout is not None and args.timeout < 1:
        parser.error("--timeout must be a positive number of seconds")
    if args.screenshots and args.renderer == "headless":
        parser.error("--screenshots requires a renderer")
    timeout = args.timeout if args.timeout is not None else (360 if args.renderer == "headless" else 900)
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if any(output.iterdir()):
        parser.error("--output must be empty to keep previous measurements")
    projects = {"candidate": args.candidate.resolve()}
    if args.baseline:
        projects = {"baseline": args.baseline.resolve(), **projects}
    for path in projects.values():
        if not (path / ".godot" / "global_script_class_cache.cfg").is_file():
            parser.error(f"Import the project before measuring: {path}")
    metadata = {k: source(p) for k, p in projects.items()}
    with validation_editor(args.godot) as engine, tempfile.TemporaryDirectory(prefix="voxelverse-walk-") as temp:
        workspace = Path(temp)
        fixture = workspace / "fixture"
        slot = workspace / "slot.txt"
        version = subprocess.check_output([str(engine), "--version"], text=True).strip()
        if not version.startswith("4.6.3."):
            parser.error(f"Expected Godot 4.6.3, got {version}")
        execute(engine, next(iter(projects.values())), fixture, ("create", slot, output), output / "fixture.log", args.renderer, timeout)
        results = []
        for iteration in range(args.runs):
            order = list(projects.items())
            if iteration % 2:
                order.reverse()
            for label, project in order:
                name = f"{label}-{iteration + 1}"
                profile = workspace / name
                shutil.copytree(fixture, profile)
                raw = output / f"{name}.json"
                route = ["walk", slot, raw]
                if args.screenshots:
                    route.append(output / f"{name}.png")
                execute(engine, project, profile, route, output / f"{name}.log", args.renderer, timeout)
                data = json.loads(raw.read_text(encoding="utf-8"))
                if not data["passed"] or data["seed"] != 15838 or len(data["receipts"]) != 8:
                    raise RuntimeError(f"Incomplete route: {name}")
                summary = {"run": name, **summarize(data)}
                results.append(summary)
                print(json.dumps(summary, ensure_ascii=False), flush=True)
                shutil.rmtree(profile)
        if len({r["body"] for r in results}) != 1:
            raise RuntimeError("The replays did not use the same body")
        report = {"godot": version, "renderer": args.renderer, "sources": metadata, "results": results}
        (output / "summary.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
