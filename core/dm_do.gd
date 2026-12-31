# What the DM's wizard does at the table: its one tool, `do`, takes a list of steps (the user,
# 2026-12-22: "the purpose of the wizard for the DM is be able to do honestly anything that the DM
# can do"). One tool with steps, not a tool for each action (about 40): a small free model does
# worse with a long list, and only the steps of Prep, Play or a fight are named to it.
#
# The steps become a plan (the user's pick, mockups/shots/app/dm-wizard-power-options.jpg A: "the
# Plan as a check list is a smart idea ... the permissions is in there, just as a list of things to
# do"): the DM leaves out what they don't want, then one tap does the rest and one Undo takes it
# back. With "Wizard asks before doing" off (the map's •••) the steps are done at once, shown the
# same way; but an answer that read a web page still shows its plan, so words hidden in a page can't
# act at the table by themselves.
#
# Every step goes the way the DM's own tap would (ui/map_view.gd, core/table_net.gd), so the rules,
# the history and the players' screens follow as always. The DM's desk only: core/agent_tools.gd
# `run` never reaches this for a player. Its plans are kept with the desk's other questions
# (core/agent_desk.gd proposals, `plan` true); the card is ui/ask_chat.gd _plan_card.
extends RefCounted

const U := preload("res://core/util.gd")
const MP := preload("res://core/map_photo.gd")
const MapPrep := preload("res://core/map_prep.gd")
const Monsters := preload("res://core/monsters.gd")
const Fight := preload("res://core/fight.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Walls := preload("res://core/walls.gd")
const Play := preload("res://core/play.gd")
const MonsterNames := preload("res://core/monster_names.gd")
const Clock := preload("res://core/clock.gd")

const MOST := 20  # steps in one plan
const MOST_NEW := 20  # monsters in one step
const ASKS := "wizard_asks"  # the DM's switch, in their profile's display
const AB := {"str": "Strength", "dex": "Dexterity", "con": "Constitution", "int": "Intelligence", "wis": "Wisdom", "cha": "Charisma"}

# Each step: the parts of the night it's told for (ui/dm_rail.gd mode), and how to write it. A step
# of another part still works when it's asked for.
const STEPS := {
	"add_monster": ["prep play fight", "{monster, count?, at?: [column, row], room?: number, name?} (free squares nearest `at`; in a fight they roll initiative and join)"],
	"move": ["prep play fight", "{who, to: [column, row]}"],
	"remove": ["prep play fight", "{who} (a monster's token off the map)"],
	"damage": ["play fight", "{who, amount: 7 or \"2d6 fire\", why?} (a monster's hit points, or sent to a player's device)"],
	"heal": ["play fight", "{who, amount: 5 or \"1d8+3\", why?}"],
	"temp_hp": ["play fight", "{who: players, amount}"],
	"save": ["play fight", "{who, ability: dex, dc: 13, damage?: \"8d6 fire\", half?: true, what?: \"Fireball\"} (monsters roll here at once; players are asked on their devices)"],
	"condition": ["fight", "{who, condition, on?: true, rounds?}"],
	"aim": ["fight", "{who, at: a name (\"\" = nobody)} (who a monster is going for)"],
	"start_fight": ["play", "{who?: [names], room?: number, surprised?: \"party\" | \"monsters\" | [names]} (without who or room, everyone on the map; monsters roll, players are asked; surprised: those who didn't see it coming)"],
	"surprised": ["fight", "{who, on?: true} (in the first round: the app applies its year's rule)"],
	"next_turn": ["fight", "{}"],
	"back_a_turn": ["fight", "{}"],
	"set_turn": ["fight", "{who} (makes it their turn)"],
	"initiative": ["fight", "{who, total}"],
	"join_fight": ["fight", "{who}"],
	"leave_fight": ["fight", "{who}"],
	"end_fight": ["fight", "{}"],
	"reveal_room": ["play fight", "{room: number or \"all\"}"],
	"hide_room": ["play", "{room: number or \"all\"}"],
	"fog": ["prep play", "{on: true|false}"],
	"door": ["prep play fight", "{door: its number in `map`, to: open|shut|locked|unlocked}"],
	"wall": ["prep", "{from: [x, y], to: [x, y], kind?: wall|door|window} (grid corners, as in `map`)"],
	"daylight": ["prep play", "{to: day|dim|dark}"],
	"put_light": ["prep play", "{light: torch|lantern|candle|brazier|lamp, at: [column, row]}"],
	"map_note": ["prep play", "{text, at: [column, row]} (only the DM sees it)"],
	"npc": ["prep play", "{name, who?: \"Innkeeper\", monster?: its stat block, mood?: friendly|indifferent|hostile, shown?: what the players call them, notes?, at?: [column, row] to put them on the map}"],
	"encounter": ["prep", "{name, monsters: [{monster, count}], room?: number, loot?: a loot table's name} (kept ready, not on the map yet)"],
	"loot_table": ["prep", "{name, rows: \"2d6 gp, Potion of Healing, 1d4 Arrows\"}"],
	"note": ["play fight", "{to: a player's name or \"everyone\", text} (a note a familiar carries to their device)"],
	"freeze": ["play fight", "{on: true|false} (nobody moves till you let them)"],
	"whose_move": ["play", "{who} (with Turns on)"],
	"point": ["play fight", "{at: [column, row]} (a ring on every screen for a few seconds)"],
	"give_rewards": ["play", "{} (the XP and loot waiting in Rewards)"],
	"house_rule": ["prep play fight", "{rule: \"enemies initiative\", to: \"by kind\"|\"one d20 for all\"|\"each its own\"}, {rule: \"weight\", to: \"counted\"|\"not counted\"|\"each sheet's own\"}, {rule: \"spell materials\", to: \"needed\"|\"costly ones only\"|\"not needed\"} or {rule: \"party first\"|\"bonus potions\"|\"endless ammunition\"|\"worn counts as attuned\"|\"max hit points\"|\"how hurt they look\"|\"everyone looks one way\"|\"cover from the map\"|\"fighting in the dark\"|\"all\", on: true|false} (all: the main switch; off is the free rules)"],
	"pass_time": ["play fight", "{time: \"10 minutes\"|\"8 hours\"|\"1 day\", rest?: long|short} (the game clock moves on, and spells end on time by it; rest: also offers every player that rest)"],
	"set_clock": ["play", "{day: 3, time: \"9:40 am\"} (only what the game clock says: no time passes)"],
	"undo": ["prep play fight", "{} (takes back your last plan)"],
}
# A small model's other words for a step.
const ALSO := {"add": "add_monster", "add_token": "add_monster", "spawn": "add_monster", "place_monster": "add_monster", "add_monsters": "add_monster", "move_token": "move",
	"remove_token": "remove", "hurt": "damage", "deal_damage": "damage", "call_save": "save", "saving_throw": "save", "set_condition": "condition", "attack_target": "aim", "target": "aim",
	"fight": "start_fight", "begin_fight": "start_fight", "next": "next_turn", "end_turn": "next_turn", "undo_turn": "back_a_turn", "set_initiative": "initiative",
	"stop_fight": "end_fight", "show_room": "reveal_room", "reveal": "reveal_room", "open_door": "door", "light": "daylight", "send_note": "note", "message": "note",
	"add_npc": "npc", "add_encounter": "encounter", "loot": "loot_table", "house_rules": "house_rule", "table_rule": "house_rule", "set_rule": "house_rule", "add_loot_table": "loot_table", "give_loot": "give_rewards", "add_map_note": "map_note",
	"advance_time": "pass_time", "advance_clock": "pass_time", "clock": "set_clock", "set_time": "set_clock", "game_clock": "set_clock"}

# ---------- the map, and the switch ----------

static var _on_map: WeakRef = null

# The DM's open map (ui/dm_ask.gd says which).
static func set_map(m) -> void:
	_on_map = weakref(m) if m != null else null

static func map():
	var m = _on_map.get_ref() if _on_map != null else null
	return m if m != null and is_instance_valid(m) and m.is_inside_tree() and not m.is_queued_for_deletion() else null

static func net():
	var tree := Engine.get_main_loop() as SceneTree
	var n = load("res://core/table_net.gd").running(tree) if tree != null else null
	return n if n != null and n.role != "" else null

static func asks(dm: Dictionary) -> bool:
	return bool(U.dg(dm, "display").get(ASKS, true))

static func set_asks(dm: Dictionary, on: bool) -> void:
	if not (dm.get("display") is Dictionary):
		dm["display"] = {}
	dm.display[ASKS] = on

static func mode() -> String:
	return load("res://ui/dm_rail.gd").mode(net())

# The steps for now, for the wizard.
static func guide(m := "") -> String:
	if m == "":
		m = mode()
	var L := []
	for k in STEPS:
		if m in str(STEPS[k][0]).split(" "):
			L.append("%s %s" % [k, STEPS[k][1]])
	return "Steps for `do` now (%s):\n- %s" % [{"prep": "getting ready", "play": "exploring", "fight": "a fight is on"}.get(m, m), "\n- ".join(L)]

# ---------- asking ----------

# The `do` tool. {"wait": id} while the DM looks at the plan, else the answer's text.
static func ask(desk, args: Dictionary) -> Dictionary:
	var T = load("res://core/agent_tools.gd")
	var raw = args.get("steps")
	if raw is String:  # a small model's list as text
		raw = JSON.parse_string(raw)
	if raw is Dictionary:
		raw = [raw]
	if not (raw is Array) or (raw as Array).is_empty():
		return T.text("Give `steps`: a list like [{\"do\": \"next_turn\"}].\n" + guide(), true)
	if raw.size() > MOST:
		return T.text("Too many steps (%d): at most %d in one plan." % [raw.size(), MOST], true)
	if raw.size() == 1 and _name(raw[0]) == "undo":
		var last: String = desk.last_plan
		if last == "":
			return T.text("Nothing of yours to undo.", true)
		var no: String = desk.undo_plan(last)
		if no != "":
			return T.text(no, true)
		return T.text("Undone: " + undone_text(desk.proposals[last]))
	if desk.pending().size() >= desk.MAX_PENDING:
		return T.text("Too many plans are waiting for the DM already.", true)
	var c := _context()
	var steps := []
	for i in raw.size():
		var s := _check(c, raw[i])
		if s.has("err"):
			return T.text("Nothing was done. Step %d (%s): %s" % [i + 1, _name(raw[i]), s.err], true)
		steps.append(s)
	var title := str(args.get("title", "")).strip_edges().left(60)
	if title == "":
		title = str(steps[0].line) if steps.size() == 1 else "%d things to do" % steps.size()
	var id: String = desk.add_plan(title, steps, MP.map_file(c.rec) if not c.rec.is_empty() else "")
	if asks(desk.ch) or desk.read_web:
		var m = map()
		if m != null:
			m._canvas.queue_redraw()  # its ghosts
			m.mark_3d_dirty()
		return {"wait": id}
	desk.answer(id, true)
	return outcome(desk, id)

# How a plan went, for the wizard.
static func outcome(desk, id: String) -> Dictionary:
	var T = load("res://core/agent_tools.gd")
	var p: Dictionary = desk.proposals.get(id, {})
	if p.is_empty():
		return T.text("No plan with that id.", true)
	var out := []
	for i in p.steps.size():
		if not p.on[i]:
			out.append(str(p.steps[i].line))
	match str(p.status):
		"applied":
			return T.text("done: " + "; ".join(p.lines) + ((". Didn't work: " + "; ".join(p.failed)) if (p.failed as Array).size() else "") + ((". The DM left out: " + "; ".join(out)) if out.size() else ""))
		"rejected": return T.text("not done: the DM said not now. Nothing changed.")
		"undone": return T.text("undone: the DM took it back" + (", except what can't be: " + "; ".join(p.get("stayed", [])) if (p.get("stayed", []) as Array).size() else "") + ".")
		"failed": return T.text("not done: " + "; ".join(p.failed) + ". Read `table` and try again.", true)
		"stale": return T.text("not done: the DM has another map open now. Read `table` and ask again if it's still wanted.")
		"closed": return T.text("not done: the chat started fresh first.")
	return T.text("pending (id %s): the plan is waiting for the DM's tap in the chat. Say so in a few words; check later with change_status." % id)

# The monsters a waiting plan would put down, for the map to draw and the DM to drag.
static func ghosts(desk) -> Array:
	var out := []
	var m = map()
	if desk == null or m == null:
		return out
	var file := MP.map_file(m.current())
	for id in desk.pending():
		var p: Dictionary = desk.proposals[id]
		if p.get("plan", false) and str(p.map) == file:
			for i in p.steps.size():
				if p.on[i]:
					out.append_array(p.steps[i].get("toks", []))
	return out

# ---------- doing ----------

# The ticked steps, in order. Fills p.lines (what was done), p.failed and p.undo.
static func apply(p: Dictionary) -> String:
	var c := _context()
	if str(p.map) != "" and (c.rec.is_empty() or MP.map_file(c.rec) != str(p.map)):
		return "stale"
	p["lines"] = []
	p["failed"] = []
	p["undo"] = []
	p["stayed"] = []
	for i in p.steps.size():
		if not p.on[i]:
			continue
		var s: Dictionary = p.steps[i]
		var r: Dictionary = _act(c, s)
		if r.has("err"):
			p.failed.append("%s: %s" % [str(s.line), str(r.err)])
			s["bad"] = str(r.err)
			continue
		var said := str(r.get("said", "")) if str(r.get("said", "")) != "" else str(s.line)
		s["said"] = said
		p.lines.append(said)
		if r.get("undo") is Callable:
			p.undo.append(r.undo)
			if r.has("stays"):
				p.stayed.append(str(r.stays))
		else:
			p.stayed.append(said)  # an Undo can't take it back: a note sent, a fight ended
	return "applied" if (p.lines as Array).size() else "failed"

# What an Undo took back, and what it couldn't.
# "8 hours", "1 day and 2 hours", "90 min" in seconds; 0 when it says no time.
# Fractions too: "1.5 hours", "1/2 hour", "1½ hours", "half an hour", "an hour and a half".
static func secs_of(text: String) -> int:
	var tx := text.to_lower()
	for x in [["½", " 1/2"], ["¼", " 1/4"], ["¾", " 3/4"]]:
		tx = tx.replace(x[0], x[1])
	for x in NUMBERS:
		tx = RegEx.create_from_string("\\b%s\\b" % x).sub(tx, str(NUMBERS[x]), true)
	for x in [["\\b3 quarters of an? ", "0.75 "], ["(?<!and )(?<!and a )\\b(?:a )?quarter(?: of)?(?: an?)? (?=hour|day)", "0.25 "], ["(?<!and a )\\bhalf[ -](?:an? )?(?=hour|day|minute|week)", "0.5 "], ["(\\d)h(\\d{1,2})\\b", "$1h $2m"], ["(\\d),(\\d{1,2})(?!\\d)", "$1.$2"]]:
		tx = RegEx.create_from_string(x[0]).sub(tx, x[1], true)
	var out := 0.0
	var some := "(?:\\s+and an? (half|quarter)\\b)?"
	for m in RegEx.create_from_string("(?:\\ban?(?=\\s)|(?:(\\d+)\\s+)?(\\d+)\\s*/\\s*(\\d+)|(\\d*\\.?\\d+))" + some + "[\\s-]*(d(?:ays?)?|h(?:ours?|rs?)?|m(?:in(?:ute)?s?)?|s(?:ec(?:ond)?s?)?|rounds?|weeks?)\\b" + some).search_all(tx):
		var n := 1.0
		if m.get_string(3) != "":
			n = float(m.get_string(1)) + float(m.get_string(2)) / maxf(1.0, float(m.get_string(3)))
		elif m.get_string(4) != "":
			n = float(m.get_string(4))
		for k in [5, 7]:
			n += float({"half": 0.5, "quarter": 0.25}.get(m.get_string(k), 0.0))
		var u := m.get_string(6)
		out += n * (6 if u.begins_with("round") else (7 * Clock.DAY if u.begins_with("week") else {"d": Clock.DAY, "h": 3600, "m": 60, "s": 1}[u[0]]))
	return int(minf(roundf(out), 400.0 * Clock.DAY))

const NUMBERS := {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
	"fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "ninety": 90}

# "9:40 am", "21:15", "noon" as minutes into the day; -1 when it isn't a time.
static func minute_of(text: String) -> int:
	var words := {"midnight": 0, "dawn": 360, "sunrise": 360, "morning": 540, "noon": 720, "midday": 720, "afternoon": 900, "evening": 1080, "dusk": 1140, "sunset": 1140, "night": 1260}
	var w := text.strip_edges().to_lower()
	if words.has(w):
		return words[w]
	var m := RegEx.create_from_string("^(\\d{1,2})(?::(\\d{2}))?\\s*([ap])?\\.?(?:m\\.?)?$").search(w)
	if m == null:
		return -1
	var h := int(m.get_string(1))
	if m.get_string(3) != "":
		if h < 1 or h > 12:
			return -1
		h = h % 12 + (12 if m.get_string(3) == "p" else 0)
	return h * 60 + int(m.get_string(2)) if h < 24 and int(m.get_string(2)) < 60 else -1

static func undone_text(p: Dictionary) -> String:
	var stayed: Array = p.get("stayed", [])
	var back: Array = (p.lines as Array).filter(func(l): return not l in stayed and not stayed.any(func(x): return str(x).begins_with(str(l) + " (the clock")))
	return "; ".join(back) + (". Can't be taken back: " + "; ".join(stayed) if stayed.size() else "")

static func undo(p: Dictionary) -> String:
	if (p.undo as Array).is_empty():
		return "That can't be undone: %s." % "; ".join(p.get("stayed", p.lines))
	var m = map()
	if str(p.map) != "" and (m == null or MP.map_file(m.current()) != str(p.map)):
		return "Open that map again to undo it."
	var u: Array = p.undo
	for i in range(u.size() - 1, -1, -1):
		var left = u[i].call()  # a text: what it couldn't take back any more
		if left is String and left != "":
			p.stayed.append(left)
	p["undo"] = []
	return ""

# ---------- reading a step ----------

static func _context() -> Dictionary:
	var m = map()
	var rec: Dictionary = m.current() if m != null else {}
	return {"m": m, "rec": rec, "net": net(), "new": [], "tag": "w%x-%x" % [Time.get_ticks_msec(), randi() % 65536]}

static func _name(x) -> String:
	if not (x is Dictionary):
		return "?"
	var n := str(x.get("do", x.get("step", x.get("op", x.get("action", ""))))).to_lower().strip_edges().replace("-", "_").replace(" ", "_")
	return str(ALSO.get(n, n))

static func _plain(s) -> String:
	return str(s).to_lower().strip_edges().replace("’", "'").replace("_", " ").replace("-", " ")

# A name among names: the same, else the only one starting with it, else the only one having it. -1
# for none, -2 for more than one.
static func _pick(names: Array, what) -> int:
	var w := _plain(what)
	if w == "":
		return -1
	var low := names.map(func(x): return _plain(x))
	if low.count(w) >= 1:
		return low.find(w)
	for how in [func(x: String): return x.begins_with(w), func(x: String): return x.contains(w)]:
		var hits := range(low.size()).filter(func(i): return how.call(low[i]))
		if hits.size() == 1:
			return hits[0]
		if hits.size() > 1:
			return -2
	return -1

# "wolves" → wolves, wolf: what one of them is called.
static func _ones(w: String) -> Array:
	var out := [w]
	for e in [["ves", "f"], ["ies", "y"], ["men", "man"], ["es", ""], ["s", ""]]:
		if w.ends_with(e[0]):
			out.append(w.trim_suffix(e[0]) + e[1])
	return out

# "the wolves", "all goblins": every one still up of a kind, among `all` (_who). [] when it isn't said so.
static func _of_kind(all: Array, w: String) -> Array:
	var bare := w
	for lead in ["all of the ", "all the ", "all ", "every ", "each ", "the "]:
		if bare.begins_with(lead):
			bare = bare.trim_prefix(lead)
			break
	var ones := _ones(bare)
	var hits := all.filter(func(a): return not a.player and int(a.tk.get("hp", 1)) > 0 and _plain(MonsterNames.kind_of(a.tk)) in ones)
	return hits if bare != w or ones.size() > 1 or hits.size() == 1 else []

static func _tokens(c: Dictionary) -> Array:
	var out := []
	for tk in c.rec.get("tokens", []) if c.rec.get("tokens") is Array else []:
		if tk is Dictionary:
			out.append(tk)
	return out + c.new

static func _is_player(tk: Dictionary) -> bool:
	return tk.get("me", false) == true or str(tk.get("owner", "")) != ""

# The players at the table, without the DM: [{dev, name}].
static func _players(c: Dictionary) -> Array:
	var out := []
	if c.net != null:
		for pl in c.net.players():
			if not pl.get("dm", false) and str(pl.get("id", "")) != "":
				out.append({"dev": str(pl.id), "name": str(pl.get("name", "?"))})
	return out

# Who a step is about: [{tk, dev, name}] (tk {} for a player with no token here), or a String: why not.
# side: "" anyone, "players", "monsters".
static func _who(c: Dictionary, x, side := "") -> Variant:
	var names: Array = x if x is Array else ([x] if x != null and str(x) != "" else [])
	if names.size() == 1 and names[0] is String and not (names[0] as String).contains("(") and (names[0] as String).contains(","):
		names = Array((names[0] as String).split(",", false))
	if names.is_empty():
		return "Say who (a name from `table`)."
	var all := []
	for tk in _tokens(c):
		if tk.has("of"):
			continue
		var pl := _is_player(tk)
		all.append({"tk": tk, "dev": str(tk.get("owner", "")), "name": str(tk.get("name", "?")), "player": pl})
	for pl in _players(c):
		if not all.any(func(a): return a.dev == pl.dev):
			all.append({"tk": {}, "dev": pl.dev, "name": pl.name, "player": true})
	if side != "":
		all = all.filter(func(a): return a.player == (side == "players"))
	var out := []
	for n in names:
		var w := _plain(n)
		if w in ["everyone", "all", "everybody"]:
			out.append_array(all)
		elif w in ["party", "the party", "players", "all players", "the players"]:
			out.append_array(all.filter(func(a): return a.player))
		elif w in ["monsters", "all monsters", "the monsters", "enemies", "all enemies"]:
			out.append_array(all.filter(func(a): return not a.player and (int(a.tk.get("hp", 1)) > 0)))
		else:
			var k := _pick(all.map(func(a): return a.name), n)
			if k < 0:
				var kind := _of_kind(all, w)
				if kind.size():
					out.append_array(kind)
					continue
			if k == -2:
				return "More than one is %s: %s. Say which, or \"all %s\"." % [n, ", ".join(all.filter(func(a): return _plain(a.name).contains(w)).map(func(a): return a.name)), n]
			if k < 0:
				return "Nobody called %s%s. Here: %s." % [n, {"players": " among the players", "monsters": " among the monsters"}.get(side, ""), ", ".join(all.map(func(a): return a.name)) if all.size() else "nobody"]
			out.append(all[k])
	var seen := []
	var one := []
	for a in out:
		var key: String = str(a.tk.get("id", "")) if str(a.tk.get("id", "")) != "" else a.dev + a.name
		if not seen.has(key):
			seen.append(key)
			one.append(a)
	return one if one.size() else "Nobody to do that to."

static func _said_who(list: Array) -> String:
	var names := list.map(func(a): return str(a.name))
	return names[0] if names.size() == 1 else ", ".join(names.slice(0, -1)) + " and " + names[-1]

static func _size(c: Dictionary) -> Vector2i:
	var g: Dictionary = c.rec.get("grid", {}) if c.rec.get("grid") is Dictionary else {}
	return Vector2i(int(g.get("across", 0)), int(g.get("down", 0)))

static func _pair(x) -> Variant:
	if x is Dictionary:
		x = [x.get("c", x.get("column", x.get("x"))), x.get("r", x.get("row", x.get("y")))]
	if x is String:
		x = Array((x as String).replace("(", "").replace(")", "").split(",", false)).map(func(s): return s.strip_edges())
	if x is Array and x.size() == 2 and str(x[0]).is_valid_float() and str(x[1]).is_valid_float():
		return Vector2(float(str(x[0])), float(str(x[1])))
	return null

# A square on the map, or a String: why not.
static func _square(c: Dictionary, x) -> Variant:
	var p = _pair(x)
	if p == null:
		return "Give the square as [column, row]."
	var g := _size(c)
	var sq := Vector2i((p as Vector2).floor())
	if g.x > 0 and (sq.x < 0 or sq.y < 0 or sq.x >= g.x or sq.y >= g.y):
		return "(%d, %d) isn't on the map: it's %d × %d squares, from (0, 0)." % [sq.x, sq.y, g.x, g.y]
	return sq

# A room by its number in `map` (from 1): its index, or a String.
static func _room(c: Dictionary, x) -> Variant:
	var rooms: Array = Walls.rooms_of(c.rec)
	var n := int(str(x).to_lower().replace("room", "").strip_edges()) if x != null else 0
	if n < 1 or n > rooms.size():
		return "There's no room %s: %s." % [str(x), "`map` numbers them 1 to %d" % rooms.size() if rooms.size() else "no rooms are drawn on this map"]
	return n - 1

# A monster by name: {key, name, ed}, or {}: the same name, else the shortest one starting with it or having it.
static func _monster(c: Dictionary, what) -> Dictionary:
	var w := _plain(what)
	var ones := _ones(w).slice(1)
	var all: Dictionary = Monsters.all()
	var best := ""
	var rank := 9
	for k in all:
		var n := _plain(all[k].get("name", k))
		var r := 0 if n == w or _plain(k) == w else (1 if n.begins_with(w) else (2 if n.contains(w) else 9))
		if r == 9:
			for one in ones:
				r = mini(r, 3 if n == one else (4 if n.begins_with(one) else 9))
		if w == "" or r == 9 or (c.m != null and not c.m.is_monster(k)):
			continue
		if r < rank or (r == rank and str(all[k].get("name", k)).length() < str(all[best].get("name", best)).length()):
			best = str(k)
			rank = r
	if best == "":
		return {}
	return {"key": best, "name": str(all[best].get("name", best)), "ed": Monsters.table_year(), "st": all[best]}

# Free squares for n of a size: in a room, or the nearest to `at`, in its room when it's in one.
static func _free(c: Dictionary, n: int, span: int, at: Vector2i, room: int) -> Array:
	var g := _size(c)
	var taken := {}
	for tk in _tokens(c):
		if tk.has("c") and tk.has("r"):
			var s: int = Monsters.squares(Monsters.token_size(tk))
			for dx in s:
				for dy in s:
					taken[Vector2i(int(tk.c) + dx, int(tk.r) + dy)] = true
	var rooms: Array = Walls.rooms_of(c.rec)
	var mid := func(q: Vector2i) -> Vector2: return Vector2(q) + Vector2(0.5, 0.5)
	if room < 0 and at.x >= 0 and rooms.size():
		room = Walls.room_at(rooms, mid.call(at))
	var all := []
	for x in g.x:
		for y in g.y:
			all.append(Vector2i(x, y))
	if room >= 0:
		all = all.filter(func(q): return Walls.room_at(rooms, mid.call(q)) == room)
	if at.x < 0 and all.size():
		var sum := Vector2.ZERO
		for q in all:
			sum += Vector2(q)
		at = Vector2i((sum / all.size()).round())
	all.sort_custom(func(a, b):
		var da := Vector2(a).distance_squared_to(Vector2(at))
		var db := Vector2(b).distance_squared_to(Vector2(at))
		return da < db or (da == db and (a.y < b.y or (a.y == b.y and a.x < b.x))))
	var out := []
	for q in all:
		if out.size() >= n:
			break
		var fits := true
		for dx in span:
			for dy in span:
				var z: Vector2i = q + Vector2i(dx, dy)
				if taken.has(z) or z.x >= g.x or z.y >= g.y:
					fits = false
		if fits:
			out.append(q)
			for dx in span:
				for dy in span:
					taken[q + Vector2i(dx, dy)] = true
	return out

static func _amount(x) -> Dictionary:
	return load("res://ui/hurt_heal.gd").parse(str(int(x)) if x is float else str(x))

static func _on(x: Dictionary, k := "on") -> bool:
	return not (str(x.get(k, true)).to_lower() in ["false", "off", "no", "0"])

const TABLE := "Not at a table: the DM hosts or joins one first."
const ELSEWHERE := "The players are on another map, and a fight is on theirs. The DM taps Show to the table on this one first."

# A house rule's step in the app's values (core/table_net.gd HOUSE_CHOICES): {k, v, line} or {err}.
static func _house_step(x: Dictionary) -> Dictionary:
	var r := _plain(x.get("rule", x.get("name", "")))
	var to := _plain(x.get("to", ""))
	var on := _on(x) if x.has("on") else not (to in ["off", "false", "no"])
	if r.contains("attun") or r.contains("worn"):
		return {"k": "attune", "v": "on" if on else "off", "line": "House rule: what's worn or held counts as attuned" if on else "Attunement by the free rules: three items at most"}
	if r.contains("first") or r.contains("order"):
		return {"k": "init", "v": "order" if on else "roll", "line": "House rule: the party goes first" if on else "Everyone rolls for initiative (the free rules)"}
	if r.contains("initiative"):
		var v := "all" if to.contains("all") or to.contains("together") else ("each" if to.contains("each") or to.contains("own") else ("group" if to.contains("kind") or to.contains("rule") or to.contains("group") or not on else ""))
		if v == "":
			return {"err": "Enemies' initiative goes \"by kind\", \"one d20 for all\" or \"each its own\"."}
		return {"k": "mon_init", "v": v, "line": {"all": "House rule: one d20 for every enemy, each with its own bonus", "each": "House rule: every enemy rolls its own initiative", "group": "One initiative roll for each kind of enemy (the free rules)"}[v]}
	if r.contains("potion"):
		return {"k": "potion", "v": "bonus" if on else "srd", "line": "House rule: potions as a bonus action" if on else "Potions by the free rules"}
	if r.contains("ammunition") or r.contains("ammo") or r.contains("arrow"):
		return {"k": "ammo", "v": "off" if on else "on", "line": "House rule: endless ammunition" if on else "Count ammunition (the free rules)"}
	if r.contains("weight") or r.contains("carry") or r.contains("encumb"):
		var w := "own" if to.contains("own") or to.contains("sheet") else ("off" if to.contains("not") or (to != "" and not on) or (to == "" and not on) else "on")
		return {"k": "weight", "v": w, "line": {"own": "Carrying weight by each sheet's own setting", "off": "House rule: carrying weight isn't counted", "on": "Count carrying weight (the free rules)"}[w]}
	if r.contains("material") or r.contains("component"):
		var m := "costly" if to.contains("cost") or to.contains("gem") else ("off" if to.contains("not") or to.contains("none") or not on else "all")
		return {"k": "materials", "v": m, "line": {"off": "House rule: no spell materials needed", "costly": "House rule: only costly spell materials needed", "all": "Spell materials needed (the free rules)"}[m]}
	if r.contains("hurt") or r.contains("bloodied") or r.contains("barely"):
		return {"k": "hurt", "v": "on" if on else "off", "line": "House rule: the History says who's Bloodied or Barely standing" if on else "Only you know how hurt an enemy is (the free rules)"}
	if r.contains("guard") or r.contains("120") or r.contains("look") or r.contains("facing"):
		return {"k": "look", "v": "on" if on else "off", "line": "House rule: everyone sees only what's in front of them, outside a fight" if on else "Nobody faces a way: you say who notices whom (the free rules)"}
	if r.contains("hit point") or r.contains("max") or r.contains("hp"):
		return {"k": "max_hp", "v": "on" if on else "off", "line": "House rule: max hit points at level-up" if on else "Level-up hit points rolled or average (the free rules)"}
	if r.contains("cover"):
		return {"k": "cover", "v": "map" if on else "off", "line": "Cover worked out from the map" if on else "Cover only when you say"}
	if r.contains("dark") or r.contains("light"):
		return {"k": "dark", "v": "map" if on else "off", "line": "Fighting in the dark worked out from the map's light" if on else "The dark in a fight only when you say"}
	if r in ["all", "use", "house rules", "every", "everything", "use house rules"]:
		return {"k": "use", "v": "on" if on else "off", "line": "Use house rules" if on else "House rules off: the game runs by the free rules"}
	return {"err": "The rules are: enemies initiative, party first, bonus potions, endless ammunition, weight, spell materials, worn counts as attuned, max hit points, how hurt they look, everyone looks one way, cover from the map, fighting in the dark, all."}

# One step, read and worded: {do, line, sub?, stays? (Undo can't take it back), toks?…} or {err}.
static func _check(c: Dictionary, x) -> Dictionary:
	var k := _name(x)
	if not STEPS.has(k):
		return {"err": "there's no such step. " + guide()}
	if not (k in ["note", "freeze", "give_rewards", "whose_move", "undo", "house_rule", "pass_time", "set_clock"]) and c.rec.is_empty() and not (k in ["damage", "heal", "temp_hp", "save"] and c.net != null):
		return {"err": "No map is open: the DM opens one first."}
	var who = null
	if k in ["move", "remove", "damage", "heal", "temp_hp", "save", "condition", "aim", "set_turn", "initiative", "join_fight", "leave_fight", "whose_move", "surprised"]:
		var side: String = {"remove": "monsters", "temp_hp": "players", "aim": "monsters", "whose_move": "players"}.get(k, "")
		who = _who(c, x.get("who", x.get("name", x.get("token"))), side)
		if who is String:
			return {"err": who}
		if k in ["move", "set_turn", "initiative", "whose_move"] and who.size() != 1:
			return {"err": "One at a time: a step for each."}
		if k in ["move", "remove", "condition", "aim", "set_turn", "initiative", "join_fight", "leave_fight", "surprised"] and who.any(func(a): return a.tk.is_empty()):
			return {"err": "%s has no token on this map." % _said_who(who.filter(func(a): return a.tk.is_empty()))}
	var on_net: bool = c.net != null
	var fight: Dictionary = c.net.fight if on_net else (_loose_fight())
	var fighting: bool = fight.get("on", false) == true
	if k in ["next_turn", "back_a_turn", "set_turn", "initiative", "join_fight", "leave_fight", "end_fight", "condition", "surprised"] and not fighting and not c.get("starts", false):
		return {"err": "No fight is on" + (": conditions are kept by the fight's turn order, so start it first." if k == "condition" else ".")}
	var s := {"do": k, "who": who if who != null else []}
	match k:
		"add_monster":
			var mo := _monster(c, x.get("monster", x.get("kind", x.get("name", ""))))
			if mo.is_empty():
				return {"err": "No monster called %s in the app: `monster` without a name lists them." % str(x.get("monster", x.get("name", "")))}
			var n := clampi(int(U.num(x.get("count", 1))), 1, MOST_NEW)
			var at := Vector2i(-1, -1)
			if x.has("at"):
				var sq = _square(c, x.at)
				if sq is String:
					return {"err": sq}
				at = sq
			var room := -1
			if x.has("room") and x.room != null:
				var rm = _room(c, x.room)
				if rm is String:
					return {"err": rm}
				room = rm
			if at.x < 0 and room < 0:
				at = (c.m._square_at(c.m.size / 2.0) as Vector2i).clamp(Vector2i.ZERO, (_size(c) - Vector2i.ONE).max(Vector2i.ZERO))
			var span: int = Monsters.squares(Monsters.token_size({"art": mo.key, "ed": mo.ed}))
			var sqs := _free(c, n, span, at, room)
			if sqs.is_empty():
				return {"err": "No free squares there."}
			var toks := []
			for q in sqs:
				var tk: Dictionary = c.m._token_for(mo.key, mo.ed, q, _tokens(c))
				if n == 1 and str(x.get("monster", "")) != "" and str(x.get("name", "")).strip_edges() != "":
					tk["name"] = str(x.name).strip_edges().left(40)
				toks.append(tk)
				c.new.append(tk)
			s["toks"] = toks
			s["line"] = "Put %s on the map" % (str(toks[0].name) if toks.size() == 1 else "%d × %s" % [toks.size(), mo.name])
			s["sub"] = "%s hit points%s, AC %s" % [str(int(U.num(mo.st.get("hp", 0)))), " each" if toks.size() > 1 else "", str(int(U.num(mo.st.get("ac", 10))))] + (" · only %d fit" % toks.size() if toks.size() < n else "")
		"move":
			var sq = _square(c, x.get("to", x.get("at")))
			if sq is String:
				return {"err": sq}
			s["to"] = sq
			s["line"] = "Move %s" % who[0].name
			s["sub"] = "to square (%d, %d)" % [sq.x, sq.y]
		"remove":
			s["line"] = "Take %s off the map" % _said_who(who)
		"damage", "heal", "temp_hp":
			var a := _amount(x.get("amount", x.get("damage", "")))
			if a.is_empty() or int(a.n) <= 0:
				return {"err": "Write the amount as a number or dice: 7, \"2d6 fire\"."}
			if who.any(func(w): return w.player) and not on_net:
				return {"err": TABLE}
			if who.any(func(w): return w.player and w.dev == ""):
				return {"err": "The DM's own token has no device to send it to."}
			s["n"] = int(a.n)
			s["type"] = str(a.type)
			s["why"] = str(x.get("why", x.get("what", ""))).strip_edges().left(60)
			var amt: String = "%d%s" % [s.n, (" " + s.type) if s.type != "" else ""]
			s["line"] = {"damage": "%s takes %s damage", "heal": "%s gets %s hit points back", "temp_hp": "%s gets %s temporary hit points"}[k] % [_said_who(who), amt]
			if who.size() > 1:
				s["line"] = s.line.replace(" takes ", " take ").replace(" gets ", " get ") + " each"
			var sub := []
			if str(a.text).contains("d"):
				sub.append(str(a.text))
			if who.any(func(w): return w.player):
				sub.append("on their own device" if who.size() == 1 else "the players' on their own devices")
			if k == "damage" and s.type != "":
				for w in who:
					if not w.player:
						var d: Array = Monsters.after_defences(Monsters.now(c.net, w.tk), s.n, s.type)
						if int(d[0]) != s.n:
							sub.append("%s: %s" % [w.name, str(d[1])])
			s["sub"] = " · ".join(sub)
		"save":
			var ab := str(x.get("ability", x.get("save", ""))).to_lower().left(3)
			if not AB.has(ab):
				return {"err": "Give the ability: str, dex, con, int, wis or cha."}
			var dc := int(U.num(x.get("dc", 0)))
			if dc < 1 or dc > 40:
				return {"err": "Give the DC, 1 to 40."}
			if who.any(func(w): return w.player) and not on_net:
				return {"err": TABLE}
			who = who.filter(func(w): return not w.player or w.dev != "")
			if who.is_empty():
				return {"err": "The DM's own token has no device to ask."}
			s["who"] = who
			s["dmg"] = {}
			if str(x.get("damage", "")) not in ["", "0", "<null>"]:
				s["dmg"] = _amount(x.damage)
				if s.dmg.is_empty():
					return {"err": "Write the damage as dice and a type: \"8d6 fire\"."}
			s["ab"] = ab
			s["dc"] = dc
			s["half"] = _on(x, "half")
			s["why"] = str(x.get("what", x.get("why", ""))).strip_edges().left(60)
			s["stays"] = who.any(func(w): return w.player)
			s["line"] = "%s: %s save, DC %d" % [_said_who(who), AB[ab], dc]
			var sub := []
			if s.why != "":
				sub.append(s.why)
			if not s.dmg.is_empty():
				sub.append("%s damage%s" % [str(x.damage).replace(" damage", ""), ", half on a save" if s.half else ""])
			if s.stays:
				sub.append("the players roll on their devices")
			s["sub"] = " · ".join(sub)
		"condition":
			var cn := str(x.get("condition", x.get("what", ""))).strip_edges().capitalize()
			if not cn in Play.CONDITIONS:
				return {"err": "Conditions: %s." % ", ".join(Play.CONDITIONS)}
			s["n"] = cn
			s["on"] = _on(x)
			s["left"] = clampi(int(U.num(x.get("rounds", 0))), 0, 100)
			s["line"] = "%s: %s%s" % [_said_who(who), cn, "" if s.on else " ends"]
			s["sub"] = "for %d round%s" % [s.left, "" if s.left == 1 else "s"] if s.on and s.left > 0 else ""
		"aim":
			var to := str(x.get("at", x.get("target", ""))).strip_edges()
			s["at"] = ""
			if to != "" and not (to.to_lower() in ["nobody", "none"]):
				var tg = _who(c, to)
				if tg is String:
					return {"err": tg}
				if tg[0].tk.is_empty():
					return {"err": "%s has no token on this map." % tg[0].name}
				s["at"] = tg[0]
				s["line"] = "%s %s for %s" % [_said_who(who), "goes" if who.size() == 1 else "go", tg[0].name]
			else:
				s["line"] = "%s %s at nobody" % [_said_who(who), "aims" if who.size() == 1 else "aim"]
		"start_fight":
			if fighting:
				return {"err": "A fight is on already."}
			if c.m != null and c.m.fight_elsewhere():
				return {"err": ELSEWHERE}
			s["who"] = []
			s["line"] = "Start the fight"
			s["sub"] = "everyone on the map rolls initiative"
			if x.has("room") and x.room != null and str(x.room) != "":
				var rm = _room(c, x.room)
				if rm is String:
					return {"err": rm}
				s["room"] = str(Walls.rooms_of(c.rec)[rm].get("id", ""))
				s["sub"] = "in room %d" % (rm + 1)
			elif x.has("who") and not (_plain(x.who) in ["", "all", "everyone"]):
				var w = _who(c, x.who)
				if w is String:
					return {"err": w}
				s["who"] = w.filter(func(a): return not a.tk.is_empty())
				s["sub"] = _said_who(s.who) if s.who.size() else ""
			if _tokens(c).is_empty():
				return {"err": "Nobody is on the map."}
			if x.has("surprised") and not (_plain(x.surprised) in ["", "nobody", "none", "no", "false"]):
				var sw = _who(c, x.surprised)
				if sw is String:
					return {"err": sw}
				s["surp"] = sw.filter(func(a): return not a.tk.is_empty())
				if s.surp.size():
					s["sub"] += ("; " if s.sub != "" else "") + "surprised: " + _said_who(s.surp)
			c["starts"] = true
		"next_turn":
			s["line"] = "Next turn"
		"back_a_turn":
			s["line"] = "Back a turn"
		"house_rule":
			var hr := _house_step(x)
			if hr.has("err"):
				return hr
			if not on_net:
				return {"err": TABLE}
			if hr.k in c.net.HOUSE_SRD and c.net.house_rule("use") == "off":
				return {"err": "House rules are off at this table: the main switch first ({rule: \"all\", on: true})."}
			s.merge(hr, true)
		"set_turn":
			s["line"] = "Make it %s's turn" % who[0].name
		"initiative":
			if not str(x.get("total", "")).is_valid_float():
				return {"err": "Give the total."}
			s["total"] = clampi(int(U.num(x.total)), -10, 60)
			s["line"] = "%s: initiative %d" % [who[0].name, s.total]
		"join_fight":
			s["line"] = "Bring %s into the fight" % _said_who(who)
		"surprised":
			s["on"] = _on(x)
			s["line"] = "%s %s surprised" % [_said_who(who), ("is" if who.size() == 1 else "are") + ("" if s.on else " not")]
		"leave_fight":
			s["line"] = "Take %s out of the fight" % _said_who(who)
		"end_fight":
			s["line"] = "End the fight"
			s["stays"] = true
		"reveal_room", "hide_room":
			var ids := []
			if _plain(x.get("room", "")) in ["all", "every", "everything"]:
				ids = range(Walls.rooms_of(c.rec).size())
				if ids.is_empty():
					return {"err": "No rooms are drawn on this map."}
			else:
				var rm = _room(c, x.get("room"))
				if rm is String:
					return {"err": rm}
				ids = [rm]
			if not Walls.fog_on(c.rec):
				return {"err": "The fog is off, so the players see every room already (the fog step turns it on)."}
			s["rooms"] = ids
			var what: String = "every room" if ids.size() != 1 else "room %d" % (int(ids[0]) + 1)
			s["line"] = ("Show the players %s" if k == "reveal_room" else "Hide %s from the players") % what
		"fog":
			s["on"] = _on(x)
			s["line"] = "Fog on" if s.on else "Fog off"
			s["sub"] = "the players see only the rooms you reveal" if s.on else "the players see the whole map"
		"door":
			var doors := range(Walls.of(c.rec).size()).filter(func(i): return str(Walls.of(c.rec)[i].get("k", "")) == "door")
			var n := int(str(x.get("door", 0)).to_lower().replace("door", "").strip_edges())
			if n < 1 or n > doors.size():
				return {"err": "There's no door %s: %s." % [str(x.get("door", "")), "`map` numbers them 1 to %d" % doors.size() if doors.size() else "no doors are drawn on this map"]}
			var to: String = {"open": "open", "opened": "open", "shut": "shut", "close": "shut", "closed": "shut", "lock": "locked", "locked": "locked", "unlock": "unlocked", "unlocked": "unlocked"}.get(_plain(x.get("to", "open")), "")
			if to == "":
				return {"err": "to: open, shut, locked or unlocked."}
			s["wall"] = doors[n - 1]
			s["to"] = to
			s["line"] = "%s door %d" % [{"open": "Open", "shut": "Shut", "locked": "Lock", "unlocked": "Unlock"}[to], n]
		"wall":
			var a = _pair(x.get("from"))
			var b = _pair(x.get("to"))
			var g := Vector2(_size(c))
			if a == null or b == null or (a as Vector2).distance_to(b) < 0.1:
				return {"err": "Give from and to as grid corners: [x, y]."}
			for q: Vector2 in [a, b]:
				if q.x < 0 or q.y < 0 or q.x > g.x or q.y > g.y:
					return {"err": "(%s, %s) isn't on the map." % [q.x, q.y]}
			var kind := _plain(x.get("kind", "wall"))
			if not kind in Walls.KINDS:
				return {"err": "kind: wall, door or window."}
			s["seg"] = Walls.make(a, b, kind)
			s["line"] = "Draw a %s" % kind
			s["sub"] = "from (%s, %s) to (%s, %s)" % [s.seg.a[0], s.seg.a[1], s.seg.b[0], s.seg.b[1]]
		"daylight":
			var to: String = {"day": "day", "daylight": "day", "bright": "day", "dim": "dim", "dusk": "dim", "dark": "dark", "night": "dark", "darkness": "dark"}.get(_plain(x.get("to", x.get("light", ""))), "")
			if to == "":
				return {"err": "to: day, dim or dark."}
			s["to"] = to
			s["line"] = {"day": "Daylight on the map", "dim": "Dim light on the map", "dark": "Darkness on the map"}[to]
		"put_light":
			var lk := _plain(x.get("light", x.get("kind", "torch")))
			if not Walls.LIGHTS.has(lk):
				return {"err": "light: %s." % ", ".join(Walls.LIGHTS.keys())}
			var sq = _square(c, x.get("at"))
			if sq is String:
				return {"err": sq}
			s["light"] = {"at": [sq.x + 0.5, sq.y + 0.5], "k": lk}
			s["line"] = "Put a %s down" % lk
			s["sub"] = "at square (%d, %d)" % [sq.x, sq.y]
		"map_note":
			var tx := str(x.get("text", "")).strip_edges()
			var sq = _square(c, x.get("at"))
			if tx == "":
				return {"err": "Write the note in text."}
			if sq is String:
				return {"err": sq}
			s["text"] = tx
			s["at"] = sq
			s["line"] = "A note on the map, for you only"
			s["sub"] = "“%s”" % tx.left(120)
		"npc":
			var nm := str(x.get("name", "")).strip_edges().left(40)
			if nm == "":
				return {"err": "Give a name."}
			var mo := _monster(c, x.get("monster", MapPrep.NPC_KEY) if str(x.get("monster", "")) != "" else MapPrep.NPC_KEY)
			if mo.is_empty():
				return {"err": "No stat block called %s in the app." % str(x.get("monster"))}
			var n: Dictionary = MapPrep.new_npc(c.rec, mo.ed)
			n.merge({"name": nm, "who": str(x.get("who", x.get("role", ""))).left(80), "key": mo.key, "shown": str(x.get("shown", "")).left(40), "notes": str(x.get("notes", "")).left(2000)}, true)
			if _plain(x.get("mood", "")) in MapPrep.MOODS:
				n["mood"] = _plain(x.mood)
			s["npc"] = n
			if x.has("at") and x.at != null:
				var sq = _square(c, x.at)
				if sq is String:
					return {"err": sq}
				var span: int = Monsters.squares(Monsters.token_size({"art": mo.key, "ed": mo.ed}))
				var fr := _free(c, 1, span, sq, -1)
				if fr.is_empty():
					return {"err": "No free square there."}
				var tk: Dictionary = c.m._token_for(mo.key, mo.ed, fr[0], _tokens(c))
				tk.merge({"name": MapPrep.shown_name(n), "npc": str(n.id)}, true)
				s["toks"] = [tk]
				c.new.append(tk)
			s["line"] = "%s, an NPC" % nm + (" on the map" if s.has("toks") else "")
			s["sub"] = " · ".join([str(n.who), str(n.mood), "plays as a %s" % mo.name].filter(func(b): return b != ""))
		"encounter":
			var list := []
			var words := []
			for w in x.get("monsters", []) if x.get("monsters") is Array else []:
				var mo := _monster(c, w.get("monster", w.get("name", "")) if w is Dictionary else w)
				if mo.is_empty():
					return {"err": "No monster called %s in the app." % str(w.get("monster", w.get("name", "")) if w is Dictionary else w)}
				var cnt := clampi(int(U.num(w.get("count", 1))) if w is Dictionary else 1, 1, MOST_NEW)
				list.append({"key": mo.key, "ed": mo.ed, "n": cnt})
				words.append("%s × %d" % [mo.name, cnt])
			if list.is_empty():
				return {"err": "Give monsters: [{monster, count}]."}
			var e: Dictionary = MapPrep.new_encounter(c.rec)
			if str(x.get("name", "")).strip_edges() != "":
				e["name"] = str(x.name).strip_edges().left(40)
			e["who"] = list
			if x.has("room") and x.room != null and str(x.room) != "":
				var rm = _room(c, x.room)
				if rm is String:
					return {"err": rm}
				e["room"] = str(Walls.rooms_of(c.rec)[rm].get("id", ""))
				words.append("in room %d" % (rm + 1))
			if str(x.get("loot", "")) != "":
				var lts: Array = MapPrep.loot_tables(c.rec) + c.get("loot", [])
				var li := _pick(lts.map(func(l): return l.name), x.loot)
				if li < 0:
					return {"err": "No loot table called %s on this map: make it first (loot_table)." % str(x.loot)}
				e["loot"] = str(lts[li].id)
				words.append("loot: " + str(lts[li].name))
			s["enc"] = e
			s["line"] = "Get ready: %s" % str(e.name)
			s["sub"] = ", ".join(words)
		"loot_table":
			var rows = x.get("rows", x.get("items", ""))
			if rows is Array:
				rows = ", ".join(rows.map(func(r): return str(r)))
			var lt: Dictionary = MapPrep.new_loot(c.rec)
			if str(x.get("name", "")).strip_edges() != "":
				lt["name"] = str(x.name).strip_edges().left(40)
			lt["rows"] = MapPrep.parse_rows(str(rows), Monsters.table_year())
			if (lt.rows as Array).is_empty():
				return {"err": "Give rows: \"2d6 gp, Potion of Healing, 1d4 Arrows\"."}
			s["loot"] = lt
			c["loot"] = c.get("loot", []) + [lt]
			s["line"] = "Loot table: %s" % str(lt.name)
			s["sub"] = ", ".join(lt.rows.map(func(r): return MapPrep.row_text(r))).left(160)
		"note":
			if not on_net:
				return {"err": TABLE}
			var tx := str(x.get("text", "")).strip_edges()
			if tx == "":
				return {"err": "Write the note in text."}
			s["text"] = tx
			s["stays"] = true
			if _plain(x.get("to", x.get("who", ""))) in ["everyone", "all", "the party", "party", "players"]:
				s["to"] = "all"
				s["line"] = "Send everyone a note"
			else:
				var pls := _players(c)
				var pi := _pick(pls.map(func(p): return p.name), x.get("to", x.get("who", "")))
				if pi < 0:
					return {"err": "No player called %s at the table. Here: %s." % [str(x.get("to", x.get("who", ""))), ", ".join(pls.map(func(p): return p.name)) if pls.size() else "nobody"]}
				s["to"] = pls[pi].dev
				s["line"] = "Send %s a note" % pls[pi].name
			s["sub"] = "“%s”" % tx.left(160)
		"freeze":
			if not on_net:
				return {"err": TABLE}
			s["on"] = _on(x)
			s["line"] = "Freeze everyone" if s.on else "Let everyone move again"
		"whose_move":
			if not on_net:
				return {"err": TABLE}
			if not c.net.walk_on():
				return {"err": "Turns is off (Moves, on the map's rail)."}
			s["line"] = "%s's move" % who[0].name
		"point":
			var sq = _square(c, x.get("at"))
			if sq is String:
				return {"err": sq}
			s["at"] = sq
			s["stays"] = true
			s["line"] = "Point at square (%d, %d)" % [sq.x, sq.y]
		"give_rewards":
			if not on_net:
				return {"err": TABLE}
			var open: Array = c.net.rewards_open()
			if open.is_empty():
				return {"err": "No rewards are waiting."}
			s["rid"] = str(open[-1].id)
			s["line"] = "Give out the rewards"
			s["sub"] = str(open[-1].get("title", ""))
		"pass_time":
			if not on_net or c.net.the_clock().is_empty():
				return {"err": TABLE}
			s["s"] = secs_of(str(x.get("time", x.get("by", ""))))
			if s.s <= 0:
				return {"err": "time: how long, like \"10 minutes\", \"8 hours\" or \"1 day\"."}
			s["rest"] = str(x.get("rest", "")) if str(x.get("rest", "")) in ["long", "short"] else ""
			if s.rest != "" and c.net.in_fight():
				return {"err": "No rest during a fight."}
			s["line"] = "%s pass%s" % [Clock.long(s.s), ("" if s.rest == "" else ", and everyone is offered a %s rest" % s.rest)]
		"set_clock":
			if not on_net or c.net.the_clock().is_empty():
				return {"err": TABLE}
			var now: Dictionary = c.net.the_clock()
			var mins := minute_of(str(x.get("time", ""))) if str(x.get("time", "")) != "" else Clock.secs(now) % Clock.DAY / 60
			if mins < 0:
				return {"err": "time: the time of day, like \"9:40 am\" or \"21:15\"."}
			var dayn := clampi(int(U.num(x.get("day"))), 1, 99999) if x.has("day") else Clock.day(now)
			s["to"] = (dayn - 1) * Clock.DAY + mins * 60
			s["line"] = "The game clock says " + Clock.words({"off": s.to, "e": 0})
		"undo":
			return {"err": "undo goes alone, as the only step."}
	return s

# The fight on the DM's own map, off a table.
static func _loose_fight() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var n = load("res://core/table_net.gd").running(tree) if tree != null else null
	return n.fight if n != null else {}

# ---------- doing one step ----------

# A plan's token as it is on the map now: a guest DM's list is replaced by the host's, so by id.
static func _live(c: Dictionary, tk: Dictionary) -> Dictionary:
	for t in c.rec.get("tokens", []):
		if t is Dictionary and str(t.get("id", "")) != "" and str(t.get("id", "")) == str(tk.get("id", "-")):
			return t
	return tk if (c.rec.get("tokens", []) as Array).any(func(t): return is_same(t, tk)) else {}

static func _i_of(m, id: String) -> int:
	return m._token_index(id)

# Saved, and on the pages open beside the map (NPCs, Loot).
static func _kept(m) -> void:
	m._changed()
	m._canvas.queue_redraw()
	for page in ["res://ui/npc_page.gd", "res://ui/loot_page.gd"]:
		var P = load(page)
		if P.is_open(m):
			P.fill(m)

# {said?, undo?: Callable} or {err}.
static func _act(c: Dictionary, s: Dictionary) -> Dictionary:
	var m = c.m
	var rec: Dictionary = c.rec
	var n = c.net
	var tree := Engine.get_main_loop() as SceneTree
	var any_net = load("res://core/table_net.gd").running(tree)  # the fight off a table too
	var who := []
	for w in s.who:
		if w.tk.is_empty():
			who.append(w)
			continue
		var tk := _live(c, w.tk)
		if not tk.is_empty():
			who.append({"tk": tk, "dev": w.dev, "name": str(tk.get("name", w.name)), "player": w.player})
	if (s.who as Array).size() and who.is_empty():
		return {"err": "they aren't on the map"}
	match str(s.do):
		"house_rule":
			var had: String = n.house_rule(s.k)
			n.set_house(s.k, s.v)
			return {"undo": func(): n.set_house(s.k, had)}
		"add_monster", "npc":
			if s.has("npc"):
				MapPrep.put_npc(rec, s.npc.duplicate(true))
			var ids := []
			for tk in s.get("toks", []):
				m._tokens().append(tk)
				ids.append(str(tk.id))
			_kept(m)
			return {"undo": func():
				if s.has("npc"):
					MapPrep.drop_npc(rec, str(s.npc.id))
				for id in ids:
					var i := _i_of(m, id)
					if i >= 0:
						m.remove_token(i)
				_kept(m)}
		"move":
			var tk: Dictionary = who[0].tk
			var was := Vector2i(int(tk.c), int(tk.r))
			var mt: Dictionary = m.monster_turn.duplicate(true)
			m._drop(tk, s.to)
			var after: Dictionary = m.monster_turn.duplicate(true)
			var now := Vector2i(int(tk.c), int(tk.r))
			if now == was and was != Vector2i(s.to):
				return {"err": "it can't go that far, or something is in the way"}
			var id := str(tk.get("id", ""))
			return {"said": "%s moved to (%d, %d)" % [who[0].name, now.x, now.y] + ("" if now == Vector2i(s.to) else ", as far as it could"),
				"undo": func():
				var i := _i_of(m, id)
				if i >= 0 and Vector2i(int(m._tokens()[i].c), int(m._tokens()[i].r)) == now:
					m._tokens()[i].c = was.x
					m._tokens()[i].r = was.y
					if str(m.monster_turn.get("key", "")) == str(mt.get("key", "-")):
						for k in after.keys() + mt.keys():  # only what the move changed: a slot spent since stays spent
							if after.get(k) != mt.get(k) and mt.has(k):
								m.monster_turn[k] = mt[k]
							elif after.has(k) and not mt.has(k):
								m.monster_turn.erase(k)
					m._changed()
					m._canvas.queue_redraw()}
		"remove":
			# In a fight: its place in the order and its conditions too, and who aimed at it (the review,
			# 2026-12-23: an Undo brought it back with a new roll and nothing on it).
			var gone := []
			var here: bool = any_net != null and any_net.role != "guest" and any_net.in_fight()
			var fid := str(any_net.fight.get("id", "")) if here else ""
			for w in who:
				var id := str(w.tk.get("id", ""))
				var i := _i_of(m, id)
				if i >= 0:
					var at_it: Array = m._tokens().filter(func(x): return id != "" and str(x.get("target", "")) == id).map(func(x): return str(x.get("id", "")))
					gone.append([i, (w.tk as Dictionary).duplicate(true), Fight.entry(any_net.fight, id).duplicate(true) if here else {}, at_it])
					m.remove_token(i)
			return {"undo": func():
				for k in range(gone.size() - 1, -1, -1):
					var toks: Array = m._tokens()
					var id := str(gone[k][1].get("id", ""))
					if here and any_net.in_fight() and str(any_net.fight.get("id", "")) == fid and not (gone[k][2] as Dictionary).is_empty():
						Fight._came_back(any_net.fight, id)  # (one kept there already: this one instead)
						if not (any_net.fight.get("went") is Array):
							any_net.fight["went"] = []
						any_net.fight.went.append(gone[k][2])  # comes back as one who walked out (core/fight.gd _came_back)
					toks.insert(mini(gone[k][0], toks.size()), gone[k][1])
					for x in toks:
						if str(x.get("id", "")) in gone[k][3] and str(x.get("target", "")) == "":
							x["target"] = id
				m._changed()
				m._canvas.queue_redraw()}
		"damage", "heal", "temp_hp":
			return _hp(c, s, who)
		"save":
			return _save(c, s, who)
		"condition":
			var was := []
			for w in who:
				var e: Dictionary = Fight.entry(any_net.fight, str(w.tk.get("id", "")))
				if e.is_empty():
					return {"err": "%s isn't in the fight" % w.name}
				var had: Array = e.get("conds", []).filter(func(q): return str(q.get("n", "")) == s.n)
				was.append([str(e.id), had.size() > 0, int(had[0].get("left", -1)) if had.size() else -1])
			for w in was:
				any_net.fight_op({"op": "cond", "id": w[0], "n": s.n, "on": s.on, "left": s.left if s.left > 0 else -1}, m._fight_tokens())
			return {"undo": func():
				for w in was:
					any_net.fight_op({"op": "cond", "id": w[0], "n": s.n, "on": w[1], "left": w[2], "undo": not w[1]}, m._fight_tokens())}
		"aim":
			var was := []
			var to: Dictionary = _live(c, s.at.tk) if s.at is Dictionary else {}
			if s.at is Dictionary and to.is_empty():
				return {"err": "they aren't on the map"}
			for w in who:
				was.append([str(w.tk.get("id", "")), str(w.tk.get("target", ""))])
				m.aim(_i_of(m, str(w.tk.id)), _i_of(m, str(to.get("id", ""))) if not to.is_empty() else -1)
			return {"undo": func():
				for w in was:
					if _i_of(m, w[0]) >= 0:
						m.aim(_i_of(m, w[0]), _i_of(m, w[1]) if w[1] != "" else -1)}
		"start_fight":
			if m.fight_elsewhere():
				return {"err": ELSEWHERE}
			var area := {}
			var ids := who.map(func(w): return str(w.tk.get("id", "")))
			if s.has("room"):
				area = {"room": s.room}
				m._fight_tokens()  # every token an id first
				ids = _tokens(c).filter(func(tk): return not tk.has("of") and Fight.in_area(area, Walls.rooms_of(rec), tk)).map(func(tk): return str(tk.id))
				if ids.is_empty():
					return {"err": "nobody is in that room"}
			m._start_fight(ids, area, [], (s.get("surp", []) as Array).map(func(w): return str(w.tk.get("id", ""))))
			var fnet = load("res://core/table_net.gd").get_net(tree)
			return {"undo": func():
				if fnet.in_fight():
					fnet.fight_op({"op": "end"}, m._fight_tokens())
					m._rebuild_bar()}
		"next_turn", "back_a_turn", "set_turn", "initiative", "join_fight", "leave_fight", "end_fight", "surprised":
			return _turns(c, s, who, any_net)
		"reveal_room", "hide_room":
			var on: bool = s.do == "reveal_room"
			var rooms: Array = Walls.rooms_of(rec)
			var was := []
			for g in Walls.room_groups(rooms):
				if (g as Array).any(func(j): return j in s.rooms):  # a room drawn over another goes with it
					for j in g:
						was.append([j, rooms[j].get("shown", false) == true])
			for w in was:
				Walls.reveal(rec, w[0], on)
			m.walls_saved()
			return {"undo": func():
				for w in was:
					Walls.reveal(rec, w[0], w[1])
				m.walls_saved()}
		"fog", "daylight":
			var key: String = "fog" if s.do == "fog" else "light"
			var had: bool = rec.has(key)
			var was = rec.get(key)
			rec[key] = s.on if s.do == "fog" else s.to
			m.walls_saved()
			return {"undo": func():
				if had:
					rec[key] = was
				else:
					rec.erase(key)
				m.walls_saved()}
		"door":
			var walls: Array = Walls.of(rec)
			if s.wall >= walls.size() or str(walls[s.wall].get("k", "")) != "door":
				return {"err": "that door is gone"}
			var w: Dictionary = walls[s.wall]
			var was := w.duplicate(true)
			match s.to:
				"locked", "unlocked":
					m.lock_door(s.wall, s.to == "locked")
				_:
					w["open"] = s.to == "open"
					if w.open:
						w.erase("locked")
						w.erase("lock_side")
					m.walls_saved()
			return {"undo": func():
				w.clear()
				w.merge(was)
				m.walls_saved()}
		"wall":
			if not (rec.get("walls") is Array):
				rec["walls"] = []
			var seg: Dictionary = s.seg.duplicate(true)
			rec.walls.append(seg)
			m.walls_saved()
			return {"undo": func():
				for i in range(rec.walls.size() - 1, -1, -1):
					if is_same(rec.walls[i], seg) or JSON.stringify(rec.walls[i]) == JSON.stringify(seg):
						rec.walls.remove_at(i)
						break
				m.walls_saved()}
		"put_light":
			var was: Array = Walls.lights_of(rec).duplicate(true)
			rec["lights"] = was.duplicate(true) + [s.light.duplicate(true)]
			m.walls_saved()
			return {"undo": func():
				rec["lights"] = load("res://core/shine.gd").undone(Walls.lights_of(rec), was)
				m.walls_saved()}
		"map_note":
			var Notes = load("res://ui/map_notes.gd")
			var id: String = Notes.new_id()
			Notes.put(rec, {"id": id, "text": s.text, "x": s.at.x + 0.5, "y": s.at.y + 0.5})
			_kept(m)
			return {"undo": func():
				Notes.drop(rec, id)
				_kept(m)}
		"encounter":
			MapPrep.put_encounter(rec, s.enc.duplicate(true))
			_kept(m)
			return {"undo": func():
				MapPrep.drop_encounter(rec, str(s.enc.id))
				_kept(m)}
		"loot_table":
			MapPrep.put_loot(rec, s.loot.duplicate(true))
			_kept(m)
			return {"undo": func():
				MapPrep.drop_loot(rec, str(s.loot.id))
				_kept(m)}
		"note":
			if n == null or n.send_note(s.to, s.text) == "":
				return {"err": "it couldn't be sent"}
			return {"said": s.line.replace("Send ", "Sent ")}
		"pass_time", "set_clock":
			if n == null:
				return {"err": TABLE}
			var tag := str(c.tag)
			if str(s.do) == "set_clock":
				n.clock_op({"op": "set", "to": s.to, "tag": tag})
			else:
				n.clock_op({"op": "add", "s": s.s, "tag": tag})
				if s.rest != "":
					n.offer_rest(s.rest == "long")
			return {"undo": func():
				# The DM moved the clock since: that step is theirs, not this plan's.
				if str(n.the_clock().get("tag", "")) != tag:
					return "%s (the clock has moved on since: ‹ Undo in its window goes back a step at a time)" % str(s.line)
				n.clock_op({"op": "undo", "tag": tag})
				return ""}
		"freeze":
			if n == null:
				return {"err": TABLE}
			var was: bool = n.frozen
			n.set_frozen(s.on)
			return {"undo": func(): n.set_frozen(was)}
		"whose_move":
			if n == null or who[0].dev == "":
				return {"err": TABLE}
			var was: String = n.walk_mover()
			n.walk_op("give", who[0].dev)
			return {"undo": func(): n.walk_op("give", was)}
		"point":
			m.point(s.at)
			return {}
		"give_rewards":
			if n == null or not n.give_reward(s.rid):
				return {"err": "there's nothing to give out"}
			return {"undo": func(): n.take_back_reward(s.rid)}
	return {"err": "not a step"}

# Hit points: a monster's on the map, a player's to their own device (as Hurt / heal sends them).
static func _hp(c: Dictionary, s: Dictionary, who: Array) -> Dictionary:
	var back := []  # callables
	var said := []
	for w in who:
		if w.player:
			if c.net == null:
				return {"err": TABLE}
			var id := ""
			match str(s.do):
				"damage":
					id = c.net.send_hit(w.dev, {"from": s.why if s.why != "" else "The DM", "to": w.name, "attack": "", "dmg": s.n, "type": s.type})
					back.append(func(): c.net.fix_hit(id, -1, "Undo"))
				"heal":
					id = c.net.send_heal(w.dev, {"from": "The DM", "to": w.name, "what": s.why if s.why != "" else "healing", "n": s.n})
					back.append(func(): c.net.fix_heal(id))
				"temp_hp":
					id = c.net.send_heal(w.dev, {"from": "The DM", "to": w.name, "what": s.why if s.why != "" else "temporary hit points", "n": 0, "temp": s.n})
					back.append(func(): c.net.fix_heal(id))
			said.append("%s: %s%d%s" % [w.name, "−" if s.do == "damage" else "+", s.n, " temporary" if s.do == "temp_hp" else ""])
			continue
		# Its resistances, immunities and vulnerabilities count, as its plan said (the review, 2026-12-23).
		var its := Monsters.now(c.net, w.tk)
		if s.do == "heal" and Monsters.no_heal(its) != "":
			said.append("%s: %s" % [w.name, Monsters.no_heal(its)])
			continue
		var got: Array = Monsters.after_defences(its, s.n, s.type) if s.do == "damage" else [-s.n, ""]
		var up := Monsters.absorbed(its, s.n, s.type) if s.do == "damage" and int(w.tk.get("hp", 1)) > 0 else 0  # a golem's: back, not off
		var r := _monster_hp(c, w.tk, int(got[0]) - up, s.why if s.why != "" else "The DM", s.type)
		back.append(r.back)
		said.append("%s: %d to %d hit points%s%s%s" % [w.name, r.was, r.now, ", down" if r.now <= 0 and r.was > 0 else "", " (%s)" % str(got[1]) if str(got[1]) != "" else "", " (%s)" % r.fort if r.fort != "" else ""])
	return {"said": "; ".join(said), "undo": func():
		for i in range(back.size() - 1, -1, -1):
			back[i].call()}

# n off a monster's hit points (less than 0: back on). {was, now, fort, back: Callable}
static func _monster_hp(c: Dictionary, tk: Dictionary, n: int, why: String, type := "") -> Dictionary:
	var m = c.m
	var mx := int(tk.get("hp_max", Monsters.of(tk).get("hp", 1)))
	var was := int(tk.get("hp", mx))
	var id := str(tk.get("id", ""))
	var on_table: bool = c.net != null and not c.net.table_token(id).is_empty() and m._table_map(c.rec)
	var fort := ["", "", false]  # a zombie's Undead Fortitude, in words; what its Undo goes by; a boar's Relentless used (core/table_net.gd hurt_token)
	var put := func(by: int, w: String, ty: String):
		if on_table:
			var hurt: Dictionary = c.net.hurt_token(id, by, w, ty, "", by < 0 and ty != "")
			fort[0] = str(hurt.get("fort", ""))
			fort[1] = str(hurt.get("fx", ""))
			fort[2] = hurt.get("tough", false) == true
		else:
			var i := _i_of(m, id)
			if i >= 0:
				var t: Dictionary = m._tokens()[i]
				t["hp_max"] = mx
				load("res://ui/dm_card.gd").set_hp(m, t, clampi(int(t.get("hp", mx)) - by, 0, mx))
				m._changed()
				m._canvas.queue_redraw()
	put.call(n, why, type)
	var i2 := _i_of(m, id)
	var now := int(m._tokens()[i2].get("hp", mx)) if i2 >= 0 else clampi(was - n, 0, mx)
	var took := was - now
	return {"was": was, "now": now, "fort": fort[0], "back": func():
		if took >= 0 and on_table and str(fort[1]) != "":
			load("res://ui/turn_due.gd").toks_back(c.net, {"toks": [[id, took]], "fx": [[id, fort[1]]], "tough": [id] if fort[2] else []}, "")
		elif took != 0:
			put.call(-took, "Undo", "")}

# A save: the monsters roll now (and take their damage), the players are asked on their devices.
static func _save(c: Dictionary, s: Dictionary, who: Array) -> Dictionary:
	var said := []
	var back := []
	var dmg := int(s.dmg.get("n", 0))
	var type := str(s.dmg.get("type", ""))
	var lines := []  # what History has of it: the DM's alone, as a save from its card (ui/dm_card.gd)
	var told := func(w: Dictionary, bit: String) -> void:
		said.append(w.name + bit)
		if c.net != null:
			lines.append(c.net.new_id())
			c.net.log_put({"id": lines[-1], "k": "check", "who": w.name, "what": "%s save" % str(s.ab).to_upper(), "said": "%s%s · DC %d" % [s.why + " · " if s.why != "" else "", bit.trim_prefix(":").strip_edges(), s.dc],
				"art": str(w.tk.get("art", "")), "dm_only": true, "at": Time.get_unix_time_from_system()})
	for w in who:
		if w.player:
			continue
		# What changes it (core/save_edge.gd): its conditions and traits; against magic when s.why is a spell's name.
		var sp_name := str(SrdSpells.find(str(s.why), Monsters.table_year()).get("name", ""))
		var edge := SaveEdge.at(c.net, w.tk, s.ab, {"magic": sp_name != "", "spell": sp_name, "half": s.half, "type": type, "year": Monsters.table_year()})
		SaveEdge.stagger_used(c.net, str(w.tk.get("id", "")), edge)
		if edge.none:
			told.call(w, ": nothing happens (%s)" % edge.why)
			continue
		var got := SaveEdge.roll(edge, Monsters.of(w.tk), s.ab, s.dc)
		var ok: bool = got.made
		var bit := " %s (%s)" % ["saves" if ok else "fails", ", ".join([str(got.tot), SaveEdge.said(edge), SaveEdge.off(edge)].filter(func(x): return x != "")) if edge.sure == 0 else edge.why]
		var take := 0
		if dmg > 0:
			take = (floori(dmg / 2.0) if s.half else 0) if ok else dmg
			if edge.evade:  # an Assassin's Evasion
				take = 0 if ok else floori(dmg / 2.0)
			if take > 0 and type != "":
				var its := Monsters.now(c.net, w.tk)
				var up := Monsters.absorbed(its, take, type) if int(w.tk.get("hp", 1)) > 0 else 0
				take = int(Monsters.after_defences(its, take, type)[0])
				if up > 0:
					back.append(_monster_hp(c, w.tk, take - up, s.why if s.why != "" else "The DM", type).back)
					bit += ", absorbs %d" % up
					take = 0
		if take > 0:
			var r := _monster_hp(c, w.tk, take, s.why if s.why != "" else "The DM", type)
			back.append(r.back)
			bit += ", takes %d%s" % [take, ": down" if r.now <= 0 and r.was > 0 else " (%d left%s)" % [r.now, "; " + r.fort if r.fort != "" else ""]]
		var lr := Monsters.lr_left(Monsters.of(w.tk), int(w.tk.get("lr", 0)), w.tk.get("lair", false) == true)
		if not ok and lr.size() and int(lr[0]) > 0:
			bit += " (it may succeed instead: Legendary Resistance, %d of %d left)" % lr
		told.call(w, bit)
	var pl := who.filter(func(w): return w.player)
	if pl.size():
		if c.net == null:
			return {"err": TABLE}
		c.net.call_save(pl.map(func(w): return w.dev), {"what": s.why if s.why != "" else "The DM", "ab": s.ab, "dc": s.dc, "dmg": dmg, "type": type, "half": s.half,
			"hide_dc": load("res://ui/save_call.gd").hides_dc()})  # the DM's own setting (the review, 2026-12-23: it went out all the same)
		said.append("%s asked for a %s save" % [_said_who(pl), AB[s.ab]])
	var r := {"said": "; ".join(said)}
	if pl.size():
		r["stays"] = said[-1]  # on their devices already
	if back.size():
		r["undo"] = func():
			for i in range(back.size() - 1, -1, -1):
				back[i].call()
			for id in lines:
				c.net.log_put({"id": id, "undone": true})
	return r

# The turn order.
static func _turns(c: Dictionary, s: Dictionary, who: Array, n) -> Dictionary:
	var m = c.m
	if n == null or not n.in_fight():
		return {"err": "no fight is on"}
	var op := func(o: Dictionary): n.fight_op(o, m._fight_tokens())
	var cur_name := func() -> String: return str(Fight.entry(n.fight, str(n.fight.get("cur", ""))).get("name", ""))
	var id := str(who[0].tk.get("id", "")) if who.size() else ""
	match str(s.do):
		"next_turn":
			op.call({"op": "next"})
			var nm: String = cur_name.call()
			return {"said": "Next turn" + ((": " + nm) if nm != "" and n.role != "guest" else ""), "undo": func(): op.call({"op": "undo_next"})}
		"back_a_turn":
			op.call({"op": "undo_next"})
			return {"undo": func(): op.call({"op": "next"})}
		"set_turn":
			if Fight.entry(n.fight, id).is_empty():
				return {"err": "%s isn't in the fight" % who[0].name}
			op.call({"op": "set_turn", "id": id})
			return {"undo": func(): op.call({"op": "undo_next"})}
		"initiative":
			var e: Dictionary = Fight.entry(n.fight, id)
			if e.is_empty():
				return {"err": "%s isn't in the fight" % who[0].name}
			var was = e.get("init")
			var d := int(e.get("d", 0))
			op.call({"op": "init", "id": id, "total": s.total})
			return {"undo": func():
				if was != null:
					op.call({"op": "init", "id": id, "total": int(was), "d": d})}
		"surprised":
			var sids := who.map(func(w): return str(w.tk.get("id", ""))).filter(func(q): return (str(Fight.entry(n.fight, q).get("surp", "")) != "") != s.on)
			for q in sids:
				var e: Dictionary = Fight.entry(n.fight, q)
				if e.is_empty():
					return {"err": "somebody there isn't in the fight"}
				if not Fight.surprise_open(n.fight, e, n._surprise_year(str(e.get("dev", "")))):
					return {"err": "it's too late for %s: surprise is decided as the fight starts" % str(e.get("name", "?"))}
			for q in sids:
				op.call({"op": "surprise", "id": q, "on": s.on})
			return {"undo": func():
				for q in sids:
					op.call({"op": "surprise", "id": q, "on": not s.on})}
		"join_fight", "leave_fight":
			var go: String = "join" if s.do == "join_fight" else "remove"
			var ids := who.map(func(w): return str(w.tk.get("id", ""))).filter(func(q): return Fight.entry(n.fight, q).is_empty() == (go == "join"))
			for q in ids:
				op.call({"op": go, "id": q})
			return {"undo": func():
				for q in ids:
					op.call({"op": "remove" if go == "join" else "join", "id": q})}
		"end_fight":
			op.call({"op": "end"})
			m._rebuild_bar()
			return {}
	return {"err": "not a step"}
