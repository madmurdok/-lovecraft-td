class_name SanityFx
extends Node
## LT-14 sanity feedback (GDD §5.3 table, §9, §9a), presentation only: reads
## `game.snapshot.sanity` / `sanity_state` and the sanity.json thresholds, never changes
## the sim. Owns the board-wide distortion layer (between the world and the HUD), the
## shared UI jitter material and the whisper audio. Board and HUD read `shown_state`, `level`,
## `flicker` and `ui_jitter_material` from here.
##
## What each threshold shows / plays:
## - Lucid: nothing (the screen layer is hidden).
## - Whispers: whisper loop, HUD jitter, light distortion / aberration / vignette.
## - Fraying: louder whispers, stronger screen effects, flicker on every enemy, phantom
##   path flicker, distorted sanity bar.
## - Madness: every effect at its maximum plus the red madness grade.
## All strengths below are visual tunables, not balance numbers.

const SCREEN_SHADER := preload("res://shaders/sanity_screen.gdshader")
const JITTER_SHADER := preload("res://shaders/ui_jitter.gdshader")
const SCREEN_LAYER := 1  ## the HUD CanvasLayer sits above it (Game.UI_LAYER)
## LT-62 P3: the screen copy reaches this far (base px) past the board, so the wave and the
## aberration near the board edge still sample fresh pixels. Peak offset is ~21 px:
## wave 0.5 * 1.6 * max_distortion_px * 3 (pulse) * edge mask (<= 1, LT-40 W1)
## + aberration max_aberration_px * 1.55.
const COPY_MARGIN := 32.0

## Effect level per threshold state (0..1); within Whispers / Fraying the level slides
## from its own value towards the next state's as sanity falls.
@export var state_levels: PackedFloat32Array = [0.0, 0.3, 0.62, 1.0]
@export var max_distortion_px := 5.0
@export var max_aberration_px := 6.0
@export var max_vignette := 0.7
@export var max_ui_jitter_px := 2.5
@export var ui_jitter_rate := 11.0  ## HUD sway steps per second (LT-40: eased between steps)
@export var max_flicker := 0.85  ## enemy alpha dip at full strength (Fraying low end, Madness)
@export var level_speed := 1.5  ## displayed level change per second (smooths jumps)
@export var pulse_seconds := 0.8  ## jolt after a threshold change

var game: Game
var shown_state := SimEnums.SanityState.LUCID  ## LT-85: not `state` (G16)
var level := 0.0  ## smoothed 0..1
var pulse := 0.0  ## 1 right after a threshold change, decays to 0
var madness := 0.0  ## smoothed 0..1 madness grade
var flicker := 0.0  ## enemy flicker strength (0 below Fraying); same for every enemy
var ui_jitter_material: ShaderMaterial
var screen_layer: CanvasLayer
var screen_copy: BackBufferCopy  ## LT-62 P3: copies only the board (+ margin), not the screen
var screen_rect: ColorRect
var screen_material: ShaderMaterial
var audio: WhisperAudio


func _ready() -> void:
	ui_jitter_material = ShaderMaterial.new()
	ui_jitter_material.shader = JITTER_SHADER
	screen_layer = CanvasLayer.new()
	screen_layer.name = "SanityScreen"
	screen_layer.layer = SCREEN_LAYER
	add_child(screen_layer)
	# LT-62 P3: everything outside the board is under the opaque HUD bar, footer and side
	# panel (UI_LAYER), so the pass covers only the board. SCREEN_UV stays screen-wide,
	# so the vignette and the wave look the same on the board as with a full-screen rect.
	var board := board_rect()
	screen_copy = BackBufferCopy.new()
	screen_copy.name = "BoardCopy"
	screen_copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	screen_layer.add_child(screen_copy)
	_update_copy_rect()
	screen_layer.get_viewport().size_changed.connect(_update_copy_rect)
	screen_rect = ColorRect.new()
	screen_rect.name = "Distortion"
	screen_rect.position = board.position
	screen_rect.size = board.size
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE  # never eats a board click
	screen_material = ShaderMaterial.new()
	screen_material.shader = SCREEN_SHADER
	screen_rect.material = screen_material
	screen_layer.add_child(screen_rect)
	audio = WhisperAudio.new()
	audio.name = "WhisperAudio"
	add_child(audio)
	_snap()


## Called by Game for every sim event; only the threshold change matters here.
func on_event(ev: SimEvent) -> void:
	if ev.type == SimEvent.Type.SANITY_STATE_CHANGED:
		pulse = 1.0


func _process(delta: float) -> void:
	tick(delta)


## One frame of smoothing, then pushes the values to the shaders and the audio.
func tick(delta: float) -> void:
	var s := game.snapshot
	shown_state = s.sanity_state
	level = move_toward(level, target_level(), level_speed * delta)
	var mad_target := 1.0 if shown_state == SimEnums.SanityState.MADNESS else 0.0
	madness = move_toward(madness, mad_target, level_speed * delta)
	pulse = maxf(0.0, pulse - delta / pulse_seconds)
	_apply()


## Jumps straight to the current target (start of a run, tests, screenshots).
func _snap() -> void:
	shown_state = game.snapshot.sanity_state
	level = target_level()
	madness = 1.0 if shown_state == SimEnums.SanityState.MADNESS else 0.0
	_apply()


## The level the current sanity asks for (GDD §5.3 table, thresholds from sanity.json).
func target_level() -> float:
	var s := game.snapshot
	var i := int(s.sanity_state)
	if i <= SimEnums.SanityState.LUCID:
		return state_levels[0]
	if i >= SimEnums.SanityState.MADNESS:
		return state_levels[3]
	var th := game.reader.config.sanity.thresholds
	var top := th[SanityConfig.STATES[i - 1]].min_sanity
	var bottom := th[SanityConfig.STATES[i]].min_sanity
	var p := clampf((top - s.sanity) / maxf(top - bottom, 0.001), 0.0, 1.0)
	return lerpf(state_levels[i], state_levels[i + 1], p)


## The board in base viewport units (same as Hud.board_rect): the only area the screen
## pass draws on.
func board_rect() -> Rect2:
	return BoardView.play_rect()  # LT-66 §6.1: the screen frame, fixed under any pan


## LT-62/S13: gl_compatibility applies a BackBufferCopy rect in render-target pixels, without
## the canvas_items stretch, so the board (+ margin, base units) is scaled by the viewport's
## stretch and clipped to the stretched viewport. Only the scale: the render target excludes
## the letterbox bars, so the final transform's letterbox offset must not move the rect
## (with it the board's top band went stale in a 1600x1000 window). Re-run on every resize.
## (CanvasLayer.get_final_transform() leaves the stretch out, so not that one.)
func _update_copy_rect() -> void:
	var vp := screen_layer.get_viewport()
	var xf := vp.get_final_transform()
	xf.origin = Vector2.ZERO
	var view := Rect2(Vector2.ZERO, vp.get_visible_rect().size)
	screen_copy.rect = (xf * board_rect().grow(COPY_MARGIN)).intersection(xf * view)


## Screen pixels per base-viewport pixel: the window stretch factor (1 when unstretched).
func screen_scale() -> float:
	return screen_rect.get_viewport().get_final_transform().get_scale().x


func _apply() -> void:
	var fraying := shown_state >= SimEnums.SanityState.FRAYING
	var whispers := shown_state >= SimEnums.SanityState.WHISPERS
	# Fraying flicker grows with the level and stays at its maximum in Madness (§5.4).
	var f_lo := state_levels[SimEnums.SanityState.FRAYING]
	flicker = max_flicker * clampf(0.55 + 0.45 * (level - f_lo) / maxf(1.0 - f_lo, 0.001),
		0.0, 1.0) if fraying else 0.0
	ui_jitter_material.set_shader_parameter("jitter_px",
		max_ui_jitter_px * (0.6 + 0.4 * level) if whispers else 0.0)
	ui_jitter_material.set_shader_parameter("rate", ui_jitter_rate)
	# The screen shader works in real screen pixels; the *_px tunables are base-viewport
	# pixels, so they grow with the window stretch (LT-22).
	var px := screen_scale()
	screen_material.set_shader_parameter("distortion", max_distortion_px * level * px)
	screen_material.set_shader_parameter("aberration", max_aberration_px * level * px)
	screen_material.set_shader_parameter("vignette", max_vignette * level)
	screen_material.set_shader_parameter("madness", madness)
	screen_material.set_shader_parameter("pulse", pulse)
	# Lucid costs nothing: the screen copy only runs while something is shown.
	screen_rect.visible = level > 0.001 or pulse > 0.0 or madness > 0.0
	screen_copy.visible = screen_rect.visible
	audio.set_state(shown_state)
