# The table bot: a copy of the app with no window that sits at a real table as one more device,
# driven by an agent through a file (the user, 2026-12-06: "a harness that lets you interact on
# the app so that we can do side by side testing"). It uses the same Play together code
# (core/table_net.gd) as the phones and tablets.
#   CC_TABLE_ID=bot1 CC_TABLE_CFG=<dir>/t.cfg godot --headless --path app -s res://tools/table_bot.gd -- <dir> [D&D Beyond JSON] [name]
# Commands: one per line appended to <dir>/in. What happens: <dir>/out.log, and the whole
# picture in <dir>/state.json (rewritten every second). Its files stay in <dir>.
#   find                      look for tables on the Wi-Fi (they list in state.json "found")
#   join <ip | first>         ask to join (the host taps Let in)
#   host                      open a table here (others join it)
#   letin                     host: let everyone waiting in
#   move <c> <r>              move my token (columns and rows from 0)
#   aim <token name | off>    aim at a token
#   show <me | all | off>     show arrows on every screen
#   hp | sheet                my HP | a short sheet in out.log
#   heal <n> | temp <n>       my own HP
#   rage <on | off>           an ability in play (core/effects.gd), by name: fx <name> <on|off>
#   react <name>              use a reaction offered on the last hit (out.log lists them)
#   save roll [adv|dis] | save <n>   answer the DM's call for a save (out.log says SAVE ASKED): the app
#                             rolls it, or the number from my own d20
#   DM only (the host made this device the DM, or it hosts):
#   hit <player> <dmg> <type> [from…]   send damage (the player's name or a bit of it)
#   undo <hit id | last>      give a hit back
#   tok <name> <c> <r>        move any token, or add a monster: tok "Goblin 3" 2 2 (art from the name)
#   untok <name>              take a token off
#   clearlog                  a new fight
#   fight <start|next|end>    the turn order (core/fight.gd): start it, next turn, end it
#   cond <name> <condition> <on|off> [rounds]   a condition on anyone in the fight
#   init [total]              (anyone) roll my initiative (d20 + my bonus), or give the total
#   endturn                   (anyone) end my turn
#   say <text>                a line in out.log (to mark steps)
#   leave | quit
extends SceneTree

const Net := preload("res://core/table_net.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Reactions := preload("res://core/reactions.gd")
const Effects := preload("res://core/effects.gd")
const Portraits := preload("res://core/portraits.gd")
const MP := preload("res://core/map_photo.gd")

var dir := ""
var net
var ch: Dictionary
var _read_at := 0
var _last_hit := {}
var _offered := []
var _state_at := 0
var _quit := false

func _initialize() -> void:
	_run.call_deferred()

func say(s: String) -> void:
	var line := "%s %s" % [Time.get_time_string_from_system(), s]
	print(line)
	var f := FileAccess.open(dir.path_join("out.log"), FileAccess.READ_WRITE if FileAccess.file_exists(dir.path_join("out.log")) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(line)

func _save() -> void:
	var f := FileAccess.open(dir.path_join("character.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(ch, "\t"))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: -- <dir> [D&D Beyond JSON] [name]")
		quit(1)
		return
	dir = args[0]
	DirAccess.make_dir_recursive_absolute(dir)
	if OS.get_environment("CC_TABLE_ID") == "" or OS.get_environment("CC_TABLE_CFG") == "":
		print("set CC_TABLE_ID (the bot's device id, e.g. bot1) and CC_TABLE_CFG=<dir>/t.cfg, so it never uses the app's own")
		quit(1)
		return
	Portraits.dir = dir.path_join("portraits")
	if FileAccess.file_exists(dir.path_join("character.json")):
		ch = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("character.json")))
	else:
		var src: String = args[1] if args.size() > 1 else "../samples/ddb-100000001.json"
		ch = JSON.parse_string(JSON.stringify(ImportDDB.convert(JSON.parse_string(FileAccess.get_file_as_string(src)))))
		ch["id"] = "bot-" + OS.get_environment("CC_TABLE_ID")
		ch["display"] = {"theme": "obsidian", "frame": "shield"}
		Play.long_rest(ch)  # a new bot starts rested: full HP, slots back
	if args.size() > 2:
		ch.identity["name"] = args[2].capitalize()  # "tamsin" → "Tamsin"
	ch["maps"] = ch.get("maps", [])
	_save()
	net = Net.get_net(self)
	net.maps_dir = dir.path_join("maps")
	net.ch = ch
	net.save_cb = _save
	net.changed.connect(func(): _state_at = 0)
	net.map_changed.connect(func(): _state_at = 0)
	net.combat_changed.connect(_on_log)
	net.react_came.connect(func(r): say("REACTION from %s: %s · %s" % [r.get("who", "?"), r.get("name", ""), " · ".join(r.get("lines", []))]))
	if not FileAccess.file_exists(dir.path_join("in")):
		FileAccess.open(dir.path_join("in"), FileAccess.WRITE)
	_read_at = FileAccess.get_file_as_string(dir.path_join("in")).length()  # old commands don't run again
	say("bot up: %s (device %s), commands in %s/in" % [Net.char_name(ch), Net.device_id(), dir])
	var last_status := ""
	while not _quit:
		await process_frame
		if net.status != last_status:
			last_status = net.status
			say("status: " + last_status)
		if Engine.get_process_frames() % 10 == 0:
			_commands()
			_saves_asked()
		if Time.get_ticks_msec() - _state_at > 1000:
			_state_at = Time.get_ticks_msec()
			_write_state()
	net.stop()
	for i in 20:
		await process_frame
	quit()

# The DM's call for a save (ui/save_ask.gd) or a save's roll pad open: say so once.
var _seen_saves := {}
func _saves_asked() -> void:
	for hid in net._save_pads:
		if _seen_saves.has(hid):
			continue
		_seen_saves[hid] = true
		var p = net._save_pads[hid]
		if p.get("_ab") != null:
			say("SAVE ASKED (%s): %s save%s · %s · my bonus %+d · answer: save roll [adv|dis] or save N" % [hid, str(p._ab).to_upper(), "" if p._hide else " DC %d" % p._dc, p._what, p._bonus])
		else:
			say("SAVE PAD (%s): a roll pad for a save · answer: save N" % hid)

var _seen_log := {}
func _on_log() -> void:
	for e in net.combat_log:
		var key := JSON.stringify(e)
		if _seen_log.has(key):
			continue
		_seen_log[key] = true
		say("history: " + _short(e))
		if str(e.get("k", "")) == "hit" and str(e.get("to_dev", "")) == Net.device_id() and e.has("taken") and not e.get("undone", false) and str(e.get("id", "")) != str(_last_hit.get("id", "")):
			_last_hit = e.duplicate()
			_offered = Reactions.for_hit(ch, str(e.get("type", "")), e)
			say("HIT on me: %d %s from %s · HP %s/%s · reactions: %s" % [int(e.taken), e.get("type", ""), e.get("from", "?"), e.get("hp", "?"), e.get("hp_max", "?"),
				", ".join(_offered.map(func(r): return "%s (%s)" % [r.name, r.cost])) if _offered.size() else "none"])

static func _short(e: Dictionary) -> String:
	match str(e.get("k", "")):
		"hit":
			return "[%s] %s → %s: %s %s%s%s%s" % [e.get("id", ""), e.get("from", "?"), e.get("to", "?"),
				("took %d" % int(e.taken)) if e.has("taken") else ("sent %d" % int(e.get("dmg", 0))), e.get("type", ""),
				(" (%s)" % e.note) if str(e.get("note", "")) != "" else "", (" · HP %d/%d" % [int(e.hp), int(e.hp_max)]) if e.has("hp") else "",
				" · UNDONE" if e.get("undone", false) else ((" · %d back" % int(e.back)) if e.has("back") else "")]
		"react":
			return "%s reacts: %s · %s" % [e.get("who", "?"), e.get("name", ""), e.get("result", " · ".join(e.get("lines", [])))]
		"down":
			return "%s is down" % e.get("who", "?")
		"up":
			return "%s stays up at 1 HP (the DM's call)" % e.get("who", "?")
	return JSON.stringify(e)

func _commands() -> void:
	var all := FileAccess.get_file_as_string(dir.path_join("in"))
	if all.length() <= _read_at:
		return
	var new := all.substr(_read_at)
	if not new.ends_with("\n"):
		return  # half written
	_read_at = all.length()
	for line in new.split("\n", false):
		line = line.strip_edges()
		if line != "":
			say("> " + line)
			_do(line)

func _words(line: String) -> Array:
	# Quoted names stay one word: tok "Goblin 3" 2 2
	var out := []
	var cur := ""
	var q := false
	for chr in line:
		if chr == "\"":
			q = not q
		elif chr == " " and not q:
			if cur != "":
				out.append(cur)
			cur = ""
		else:
			cur += chr
	if cur != "":
		out.append(cur)
	return out

func _rec() -> Dictionary:
	for r in ch.get("maps", []):
		if MP.map_file(r) == net.shared_file:
			return r
	return {}

func _token(name: String) -> Dictionary:
	var n := name.to_lower()
	for tk in _rec().get("tokens", []):
		if str(tk.get("name", "")).to_lower() == n:
			return tk
	for tk in _rec().get("tokens", []):
		if n in str(tk.get("name", "")).to_lower():
			return tk
	return {}

func _do(line: String) -> void:
	var w := _words(line)
	var cmd: String = w[0].to_lower()
	var a: Array = w.slice(1)
	match cmd:
		"find":
			net.look(ch, _save)
			say("looking; tables found show in state.json")
		"join":
			var ip: String = a[0] if a.size() else "first"
			if ip == "first":
				if net.found.is_empty():
					say("no table found yet: find first, wait a few seconds")
					return
				ip = str(net.found.values()[0].ip)
			net.look(ch, _save)
			net.join(ip)
		"host":
			var err: String = net.host(ch, _save)
			say(err if err != "" else "hosting: others join %s (the DM is this device until the host's Make DM)" % Net.my_address())
		"letin":
			for x in net.waiting():
				say("letting in %s (%s)" % [x.char, x.device])
				net.let_in(x.id, true)
		"move":
			net.move_mine(net.shared_file, int(a[0]), int(a[1]))
		"note":
			# A note by familiar, as typed in Ask: note dm|all|NAME TEXT (ui/note_write.gd command).
			var typed := "/all " + " ".join(a.slice(1)) if a.size() and a[0] == "all" else "/msg " + " ".join(a)
			say(load("res://ui/note_write.gd").command(self, typed))
		"aim":
			if a.is_empty() or a[0] == "off":
				net.aim_mine(net.shared_file, "")
			else:
				var tk := _token(" ".join(a))
				if tk.is_empty():
					say("no token like " + " ".join(a))
				else:
					net.aim_mine(net.shared_file, str(tk.get("id", "")))
		"show":
			var mine: Array = _rec().get("tokens", []).filter(func(x): return x.get("me", false))
			var who: String = "" if a.is_empty() or a[0] == "off" else ("all" if a[0] == "all" else (str(mine[0].get("id", "")) if mine.size() else ""))
			net.show_aims(who)
		"hp":
			var c: Dictionary = Rules.compute(ch)
			say("HP %d/%d, temp %s, effects %s" % [int(c.hitPoints.current), int(c.hitPoints.max), Play._state(ch).get("tempHp", 0), Effects.active(ch)])
		"sheet":
			var c: Dictionary = Rules.compute(ch)
			say("%s · AC %d · HP %d/%d · %s" % [Net.char_name(ch), int(c.armorClass.total), int(c.hitPoints.current), int(c.hitPoints.max), ", ".join(c.get("attacks", []).map(func(x): return "%s %s" % [x.name, x.damage]))])
		"heal":
			Play.heal(ch, int(a[0]))
			_save()
		"temp":
			Play.set_temp(ch, int(a[0]))
			_save()
		"rage", "fx":
			var name: String = "Rage" if cmd == "rage" else " ".join(a.slice(0, a.size() - 1))
			var on: bool = (a[-1] if a.size() else "on") == "on"
			if not (name in Effects.toggles(ch)):
				say("%s isn't on this sheet (it has: %s)" % [name, Effects.toggles(ch)])
				return
			var said: String = Effects.set_on(ch, name, on)
			say("%s %s %s" % [name, "on" if on else "off", said])
			_save()
		"react":
			var name := " ".join(a).to_lower()
			var r: Array = _offered.filter(func(x): return str(x.name).to_lower().begins_with(name))
			if r.is_empty():
				say("not offered: " + " ".join(a))
				return
			# The history line has no from_id (a phone gets it in the hit itself): the attacker's token by name.
			var hit := _last_hit.duplicate()
			if str(hit.get("from_id", "")) == "":
				hit["from_id"] = str(_token(str(hit.get("from", ""))).get("id", ""))
			var msg: Dictionary = Reactions.use(ch, r[0], hit)
			net.send_react(msg)
			_offered = []
			_save()
			say("used %s: %s" % [r[0].name, " · ".join(msg.get("lines", []))])
		"save":
			if net._save_pads.is_empty():
				say("no save asked")
				return
			var p = net._save_pads.values()[0]
			if a.size() and str(a[0]) == "roll" and p.get("_ab") != null:
				p._mode = {"adv": 1, "dis": 2}.get(str(a[1]) if a.size() > 1 else "", 0)
				p._roll()
			elif a.size() and str(a[0]).is_valid_int():
				p._finish({"n": int(a[0])})
			else:
				say("save roll [adv|dis] | save N")
		"hit":
			if not net.is_dm():
				say("not the DM")
				return
			var who := str(a[0]).to_lower()
			var dev := ""
			var to := ""
			for p in net.players():
				if who in str(p.get("name", "")).to_lower():
					dev = str(p.get("id", ""))
					to = str(p.name)
			if dev == "":
				say("no player like %s: %s" % [a[0], net.players().map(func(p): return p.get("name", ""))])
				return
			var from := " ".join(a.slice(3)) if a.size() > 3 else "Table bot"
			var tk := _token(from)
			var id: String = net.send_hit(dev, {"from": from, "from_id": str(tk.get("id", "")), "art": str(tk.get("art", "")), "to": to, "attack": "Test", "dmg": int(a[1]), "type": str(a[2]) if a.size() > 2 else ""})
			say("sent %s %s to %s: id %s" % [a[1], a[2] if a.size() > 2 else "", to, id])
		"undo":
			var id: String = a[0] if a.size() else "last"
			if id == "last":
				var hits: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "hit" and not e.get("undone", false))
				id = str(hits[-1].id) if hits.size() else ""
			net.fix_hit(id, -1, "Undo")
		"tok", "untok":
			var rec := _rec()
			if rec.is_empty():
				say("no shared map yet")
				return
			var toks: Array = rec.get("tokens", []).duplicate(true)
			var tk := _token(a[0])
			if cmd == "untok":
				toks = toks.filter(func(x): return str(x.get("id", "")) != str(tk.get("id", "-")))
			elif tk.is_empty():
				var art := str(a[0]).to_lower().split(" ")[0]
				toks.append({"name": a[0], "art": art, "color": "#3a8a3a", "c": int(a[1]), "r": int(a[2]), "id": Net.new_id()})
			else:
				for x in toks:
					if str(x.get("id", "")) == str(tk.get("id", "")):
						x.c = int(a[1])
						x.r = int(a[2])
			if net.role == "host":
				rec.tokens = toks
				net.tokens_changed(rec)
			else:
				net.dm_tokens(net.shared_file, toks)
		"clearlog":
			net.clear_log()
		"fight":
			var fw := str(a[0]) if a.size() else ""
			if fw == "start":
				net.fight_op({"op": "start"}, _rec().get("tokens", []))
			elif fw in ["next", "end"]:
				net.fight_op({"op": fw})
		"cond":
			var e := _entry(str(a[0]) if a.size() else "")
			if e.is_empty() or a.size() < 3:
				say("cond: who? (a name in the fight) condition on|off [rounds]")
			else:
				net.fight_op({"op": "cond", "id": str(e.id), "n": str(a[1]).capitalize(), "on": str(a[2]) == "on", "left": int(a[3]) if a.size() > 3 else -1})
		"init":
			var me: Dictionary = net.my_entry()
			if me.is_empty():
				say("init: not in the fight")
			else:
				var bonus := int(Rules.compute(ch).initiative.total)
				var d := randi_range(1, 20)
				net.fight_op({"op": "init", "id": str(me.id), "total": int(a[0]) if a.size() else d + bonus, "d": 0 if a.size() else d})
		"endturn":
			net.end_my_turn("%s ends their turn." % Net.char_name(ch))
		"say":
			pass
		"leave":
			net.stop()
		"quit":
			_quit = true
		_:
			say("unknown command: " + cmd)

# Someone in the fight by (a bit of) their name.
func _entry(name: String) -> Dictionary:
	for e in net.fight.get("list", []):
		if name != "" and str(e.get("name", "")).to_lower().contains(name.to_lower()):
			return e
	return {}

func _write_state() -> void:
	var c: Dictionary = Rules.compute(ch)
	var st := {"name": Net.char_name(ch), "device": Net.device_id(), "role": net.role, "status": net.status, "dm": net.is_dm(),
		"hp": "%d/%d" % [int(c.hitPoints.current), int(c.hitPoints.max)], "temp": Play._state(ch).get("tempHp", 0), "effects": Effects.active(ch),
		"found": net.found.values().map(func(x): return {"name": x.get("name", ""), "ip": x.get("ip", ""), "players": x.get("players", 0)}),
		"waiting": net.waiting().map(func(x): return x.get("char", "")),
		"xp": int(net.ch.get("identity", {}).get("xp", 0)) if net.ch.get("identity") is Dictionary and net.ch.identity.get("xp") != null else 0,
		"coins": net.ch.get("currency", {}),
		"notes": net.notes.map(func(x): return "%s%s → %s: %s" % ["(copy) " if x.get("copy", false) else "", str(x.get("from", "")), str(x.get("to_name", x.get("to", ""))), str(x.get("text", ""))]),
		"players": net.players(), "map": net.shared_file,
		"tokens": _rec().get("tokens", []).map(func(x): return {"name": x.get("name", ""), "c": x.get("c", 0), "r": x.get("r", 0), "id": x.get("id", ""), "me": x.get("me", false), "target": x.get("target", "")}),
		"history": net.combat_log.slice(maxi(0, net.combat_log.size() - 8)),
		"fight": net.fight, "my_turn": net.is_my_turn()}
	var f := FileAccess.open(dir.path_join("state.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(st, "\t"))
