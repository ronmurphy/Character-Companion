# A small screen on the table, sent by the DM (the user's pick A, 2026-12-25: mockups/shots/app/display-options.jpg):
# whose turn it is, a message, a big moment, the clock. The user's is a Pico 2 W with a touch screen
# (Pi2w/display.py), but what's sent is plain words, so anything that listens can use it (a light that
# glows in the colour of whoever's turn it is).
#
# Finding it: the DM's device asks by UDP broadcast on PORT ({"app": "charcompanion-display", "ask": true}); a
# display answers it directly ({"app", "name"}). Then TCP on the same PORT, one JSON message a line:
#   display → app: {"hello": "display", "name", "pics": {"now": 156, "next": 26}}: the size, in dots, of each
#                  place for a token's picture (none: it gets no pictures); {"pong": 1}; {"again": 1}: the page once more
#   app → display: {"show": "turns", "round", "now": who, "next": [who, who, who]}
#                  {"show": "message", "title", "text"}
#                  {"show": "moment", "what": "nat20" | "down", "who": who}
#                  {"show": "clock", "title", "under", "who": [who…]}
#                  who: {"name", "color": "#rrggbb", "letter"}
#                  {"time": [year, month, day, hour, minute, second]}: local, so it needs no internet
#                  {"pic": {"at": "now" | "next0" | "who0"…, "y": first row, "w", "h": the whole picture's, "px", "last"}}
#                      px: rows of RGB565, high byte first, base64; SEE_THROUGH is no colour (the circle's corners)
#                  {"look": {"bg", "card", "accent", "text", "dim", "bad"}}: the DM's theme, "#rrggbb" each, before the page
#                  {"ping": 1}, every few seconds
# Only letters a small font has (plain()). Only what every player may see: a creature the DM hides, or one in
# the fog or the dark, is a "?" (the display is read by the whole table).
# On the DM's device alone; nothing leaves the Wi-Fi.
extends Node

const DmDock := preload("res://ui/dm_dock.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const APP := "charcompanion-display"
static var _shift: int = int(OS.get_environment("CC_TABLE_PORTS")) if OS.get_environment("CC_TABLE_PORTS").is_valid_int() else 0
static var PORT: int = 47240 + _shift
const SEE_THROUGH := 0xF81F
const ROWS := 4  # a picture goes a few rows a line: a small board has little memory
const TEXT_MAX := 120
const READY := ["Roll initiative!", "Short rest", "Break, 10 min", "Who's hungry?"]
const READY_MAX := 12
const MOMENT_MS := 6000
const QUIET_MS := 12000
const PING_MS := 4000
const TRY_MS := 4000
const SIDE_MAX := 200

signal changed  # found, lost, or it shows something else: the panel draws itself again

var net  # core/table_net.gd: this node is its child
var on := false
var state := "off"  # "off" | "looking" | "on"
var shown := {}  # what the display shows now (the panel's small copy of it)
var display_name := ""
var address := ""  # typed in the panel, when the Wi-Fi doesn't pass the question on ("" = ask)
var base := "turns"  # "turns" (the clock when there's no fight) or "clock"
var message := {}  # {text, until (ticks ms, 0 = till another tap)}
var last_text := ""
var eager := false  # the panel is open: it looks often (else, after a minute of not finding one, now and then)
var minutes := 1  # how long a message stays (0 = till another tap)

var _moments: Array = []  # {what, who, until}
var _udp: PacketPeerUDP
var _tcp: StreamPeerTCP
var _in := PackedByteArray()
var _first: Array = []  # whole lines that go before the page (the time, the colours, a ping)
var _lines: Array = []  # the page's, and its pictures': another page drops the ones waiting
var _going := PackedByteArray()  # the rest of the one under way: never cut short
var _hello := {}
var _asked := -100000
var _heard := 0
var _pinged := 0
var _began := 0
var _since := 0  # when it started looking
var _sent := ""
var _sent_colors := ""
var _dirty := true
var _looked := 0
var _told := {}  # history lines already looked at: id → went down
var _pic_memo := {}

static func get_it(n: Node) -> Node:
	var have = n.get_node_or_null("TableDisplay")
	if have == null:
		have = load("res://core/table_display.gd").new()
		have.name = "TableDisplay"
		have.net = n
		n.add_child(have)
	return have

func _ready() -> void:
	base = "clock" if DmDock.pref("display_base", "turns") == "clock" else "turns"
	address = DmDock.pref("display_address", "")
	minutes = int(DmDock.pref("display_minutes", "1"))
	for s in [net.fight_changed, net.map_changed, net.changed]:
		s.connect(_mark)
	net.combat_changed.connect(_history)
	_history(true)

func _mark() -> void:
	_dirty = true

# ---------- the DM's buttons ----------

func turn_on() -> void:
	if on:
		return
	on = true
	state = "looking"
	_since = Time.get_ticks_msec()
	_asked = -100000
	_mark()
	changed.emit()

func turn_off() -> void:
	on = false
	_close()
	state = "off"
	changed.emit()

# The panel's "Turn it off": it stays off next time too (one that was found comes on by itself).
func put_away() -> void:
	DmDock.set_pref("display_on", "")
	turn_off()

# The DM's map opened: a display used before is looked for again.
static func again(n: Node) -> void:
	if DmDock.pref("display_on", "") == "1" and n != null:
		var d = get_it(n)
		if not d.on and d.allowed():
			d.turn_on()

func show_base(what: String) -> void:
	base = "clock" if what == "clock" else "turns"
	DmDock.set_pref("display_base", base)
	message = {}
	_moments.clear()
	_look()

func show_message(text: String) -> void:
	text = text.strip_edges().substr(0, TEXT_MAX)
	if text == "":
		return
	last_text = text
	message = {"text": text, "until": Time.get_ticks_msec() + minutes * 60000 if minutes > 0 else 0}
	_moments.clear()
	_look()

func set_minutes(n: int) -> void:
	minutes = n
	DmDock.set_pref("display_minutes", str(n))
	if not message.is_empty():
		message.until = Time.get_ticks_msec() + n * 60000 if n > 0 else 0
	changed.emit()

func set_address(a: String) -> void:
	address = a.strip_edges()
	DmDock.set_pref("display_address", address)
	if on:
		_close()
		state = "looking"
		_asked = -100000
	changed.emit()

# "turns", "message" or "clock": the button lit in the panel.
func mode() -> String:
	return "message" if not message.is_empty() else base

static func ready_ones() -> Array:
	var kept: String = DmDock.pref("display_ready", "")
	var j = JSON.parse_string(kept) if kept != "" else null
	return j.filter(func(x): return x is String and x != "").slice(0, READY_MAX) if j is Array else READY.duplicate()

static func set_ready_ones(list: Array) -> void:
	DmDock.set_pref("display_ready", JSON.stringify(list.slice(0, READY_MAX)))

static func by_itself(what: String) -> bool:
	return DmDock.pref("display_" + what, "1") == "1"

static func set_by_itself(what: String, yes: bool) -> void:
	DmDock.set_pref("display_" + what, "1" if yes else "0")

# ---------- what it shows ----------

func _look() -> void:
	_dirty = false
	_looked = Time.get_ticks_msec()
	var now := frame()
	var s := JSON.stringify(now)
	if s != JSON.stringify(shown):
		shown = now
		changed.emit()
	var col := JSON.stringify(colors())
	if state == "on" and (s != _sent or col != _sent_colors):
		if col != _sent_colors:
			_sent_colors = col
			_tell({"look": colors()})
		_sent = s
		_lines.clear()  # (the pictures of what it showed before)
		_say(now)
		_send_pics(now)

# The DM's theme, for the display (and the panel's small copy of it).
func colors() -> Dictionary:
	var t: Dictionary = net._my_theme()
	var out := {}
	for x in [["bg", t.bg.fill], ["card", t.bg.fill2], ["accent", t.accent], ["text", t.text], ["dim", t.text2], ["bad", t.danger]]:
		out[x[0]] = "#" + Color(x[1]).to_html(false)
	return out

func frame() -> Dictionary:
	var t := Time.get_ticks_msec()
	while _moments.size() and t > int(_moments[0].until):
		_moments.pop_front()
	if _moments.size():
		return {"show": "moment", "what": _moments[0].what, "who": _moments[0].who}
	if not message.is_empty() and int(message.until) > 0 and t > int(message.until):
		message = {}
	if not message.is_empty():
		return {"show": "message", "title": "The DM says", "text": plain(str(message.text))}
	var turns := _turns() if base == "turns" else {}
	return turns if not turns.is_empty() else _clock()

func _turns() -> Dictionary:
	if net.role == "" or not net.in_fight():
		return {}
	var f: Dictionary = net.fight
	var list: Array = f.get("list", []) if f.get("list") is Array else []
	var cur := -1
	for i in list.size():
		if str(list[i].get("id", "")) == str(f.get("cur", "")):
			cur = i
	if cur < 0 or int(f.get("round", 0)) < 1:
		return {}  # initiative still being rolled, or the moves between the rounds
	var gone: Array = net._down_ids()
	var hid := _hidden()
	var next := []
	for i in range(1, list.size()):
		var e: Dictionary = list[(cur + i) % list.size()]
		if e.get("init") != null and not (str(e.get("id", "")) in gone) and next.size() < 3:
			next.append(_who(e, hid))
	return {"show": "turns", "round": int(f.round), "now": _who(list[cur], hid), "next": next}

func _clock() -> Dictionary:
	var out := {"show": "clock", "title": "", "under": "", "who": []}
	if net.role == "":
		return out
	out.title = plain(str(net.table_name))
	out.under = plain(str(net.host_rec().get("name", "")))
	for p in net.players():
		if p.get("dm", false) != true and str(p.get("id", "")) != str(net.dm_device()) and out.who.size() < 6:
			out.who.append(_player(str(p.id), str(p.get("name", "?"))))
	return out

# What the players don't see on the map now: with no darkvision, as the display is everyone's.
func _hidden() -> Dictionary:
	return MapShade.hidden_ids(net.host_rec(), false, 0)

func _who(e: Dictionary, hid := {}) -> Dictionary:
	var id := str(e.get("id", ""))
	if str(e.get("dev", "")) == "" and hid.has(id):
		return {"name": "?", "color": "#3a3f4c", "letter": "?"}
	var tk: Dictionary = net.table_token(id)
	if tk.get("hide", false) == true:
		return {"name": "?", "color": "#3a3f4c", "letter": "?"}
	var nm := plain(str(net.turn_name(e, true)))
	var out := {"name": nm, "color": _hex(str(e.get("color", ""))), "letter": nm.substr(0, 1).to_upper()}
	if str(e.get("dev", "")) != "":
		out["dev"] = str(e.dev)
	elif str(e.get("art", "")) != "":
		out["art"] = str(e.art)
	return out

func _player(dev: String, name: String) -> Dictionary:
	var col := ""
	for tk in net.table_tokens():
		if tk is Dictionary and dev != "" and (str(tk.get("owner", "")) == dev or (tk.get("me", false) == true and dev == str(net.device_id()))):
			col = str(tk.get("color", ""))
	var nm := plain(name)
	return {"name": nm, "color": _hex(col), "letter": nm.substr(0, 1).to_upper(), "dev": dev}

static func _hex(c: String) -> String:
	return "#" + Color(c).to_html(false) if c != "" and Color.html_is_valid(c) else "#6e788c"

# ---------- the big moments, from the table's history ----------

func _history(first := false) -> void:
	for e in net.combat_log.slice(-12):
		if not (e is Dictionary):
			continue
		var id := str(e.get("id", ""))
		var down: bool = str(e.get("k", "")) == "hit" and e.get("down", false) == true and str(e.get("to_dev", "")) != "" and e.get("undone", false) != true
		var fresh: bool = not _told.has(id)
		var fell: bool = down and _told.get(id, false) != true
		_told[id] = down
		if first or not on or e.get("dm_only", false) == true or (fresh and net.line_age(e) > 60.0):
			continue
		if fresh and by_itself("nat20") and _natural(e):
			_moment("nat20", _player(str(e.get("dev", "")), str(e.get("from", e.get("who", "?")))))
		if fell and by_itself("down"):
			_moment("down", _player(str(e.to_dev), str(e.get("to", "?"))))
	_mark()

# A player's own d20 that came up 20 (not the DM's: those dice are the DM's alone).
func _natural(e: Dictionary) -> bool:
	var dev := str(e.get("dev", ""))
	if dev == "" or dev == str(net.dm_device()) or e.get("undone", false) == true or not (e.get("rolls") is Array):
		return false
	return e.rolls.any(func(r): return r is Dictionary and r.get("dm", false) != true and (int(r.get("d", 0)) == 20 or str(r.get("t", "")).contains("natural 20")))

func _moment(what: String, who: Dictionary) -> void:
	var from: int = maxi(Time.get_ticks_msec(), int(_moments[-1].until) if _moments.size() else 0)
	_moments.append({"what": what, "who": who, "until": from + MOMENT_MS})
	if _moments.size() > 3:
		_moments.pop_front()

# ---------- the pictures ----------

func _places(f: Dictionary) -> Array:
	match str(f.get("show", "")):
		"turns":
			var out := [["now", f.now]]
			for i in f.next.size():
				out.append(["next%d" % i, f.next[i]])
			return out
		"moment":
			return [["now", f.who]]
		"clock":
			var who := []
			for i in f.who.size():
				who.append(["who%d" % i, f.who[i]])
			return who
	return []

func texture_of(w: Dictionary) -> Texture2D:
	if str(w.get("art", "")) != "":
		return load("res://ui/map_view.gd").monster_pic(str(w.art))
	if str(w.get("dev", "")) == "":
		return null
	if str(w.dev) == str(net.device_id()) and not net.ch.is_empty():
		return load("res://core/portraits.gd").texture(str(net.ch.get("id", "")))
	return net.pic_texture(str(w.dev))

func _send_pics(f: Dictionary) -> void:
	var sizes: Dictionary = _hello.get("pics", {}) if _hello.get("pics") is Dictionary else {}
	for p in _places(f):
		var side := clampi(int(sizes.get(str(p[0]).rstrip("0123456789"), 0)), 0, SIDE_MAX)
		var tex := texture_of(p[1]) if side > 0 else null
		if tex == null:
			continue
		var key := [str(p[1].get("art", "")), str(p[1].get("dev", "")), side, tex.get_rid()].hash()
		if not _pic_memo.has(key):
			if _pic_memo.size() > 40:
				_pic_memo.clear()
			_pic_memo[key] = pic_bytes(tex.get_image(), side)
		var all: PackedByteArray = _pic_memo[key]
		if all.is_empty():
			continue
		for y in range(0, side, ROWS):
			_say({"pic": {"at": p[0], "y": y, "w": side, "h": side, "px": Marshalls.raw_to_base64(all.slice(y * side * 2, mini(y + ROWS, side) * side * 2)), "last": y + ROWS >= side}})

# A token's picture as a round of side × side dots, two bytes each (RGB565, the high byte first: how
# these screens take them), cut as the turn order's faces are.
static func pic_bytes(img: Image, side: int) -> PackedByteArray:
	if img == null or img.is_empty():
		return PackedByteArray()
	img = img.duplicate()
	if img.is_compressed() and img.decompress() != OK:
		return PackedByteArray()
	img.clear_mipmaps()
	var s := mini(img.get_width(), img.get_height())
	img = img.get_region(Rect2i((img.get_width() - s) / 2, int((img.get_height() - s) * 0.25), s, s))
	img.convert(Image.FORMAT_RGBA8)
	img.resize(side, side, Image.INTERPOLATE_LANCZOS)
	var src := img.get_data()
	var out := PackedByteArray()
	out.resize(side * side * 2)
	var mid := (side - 1) / 2.0
	var far := side * side / 4.0
	var i := 0
	for y in side:
		for x in side:
			var c := SEE_THROUGH
			if (x - mid) * (x - mid) + (y - mid) * (y - mid) <= far:
				var a := src[i * 4 + 3]  # on the dark back of a token
				var r := (src[i * 4] * a + 30 * (255 - a)) / 255
				var g := (src[i * 4 + 1] * a + 30 * (255 - a)) / 255
				var b := (src[i * 4 + 2] * a + 44 * (255 - a)) / 255
				c = (r >> 3) << 11 | (g >> 2) << 5 | (b >> 3)
				if c == SEE_THROUGH:
					c = 0xF81E
			out[i * 2] = c >> 8
			out[i * 2 + 1] = c & 0xFF
			i += 1
	return out

const FOLD := {"àáâãäåā": "a", "ÀÁÂÃÄÅ": "A", "çć": "c", "Ç": "C", "èéêëē": "e", "ÈÉÊË": "E", "ìíîïī": "i", "ÌÍÎÏ": "I", "ñ": "n", "Ñ": "N", "òóôõöøō": "o",
	"ÒÓÔÕÖØ": "O", "ùúûüū": "u", "ÙÚÛÜ": "U", "ýÿ": "y", "Ý": "Y", "æ": "ae", "Æ": "Ae", "œ": "oe", "ß": "ss", "ð": "d", "þ": "th", "‘’ʼ": "'", "“”": "\"", "–—−": "-", "…": "...", "·•": "-", "×": "x"}

# Words in the letters a small screen's font has (32–126): é is e; an emoji goes.
static func plain(s: String) -> String:
	var out := ""
	for ch_ in s:
		var n := ch_.unicode_at(0)
		if n == 10 or (n >= 32 and n < 127):
			out += ch_
			continue
		for k in FOLD:
			if k.contains(ch_):
				out += FOLD[k]
				break
	return out.strip_edges()

# ---------- the Wi-Fi ----------

func _say(m: Dictionary) -> void:
	var clean := m
	if m.has("show"):  # which device or picture a token is, is the app's own business
		clean = m.duplicate(true)
		for p in _places(clean):
			p[1].erase("dev")
			p[1].erase("art")
	_lines.append((JSON.stringify(clean) + "\n").to_utf8_buffer())

func _tell(m: Dictionary) -> void:
	_first.append((JSON.stringify(m) + "\n").to_utf8_buffer())

func _tell_time() -> void:
	var d := Time.get_datetime_dict_from_system()
	_tell({"time": [d.year, d.month, d.day, d.hour, d.minute, d.second]})

func _close() -> void:
	if _tcp != null:
		_tcp.disconnect_from_host()
	_tcp = null
	if _udp != null:
		_udp.close()
	_udp = null
	_lines.clear()
	_first.clear()
	_going = PackedByteArray()
	_in = PackedByteArray()
	_hello = {}
	_sent = ""
	_sent_colors = ""
	display_name = ""

func _exit_tree() -> void:
	_close()

# The DM's: at a table whoever is the DM; at home, a DM's own maps.
func allowed() -> bool:
	return net.is_dm() if net.role != "" else load("res://core/table_net.gd").is_dm_profile(net.ch)

func _process(_d: float) -> void:
	if not on:
		return
	if not allowed():
		turn_off()  # someone else is the DM now
		return
	var now := Time.get_ticks_msec()
	if _tcp != null:
		_talk(now)
	else:
		_ask(now)
	if (_dirty and now - _looked > 100) or now - _looked > 1000:
		_look()

func _ask(now: int) -> void:
	var slow := 1 if eager or now - _since < 60000 else 6
	if address != "":
		if now - _asked > TRY_MS * slow:
			_asked = now
			_open(address, now)
		return
	if _udp == null:
		_udp = PacketPeerUDP.new()
		_udp.set_broadcast_enabled(true)
		# The port the table's answers come to (core/table_net.gd ANSWER_PORT): a computer's firewall that lets
		# those in lets this in too (the user's laptop, 2026-12-25: on any other port, no answer to a broadcast).
		if _udp.bind(load("res://core/table_net.gd").ANSWER_PORT) != OK and _udp.bind(0) != OK:
			_udp = null
			return
	if now - _asked > 1500 * slow:
		_asked = now
		var to := OS.get_environment("CC_TABLE_ASK")  # (tests)
		_udp.set_dest_address(to if to != "" else "255.255.255.255", PORT)
		_udp.put_packet(JSON.stringify({"app": APP, "ask": true}).to_utf8_buffer())
	while _udp != null and _udp.get_available_packet_count() > 0:
		var a = JSON.parse_string(_udp.get_packet().get_string_from_utf8())
		if a is Dictionary and a.get("app") == APP and not a.has("ask"):
			_open(_udp.get_packet_ip(), now)

func _open(ip: String, now: int) -> void:
	var tcp := StreamPeerTCP.new()
	if tcp.connect_to_host(ip, PORT) != OK:
		return
	_tcp = tcp
	_began = now
	_heard = now
	if _udp != null:
		_udp.close()
	_udp = null

func _lost() -> void:
	_close()
	state = "looking"
	_since = Time.get_ticks_msec()
	_asked = _since
	changed.emit()

func _talk(now: int) -> void:
	_tcp.poll()
	var st := _tcp.get_status()
	if st == StreamPeerTCP.STATUS_CONNECTING:
		if now - _began > TRY_MS:
			_lost()
		return
	if st != StreamPeerTCP.STATUS_CONNECTED or now - _heard > QUIET_MS:
		_lost()
		return
	var n := _tcp.get_available_bytes()
	if n > 0:
		_heard = now
		_in.append_array(_tcp.get_partial_data(mini(n, 4096))[1])
		var end := _in.find(10)
		while end >= 0:
			_came(JSON.parse_string(_in.slice(0, end).get_string_from_utf8()), now)
			_in = _in.slice(end + 1)
			end = _in.find(10)
		if _in.size() > 8192:
			_lost()  # not a display
			return
	if state == "on" and now - _pinged > PING_MS:
		_pinged = now
		_tell({"ping": 1})
	var left := 16384
	while left > 0:
		if _going.is_empty():
			if _first.is_empty() and _lines.is_empty():
				return
			_going = _first.pop_front() if _first.size() else _lines.pop_front()
		var put := _tcp.put_partial_data(_going)
		if put[0] != OK:
			_lost()
			return
		if int(put[1]) == 0:
			return
		_going = _going.slice(int(put[1]))
		left -= int(put[1])

func _came(m, now: int) -> void:
	if not (m is Dictionary):
		return
	if state == "on" and m.has("again"):
		_sent = ""  # it showed something of its own (a tap: the last message): the page once more
		_look()
	if not m.has("hello") or state == "on":
		return
	_hello = m
	display_name = str(m.get("name", "The display")).substr(0, 40)
	state = "on"
	DmDock.set_pref("display_on", "1")
	_pinged = now
	_sent = ""
	_tell_time()
	_look()
	changed.emit()
