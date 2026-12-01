# Deutsche Spielbilder wiederholen

Für einen eigenen Lauf werden Godot 4.6.3, Python 3, eine ausgecheckte Voxelverse-Quelle und eine funktionierende Grafiksitzung benötigt. Das Skript unten als `capture_expedition.py` speichern. Der Ausgabeordner muss leer sein. Der Lauf erzeugt ein eigenes Benutzerprofil. Er protokolliert die echten Spielaktionen sowie die Auflösung und den SHA-256-Wert jedes Bildes. Zwischen den Stationen setzt diese Aufnahme die Figur an den jeweils untersuchten Ort. Die Fußwege mit normalen Bewegungseingaben sind in `gefuehrter-fussweg.json` dokumentiert.

```sh
python3 capture_expedition.py --project "$VV_PROJECT" --godot "$GODOT" --renderer gl_compatibility --locale de --output "$VV_WORK/expeditionsbilder"
```

SHA-256 der Aufnahmefassung `7619731b812353696ee946943808cb3c2c24e5446cdec4627548ed5e570c899e`

```python
"""Capture the regular creature expedition UI with isolated Voxelverse save data."""

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import time


FRAMES = [
    "01-new-game", "02-shaped-creature", "02b-route-at-nest", "03-forest", "04-freshwater",
    "05-species-scan", "06-confirmation", "07-first-wood", "08-loaded-village",
]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--renderer", choices=["forward_plus", "gl_compatibility"], required=True)
    parser.add_argument("--locale", choices=["de", "en"], default="de")
    args = parser.parse_args()
    project = args.project.resolve()
    sys.path.insert(0, str(project / "tools"))
    from validation_support import isolated_env, validation_editor
    from validate_godot import ERROR

    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if any(output.iterdir()):
        parser.error("Choose an empty output directory so stale captures cannot pass.")
    log_path = output / "runtime.log"
    def source():
        def git(*args):
            return subprocess.check_output(["git", "-C", str(project), *args], text=True).strip()
        return {"commit": git("rev-parse", "HEAD"), "tree": git("rev-parse", "HEAD^{tree}"),
                "checkout_changes": git("status", "--porcelain", "--untracked-files=normal").splitlines()}

    start_source = source()
    started = time.monotonic()
    timeout = False
    status = -1
    with validation_editor(args.godot) as editor, tempfile.TemporaryDirectory(prefix="vv-expedition-") as userdata:
        command = [
            str(editor), "--path", str(project), "--rendering-method", args.renderer,
            "--audio-driver", "Dummy", "--resolution", "1280x720", "--locale", args.locale,
            "--script", "res://tests/creature_expedition_world_test.gd",
            "--", "--capture", str(output),
        ]
        env = isolated_env(Path(userdata))
        preferences = Path(env["XDG_DATA_HOME"]) / "godot" / "app_userdata" / "Voxelverse"
        preferences.mkdir(parents=True, exist_ok=True)
        (preferences / "language_settings.cfg").write_text(
            f'[language]\nschema=1\npreference="{args.locale}"\n', encoding="utf-8")
        with log_path.open("wb") as stream:
            try:
                status = subprocess.run(command, env=env, stdout=stream,
                                        stderr=subprocess.STDOUT, timeout=1200).returncode
            except subprocess.TimeoutExpired:
                timeout = True
            finally:
                # Preserve the actual isolated runtime files (including atomic
                # backups and slot history) before the temporary home disappears.
                private = output / "diagnostic-userdata"
                shutil.copytree(preferences, private)
                private.chmod(0o700)
    log_text = log_path.read_text(encoding="utf-8", errors="replace")
    images = {}
    for frame in FRAMES:
        path = output / (frame + ".png")
        if not path.is_file():
            continue
        data = path.read_bytes()
        if data[:8] == b"\x89PNG\r\n\x1a\n" and data[12:16] == b"IHDR":
            width, height = struct.unpack(">II", data[16:24])
            images[path.name] = {"size": [width, height], "sha256": hashlib.sha256(data).hexdigest()}
    stages = [
        json.loads(line.removeprefix("EXPEDITION_STAGE "))
        for line in log_text.splitlines() if line.startswith("EXPEDITION_STAGE ")
    ]
    hud = [
        json.loads(line.removeprefix("EXPEDITION_HUD "))
        for line in log_text.splitlines() if line.startswith("EXPEDITION_HUD ")
    ]
    def evidence(prefix):
        return next((json.loads(line[len(prefix):]) for line in log_text.splitlines()
                     if line.startswith(prefix)), None)
    woodland = evidence("EXPEDITION_WOODLAND ")
    trip = evidence("EXPEDITION_WOOD_TRIP ")
    village = evidence("EXPEDITION_VILLAGE_VIEW ")
    observed_locale = next((line.removeprefix("EXPEDITION_CAPTURE_LOCALE ").strip()
                            for line in log_text.splitlines() if line.startswith("EXPEDITION_CAPTURE_LOCALE ")), "")
    final_source = source()
    passed = (start_source == final_source
              and observed_locale.replace("-", "_").split("_")[0] == args.locale
              and not timeout and status == 0 and not ERROR.search(log_text)
              and "CREATURE_EXPEDITION_WORLD_PASSED" in log_text
              and isinstance(woodland, dict) and len(woodland.get("visible_crowns", [])) >= 3
              and isinstance(trip, dict) and trip.get("pickup", {}).get("cargo") == "wood"
              and trip.get("delivery", {}).get("amount") == 1 and trip.get("end", {}).get("tribal_camera")
              and isinstance(village, dict) and village.get("residents") == 3 and bool(village.get("stock"))
              and len(images) == len(FRAMES) and all(v["size"] == [1280, 720] for v in images.values()))
    report = {
        "source_at_start": start_source, "source_at_exit": final_source,
        "renderer": args.renderer, "requested_locale": args.locale, "observed_locale": observed_locale,
        "passed": passed, "returncode": status, "timeout": timeout,
        "runtime_wall_seconds": round(time.monotonic() - started, 2),
        "scope": "Regular campaign and GUI; fixture placement between measured landmarks; real scan, design, drink, transition, wood delivery and save/load.",
        "timing_scope": "Includes loading, screenshots and staged setup. No human playtime measurement.",
        "stages": stages, "objective_hud": hud, "woodland_view": woodland, "wood_trip": trip,
        "village_view": village, "screenshots": images,
    }
    (output / "capture.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"{'PASS' if passed else 'FAIL'} {args.renderer} in {report['runtime_wall_seconds']} s: {output}")
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
```
