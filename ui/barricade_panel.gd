class_name BarricadePanel
extends VBoxContainer
## LT-177 (LT-168 §6.1 I8, LT-176 §2/§7): the barricade view of the side panel, opened by a
## click on a channel cell (build) or on a standing barricade (repair, remove). Every button
## is gated by the sim's own check (reader.can_build_barricade / can_repair_barricade /
## can_remove_barricade): a refused one is disabled and names the reason on its second line,
## as the lighthouse panel does. Prices come from the reader (barricade_cost, repair_cost_of,
## remove_refund_of), never from a rule copied here (G1).
## LT-78: a field group is rebuilt only when a sim event marks it (REFRESH_ON, flush);
## refresh() syncs every group on open. Night breaches lower the HP every tick with no event,
## so on_stepped re-reads the view while a barricade is shown (only when its HP text changed):
## the head and the buttons, whose repair price, refund and FULL_HP refusal follow the HP.
## `visible` is "the barricade view is shown"; SidePanel shows its idle text otherwise.

const TITLE_TEXT := "Barricade"
const BUILD_TEXT := "Blocks the channel: walkers stop and break it; routes avoid it by day."
## LT-78 §1: field groups (bits of _dirty). Every rebuild first re-reads which barricade the
## cell holds, so a REMOVED / BROKEN of the shown one closes the view (G_HEAD).
const G_HEAD := 1  ## title, HP (or the build hint) and the cap line
const G_BUTTONS := 2  ## Build, or Repair and Remove, with their prices and refusals
const G_ALL := 3
## LT-78 §3: sim event -> the groups it may change.
const REFRESH_ON: Dictionary[SimEvent.Type, int] = {
	SimEvent.Type.BARRICADE_BUILT: G_ALL,
	SimEvent.Type.BARRICADE_REPAIRED: G_ALL,
	SimEvent.Type.BARRICADE_REMOVED: G_ALL,
	SimEvent.Type.BARRICADE_BROKEN: G_ALL,
	SimEvent.Type.GOLD_CHANGED: G_BUTTONS,
	SimEvent.Type.LIGHTHOUSE_UPGRADED: G_ALL,  ## the cap grows with the lighthouse level
	SimEvent.Type.BUILD_STARTED: G_ALL,  ## dawn: built_today clears, so the refund drops
	SimEvent.Type.WAVE_STARTED: G_BUTTONS,
	SimEvent.Type.WAVE_CLEARED: G_BUTTONS,
	SimEvent.Type.OUTCOME: G_BUTTONS,
}

var ctx: UiContext  ## set by SidePanel before the panel enters the tree
var cell := UiContext.NO_CELL
var barricade_id := 0  ## the shown barricade; 0 in build mode (an empty channel cell)
var title_label: Label
var stats_label: Label
var build_button: Button
var repair_button: Button
var remove_button: Button
var refresh_count := 0  ## field groups rebuilt so far (refresh, flush, on_stepped)
var _dirty := 0  ## groups marked by on_event since the last flush


func _ready() -> void:
	visible = false
	title_label = SidePanel.make_label("Title")
	add_child(title_label)
	stats_label = SidePanel.make_label("Stats", SidePanel.COLOR_INFO)
	add_child(stats_label)
	build_button = SidePanel.make_button("BuildButton", _on_build_pressed)
	add_child(build_button)
	repair_button = SidePanel.make_button("RepairButton", _on_repair_pressed)
	add_child(repair_button)
	remove_button = SidePanel.make_button("RemoveButton", _on_remove_pressed)
	add_child(remove_button)
	add_child(SidePanel.make_button("CancelButton", close, "Cancel"))


## Opens on `p_cell`: the barricade standing there, or build mode on an empty cell.
func open_for(p_cell: Vector2i) -> void:
	cell = p_cell
	var b := barricade_on(ctx.snapshot, p_cell)
	barricade_id = 0 if b == null else b.id
	visible = true
	ctx.show_cell(p_cell)
	refresh()


func close() -> void:
	if not visible:
		return
	visible = false
	barricade_id = 0
	ctx.clear_selection()


## The barricade record standing on `c` in snapshot `s`, or null.
static func barricade_on(s: SimSnapshot, c: Vector2i) -> BarricadeRecord:
	for b in s.barricades:
		if b.cell == c:
			return b
	return null


## The record with id `id` in snapshot `s`, or null.
static func barricade_by_id(s: SimSnapshot, id: int) -> BarricadeRecord:
	for b in s.barricades:
		if b.id == id:
			return b
	return null


## "HP 63 / 100": whole points, rounded up, so a scratched barricade never reads full.
static func hp_text(b: BarricadeRecord) -> String:
	return "HP %d / %d" % [ceili(b.hp), ceili(b.max_hp)]


## The reason line of a refused button: CommandText's text, capitalised.
static func refusal_text(r: SimCommand.CommandResult) -> String:
	var why := CommandText.reason(r)
	return why.left(1).to_upper() + why.substr(1)


## LT-78 §1: full sync of every group (open_for, tests).
func refresh() -> void:
	_dirty = 0
	_rebuild(G_ALL)


## LT-78 §1: marks the groups `ev` may change; flush() rebuilds them once per drain.
func on_event(ev: SimEvent) -> void:
	_dirty |= REFRESH_ON.get(ev.type, 0)


## LT-78 §1: rebuilds the marked groups; a hidden view drops the marks (open_for syncs it).
func flush() -> void:
	if _dirty == 0:
		return
	var mask := _dirty
	_dirty = 0
	_rebuild(mask)


## Game.advance, on frames with sim steps: a breach lowers HP with no event, so the head is
## re-read while a barricade is shown, and rebuilt only when its text changed; the buttons
## too, as the repair price, the refund and the FULL_HP refusal follow the HP.
func on_stepped() -> void:
	if not visible or barricade_id == 0:
		return
	var b := barricade_by_id(ctx.snapshot, barricade_id)
	if b == null or not stats_label.text.begins_with(hp_text(b)):
		_rebuild(G_ALL)


func _rebuild(mask: int) -> void:
	if not visible:
		return
	var s := ctx.snapshot
	var b: BarricadeRecord = null
	if barricade_id != 0:
		b = barricade_by_id(s, barricade_id)
		if b == null:  # removed or broken: the view closes, as a sold tower's does
			close()
			return
	if mask & G_HEAD:
		refresh_count += 1
		_refresh_head(s, b)
	if mask & G_BUTTONS:
		refresh_count += 1
		_refresh_buttons(b)


func _refresh_head(s: SimSnapshot, b: BarricadeRecord) -> void:
	title_label.text = TITLE_TEXT
	var count := "Barricades: %d / %d" % [s.barricades.size(), s.barricade_cap]
	stats_label.text = (BUILD_TEXT if b == null else hp_text(b)) + "\n" + count


func _refresh_buttons(b: BarricadeRecord) -> void:
	var reader := ctx.reader
	build_button.visible = b == null
	repair_button.visible = b != null
	remove_button.visible = b != null
	if b == null:
		_set_button(build_button, "Build (%s)" % TowerText.money(reader.barricade_cost()),
			reader.can_build_barricade(cell))
		return
	_set_button(repair_button, "Repair (%s)" % TowerText.money(reader.repair_cost_of(b.id)),
		reader.can_repair_barricade(b.id))
	_set_button(remove_button, "Remove (+%s)" % TowerText.money(reader.remove_refund_of(b.id)),
		reader.can_remove_barricade(b.id))


## Button `btn` reads `text`, and when `r` refuses it is disabled with the reason below.
func _set_button(btn: Button, text: String, r: SimCommand.CommandResult) -> void:
	var refused := r != SimCommand.CommandResult.OK
	btn.text = text + ("\n" + refusal_text(r) if refused else "")
	btn.disabled = refused


## Builds on the panel's cell; closes on OK, as the build list does after a tower.
func _on_build_pressed() -> void:
	if ctx.build_barricade(cell) == SimCommand.CommandResult.OK:
		close()


## Repairs the shown barricade; the view stays open and its events refresh it.
func _on_repair_pressed() -> void:
	ctx.repair_barricade(barricade_id)


## Removes the shown barricade; closes, as Sell does on the tower view.
func _on_remove_pressed() -> void:
	ctx.remove_barricade(barricade_id)
	close()
