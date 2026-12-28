"""LT-290 design mock: the base screen at 1280x720 under scheme B (the beam opens buildings).

Day 6, beam L1: Keeper's quarters (built in, tower floor 1), Sigil room on tower floor 2,
Shooting range and Library in the big house, Boathouse in the water hut. The player pressed
"+" on the big house's upper left room: the right panel lists what can go there.
Lean-to (beam L2) and cellars (beam L3) are boarded with a padlock. Run from the repo root:
python3 docs/design/LT-290/mock.py  (needs Pillow). Writes docs/design/LT-290/scheme-b-day6.png.
A sketch, not the game's renderer: tower seams and furniture rules are simplified.
"""
import json
import os

from PIL import Image, ImageDraw, ImageFont

BASE = "assets/base"
LAYERS = "docs/art/lighthouse-screen/layers"
OUT = "docs/design/LT-290/scheme-b-day6.png"
ART = 3.5  # kit art px per screen px

scr = json.load(open(os.path.join(BASE, "screen.json")))
slots = {s["id"]: s for s in scr["slots"]}
img = Image.new("RGBA", (1280, 720), (20, 24, 30, 255))
d = ImageDraw.Draw(img)


def font(size, bold=False):
    return ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", size, index=1 if bold else 0)


def pic(path):
    return Image.open(path).convert("RGBA")


def put(im, x, y, w, h):
    im = im.resize((max(1, round(w)), max(1, round(h))), Image.LANCZOS)
    img.alpha_composite(im, (round(x), round(y)))


def scenery(name):
    for s in scr["scenery"]:
        if s["name"] == name:
            x, y, w, h = s["rect"]
            put(pic(os.path.join(BASE, name + ".png")), x, y, w, h)


for n in ["sky", "sea", "cliff", "grotto"]:
    scenery(n)
# cellar shells (kit: export.py places them at x 350 / 190 / 30, top 599)
for n, x in (("underground_ladder", 350), ("underground_a", 190), ("underground_b", 30)):
    im = pic(os.path.join(LAYERS, n + ".png"))
    put(im, x, 599, im.width / ART, im.height / ART)
for n in ["house_big", "house_lean", "hut", "hut_ripples", "rift_crack"]:
    scenery(n)
# tower: closed above the 4th open floor, cut below (simplified seam)
tx, ty, tw, th = scr["tower"]["rect"]
closed = pic(os.path.join(BASE, "tower.png")).resize((round(tw), round(th)), Image.LANCZOS)
cut = pic(os.path.join(BASE, "tower_cut.png")).resize((round(tw), round(th)), Image.LANCZOS)
seam = round(scr["tower"]["floor1_y"] - 4 * scr["tower"]["step"] - 20 - ty)
img.alpha_composite(closed, (round(tx), round(ty)))
img.alpha_composite(cut.crop((0, seam, cut.width, cut.height)), (round(tx), round(ty) + seam))


def room(rid, sid):
    s = slots[sid]
    r = scr["rooms"][rid]
    im = pic(os.path.join(BASE, r["whole"] + ".png"))
    rule = r["whole_h"]
    h = s["h"] if rule["rule"] == "slot" else min(s["h"], rule["h"])
    w = im.width * h / im.height
    if w > s["w"]:
        w, h = s["w"], im.height * s["w"] / im.width
    cx = s["cx"]
    put(im, cx - w / 2, s["floor"] - h, w, h)
    if "person" in r:
        p = r["person"]
        pim = pic(os.path.join(BASE, p["picture"] + ".png"))
        ph = p.get("h", 47)
        pw = pim.width * ph / pim.height
        put(pim, cx + w / 2 - 6, s["floor"] - ph, pw, ph)


def caption(sid, text, color=(235, 237, 230)):
    s = slots[sid]
    f = font(12)
    x, y = s["label"]
    tw_ = d.textlength(text, font=f)
    d.rectangle((x - tw_ / 2 - 4, y - 1, x + tw_ / 2 + 4, y + 14), fill=(12, 20, 22, 235))
    d.text((x - tw_ / 2, y), text, font=f, fill=color)


def mark(sid, name):
    s = slots[sid]
    x, y, w, h = s[name]
    put(pic(os.path.join(BASE, name + ".png")), x, y, w, h)


def boards(sid):
    s = slots[sid]
    x, y, w, h = s["boards"]
    put(pic(os.path.join(BASE, "boards.png")), x, y, w, h)


def locked_tower(sid, text):
    s = slots[sid]
    mark(sid, "lock")
    caption(sid, text, (170, 170, 180))


room("keepers_quarters", "tower_1")
room("sigil_room", "tower_2")
room("shooting_range", "big_1")
room("library", "big_2")
room("boathouse", "hut")
for sid in ["tower_3", "tower_4", "big_3", "big_4"]:
    mark(sid, "plus")
for sid, t in (("tower_5", "locked: beam L2"), ("tower_6", "locked: beam L3")):
    locked_tower(sid, t)
for sid in ["lean_1", "lean_2", "lean_attic"]:
    boards(sid)
mark("lean_2", "lock")
caption("lean_2", "Lean-to: beam L2", (200, 200, 205))
for sid in ["under_1", "under_2", "under_3"]:
    boards(sid)
mark("under_2", "lock")
caption("under_2", "Cellars: beam L3", (200, 200, 205))
for sid, t in (("tower_1", "Keeper's quarters"), ("tower_2", "Sigil room"),
               ("big_1", "Shooting range"), ("big_2", "Library"), ("hut", "Boathouse")):
    caption(sid, t)
# selected slot: amber outline round big_3
s = slots["big_3"]
bx, by, bw, bh = s["boards"]
d.rectangle((bx, by, bx + bw, by + bh), outline=(255, 199, 77), width=2)

# header plate and HUD
d.rectangle((0, 0, 1280, 44), fill=(16, 18, 22, 255))
d.text((12, 13), "Day 6    Gold 214    Oil 4/16    Sanity 78", font=font(15), fill=(230, 230, 225))
d.text((1000, 13), "[ Light the lamp ]", font=font(15), fill=(230, 220, 180))
d.rectangle((0, 46, 340, 80), fill=(20, 20, 26, 240))
d.text((10, 55), "< Back to map    BASE    Rooms 5 of 9 places", font=font(13), fill=(230, 225, 200))

# info plate in the sky, right of the tower (moved off the cellar row)
d.rectangle((690, 336, 925, 446), fill=(20, 20, 26, 240), outline=(90, 90, 100))
d.text((700, 344), "Big house, upper left", font=font(13, True), fill=(230, 210, 150))
d.text((700, 364), "Empty place. Pick a room on", font=font(12), fill=(225, 225, 220))
d.text((700, 380), "the right, or Esc to cancel.", font=font(12), fill=(225, 225, 220))
d.text((700, 404), "Places open now: 9 of 17", font=font(12), fill=(170, 170, 180))
d.text((700, 420), "Beam L2: lean-to + floor 5 (+4)", font=font(12), fill=(170, 170, 180))

# right panel
d.rectangle((930, 44, 1280, 720), fill=(24, 26, 32, 255))
d.line((930, 44, 930, 720), fill=(80, 80, 90), width=2)
d.text((942, 52), "BUILD in Big house, upper left", font=font(14, True), fill=(217, 204, 153))
d.text((1196, 52), "[Show all]", font=font(12), fill=(200, 200, 200))
rows = [("Lamp shed  $20", "opens Searchlight", True),
        ("Powder store  $40", "opens Dynamite crew", True),
        ("Watch gallery  $40", "opens Marksman (Rifleman L3)", True),
        ("Shrine  $40", "night luck x1.8", True),
        ("Ritual chamber  $50", "opens Summoning Circle; sanity cap -10", True),
        ("Tillinghast's laboratory  $50", "Needs: Lamp shed", False),
        ("Observatory  $60", "opens Silver Key Gate", True)]
y = 80
for head, line, ok in rows:
    d.rectangle((940, y, 1270, y + 38), fill=(44, 48, 58) if ok else (34, 36, 42))
    d.text((948, y + 3), head, font=font(13), fill=(235, 235, 230) if ok else (140, 140, 150))
    d.text((960, y + 20), line, font=font(11), fill=(190, 200, 190) if ok else (150, 130, 130))
    y += 42
d.text((942, y + 8), "PEOPLE", font=font(14, True), fill=(217, 204, 153))
d.text((948, y + 30), "Riflemen  3 free, 4 on duty   [Hire]", font=font(12), fill=(225, 225, 220))
d.text((948, y + 50), "Harpooners  1 free, 0 on duty  [Hire]", font=font(12), fill=(225, 225, 220))

img.convert("RGB").save(OUT)
print("wrote", OUT)
