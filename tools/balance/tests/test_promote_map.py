"""LT-227 (LT-210 §2.1, §2.2, §2.6): tools/mapgen/promote_map.gd and the maps/ pin.

  python3 -m unittest discover -s tools/balance/tests -v

promote_map.gd writes res://data and res://maps, so every run here goes on a throwaway clone
of the project (without .git); the real data/ and maps/ are only read.
"""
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

    def test_copies_map_byte_for_byte_and_writes_current(self):
        self.assertEqual(read(self.p("maps", "current.txt")).decode().strip(), "two_front_s1")
        code, out = self.run_promote("--name", "small_s1")
        self.assertEqual(code, 0, out)
        self.assertEqual(read(self.p("data", "map.json")),
                         read(self.p("maps", "small_s1", "map.json")))
        self.assertEqual(read(self.p("maps", "current.txt")).decode().strip(), "small_s1")

    def test_promoting_the_current_map_leaves_data_map_unchanged(self):
        before = read(self.p("data", "map.json"))
        code, out = self.run_promote("--name", "two_front_s1")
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

    def test_bad_names_exit_2(self):
        before = self.snapshot()
        for args in ([], ["--name"], ["--name", ""], ["--name", "_candidates"],
                     ["--name", "../maps/small_s1"], ["--name", "a/b"], ["--name", "a\\b"]):
            code, out = self.run_promote(*args)
            self.assertEqual(code, 2, f"{args}: {out}")
            self.assertEqual(self.snapshot(), before, str(args))

    def test_map_art_is_replaced_and_removed_when_the_map_has_none(self):
        os.makedirs(self.p("data", "map_art"))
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
