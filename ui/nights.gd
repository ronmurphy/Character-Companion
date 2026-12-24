# The saved nights (the user's pick, 2026-12-24, mockups/shots/app/night-record-options.jpg): whether this
# device keeps its own copy of the night, the nights it has, and Send, which puts one in the character's
# folder on the player's own computer, through Plasma LLM (the group's weekly comic is drawn from them).
# The files themselves are core/play_history.gd's. Never through a prompt: Plasma LLM saves the files,
# no agent reads them.
extends Control

const K := preload("res://ui/kit.gd")
const PlayHistory := preload("res://core/play_history.gd")
const AgentPrefs := preload("res://core/agent_prefs.gd")
const MOST := 12
const FOLDER := "Nights"

static var sending := ""  # the night on its way, "" for none (it goes on when the card closes)
static var said := {}  # night → how its sending stands, in words

var t: Dictionary
var net
var ch: Dictionary
var _list: VBoxContainer
var _all = null  # the nights as read when it opened: reading a dozen takes most of a second, and a sending refreshes the words often
var _skipped := []
var _seen := ""

static func open(tree: SceneTree, theme: Dictionary, table, who: Dictionary) -> Control:
	var old := tree.root.get_node_or_null("NightsCard")
	if old != null:
		old.name = "NightsCardGone"
		old.queue_free()
	var c = load("res://ui/nights.gd").new()
	c.t = theme
	c.net = table
	c.ch = who
	c.name = "NightsCard"
	tree.root.add_child(c)
	return c

# "Saved nights", a row of the table's card and of Play together (ui/map_view.gd, ui/table_map.gd,
# ui/table_button.gd).
static func row(theme: Dictionary, table, who: Dictionary, fn: Callable) -> Control:
	var on: bool = table.history != null and str(table.history.path) != ""
	var sub := "This one is being saved as you play" if on else ("This device keeps a copy at the next table" if PlayHistory.night_on() or table.is_dm_profile(who) else "Keep a copy of the game, for the group's comic")
	var p := K.P({"fill": Color(theme.accent, 0.05), "radius": 10, "border": Color(theme.accent, 0.25), "bw": 1.0},
		K.HB(8, [K.expand(K.VB(0, [K.L("Saved nights", theme.fb, 15, theme.text), K.L(sub, theme.fb, 12, theme.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(K.icon("chevron", theme.accent, 14))]), [10, 8, 10, 8])
	p.name = "NightsRow"
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, close)
	load("res://ui/back_rule.gd").claim(self, close)  # the phone's Back too
	_list = K.VB(8)
	var room := get_viewport_rect().size
	var sc := ScrollContainer.new()
	sc.name = "Scroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)
	var v := K.VB(10, [K.HB(8, [K.expand(K.center_v(K.L("Saved nights", t.fh, 20, t.accent))), _btn("Close", false, close, "CloseNights")]), sc])
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true}, v, [16, 12, 12, 14])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.custom_minimum_size.x = minf(room.x - 24 * K.S, 480 * K.S)
	var center := CenterContainer.new()
	K.full(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	add_child(center)
	_fill()
	# As tall as its rows, up to the screen.
	var fit := func():
		sc.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, get_viewport_rect().size.y - 130 * K.S)
	_list.minimum_size_changed.connect(fit)
	fit.call_deferred()

func _process(_d: float) -> void:
	if JSON.stringify([sending, said]) != _seen:
		_fill()  # a night's sending moved on

# Hosting, or the DM: this device keeps the night by itself (the DM's ask, 2026-12-08).
func _keeps() -> bool:
	return net != null and (net.role == "host" or (net.role == "guest" and net.is_dm()) or (net.role == "" and net.is_dm_profile(ch)))

func _now() -> String:
	return str(net.history.path) if net != null and net.history != null else ""

func _fill() -> void:
	_seen = JSON.stringify([sending, said])
	for c in _list.get_children():
		c.name = "Gone%d" % c.get_instance_id()
		c.queue_free()
	_list.add_child(_keep_row())
	if _all == null:
		_skipped = []
		_all = PlayHistory.nights(MOST, _now(), _skipped)
	var all: Array = _all
	var skipped: Array = _skipped
	if all.is_empty():
		_list.add_child(_words("No nights yet. A copy starts by itself at the next table%s." % ("" if _keeps() else ", once the switch is on")))
	for n in all:
		_list.add_child(_night(n))
	var foot := []
	if all.size():
		foot.append("They're in %s." % folder(str(all[0].file)))
	if skipped.size():
		foot.append("%d shorter than 2 minutes %s listed." % [skipped.size(), "isn't" if skipped.size() == 1 else "aren't"])
	if foot.size():
		_list.add_child(_words(" ".join(foot)))
	if all.size() and not OS.has_feature("mobile"):
		_list.add_child(K.HB(8, [_btn("Open the folder", false, func(): OS.shell_open(str(all[0].file).get_base_dir()), "OpenNights"), K.expand(K.gap(0))]))

# "Documents/Companion", or on an Android that keeps no files of the app's in Documents "the app's history folder".
static func folder(file: String) -> String:
	return "the app's history folder" if file.begins_with(PlayHistory.own_dir()) else PlayHistory.shown(file).get_base_dir()

func _words(text: String) -> Label:
	return K.L(text, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _keep_row() -> Control:
	var by_itself := _keeps()
	var on := by_itself or PlayHistory.night_on()
	var sub := "You're running this table, so this device keeps everything: secret rolls and hit points too." if by_itself else \
		"Every roll, hit and heart, and the map, for the group's comic. Only what you may see: no secret rolls, no monster's hit points."
	var row := K.HB(10, [K.expand(K.VB(2, [K.L("Keep a copy of the night", t.fb, 15, t.text), _words(sub)]))])
	if not by_itself:
		row.add_child(K.center_v(load("res://ui/combat_log.gd")._switch(t, on)))
	var p := K.P({"fill": Color(t.accent, 0.08), "radius": 11, "border": Color(t.accent, 0.35), "bw": 1.0}, row, [12, 8, 12, 9])
	p.name = "KeepNight"
	if not by_itself:
		K.on_tap(p, func():
			PlayHistory.set_night(not on)
			_all = null  # this table's own may begin or end
			_fill())
		p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# "Fri, Dec 25 · 7:30 pm" from "2026-12-25T19:30:00".
static func when(at: String) -> String:
	var d := Time.get_datetime_dict_from_datetime_string(at, true)
	if at == "" or int(d.get("month", 0)) == 0:
		return "A night"
	var h := int(d.hour)
	return "%s, %s %d · %d:%02d %s" % [["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][int(d.weekday)], ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][int(d.month) - 1],
		int(d.day), 12 if h % 12 == 0 else h % 12, int(d.minute), "am" if h < 12 else "pm"]

# "3 h 12 min", "44 min", "under a minute".
static func long(secs: float) -> String:
	var m := int(secs / 60.0)
	if m < 1:
		return "under a minute"
	return "%d min" % m if m < 60 else "%d h %02d min" % [m / 60, m % 60]

func _night(n: Dictionary) -> Control:
	var file := str(n.file)
	var live := file == _now()
	var hearts := int(n.hearts)
	var facts := [long(float(n.secs)), "%.1f MB" % maxf(0.1, float(n.bytes) / 1048576.0), "the DM's copy" if str(n.eyes) == "dm" else "a player's copy"]
	if live:
		facts.push_front("being saved now")
	var v := K.VB(1, [K.L(when(str(n.at)), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}), K.L(str(n.table), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}), _words(" · ".join(facts))])
	if str(said.get(file, "")) != "":
		var s := K.L(str(said[file]), t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		s.name = "Said"
		v.add_child(s)
	var row := K.HB(10, [K.expand(v)])
	if hearts > 0:
		row.add_child(K.center_v(K.HB(4, [K.center_v(K.glyph("hp", load("res://ui/moments.gd").COL, 15, 0.86)), K.L(str(hearts), t.fb, 14, t.text)])))
	if can_send() and sending == "":
		row.add_child(K.center_v(_btn("Send", true, func(): send(get_tree(), net, ch, file), "SendNight")))
	var p := K.P({"fill": Color(t.text, 0.04), "radius": 11, "border": Color(t.accent, 0.25), "bw": 1.0}, row, [12, 7, 10, 8])
	p.name = "Night"
	return p

func _btn(text: String, main: bool, fn: Callable, nm: String) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if main else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.55), "bw": 1.0},
		K.L(text, t.fb, 14, t.bg.fill2 if main else t.text, HORIZONTAL_ALIGNMENT_CENTER), [14, 7, 14, 7])
	p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# ---------- to the player's own computer ----------

# Only a phone or tablet whose agent runs on the player's computer (the agent settings' "Through my
# computer") has somewhere to send them; anyone else finds the files in the folder the card names.
static func can_send() -> bool:
	return str(AgentPrefs.value("kind", "")) == "relay" and str(AgentPrefs.value("relay_host", "")).strip_edges() != ""

# The link of the character's desk, connected; [link, ""] or [null, why]. (Tests give their own.)
static var link_for := func(who: Dictionary, tree: SceneTree):
	return load("res://core/agent_link.gd").for_desk(load("res://core/agent_desk.gd").for_character(who), tree)

static var wait_ms := 180000  # one file's time to get there

# One night to Nights/ in the character's folder on the computer: the pictures first, the night last.
# Sending it again writes over the last copy.
static func send(tree: SceneTree, table, who: Dictionary, file: String) -> void:
	if sending != "":
		return
	sending = file
	said[file] = "Finding your computer…"
	var err := ""
	var link = link_for.call(who, tree)
	if link == null:
		err = "No computer is set up in the agent settings."
	elif link.state not in ["ready", "busy"]:
		link.start()
		var t0 := Time.get_ticks_msec()
		while is_instance_valid(link) and link.state == "connecting" and Time.get_ticks_msec() - t0 < 30000:
			await tree.process_frame
		if not is_instance_valid(link) or link.state not in ["ready", "busy"]:
			err = str(link.error) if is_instance_valid(link) and str(link.error) != "" else "Your computer didn't answer. Is Plasma LLM open there?"
	var files := PlayHistory.parts(file)
	for i in files.size():
		if err != "":
			break
		said[file] = "Sending %d of %d…" % [i + 1, files.size()]
		var bytes := FileAccess.get_file_as_bytes(files[i])
		if bytes.is_empty():
			err = "%s couldn't be read." % str(files[i]).get_file()
			break
		var res := []
		link.put_file(FOLDER + "/" + str(files[i]).get_file(), bytes, func(e: String): res.append(e))
		var t1 := Time.get_ticks_msec()
		while res.is_empty() and is_instance_valid(link) and link.state in ["ready", "busy"] and Time.get_ticks_msec() - t1 < wait_ms:
			await tree.process_frame
		if res.is_empty():
			err = "Your computer took too long. Try again?" if is_instance_valid(link) and link.state in ["ready", "busy"] else "The link to your computer closed."
		elif str(res[0]) != "":
			err = str(res[0])
	said[file] = "On your computer, in the character's folder, in %s." % FOLDER if err == "" else "Not sent. " + err
	sending = ""
	if is_instance_valid(table):
		table.say("night", "The night is on your computer." if err == "" else "The night wasn't sent: " + err, 4)

func close() -> void:
	name = "NightsCardGone"
	queue_free()
