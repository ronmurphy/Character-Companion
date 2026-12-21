# Text size: the whole app zoomed, words, buttons and gaps together (the user's pick A of
# mockups/shots/app/text-size-options.jpg, 2026-12-20, for Charlie: "a scaleable font sizing so that
# the app is easier to read"). Godot zooms the window itself (Window.content_scale_factor), so
# nothing clips inside a button: it grows with its words.
# Saved on this device only (user://app.cfg), like Sounds: each player sets their own screen.
# Set in the sheet's menu (tap your name), and Ctrl + / Ctrl − / Ctrl 0 on a computer.
#
# A screen only zooms as far as it has room for: never narrower or shorter than an upright phone
# (412 units), and a wide screen keeps its table view (820 units across, main.gd TABLE_MIN_W), so a
# bigger text size never swaps the map for the sheet. An upright phone has no room (412 across):
# it stays Normal and the menu leaves the setting out (the user: phone text is fine as it is).
extends RefCounted

const PREFS := "user://app.cfg"
const STEPS := ["Normal", "Large", "Larger", "Largest"]
const ZOOM := {"Normal": 1.0, "Large": 1.15, "Larger": 1.3, "Largest": 1.5}
const PHONE := 412.0  # an upright phone's width, in units
const TABLE_W := 820.0  # main.gd TABLE_MIN_W: wider than this, the table view

static func chosen() -> String:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	var s := str(cf.get_value("app", "text_size", "Normal"))
	return s if ZOOM.has(s) else "Normal"

static func set_chosen(step: String) -> void:
	if not ZOOM.has(step):
		return
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "text_size", step)
	cf.save(PREFS)

# The screen's size in units before any zoom.
static func unzoomed(win: Window) -> Vector2:
	return win.get_visible_rect().size * win.content_scale_factor

# The most this screen can zoom (1.0: none). A unit to spare at each line: the zoom is stored as a
# 32-bit float, and 1220 / 1.4878 landing on 819.99 would swap the map for the sheet.
static func room(base: Vector2) -> float:
	var r := minf(base.x, base.y) / (PHONE + 1.0)
	if base.x >= TABLE_W:
		r = minf(r, base.x / (TABLE_W + 1.0))
	return maxf(1.0, r)

# What the chosen step gives on this screen.
static func zoom_for(step: String, base: Vector2) -> float:
	return minf(float(ZOOM.get(step, 1.0)), room(base))

# Whether this screen has room for at least Large (else the menu leaves the setting out).
static func can_zoom(win: Window) -> bool:
	return room(unzoomed(win)) >= float(ZOOM.Large) - 0.001

# Zooms the window to the chosen step, as far as it has room for. Called at the start, when
# the window changes size (main.gd _on_resize) and when the step changes.
static func apply(win: Window) -> void:
	if win == null:
		return
	var f := zoom_for(chosen(), unzoomed(win))
	if absf(win.content_scale_factor - f) > 0.001:
		win.content_scale_factor = f

# One step up or down (Ctrl + / Ctrl −), within what the screen has room for. The new step, or
# "" when it can't go further.
static func step(win: Window, by: int) -> String:
	var base := unzoomed(win)
	var i := STEPS.find(chosen())
	var j := clampi(i + by, 0, STEPS.size() - 1)
	# Up only while it makes a difference here: at the screen's room, Larger and Largest look the same.
	if by > 0 and zoom_for(STEPS[j], base) <= zoom_for(STEPS[i], base) + 0.001:
		return ""
	if j == i:
		return ""
	set_chosen(STEPS[j])
	apply(win)
	return STEPS[j]
