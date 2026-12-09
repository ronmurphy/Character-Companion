# The opening screen (the user's pick, C): the d20 and the app's name on a badge in the
# theme's card style (stitched leather on Field Journal), over the theme's background.
# The theme is the character being opened (on launch and from the list), or a random one
# when the app opens to the list.
# It shows for about a second, then fades into the app; a tap skips it.
extends Control

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")

const HOLD := 1.0
const FADE := 0.4

var theme_id := ""

func setup(id: String) -> Control:
	theme_id = id if Themes.IDS.has(id) else Themes.IDS[randi() % Themes.IDS.size()]
	return self

func _ready() -> void:
	K.full(self)
	var t := Themes.get_theme(theme_id)
	add_child(K.background(t))
	var badge := K.P(t.card, K.VB(10, [K.center(K.icon("d20", t.accent, 96)),
		K.L("Character Companion", t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_CENTER)]), [36, 30, 36, 26])
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	K.full(c)
	c.add_child(badge)
	add_child(c)
	K.on_tap(self, _close)
	mouse_filter = Control.MOUSE_FILTER_STOP  # nothing under it gets the tap
	get_tree().create_timer(HOLD).timeout.connect(_close)

func _close() -> void:
	if not is_inside_tree() or has_meta("closing"):
		return
	set_meta("closing", true)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, FADE)
	tw.tween_callback(queue_free)
