# "Who are you attacking?" for a player (the user, 2026-12-07: an attack or spell on your turn
# shows the target picker; the same quick chooser as the DM's "Who is it attacking?" in
# ui/dm_card.gd, the monsters nearest first, those in reach or range outlined). It sets the
# player's token's target (the dot and arrow on the map) and tells whoever asked:
#   var r: Dictionary = await TargetPick.ask(get_tree(), t, "Longsword", 5)
#   r = {id, name} (id "" for nobody) | {cancel: true} | {skip: true} (no table, no fight: no question)
# ask_more asks for one more creature after the first (a spell with several: Hold Person's higher slot).
# Works with the map on screen or the sheet alone (the tokens then come from core/table_net.gd).
extends Control

const K := preload("res://ui/kit.gd")
const HoldTurn := preload("res://ui/hold_turn.gd")
const Monsters := preload("res://core/monsters.gd")
const Walls := preload("res://core/walls.gd")
const Cover := preload("res://core/cover.gd")
const TurnDue := preload("res://core/turn_due.gd")
const Themes := preload("res://ui/themes.gd")

signal done(r: Dictionary)

var t: Dictionary
var _sent := false
var _map = null
var _net = null
var _mine := -1  # my token's index in _toks
var _toks: Array = []
var _pic = null  # the still picture of the map above the list (a phone held upright)
var _quit_back := true

# The phone's Back is "not now" (Cancel), not closing the app; a map under it stays.
func _enter_tree() -> void:
	add_to_group("cc_modal")
	HoldTurn.by(self)  # its answer goes back to the sheet: a turned phone waits for it
	_quit_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_back

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and load("res://ui/back_rule.gd").once(self):  # Android 16 sends it twice
		_finish({"cancel": true})

# Feet an attack reaches: a weapon's notes say "Range (80/320)" or "Reach"; melee is 5 ft.
static func attack_reach(a: Dictionary) -> int:
	if a.has("flies"):
		return int(a.flies)  # a Dancing Sword in the air (core/bonus.gd)
	var m := RegEx.create_from_string("Range \\((\\d+)").search(str(a.get("notes", "")))
	if m != null:
		return int(m.get_string(1))
	m = RegEx.create_from_string("(\\d+) ft").search(str(a.get("notes", "")))
	if m != null and str(a.get("kind", "")) == "spell":
		return int(m.get_string(1))
	return arm(a)

# Its melee reach, whatever its range: 5 ft, 10 with "Reach", 15 for a druid as 2014's giant octopus ("Reach 15 ft").
static func arm(a: Dictionary) -> int:
	var m := RegEx.create_from_string("Reach (\\d+) ft").search(str(a.get("notes", "")))
	return int(m.get_string(1)) if m != null else 10 if str(a.get("notes", "")).contains("Reach") else 5

# Feet an attack can reach at all: a ranged weapon's long range ("Range (80/320)": 320, with
# disadvantage past 80), else attack_reach.
static func attack_reach_max(a: Dictionary) -> int:
	var m := RegEx.create_from_string("Range \\(\\d+/(\\d+)").search(str(a.get("notes", "")))
	return int(m.get_string(1)) if m != null else attack_reach(a)

# A spell: its range in feet (Touch 5), or -1 when it needs no target picked (Self, or healing).
static func spell_reach(sp: Dictionary) -> int:
	var c: Dictionary = sp.get("computed", {}) if sp.get("computed") is Dictionary else {}
	var r = c.get("range")
	var origin := str(r.get("origin", "")) if r is Dictionary else ""
	if origin == "Self" or sp.get("healing") != null or str(sp.get("name", "")) == "Light":  # (2014 Light's save is a foe's whose thing you touch)
		return -1
	# (A save it makes, in words only; not one it helps with: Resistance, Bless, Haste.)
	if sp.get("attack") == null and c.get("damage") == null and sp.get("save") == null \
			and RegEx.create_from_string("(?i)\\b(?:makes?|succeeds? on) an? (?:[\\w-]+ ){0,3}saving throw").search(str(sp.get("description", ""))) == null:
		return -1  # nothing aimed at anyone (Mage Armor, Light, Detect Magic)
	if origin == "Touch":
		return 5
	return int(float(r.get("feet", 0))) if r is Dictionary and r.get("feet") != null else 60

# Whether to ask at all: this device's player is in a fight at a table, on their own turn (or with what they readied).
static func wanted(tree: SceneTree) -> bool:
	var net = load("res://core/table_net.gd").at(tree)
	return net != null and net.role != "" and (net.is_my_turn() or net.ready_aims()) and not net.is_dm()

# max_ft: how far it reaches at all (a bow's long range); your target further than that gets the
# out-of-reach row. why: a line under the question (an enemy beside you: threat_near). {id, name},
# {cancel}, {cancel, move} (Move first), or {skip}. stand: measured from that token of mine (_stands), still my target.
static func ask(tree: SceneTree, theme: Dictionary, what: String, reach_ft: int, max_ft := -1, why := "", question := "", stand := "") -> Dictionary:
	if not wanted(tree):
		return {"skip": true}
	var p = load("res://ui/target_pick.gd").new()
	p._why = why
	p._question = question
	p._stand = stand
	if not p.setup(tree, theme, what, reach_ft, max_ft):
		p.free()
		return {"skip": true}
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

# A summoned weapon's target (the user's pick B, 2026-12-09): who it goes for, the distances from
# its own square; greyed past where it can get to and still hit (move_ft + 5 ft). Any time at a
# table (not only on your turn). Your own token's aim stays. {id, name}, {cancel} or {skip} (no
# table, or its token isn't on the map).
# question: another one than who's attacked (Counterspell: "Who's casting?", from your own token, on anyone's turn).
static func ask_from(tree: SceneTree, theme: Dictionary, what: String, from_id: String, move_ft: int, question := "") -> Dictionary:
	var net = load("res://core/table_net.gd").at(tree)
	if net == null or net.role == "":
		return {"skip": true}
	var p = load("res://ui/target_pick.gd").new()
	p._question = question
	if not p.setup(tree, theme, what, move_ft + 5, move_ft + 5, from_id):
		p.free()
		return {"skip": true}
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

# One more creature for a spell that takes several (Hold Person with a higher slot: ui/sheet.gd
# _aim_more; Duet's SRD gaps, 2026-12-20, #20): those picked already aren't listed, "That's all" in
# the place of "Nobody in particular" stops early, and my token's aim stays where it is (the first).
# picked: [{id, name}]; note: a line under who's picked (2014 Hold Person: within 30 ft of each
# other). from_id: the distances from that one instead of me (Chain Lightning). {id, name}, {done: true} (That's all), {cancel: true} (closed) or {skip: true}.
# again: one picked already may be picked again (Scorching Ray's next ray), and the last line is "The rest at …".
static func ask_more(tree: SceneTree, theme: Dictionary, what: String, reach_ft: int, picked: Array, question: String, note := "", from_id := "", again := false) -> Dictionary:
	if not wanted(tree):
		return {"skip": true}
	var p = load("res://ui/target_pick.gd").new()
	p._question = question
	p._picked = picked
	p._note = note
	p._again = again
	if not p.setup(tree, theme, what, reach_ft, -1, from_id):
		p.free()
		return {"skip": true}
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

var _from := ""  # a summoned weapon's token id: distances from it, and it's its target, not yours
var _stand := ""  # my steed's token id: distances from it (ask's stand)
var _why := ""  # a line under the question (ask's why)
var _question := ""  # its own question (Help: "Which foe are you distracting?"), else who you're attacking
var _picked := []  # ask_more: the creatures picked already, not listed again
var _again := false  # ask_more: those picked are listed too
var _note := ""  # ask_more: a line under who's picked

# The table's tokens: the map's on screen when there is one, else the net's copy.
func _find(tree: SceneTree) -> void:
	var f := table_toks(tree)
	_net = f.net
	_map = f.map
	_toks = f.toks
	_mine = f.mine

# The table's map on this screen, or null. Only one in sight counts: a tablet showing Spells or Notes in its big area
# gets the still picture of the map in the question, like an upright phone (who to heal had none there until 2026-12-26).
static func map_on(tree: SceneTree) -> Control:
	for m in tree.get_nodes_in_group("cc_maps"):
		if m.is_inside_tree() and m.is_visible_in_tree() and m.has_method("_table_map") and m._table_map(m.current()):
			return m
	return null

# {net, map (or null), toks, mine: my token's index or -1}.
static func table_toks(tree: SceneTree) -> Dictionary:
	var net = load("res://core/table_net.gd").at(tree)
	var map = map_on(tree)
	var toks: Array = map._tokens() if map != null else net.table_tokens() if net != null else []
	var mine := -1
	for i in toks.size():
		var tk: Dictionary = toks[i]
		if tk.get("me", false) or (net != null and str(tk.get("owner", "")) != "" and str(tk.owner) == net.my_id()):
			mine = i
	return {"net": net, "map": map, "toks": toks, "mine": mine}

# Whether the fog or the dark hides a token (its id) from this player: as the map on screen draws it, or worked
# out without one (a phone held upright; as ui/turn_ui.gd _hidden_now). f: table_toks'. Not valid: hides none.
static func hides_of(f: Dictionary) -> Callable:
	if f.map != null and f.map.has_method("fog_hides_id"):
		return Callable(f.map, "fog_hides_id")
	if f.net == null or not (str(f.net.role) in ["guest", "host"]) or f.net.is_dm():
		return Callable()
	var MapShade = load("res://ui/fx/map_shade.gd")
	var hid: Dictionary = MapShade.hidden_ids(f.net.host_rec(), false, MapShade.darkvision(f.net.ch), MapShade.Veils.of_sheet(f.net.ch))
	return func(id: String) -> bool: return hid.has(id)

# Whether a token is within reach_ft of mine (as the list outlines it), with no wall, window or shut
# door between (walls: the map's; the user, 2026-12-10: Eri's Fire Bolt flew out of her room at an
# old target that had moved).
# feet: what a square of the map is (feet_of).
static func reaches(me: Dictionary, tg: Dictionary, reach_ft: int, walls := [], feet := 5) -> bool:
	return gap(me, tg) <= maxi(1, reach_ft / feet) and not walled(walls, me, tg, reach_ft > 10)

static func feet_of(net) -> int:
	return maxi(1, int(net.grid_feet())) if net != null and net.has_method("grid_feet") else 5

# Whether a wall or a shut door is between two tokens, every line from a corner of one to a corner
# of the other blocked (core/walls.gd sees: 5e's total cover). ranged: through a window too (an
# arrow, a spell); a melee reach isn't.
static func walled(walls: Array, a: Dictionary, b: Dictionary, ranged := false) -> bool:
	return not walls.is_empty() and not Walls.sees(walls, _rect(a), _rect(b), ranged)

static func _rect(x: Dictionary) -> Rect2i:
	return Rect2i(int(x.get("c", 0)), int(x.get("r", 0)), _span(x), _span(x))

# The walls of the table's map on this device (the map on screen, else the net's copy): a portcullis lets a look
# through, and no reach (walled's ranged).
static func walls_of(f: Dictionary) -> Array:
	var rec: Dictionary = f.map.current() if f.map != null else (f.net.host_rec() if f.net != null else {})
	return Walls.sight_walls(rec, "aim")

# The cover the token to_id has from from_id's (core/cover.gd: {n: 0, 2 or 5, why, by}), or from a point
# in squares (at: where an area spell lands). {} when the table's rule leaves cover to the DM, or either
# isn't on the map. Prone and down creatures hide nobody; a player's screen counts only those it shows.
# area: on the save against a breath or the like, from the creature itself (core/cover.gd from, how).
static func cover_of(tree: SceneTree, from_id: String, to_id: String, at = null, area := false) -> Dictionary:
	var f := table_toks(tree)
	if f.net == null or str(f.net.house_rule("cover")) != "map":
		return {}
	var rec: Dictionary = f.map.current() if f.map != null else f.net.host_rec()
	var a := {}
	var b := {}
	var toks := []
	var low := []
	for tk in f.toks:
		if not (tk is Dictionary):
			continue
		var id := str(tk.get("id", ""))
		if id != "" and id == from_id:
			a = tk
		if id != "" and id == to_id:
			b = tk
		if (f.net.role == "host" and not f.net.present(tk)) or (f.map != null and f.map.has_method("fog_hides_id") and f.map.fog_hides_id(id)) or _veiled(f, tk):
			continue
		toks.append(tk)
		var dev: String = str(f.net.my_id()) if tk.get("me", false) else str(tk.get("owner", ""))
		if str(f.net.down_of(dev, tk)) != "" or _lies(f.net, id):
			low.append(id)
	if b.is_empty() or (a.is_empty() and not (at is Vector2)):
		return {}
	var got: Dictionary = Cover.from_point(rec, toks, at, b, low) if at is Vector2 else Cover.between(rec, toks, a, b, low, "burst" if area else "aim")
	# 2024's Smite of Protection: Half Cover for the players in that paladin's aura (core/class_play.gd smite_aura).
	if int(got.get("n", 0)) < 2 and not _monster(b) and not b.has("of"):
		for x in toks:
			if x.get("aura") is Array and x.aura.size() > 3 and x.aura[3] and gap(x, b) * f.net.grid_feet() <= int(x.aura[1]):
				return {"n": 2, "why": "%s's Smite of Protection" % str(x.get("name", "a paladin")), "by": "aura"}
	return got

# Lying down in its fight: Prone or Unconscious.
static func _lies(net, id: String) -> bool:
	for f in [net.fight] + net.held:
		if f is Dictionary:
			for c in load("res://core/fight.gd").entry(f, id).get("conds", []):
				if (str(c.get("n", "")) if c is Dictionary else str(c)) in ["Prone", "Unconscious"]:
					return true
	return false

# Whether a foe I can see is within 5 ft of this one (2014's Acid Splash, its second creature).
static func foe_beside(tree: SceneTree, id: String) -> bool:
	var f := table_toks(tree)
	var tg: Array = f.toks.filter(func(tk): return tk is Dictionary and str(tk.get("id", "")) == id)
	var hides := hides_of(f)
	return tg.size() > 0 and f.net != null and f.toks.any(func(tk): return tk is Dictionary and str(tk.get("id", "")) != id and _monster(tk) and not (tk.has("hp") and int(tk.hp) <= 0) \
		and gap(tg[0], tk) * maxi(1, int(f.net.grid_feet())) <= 5 and not _veiled(f, tk) and not (hides.is_valid() and hides.call(str(tk.get("id", "")))))

# Where an attack of mine is made from: my steed's token when it's the steed's (stand: its id), mine without one.
static func _stands(f: Dictionary, stand: String) -> Dictionary:
	for tk in f.toks:
		if stand != "" and tk is Dictionary and str(tk.get("id", "")) == stand:
			return tk
	return f.toks[f.mine]

# Whether my token (stand: my steed's) reaches the token with this id; true when either isn't on the map, so a missing
# token never holds an attack back.
static func can_reach(tree: SceneTree, target_id: String, reach_ft: int, stand := "") -> bool:
	var f := table_toks(tree)
	if f.mine < 0:
		return true
	for tk in f.toks:
		if tk is Dictionary and str(tk.get("id", "")) == target_id:
			return reaches(_stands(f, stand), tk, reach_ft, walls_of(f), feet_of(f.net))
	return true

# An enemy right beside my token (5 ft) while my target isn't (the user, 2026-12-10: Eri's Fire
# Bolt went to a far one; "a check for 'immediate threats', that is, if their target moved, and
# another enemy got in range, then to show the target picker again"): the nearest such, else {}.
# Asked about once: picked again with that one beside you (a far target kept on purpose), it isn't
# asked again for the same two (told).
static var _told := {}

# Who my token is fighting with (core/table_net.gd fight_mates): {} when it's in no fight.
static func _mates(tree: SceneTree, me: Dictionary) -> Dictionary:
	var net = load("res://core/table_net.gd").at(tree) if tree != null else null
	return net.fight_mates(str(me.get("id", ""))) if net != null and net.has_method("fight_mates") else {}

# Not one I'm fighting: my token's in a fight and they aren't in it. That's another room's fight (the
# party split), and those in no fight at all (the user's test, 2026-12-20: Bee's "Who are you
# attacking?" listed every bandit on the map, the ones in other rooms behind the fog too).
static func _left_out(mates: Dictionary, id: String) -> bool:
	return not mates.is_empty() and not mates.has(id)

# Hidden from this player by the DM's hand (ui/map_eye.gd): no hint may tell of it.
static func _veiled(f: Dictionary, tk: Dictionary) -> bool:
	return load("res://ui/fx/map_shade.gd").veiled(tk) and not (f.net != null and f.net.is_dm())

static func threat_near(tree: SceneTree, target_id: String, stand := "") -> Dictionary:
	var f := table_toks(tree)
	if f.mine < 0 or target_id == "":
		return {}
	var me := _stands(f, stand)
	var walls := walls_of(f)
	var mates := _mates(tree, f.toks[f.mine])
	var hides := hides_of(f)
	var best := {}
	var best_d := 2
	for tk in f.toks:
		if not (tk is Dictionary) or not _monster(tk) or str(tk.get("id", "")) == "" or _left_out(mates, str(tk.get("id", ""))):
			continue
		if (tk.has("hp") and int(tk.hp) <= 0) or _veiled(f, tk):
			continue
		var d := gap(me, tk)
		if d <= 1 and walled(walls, me, tk):
			d = 99  # across a wall, a window or a shut door isn't beside you
		if str(tk.id) == target_id:
			if d <= 1:
				return {}  # your target is beside you too
			continue
		if d < best_d and not _told.has(target_id + "|" + str(tk.id)) and not (hides.is_valid() and hides.call(str(tk.id))):  # (nor one this player doesn't see)
			best = tk
			best_d = d
	return best

# How many monsters stand right beside my token (5 ft, alive, no wall between): Grapple and Shove
# ask who when there's more than one (the user, 2026-12-11).
static func beside_count(tree: SceneTree) -> int:
	var f := table_toks(tree)
	if f.mine < 0:
		return 0
	var me: Dictionary = f.toks[f.mine]
	var walls := walls_of(f)
	var mates := _mates(tree, me)
	var hides := hides_of(f)
	var n := 0
	for tk in f.toks:
		if tk is Dictionary and _monster(tk) and str(tk.get("id", "")) != "" and not _left_out(mates, str(tk.get("id", ""))) and not (tk.has("hp") and int(tk.hp) <= 0) \
				and gap(me, tk) <= 1 and not walled(walls, me, tk) and not _veiled(f, tk) and not (hides.is_valid() and hides.call(str(tk.id))):
			n += 1
	return n

# Someone on my side within 5 ft of a target, for Sneak Attack (core/play.gd sneak_now): another player
# or a steed, not incapacitated, not down, in my fight when I'm in one. Their name, "" for nobody, null
# when it can't be told (either of us isn't on the table's map).
# An NPC's mood stays with the DM, so one counts here once the DM has aimed it at that very target: then it's "another
# enemy of the target" (2014), "on your side in combat" (2024's Ally). In 2014 a monster turned on it is its enemy too.
static func ally_by(tree: SceneTree, target_id: String):
	var f := table_toks(tree)
	if f.mine < 0 or target_id == "":
		return null
	var tg := {}
	for tk in f.toks:
		if tk is Dictionary and str(tk.get("id", "")) == target_id:
			tg = tk
	if tg.is_empty():
		return null
	var mates := _mates(tree, f.toks[f.mine])
	var fight: Dictionary = f.net.my_fight() if f.net != null and f.net.has_method("my_fight") else {}
	var Fight = load("res://core/fight.gd")
	var hides := hides_of(f)
	var y14: bool = f.net != null and f.net.ch is Dictionary and load("res://core/edition.gd").of(f.net.ch) == "2014"
	for i in f.toks.size():
		var tk = f.toks[i]
		if tk is Dictionary and _monster(tk) and (str(tk.get("target", "")) != target_id or str(tk.get("id", "")) == target_id or not (y14 or str(tk.get("npc", "")) != "") or _veiled(f, tk) or (hides.is_valid() and hides.call(str(tk.get("id", ""))))):
			continue  # (one this player doesn't see isn't named, so it isn't counted)
		if i == f.mine or not (tk is Dictionary) or gap(tk, tg) > 1 or (tk.has("hp") and int(tk.hp) <= 0) or (f.net != null and f.net.role == "host" and not f.net.present(tk)):
			continue
		var steed: bool = tk.get("steed", false) == true
		if (tk.has("of") and not steed) or (not steed and _left_out(mates, str(tk.get("id", "")))):
			continue  # a summoned weapon is no creature; one who isn't in this fight isn't there
		var conds: Array = Fight.entry(fight, str(tk.get("id", ""))).get("conds", [])
		if conds.any(func(c): return (str(c.get("n", "")) if c is Dictionary else str(c)) in load("res://core/play.gd").INCAPACITATING):
			continue
		return str(tk.get("name", "an ally"))
	return ""

# An NPC that isn't going for anyone of the party: whether it's an enemy only the DM knows.
static func bystander(toks: Array, tk: Dictionary) -> bool:
	return str(tk.get("npc", "")) != "" and not toks.any(func(o): return o is Dictionary and str(o.get("id", "")) == str(tk.get("target", "-")) and not _monster(o))

static func told(target_id: String, threat_id: String) -> void:
	_told[target_id + "|" + threat_id] = true

# Not a player's: a monster or NPC the DM put down (with a picture or without).
static func _monster(tk: Dictionary) -> bool:
	return not tk.get("me", false) and str(tk.get("owner", "")) == "" and not tk.has("of")  # of: a player's summoned weapon

static func _span(tk: Dictionary) -> int:
	return Monsters.squares(Monsters.token_size(tk))

# Squares between two tokens' edges, as ui/dm_card.gd's gap.
static func gap(a: Dictionary, b: Dictionary) -> int:
	var na := _span(a)
	var nb := _span(b)
	var dx := maxi(0, maxi(int(b.get("c", 0)) - (int(a.get("c", 0)) + na - 1), int(a.get("c", 0)) - (int(b.get("c", 0)) + nb - 1)))
	var dy := maxi(0, maxi(int(b.get("r", 0)) - (int(a.get("r", 0)) + na - 1), int(a.get("r", 0)) - (int(b.get("r", 0)) + nb - 1)))
	return maxi(dx, dy)

func setup(tree: SceneTree, theme: Dictionary, what: String, reach_ft: int, max_ft := -1, from_id := "") -> bool:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	_find(tree)
	_from = from_id
	# Only those in my fight (mine, or the weapon's caster's), when I'm in one: not another room's
	# (the party split), nor those in none (_left_out).
	var who := str(_toks[_mine].get("id", "")) if _mine >= 0 else from_id
	var mates: Dictionary = _net.fight_mates(who) if _net != null and _net.has_method("fight_mates") else {}
	if from_id != "":
		_mine = -1
		for k in _toks.size():
			if str(_toks[k].get("id", "")) == from_id:
				_mine = k
	if _mine < 0:
		return false
	var me: Dictionary = _toks[_mine]
	var now := str(me.get("target", "")) if from_id == "" else ""
	me = _stands({"toks": _toks, "mine": _mine}, _stand)
	var feet := feet_of(_net)
	var reach := maxi(1, reach_ft / feet)
	var walls := walls_of({"map": _map, "net": _net})  # a summoned weapon flies over them (core/table_net.gd summon_path)
	var rows := []
	var hides := hides_of({"map": _map, "net": _net})
	for i in _toks.size():
		var tk: Dictionary = _toks[i]
		# (A troll at 0 isn't dead: "the troll dies only if it starts its turn with 0 hit points and doesn't regenerate".)
		var downed: bool = tk.has("hp") and int(tk.hp) <= 0
		if not _monster(tk) or str(tk.get("id", "")) == "" or (downed and not (from_id == "" and TurnDue.clings(_net, str(tk.id)))) or _left_out(mates, str(tk.id)):
			continue
		if hides.is_valid() and hides.call(str(tk.id)):
			continue  # not drawn on my map (under the fog, or in the dark): not in the list either
		if not _again and _picked.any(func(x): return str(x.get("id", "")) == str(tk.id)):
			continue  # ask_more: picked already
		rows.append({"tk": tk, "i": i, "down": downed, "far": gap(me, tk), "walled": from_id == "" and walled(walls, me, tk, reach_ft > 10),
			# Cover, as the DM's card will count it: not for a melee swing you'd walk up for first.
			"cover": int(cover_of(tree, str(me.get("id", "")), str(tk.id)).get("n", 0)) if from_id == "" and (reach_ft > 10 or gap(me, tk) <= reach) else 0})
	if _again and rows.size() < 2:
		return false  # nobody else it could go at
	# The one you're already attacking first, then the nearest.
	rows.sort_custom(func(x, y):
		var xa: bool = str(x.tk.id) == now
		var ya: bool = str(y.tk.id) == now
		if xa != ya:
			return xa
		if x.down != y.down:
			return y.down  # those still up first
		return x.far < y.far)
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.45)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, _finish.bind({"cancel": true}))
	# Its top drags it, and it stays where it's put (the user, 2026-12-10; ui/kit.gd drag_keep).
	var head := K.VB(4, [K.grip(t), K.L(what, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}), K.L(_question if _question != "" else ("Who does it go for?" if from_id != "" else "Who are you attacking?"), t.fh, 18, t.text,
		HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true} if _picked.size() else {})])  # (ask_more's is long: "Second target (Blindness/Deafness, 2 of 3)")
	head.name = "Grip"
	if _why != "":
		var why := K.L(_why, t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		why.name = "Why"
		head.add_child(why)
	if _picked.size():
		var pk := K.L("Picked: %s.%s" % [", ".join(_picked.map(func(x): return str(x.get("name", "")))), (" " + _note) if _note != "" else ""], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		pk.name = "Picked"
		head.add_child(pk)
	var v := K.VB(6, [head])
	# No map on this screen (a phone held upright): a still picture of the table's map above the
	# list, names over the tokens, to see who's where (the user's pick A, 2026-12-08).
	if _map == null and _net != null:
		var pic: Control = load("res://ui/map_still.gd").make(_net, _net.ch, t, {now: true} if now != "" else {})
		if pic != null:
			pic.custom_minimum_size = Vector2(0, clampf(tree.root.get_visible_rect().size.y * 0.3, 150 * K.S, 360 * K.S))
			v.add_child(pic)
			_pic = pic
	var list := K.VB(6)
	var most := maxi(1, (max_ft if max_ft > 0 else reach_ft) / feet)  # squares it reaches at all
	var greyed := false
	for row in rows:
		var cur: bool = str(row.tk.id) == now
		if cur and (int(row.far) > most or row.walled):
			list.add_child(_out_row(row, what, max_ft if max_ft > 0 else reach_ft))
		else:
			list.add_child(_row(row, reach, cur, most))
			greyed = greyed or int(row.far) > most
	if rows.is_empty():
		list.add_child(K.L(("No other monsters in your fight." if _picked.size() else "No monsters in your fight.") if not mates.is_empty() else ("No other monsters on the map." if _picked.size() else "No monsters on the map."), t.fb, 13, t.text2))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	var vs := tree.root.get_visible_rect().size
	v.add_child(sc)
	if greyed and from_id != "" and _picked.is_empty() and _question == "":
		v.add_child(K.L("Greyed: farther than it can go and still hit (%d ft, then 5 ft). Picked anyway, it goes as far as it can." % (reach_ft - 5),
			t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif greyed:
		# Past its reach, greyed (the user, 2026-12-09); still there to pick: the app never stops anyone.
		v.add_child(K.L("Greyed: farther than %s reaches (%s)." % [what if what != "" else "it", reach_words(max_ft if max_ft > 0 else reach_ft, feet)],
			t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var none := K.L(("The rest at %s" % str(_picked[-1].get("name", "it"))) if _again else ("That's all" if _picked.size() else "Nobody in particular"), t.fb, 14, t.accent)
	none.custom_minimum_size.y = 34 * K.S
	none.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(none, _finish.bind({"done": true}) if _picked.size() else _pick.bind(""))
	v.add_child(none)
	var card := K.P(t.sheet, v, [16, 12, 16, 10])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var w := K.pick_width(vs)
	card.custom_minimum_size.x = w
	add_child(card)
	card.name = "Card"
	K.drag_keep(card, head, "pick")
	# Measured once it's in the tree (before, the rows aren't their full height yet).
	var place := func(): K.place_card(self, card, sc, list, w, "pick")
	place.call_deferred()
	tree.process_frame.connect(place, CONNECT_ONE_SHOT)
	return true

# A token's face as on the map: its picture in a circle, else its colour (ui/heal_pick.gd and
# ui/map_still.gd's area list too). ring: its ring's colour on the map or the still picture above
# the list (the user, 2026-12-09: "the list needs the same ring colors"); the faint white rim
# when it has none. pic: a player's own picture (ui/moment_people.gd).
static func token_face(tk: Dictionary, initial := "", ring := Color(1, 1, 1, 0.5), pic: Texture2D = null) -> Control:
	var tex: Texture2D = pic if pic != null else load("res://ui/map_view.gd").monster_pic(str(tk.get("art", "")))
	return K.drawn(Vector2(40, 40), func(c: Control):
		var at := c.size / 2.0
		var r := c.size.x / 2.0 - 2 * K.S
		if tex != null:
			var pts := K.frame_points("circle", at, r)
			var ts := Vector2(tex.get_size())
			var side := minf(ts.x, ts.y)
			var o := Vector2((ts.x - side) / 2.0, (ts.y - side) * 0.25)
			var uvs := PackedVector2Array()
			for q in pts:
				uvs.append((o + (Vector2(0.5, 0.5) + (q - at) / (2.0 * r)) * side) / ts)
			c.draw_colored_polygon(pts, Color.WHITE, uvs, tex)
		else:
			c.draw_circle(at, r, Color(str(tk.get("color", "#888888"))))
			if initial != "":
				var f: Font = K.font("IBMPlexSans", 600)
				var fs := int(16 * K.S)
				var w := f.get_string_size(initial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				c.draw_string(f, at + Vector2(-w / 2.0, fs * 0.36), initial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		if ring.a < 0.9:
			c.draw_arc(at, r, 0, TAU, 32, ring, 1.2 * K.S, true)
		else:
			c.draw_arc(at, r - 0.5 * K.S, 0, TAU, 40, Color(0, 0, 0, 0.7), 4.5 * K.S, true)  # as the map: a dark edge
			c.draw_arc(at, r - 0.5 * K.S, 0, TAU, 40, ring, 2.8 * K.S, true))

# The colour a token's ring has where the player sees it: the still picture's (each its own, as
# drawn above the list), else the map's own (its colour; a picture's rim).
static func ring_color(pic, tk: Dictionary) -> Color:
	if pic != null and is_instance_valid(pic) and pic.has_method("ring_for"):
		return pic.ring_for(str(tk.get("id", "")))
	if str(tk.get("color", "")) != "":
		return Color(str(tk.color))
	return Color(load("res://ui/map_view.gd").COLORS[0])  # the map's own when none was picked

# One monster: its face, name, how far, "in reach" (or "in range") outlined; past what it reaches at
# all (most, in squares: a bow's long range), greyed; between the two, "long range".
func _row(row: Dictionary, reach: int, current: bool, most := 9999) -> Control:
	var tk: Dictionary = row.tk
	var near: bool = int(row.far) <= reach and not row.get("walled", false)
	var face := token_face(tk, str(tk.get("name", "?")).left(1).to_upper(), ring_color(_pic, tk))
	var mid := K.VB(2, [K.L(str(tk.get("name", "")), t.fb, 15, t.text)])
	if current:
		mid.add_child(K.L("your target now", t.fb, 12, t.accent))
	if row.get("down", false) == true:
		mid.add_child(K.L("down", t.fb, 12, t.danger))
	if int(row.get("cover", 0)) > 0 and not row.get("walled", false):
		var cv := K.L("%s (+%d AC)" % [Cover.WORDS[int(row.cover)], int(row.cover)], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
		cv.name = "Cover"
		mid.add_child(cv)
	var far := int(row.far)
	var where := ("in reach" if reach <= 2 else "in range") if near else ("behind a wall" if row.get("walled", false) else ("long range" if far <= most else "%d square%s" % [far, "" if far == 1 else "s"]))
	var hb := K.HB(10, [K.center_v(face), K.expand(K.center_v(mid)), K.center_v(K.L(where, t.fb, 12, t.accent if near else t.text2, HORIZONTAL_ALIGNMENT_RIGHT))])
	var p := K.P({"fill": Color(t.accent, 0.12 if current else 0.06), "radius": 10, "border": Color(t.accent, 0.9 if near else 0.25), "bw": 2.0 if near else 1.0}, hb, [10, 6, 10, 6])
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(p, _pick.bind(str(tk.get("id", ""))))
	if far > most:
		p.modulate.a = 0.5
		p.set_meta("greyed", true)
	return p

# Your target, out of reach (the user's pick B, 2026-12-09, mockups/shots/app/reach-ask-options.png):
# its row in red, "Your Mace reaches 1 square. Did you move your token?", Move first (nothing
# rolled; the sheet brings the map up) and Attack anyway. The others in the list, as ever.
func _out_row(row: Dictionary, what: String, ft: int) -> Control:
	var tk: Dictionary = row.tk
	var far := int(row.far)
	# Wrapped and clipped, so a narrow phone (360 wide) never pushes the card past the screen.
	var mid := K.VB(2, [K.L(str(tk.get("name", "")), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
		K.L("your target · %d square%s" % [far, "" if far == 1 else "s"], t.fb, 12, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	# Behind a wall (in range or not): a wall, a window or a shut door between you (the user,
	# 2026-12-10: Eri's Fire Bolt flew out of her room at an old target).
	var wall: bool = row.get("walled", false)
	var top := K.HB(10, [K.center_v(token_face(tk, str(tk.get("name", "?")).left(1).to_upper(), ring_color(_pic, tk))), K.expand(K.center_v(mid)), K.center_v(K.L("behind a wall" if wall else "out of reach", t.fb, 12, t.danger, HORIZONTAL_ALIGNMENT_RIGHT))])
	var said := K.L(("A wall is between you and %s. Did one of you move?" % str(tk.get("name", "it"))) if wall else "%s reaches %s. Did you move your token?" % [("Your " + what) if what != "" else "It", reach_words(ft, feet_of(_net))], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var move := _btn("Move first")
	K.on_tap(move, _finish.bind({"cancel": true, "move": true}))
	var anyway := _btn("Attack anyway")
	K.on_tap(anyway, _pick.bind(str(tk.get("id", ""))))
	var p := K.P({"fill": Color(t.danger, 0.08), "radius": 10, "border": Color(t.danger, 0.6), "bw": 1.5},
		K.VB(8, [top, said, K.HB(8, [K.expand(move), K.expand(anyway)])]), [10, 8, 10, 10])
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.set_meta("out_of_reach", str(tk.get("id", "")))
	return p

func _btn(text: String) -> Control:
	var b := K.P({"fill": Color(t.accent, 0.08), "radius": 12, "border": Color(t.accent, 0.7), "bw": 1.5}, K.L(text, t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 8, 12, 8])
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.custom_minimum_size.y = 40 * K.S
	return b

# "1 square", "2 squares" (melee, a reach weapon), else feet ("120 ft", a bow's "600 ft").
static func reach_words(ft: int, feet := 5) -> String:
	var n := maxi(1, ft / feet)
	return ("%d square%s" % [n, "" if n == 1 else "s"]) if n <= 2 else "%d ft" % ft

# Aim my token (the map's own aim when it's on screen: it knows host from guest), then answer.
# By id, found again now: tokens may have come or gone while the list was open (review, 2026-12-07).
func _pick(id: String) -> void:
	var nm := ""
	if _from != "" or _picked.size():  # a summoned weapon's, or ask_more's: my token's aim stays
		for tk in _toks:
			if id != "" and str(tk.get("id", "")) == id:
				nm = str(tk.get("name", ""))
		_finish({"id": id if nm != "" else "", "name": nm})
		return
	if _map != null and is_instance_valid(_map) and _map.is_inside_tree():
		var toks: Array = _map._tokens()
		var mine: int = _map._my_token()
		var j := -1
		for k in toks.size():
			if id != "" and str(toks[k].get("id", "")) == id:
				j = k
				nm = str(toks[k].get("name", ""))
		if mine >= 0:
			_map.aim(mine, j)
	elif _net != null:
		for tk in _net.table_tokens():
			if id != "" and str(tk.get("id", "")) == id:
				nm = str(tk.get("name", ""))
		_net.aim_my_token(id)
	_finish({"id": id if nm != "" else "", "name": nm})

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		_finish({"cancel": true})
		get_viewport().set_input_as_handled()

func _finish(r: Dictionary) -> void:
	if _sent:
		return
	_sent = true
	queue_free()
	done.emit(r)
