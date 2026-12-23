#!/usr/bin/env python3
"""Build a scheduling profile from 1-3 complete main runs. Never executes project code from artifacts."""
import argparse
from collections import defaultdict
import hashlib
import json
import math
from pathlib import Path
import statistics
import zipfile

from ci_plan import ROOT, SOURCE_SHARDS, TIMING_PROFILE
from check_validation_contracts import read_contracts


def read_run(folder, run):
    if (run["branch"], run["event"], run["conclusion"]) != ("main", "push", "success"):
        raise ValueError("Only successful main push runs are eligible")
    names = {f"voxelverse-validate-source-{i}-push" for i in range(SOURCE_SHARDS)}
    values, artifacts, builds = {}, [], set()
    for artifact in run["artifacts"]:
        number, name = artifact["id"], artifact["name"]
        if type(number) is not int or name not in names:
            raise ValueError("Unexpected or duplicate shard")
        names.remove(name)
        path = folder / f"{number}.zip"
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        if artifact["digest"] != "sha256:" + digest:
            raise ValueError(f"{path.name}: artifact digest mismatch")
        with zipfile.ZipFile(path) as archive:
            if archive.namelist().count("results.json") != 1 or archive.getinfo("results.json").file_size > 16_000_000:
                raise ValueError("Expected one bounded results.json")
            data = json.loads(archive.read("results.json"))
        src = data["source"]
        if (data["passed"] is not True or data["provenance"]["reusable"] is not True
                or data["execution"] != "headless_source_project" or src["tracked_worktree_dirty"] is not False
                or src["complete"] is not True or src["commit"] != run["head_sha"] or src["tree"] != run["tree"]
                or not data["godot"].startswith("4.6.3.") or not data["environment"]["platform"].startswith("Linux")):
            raise ValueError(f"Unverified or mixed source in {name}")
        builds.add((data["godot"], src["source_sha256"]))
        found = []
        for check in data["checks"]:
            if check["passed"] is not True:
                raise ValueError("Failed check")
            if check["kind"] != "headless_godot":
                continue
            test, seconds = check["name"], check["seconds"]
            if (test in values or type(seconds) not in (int, float)
                    or not math.isfinite(seconds) or not 0 < seconds <= 86400):
                raise ValueError(f"Duplicate test or invalid duration: {test}")
            found.append(test)
            values[test] = seconds
        if not found or found != data["selected_tests"]:
            raise ValueError("Incomplete test shard")
        artifacts.append({"path": path.name, "name": name, "id": number, "sha256": digest,
                          "job_id": artifact["job_id"]})
    if names or len(builds) != 1:
        raise ValueError("Missing shards or inconsistent engine/source")
    return {"workflow_run_id": run["run_id"], "commit": run["head_sha"], "tree": run["tree"],
            "godot": builds.pop()[0], "runner": "ubuntu-latest", "artifacts": artifacts}, values


def profile(folder, runs, registered):
    if not 1 <= len(runs) <= 3 or len({r["run_id"] for r in runs}) != len(runs):
        raise ValueError("Supply one to three distinct runs, newest first")
    sources, samples = [], defaultdict(list)
    for run in runs:
        source, values = read_run(folder, run)
        if not sources and values.keys() != set(registered):
            raise ValueError("Newest run does not cover the current registry exactly")
        if sources and source["godot"] != sources[0]["godot"]:
            raise ValueError("Different engine versions")
        sources.append(source)
        for name, duration in values.items():
            samples[name].append(duration)
    return {"schema": 1, "purpose": "Median seconds from complete main runs for scheduling only.",
            "source": sources[0], "earlier_sources": sources[1:],
            "seconds": {k: round(statistics.median(samples[k]), 3) for k in sorted(registered)}}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path, help="Local run metadata next to <artifact-id>.zip archives")
    args = parser.parse_args()
    runs = json.loads(args.manifest.read_text(encoding="utf-8"))
    result = profile(args.manifest.parent, runs, read_contracts(ROOT)[1])
    target = ROOT / TIMING_PROFILE
    temporary = target.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    temporary.replace(target)
    print(f"Refreshed {len(result['seconds'])} measurements from {len(runs)} complete main runs")
