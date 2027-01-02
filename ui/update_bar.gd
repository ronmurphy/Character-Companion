# "Update needed", over every screen (the user, 2027-01-01: "we need a big banner … no matter what screen the player is on,
# main, a charr page or tab, a dm screen", after two of five players came with an old version and couldn't see the map;
# their pick C, mockups/shots/app/update-banner-options.jpg): a big card as the app opens and as a table is joined, then
# a thin orange bar across the top of every screen until the app is updated. Never the card in the middle of a fight, nor
# over something that's open: it waits. The bar takes its own room: the app's screen moves down by its height (main.gd's
# offset_top, K.top_bar for the pop-ups over the whole window).
# After Update now it says what's next: how far the download is, then Open the folder (core/update.gd need()).
# The DM's says who at the table has an old app, with Remind them (core/table_net.gd old_apps, remind_update).
extends CanvasLayer

const K := preload("res://ui/kit.gd")
const Update := preload("res://core/update.gd")
const Themes := preload("res://ui/themes.gd")
const TableNet := preload("res://core/table_net.gd")
const BackRule := preload("res://ui/back_rule.gd")

const ORANGE := Color("#f08a3c")  # nothing else in the app is this color
const INK := Color("#201204")
const CREAM := Color("#ffe9d6")
const TALL := 36.0
const EVERY := 1800.0  # seconds: asks GitHub again by itself
const LONG_AWAY := 3 * 3600.0  # back after this long counts as opening the app
const SETTLE := 2.5  # seconds after the app opens before the card: the opening picture first

static var asks := DisplayServer.get_name() != "headless"  # the checks (tests) never ask GitHub by themselves

var app: Control  # main.gd: the screen that moves down
var up: Node
var wanted := true  # the card, at the next quiet moment
var _bar: Control
var _words: Label
var _card: Control
var _card_for := ""
var _drawn := ""
var _table := ""  # the table joined, by its host
var _asked := 0
var _told := {}  # the DM: whom they've reminded, or put away with the cross
var _reminded := 0  # until when (ticks ms) the bar says they were
var _left_at := 0.0
var _next := 0.0
var _since := 0

func setup(main: Control) -> Node:
	app = main
	name = "UpdateBar"
	layer = 85  # over every card and the tour (80)
	return self

func _ready() -> void:
	up = Update.get_up(get_tree())
	up.changed.connect(look)
	get_viewport().size_changed.connect(func(): look.call_deferred())
	_since = Time.get_ticks_msec()
	_ask()
	var tm := Timer.new()
	tm.wait_time = 0.5
	tm.autostart = true
	tm.timeout.connect(look)
	add_child(tm)

func _exit_tree() -> void:
	K.top_bar = 0.0

# now: the DM asked, or the table turned this app away: not put off by a check of a few minutes ago that found nothing.
func _ask(now := false) -> void:
	_next = Time.get_unix_time_from_system() + EVERY
	if asks:
		up.check(not now or up.need() != "")

func _notification(what: int) -> void:
	if up == null:
		return
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_left_at = Time.get_unix_time_from_system()
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		if _left_at > 0.0 and Time.get_unix_time_from_system() - _left_at > LONG_AWAY:
			wanted = true
		_left_at = 0.0
		_ask.call_deferred()  # not in the notification: the card can't be added to the tree from there, and was lost

func _net() -> Node:
	return TableNet.running(get_tree())

# What's new since the last look: every half second, and as the update's state changes.
func look() -> void:
	if not is_inside_tree():
		return
	if Time.get_unix_time_from_system() > _next:
		_ask()
	var net = _net()
	var table := "" if net == null or str(net.role) == "" else ("mine" if net.role == "host" else str(net.host_device))
	if table != _table:
		_table = table
		_told = {}
		if table != "":  # joined: the card again, and GitHub asked
			wanted = true
			_ask()
	if net != null and int(net.update_asked) != _asked:
		_asked = int(net.update_asked)
		wanted = true
		_ask(true)
	_draw_bar(_says(net))
	_look_card(net)

# What the bar says now: {text, sub, btn, do} or {}. Mine first; else, for the DM, the others'.
func _says(net) -> Dictionary:
	match str(up.need()):
		"new":
			return {"text": "Update needed: a new version is out", "short": "Update needed", "btn": "Update now", "do": go}
		"downloading":
			var far: String = up.progress()
			return {"text": "Downloading the new version" + (": " + far if far != "" else "…"), "short": "Downloading" + (": " + far if far != "" else "…")}
		"downloaded":
			return {"text": "Downloaded. Open the folder and tap the file to install it", "short": "Now install it", "btn": "Open the folder", "do": go}
		"browser":
			return {"text": "The new version is in your browser's downloads: unzip it, close this one, open the new one", "short": "In your downloads", "btn": "Download again", "do": go}
		"failed":
			return {"text": str(up.said) if str(up.said) != "" else "The download stopped", "short": "Download stopped", "btn": "Try again" if int(up.fails) < 2 else "Use the browser", "do": go}
	if net == null or str(net.role) == "" or str(net.dm_device()) != str(net.my_id()):
		return {}
	if Time.get_ticks_msec() < _reminded:
		return {"text": "Reminded. The update card comes up on their screens", "short": "Reminded"}
	var old: Array = net.old_apps(str(up.latest.get("digits", ""))).filter(func(o): return not _told.has(o.id))
	if old.is_empty():
		return {}
	var names := _list(old.map(func(o): return str(o.name)))
	var can := old.filter(func(o): return o.tell)
	var out := {"text": "%s %s an old version of the app" % [names, "has" if old.size() == 1 else "have"], "short": "Old app: " + names, "cross": func(): _put_away(old)}
	if can.size():
		out.merge({"btn": "Remind them", "do": func():
			net.remind_update(can.map(func(o): return o.id))
			_put_away(old)
			_reminded = Time.get_ticks_msec() + 4000
			look()})
	return out

func _put_away(old: Array) -> void:
	for o in old:
		_told[o.id] = true
	look.call_deferred()

static func _list(names: Array) -> String:
	return str(names[0]) if names.size() == 1 else ", ".join(names.slice(0, -1)) + " and " + str(names[-1])

func _draw_bar(say: Dictionary) -> void:
	var vs := get_viewport().get_visible_rect().size
	var narrow := vs.x < 700 * K.S
	var text := "" if say.is_empty() else str(say.short if narrow else say.text)
	var key := "" if say.is_empty() else "%s|%s|%s|%s" % [say.get("btn", ""), say.has("cross"), vs, K.S]
	if key == _drawn and is_instance_valid(_words) and text != "":
		_words.text = text  # the download's megabytes: the same bar
		return
	if key == _drawn:
		return
	_drawn = key
	if is_instance_valid(_bar):
		_bar.name = "UpdateStripWas"  # (still here for this frame: the new one takes the name)
		_bar.hide()
		_bar.queue_free()
	_bar = null
	if say.is_empty():
		_room(0.0)
		return
	var f: Font = Themes.get_theme("obsidian").fb
	_words = K.L(text, f, 15 if narrow else 16, INK)
	_words.clip_text = true
	_words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := K.HB(8, [_words])
	if say.has("btn"):
		var b := K.P({"fill": INK, "radius": 14}, K.L(str(say.btn), f, 14, CREAM, HORIZONTAL_ALIGNMENT_CENTER), [14, 4, 14, 4])
		b.name = "UpdateGo"
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(b, say.do)
		row.add_child(K.center_v(b))
	if say.has("cross"):
		var x := K.P({"fill": Color(INK, 0.0), "radius": 14}, K.L("✕", f, 16, INK, HORIZONTAL_ALIGNMENT_CENTER), [9, 3, 9, 3])
		x.name = "UpdateCross"
		x.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(x, say.cross)
		row.add_child(K.center_v(x))
	var notch := K.safe_top(get_viewport())
	var tall := TALL * K.S + notch
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", int(notch))
	pad.add_child(row)
	_bar = K.P({"fill": ORANGE, "radius": 0}, pad, [14, 0, 8, 0])
	_bar.name = "UpdateStrip"
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bar)
	_bar.position = Vector2.ZERO
	_bar.size = Vector2(vs.x, tall)
	_room(tall)

# The app's screen starts under the bar, and everything that measures the window knows.
func _room(tall: float) -> void:
	if is_equal_approx(K.top_bar, tall):
		return
	K.top_bar = tall
	if is_instance_valid(app):
		app.offset_top = tall
	get_tree().set_group("cc_under_bar", "offset_top", tall)  # a pop-up that's open (K.full_room)
	get_tree().call_group("cc_turn_ui", "mark_dirty")

# ---------- the card ----------

# Quiet: no fight, no window open, no tour, and the app's opening picture is gone.
func _quiet(net) -> bool:
	return Time.get_ticks_msec() - _since > SETTLE * 1000 and not (net != null and net.in_fight()) \
		and not BackRule.modal_up(get_tree()) and BackRule.top(get_tree()) == null

func _look_card(net) -> void:
	var need: String = up.need()
	if is_instance_valid(_card):
		if (need != _card_for and need != "downloaded") or (net != null and net.in_fight()):
			_close(false)  # what it said is done, or a fight began: it comes back after
		elif need != _card_for:
			_open(need)
		return
	if wanted and need in ["new", "downloaded"] and _quiet(net):
		_open(need)

func _open(need: String) -> void:
	_close(true)
	_card_for = need
	var t: Dictionary = Themes.get_theme("obsidian")
	var net = _net()
	var dm: bool = net != null and str(net.role) != "" and str(net.dm_device()) == str(net.my_id())
	var title := "Update first"
	var words := "A new version of Character Companion is out. It doesn't update by itself.\n\n" + ("Until you update, your app and the players' may not agree." if dm else "Until you update, you may not see the DM's map.")
	var btn := "Update now"
	if need == "downloaded":
		title = "One more step"
		words = "Open the folder, then tap\n%s\nand Android installs it. The first time, it asks to let Files install apps: allow it." % up.file_name()
		btn = "Open the folder"
	var go_btn := K.P({"fill": ORANGE, "radius": 14}, K.L(btn, t.fb, 19, INK, HORIZONTAL_ALIGNMENT_CENTER), [16, 12, 16, 12])
	go_btn.name = "UpdateCardGo"
	K.on_tap(go_btn, func():
		_close(true)
		go())
	var no := K.P({"fill": Color(0, 0, 0, 0), "radius": 12}, K.L("Not now", t.fb, 16, t.text2, HORIZONTAL_ALIGNMENT_CENTER), [16, 8, 16, 8])
	no.name = "UpdateCardNo"
	K.on_tap(no, _close.bind(true))
	var col := K.VB(12, [K.L(title, t.fh, 25, ORANGE, HORIZONTAL_ALIGNMENT_CENTER), K.L(words, t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}), go_btn, no])
	var vs := get_viewport().get_visible_rect().size
	var p := K.P({"fill": t.bg.fill2, "radius": 20, "border": ORANGE, "bw": 2.5, "shadow": true}, col, [22, 20, 22, 12])
	p.custom_minimum_size.x = minf(vs.x - 48 * K.S, 400 * K.S)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.name = "UpdateCard"
	dim.mouse_filter = Control.MOUSE_FILTER_STOP  # a tap beside it isn't an answer
	K.full(dim)
	var mid := CenterContainer.new()
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	K.full(mid)
	mid.add_child(p)
	dim.add_child(mid)
	add_child(dim)
	BackRule.claim(dim, _close.bind(true))  # Back is Not now
	_card = dim

# done: answered, so not again until the app opens or a table is joined; else it comes back at the next quiet moment.
func _close(done: bool) -> void:
	wanted = not done
	if is_instance_valid(_card):
		_card.name = "UpdateCardWas"
		_card.hide()
		_card.queue_free()
	_card = null
	_card_for = ""

# The bar's button and the card's.
func go() -> void:
	match str(up.need()):
		"downloaded":
			if not up.open_folder():
				load("res://ui/hit_card.gd").note(get_tree(), {}, "Open your Files app → Download → %s, and tap it." % up.file_name())
		"failed":
			if int(up.fails) < 2:
				up.download()
			else:
				up.browser()
		"new", "browser":
			wanted = true  # once it's down: the card that says how to install it
			up.download()
	look()
