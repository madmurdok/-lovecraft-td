class_name CommandTable
extends RefCounted
## LT-145: the command declaration table, moved out of Simulation so ui/ and tools/ can read it.

## LT-107 (LT-36): one entry per player command. Key = the command_log entry name (entry[1]);
## the order is the old REPLAY_ARGS order. "args": the types of entry[2..], the order of the
## public command's parameters (TYPE_STRING also takes a StringName, TYPE_FLOAT an int).
## "can": the Simulation check (same params, changes nothing). "apply": the public command
## (checks "can" first, logs itself on OK). "text": key into CommandText.BY_COMMAND, "" = the
## shared refusal text only.
const COMMANDS: Dictionary[String, Dictionary] = {
	"build": {"args": [TYPE_STRING, TYPE_VECTOR2I], "can": &"can_build", "apply": &"build_tower", "text": ""},
	"sell": {"args": [TYPE_INT], "can": &"can_sell_tower", "apply": &"sell_tower", "text": ""},
	"upgrade": {"args": [TYPE_INT, TYPE_STRING], "can": &"can_upgrade", "apply": &"upgrade_tower", "text": ""},
	"set_target_priority": {"args": [TYPE_INT, TYPE_STRING], "can": &"can_set_target_priority",
		"apply": &"set_target_priority", "text": ""},
	"call_wave": {"args": [], "can": &"can_call_wave", "apply": &"call_wave", "text": ""},
	"buy_sanity": {"args": [], "can": &"can_buy_sanity", "apply": &"buy_sanity", "text": ""},
	"sell_relics": {"args": [TYPE_STRING], "can": &"can_sell_relics", "apply": &"sell_relics", "text": ""},
	"debug_set_sanity": {"args": [TYPE_FLOAT], "can": &"can_debug_set_sanity",
		"apply": &"debug_set_sanity", "text": ""},
	"upgrade_lighthouse": {"args": [], "can": &"can_upgrade_lighthouse", "apply": &"upgrade_lighthouse",
		"text": ""},
	"buy_oil": {"args": [], "can": &"can_buy_oil", "apply": &"buy_oil", "text": ""},
	"fire_flare": {"args": [], "can": &"can_fire_flare", "apply": &"fire_flare", "text": ""},
	"debug_end_night": {"args": [], "can": &"can_debug_end_night", "apply": &"debug_end_night", "text": ""},
	"hire": {"args": [TYPE_STRING], "can": &"can_hire", "apply": &"hire", "text": "hire"},
	"deploy": {"args": [TYPE_STRING, TYPE_VECTOR2I], "can": &"can_deploy", "apply": &"deploy",
		"text": "deploy"},
	# LT-176: barricades (BarricadeSystem through Simulation forwarders)
	"build_barricade": {"args": [TYPE_VECTOR2I], "can": &"can_build_barricade",
		"apply": &"build_barricade", "text": ""},
	"repair_barricade": {"args": [TYPE_INT], "can": &"can_repair_barricade",
		"apply": &"repair_barricade", "text": ""},
	"remove_barricade": {"args": [TYPE_INT], "can": &"can_remove_barricade",
		"apply": &"remove_barricade", "text": ""},
	# LT-220: rooms (RoomSystem through a Simulation forwarder); LT-290: [room id, slot id], the
	# slot "" = the first free one (the log always holds the slot actually used)
	"build_room": {"args": [TYPE_STRING, TYPE_STRING], "can": &"can_build_room", "apply": &"build_room",
		"text": ""},
	# LT-223: same-day room sale
	"sell_room": {"args": [TYPE_STRING], "can": &"can_sell_room", "apply": &"sell_room",
		"text": ""},
}
