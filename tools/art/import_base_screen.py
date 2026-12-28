"""Import the painted lighthouse screen kit into the game (LT-226, design note docs/design/LT-226-cutaway-art.md §3).

Run from the repository root:

    uv run --no-project --with pillow==13.0.0 python tools/art/import_base_screen.py [--check]

Pillow is pinned to 13.0.0: the PNG bytes depend on its resampler and its zlib, and --check
compares bytes.

What it does:
1. copies docs/art/lighthouse-screen/ to a temp dir and runs export.py there (export/ is never
   written into docs/);
2. scales each picture of today's screen (§3.1) to round(size x density x drawn / size), never
   up, where drawn is the largest size it is drawn at on the 1280x720 kit frame and density is 2
   picture px per screen px (the sky 1.25), LANCZOS on premultiplied alpha, PNG with optimize;
3. renames the kit's room ids to game ids and writes assets/base/screen.json (export/screen.json
   plus room_items.json, picture sizes in kit art px, one extra slot outside the kit's 17: `yard`,
   owner decision LT-226 Q4);
4. writes a `.import` sidecar (lossless, mipmaps, fix alpha border, never VRAM-compressed on a 3D
   use) for a picture that has none;
   Godot adds the uid on `--headless --import`, and those rewritten files are committed;
5. --check: steps 1-3 into a temp dir, exit 1 when a byte differs from assets/base/, a file is
   missing or extra, or a committed `.import` is not exactly the expected texture import: its
   importer/type and its [params] lines (IMPORT_PARAMS, each once, nothing else) are compared;
   what Godot writes itself (uid, imported paths and hashes, [deps]) is ignored.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KIT = os.path.join(ROOT, "docs", "art", "lighthouse-screen")
OUT = os.path.join(ROOT, "assets", "base")
VERSION = 1
DENSITY = 2.0  # pictures px per screen px of the 1280x720 kit frame (§3.3)
DENSITY_OF = {"sky": 1.25}
SCENERY = ["sky", "sea", "cliff", "grotto", "house_big", "house_lean", "hut", "hut_ripples",
           "rift_crack", "tower", "tower_cut"]
MARKS = ["plus", "lock", "boards"]
# Not imported now; each comes with its task (§3.1).
LATER = {"smugglers": "LT-292", "rift": "LT-292", "rift_ledge": "LT-292", "yith": "LT-292",
         "nodens_envoy": "LT-292", "underground_a": "LT-290", "underground_b": "LT-290",
         "underground_ladder": "LT-290"}
# LT-226 Q4 (owner, 2026-12-28, "На скале у хижины"): the second sea room stands in the open on
# the cliff between the lean-to and the hut. Not one of the kit's 17 slots; it goes when one sea
# room at a time becomes the rule (LT-290 / LT-292).
YARD = {"id": "yard", "kind": "yard", "order": 1, "cx": 692, "align": "c", "floor": 584,
        "w": 70, "h": 55, "wide": 0, "label": [692, 590], "lock": None, "boards": None,
        "outside_kit": True}
IMPORT_STUB = ('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n'
               'compress/mode=0\nmipmaps/generate=true\nprocess/fix_alpha_border=true\n'
               'detect_3d/compress_to=0\n')
# The whole [params] section Godot 4.7 writes from IMPORT_STUB (the stub's 4 lines plus its
# defaults). --check wants exactly these lines, each once: an extra or repeated line (Godot's
# ConfigFile keeps the last value of a key) could change the texture.
IMPORT_PARAMS = [
    "compress/mode=0", "compress/high_quality=false", "compress/lossy_quality=0.7",
    "compress/uastc_level=0", "compress/rdo_quality_loss=0.0", "compress/hdr_compression=1",
    "compress/normal_map=0", "compress/channel_pack=0", "mipmaps/generate=true",
    "mipmaps/limit=-1", "roughness/mode=0", 'roughness/src_normal=""',
    "process/channel_remap/red=0", "process/channel_remap/green=1",
    "process/channel_remap/blue=2", "process/channel_remap/alpha=3",
    "process/fix_alpha_border=true", "process/premult_alpha=false",
    "process/normal_map_invert_y=false", "process/hdr_as_srgb=false",
    "process/hdr_clamp_exposure=false", "process/size_limit=0", "detect_3d/compress_to=0"]
IMPORT_REMAP = ['importer="texture"', 'type="CompressedTexture2D"']


def import_problems(text):
    """Why a committed .import is not the expected texture import ([] when it is)."""
    section = None
    params = []
    remap = []
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("[") and s.endswith("]"):
            section = s
        elif section == "[params]" and s:
            params.append(s)
        elif section == "[remap]" and s.split("=", 1)[0] in ("importer", "type"):
            remap.append(s)
    bad = ["lacks " + p for p in IMPORT_PARAMS if p not in params]
    bad += ["unexpected " + p for p in params if p not in IMPORT_PARAMS]
    bad += ["twice " + p for p in sorted(set(params)) if params.count(p) > 1]
    if sorted(remap) != sorted(IMPORT_REMAP):
        bad.append("importer/type is %s" % remap)
    return bad


def run_export(tmp):
    kit = os.path.join(tmp, "kit")
    shutil.copytree(KIT, kit, ignore=shutil.ignore_patterns("export"))
    subprocess.run([sys.executable, "export.py"], cwd=kit, check=True, stdout=subprocess.DEVNULL)
    return os.path.join(kit, "export")


def plus_rect(x, y, size):
    return [round(x - 13, 2), round(y - 13, 2), round(size[0] / 3.5, 2), round(size[1] / 3.5, 2)]


def build(exp):
    """-> (screen.json dict, {game picture name: (export file, kit size, scale)})."""
    sj = json.load(open(os.path.join(exp, "screen.json")))
    items = json.load(open(os.path.join(exp, "room_items.json")))
    man = json.load(open(os.path.join(exp, "manifest.json")))
    size = {n: man[n]["size"] for n in man}
    pics = {}  # game name -> [kit name, largest drawn scale in screen px per art px]

    def need(game, kit, scale):
        if game in pics:
            pics[game][1] = max(pics[game][1], scale)
        else:
            pics[game] = [kit, scale]

    scenery = []
    for q in sj["scenery"]:
        if q["name"] in LATER:
            continue
        assert q["name"] in SCENERY, q["name"]
        x, y, w, h = q["rect"]
        W, H = size[q["name"]]
        need(q["name"], q["name"], max(w / W, h / H))
        scenery.append(q)

    slots = [dict(s) for s in sj["slots"]]
    for s in slots:
        s.pop("only", None)  # kind "water" says it
    yard = dict(YARD)
    yard["plus"] = plus_rect(YARD["cx"], YARD["floor"] - 28, size["plus"])
    slots.append(yard)
    for s in slots:
        for m in MARKS:
            r = s.get(m)
            if r:
                W, H = size[m]
                need(m, m, max(r[2] / W, r[3] / H))
    hmax = max(s["h"] for s in slots)

    fu = sj["furniture"]
    rooms = {}
    for g, r in sj["rooms"].items():
        k = r["kit"]
        e = {"whole": "rooms/%s/whole" % g, "whole_h": r["whole_h"], "tint": r["tint"]}
        rule = r["whole_h"]
        whole_h = hmax if rule["rule"] == "slot" else min(hmax, rule["h"]) \
            if rule["rule"] == "cap" else rule["h"]
        need(e["whole"], k, whole_h / size[k][1])
        if k in items:
            it = items[k]
            ih = r.get("items_h", fu["item_h"])
            e["items_h"] = ih
            e["items_size"] = it["size"]
            e["main"] = it["main"]
            e["items"] = []
            s = min(ih, hmax) / it["size"][1]
            for i in it["items"]:
                name = "rooms/%s/%s" % (g, i["name"])
                b = i["box"]
                W, H = size[k + "__" + i["name"]]
                need(name, k + "__" + i["name"], max((b[2] - b[0]) * s / W, (b[3] - b[1]) * s / H))
                e["items"].append({"name": i["name"], "picture": name, "box": b})
        if "person" in r:
            p = dict(r["person"])
            kp = p.pop("picture")
            p = {"picture": "rooms/%s/person" % g, **p}
            W, H = size[kp]
            if p["place"] == "beside":
                ps = fu["person_scale"]
                drawn = p["h"] * max(1.0, min(whole_h, ps["cap"]) / ps["per"])
            elif p["place"] == "beside_scaled":
                drawn = max(H * min(e.get("items_h", hmax), hmax) / items[k]["size"][1]
                            if k in items else 0, H * whole_h / size[k][1])
            else:
                drawn = H * hmax / p["stack"]
            need(p["picture"], kp, drawn / H)
            e["person"] = p
        if "glow" in r:
            e["glow"] = r["glow"]
        rooms[g] = e

    tower_rect = [q["rect"] for q in scenery if q["name"] == "tower"][0]
    tower = {"closed": "tower", "cut": "tower_cut", "rect": tower_rect, **sj["tower"]}
    furniture = {k: fu[k] for k in ("item_h", "max_gap", "wide_fill", "person_drop")}
    furniture["person_scale"] = fu["person_scale"]
    furniture["glow_shape"] = fu["glow_shape"]
    out_pics = {}
    for g in sorted(pics):
        kit, scale = pics[g]
        out_pics[g] = (os.path.join(exp, kit + ".png"), size[kit], scale)
    screen = {
        "version": VERSION,
        "note": "Made by tools/art/import_base_screen.py from docs/art/lighthouse-screen (do not "
                "edit). Places in screen px of the 1280x720 kit frame; picture sizes and item "
                "boxes in kit art px (3.5 per screen px); a texture is drawn into its rect "
                "whatever its own pixel size.",
        "screen": [1280, 720],
        "density": DENSITY,
        "pictures": {g: list(out_pics[g][1]) for g in sorted(out_pics)},
        "scenery": scenery,
        "tower": tower,
        "marks": {m: m for m in MARKS},
        "slots": slots,
        "rooms": rooms,
        "furniture": furniture,
    }
    return screen, out_pics


def write(dest, screen, pics):
    """Write the pictures and screen.json under dest; -> the written paths, relative to dest."""
    written = []
    for g, (src, (W, H), scale) in pics.items():
        f = min(1.0, DENSITY_OF.get(g, DENSITY) * scale)
        w, h = max(1, round(W * f)), max(1, round(H * f))
        im = Image.open(src).convert("RGBA")
        assert im.size == (W, H), (g, im.size, W, H)
        if (w, h) != im.size:
            im = im.convert("RGBa").resize((w, h), Image.LANCZOS).convert("RGBA")
        rel = g + ".png"
        os.makedirs(os.path.dirname(os.path.join(dest, rel)) or dest, exist_ok=True)
        im.save(os.path.join(dest, rel), "PNG", optimize=True)
        written.append(rel)
    with open(os.path.join(dest, "screen.json"), "w") as f:
        json.dump(screen, f, indent=1)
        f.write("\n")
    written.append("screen.json")
    return sorted(written)


def files_under(d):
    out = []
    for base, _, names in os.walk(d):
        for n in names:
            out.append(os.path.relpath(os.path.join(base, n), d))
    return sorted(out)


def check(tmp, screen, pics):
    new = os.path.join(tmp, "new")
    os.makedirs(new)
    made = write(new, screen, pics)
    have = [f for f in files_under(OUT) if not f.endswith(".import")] if os.path.isdir(OUT) else []
    bad = ["missing: " + f for f in made if f not in have]
    bad += ["extra: " + f for f in have if f not in made]
    for f in made:
        if f in have and open(os.path.join(new, f), "rb").read() != \
                open(os.path.join(OUT, f), "rb").read():
            bad.append("differs: " + f)
        if f.endswith(".png"):
            imp = os.path.join(OUT, f + ".import")
            if not os.path.exists(imp):
                bad.append("no .import: " + f)
                continue
            bad += ["%s.import: %s" % (f, p) for p in import_problems(open(imp).read())]
    stray = [f for f in files_under(OUT) if f.endswith(".import") and f[:-7] not in made] \
        if os.path.isdir(OUT) else []
    bad += ["stray: " + f for f in stray]
    for b in bad:
        print(b)
    print("check: %d files, %s" % (len(made), "OK" if not bad else "%d problems" % len(bad)))
    return 0 if not bad else 1


def main():
    tmp = tempfile.mkdtemp(prefix="import_base_screen_")
    try:
        screen, pics = build(run_export(tmp))
        if "--check" in sys.argv:
            return check(tmp, screen, pics)
        made = write(OUT, screen, pics)
        for f in files_under(OUT):  # drop what the kit no longer makes
            if f not in made and not (f.endswith(".import") and f[:-7] in made):
                os.remove(os.path.join(OUT, f))
        for f in made:
            imp = os.path.join(OUT, f + ".import")
            if f.endswith(".png") and not os.path.exists(imp):
                with open(imp, "w") as fh:
                    fh.write(IMPORT_STUB)
        print("wrote %d files to assets/base" % len(made))
        return 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
