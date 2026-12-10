"""LT-227 (LT-210 §2.1, §2.2, §2.6): tools/mapgen/promote_map.gd and the maps/ pin.

  python3 -m unittest discover -s tools/balance/tests -v

promote_map.gd writes res://data and res://maps, so every run here goes on a throwaway clone
of the project (without .git); the real data/ and maps/ are only read.
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
GODOT = os.environ.get("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot")


def read(path):
    with open(path, "rb") as f:
        return f.read()


class CurrentMapPinTest(unittest.TestCase):
    """LT-210 §2.1: data/map.json is the promoted map, byte for byte."""

    def test_data_map_json_is_the_current_library_map(self):
        name = read(os.path.join(REPO, "maps", "current.txt")).decode().strip()
        self.assertRegex(name, r"^[A-Za-z0-9][A-Za-z0-9_.-]*$")
        self.assertEqual(read(os.path.join(REPO, "data", "map.json")),
                         read(os.path.join(REPO, "maps", name, "map.json")))


V3_MIN = os.path.join(REPO, "tests", "fixtures", "maps", "v3_min")


def break_height(text):
    """v3_min with a sea cell (22, 0) at level 1: a map that must fail check_map."""
    root = json.loads(text)
    row = root["heights"][0]
    root["heights"][0] = row[:22] + "1" + row[23:]
    return json.dumps(root, indent=1)


@unittest.skipUnless(os.access(GODOT, os.X_OK), "Godot binary not found (set $GODOT)")
class CheckMapCliTest(unittest.TestCase):
    """LT-228 (LT-210 §2.5): check_map.gd exit codes: 0 valid, 1 failing, 2 bad arguments."""

    def run_check(self, *args):
        r = subprocess.run([GODOT, "--headless", "--path", REPO, "-s",
                            "res://tools/mapgen/check_map.gd", "--", *args],
                           capture_output=True, text=True, timeout=300)
        return r.returncode, r.stdout + r.stderr

    def test_valid_v3_map_exits_0_and_a_broken_copy_exits_1(self):
        with tempfile.TemporaryDirectory() as d:  # a copy: check_map writes map_art/islands.svg
            for n in ("map.json", "meta.json"):
                shutil.copyfile(os.path.join(V3_MIN, n), os.path.join(d, n))
            code, out = self.run_check("--map", d)
            self.assertTrue(os.path.isfile(os.path.join(d, "map_art", "islands.svg")), out)
        self.assertEqual(code, 0, out)
        self.assertIn("result: PASS", out)
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "map.json"), "w") as f:
                f.write(break_height(read(os.path.join(V3_MIN, "map.json")).decode()))
            shutil.copyfile(os.path.join(V3_MIN, "meta.json"), os.path.join(d, "meta.json"))
            code, out = self.run_check("--map", d)
        self.assertEqual(code, 1, out)
        self.assertIn("result: FAIL", out)

    def test_missing_map_argument_exits_2(self):
        for args in ([], ["--map"], ["--map", "--x"]):
            code, out = self.run_check(*args)
            self.assertEqual(code, 2, f"{args}: {out}")


@unittest.skipUnless(os.access(GODOT, os.X_OK), "Godot binary not found (set $GODOT)")
class PromoteMapTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.proj = os.path.join(self._tmp.name, "proj")
        os.makedirs(self.proj)
        for n in os.listdir(REPO):
            if n in (".git", "reports", "build"):
                continue
            subprocess.run(["cp", "-c", "-R", os.path.join(REPO, n), self.proj], check=True)

    def p(self, *parts):
        return os.path.join(self.proj, *parts)

    def add_map(self, name, like="small_s1", art=None, text=None):
        d = self.p("maps", name)
        os.makedirs(d)
        if text is None:
            shutil.copyfile(self.p("maps", like, "map.json"), os.path.join(d, "map.json"))
        else:
            with open(os.path.join(d, "map.json"), "w") as f:
                f.write(text)
        for fname, body in (art or {}).items():
            os.makedirs(os.path.join(d, "map_art"), exist_ok=True)
            with open(os.path.join(d, "map_art", fname), "wb") as f:
                f.write(body)

    def run_promote(self, *args):
        r = subprocess.run([GODOT, "--headless", "--path", self.proj, "-s",
                            "res://tools/mapgen/promote_map.gd", "--", *args],
                           capture_output=True, text=True, timeout=300)
        return r.returncode, r.stdout + r.stderr

    def snapshot(self):
        return (read(self.p("data", "map.json")), read(self.p("maps", "current.txt")),
                sorted(os.listdir(self.p("data"))))

    def current(self):
        return read(self.p("maps", "current.txt")).decode().strip()

    def test_copies_map_byte_for_byte_and_writes_current(self):
        # LT-236: the copy starts on the shipped map (spit_01), so promoting small_s1 changes it.
        self.assertEqual(self.current(), "spit_01")
        code, out = self.run_promote("--name", "small_s1")
        self.assertEqual(code, 0, out)
        self.assertEqual(read(self.p("data", "map.json")),
                         read(self.p("maps", "small_s1", "map.json")))
        self.assertEqual(read(self.p("maps", "current.txt")).decode().strip(), "small_s1")

    def test_promoting_the_current_map_leaves_data_map_unchanged(self):
        before = read(self.p("data", "map.json"))
        code, out = self.run_promote("--name", self.current())
        self.assertEqual(code, 0, out)
        self.assertEqual(read(self.p("data", "map.json")), before)

    def test_missing_or_invalid_map_exits_1_and_changes_nothing(self):
        self.add_map("broken", text='{"not": "a map"}')
        self.add_map("garbage", text="{nope")
        before = self.snapshot()
        for name in ("ghost", "broken", "garbage"):
            code, out = self.run_promote("--name", name)
            self.assertEqual(code, 1, name + ": " + out)
            self.assertEqual(self.snapshot(), before, name)

    def test_refuses_a_map_that_fails_check_map_and_promotes_the_same_map_unbroken(self):
        """LT-228 (§2.1 step 5): a v3 map failing C1-C12 is refused, nothing changes; the
        unbroken copy (same meta.json) promotes, so the refusal is the check's, not the format's."""
        good = read(os.path.join(V3_MIN, "map.json")).decode()
        for name, text in (("v3_bad", break_height(good)), ("v3_good", good)):
            self.add_map(name, text=text)
            shutil.copyfile(os.path.join(V3_MIN, "meta.json"), self.p("maps", name, "meta.json"))
        before = self.snapshot()
        code, out = self.run_promote("--name", "v3_bad")
        self.assertEqual(code, 1, out)
        self.assertIn("FAIL", out)
        self.assertEqual(self.snapshot(), before)
        code, out = self.run_promote("--name", "v3_good")
        self.assertEqual(code, 0, out)
        self.assertEqual(read(self.p("data", "map.json")).decode(), good)

    def test_bad_names_exit_2(self):
        before = self.snapshot()
        for args in ([], ["--name"], ["--name", ""], ["--name", "_candidates"],
                     ["--name", "../maps/small_s1"], ["--name", "a/b"], ["--name", "a\\b"]):
            code, out = self.run_promote(*args)
            self.assertEqual(code, 2, f"{args}: {out}")
            self.assertEqual(self.snapshot(), before, str(args))

    def test_map_art_is_replaced_and_removed_when_the_map_has_none(self):
        os.makedirs(self.p("data", "map_art"), exist_ok=True)  # the clone has the shipped one
        with open(self.p("data", "map_art", "stale.png"), "wb") as f:
            f.write(b"stale")
        self.add_map("arty", art={"a.png": b"AAA", "b.png": b"BBB"})
        code, out = self.run_promote("--name", "arty")
        self.assertEqual(code, 0, out)
        self.assertEqual(sorted(os.listdir(self.p("data", "map_art"))), ["a.png", "b.png"])
        self.assertEqual(read(self.p("data", "map_art", "a.png")), b"AAA")
        code, out = self.run_promote("--name", "small_s1")
        self.assertEqual(code, 0, out)
        self.assertFalse(os.path.exists(self.p("data", "map_art")))


if __name__ == "__main__":
    unittest.main()
