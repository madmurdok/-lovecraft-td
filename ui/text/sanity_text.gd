class_name SanityText
extends RefCounted
## LT-136 (moved from Hud): the player-facing sanity rule text: the madness line, the recover
## line and the sanity bar's tooltip, from config and plain values. Static, no nodes.


## LT-23 Q10: "The world turns hostile: enemies +20 % speed, −20 % damage taken" from the
## madness multipliers (a part is left out when its multiplier is 1).
static func hostile_text(m: SanityConfig.Madness) -> String:
	var parts := PackedStringArray()
	var speed := roundi((m.enemy_speed_multiplier - 1.0) * 100.0)
	if speed != 0:
		parts.append("%s%d %% speed" % ["+" if speed > 0 else TowerText.MINUS, absi(speed)])
	var taken := roundi((m.enemy_damage_taken_multiplier - 1.0) * 100.0)
	if taken != 0:
		parts.append("%s%d %% damage taken" % ["+" if taken > 0 else TowerText.MINUS, absi(taken)])
	if parts.is_empty():
		return "The world turns hostile"
	return "The world turns hostile: enemies " + ", ".join(parts)


## LT-121 §3: "Recover at 20 sanity: +12 each dawn, +0.5 per mundane kill" from the recover
## target and the regen config (a source is left out when it is 0); at target 0 (cap 0) "No
## room to recover: sell an occult tower".
static func recover_text(cfg: SanityConfig, target: float) -> String:
	if target <= 0.0:
		return "No room to recover: sell an occult tower"
	var head := "Recover at %d sanity" % roundi(target)
	var parts := regen_parts(cfg)
	if parts.is_empty():
		return head
	return head + ": " + ", ".join(parts)


## The regen sources, "+12 each dawn", "+0.5 per mundane kill" (a source is left out when
## it is 0); shared by the recover line and the sanity tooltip.
static func regen_parts(cfg: SanityConfig) -> PackedStringArray:
	var parts := PackedStringArray()
	if cfg.regen_between_waves > 0.0:
		parts.append("+%s each dawn" % TowerText.fmt(cfg.regen_between_waves))
	if cfg.regen_mundane_kill > 0.0:
		parts.append("+%s per mundane kill" % TowerText.fmt(cfg.regen_mundane_kill))
	return parts


## LT-120: the sanity bar's tooltip, what drains sanity and what restores it, from config:
##   Drains sanity:
##   · occult towers hold part of it (the hatched end): 30 now
##   · Shoggoth within 3 cells of a tower: −2.5 per s
##   Restores: +12 each dawn, +0.5 per mundane kill
##   At 0: madness until sanity is back to 20
## The "now" part only while a reserve stands; a horror line per enemy with horror_drain in
## config order; the last line names the recover target under exit_rule "recover" only.
## LT-136: the sim answers come in as values (sanity_cap from the snapshot, recover_rule and
## exit_target from the sim's queries): ui/text names neither Simulation nor SimSnapshot.
static func sanity_tooltip(config: GameConfig, sanity_cap: float, recover_rule: bool,
		exit_target: float) -> String:
	var cfg := config.sanity
	var lines := PackedStringArray(["Drains sanity:"])
	var occult := "· occult towers hold part of it (the hatched end)"
	var held := cfg.max_sanity - sanity_cap
	if held > 0.0:
		occult += ": %s now" % TowerText.fmt(roundf(held))
	lines.append(occult)
	for e: EnemyDef in config.enemies.values():
		if e.horror_drain > 0.0:
			lines.append("· %s within %s cells of a tower: %s%s per s" % [e.name,
				TowerText.fmt(cfg.horror_radius_cells), TowerText.MINUS,
				TowerText.fmt(e.horror_drain)])
	var parts := regen_parts(cfg)
	if not parts.is_empty():
		lines.append("Restores: " + ", ".join(parts))
	if not recover_rule:
		lines.append("At 0: madness")
	elif exit_target > 0.0:
		lines.append("At 0: madness until sanity is back to %d" % roundi(exit_target))
	else:
		lines.append("At 0: madness, with no way back while occult towers hold it all")
	return "\n".join(lines)
