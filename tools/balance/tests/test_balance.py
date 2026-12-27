"""LT-56 balance lab: unit tests for tools/balance/balance.py (stdlib unittest, no Godot).

  python3 -m unittest discover -s tools/balance/tests -v

Godot is never started: main()'s Godot work goes through run_job and godot_bin, which these
tests replace; run_job itself is tested with subprocess.Popen replaced.
"""
import contextlib
import copy
import io
import json
import os
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import balance  # noqa: E402
from balance import PatchError  # noqa: E402


def patched(target, patch):
    t = copy.deepcopy(target)
    balance.apply_patch(t, patch)
    return t


# --- 1-3: merge, replacement, array addressing -------------------------------------------

class ApplyPatchTest(unittest.TestCase):
    def test_object_patch_deep_merges_and_keeps_siblings(self):
        doc = {"a": {"x": 1, "y": {"p": 2, "q": 3}}, "b": "keep"}
        self.assertEqual(patched(doc, {"a": {"y": {"q": 30}}}),
                         {"a": {"x": 1, "y": {"p": 2, "q": 30}}, "b": "keep"})

    def test_non_object_values_replace(self):
        doc = {"n": 1, "s": "a", "f": True, "arr": [1, 2, 3]}
        self.assertEqual(patched(doc, {"n": 5, "s": "b", "f": False, "arr": [9]}),
                         {"n": 5, "s": "b", "f": False, "arr": [9]})

    def test_array_index_negative_star_and_field_value(self):
        doc = {"t": [{"id": "a", "c": 1}, {"id": "b", "c": 2}, {"id": "a", "c": 3}]}
        self.assertEqual([i["c"] for i in patched(doc, {"t": {"0": {"c": 10}}})["t"]], [10, 2, 3])
        self.assertEqual([i["c"] for i in patched(doc, {"t": {"-1": {"c": 30}}})["t"]], [1, 2, 30])
        self.assertEqual([i["c"] for i in patched(doc, {"t": {"*": {"c": 0}}})["t"]], [0, 0, 0])
        self.assertEqual([i["c"] for i in patched(doc, {"t": {"id=a": {"c": 7}}})["t"]], [7, 2, 7])
        # a numeric field value is matched too
        self.assertEqual([i["c"] for i in patched(doc, {"t": {"c=2": {"c": 20}}})["t"]], [1, 20, 3])

    def test_array_of_scalars_by_index(self):
        self.assertEqual(patched({"l": [1, 2, 3]}, {"l": {"1": 5, "-1": 6}}), {"l": [1, 5, 6]})


# --- 4-6: errors --------------------------------------------------------------------------

class PatchErrorTest(unittest.TestCase):
    def err(self, doc, patch):
        with self.assertRaises(PatchError) as cm:
            balance.apply_patch(copy.deepcopy(doc), patch)
        return str(cm.exception)

    def test_missing_key_names_dotted_path_and_existing_keys(self):
        doc = {"lighthouse": {"oil": {"price": 1, "start": 2, "cap": 3}}}
        msg = self.err(doc, {"lighthouse": {"oil": {"prise": 2}}})
        self.assertIn("lighthouse.oil.prise", msg)
        self.assertIn("no such key", msg)
        for k in ("price", "start", "cap"):
            self.assertIn(k, msg)

    def test_select_errors_name_the_path(self):
        doc = {"t": [{"id": "a", "c": 1}], "e": []}
        cases = {
            "out of range": ({"t": {"5": {"c": 2}}}, "t"),
            "negative out of range": ({"t": {"-2": {"c": 2}}}, "t"),
            "star on empty": ({"e": {"*": 1}}, "e"),
            "unmatched field=value": ({"t": {"id=zzz": {"c": 2}}}, "t"),
            "non-index key on array": ({"t": {"c": 2}}, "t"),
        }
        for name, (patch, path) in cases.items():
            with self.subTest(name):
                self.assertIn(path, self.err(doc, patch))

    def test_type_change_is_rejected(self):
        doc = {"i": 1, "f": 1.5, "s": "x", "b": True, "l": [1], "o": {"k": 1}}
        for name, patch in {"int->str": {"i": "1"}, "str->int": {"s": 1},
                            "bool->int": {"b": 1}, "int->bool": {"i": True},
                            "float->bool": {"f": False}, "list->str": {"l": "x"},
                            "object->number": {"o": 1}, "int->null": {"i": None}}.items():
            with self.subTest(name):
                self.assertIn(list(patch)[0], self.err(doc, patch))

    def test_int_and_float_are_interchangeable(self):
        self.assertEqual(patched({"i": 1, "f": 1.5}, {"i": 2.5, "f": 3}), {"i": 2.5, "f": 3})

    def test_failed_patch_names_nested_array_path(self):
        doc = {"t": [{"id": "a", "c": 1}]}
        msg = self.err(doc, {"t": {"id=a": {"c": "x"}}})
        self.assertIn("t.0.c", msg)


# --- LT-111: optional keys a patch may add -------------------------------------------------

class OptionalKeysTest(unittest.TestCase):
    WAVES = {"build_phase_seconds": 40,
             "waves": [{"groups": [{"type": "cultist", "count": 8}]},
                       {"groups": [{"type": "hybrid", "count": 2}]}]}

    def apply(self, patch):
        doc = copy.deepcopy(self.WAVES)
        balance.apply_patch(doc, patch, optional=balance.OPTIONAL_KEYS["waves.json"])
        return doc

    def err(self, patch):
        with self.assertRaises(PatchError) as cm:
            self.apply(patch)
        return str(cm.exception)

    def test_wave_multipliers_may_be_added_to_the_addressed_waves_only(self):
        doc = self.apply({"waves": {"1": {"hp_mult": 2, "speed_mult": 0.5}}})
        self.assertEqual(doc["waves"][1], {"groups": [{"type": "hybrid", "count": 2}],
                                           "hp_mult": 2, "speed_mult": 0.5})
        self.assertEqual(doc["waves"][0], self.WAVES["waves"][0])
        doc = self.apply({"waves": {"*": {"speed_mult": 1.25}}})
        self.assertEqual([w["speed_mult"] for w in doc["waves"]], [1.25, 1.25])

    def test_barricades_dam_levels_is_accepted_and_other_keys_are_not(self):  # LT-245
        doc = {"enabled": True, "cost": 40}
        opt = balance.OPTIONAL_KEYS["barricades.json"]
        balance.apply_patch(doc, {"dam_levels": 0}, optional=opt)
        self.assertEqual(doc["dam_levels"], 0)
        with self.assertRaises(PatchError) as cm:
            balance.apply_patch(doc, {"walls": 3}, optional=opt)
        self.assertIn("no such key", str(cm.exception))

    def test_an_added_multiplier_can_be_patched_again(self):
        doc = self.apply({"waves": {"0": {"hp_mult": 2}}})
        balance.apply_patch(doc, {"waves": {"0": {"hp_mult": 3}}},
                            optional=balance.OPTIONAL_KEYS["waves.json"])
        self.assertEqual(doc["waves"][0]["hp_mult"], 3)

    def test_other_unknown_keys_and_misplaced_multipliers_are_still_errors(self):
        cases = {
            "typo in a wave": ({"waves": {"0": {"hp_mul": 2}}}, "waves.0.hp_mul"),
            "multiplier on a group": ({"waves": {"0": {"groups": {"0": {"hp_mult": 2}}}}},
                                      "waves.0.groups.0.hp_mult"),
            "multiplier at the root": ({"hp_mult": 2}, "hp_mult"),
        }
        for name, (patch, path) in cases.items():
            with self.subTest(name):
                msg = self.err(patch)
                self.assertIn(path, msg)
                self.assertIn("no such key", msg)

    def test_an_added_multiplier_must_be_a_number(self):
        for name, value in {"string": "2", "bool": True, "null": None, "list": [2]}.items():
            with self.subTest(name):
                self.assertIn("waves.0.hp_mult", self.err({"waves": {"0": {"hp_mult": value}}}))

    def test_without_optional_keys_adding_one_is_an_error(self):
        with self.assertRaises(PatchError) as cm:
            balance.apply_patch(copy.deepcopy(self.WAVES), {"waves": {"0": {"hp_mult": 2}}})
        self.assertIn("no such key", str(cm.exception))


# --- 7-8: materialize, load_variant --------------------------------------------------------

class TempDirs(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = self._tmp.name
        self.data = os.path.join(self.tmp, "data")
        self.variants = os.path.join(self.tmp, "variants")
        os.makedirs(self.data)
        os.makedirs(self.variants)
        for p in (mock.patch.object(balance, "DATA", self.data),
                  mock.patch.object(balance, "VARIANTS", self.variants)):
            p.start()
            self.addCleanup(p.stop)
        self.addCleanup(self._tmp.cleanup)

    def write(self, d, name, obj_or_text):
        text = obj_or_text if isinstance(obj_or_text, str) else json.dumps(obj_or_text)
        with open(os.path.join(d, name), "w", encoding="utf-8") as f:
            f.write(text)

    def read(self, path):
        with open(path, "rb") as f:
            return f.read()


class MaterializeTest(TempDirs):
    def test_unpatched_files_are_byte_identical_and_patch_applies(self):
        self.write(self.data, "a.json", '{ "x" : 1,\n  "y": [1,2] }\n')  # odd formatting
        self.write(self.data, "b.json", {"k": {"v": 1, "w": 2}})
        self.write(self.data, "notes.txt", "not json data")
        dest = os.path.join(self.tmp, "out")
        balance.materialize({"name": "v", "patch": {"b.json": {"k": {"v": 5}}}, "flags": []}, dest)
        self.assertEqual(self.read(os.path.join(dest, "a.json")),
                         self.read(os.path.join(self.data, "a.json")))
        self.assertEqual(json.loads(self.read(os.path.join(dest, "b.json"))),
                         {"k": {"v": 5, "w": 2}})
        # data/ itself untouched
        self.assertEqual(json.loads(self.read(os.path.join(self.data, "b.json"))),
                         {"k": {"v": 1, "w": 2}})

    def test_missing_data_file(self):
        self.write(self.data, "a.json", {"x": 1})
        with self.assertRaises(PatchError) as cm:
            balance.materialize({"name": "myvar", "patch": {"nope.json": {"x": 2}}, "flags": []},
                                os.path.join(self.tmp, "out"))
        self.assertIn("no data file data/nope.json", str(cm.exception))
        self.assertIn("myvar", str(cm.exception))

    def test_patch_error_is_prefixed_with_variant_name(self):
        self.write(self.data, "a.json", {"x": 1})
        with self.assertRaises(PatchError) as cm:
            balance.materialize({"name": "myvar", "patch": {"a.json": {"z": 2}}, "flags": []},
                                os.path.join(self.tmp, "out"))
        msg = str(cm.exception)
        self.assertTrue(msg.startswith("variant myvar"), msg)
        self.assertIn("a.json", msg)
        self.assertIn("z", msg)


    def test_waves_json_may_add_multipliers_and_other_files_may_not(self):
        waves = OptionalKeysTest.WAVES
        self.write(self.data, "waves.json", waves)
        self.write(self.data, "other.json", waves)
        dest = os.path.join(self.tmp, "out")
        balance.materialize({"name": "v", "patch": {"waves.json": {"waves": {"1": {"hp_mult": 2}}}},
                             "flags": []}, dest)
        out = json.loads(self.read(os.path.join(dest, "waves.json")))
        self.assertEqual(out["waves"][1]["hp_mult"], 2)
        self.assertNotIn("hp_mult", out["waves"][0])
        with self.assertRaises(PatchError) as cm:
            balance.materialize({"name": "v", "patch": {"other.json": {"waves": {"1": {"hp_mult": 2}}}},
                                 "flags": []}, os.path.join(self.tmp, "out2"))
        self.assertIn("no such key", str(cm.exception))


class LoadVariantTest(TempDirs):
    def test_good_variant(self):
        self.write(self.variants, "ok", "")  # not a .json: ignored
        self.write(self.variants, "ok.json", {"description": "d", "patch": {"a.json": {"x": 1}},
                                              "flags": ["--flare=0"]})
        v = balance.load_variant("ok")
        self.assertEqual((v["name"], v["description"], v["patch"], v["flags"]),
                         ("ok", "d", {"a.json": {"x": 1}}, ["--flare=0"]))

    def test_bad_variants(self):
        cases = {
            "unknown_key": {"patch": {}, "seeds": 3},
            "patch_entry_not_object": {"patch": {"a.json": 5}},
            "patch_not_object": {"patch": ["a.json"]},
            "flag_not_string": {"flags": [1]},
            "flags_not_list": {"flags": "--flare=0"},
            "top_not_object": [1, 2],
            "bad_json": "{not json",
        }
        for flag in balance.RESERVED_FLAGS:
            cases["reserved" + flag.strip("-=")] = {"flags": [flag + "x"]}
        self.assertEqual(len([c for c in cases if c.startswith("reserved")]), 5)
        for name, body in cases.items():
            self.write(self.variants, name + ".json", body)
            with self.subTest(name), self.assertRaises(PatchError):
                balance.load_variant(name)

    def test_bot_key_must_be_an_object_and_defaults_to_empty(self):
        self.write(self.variants, "nobot.json", {"patch": {}})
        self.assertEqual(balance.load_variant("nobot")["bot"], {})
        self.write(self.variants, "withbot.json", {"bot": {"tunables": {"build_first": 2}}})
        self.assertEqual(balance.load_variant("withbot")["bot"], {"tunables": {"build_first": 2}})
        for name, bot in {"list": [1], "string": "x", "number": 3, "null": None}.items():
            self.write(self.variants, "bot_" + name + ".json", {"bot": bot})
            with self.subTest(name), self.assertRaises(PatchError) as cm:
                balance.load_variant("bot_" + name)
            self.assertIn("'bot' must be an object", str(cm.exception))

    def test_bot_strategies_flag_is_reserved(self):
        self.write(self.variants, "own.json", {"flags": ["--bot-strategies=/tmp/x.json"]})
        with self.assertRaises(PatchError) as cm:
            balance.load_variant("own")
        self.assertIn("--bot-strategies=", str(cm.exception))

    def test_missing_variant_file(self):
        with self.assertRaises(PatchError) as cm:
            balance.load_variant("ghost")
        self.assertIn("ghost", str(cm.exception))


# --- LT-112: a variant's "bot" key patches a copy of tools/bot/strategies.json --------------

class BotPatchTest(TempDirs):
    TABLE = {"tunables": {"build_first": 5, "flare_min_live": 4},
             "strategies": [
                 {"name": "mundane", "about": "m", "cycle": ["rifleman", "rifleman", "harpooner"],
                  "branches": {"rifleman": "a", "harpooner": "a"}},
                 {"name": "occult", "about": "o", "prefix": ["rifleman"],
                  "cycle": ["elder_sign"], "branches": {"rifleman": "a"}, "cap_floor": 30,
                  "on_blocked": "fallback", "fallback": "rifleman", "fallback_max": 3,
                  "buy_sanity": True}]}

    def setUp(self):
        super().setUp()
        self.src = os.path.join(self.tmp, "strategies.json")
        self.write(self.tmp, "strategies.json", self.TABLE)
        p = mock.patch.object(balance, "STRATEGIES_FILE", self.src)
        p.start()
        self.addCleanup(p.stop)
        self.dest = os.path.join(self.tmp, "bot_v.json")

    def bot(self, patch):
        balance.materialize_bot({"name": "v", "bot": patch}, self.dest)
        with open(self.dest) as f:
            return json.load(f)

    def err(self, patch):
        before = self.read(self.src)
        with self.assertRaises(PatchError) as cm:
            balance.materialize_bot({"name": "v", "bot": patch}, self.dest)
        self.assertEqual(self.read(self.src), before)
        msg = str(cm.exception)
        self.assertTrue(msg.startswith("variant v: bot:"), msg)
        return msg

    def test_patch_goes_to_a_copy_and_the_repo_file_is_untouched(self):
        before = self.read(self.src)
        out = self.bot({"tunables": {"build_first": 2}})
        self.assertEqual(self.read(self.src), before)
        self.assertEqual(out["tunables"], {"build_first": 2, "flare_min_live": 4})
        self.assertEqual(out["strategies"], self.TABLE["strategies"])

    def test_arrays_replace_and_objects_merge(self):
        out = self.bot({"strategies": {"name=mundane": {"cycle": ["harpooner"],
                                                        "branches": {"rifleman": "b"}}}})
        row = out["strategies"][0]
        self.assertEqual(row["cycle"], ["harpooner"])  # replaced, not merged by index
        self.assertEqual(row["branches"], {"rifleman": "b", "harpooner": "a"})
        self.assertEqual(out["strategies"][1], self.TABLE["strategies"][1])

    def test_optional_row_fields_and_any_tower_id_in_branches_may_be_added(self):
        out = self.bot({"strategies": {"0": {"cap_floor": 20, "on_blocked": "skip",
                                             "buy_sanity": True,
                                             "branches": {"searchlight": "b"}}}})
        row = out["strategies"][0]
        self.assertEqual((row["cap_floor"], row["on_blocked"], row["buy_sanity"]),
                         (20, "skip", True))
        self.assertEqual(row["branches"]["searchlight"], "b")
        self.assertNotIn("searchlight", out["strategies"][1]["branches"])

    def test_types_are_checked(self):
        cases = {
            "cycle not a list": ({"strategies": {"0": {"cycle": "rifleman"}}}, "cycle"),
            "tunable a string": ({"tunables": {"build_first": "2"}}, "build_first"),
            "branch pick a number": ({"strategies": {"0": {"branches": {"rifleman": 1}}}},
                                     "rifleman"),
            "added branch a number": ({"strategies": {"0": {"branches": {"gate": 1}}}}, "gate"),
            "added cap_floor a string": ({"strategies": {"0": {"cap_floor": "30"}}}, "cap_floor"),
            "added buy_sanity a number": ({"strategies": {"0": {"buy_sanity": 1}}}, "buy_sanity"),
        }
        for name, (patch, frag) in cases.items():
            with self.subTest(name):
                self.assertIn(frag, self.err(patch))

    def test_unknown_strategy_and_unknown_keys_are_refused(self):
        cases = {
            "unknown strategy": ({"strategies": {"name=nosuch": {"cycle": ["x"]}}}, "nosuch"),
            "index out of range": ({"strategies": {"5": {"cycle": ["x"]}}}, "out of range"),
            "unknown row key": ({"strategies": {"0": {"colour": "red"}}}, "no such key"),
            "unknown tunable": ({"tunables": {"build_last": 3}}, "no such key"),
            "unknown root key": ({"towers": {}}, "no such key"),
        }
        for name, (patch, frag) in cases.items():
            with self.subTest(name):
                self.assertIn(frag, self.err(patch))

    def test_any_key_in_branches_does_not_loosen_other_places(self):
        # "*" accepts any key with a string value under strategies.*.branches only.
        for patch in ({"strategies": {"0": {"colour": "a"}}}, {"tunables": {"colour": "a"}},
                      {"colour": "a"}):
            with self.subTest(json.dumps(patch)):
                self.assertIn("no such key", self.err(patch))
        # A data/ patch is not loosened either: waves.json adds only its multipliers, other
        # files nothing, also next to a "bot" key.
        self.write(self.data, "waves.json", OptionalKeysTest.WAVES)
        self.write(self.data, "towers.json", {"branches": {"a": "x"}})
        for i, (f, p) in enumerate((("waves.json", {"waves": {"0": {"branches": "a"}}}),
                                    ("waves.json", {"colour": "a"}),
                                    ("towers.json", {"branches": {"gate": "a"}}))):
            with self.subTest(f + json.dumps(p)):
                with self.assertRaises(PatchError) as cm:
                    balance.materialize(
                        {"name": "v", "patch": {f: p}, "flags": [],
                         "bot": {"strategies": {"0": {"branches": {"gate": "a"}}}}},
                        os.path.join(self.tmp, "out%d" % i))
                self.assertIn("no such key", str(cm.exception))

    def test_a_strategy_rename_is_refused(self):
        for patch in ({"strategies": {"0": {"name": "plain"}}},
                      {"strategies": [{"name": "occult", "cycle": ["x"]},
                                      {"name": "mundane", "cycle": ["x"]}]},
                      {"strategies": [{"name": "mundane", "cycle": ["x"]}]}):
            with self.subTest(json.dumps(patch)):
                self.assertIn("name may not change", self.err(patch))

    def test_a_whole_array_with_the_same_names_is_accepted(self):
        rows = [{"name": "mundane", "cycle": ["harpooner"]}, {"name": "occult", "cycle": ["x"]}]
        self.assertEqual(self.bot({"strategies": rows})["strategies"], rows)

    def test_non_object_strategy_rows_are_a_bad_variant(self):
        for rows in ([1, 2], ["mundane", "occult"], [{"name": "mundane"}, None]):
            with self.subTest(json.dumps(rows)):
                self.assertIn("list of objects", self.err({"strategies": rows}))

    def test_real_strategies_file_patches(self):
        with mock.patch.object(balance, "STRATEGIES_FILE",
                               os.path.join(balance.REPO, "tools", "bot", "strategies.json")):
            out = self.bot({"tunables": {"flare_min_live": 8},
                            "strategies": {"name=light": {"branches": {"gate": "b"}}}})
            names = balance.bot_strategies()
        self.assertEqual(out["tunables"]["flare_min_live"], 8)
        light = [r for r in out["strategies"] if r["name"] == "light"][0]
        self.assertEqual(light["branches"]["gate"], "b")
        self.assertEqual([r["name"] for r in out["strategies"]], names)


# --- 11: strategies from the bot ----------------------------------------------------------

class BotStrategiesTest(unittest.TestCase):
    def test_reads_the_names_of_the_strategies_file_in_order(self):
        with tempfile.TemporaryDirectory() as d:
            f = os.path.join(d, "strategies.json")
            with open(f, "w") as out:
                json.dump({"tunables": {"build_first": 5, "flare_min_live": 4},
                           "strategies": [{"name": "gamma", "cycle": ["x"]},
                                          {"name": "alpha", "cycle": ["x"]},
                                          {"name": "beta", "cycle": ["x"]}]}, out)
            with mock.patch.object(balance, "STRATEGIES_FILE", f):
                self.assertEqual(balance.bot_strategies(), ["gamma", "alpha", "beta"])

    def test_real_bot_file(self):
        s = balance.bot_strategies()
        self.assertIn("mundane", s)
        self.assertEqual(len(s), len(set(s)))

    def test_real_bot_file_is_the_shipped_order(self):
        self.assertEqual(balance.STRATEGIES_FILE,
                         os.path.join(balance.REPO, "tools", "bot", "strategies.json"))
        self.assertEqual(balance.bot_strategies(),
                         ["mundane", "occult", "mixed", "madness", "demolition", "battery",
                          "resonator", "gate", "circle", "light"])

    def test_missing_or_bad_file_exits_naming_the_file(self):
        with tempfile.TemporaryDirectory() as d:
            f = os.path.join(d, "strategies.json")
            cases = {"missing": None, "bad json": "{", "no strategies": '{"tunables": {}}',
                     "row without name": '{"strategies": [{"cycle": ["x"]}]}',
                     "not an object": "[1]"}
            for what, text in cases.items():
                with self.subTest(what):
                    if text is None:
                        if os.path.exists(f):
                            os.remove(f)
                    else:
                        with open(f, "w") as out:
                            out.write(text)
                    with mock.patch.object(balance, "STRATEGIES_FILE", f):
                        with self.assertRaises(SystemExit) as cm:
                            balance.bot_strategies()
                    self.assertIn(f, str(cm.exception.code))


# --- 12: cell / report --------------------------------------------------------------------

def runs(won, lost, timeout=0):
    return ([{"outcome": "won"}] * won + [{"outcome": "lost"}] * lost
            + [{"outcome": "timeout"}] * timeout)


META = {"started": "2026-11-01 12:00:00", "commit": "abc1234", "jobs": 3,
        "uptime_start": "UP-START load 1.0", "uptime_end": "UP-END load 2.0", "wall": 12.0,
        "work": "/tmp/w"}


def table_rows(md):
    return [l for l in md.splitlines() if l.startswith("| ") and not l.startswith("| variant")]


class ReportTest(unittest.TestCase):
    def make(self, cells, seeds=20, target=0.5, times=None):
        """cells: {variant: {strategy: runs}}"""
        variants = [{"name": v, "description": "", "flags": []} for v in cells]
        strategies = list(next(iter(cells.values())))
        results = {(v, s): {"runs": r, "times": (times or {}).get((v, s), {})}
                   for v, row in cells.items() for s, r in row.items()}
        return balance.report(variants, strategies, results, seeds, target, META)

    def test_target_mark_at_the_threshold(self):
        md = self.make({"v": {"a": runs(10, 10), "b": runs(11, 9)}})
        row = table_rows(md)[0]
        self.assertIn("| 10/10 **yes** |", row)
        self.assertIn("| 11/9 no |", row)
        self.assertIn("| 1/2 |", row)  # met column

    def test_target_fraction_is_configurable_and_rounded_up(self):
        # 0.55 * 20 = 11 -> 10 losses is not enough
        row = table_rows(self.make({"v": {"a": runs(10, 10), "b": runs(9, 11)}}, target=0.55))[0]
        self.assertIn("| 10/10 no |", row)
        self.assertIn("| 9/11 **yes** |", row)
        # 0.5 * 5 = 2.5 -> 3
        row = table_rows(self.make({"v": {"a": runs(3, 2), "b": runs(2, 3)}}, seeds=5))[0]
        self.assertIn("| 3/2 no |", row)
        self.assertIn("| 2/3 **yes** |", row)
        # 0.7 * 10 is 7.000000000000001 in floating point: still 7
        row = table_rows(self.make({"v": {"a": runs(3, 7)}}, seeds=10, target=0.7))[0]
        self.assertIn("| 3/7 **yes** |", row)

    def test_timeouts_shown_and_counted_as_neither(self):
        # 9 losses + 2 timeouts: 11 non-wins, but only losses count toward >= 10
        row = table_rows(self.make({"v": {"a": runs(9, 9, 2), "b": runs(0, 10, 10)}}))[0]
        self.assertIn("| 9/9 (2 t/o) no |", row)
        self.assertIn("| 0/10 (10 t/o) **yes** |", row)
        self.assertIn("| 1/2 |", row)

    def test_header_and_seconds_per_run(self):
        times = {("v", "a"): {"real": 30.0, "user": 15.0}, ("v", "b"): {"real": 10.0, "user": 5.0}}
        md = self.make({"v": {"a": runs(5, 5), "b": runs(5, 5)}}, seeds=10, target=0.5,
                       times=times)
        for s in ("abc1234", "UP-START load 1.0", "UP-END load 2.0"):
            self.assertIn(s, md)
        head = md.split("| variant")[0]
        self.assertIn("10 seeds", head)
        self.assertIn("loses >= 5 of 10", head)
        row = table_rows(md)[0]
        self.assertIn("| 2.0 |", row)   # (30 + 10) s / 20 runs
        self.assertIn("| 0.50 |", row)  # user/real
        self.assertTrue(row.startswith("| v |"))

    def test_one_row_per_variant_in_order(self):
        md = self.make({"v1": {"a": runs(1, 1)}, "v2": {"a": runs(0, 2)}}, seeds=2)
        self.assertEqual([r.split("|")[1].strip() for r in table_rows(md)], ["v1", "v2"])

    def test_no_wave_table_without_waves_survived(self):
        self.assertNotIn("Where runs end", self.make({"v": {"a": runs(1, 1)}}, seeds=2))

    def test_wave_table_counts_losses_by_wave_and_early_share(self):
        # 5 waves: a won run survived 5; lost runs end in waves 1, 3, 3 and 4.
        def r(outcome, ws):
            return {"outcome": outcome, "waves_survived": ws}
        md = self.make({"v": {"a": [r("won", 5), r("lost", 0), r("lost", 2)],
                              "b": [r("lost", 2), r("lost", 3)]}}, seeds=3)
        wave_rows = [l for l in md.split("Where runs end")[1].splitlines()
                     if l.startswith("| v |")]
        self.assertEqual(len(wave_rows), 1)
        row = wave_rows[0]
        self.assertIn("| 1.0.1.0.0 (2.3) |", row)  # a: (5 + 0 + 2) / 3 survived
        self.assertIn("| 0.0.1.1.0 (2.5) |", row)
        self.assertIn("| 1.0.2.1.0 |", row)  # all strategies
        self.assertIn("| 2/5 (40%) |", row)  # survived waves 1..3: ws 5 and 3

    def test_target_needs_both_parts_with_flare_on_only(self):
        # 5 waves, early = 3, seeds 4 -> loses >= 2 and survives waves 1..3 in >= 3.
        def r(outcome, ws):
            return {"outcome": outcome, "waves_survived": ws}
        good = [r("lost", 3), r("lost", 4), r("won", 5), r("won", 5)]  # 4 survive early, 2 losses
        weak = [r("lost", 0), r("lost", 2), r("won", 5), r("won", 5)]  # 2 survive early
        md = self.make({"v": {"a": good, "b": weak}}, seeds=4)
        row = [l for l in md.splitlines() if l.startswith("| v |")][0]
        self.assertIn("2/2 e4 **yes**", row)
        self.assertIn("2/2 e2 no", row)
        self.assertIn("| 1/2 |", row)


class HpTableTest(unittest.TestCase):
    """LT-116: lighthouse HP left at run end."""

    def results(self, cells):
        return {(v, s): {"runs": r, "times": {}} for v, row in cells.items() for s, r in row.items()}

    def test_hp_cell_mean_and_median_to_one_decimal(self):
        runs_ = [{"lighthouse_hp": h} for h in (0, 1, 8)]
        self.assertEqual(balance.hp_cell(runs_), "3.0/1.0")  # mean 3.0, median 1
        # even count: median = average of the two middle values
        runs_ = [{"lighthouse_hp": h} for h in (0, 1, 2, 10)]
        self.assertEqual(balance.hp_cell(runs_), "3.2/1.5")  # 13 / 4 = 3.25 -> 3.2

    def test_hp_cell_skips_runs_without_the_field(self):
        runs_ = [{"lighthouse_hp": 4}, {"outcome": "lost"}, {"lighthouse_hp": 6}]
        self.assertEqual(balance.hp_cell(runs_), "5.0/5.0")  # not (4 + 0 + 6) / 3

    def test_hp_cell_dash_without_any_data(self):
        self.assertEqual(balance.hp_cell([]), "-")
        self.assertEqual(balance.hp_cell([{"outcome": "lost"}]), "-")

    def test_hp_table_empty_without_data(self):
        variants = [{"name": "v", "description": "", "flags": []}]
        res = self.results({"v": {"a": [{"outcome": "lost"}]}})
        self.assertEqual(balance.hp_table(variants, ["a"], res), [])

    def test_hp_table_row_per_variant_column_per_strategy(self):
        variants = [{"name": n, "description": "", "flags": []} for n in ("v2", "v1")]
        res = self.results({
            "v2": {"a": [{"lighthouse_hp": 2}], "b": [{"outcome": "lost"}]},
            "v1": {"a": [{"lighthouse_hp": 0}, {"lighthouse_hp": 4}], "b": [{"lighthouse_hp": 7}]},
        })
        lines = balance.hp_table(variants, ["a", "b"], res)
        self.assertIn("| variant | a | b |", lines)
        rows = [l for l in lines if l.startswith("| v")]
        self.assertEqual(rows[1:], ["| v2 | 2.0/2.0 | - |", "| v1 | 2.0/2.0 | 7.0/7.0 |"])

    def test_report_appends_hp_table_after_waves_table(self):
        def r(ws, hp=None):
            d = {"outcome": "lost", "waves_survived": ws}
            if hp is not None:
                d["lighthouse_hp"] = hp
            return d
        variants = [{"name": "v", "description": "", "flags": []}]
        with_hp = self.results({"v": {"a": [r(1, 3), r(2, 5)]}})
        without = self.results({"v": {"a": [r(1), r(2)]}})
        md = balance.report(variants, ["a"], with_hp, 2, 0.5, META)
        old = balance.report(variants, ["a"], without, 2, 0.5, META)
        self.assertLess(md.index("Where runs end"), md.index("Lighthouse HP left"))
        self.assertLess(md.index("Lighthouse HP left"), md.index("Variants:"))
        self.assertIn("| v | 4.0/4.0 |", md)
        # old logs: no hp table, and the rest of the report is the same
        self.assertNotIn("Lighthouse HP", old)
        self.assertEqual(md.split("\nLighthouse HP left")[0].rstrip("\n"),
                         old.split("\nVariants:")[0].rstrip("\n"))


class EventsTableTest(unittest.TestCase):
    """LT-139: the events table built from the RUN lines' `events` dicts."""

    VARIANTS = [{"name": "v", "description": "", "flags": []}]

    def results(self, cells):
        return {(v, s): {"runs": r, "times": {}} for v, row in cells.items() for s, r in row.items()}

    def test_event_names_are_sorted_and_skip_runs_without_events(self):
        runs_ = [{"events": {"SHOT": 1, "BLAST": 0}}, {"outcome": "lost"},
                 {"events": {"AAA": 2}}, {"events": "bad"}]
        self.assertEqual(balance.event_names(runs_), ["AAA", "BLAST", "SHOT"])
        self.assertEqual(balance.event_names([]), [])

    def test_event_cell_mean_one_decimal_missing_name_counts_zero_old_logs_skipped(self):
        runs_ = [{"events": {"SHOT": 1}}, {"events": {"SHOT": 2}}, {"events": {}}]
        self.assertEqual(balance.event_cell(runs_, "SHOT"), "1.0")  # 3 / 3 runs
        self.assertEqual(balance.event_cell(runs_, "BLAST"), "0.0")  # carried, absent: 0
        # a run without `events` is skipped, not counted as 0
        self.assertEqual(balance.event_cell(runs_ + [{"outcome": "lost"}], "SHOT"), "1.0")
        self.assertEqual(balance.event_cell([{"outcome": "lost"}], "SHOT"), "-")
        self.assertEqual(balance.event_cell([], "SHOT"), "-")

    def test_events_table_rows_sorted_by_name_zero_events_dropped(self):
        res = self.results({"v": {
            "a": [{"events": {"ZED": 2, "ALPHA": 4, "NEVER": 0}}],
            "b": [{"events": {"ZED": 0, "ALPHA": 0, "NEVER": 0}}]}})
        lines = balance.events_table(self.VARIANTS, ["a", "b"], res)
        self.assertIn("| variant | event | a | b |", lines)
        rows = [l for l in lines if l.startswith("| v ")]
        self.assertEqual(rows, ["| v | ALPHA | 4.0 | 0.0 |", "| v | ZED | 2.0 | 0.0 |"])

    def test_events_table_dash_for_a_strategy_without_events_and_empty_without_data(self):
        res = self.results({"v": {"a": [{"events": {"SHOT": 3}}], "b": [{"outcome": "lost"}]}})
        rows = [l for l in balance.events_table(self.VARIANTS, ["a", "b"], res)
                if l.startswith("| v ")]
        self.assertEqual(rows, ["| v | SHOT | 3.0 | - |"])
        old = self.results({"v": {"a": [{"outcome": "lost"}]}})
        self.assertEqual(balance.events_table(self.VARIANTS, ["a"], old), [])

    def test_report_ends_with_events_table_before_variants(self):
        res = self.results({"v": {"a": [{"outcome": "lost", "waves_survived": 1,
                                         "events": {"SHOT": 5}}]}})
        md = balance.report(self.VARIANTS, ["a"], res, 1, 0.5, META)
        self.assertIn("| v | SHOT | 5.0 |", md)
        self.assertLess(md.index("Sim events per run"), md.index("Variants:"))


# --- 13: run_job ---------------------------------------------------------------------------

def fake_proc(stdout_lines, rc=0, real=4.0, user=2.0, calls=None):
    """Stands in for subprocess.Popen: writes the output at once, wait() returns `rc`."""
    def popen(cmd, stdout=None, stderr=None, **kw):
        if calls is not None:
            calls.append(cmd)
        stdout.write("".join(l + "\n" for l in stdout_lines))
        stderr.write(f"some godot noise\nreal {real:.2f}\nuser {user:.2f}\nsys 0.10\n")
        return mock.Mock(returncode=rc, pid=0, wait=mock.Mock(return_value=rc))
    return popen


class RunJobTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.job = {"variant": "v", "strategy": "occult", "data": "/x/data_v", "flags": ["--flare=0"]}

    def run_job(self, lines, rc=0, seeds=2, calls=None):
        with mock.patch.object(balance.subprocess, "Popen", fake_proc(lines, rc, calls=calls)):
            return balance.run_job("/g/godot", self.job, seeds, self._tmp.name)

    def test_ok_job_parses_runs_and_times_and_plays_one_strategy(self):
        calls = []
        r = self.run_job(['noise', 'RUN {"outcome": "won"}', 'RUN {"outcome": "lost"}',
                          'SUMMARY []'], calls=calls)
        self.assertIsNone(r["problem"])
        self.assertEqual([x["outcome"] for x in r["runs"]], ["won", "lost"])
        self.assertEqual((r["times"]["real"], r["times"]["user"]), (4.0, 2.0))
        cmd = calls[0]
        for a in ("--seeds=2", "--data=/x/data_v", "--strategies=occult", "--flare=0"):
            self.assertIn(a, cmd)
        self.assertIn("/g/godot", cmd)

    def test_nonzero_exit_fails_the_job(self):
        r = self.run_job(['RUN {"outcome": "won"}', 'RUN {"outcome": "lost"}'], rc=1)
        self.assertIsNotNone(r["problem"])
        self.assertTrue(r["err"].endswith(".err"))

    def test_wrong_run_count_fails_the_job(self):
        for lines in (['RUN {"outcome": "won"}'],
                      ['RUN {"outcome": "won"}'] * 3):
            with self.subTest(len(lines)):
                self.assertIsNotNone(self.run_job(lines)["problem"])


# --- 13b: run_job timeout (LT-101), a real process ---------------------------------------

class RunJobTimeoutTest(unittest.TestCase):
    """A job still running at the limit is killed with its whole process group and fails.
    "godot" is a shell script that starts a grandchild `sleep`, records its pid and waits, so
    the job never ends by itself; the limit is patched to 1 s."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.pidfile = os.path.join(self._tmp.name, "child.pid")
        self.godot = os.path.join(self._tmp.name, "godot")
        with open(self.godot, "w") as f:
            f.write("#!/bin/sh\nsleep 60 &\necho $! > '%s'\nwait\n" % self.pidfile)
        os.chmod(self.godot, 0o755)
        self.job = {"variant": "v", "strategy": "mundane", "data": "/x/data_v", "flags": []}

    def _alive(self, pid):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return False
        return True

    def test_hung_job_is_killed_with_its_children_and_reported(self):
        # Under heavy load the stand-in may not reach `echo $!` within the limit, so there is
        # no grandchild to check (LT-288: load ~138, child.pid missing). Retry with a doubled
        # limit until the grandchild was started; each attempt still has to time out.
        for limit in (1, 2, 4, 8):
            with mock.patch.object(balance, "JOB_TIMEOUT_BASE", limit), \
                    mock.patch.object(balance, "JOB_TIMEOUT_PER_SEED", 0):
                t0 = time.monotonic()
                r = balance.run_job(self.godot, self.job, 2, self._tmp.name)
                elapsed = time.monotonic() - t0
            self.assertEqual(r["problem"], "timeout after %d s" % limit)
            if os.path.exists(self.pidfile) and os.path.getsize(self.pidfile) > 0:
                break
        self.assertEqual(r["runs"], [])
        self.assertLess(elapsed, 30)  # the grandchild sleeps 60 s: run_job did not wait for it
        self.assertTrue(os.path.exists(self.pidfile), "the stand-in never started its grandchild")
        with open(self.pidfile) as f:
            child = int(f.read())
        # The grandchild (Godot's stand-in under /usr/bin/time) is gone too; an orphan is
        # reaped by launchd/init shortly after the kill, so allow a moment.
        deadline = time.monotonic() + 5
        while self._alive(child) and time.monotonic() < deadline:
            time.sleep(0.05)
        alive = self._alive(child)
        if alive:
            os.kill(child, 9)
        self.assertFalse(alive, "the grandchild of the timed-out job is still running")

    def test_limit_scales_with_seeds(self):
        self.assertEqual(balance.JOB_TIMEOUT_BASE + balance.JOB_TIMEOUT_PER_SEED * 20, 1320)
        # A quick job under the limit is not a timeout.
        with open(self.godot, "w") as f:
            f.write("#!/bin/sh\nexit 0\n")
        with mock.patch.object(balance, "JOB_TIMEOUT_BASE", 5), \
                mock.patch.object(balance, "JOB_TIMEOUT_PER_SEED", 0):
            r = balance.run_job(self.godot, self.job, 0, self._tmp.name)
        self.assertIsNone(r["problem"])


# --- 9, 10, 13, 14: main -------------------------------------------------------------------

class MainTest(TempDirs):
    def setUp(self):
        super().setUp()
        self.write(self.data, "a.json", {"x": 1, "y": {"z": 2}})
        self.write(self.variants, "good.json", {"patch": {"a.json": {"x": 3}}})
        self.write(self.variants, "good2.json", {"patch": {}})
        self.work = os.path.join(self.tmp, "work")
        self.started = []
        self.lock = threading.Lock()
        p = mock.patch.object(balance, "bot_strategies", return_value=["s1", "s2", "s3"])
        p.start()
        self.addCleanup(p.stop)
        p = mock.patch.object(balance, "godot_bin", return_value="/fake/godot")
        p.start()
        self.addCleanup(p.stop)

    def fake_run_job(self, outcome="lost", problem=None, hold=None):
        def run(godot, job, seeds, logdir):
            with self.lock:
                self.started.append(job)
            if hold:
                hold(job)
            return dict(job, runs=[{"outcome": outcome}] * seeds, times={"real": 1.0, "user": 1.0},
                        problem=problem, log=os.path.join(logdir, "x.log"),
                        err=os.path.join(logdir, job["variant"] + "." + job["strategy"] + ".err"))
        return run

    def main(self, *args, run_job=None):
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(balance, "run_job", run_job or self.fake_run_job()), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = balance.main(list(args))
        return rc, out.getvalue(), err.getvalue()

    def test_bad_variants_exit_2_list_every_error_and_start_nothing(self):
        self.write(self.variants, "bad1.json", {"patch": {"a.json": {"nokey": 1}}})
        self.write(self.variants, "bad2.json", {"patch": {"a.json": {"x": "str"}}})
        with mock.patch.object(balance.subprocess, "run") as sp, \
                mock.patch.object(balance, "godot_bin") as gb:
            rc, out, err = self.main("good", "bad1", "bad2", "ghost", "--work=" + self.work)
            sp.assert_not_called()
            gb.assert_not_called()
        self.assertEqual(rc, 2)
        self.assertEqual(self.started, [])
        for s in ("bad1", "nokey", "bad2", "ghost"):
            self.assertIn(s, err)

    def test_check_validates_and_runs_nothing(self):
        rc, out, err = self.main("good", "--check", "--work=" + self.work)
        self.assertEqual(rc, 0, err)
        self.assertEqual(self.started, [])
        with open(os.path.join(self.work, "data_good", "a.json")) as f:
            self.assertEqual(json.load(f)["x"], 3)
        self.write(self.variants, "bad.json", {"patch": {"a.json": {"q": 1}}})
        rc, out, err = self.main("good", "bad", "--check", "--work=" + self.work)
        self.assertEqual(rc, 2)

    def test_work_inside_the_repo_exits_2(self):
        rc, out, err = self.main("good", "--work=" + os.path.join(balance.REPO, "tmp_balance_x"))
        self.assertEqual(rc, 2)
        self.assertEqual(self.started, [])
        self.assertFalse(os.path.exists(os.path.join(balance.REPO, "tmp_balance_x")))

    def test_unknown_strategy_exits_2(self):
        rc, out, err = self.main("good", "--strategies=s1,nope", "--work=" + self.work)
        self.assertEqual(rc, 2)
        self.assertIn("nope", err)
        self.assertEqual(self.started, [])

    def test_bad_option_values_exit_2(self):
        for a in ("--seeds=x", "--jobs=0", "--target=1.5", "--seeds=0", "--bogus=1", "-x"):
            with self.subTest(a):
                rc, out, err = self.main("good", a, "--work=" + self.work)
                self.assertEqual(rc, 2)
                self.assertEqual(self.started, [])

    def test_one_job_per_variant_and_strategy_and_report(self):
        outp = os.path.join(self.tmp, "r.md")
        rc, out, err = self.main("good", "good2", "--strategies=s3,s1", "--seeds=4",
                                 "--work=" + self.work, "--out=" + outp)
        self.assertEqual(rc, 0, err)
        self.assertEqual(sorted((j["variant"], j["strategy"]) for j in self.started),
                         sorted((v, s) for v in ("good", "good2") for s in ("s3", "s1")))
        for j in self.started:
            self.assertEqual(j["data"], os.path.join(self.work, "data_" + j["variant"]))
        with open(outp) as f:
            md = f.read()
        self.assertEqual(len(table_rows(md)), 2)
        self.assertIn("0/4 **yes**", md)

    def test_default_runs_every_strategy_of_the_bot(self):
        rc, out, err = self.main("good", "--work=" + self.work)
        self.assertEqual(rc, 0, err)
        self.assertEqual(sorted(j["strategy"] for j in self.started), ["s1", "s2", "s3"])

    def test_failed_job_exits_1_names_the_err_log_and_still_writes_the_report(self):
        outp = os.path.join(self.tmp, "r.md")
        rc, out, err = self.main("good", "--strategies=s2", "--work=" + self.work,
                                 "--out=" + outp, run_job=self.fake_run_job(problem="exit 1"))
        self.assertEqual(rc, 1)
        self.assertIn("good.s2.err", out + err)
        self.assertTrue(os.path.isfile(outp))

    def test_at_most_jobs_godot_processes_at_once(self):
        active = [0]
        peak = [0]
        reached = threading.Event()

        def hold(job):
            with self.lock:
                active[0] += 1
                peak[0] = max(peak[0], active[0])
                if active[0] >= 2:
                    reached.set()
            reached.wait(2.0)  # let a second worker start, if there is one
            time.sleep(0.02)
            with self.lock:
                active[0] -= 1

        rc, out, err = self.main("good", "good2", "--jobs=2", "--work=" + self.work,
                                 run_job=self.fake_run_job(hold=hold))
        self.assertEqual(rc, 0, err)
        self.assertEqual(len(self.started), 6)
        self.assertEqual(peak[0], 2)

    def test_jobs_one_runs_serially(self):
        active, peak = [0], [0]

        def hold(job):
            with self.lock:
                active[0] += 1
                peak[0] = max(peak[0], active[0])
            time.sleep(0.02)
            with self.lock:
                active[0] -= 1

        rc, out, err = self.main("good", "--jobs=1", "--work=" + self.work,
                                 run_job=self.fake_run_job(hold=hold))
        self.assertEqual(rc, 0, err)
        self.assertEqual(peak[0], 1)


    def test_bot_flag_only_for_a_variant_with_a_bot_key(self):
        self.write(self.variants, "baseline.json", {"patch": {}, "flags": ["--flare=0"]})
        self.write(self.variants, "botv.json",
                   {"flags": ["--flare=0"], "bot": {"tunables": {"build_first": 2}}})
        rc, out, err = self.main("baseline", "botv", "--strategies=s1", "--seeds=1",
                                 "--work=" + self.work)
        self.assertEqual(rc, 0, err)
        flags = {j["variant"]: j["flags"] for j in self.started}
        self.assertEqual(flags["baseline"], ["--flare=0"])
        path = os.path.join(self.work, "bot_botv.json")
        self.assertEqual(flags["botv"], ["--flare=0", "--bot-strategies=" + path])
        with open(path) as f:
            self.assertEqual(json.load(f)["tunables"]["build_first"], 2)
        self.assertFalse(os.path.exists(os.path.join(self.work, "bot_baseline.json")))

    def test_bad_bot_patches_exit_2_without_a_traceback(self):
        self.write(self.variants, "rows.json", {"bot": {"strategies": [1, 2]}})
        self.write(self.variants, "rename.json", {"bot": {"strategies": {"0": {"name": "x"}}}})
        self.write(self.variants, "typo.json", {"bot": {"tunables": {"build_frist": 2}}})
        self.write(self.variants, "notobj.json", {"bot": [1]})
        rc, out, err = self.main("good", "rows", "rename", "typo", "notobj", "--check",
                                 "--work=" + self.work)
        self.assertEqual(rc, 2)
        self.assertEqual(self.started, [])
        self.assertNotIn("Traceback", err)
        for s in ("variant rows: bot:", "list of objects", "variant rename: bot:",
                  "name may not change", "build_frist", "'bot' must be an object"):
            self.assertIn(s, err)

# --- LT-182 §3: a variant's "files" key copies whole data files from tools/balance/maps/ ------

class MapFilesTest(TempDirs):
    """docs/design/LT-182-bot-v2.md §3 (owner answer Q4): "files" maps a data file name to a
    JSON file under MAPS, copied over the data/ copy before the patch; bad values exit 2
    naming the variant; a variant without "files" materializes as before."""

    def setUp(self):
        super().setUp()
        self.maps = os.path.join(self.tmp, "maps")
        os.makedirs(os.path.join(self.maps, "sub"))
        p = mock.patch.object(balance, "MAPS", self.maps)
        p.start()
        self.addCleanup(p.stop)
        self.write(self.data, "map.json", '{"width": 1,\n "rows": ["S"]}\n')
        self.write(self.data, "waves.json", {"waves": [{"groups": [{"count": 1}]}]})
        self.write(self.data, "other.json", {"k": 1})
        self.v2_text = '{ "version": 2,\n  "width": 9, "rows": ["S.L"] }\n'
        self.write(self.maps, "v2.map.json", self.v2_text)
        self.write(os.path.join(self.maps, "sub"), "w.json",
                   {"waves": [{"groups": [{"count": 2, "route": "entry_1"}]}]})

    def variant(self, name, body):
        self.write(self.variants, name + ".json", body)
        return balance.load_variant(name)

    def test_files_replace_the_data_copy_byte_for_byte(self):
        v = self.variant("m", {"files": {"map.json": "v2.map.json", "waves.json": "sub/w.json"}})
        self.assertEqual(v["files"], {"map.json": "v2.map.json", "waves.json": "sub/w.json"})
        dest = os.path.join(self.tmp, "out")
        balance.materialize(v, dest)
        self.assertEqual(self.read(os.path.join(dest, "map.json")), self.v2_text.encode())
        self.assertEqual(self.read(os.path.join(dest, "waves.json")),
                         self.read(os.path.join(self.maps, "sub", "w.json")))
        self.assertEqual(self.read(os.path.join(dest, "other.json")),
                         self.read(os.path.join(self.data, "other.json")))
        # data/ and maps/ untouched
        self.assertEqual(json.loads(self.read(os.path.join(self.data, "map.json"))),
                         {"width": 1, "rows": ["S"]})

    def test_patch_applies_on_top_of_the_replaced_file(self):
        v = self.variant("m", {"files": {"map.json": "v2.map.json"},
                               "patch": {"map.json": {"width": 3}}})
        dest = os.path.join(self.tmp, "out")
        balance.materialize(v, dest)
        self.assertEqual(json.loads(self.read(os.path.join(dest, "map.json"))),
                         {"version": 2, "width": 3, "rows": ["S.L"]})
        self.assertEqual(self.read(os.path.join(self.maps, "v2.map.json")), self.v2_text.encode())

    def test_a_patch_key_only_the_replaced_file_has_is_accepted(self):
        # "version" exists only in the replaced map, so the patch must read the copy, not data/.
        v = self.variant("m", {"files": {"map.json": "v2.map.json"},
                               "patch": {"map.json": {"version": 2}}})
        balance.materialize(v, os.path.join(self.tmp, "out"))

    def test_without_files_materialize_is_unchanged(self):
        v = self.variant("plain", {"patch": {"other.json": {"k": 2}}})
        self.assertEqual(v["files"], {})
        dest = os.path.join(self.tmp, "out")
        balance.materialize(v, dest)
        for f in ("map.json", "waves.json"):
            self.assertEqual(self.read(os.path.join(dest, f)),
                             self.read(os.path.join(self.data, f)))
        self.assertEqual(json.loads(self.read(os.path.join(dest, "other.json"))), {"k": 2})
        self.assertEqual(sorted(os.listdir(dest)), ["map.json", "other.json", "waves.json"])

    def test_bad_files_raise_naming_the_variant(self):
        self.write(self.maps, "bad.json", "{not json")
        self.write(self.tmp, "outside.json", {"x": 1})
        os.symlink(os.path.join(self.tmp, "outside.json"), os.path.join(self.maps, "link.json"))
        cases = {
            "not_object": (["map.json"], "'files' must map"),
            "value_not_str": ({"map.json": 3}, "'files' must map"),
            "unknown_data_file": ({"nope.json": "v2.map.json"}, "no data file data/nope.json"),
            "data_subpath": ({"sub/map.json": "v2.map.json"}, "no data file"),
            "dotdot": ({"map.json": "../outside.json"}, "inside tools/balance/maps/"),
            "absolute": ({"map.json": os.path.join(self.maps, "v2.map.json")},
                         "inside tools/balance/maps/"),
            "symlink_out": ({"map.json": "link.json"}, "inside tools/balance/maps/"),
            "missing": ({"map.json": "ghost.json"}, "no map file ghost.json"),
            "not_json": ({"map.json": "bad.json"}, "not valid JSON"),
        }
        for name, (files, msg) in cases.items():
            self.write(self.variants, "f_" + name + ".json", {"files": files})
            with self.subTest(name), self.assertRaises(PatchError) as cm:
                balance.load_variant("f_" + name)
            self.assertIn("f_" + name, str(cm.exception))
            self.assertIn(msg, str(cm.exception))

    def main(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(balance, "bot_strategies", return_value=["s1"]), \
                mock.patch.object(balance, "godot_bin", return_value="/fake/godot"), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = balance.main(list(args))
        return rc, err.getvalue()

    def test_bad_files_exit_2(self):
        self.write(self.variants, "bad.json", {"files": {"map.json": "ghost.json"}})
        work = os.path.join(self.tmp, "work")
        rc, err = self.main("bad", "--check", "--work=" + work)
        self.assertEqual(rc, 2)
        self.assertIn("bad", err)
        self.assertIn("ghost.json", err)

    def test_no_stale_files_between_variants_and_runs(self):
        work = os.path.join(self.tmp, "work")
        self.write(self.variants, "m.json", {"files": {"map.json": "v2.map.json"}})
        self.write(self.variants, "plain.json", {})
        rc, err = self.main("m", "plain", "--check", "--work=" + work)
        self.assertEqual(rc, 0, err)
        data_map = self.read(os.path.join(self.data, "map.json"))
        self.assertEqual(self.read(os.path.join(work, "data_m", "map.json")), self.v2_text.encode())
        self.assertEqual(self.read(os.path.join(work, "data_plain", "map.json")), data_map)
        # Second run in the same work dir: m drops its "files"; its data copy is data/'s again.
        self.write(self.variants, "m.json", {})
        rc, err = self.main("m", "--check", "--work=" + work)
        self.assertEqual(rc, 0, err)
        self.assertEqual(self.read(os.path.join(work, "data_m", "map.json")), data_map)


class LibraryFilesTest(TempDirs):
    """LT-227 (LT-210 §2.2): a "files" value starting with maps/ names the saved-map library
    (LIBRARY), anything else stays under MAPS (tools/balance/maps/)."""

    def setUp(self):
        super().setUp()
        self.maps = os.path.join(self.tmp, "bal_maps")
        self.lib = os.path.join(self.tmp, "library")
        os.makedirs(self.maps)
        os.makedirs(os.path.join(self.lib, "m1"))
        os.makedirs(os.path.join(self.tmp, "outside"))
        for name, val in (("MAPS", self.maps), ("LIBRARY", self.lib)):
            p = mock.patch.object(balance, name, val)
            p.start()
            self.addCleanup(p.stop)
        self.write(self.data, "map.json", '{"width": 1}\n')
        self.lib_text = '{ "width": 7,\n "rows": ["S"] }\n'
        self.write(os.path.join(self.lib, "m1"), "map.json", self.lib_text)
        self.write(self.maps, "old.map.json", '{"old": true}')
        self.write(os.path.join(self.tmp, "outside"), "x.json", "{}")

    def variant(self, name, body):
        self.write(self.variants, name + ".json", body)
        return balance.load_variant(name)

    def test_maps_prefix_materializes_from_the_library_byte_for_byte(self):
        v = self.variant("lib", {"files": {"map.json": "maps/m1/map.json"}})
        dest = os.path.join(self.tmp, "out")
        balance.materialize(v, dest)
        self.assertEqual(self.read(os.path.join(dest, "map.json")), self.lib_text.encode())

    def test_old_balance_maps_paths_still_work(self):
        v = self.variant("old", {"files": {"map.json": "old.map.json"}})
        dest = os.path.join(self.tmp, "out")
        balance.materialize(v, dest)
        self.assertEqual(json.loads(self.read(os.path.join(dest, "map.json"))), {"old": True})

    def test_library_paths_that_escape_or_miss_are_rejected(self):
        os.symlink(os.path.join(self.tmp, "outside", "x.json"),
                   os.path.join(self.lib, "m1", "link.json"))
        bad = {"dotdot": "maps/../outside/x.json", "dotdot2": "maps/m1/../../outside/x.json",
               "symlink": "maps/m1/link.json", "missing": "maps/m1/ghost.json",
               "bare": "maps/"}
        for name, f in bad.items():
            self.write(self.variants, "f_" + name + ".json", {"files": {"map.json": f}})
            with self.assertRaises(PatchError, msg=name) as cm:
                balance.load_variant("f_" + name)
            self.assertIn("f_" + name, str(cm.exception))


class FrontTableTest(unittest.TestCase):
    """LT-196 §1: two-front metrics (pooled shares, rift sums, wave reached) and their table."""

    def results(self, cells):
        return {(v, s): {"runs": r, "times": {}} for v, row in cells.items() for s, r in row.items()}

    def test_front_ratio_pools_sums_not_per_run_ratios(self):
        runs_ = [{"centre_kills": 3, "tower_kills": 3}, {"centre_kills": 0, "tower_kills": 297}]
        # pooled 3/300 = 1%, a mean of per-run ratios would be 50%
        self.assertEqual(balance.front_ratio(runs_, "centre_kills", "tower_kills"), "1%")
        runs_ = [{"rift_lit": 1, "rift_sites": 3}, {"rift_lit": 2, "rift_sites": 3}]
        self.assertEqual(balance.front_ratio(runs_, "rift_lit", "rift_sites"), "50%")

    def test_front_ratio_skips_runs_without_the_keys(self):
        runs_ = [{"centre_kills": 1, "tower_kills": 4}, {"outcome": "lost"},
                 {"tower_kills": 100}]
        self.assertEqual(balance.front_ratio(runs_, "centre_kills", "tower_kills"), "25%")

    def test_front_ratio_dash_on_zero_or_no_data(self):
        self.assertEqual(balance.front_ratio([], "rift_lit", "rift_sites"), "-")
        self.assertEqual(balance.front_ratio([{"outcome": "won"}], "rift_lit", "rift_sites"), "-")
        zero = [{"rift_lit": 0, "rift_sites": 0}] * 3
        self.assertEqual(balance.front_ratio(zero, "rift_lit", "rift_sites"), "-")

    def test_front_sums(self):
        runs_ = [{"rift_spawned": 2, "rift_base": 3}, {"rift_spawned": 5, "rift_base": 6},
                 {"outcome": "lost"}]
        self.assertEqual(balance._front_sums(runs_, "rift_spawned", "rift_base"), "7/9")
        self.assertEqual(balance._front_sums([{"rift_spawned": 0, "rift_base": 0}],
                                             "rift_spawned", "rift_base"), "-")
        self.assertEqual(balance._front_sums([], "rift_spawned", "rift_base"), "-")

    def test_wave_reached_won_is_last_wave_lost_is_the_next(self):
        won = {"outcome": "won", "waves_survived": 10}
        lost = {"outcome": "lost", "waves_survived": 3}
        out = {"outcome": "timeout", "waves_survived": 5}
        self.assertEqual(balance.wave_reached_cell([won]), "10.0/10.0")
        self.assertEqual(balance.wave_reached_cell([lost]), "4.0/4.0")
        # ends 10, 4, 6: mean 6.7, median 6
        self.assertEqual(balance.wave_reached_cell([won, lost, out]), "6.7/6.0")
        # ends 4, 6: even count, median = the mean of the middle two
        self.assertEqual(balance.wave_reached_cell([lost, out]), "5.0/5.0")

    def test_wave_reached_dash_without_waves_survived(self):
        self.assertEqual(balance.wave_reached_cell([]), "-")
        self.assertEqual(balance.wave_reached_cell([{"outcome": "won"}]), "-")
        self.assertEqual(balance.wave_reached_cell(
            [{"outcome": "won"}, {"outcome": "lost", "waves_survived": 1}]), "2.0/2.0")

    def test_front_table_empty_without_tower_kills(self):
        variants = [{"name": "v", "description": "", "flags": []}]
        res = self.results({"v": {"a": [{"outcome": "lost", "waves_survived": 2,
                                          "lighthouse_hp": 0}]}})
        self.assertEqual(balance.front_table(variants, ["a"], res), [])

    def test_front_table_rows_only_for_two_front_variants_and_all_pools(self):
        def run(ck, tk, lit, sites, sp, base, outcome="lost", ws=2):
            return {"outcome": outcome, "waves_survived": ws, "centre_kills": ck,
                    "tower_kills": tk, "rift_lit": lit, "rift_sites": sites,
                    "rift_spawned": sp, "rift_base": base}
        variants = [{"name": n, "description": "", "flags": []} for n in ("one", "two")]
        res = self.results({
            "one": {"a": [{"outcome": "lost", "waves_survived": 1}], "b": []},
            "two": {"a": [run(1, 4, 1, 3, 2, 3)],
                    "b": [run(0, 0, 0, 0, 0, 0, "won", 10), run(3, 4, 2, 3, 4, 6)]},
        })
        lines = balance.front_table(variants, ["a", "b"], res)
        self.assertIn("| variant | metric | a | b | all |", lines)
        rows = [l for l in lines if l.startswith("| one") or l.startswith("| two")]
        self.assertEqual(rows, [
            "| two | centre kills | 25% | 75% | 50% |",
            "| two | lit rifts | 33% | 67% | 50% |",
            "| two | rift spawned/base | 2/3 | 4/6 | 6/9 |",
            "| two | wave reached | 3.0/3.0 | 6.5/6.5 | 5.3/3.0 |",
        ])

    def test_report_places_front_table_after_hp_table(self):
        variants = [{"name": "v", "description": "", "flags": []}]
        base = {"outcome": "lost", "waves_survived": 1, "lighthouse_hp": 0,
                "seconds": {"madness": 1.0}}
        front = dict(base, centre_kills=0, tower_kills=2, rift_lit=1, rift_sites=3,
                     rift_spawned=3, rift_base=3)
        md = balance.report(variants, ["a"], self.results({"v": {"a": [front]}}), 1, 0.5, META)
        old = balance.report(variants, ["a"], self.results({"v": {"a": [base]}}), 1, 0.5, META)
        self.assertIn("Two fronts (LT-196)", md)
        self.assertNotIn("Two fronts", old)
        hp = md.index("Lighthouse HP left")
        fr = md.index("Two fronts (LT-196)")
        self.assertLess(hp, fr)
        # nothing between the HP table and the front table; the next table comes after it
        between = md[hp:fr].split("\n")
        self.assertFalse([l for l in between if l and not l.startswith("|")
                          and not l.startswith("Lighthouse HP left")])
        self.assertLess(fr, md.index("Seconds in madness per run"))
        self.assertLess(md.index("Seconds in madness per run"), md.index("Variants:"))
        # the front table only adds lines: without it the report is the old one
        self.assertEqual(md.split("\nTwo fronts (LT-196)")[0].rstrip("\n"),
                         old.split("\nSeconds in madness per run")[0].rstrip("\n"))


class ShippedTwoFrontVariantTest(unittest.TestCase):
    """LT-196 §2.2: the shipped two-front variants and their files (real repo)."""

    def load(self, name):
        with open(os.path.join(balance.MAPS, name)) as f:
            return json.load(f)

    def test_variants_load_and_materialize(self):
        for name, waves in (("lt196_two_front", "two_front_s1.waves.json"),
                            ("lt196_two_front_allsea", "two_front_s1_allsea.waves.json")):
            v = balance.load_variant(name)
            self.assertEqual(v["files"], {"map.json": "two_front_s1.map.json",
                                          "waves.json": waves})
            with tempfile.TemporaryDirectory() as tmp:
                dest = os.path.join(tmp, "data")
                balance.materialize(v, dest)
                for f in ("map.json", "waves.json"):
                    with open(os.path.join(dest, f), "rb") as a, \
                            open(os.path.join(balance.MAPS, v["files"][f]), "rb") as b:
                        self.assertEqual(a.read(), b.read(), (name, f))

    def test_side_land_patch_sets_only_the_land_waves(self):
        v = balance.load_variant("lt196_two_front")
        v["patch"] = {"waves.json": {"waves": {"side=land": {"rift": {"near": 24}}}}}
        with tempfile.TemporaryDirectory() as tmp:
            dest = os.path.join(tmp, "data")
            balance.materialize(v, dest)
            with open(os.path.join(dest, "waves.json")) as f:
                got = json.load(f)["waves"]
        shipped = self.load("two_front_s1.waves.json")["waves"]
        land = [i for i, w in enumerate(shipped) if w["side"] == "land"]
        self.assertTrue(land)
        self.assertLess(len(land), len(shipped))
        for i, (g, w) in enumerate(zip(got, shipped)):
            if i in land:
                self.assertEqual(g["rift"]["near"], 24)
                g["rift"]["near"] = w["rift"]["near"]
            self.assertEqual(g, w, i)


class ShippedMapVariantTest(unittest.TestCase):
    """LT-182 §3 / Q5: the shipped lt182_v2_small variant and its two map files (real repo)."""

    def test_variant_loads_and_materializes(self):
        v = balance.load_variant("lt182_v2_small")
        self.assertEqual(v["files"], {"map.json": "small_s1.map.json",
                                      "waves.json": "small_s1.waves.json"})
        self.assertEqual(v["bot"], {"tunables": {"barricade_max": 3}})
        with tempfile.TemporaryDirectory() as tmp:
            dest = os.path.join(tmp, "data")
            balance.materialize(v, dest)
            for f in ("map.json", "waves.json"):
                with open(os.path.join(dest, f), "rb") as a, \
                        open(os.path.join(balance.MAPS, v["files"][f]), "rb") as b:
                    self.assertEqual(a.read(), b.read())
            bot = os.path.join(tmp, "bot.json")
            balance.materialize_bot(v, bot)
            with open(bot) as f:
                self.assertEqual(json.load(f)["tunables"]["barricade_max"], 3)

    def test_waves_are_data_waves_with_routes_cycling_the_entries(self):
        with open(os.path.join(balance.MAPS, "small_s1.map.json")) as f:
            m = json.load(f)
        entries = sum(row.count("S") for row in m["rows"])
        self.assertEqual(m["version"], 2)
        self.assertNotIn("two_front", m)
        self.assertEqual(entries, 3)
        with open(os.path.join(balance.MAPS, "small_s1.waves.json")) as f:
            got = json.load(f)
        # LT-236: the lab files are exports of the LT-198 waves, not of today's data/waves.json
        with open(os.path.join(balance.REPO, "tests", "fixtures", "lab_waves_lt198.json")) as f:
            want = json.load(f)
        for w in want["waves"]:
            w.pop("side", None)
            w.pop("rift", None)
        for w in got["waves"]:
            for gi, g in enumerate(w["groups"]):
                self.assertEqual(g.pop("route"), "entry_%d" % (gi % entries + 1))
        self.assertEqual(got, want)

    def test_shipped_strategies_file_keeps_the_policy_off(self):
        with open(balance.STRATEGIES_FILE) as f:
            t = json.load(f)["tunables"]
        self.assertEqual((t["barricade_max"], t["barricade_min_cover"]), (0, 2))


if __name__ == "__main__":
    unittest.main()
