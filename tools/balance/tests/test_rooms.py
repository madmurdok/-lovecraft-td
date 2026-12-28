"""LT-216 lab side (docs/design/LT-216-bot-lab-rooms.md §3, §4, §6 behaviours 14-17): the optional
rooms.json, the patch-target check, the shrine_night bot key, the four room variants and the
rooms table. Stdlib unittest, no Godot; expected numbers are computed from the base files.

  python3 -m unittest discover -s tools/balance/tests -v
"""
import json
import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import balance  # noqa: E402
from balance import PatchError  # noqa: E402
import test_balance as tb  # noqa: E402  (module import: its tests are not collected twice)

META = tb.META

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
ROOMS_COPY = os.path.join(balance.MAPS, "rooms_v1.rooms.json")
CREW_COPY = os.path.join(balance.MAPS, "rooms_v1.crew.json")


def load_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def bought_rooms(doc):
    """Room id -> cost of every room a variant may reprice: all but the built-in ones."""
    return {k: r["cost"] for k, r in doc["rooms"].items() if "built_in" not in r}  # LT-290


# --- 14: files may add rooms.json ----------------------------------------------------------

class OptionalRoomsFileTest(tb.TempDirs):
    def variant(self, files):
        self.write(self.variants, "v.json", {"files": files})
        return balance.load_variant("v")

    def test_rooms_json_may_be_named_although_data_lacks_it(self):
        self.write(self.data, "economy.json", {"starting_gold": 1})
        self.assertFalse(os.path.exists(os.path.join(self.data, "rooms.json")))
        v = self.variant({"rooms.json": "rooms_v1.rooms.json"})
        self.assertEqual(v["files"], {"rooms.json": "rooms_v1.rooms.json"})

    def test_a_file_data_has_is_still_accepted(self):
        self.write(self.data, "crew.json", {"enabled": True})
        v = self.variant({"crew.json": "rooms_v1.crew.json"})
        self.assertEqual(v["files"], {"crew.json": "rooms_v1.crew.json"})

    def test_any_other_missing_name_is_still_an_error(self):
        self.write(self.data, "economy.json", {"starting_gold": 1})
        for name in ("nope.json", "rooms2.json", "Rooms.json"):
            with self.assertRaises(PatchError) as cm:
                self.variant({name: "rooms_v1.rooms.json"})
            self.assertIn(f"no data file data/{name}", str(cm.exception))

    def test_the_optional_name_must_still_be_a_bare_file_name(self):
        with self.assertRaises(PatchError) as cm:
            self.variant({"sub/rooms.json": "rooms_v1.rooms.json"})
        self.assertIn("no data file data/sub/rooms.json", str(cm.exception))

    def test_the_optional_file_is_copied_into_the_run_data(self):
        self.write(self.data, "economy.json", {"starting_gold": 1})
        v = self.variant({"rooms.json": "rooms_v1.rooms.json"})
        dest = os.path.join(self.tmp, "out")
        balance.materialize(v, dest)
        self.assertEqual(self.read(os.path.join(dest, "rooms.json")), self.read(ROOMS_COPY))
        self.assertFalse(os.path.exists(os.path.join(self.data, "rooms.json")))


# --- 15: a rooms.json patch edits the copy -------------------------------------------------

class PatchTargetTest(tb.TempDirs):
    ROOMS = {"rooms": {"shrine": {"cost": 120, "needs": ["sigil_room"]}}}

    def setUp(self):
        super().setUp()
        self.write(self.data, "economy.json", {"starting_gold": 1})
        self.write(self.tmp, "rooms.json", self.ROOMS)
        p = mock.patch.object(balance, "MAPS", self.tmp)
        p.start()
        self.addCleanup(p.stop)

    def test_patch_edits_the_copied_file_and_not_the_source(self):
        dest = os.path.join(self.tmp, "out")
        v = {"name": "v", "flags": [], "files": {"rooms.json": "rooms.json"},
             "patch": {"rooms.json": {"rooms": {"shrine": {"cost": 0}}}}}
        balance.materialize(v, dest)
        out = json.loads(self.read(os.path.join(dest, "rooms.json")))
        self.assertEqual(out["rooms"]["shrine"], {"cost": 0, "needs": ["sigil_room"]})
        self.assertEqual(json.loads(self.read(os.path.join(self.tmp, "rooms.json"))), self.ROOMS)

    def test_a_rooms_patch_without_files_is_an_error_naming_the_variant(self):
        v = {"name": "myvar", "flags": [], "patch": {"rooms.json": {"rooms": {}}}}
        with self.assertRaises(PatchError) as cm:
            balance.materialize(v, os.path.join(self.tmp, "out"))
        msg = str(cm.exception)
        self.assertIn("myvar", msg)
        self.assertIn("no data file data/rooms.json", msg)

    def test_a_patch_may_not_add_a_room_key_the_copy_lacks(self):
        v = {"name": "v", "flags": [], "files": {"rooms.json": "rooms.json"},
             "patch": {"rooms.json": {"rooms": {"nosuch": {"cost": 1}}}}}
        with self.assertRaises(PatchError) as cm:
            balance.materialize(v, os.path.join(self.tmp, "out"))
        self.assertIn("nosuch", str(cm.exception))


# --- 13 (lab): the shrine_night bot key ----------------------------------------------------

class ShrineNightKeyTest(tb.TempDirs):
    TABLE = {"tunables": {"build_first": 5, "flare_min_live": 4},
             "strategies": [{"name": "mundane", "cycle": ["rifleman"]}]}

    def setUp(self):
        super().setUp()
        self.write(self.tmp, "strategies.json", self.TABLE)
        p = mock.patch.object(balance, "STRATEGIES_FILE", os.path.join(self.tmp, "strategies.json"))
        p.start()
        self.addCleanup(p.stop)
        self.dest = os.path.join(self.tmp, "bot_v.json")

    def bot(self, patch):
        balance.materialize_bot({"name": "v", "bot": patch}, self.dest)
        return load_json(self.dest)

    def test_shrine_night_may_be_added_to_the_tunables(self):
        self.assertNotIn("shrine_night", self.TABLE["tunables"])
        out = self.bot({"tunables": {"shrine_night": 1}})
        self.assertEqual(out["tunables"], {"build_first": 5, "flare_min_live": 4,
                                           "shrine_night": 1})

    def test_shrine_night_must_be_a_number(self):
        with self.assertRaises(PatchError) as cm:
            self.bot({"tunables": {"shrine_night": "1"}})
        self.assertIn("shrine_night", str(cm.exception))

    def test_other_unknown_tunables_are_still_refused(self):
        with self.assertRaises(PatchError) as cm:
            self.bot({"tunables": {"shrine_day": 1}})
        self.assertIn("shrine_day", str(cm.exception))


# --- 16: the four room variants ------------------------------------------------------------

class RoomVariantsTest(unittest.TestCase):
    NAMES = ("rooms_v1", "rooms_cost_x2", "rooms_cost_d2", "rooms_shrine_free")

    @classmethod
    def setUpClass(cls):
        cls.base = load_json(ROOMS_COPY)
        cls.v = {n: balance.load_variant(n) for n in cls.NAMES}

    def materialized(self, name):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            dest = os.path.join(tmp, "data")
            balance.materialize(self.v[name], dest)
            return {f: load_json(os.path.join(dest, f))
                    for f in ("rooms.json", "crew.json", "economy.json")}

    def test_the_base_file_has_twelve_bought_rooms_and_one_built_in(self):
        self.assertEqual(len(bought_rooms(self.base)), 12)
        self.assertEqual(len(self.base["rooms"]), 13)

    def test_the_lab_copies_equal_the_game_fixtures(self):
        self.assertEqual(self.base, load_json(os.path.join(REPO, "tests/fixtures/rooms_full.json")))
        self.assertEqual(load_json(CREW_COPY),
                         load_json(os.path.join(REPO, "tests/fixtures/crew_rooms.json")))

    def test_every_variant_loads_with_the_lab_files_and_start_gold_300(self):
        for n in self.NAMES:
            v = self.v[n]
            self.assertEqual(v["files"], {"rooms.json": "rooms_v1.rooms.json",
                                          "crew.json": "rooms_v1.crew.json"}, n)
            self.assertEqual(v["patch"]["economy.json"], {"starting_gold": 300}, n)
            data = self.materialized(n)
            self.assertEqual(data["economy.json"]["starting_gold"], 300, n)
            self.assertEqual(data["crew.json"], load_json(CREW_COPY), n)

    def test_rooms_v1_is_the_base_table_unpatched(self):
        self.assertNotIn("rooms.json", self.v["rooms_v1"]["patch"])
        self.assertEqual(self.materialized("rooms_v1")["rooms.json"], self.base)

    def test_cost_variants_reprice_exactly_the_bought_rooms(self):
        base = bought_rooms(self.base)
        for name, f in (("rooms_cost_x2", lambda c: c * 2), ("rooms_cost_d2", lambda c: c // 2)):
            patch = self.v[name]["patch"]["rooms.json"]["rooms"]
            self.assertEqual(set(patch), set(base), name)  # all 12, no built-in room
            got = self.materialized(name)["rooms.json"]
            for room, cost in base.items():
                self.assertEqual(got["rooms"][room]["cost"], f(cost), f"{name} {room}")
            self.assertEqual(got["rooms"]["keepers_quarters"]["cost"], 0, name)

    def test_cost_variants_change_nothing_but_cost(self):
        for name in ("rooms_cost_x2", "rooms_cost_d2"):
            got = self.materialized(name)["rooms.json"]
            for room, row in got["rooms"].items():
                rest = {k: x for k, x in row.items() if k != "cost"}
                want = {k: x for k, x in self.base["rooms"][room].items() if k != "cost"}
                self.assertEqual(rest, want, f"{name} {room}")
            self.assertEqual({k: x for k, x in got.items() if k != "rooms"},
                             {k: x for k, x in self.base.items() if k != "rooms"})

    def test_x2_is_double_and_d2_half_of_every_base_cost(self):
        base = bought_rooms(self.base)
        x2 = {k: r["cost"] for k, r in self.materialized("rooms_cost_x2")["rooms.json"]["rooms"].items()}
        d2 = {k: r["cost"] for k, r in self.materialized("rooms_cost_d2")["rooms.json"]["rooms"].items()}
        for room, cost in base.items():
            self.assertEqual(x2[room], 2 * cost, room)
            self.assertEqual(d2[room] * 2, cost, room)  # every base cost is even

    def test_shrine_free_zeroes_the_shrine_and_starts_the_bot_on_day_one(self):
        got = self.materialized("rooms_shrine_free")["rooms.json"]
        self.assertEqual(got["rooms"]["shrine"]["cost"], 0)
        self.assertEqual(got["rooms"]["shrine"]["needs"], [])
        self.assertTrue(self.base["rooms"]["shrine"]["needs"])  # the base has a prerequisite
        for room, row in got["rooms"].items():
            if room != "shrine":
                self.assertEqual(row, self.base["rooms"][room], room)
        self.assertEqual(self.v["rooms_shrine_free"]["bot"], {"tunables": {"shrine_night": 1}})

    def test_the_other_variants_leave_the_bot_table_alone(self):
        for n in ("rooms_v1", "rooms_cost_x2", "rooms_cost_d2"):
            self.assertEqual(self.v[n]["bot"], {}, n)

    def test_the_shrine_free_bot_patch_applies_to_the_real_strategies_file(self):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            dest = os.path.join(tmp, "s.json")
            balance.materialize_bot(self.v["rooms_shrine_free"], dest)
            self.assertEqual(load_json(dest)["tunables"]["shrine_night"], 1)


# --- 17: the rooms table -------------------------------------------------------------------

def run(rooms=None, **kw):
    d = {"outcome": "lost", "waves_survived": 3, "gold": 10}
    if rooms is not None:
        d["rooms"] = rooms
    d.update(kw)
    return d


class RoomsTableTest(unittest.TestCase):
    def results(self, cells):
        return {(v, s): {"runs": r, "times": {}} for v, row in cells.items() for s, r in row.items()}

    def variants(self, *names):
        return [{"name": n, "description": "", "flags": []} for n in names]

    def table(self, cells):
        res = self.results(cells)
        strategies = list(next(iter(cells.values())))
        return balance.rooms_table(self.variants(*cells), strategies, res)

    def row(self, lines, variant, label):
        hits = [ln for ln in lines if ln.startswith(f"| {variant} | {label} |")]
        self.assertEqual(len(hits), 1, (variant, label, lines))
        return hits[0].split("|")[3].strip()

    def test_empty_when_no_run_carries_rooms(self):
        self.assertEqual(self.table({"v": {"a": [run(), run()]}}), [])
        self.assertEqual(self.table({"v": {"a": []}}), [])

    def test_cell_is_runs_that_built_it_of_n_with_the_median_day(self):
        runs_ = [run({"boathouse": 1}), run({"boathouse": 3, "shrine": 5}),
                 run({"boathouse": 2}), run({})]
        lines = self.table({"v": {"a": runs_}})
        self.assertEqual(self.row(lines, "v", "boathouse"), "3/4 d2")  # days 1,2,3
        self.assertEqual(self.row(lines, "v", "shrine"), "1/4 d5")
        self.assertEqual(self.row(lines, "v", "rooms built"), "1.0")  # 4 rooms in 4 runs

    def test_median_of_an_even_count_is_the_mean_of_the_middle_days(self):
        lines = self.table({"v": {"a": [run({"shrine": 3}), run({"shrine": 6})]}})
        self.assertEqual(self.row(lines, "v", "shrine"), "2/2 d4.5")

    def test_rows_sort_by_median_day_then_room_id(self):
        runs_ = [run({"zeta": 1, "alpha": 4, "beta": 4, "late": 9})]
        lines = self.table({"v": {"a": runs_}})
        rooms = [ln.split("|")[2].strip() for ln in lines if ln.startswith("| v |")][:4]
        self.assertEqual(rooms, ["zeta", "alpha", "beta", "late"])

    def test_runs_without_rooms_do_not_count_toward_n(self):
        runs_ = [run({"boathouse": 2}), run()]  # the second is a rooms-off style line
        lines = self.table({"v": {"a": runs_}})
        self.assertEqual(self.row(lines, "v", "boathouse"), "1/1 d2")

    def test_means_per_run_and_unlock_rows(self):
        runs_ = [run({"boathouse": 1}, room_gold=60, locked_waits=2, slot_beams=1, gold=10, waves_survived=3,
                     unlocks_used={"tower:harpooner": 2, "branch:rifleman.a": 1}),
                 run({"boathouse": 2}, room_gold=100, locked_waits=0, slot_beams=0, gold=30, waves_survived=5,
                     unlocks_used={"tower:harpooner": 1})]
        lines = self.table({"v": {"a": runs_}})
        self.assertEqual(self.row(lines, "v", "room gold"), "80.0")
        self.assertEqual(self.row(lines, "v", "locked waits"), "1.0")
        self.assertEqual(self.row(lines, "v", "slot beams"), "0.5")  # LT-290
        self.assertEqual(self.row(lines, "v", "gold left"), "20.0")
        self.assertEqual(self.row(lines, "v", "tower:harpooner"), "1.5")
        self.assertEqual(self.row(lines, "v", "branch:rifleman.a"), "0.5")  # 1 over 2 runs
        self.assertEqual(self.row(lines, "v", "wave reached"), balance.wave_reached_cell(runs_))
        self.assertNotEqual(self.row(lines, "v", "wave reached"), "-")

    def test_a_variant_without_room_runs_has_no_rows(self):
        lines = self.table({"v1": {"a": [run({"boathouse": 1})]}, "v0": {"a": [run()]}})
        self.assertTrue(any(ln.startswith("| v1 |") for ln in lines))
        self.assertFalse(any(ln.startswith("| v0 |") for ln in lines))

    def test_strategies_are_pooled_per_variant(self):
        lines = self.table({"v": {"a": [run({"shrine": 2})], "b": [run({"shrine": 4}), run({})]}})
        self.assertEqual(self.row(lines, "v", "shrine"), "2/3 d3")

    def test_report_places_it_after_the_hp_table_and_omits_it_without_rooms(self):
        variants = self.variants("v")
        with_rooms = self.results({"v": {"a": [run({"boathouse": 1}, lighthouse_hp=3)]}})
        without = self.results({"v": {"a": [run(lighthouse_hp=3)]}})
        md = balance.report(variants, ["a"], with_rooms, 1, 0.5, META)
        old = balance.report(variants, ["a"], without, 1, 0.5, META)
        self.assertIn("Rooms (LT-216)", md)
        self.assertLess(md.index("Lighthouse HP left"), md.index("Rooms (LT-216)"))
        self.assertLess(md.index("Rooms (LT-216)"), md.index("Variants:"))
        self.assertNotIn("Rooms (LT-216)", old)
        self.assertNotIn("boathouse", old)


if __name__ == "__main__":
    unittest.main()


# --- LT-256 behaviour 8: the rooms-off reference variants drop rooms.json ------------------

class RoomsOffReferenceTest(unittest.TestCase):
    """`pre_rooms` and `lt225_ref300` are the game without rooms although data/ now ships them:
    a null `files` value drops the file (LT-256 §5)."""

    def materialized(self, name):
        import tempfile
        v = balance.load_variant(name)
        with tempfile.TemporaryDirectory() as out:
            dest = os.path.join(out, "data")
            balance.materialize(v, dest)
            names = sorted(os.listdir(dest))
            docs = {f: load_json(os.path.join(dest, f)) for f in names if f.endswith(".json")}
        return names, docs

    def check(self, name, gold):
        names, docs = self.materialized(name)
        self.assertNotIn("rooms.json", names)
        self.assertEqual(docs["crew.json"],
                         load_json(os.path.join(balance.MAPS, "pre_rooms.crew.json")))
        self.assertNotIn("summoning_circle", docs["crew.json"]["crews"])
        self.assertEqual(docs["economy.json"]["starting_gold"], gold)
        self.assertEqual(docs["waves.json"]["build_phase_seconds"], 40)

    def test_pre_rooms_is_the_0_32_game(self):
        self.check("pre_rooms", 1000)

    def test_lt225_ref300_is_rooms_off_with_300(self):
        self.check("lt225_ref300", 300)

    def test_the_shipped_data_still_has_rooms_so_the_drop_is_the_variants_doing(self):
        self.assertTrue(os.path.isfile(os.path.join(REPO, "data", "rooms.json")))

    def test_a_variant_without_files_keeps_the_shipped_rooms(self):
        import tempfile
        v = balance.load_variant("baseline")
        with tempfile.TemporaryDirectory() as out:
            dest = os.path.join(out, "data")
            balance.materialize(v, dest)
            self.assertTrue(os.path.isfile(os.path.join(dest, "rooms.json")))


class DroppedFileTest(tb.TempDirs):
    def test_a_patch_of_a_dropped_file_is_an_error_naming_the_variant(self):
        self.write(self.data, "rooms.json", {"enabled": True})
        self.write(self.variants, "dropper.json", {
            "files": {"rooms.json": None}, "patch": {"rooms.json": {"enabled": False}}})
        v = balance.load_variant("dropper")
        with self.assertRaises(PatchError) as cm:
            balance.materialize(v, os.path.join(self.tmp, "out"))
        self.assertIn("variant dropper", str(cm.exception))
        self.assertIn("rooms.json", str(cm.exception))

    def test_a_null_files_value_is_accepted_and_a_bad_type_is_not(self):
        self.write(self.data, "rooms.json", {"enabled": True})
        self.write(self.variants, "ok.json", {"files": {"rooms.json": None}})
        self.assertEqual(balance.load_variant("ok")["files"], {"rooms.json": None})
        self.write(self.variants, "bad.json", {"files": {"rooms.json": 3}})
        with self.assertRaises(PatchError):
            balance.load_variant("bad")
