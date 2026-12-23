"""Proofs for real production paths and comparable coast captures."""
from pathlib import Path
import sys
import tempfile
from threading import Barrier
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import flight_clip
from validate_export import check_production


class PlaytestEvidence(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)

    def test_production_checks_overlap_but_do_not_share_user_data(self):
        meet = Barrier(2, timeout=5)
        homes = {}

        def run(name, command, package, env, timeout):
            self.assertEqual(package, self.root)
            self.assertEqual(timeout, 900)
            self.assertEqual(command[0], "game")
            self.assertIn("--sphere-gameplay-smoke", command)
            eggs = "--egg-production" in command
            homes[eggs] = (env["APPDATA"], env["XDG_DATA_HOME"])
            meet.wait()
            marker = "SPHERICAL_EGG_PRODUCTION_PASSED" if eggs else "SPHERICAL_GAMEPLAY_PASSED"
            (self.root / (name + ".log")).write_text(marker)

        result = check_production(run, "game", self.root, self.root, self.root, parallel=True)
        self.assertTrue(result["parallel"])
        self.assertTrue(set(homes[False]).isdisjoint(homes[True]))

    def test_one_missing_marker_rejects_the_package_in_both_modes(self):
        def run(name, *_args, **_kwargs):
            (self.root / (name + ".log")).write_text("SPHERICAL_GAMEPLAY_PASSED")

        for mode in (False, True):
            with self.subTest(mode=mode), self.assertRaisesRegex(RuntimeError, "egg_production"):
                check_production(run, "game", self.root, self.root, self.root, parallel=mode)

    def frames(self, name):
        folder = self.root / name
        folder.mkdir()
        for index in range(flight_clip.COUNT):
            (folder / f"coast-{index:03}.jpg").write_bytes(b"\xff\xd8" + bytes([index]) + b"\xff\xd9")
        flight_clip.record(folder, "forward_plus", 123, "4.6.3")
        return folder

    @patch("flight_clip.subprocess.run")
    def test_comparison_requires_untouched_frames_and_matching_recipe(self, run):
        old, new = self.frames("old"), self.frames("new")
        output = self.root / "compare.mp4"
        flight_clip.encode(new, output, old)
        args = run.call_args.args[0]
        self.assertIn("[0:v][1:v]hstack=inputs=2", args)
        self.assertLess(args.index(str(old / "coast-%03d.jpg")), args.index(str(new / "coast-%03d.jpg")))
        flight_clip.record(old, "gl_compatibility", 123, "4.6.3")
        with self.assertRaisesRegex(ValueError, "renderer"):
            flight_clip.encode(new, output, old)
        (new / "coast-000.jpg").write_bytes(b"\xff\xd8x\xff\xd9")
        with self.assertRaisesRegex(ValueError, "changed"):
            flight_clip.encode(new, output)
        self.assertEqual(run.call_count, 1)

    def test_incomplete_or_frozen_sequence_fails(self):
        path = self.frames("bad")
        for frame in path.glob("*.jpg"):
            frame.write_bytes(b"\xff\xd8x\xff\xd9")
        with self.assertRaisesRegex(ValueError, "Frozen"):
            flight_clip.sequence(path)
        (path / "coast-012.jpg").unlink()
        with self.assertRaisesRegex(ValueError, "consecutive"):
            flight_clip.sequence(path)


class WalkEvidence(unittest.TestCase):
    def test_identity_matching_keeps_species_and_route_directions_separate(self):
        from performance_route_report import reobserved
        def event(name, stage, kind="animals"):
            return {"id":name, "entity":kind, "stage":stage}

        rows = reobserved([
            {"cycle":0, "entries":[event("a", "walk_outward"), event("b", "walk_outward"),
                                   event("a", "walk_return"), event("b", "walk_return", "nests")]},
            {"cycle":1, "entries":[event("a", "walk_return"), event("c", "walk_outward")]},
        ])
        self.assertEqual(rows[0]["both_directions"], ["a"])
        self.assertEqual(rows[2]["again_after_reload"], ["a"])
        self.assertEqual(rows[3]["again_after_reload"], [])

    def test_walk_requires_both_routes_before_and_after_loading(self):
        from performance_route_report import walk_movie
        with tempfile.TemporaryDirectory() as folder, self.assertRaisesRegex(ValueError, "Missing walk"):
            walk_movie(Path(folder), [{"cycle":0, "stage":"walk_outward", "file":"walk/0000.jpg"}])
