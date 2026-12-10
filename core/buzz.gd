# The phone's buzz (the user, 2026-12-10: "the phone buzz and such would be really useful": younger
# players swipe off to other things): your turn, you're next, you got hit, roll a save. Phones and
# tablets only, while the app is open (Android pauses an app that's behind another one). A switch in
# Settings, on by default, kept on the device.
extends RefCounted

const PREFS := "user://app.cfg"
# Each pattern: buzz, gap, buzz, gap… in ms, told apart by feel without looking.
const PATTERNS := {
	"turn": [320, 160, 320],  # your turn: two long
	"next": [70],  # you're next: one light tap
	"hit": [230],  # you got hit: one firm
	"save": [90, 110, 90, 110, 90],  # roll a save: three quick
}

static var last := ""  # the last buzz asked for (the tests read it; a laptop never buzzes)

static func on() -> bool:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", "buzz", "on")) != "off"

static func set_on(yes: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "buzz", "on" if yes else "off")
	cf.save(PREFS)

static func buzz(tree: SceneTree, what: String) -> void:
	if not PATTERNS.has(what) or not on():
		return
	last = what
	if not OS.has_feature("mobile") or tree == null:
		return
	var p: Array = PATTERNS[what]
	for i in range(0, p.size(), 2):
		Input.vibrate_handheld(int(p[i]))
		if i + 1 < p.size():
			await tree.create_timer((float(p[i]) + float(p[i + 1])) / 1000.0).timeout
