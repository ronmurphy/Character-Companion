# The XP bar under the class line (the user's pick B, 2026-12-12, with the picture made as tall as
# the name, the class line and this bar: mockups/shots/app/xp-bar-options.jpg): a gold bar toward the
# next level, "Level 4" and "4,245 / 6,500 XP" on it. When the XP has reached the next level it's
# full and glows ("Level 5 is ready · tap to level up"); with milestone levelling, "Level 4 ·
# milestone"; at 20, full. A tap opens the XP and level window (ui/level_up.gd).
extends Control

const K := preload("res://ui/kit.gd")
const Rewards := preload("res://core/rewards.gd")
const LevelUp := preload("res://core/level_up.gd")

var t: Dictionary
var ch: Dictionary
var xp_shown := -1  # the window's preview: this XP instead of the character's
var mode_shown := ""  # …and XP or milestone
var _key := ""
var _wait := 0.0
var _glow := 0.0

func setup(theme: Dictionary, character: Dictionary, h := 20.0) -> Control:
	t = theme
	ch = character
	name = "XpBar"
	custom_minimum_size = Vector2(0, h * K.S)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	return self

static func n(x: int) -> String:
	var s := str(absi(x))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if x < 0 else "") + s + out

# "130k" for 130,233, "4.2k" for 4,245 (the user, 2026-12-30: "for the higher levels we do abbreviated, so 130,233 exp
# become 130k exp, the player can still tap on the exp bar for exact figures"). Never rounded up: 139,999 isn't level 14.
static func short(x: int) -> String:
	if absi(x) < 1000:
		return str(x)
	return "%dk" % (x / 1000) if absi(x) >= 10000 or x % 1000 / 100 == 0 else "%d.%dk" % [x / 1000, absi(x % 1000 / 100)]

const LONG := 100000  # from here always in short: "130k / 140k XP"

# {frac, level, more, brief (more in short, "" none), ready}: what the bar says.
func state() -> Dictionary:
	var lv := Rewards.level_of(ch)
	var xp: int = xp_shown if xp_shown >= 0 else Rewards.xp_of(ch)
	if _mode() == "milestone":
		return {"frac": 0.0, "level": "Level %d" % lv, "more": "milestone", "ready": false}
	if lv >= 20:
		return {"frac": 1.0, "level": "Level 20", "more": "%s XP" % n(xp), "brief": "%s XP" % short(xp), "ready": false}
	var lo: int = Rewards.XP_AT[lv - 1]
	var hi: int = Rewards.XP_AT[lv]
	if Rewards.level_for(xp) > lv:
		return {"frac": 1.0, "level": "Level %d is ready" % (lv + 1), "more": "tap to level up", "ready": true}
	return {"frac": clampf(float(xp - lo) / float(maxi(1, hi - lo)), 0.0, 1.0), "level": "Level %d" % lv, "more": "%s / %s XP" % [n(xp), n(hi)], "brief": "%s / %s XP" % [short(xp), short(hi)], "ready": false}

func _mode() -> String:
	return mode_shown if mode_shown != "" else LevelUp.mode(ch)

func _process(dt: float) -> void:
	_wait -= dt
	var st := {}
	if _wait <= 0.0:
		_wait = 0.5
		st = state()
		var k := "%s|%s|%s" % [st.level, st.more, st.frac]
		if k != _key:
			_key = k
			queue_redraw()
	if _key.contains("is ready"):
		_glow += dt
		queue_redraw()

func _draw() -> void:
	var st := state()
	var r := Rect2(Vector2.ZERO, size)
	var rad := int(size.y / 2.0)
	var gold: Color = t.accent
	if st.ready:
		# A soft pulse round the bar.
		var a := 0.22 + 0.18 * sin(_glow * 3.0)
		var halo := StyleBoxFlat.new()
		halo.bg_color = Color(gold, 0.0)
		halo.set_corner_radius_all(rad + int(4 * K.S))
		halo.shadow_color = Color(gold, a)
		halo.shadow_size = int(7 * K.S)
		draw_style_box(halo, r)
	var track := StyleBoxFlat.new()
	track.bg_color = t.chip.fill
	track.set_corner_radius_all(rad)
	track.border_color = Color(gold, 0.35)
	track.set_border_width_all(maxi(1, int(1 * K.S)))
	draw_style_box(track, r)
	if float(st.frac) > 0.0:
		var inset := 2.0 * K.S
		var ih := size.y - inset * 2
		var w := (size.x - inset * 2) * float(st.frac)
		var fcol := Color(gold, 0.95 if st.ready else 0.62)
		if w >= ih:
			var fill := StyleBoxFlat.new()
			fill.bg_color = fcol
			fill.set_corner_radius_all(maxi(1, rad - int(inset)))
			draw_style_box(fill, Rect2(Vector2(inset, inset), Vector2(w, ih)))
		else:
			# Narrower than the bar's round end: only that end's sliver, up to the fill's edge (the
			# gauntlet, 2026-12-15: at 0.3% of a level a whole gold circle sat behind "Le").
			var rr := ih / 2.0
			var cap := PackedVector2Array()
			for i in 17:
				var a := PI / 2.0 + PI * i / 16.0
				cap.append(Vector2(inset + rr, inset + rr) + Vector2(cos(a), sin(a)) * rr)
			cap.append(Vector2(inset + ih, inset))
			cap.append(Vector2(inset + ih, inset + ih))
			var cut := PackedVector2Array([Vector2(0, 0), Vector2(inset + maxf(w, 1.0), 0), Vector2(inset + maxf(w, 1.0), size.y), Vector2(0, size.y)])
			for poly in Geometry2D.intersect_polygons(cap, cut):
				draw_colored_polygon(poly, fcol)
	if size.y < 16.0 * K.S:
		return  # the window's thin bar: its numbers are printed round it
	var fs := int(12 * K.S)
	var dark: Color = t.bg.fill2
	var col: Color = dark if st.ready else t.text
	var bold: Font = t.fn
	var plain: Font = t.fb
	var y := size.y / 2.0 + (bold.get_ascent(fs) - bold.get_descent(fs)) / 2.0
	var x := 10.0 * K.S
	var gap := "  ·  "
	var w1 := bold.get_string_size(str(st.level), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var room := maxf(0.0, size.x - x - w1 - 6 * K.S)
	var says := fits(str(st.more), func(s): return plain.get_string_size(gap + s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= room, str(st.get("brief", "")))
	var w2 := plain.get_string_size(gap + says, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if st.ready or _mode() == "milestone" or st.level == "Level 20":
		x = maxf(x, (size.x - w1 - w2) / 2.0)  # the whole line centred
	draw_string(bold, Vector2(x, y), str(st.level), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_string(plain, Vector2(x + w1, y), gap + says, HORIZONTAL_ALIGNMENT_LEFT, room, fs, Color(col, 0.92))

# The longest that fits: "6,500 / 14,000 XP", without its " XP" (a phone beside Play together cut it to "X"), then in short,
# then only what you have: "130k XP".
static func fits(words: String, ok: Callable, brief := "") -> String:
	var ways := [words, words.trim_suffix(" XP")]
	if brief != "":
		var big := maxi(int(words.get_slice(" / ", 0).replace(",", "")), int(words.get_slice(" / ", 1).replace(",", "")) if " / " in words else 0) >= LONG
		ways = ([] if big else ways) + [brief, brief.trim_suffix(" XP")]
		if " / " in brief:
			ways += [brief.get_slice(" / ", 0) + " XP", brief.get_slice(" / ", 0)]
	for w in ways:
		if ok.call(w):
			return w
	return ways[-1]
