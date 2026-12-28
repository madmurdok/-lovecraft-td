class_name SimCommand
extends RefCounted
## LT-80 (Q5): the result of a player command, moved out of Simulation so sim systems can
## return it without naming Simulation (G4a).

## Result of a player command (build/sell/upgrade/set_target_priority). OK = applied; anything else = rejected
## and nothing changed (no gold, no event, no command_log entry).
enum CommandResult {
	OK,
	OUTCOME_REACHED,  ## the run is over; every command is refused
	UNKNOWN_TOWER,  ## no such tower def
	NOT_AVAILABLE,  ## reserved: no tower kind is refused since LT-11 (kept so values never shift)
	NOT_BUILDABLE,  ## path, water, the lighthouse or out of bounds
	OCCUPIED,  ## another tower stands on the cell
	NOT_ENOUGH_GOLD,
	NO_SUCH_TOWER,  ## sell/upgrade/set_target_priority: unknown or already sold tower id
	## call_wave: not in the build phase (or no WaveDirector); build, sell, upgrade,
	## sell_relics: at night (during a wave, _day_only)
	NOT_BUILD_PHASE,
	NO_BUYOUT,  ## buy_sanity: madness.exit_rule is not "buyout"
	NOT_IN_MADNESS,  ## buy_sanity: sanity state is not MADNESS
	MAX_LEVEL,  ## upgrade: the tower is at L3
	NEED_BRANCH,  ## upgrade: L2 -> L3 needs branch "a" or "b"
	BAD_BRANCH,  ## upgrade: branch is not ""/"a"/"b", or non-empty for L1 -> L2
	NO_TARGETING,  ## set_target_priority: the tower picks no target (aura, Elder Sign)
	BAD_PRIORITY,  ## set_target_priority: mode is not one of SimTower.TARGET_PRIORITIES
	NO_SANITY_ROOM,  ## buy_sanity: the sanity cap is 0, a buyout would restore nothing (LT-23)
	NO_RELICS,  ## sell_relics: unknown kind or nothing of it in the stash (LT-27)
	UNKNOWN_COMMAND,  ## replay_command: the entry names no command (LT-34)
	BAD_ARGS,  ## replay_command: a known command with missing, extra or wrong-typed args (LT-36)
	NOT_NIGHT,  ## fire_flare: by day (phase BUILD) or after the last wave (DONE) (LT-30)
	ON_COOLDOWN,  ## fire_flare: the previous flare's cooldown is still running (LT-30)
	NO_FLARE,  ## fire_flare / buy_oil: no lighthouse.flare / lighthouse.oil block (LT-30)
	NO_OIL,  ## fire_flare: less oil in stock than flare.cost_oil (LT-30)
	OIL_FULL,  ## buy_oil: the stock is at oil.cap (LT-30)
	NO_CREW,  ## hire / deploy: crew is off, or the kind has no crew (LT-32)
	RESERVE_SHORT,  ## deploy: the kind's reserve is below the post's crew (LT-32)
	NOT_A_TOWER,  ## sell / upgrade: the id is a reserve post, not a tower (LT-32 Q3)
	NO_BARRICADES,  ## *_barricade: barricades are off (no barricades.json or disabled) (LT-176)
	## build_barricade: not a channel cell (island, rock, sea, an entry, L, or unreached) (LT-176)
	NOT_A_CHANNEL,
	IN_FLOOR,  ## build_barricade: the cell is in the floor near L (LT-176 §6)
	BARRICADE_CAP,  ## build_barricade: the live barricade cap is reached (LT-176 §6)
	NO_SUCH_BARRICADE,  ## repair / remove_barricade: unknown or gone barricade id (LT-176)
	FULL_HP,  ## repair_barricade: the barricade is at full HP (LT-176)
	RIFT_SITE,  ## build_barricade: a rift of the next wave opens on the cell (LT-192)
	UNKNOWN_ROOM,  ## build_room: rooms are off, or no such room id (LT-220)
	ALREADY_BUILT,  ## build_room: the room stands already (built-in rooms always) (LT-220)
	ROOM_NEEDS,  ## build_room: a room it needs is not built yet (LT-220)
	## build_room with slot "": no open, empty slot takes the room (LT-220; LT-290 §2.2)
	NO_FREE_SLOT,
	## build / upgrade: no built room opens the tower or the L3 branch (LT-220). Checked right
	## after UNKNOWN_TOWER / before BAD_BRANCH, an exception to "first in enum order", so a
	## poor player is not told "not enough gold" for a locked tower.
	LOCKED,
	## build: the tower's crew kind cannot be hired (its room is not built) and the reserve is
	## short of the crew; hire: the kind's room is not built (LT-220, LT-211 §4)
	NO_HIRE,
	NOT_BUILT,  ## sell_room: the room is not built (LT-223)
	ROOM_PERMANENT,  ## sell_room: built before today's dawn, or a built-in room (LT-223)
	ROOM_IN_USE,  ## sell_room: a built room needs it, or a standing tower needs what it opens (LT-223)
	NO_SUCH_SLOT,  ## build_room: no slot of rooms.json has that id (LT-290)
	WRONG_SLOT,  ## build_room: the slot takes only sea rooms and this one is not, or the reverse (LT-290)
	SLOT_CLOSED,  ## build_room: the slot opens at a higher beam level (LT-290)
	SLOT_TAKEN,  ## build_room: another room stands in the slot (LT-290)
}
