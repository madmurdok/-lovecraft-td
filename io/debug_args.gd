class_name DebugArgs
extends RefCounted
## LT-78: the launch user args (after a bare `--`) that Game reads, parsed once. Debug flags
## are honoured in debug builds only, except `--mute` (any build).

const REVEAL_FAKES_ARG := "--reveal-fakes"  ## `-- --reveal-fakes` (debug builds only)
## `-- --sanity=<v>` or `-- --sanity <v>` (debug builds only, LT-14, LT-21): sets sanity at
## the start of the run through the sim's own sanity path, so SANITY_CHANGED /
## SANITY_STATE_CHANGED fire as usual. User args must follow a bare `--`.
const SANITY_ARG := "--sanity"
## `-- --frame-stats` (debug builds only, LT-38 P1): shows the wall-clock frame time
## (median / p90 over the last FrameStats.CAPACITY frames) in the HUD.
const FRAME_STATS_ARG := "--frame-stats"
## `-- --sandbox` (debug builds only, LT-67): a playtest run for late-game features. The run
## starts with SANDBOX_GOLD money and a full oil stock (oil.start = oil.cap; the cap stays),
## set in a copy of the config before the sim is built (GameConfig.sandboxed), so the sim stays
## deterministic. Game.SKIP_KEY skips ahead: by day it lights the lamp (sim call_wave), at night
## it ends the night (sim debug_end_night, logged). The HUD shows a "SANDBOX" marker.
const SANDBOX_ARG := "--sandbox"
## `-- --mute` (any build, LT-87): mutes the Master bus for the run, so game windows that
## agents open for screenshots and frame-time measures stay silent. Without it the run
## leaves the bus as it is (unmuted by default).
const MUTE_ARG := "--mute"
## LT-128 (debug builds only): `-- --view=b2` boots the angled view (BoardProjection, Board3D);
## `--view=flat` the flat (identity) view. With no flag (and in every release build) the view
## is the platform default, default_view: b2 on web (owner Q2: "b2 в вебе на масштабе 0,5",
## at Board3D.WEB_SCALE), flat on desktop (flat goes in LT-148). `--tilt=<deg>` and
## `--fov=<deg>` set the b2 camera (defaults BoardProjection.DEFAULT_TILT / DEFAULT_FOV),
## `--board-scale=<f>` overrides the board SubViewport's scale (Board3D.scale_policy) for the
## measure slice.
const VIEW_ARG := "--view"
const TILT_ARG := "--tilt"
const FOV_ARG := "--fov"
const BOARD_SCALE_ARG := "--board-scale"
const VIEW_FLAT := "flat"
const VIEW_B2 := "b2"
const SANDBOX_GOLD := 100000  ## enough to build and fully upgrade every tower and the lighthouse

var sandbox := false
var reveal_fakes := false
var frame_stats := false
var mute := false
var sanity := -1.0  ## forced start sanity, -1 when absent
var view := VIEW_FLAT  ## LT-128: VIEW_FLAT or VIEW_B2 (parse sets default_view first)
var tilt := -1.0  ## LT-128: b2 tilt (degrees), -1 when absent
var fov := -1.0  ## LT-128: b2 fov (degrees), -1 when absent
var board_scale := -1.0  ## LT-128: SubViewport scale override, -1 when absent


static func parse(args: PackedStringArray, debug_build := OS.is_debug_build(),
		is_web := OS.has_feature("web")) -> DebugArgs:
	var d := DebugArgs.new()
	d.view = default_view(is_web)
	d.sandbox = debug_build and args.has(SANDBOX_ARG)
	d.reveal_fakes = debug_build and args.has(REVEAL_FAKES_ARG)
	d.frame_stats = debug_build and args.has(FRAME_STATS_ARG)
	d.mute = args.has(MUTE_ARG)
	d.sanity = sanity_value(args) if debug_build else -1.0
	if debug_build:
		var v := arg_value(args, VIEW_ARG)
		if v == VIEW_B2 or v == VIEW_FLAT:
			d.view = v
		d.tilt = float_value(args, TILT_ARG)
		d.fov = float_value(args, FOV_ARG)
		d.board_scale = float_value(args, BOARD_SCALE_ARG)
	return d


## LT-128 (owner Q2): the view with no `--view` flag: VIEW_B2 on web, VIEW_FLAT elsewhere.
static func default_view(is_web: bool) -> String:
	return VIEW_B2 if is_web else VIEW_FLAT


## Mutes the Master bus when `args` has MUTE_ARG; returns whether it did. Never unmutes.
static func apply_mute(args: PackedStringArray) -> bool:
	if not args.has(MUTE_ARG):
		return false
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)
	return true


## The `--sanity=<v>` / `--sanity <v>` value clamped to >= 0, or -1 when absent or not a
## number.
static func sanity_value(args: PackedStringArray) -> float:
	return float_value(args, SANITY_ARG)


## The `<name>=<v>` / `<name> <v>` value of the first `name` arg clamped to >= 0, or -1
## when absent or not a number.
static func float_value(args: PackedStringArray, arg_name: String) -> float:
	var v := arg_value(args, arg_name)
	return maxf(v.to_float(), 0.0) if v.is_valid_float() else -1.0


## The raw `<name>=<v>` / `<name> <v>` value of the first `name` arg, "" when absent.
static func arg_value(args: PackedStringArray, arg_name: String) -> String:
	for i in args.size():
		if args[i].begins_with(arg_name + "="):
			return args[i].trim_prefix(arg_name + "=")
		if args[i] == arg_name and i + 1 < args.size():
			return args[i + 1]
	return ""
