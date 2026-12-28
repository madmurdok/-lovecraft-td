class_name RelicBuyers
extends RefCounted
## LT-292 (docs/design/LT-292-relic-buyers.md §4.1, §4.2): the three relic buyers of the base
## screen, in row order. One rule for all three (the same price, command and availability: one
## press sells the whole stash with `sell_relics("")`); they differ only in picture, place,
## motion and wording. Not in data/ (no rule uses them until LT-277) and not in screen.json (the
## row must work with a broken art file). The pictures are the scenery entries whose `when` is
## "buyer <id>" (and "no buyer <id>" while it is not there), drawn by CutawayView.
##
## Each entry: id, name (full), short (the button, a third of the column), line (the button's
## tooltip after the name), enter (the arrival motion: {"from": Vector2(dx, dy)} slides in from
## that offset in kit screen px and fades in, an optional "arc" lifts the path by that many px
## at mid-way; {"grow": true} grows from GROW_FROM to 1 about the pictures' centre).

const GROW_FROM := 0.2

const ROSTER: Array[Dictionary] = [
	{"id": "smugglers", "name": "Smugglers", "short": "Smugglers",
		"line": "A boat slips into the grotto. They pay in coin and ask nothing.",
		"enter": {"from": Vector2(150, 0)}},
	{"id": "yith", "name": "The Yith", "short": "The Yith",
		"line": "A rift opens over the sea. The Great Race buys what it means to study.",
		"enter": {"grow": true}},
	{"id": "nodens", "name": "Nodens' messenger", "short": "Messenger",
		"line": "A winged envoy of the Lord of the Great Abyss takes what threatens the deep.",
		"enter": {"from": Vector2(-150, 0), "arc": 30.0}},
]


## The buyer ids in row order.
static func ids() -> PackedStringArray:
	var out: PackedStringArray = []
	for b: Dictionary in ROSTER:
		out.append(b["id"])
	return out


## The roster entry of `id`, or {} when unknown.
static func of(id: String) -> Dictionary:
	for b: Dictionary in ROSTER:
		if b["id"] == id:
			return b
	return {}
