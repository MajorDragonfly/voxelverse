#!/usr/bin/env python3
"""One native, read-only diagnosis of the preserved M7 PATH_LENGTH result."""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

PINNED = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
HEAD = "247cfb592bb98d92a69d215fe773a5ea4e39a235"
TREE = "b5a0ccd7b05aa58422e0605e0452ce886f3ce9ef"
SLOT_SHA = "9a99fed116dedc2efb48a376d193c31f5f27ff81170761f11eac2bd3a4a22fae"


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def inventory(root: Path) -> list[dict]:
    rows = []
    for path in sorted(root.rglob("*")):
        if path.is_symlink():
            raise RuntimeError(f"symlink in profile: {path}")
        if path.is_file():
            rows.append({"path": str(path.relative_to(root)), "bytes": path.stat().st_size, "sha256": sha(path)})
    return rows


def git(project: Path, *args: str) -> str:
    return subprocess.check_output(["git", "-C", str(project), *args], text=True).strip()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--project", required=True)
    parser.add_argument("--profile", required=True)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    project = Path(args.project).resolve()
    original = Path(args.profile).resolve()
    godot = Path(args.godot).resolve()
    output = Path(args.output).resolve()
    helper_root = Path(__file__).resolve().parent
    helper = helper_root / "epoch_path_geometry_diagnostic.gd"
    assert os.environ.get("DISPLAY") and os.environ.get("XAUTHORITY")
    assert not output.exists() and not output.is_relative_to(project) and not output.is_relative_to(original)
    assert git(project, "rev-parse", "HEAD") == HEAD
    assert git(project, "rev-parse", "HEAD^{tree}") == TREE
    assert git(project, "status", "--porcelain") == ""
    assert sha(godot) == PINNED
    slot = original / "xdg_data_home/godot/app_userdata/Voxelverse/saves/slot_d4_plow_checkpoint.json"
    assert sha(slot) == SLOT_SHA
    helper_before = {p.name: sha(p) for p in helper_root.glob("*.gd")}
    source_before = git(project, "status", "--porcelain=v2")
    profile_before = inventory(original)
    output.mkdir(parents=True)
    copied = output / "isolated-user"
    copied.mkdir()
    subprocess.run(["/usr/bin/cp", "-a", "--reflink=auto", str(original) + "/.", str(copied)], check=True)
    assert inventory(copied) == profile_before
    sys.path.insert(0, str(project / "tools"))
    from validation_support import isolated_env, validation_editor
    env = isolated_env(copied)
    command = []
    started = time.monotonic()
    with validation_editor(str(godot)) as editor:
        assert sha(Path(editor)) == PINNED
        command = [str(editor), "--path", str(project), "--rendering-method", "gl_compatibility",
                   "--resolution", "1920x1080", "--audio-driver", "Dummy", "--script", str(helper),
                   "--", "--source-slot", "user://saves/slot_d4_plow_checkpoint.json"]
        with (output / "diagnostic.log").open("wb") as log:
            result = subprocess.run(command, cwd=project, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=120)
    seconds = round(time.monotonic() - started, 3)
    text = (output / "diagnostic.log").read_text(errors="replace")
    lines = [line for line in text.splitlines() if line.startswith("EPOCH_PATH_LENGTH_DIAGNOSTIC ")]
    telemetry = json.loads(lines[0].split(" ", 1)[1]) if len(lines) == 1 else {}
    profile_after = inventory(original)
    helpers_after = {p.name: sha(p) for p in helper_root.glob("*.gd")}
    source_after = git(project, "status", "--porcelain=v2")
    passed = (result.returncode == 0 and len(lines) == 1 and telemetry.get("durable_unchanged") is True
              and telemetry.get("failure_branch") not in (None, "unknown", "no_reproduced_PATH_LENGTH_branch")
              and profile_before == profile_after and helper_before == helpers_after
              and source_before == source_after == "")
    manifest = {
        "passed": passed, "seconds": seconds, "exit_code": result.returncode, "command": command,
        "project_head": HEAD, "project_tree": TREE, "input_slot_sha256": SLOT_SHA,
        "helper_sha256": sha(helper), "log_sha256": sha(output / "diagnostic.log"),
        "original_profile_unchanged": profile_before == profile_after,
        "source_unchanged": source_before == source_after == "",
        "helpers_unchanged": helper_before == helpers_after, "telemetry": telemetry,
    }
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps(manifest))
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
