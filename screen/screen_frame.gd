class_name ScreenFrame
extends RefCounted
## LT-136 (LT-66 §6.1): the fixed screen frame of the base viewport: the HUD bar on top, the
## footer strip at the bottom and the play rect between them. Its own block ("screen", G17):
## ui (Hud, SidePanel) and the board (BoardView keeps aliases) both read it. Names no class.

const HUD_H := 48.0  ## the HUD bar's height on screen; LT-66: the side overlay starts below it
const FOOTER_H := 67.0  ## the footer strip's height at the bottom of the base viewport


## LT-66 §6.1: the fixed screen frame the board may occupy (between the HUD bar and the
## footer, the full base width). It does not move with the pan.
static func play_rect() -> Rect2:
	var w := float(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var h := float(ProjectSettings.get_setting("display/window/size/viewport_height"))
	return Rect2(0, HUD_H, w, h - HUD_H - FOOTER_H)
