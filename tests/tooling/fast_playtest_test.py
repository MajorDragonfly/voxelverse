"""Probe ordering, complete coverage and trusted source-time inputs."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from check_validation_contracts import read_contracts
from ci_plan import source_shards, read_timings
from refresh_source_timings import profile
from validation_plan import read_rules, select_changes


class FirstChecksTest(unittest.TestCase):
    def setUp(self):
        self.data, self.owners = read_contracts(ROOT)
        self.rules = read_rules(ROOT, set(self.owners.values()))

    def select(self, *paths):
        return select_changes([{"path": p} for p in paths], self.data, self.owners, self.rules)

    def test_population_keeps_full_checks_and_prioritizes_both_real_failures(self):
        plan = self.select("world/surface/campaign_population.gd")
        pair = ["encounter_archive_test", "living_creatures_world_test"]
        self.assertEqual(plan["first_tests"][:2], pair)
        self.assertTrue(plan["requires_main"])
        self.assertEqual(set(plan["selected_tests"]), self.owners.keys())
        weights = read_timings(ROOT)
        before, totals = source_shards(plan["selected_tests"], weights)
        after, updated = source_shards(plan["selected_tests"], weights, plan["first_tests"])
        self.assertEqual(totals, updated)
        for old, new in zip(before, after):
            self.assertCountEqual(old["tests"], new["tests"])
            early = [name for name in pair if name in new["tests"]]
            self.assertEqual(new["tests"][:len(early)], early)

    def test_intersections_deduplicate_and_documentation_stays_empty(self):
        plan = self.select("creatures/player/player_recovery.gd", "tests/creature_scan_test.gd")
        self.assertIn("living_creatures_world_test", plan["first_tests"])
        self.assertEqual(plan["first_tests"].count("creature_scan_test"), 1)
        self.assertEqual(self.select("docs/notes.md")["first_tests"], [])
        self.assertEqual(self.select("tests/creature_scan_test.gd")["first_tests"], ["creature_scan_test"])
        self.assertEqual(self.select("space/testflight/flight_model.gd")["first_tests"][0], "test_flight_test")

    def test_scenario_cli_orders_and_rejects_unregistered_ids(self):
        cli = [sys.executable, str(ROOT / "tools/validate_godot.py"), "--list-tests", "--scenarios"]
        tests = subprocess.check_output(cli + ["creature_arrival", "creature_arrival"], text=True).splitlines()
        self.assertEqual(tests[0], "encounter_archive_test")
        self.assertEqual(len(tests), len(set(tests)))
        self.assertNotEqual(subprocess.run(cli + ["missing"], capture_output=True).returncode, 0)


class ProfileTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.folder = Path(directory.name)

    def run_info(self, number, value):
        results = {"passed": True, "execution": "headless_source_project", "provenance": {"reusable": True},
                   "source": {"commit": "a"*40, "tree": "b"*40, "complete": True,
                              "tracked_worktree_dirty": False, "source_sha256": "d"*64},
                   "godot": "4.6.3.fixture", "environment": {"platform": "Linux"},
                   "selected_tests": ["nest_test"], "checks": [{"kind": "headless_godot", "passed": True,
                                                              "name": "nest_test", "seconds": value}]}
        file = self.folder / f"{number}.zip"
        with ZipFile(file, "w") as archive:
            archive.writestr("results.json", json.dumps(results))
        return {"run_id": number, "head_sha": "a"*40, "tree": "b"*40, "event": "push",
                "branch": "main", "conclusion": "success", "artifacts": [
                    {"id": number, "job_id": number, "name": "voxelverse-validate-source-0-push",
                     "digest": "sha256:" + hashlib.sha256(file.read_bytes()).hexdigest()}]}

    @patch("refresh_source_timings.SOURCE_SHARDS", 1)
    def test_measured_median_and_incomplete_runs(self):
        runs = [self.run_info(i, v) for i, v in enumerate([8, 999, 7], 1)]
        self.assertEqual(profile(self.folder, runs, ["nest_test"])["seconds"], {"nest_test": 8})
        with self.assertRaises(ValueError):
            profile(self.folder, runs, ["nest_test", "missing_test"])
        for bad in [{"head_sha": "e"*40}, {"branch": "other"}, {"artifacts": []},
                    {"conclusion": "cancelled"}, {"artifacts": runs[0]["artifacts"]*2}]:
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                profile(self.folder, [runs[0] | bad], ["nest_test"])
        (self.folder / "1.zip").write_bytes(b"broken")
        with self.assertRaisesRegex(ValueError, "digest mismatch"):
            profile(self.folder, runs, ["nest_test"])
