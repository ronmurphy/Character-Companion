# A fight's turn order (the user's picks, 2026-12-07: mockups/shots/app/turn-order-options.png,
# the turn bar A or the list B, each person's choice): who's in it, their initiative, whose turn,
# the round, and conditions with rounds left. Plain data, the same on every device: the host keeps
# it (core/table_net.gd) and sends it whole after every change. No drawing here.
#
# f: {on, id, round (0 = rolling initiative, not started), cur (an entry's id, "" before the
#     start), list: [entry...] in turn order, area (a fight in one room: {room: its id} or
#     {box: [c, r, w, h]}; none: the whole map), out: [ids the DM left out],
#     t0 (the game clock's second its round 1 began: core/table_net.gd _clock_round)}
# entry: {id (the token's), name, dev (the player's device, "" for a monster), art, color,
#         init (int, or null while waiting for the player's roll), d (the d20), tie (Dex score),
#         conds: [{n, left (rounds; -1 = until removed)}],
#         surp ("2014" or "2024": surprised, by that year's rule), surp_over (2014: its first turn is over)}
extends RefCounted

const Monsters := preload("res://core/monsters.gd")
const Bodies := preload("res://core/bodies.gd")
const Walls := preload("res://core/walls.gd")
const U := preload("res://core/util.gd")
const TurnHarm := preload("res://core/turn_harm.gd")
const ROUND_SECS := 6  # a round of the game clock (core/clock.gd)

static func new_fight() -> Dictionary:
	return {"on": true, "id": Crypto.new().generate_random_bytes(4).hex_encode(), "round": 0, "cur": "", "list": [],
		"at": Time.get_unix_time_from_system()}  # when it began: the rewards count the hits after it

# A token whose creature is Invisible (a potion, a ring, the spell): faded on every map, so the
# table sees it (the user's test, 2026-12-13). This device's own token from its sheet (my_ch); a
# player's from the fight's conditions, or outside a fight from the sheets the DM's device has.
static func invisible(tk: Dictionary, n, my_ch: Dictionary) -> bool:
	if load("res://core/hide.gd").on_token(tk, n, my_ch) > 0:
		return true  # hidden (the Hide action): faded too
	var Play = load("res://core/play.gd")
	var owner := str(tk.get("owner", ""))
	if tk.get("me", false) or (n != null and owner != "" and owner == str(n.device_id())):
		return not my_ch.is_empty() and Play.has_condition(my_ch, "Invisible")
	if n == null:
		return false
	if not n.in_fight():
		var sh: Dictionary = n.sheet_for(owner) if owner != "" else {}
		return not sh.is_empty() and Play.has_condition(sh, "Invisible")
	var e: Dictionary = entry(n.fight, str(tk.get("id", "")))
	return not e.is_empty() and not lit(e) and (e.get("conds", []) as Array).any(func(c): return c is Dictionary and str(c.get("n", "")) == "Invisible")

static func entry(f: Dictionary, id: String) -> Dictionary:
	for e in f.get("list", []):
		if str(e.get("id", "")) == id:
			return e
	return {}

static func index_of(f: Dictionary, id: String) -> int:
	var l: Array = f.get("list", [])
	for i in l.size():
		if str(l[i].get("id", "")) == id:
			return i
	return -1

# A monster's initiative bonus and Dex score, from its stat block (Dex modifier).
static func monster_dex(art: String) -> int:
	var ab = Monsters.stats(art).get("abilities", [])
	return int(ab[1]) if ab is Array and ab.size() > 1 else 10

static func mod(score: int) -> int:
	return floori((score - 10) / 2.0)

# What a monster adds to its initiative d20. SRD 5.2 gives each creature its own ("Initiative +12
# (22)" for an Adult Red Dragon, whose Dexterity is +0; tools/srd_monsters.py); SRD 5.1: its Dexterity.
static func monster_init(tk: Dictionary) -> int:
	var st := Monsters.of(tk)
	return int(st.init) if st.has("init") else mod(monster_dex(str(tk.get("art", ""))))

# An entry for a token: a player's waits for their roll; a monster rolls at once. surp: surprised, by
# this year's rule ("": it isn't); 2024's is disadvantage on this roll. kinds: the d20s already rolled
# for its kind (both years: "the GM makes one roll for an entire group of identical creatures"), {} at
# first and kept by the caller; null: each its own roll. With ALL in it (shared), every enemy has that
# d20 and its own bonus. Those that share a roll have the same `pack`: their kind, or ALL. mod: the bonus.
static func entry_for(tk: Dictionary, host_dev: String, surp := "", kinds = null) -> Dictionary:
	var dev := str(tk.get("owner", ""))
	if tk.get("me", false):
		dev = host_dev
	var e := {"id": str(tk.get("id", "")), "name": str(tk.get("name", "")), "dev": dev, "art": str(tk.get("art", "")),
		"color": str(tk.get("color", "")), "init": null, "d": 0, "tie": 10, "conds": []}
	if surp != "":
		e["surp"] = surp
	if dev == "":
		var two := [randi_range(1, 20), randi_range(1, 20)]
		var kind := "%s/%s" % [str(e.art), str(tk.get("ed", ""))]
		var bonus := monster_init(tk)
		e.tie = monster_dex(str(e.art))
		if kinds is Dictionary and str(tk.get("npc", "")) == "":  # an NPC is somebody: their own roll
			if kinds.has(ALL):
				two = kinds[ALL]
				e["pack"] = ALL
			elif str(e.art) != "":
				if kinds.has(kind):
					two = kinds[kind]
				else:
					kinds[kind] = two
				e["pack"] = kind
		e.d = two[0]
		e.init = int(e.d) + bonus
		e["mod"] = bonus
		e["two"] = two
		if unseen_24(tk):
			e["keen"] = true
		if surp == "2024" or e.has("keen"):
			_init_lower(e, surp == "2024")
	return e

# SRD 5.2, Invisible: "If you're Invisible when you roll Initiative, you have Advantage on the roll." Of the monsters, one
# that always is: the invisible stalker, "The stalker has the Invisible condition". (2014's rule gives nothing.)
static func unseen_24(tk: Dictionary) -> bool:
	var st := Monsters.of(tk)
	return str(st.get("ed", "")) == "2024" and (st.get("traits", []) as Array).any(func(x): return x is Dictionary and str(x.get("name", "")) == "Invisibility" and str(x.get("desc", "")).contains("has the Invisible condition"))

# One d20 for every enemy (the house rule mon_init "all"; the user, 2026-12-22: "some DMs do all enemies
# use the same init (i do this)", then "the bonuses uses their own monster types, say you have 4 goblins,
# and 1 dragon, the dragon uses it's own bonus, the goblin, their own").
const ALL := "*"

# The d20s shared as a fight starts, or as more come: {} by kind, ALL's one, null each its own.
static func shared(how: String):
	return {ALL: [randi_range(1, 20), randi_range(1, 20)]} if how == "all" else ({} if how == "group" else null)

# Those that share id's roll, itself among them, in the turn order.
static func mates(f: Dictionary, id: String) -> Array:
	var p := str(entry(f, id).get("pack", ""))
	if p == "":
		return [id]
	return f.get("list", []).filter(func(e): return str(e.get("pack", "")) == p).map(func(e): return str(e.id))

# "Goblin × 4", "Every enemy" (one d20 for all), or its own name when it's alone.
static func mates_name(e: Dictionary, n: int) -> String:
	if n <= 1:
		return str(e.get("name", "?"))
	if str(e.get("pack", "")) == ALL:
		return "Every enemy"
	return "%s × %d" % [str(Monsters.stats(str(e.get("art", ""))).get("name", e.get("name", "?"))), n]

# A monster's roll with 2024's surprise (on: the lower of its two d20s) or without (its first).
static func _init_lower(e: Dictionary, on: bool) -> void:
	if not (e.get("two") is Array) or e.get("init") == null or int(e.get("d", 0)) <= 0:
		return  # typed by the DM: theirs stands
	var bonus := int(e.init) - int(e.d)
	var keen: bool = e.get("keen", false) == true  # Invisible in 2024: advantage, and both cancel out
	e.d = int(e.two[0]) if on == keen else (mini(int(e.two[0]), int(e.two[1])) if on else maxi(int(e.two[0]), int(e.two[1])))
	e.init = int(e.d) + bonus

# ---------- Surprise (the user's go, 2026-12-22) ----------
# SRD 5.1: "If you're surprised, you can't move or take an action on your first turn of the combat,
# and you can't take a reaction until that turn ends." SRD 5.2: "that combatant has Disadvantage on
# their Initiative roll", and nothing more. The DM says who (ui/fight_pick.gd for a side, the
# conditions list for one: ui/turn_ui.gd). The marks go when round 2 begins (next).

# 2014: no move, action, bonus action or reaction yet.
static func cant_yet(e: Dictionary) -> bool:
	return str(e.get("surp", "")) == "2014" and not e.get("surp_over", false)

# Caught by surprise as this fight began, and it's still the first round (a bugbear's Surprise Attack).
static func caught(f: Dictionary, e: Dictionary) -> bool:
	return str(e.get("surp", "")) != "" and int(f.get("round", 0)) <= 1

# The turn order's word for it: while it still changes something (2024's only before the first turn).
static func surprised_now(f: Dictionary, e: Dictionary) -> bool:
	return cant_yet(e) or (str(e.get("surp", "")) == "2024" and int(f.get("round", 0)) == 0)

# Whether its first turn is over, or under way with on.
static func had_turn(f: Dictionary, e: Dictionary) -> bool:
	var r := int(f.get("round", 0))
	return r >= 2 or e.get("surp_over", false) == true or (r == 1 and index_of(f, str(e.get("id", ""))) < index_of(f, str(f.get("cur", ""))))

# Whether the DM can still say it's surprised, or not after all: before it can't change anything more.
static func surprise_open(f: Dictionary, e: Dictionary, year: String) -> bool:
	return not e.is_empty() and (int(f.get("round", 0)) == 0 if year == "2024" else not had_turn(f, e))

# One creature surprised (year) or not after all (""). 2024: a monster's roll changes with it; a player
# who rolled already is asked again. True when something changed.
static func set_surprise(f: Dictionary, id: String, year: String) -> bool:
	var e := entry(f, id)
	if e.is_empty() or str(e.get("surp", "")) == year:
		return false
	var roll := "2024" in [str(e.get("surp", "")), year]
	e.erase("surp")
	e.erase("surp_over")
	if year != "":
		e["surp"] = year
	if roll and e.get("init") != null and not e.has("ord"):  # in the party's order: nobody rolls
		f.list.erase(e)
		if str(e.get("dev", "")) != "":
			e.init = null
			e.d = 0
		else:
			_init_lower(e, year == "2024")
		_insert(f, e)
	return true

# The DM starts a fight with the tokens on the map: all of them, or those in ids (a fight in one
# room, the user as a DM, 2026-12-13: "the dm should pick the room, then roll for the player and the
# enemies in that room"; ui/fight_pick.gd). area: that room or box, kept so whoever comes into it
# later joins; out: those in it the DM left out (they don't join by being there). inside: whether a
# token stands in the area (follow_tokens): those that do leave the fight when they walk out.
# surp: who's surprised, {id: the year whose rule holds for it}; how: the monsters' rolls, "group" (one
# per kind), "all" (one d20 for every enemy) or "each".
static func start(tokens: Array, host_dev: String, ids: Array = [], area := {}, out: Array = [], inside := Callable(), surp := {}, how := "each") -> Dictionary:
	var f := new_fight()
	var keep := {}
	for x in ids:
		keep[str(x)] = true
	var kinds = shared(how)
	if not area.is_empty():
		f["area"] = area
	if not out.is_empty():
		f["out"] = out.map(func(x): return str(x))
	for tk in tokens:
		if tk is Dictionary and str(tk.get("id", "")) != "" and not tk.has("of"):  # a player's summoned weapon: no turn of its own
			if (keep.is_empty() or keep.has(str(tk.id))) and not Bodies.fallen(tk):  # one that fell before: its XP counted then
				var e := entry_for(tk, host_dev, str(surp.get(str(tk.id), "")), kinds)
				if not area.is_empty() and inside.is_valid() and inside.call(tk):
					e["inside"] = true
				_insert(f, e)
	return f

# The fight's room is gone (the DM erased it, or merged it into another): its area can't say who's
# inside any more (the review, 2026-12-14: everyone 'walked out' and the fight ended on the next move).
static func area_gone(area: Dictionary, rooms: Array) -> bool:
	if area.is_empty() or area.get("box") is Array:
		return false
	var rid := str(area.get("room", ""))
	return rid == "" or not rooms.any(func(rm): return rm is Dictionary and str(rm.get("id", "")) == rid)

# Whether a token stands in the fight's area (its middle in the room, inner rooms not counted, or
# in the box). rooms: the map's (core/walls.gd rooms_of).
static func in_area(area: Dictionary, rooms: Array, tk: Dictionary) -> bool:
	if not (tk.has("c") and tk.has("r")):
		return false
	var n := Monsters.squares(Monsters.token_size(tk))
	var mid := Vector2(int(tk.c), int(tk.r)) + Vector2(n, n) * 0.5
	var b = area.get("box")
	if b is Array and b.size() == 4:
		return Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3])).has_point(mid)
	var rid := str(area.get("room", ""))
	for ri in rooms.size():
		if str(rooms[ri].get("id", "")) == rid and rid != "":
			return Walls.in_area(rooms, ri, mid)
	return false

# Tokens added or removed on the map during the fight: new ones join (a monster rolls at once),
# gone ones leave. A fight in one room (f.area): only those that come into it join (inside:
# Callable(token) -> bool), and a copy of one in the fight; those the DM left out (f.out) don't.
# A player who walks out of the room leaves the fight (the user as a DM, 2026-12-13: "i just moved
# jenna, by her map, out of the room the fight was happening in. she should have left the combat");
# their entry is kept in f.went, so walking back in brings their initiative back, and the rewards
# still count them. Only one who stood in the room leaves: one the DM put in from next door (an
# archer in the doorway) stays until they've been in. Monsters stay (the DM moves them: a chase).
# on_turn: the one whose turn it is stays in it until the turn ends, however far they go (the user's pick A,
# 2026-12-29: a horse's Dash took a rider out of the fight halfway through their turn), marked "off" while they're out,
# and "over" once that turn has ended (turn_over). Only that takes them out: not the DM's Back, nor another fight looked at.
# left: those who walked out are added to it. busy: ids in another fight (the party split, more
# than one fight at once): they don't join this one. how: as start's; those of a kind that join together
# share a roll, and with "all" they have the d20 of the enemies already fighting. over: as remove's. True when something changed.
static func follow_tokens(f: Dictionary, tokens: Array, host_dev: String, inside := Callable(), left: Array = [], busy := {}, skip: Array = [], how := "each", on_turn := "", over := []) -> bool:
	if not f.get("on", false):
		return false
	var ids := {}
	var changed := false
	var out: Array = f.get("out", []) if f.get("out") is Array else []
	var rooms := f.has("area") and inside.is_valid()
	var kinds = shared(how)
	for tk in tokens:
		if tk is Dictionary and str(tk.get("id", "")) != "" and not tk.has("of"):
			ids[str(tk.id)] = tk
			var here: bool = rooms and inside.call(tk)
			var e := entry(f, str(tk.id))
			if e.is_empty():
				var as_id := str(tk.get("join_as", ""))
				if str(tk.id) in out or busy.has(str(tk.id)):
					continue
				if rooms and not here and (as_id == "" or entry(f, as_id).is_empty()):
					continue
				var back := _came_back(f, str(tk.id))
				if not back.is_empty():
					_insert(f, back)
				elif Bodies.fallen(tk):
					continue  # dead since an earlier fight (its loot bag may lie in this room): not in this one
				else:
					var ne := entry_for(tk, host_dev, "", kinds)
					if str(ne.get("pack", "")) == ALL:
						for o in f.list:
							if str(o.get("pack", "")) == ALL and int(o.get("d", 0)) > 0:  # the d20 they have
								ne.d = int(o.two[0]) if o.get("two") is Array and o.two.size() else int(o.d)  # (not o's higher or lower of two: an invisible stalker's, a surprised one's)
								ne.init = int(ne.d) + int(ne.mod)
								ne["two"] = o.get("two")
								if ne.has("keen"):
									_init_lower(ne, false)
								break
					if here:
						ne["inside"] = true
					_join(f, ne, as_id)
				changed = true
				continue
			if str(e.name) != str(tk.get("name", e.name)):
				e.name = str(tk.get("name", e.name))
				changed = true
			if str(e.get("dev", "")) == "":
				# At 0 HP, and whose encounter: kept on its entry, for when its token goes (below).
				if str(tk.id) in skip:
					e["fell"] = true
					e["enc"] = str(tk.get("enc", ""))
				else:
					e.erase("fell")
			if rooms and str(e.get("dev", "")) != "":
				if here:
					e["inside"] = true
					e.erase("over")
					if e.erase("off"):
						changed = true
				elif e.get("inside", false) and not e.has("over") and (str(e.id) == on_turn or e.get("off", false)):
					if not e.get("off", false):
						e["off"] = true
						changed = true
				elif e.get("inside", false):
					e.erase("off")
					if not (f.get("went") is Array):
						f["went"] = []
					f.went.append(e)
					left.append(e)
					remove(f, str(e.id), false, skip, over)
					changed = true
	for e in f.list.duplicate():
		if not ids.has(str(e.id)):
			# A player's token gone from the map (their phone silent too long: "Not here"): their entry
			# is kept in f.went, so coming back brings their initiative back and the rewards still
			# count them (Duet, 2026-12-17). A beaten monster's too: the DM clears the bodies off the map
			# as they fall, and the rewards then had no XP or loot for them (game night 2026-12-18).
			# A living one's just goes.
			if str(e.get("dev", "")) != "" or e.get("fell", false):
				if not (f.get("went") is Array):
					f["went"] = []
				f.went.append(e)
			remove(f, str(e.id), false, skip, over)
			changed = true
	return changed

# A player who walked out of the fight's room and back in: their entry as it was (their initiative).
static func _came_back(f: Dictionary, id: String) -> Dictionary:
	var went: Array = f.get("went", []) if f.get("went") is Array else []
	for i in went.size():
		if went[i] is Dictionary and str(went[i].get("id", "")) == id:
			var e: Dictionary = went[i]
			went.remove_at(i)
			e.erase("over")
			return e
	return {}

# A fight's name, by its players ("Bram's fight", "Eri and Jenna's fight"), else its first
# creature's: the DM's chips and notes when the party split into more than one fight.
static func label(f: Dictionary) -> String:
	var names := []
	var went: Array = f.get("went", []) if f.get("went") is Array else []
	for e in f.get("list", []) + went:  # those who walked out too: it was theirs
		if e is Dictionary and str(e.get("dev", "")) != "" and not (str(e.get("name", "")) in names):
			names.append(str(e.get("name", "?")))
	if names.is_empty():
		var l: Array = f.get("list", [])
		return "the %s fight" % str(l[0].get("name", "")) if l.size() and l[0] is Dictionary else "the other fight"
	if names.size() > 2:
		names = [", ".join(names.slice(0, -1)), names[-1]]
	return "%s's fight" % " and ".join(names)

# Whether the one whose turn it was then (was: the fight, kept as it ended) walked out as that turn ended, and not since.
static func left_then(f: Dictionary, was: Dictionary) -> bool:
	var id := str(was.get("cur", ""))
	var went: Array = f.get("went", []) if f.get("went") is Array else []
	return entry(f, id).is_empty() and went.any(func(e): return e is Dictionary and str(e.get("id", "")) == id and str(e.get("over", "")) == turn_key(was))

static func turn_key(f: Dictionary) -> String:
	return "%s/%d/%s" % [str(f.get("id", "")), int(f.get("round", 0)), str(f.get("cur", ""))]

# A turn back to a player who left as that turn ended: in it again, for the rest of it.
static func again(f: Dictionary, id: String) -> void:
	if entry(f, id).is_empty():
		var e := _came_back(f, id)
		if not e.is_empty():
			e["off"] = true
			_insert(f, e)

# Every id in a fight's turns.
static func ids_in(f: Dictionary) -> Dictionary:
	var out := {}
	for e in f.get("list", []):
		if e is Dictionary:
			out[str(e.get("id", ""))] = true
	return out

# Whether a player is still in the fight (not only monsters).
static func has_players(f: Dictionary) -> bool:
	return f.get("list", []).any(func(e): return e is Dictionary and str(e.get("dev", "")) != "")

# A copy of a monster (core/token_copy.gd) joins on its original's initiative, right after it and
# its copies before it (the rules: one roll for a group of the same monster); without its original
# in the fight, or before the original's roll, it takes its own.
static func _join(f: Dictionary, e: Dictionary, as_id: String) -> void:
	var o := entry(f, as_id) if as_id != "" else {}
	if o.is_empty() or o.init == null or str(e.dev) != "":
		_insert(f, e)
		return
	e.init = o.init
	e.d = o.d
	e.tie = o.tie
	for k in ["surp", "surp_over", "two", "pack", "mod", "keen"]:
		if o.has(k):
			e[k] = o[k]  # surprised as its original is, and sharing its roll
	e["with"] = as_id
	var l: Array = f.list
	var at := index_of(f, as_id) + 1
	while at < l.size() and str(l[at].get("with", "")) == as_id:
		at += 1
	l.insert(at, e)

# The house rule init "order" (core/table_net.gd party_list; the user's pick, 2026-12-21): the players
# don't roll; they go first, in the party's order (order: devices), then the monsters by their own
# rolls. Their initiative is set just above the highest monster's, and "ord" (1, 2, 3) is what the turn
# order shows for them. A player not in order still rolls.
static func party_first(f: Dictionary, order: Array) -> void:
	var top := 0
	for e in f.get("list", []):
		if str(e.get("dev", "")) == "" and e.get("init") != null:
			top = maxi(top, int(e.init))
	var players := []
	for d in order:
		for e in f.get("list", []):
			if str(e.get("dev", "")) == str(d) and not (e in players):
				players.append(e)
	var n := players.size()
	for i in n:
		var e: Dictionary = players[i]
		f.list.erase(e)
		e.init = top + n - i
		e.d = 0
		e["ord"] = i + 1
		_insert(f, e)

# Put an entry in its place: after everyone with a higher initiative (ties: the higher Dex);
# waiting ones (no roll yet) go last.
static func _insert(f: Dictionary, e: Dictionary) -> void:
	var l: Array = f.list
	var at := l.size()
	if e.init != null:
		for i in l.size():
			var o: Dictionary = l[i]
			if o.init == null or int(o.init) < int(e.init) or (int(o.init) == int(e.init) and int(o.tie) < int(e.tie)):
				at = i
				break
	l.insert(at, e)

# A roll came in (a player's, or the DM typing one): the entry moves to its place.
# dex: a player's Dexterity, for a tie (0: not said, by an older app: 10 as before).
static func set_init(f: Dictionary, id: String, total: int, d := 0, dex := 0) -> bool:
	var i := index_of(f, id)
	if i < 0:
		return false
	var e: Dictionary = f.list[i]
	f.list.remove_at(i)
	e.init = total
	e.d = d
	if dex > 0:
		e.tie = clampi(dex, 1, 30)
	e.erase("ord")  # rolled after all: its number, not its place in the party
	e.erase("swapped")  # a new roll, a new swap
	_insert(f, e)
	return true

# 2024's Alert, Initiative Swap (SRD 5.2 p. 87): "Immediately after you roll Initiative, you can swap your
# Initiative with the Initiative of one willing ally in the same combat", neither of the two Incapacitated.
# Whom id can swap with now: the other players who have rolled. Allies roll on phones of their own, some
# later, so it's open until the first turn is taken. A friendly NPC isn't listed: the phones don't know its mood.
static func swap_with(f: Dictionary, id: String) -> Array:
	var me := entry(f, id)
	if int(f.get("round", 0)) > 0 or me.get("swapped", false) or not _can_swap(me):
		return []
	return f.get("list", []).filter(func(e): return str(e.id) != id and _can_swap(e))

static func _can_swap(e: Dictionary) -> bool:
	return str(e.get("dev", "")) != "" and e.get("init") != null and not e.has("ord") \
		and not (e.get("conds", []) as Array).any(func(c): return str(c.get("n", "")) in load("res://core/play.gd").INCAPACITATING)

# The two change places, each with the other's number and d20.
static func swap_init(f: Dictionary, id: String, with: String) -> void:
	var a := entry(f, id)
	var b := entry(f, with)
	var i := index_of(f, id)
	f.list[index_of(f, with)] = a
	f.list[i] = b
	for k in ["init", "d"]:
		var was = a.get(k)
		a[k] = b.get(k)
		b[k] = was
	a["swapped"] = true

static func waiting(f: Dictionary) -> Array:
	return f.get("list", []).filter(func(e): return e.init == null)

# The DM drags an entry to another place (index).
static func move_to(f: Dictionary, id: String, to: int) -> void:
	var i := index_of(f, id)
	if i < 0:
		return
	var e: Dictionary = f.list[i]
	f.list.remove_at(i)
	f.list.insert(clampi(to, 0, f.list.size()), e)

# Out of the fight. keep_out (the DM's Take out of the fight): it stays out while its token is on
# the map, rather than joining again with the next move (a player who left the table and comes
# back joins again). over: what wore off with it, as next's expired.
static func remove(f: Dictionary, id: String, keep_out := false, skip: Array = [], over := []) -> void:
	if keep_out:
		if not (f.get("out") is Array):
			f["out"] = []
		if not (id in f.out):
			f.out.append(id)
	var i := index_of(f, id)
	if i < 0:
		return
	if str(f.cur) == id:
		# The turn goes on as Next would take it: past a monster that's down or one not rolled yet;
		# past the end of the list, a new round (the review, 2026-12-14: the last one walking out on
		# their turn wrapped to the first in the same round, whose turn was already spent).
		var takers := _turn_takers(f, skip).filter(func(e): return str(e.id) != id)
		var nxt := ""
		for k in range(i + 1, f.list.size()):
			if f.list[k] in takers:
				nxt = str(f.list[k].id)
				break
		if nxt == "" and takers.size():
			nxt = str(takers[0].id)
			if int(f.get("round", 0)) > 0:
				f.round = int(f.round) + 1
		mast_end(f, id, over)
		if nxt != "":
			_pass_by(f, i, nxt, over)
		f.cur = nxt
		_begins(f, nxt, over)
	_hand_on(f, id, i)
	f.list.remove_at(i)
	help_end(f, id)  # out of the fight: their Help with it
	_mast_drop(f, func(_e, m): return str(m.get("by", "")) == id and _until(m) in ["", id], over)

# A condition that lasts until somebody's next turn: whose that is. at: the one after them in the order, since they left
# the fight (a body taken off the map); its turn starts as theirs would have ended.
static func _until(m: Dictionary) -> String:
	return str(m.get("at", m.get("by", ""))) if str(m.get("p", "")) in ["Stun", "Held"] and str(m.get("till", "")) in ["start", "end"] else ""

static func _hand_on(f: Dictionary, id: String, i: int) -> void:
	var l: Array = f.list
	for k in range(1, l.size()):
		var nxt: Dictionary = l[(i + k) % l.size()]
		if nxt.init == null:
			continue
		for e in l:
			for m in e.get("mast", []) if e.get("mast") is Array else []:
				if _until(m) == id:
					m.merge({"at": str(nxt.id), "till": "start"}, true)
		return

# Those in it, and the players who walked out of it since: what still lasts on them ends with it too (moments_over).
static func with_gone(f: Dictionary) -> Dictionary:
	var went: Array = f.get("went", []) if f.get("went") is Array else []
	return {"list": f.get("list", []) + went.filter(func(e): return e is Dictionary and str(e.get("dev", "")) != "")}

# The fight is over: so is what lasted until somebody's next turn, a matter of seconds. Returns it, as next's expired.
static func moments_over(f: Dictionary) -> Array:
	var over := []
	_mast_drop(f, func(_e, m): return str(m.get("p", "")) in ["Stun", "Held"] and str(m.get("till", "")) != "", over)  # (its own next turn's too)
	return over

# Who takes turns: rolled, and not a monster that's down (skip: ids of tokens at 0 HP).
static func _turn_takers(f: Dictionary, skip: Array) -> Array:
	return f.list.filter(func(e): return e.init != null and not (str(e.dev) == "" and str(e.id) in skip))

# From place i to nxt's turn: a monster that's down takes none, but what lasts until its next one ends when that would
# have come round (Duet, 2026-12-30: a dead centipede's bite poisoned for the rest of the fight).
static func _pass_by(f: Dictionary, i: int, nxt: String, over: Array) -> void:
	for k in range(1, f.list.size()):
		var x: Dictionary = f.list[(i + k) % f.list.size()]
		if str(x.id) == nxt:
			return
		if x.init != null:
			_begins(f, str(x.id), over)
			mast_end(f, str(x.id), over)

# Next turn. The one whose turn ends counts its conditions down (those at 0 drop off). The first
# Next starts round 1. Returns {expired: [{id, n}], new_round: bool}.
static func next(f: Dictionary, skip: Array = []) -> Dictionary:
	var out := {"expired": [], "new_round": false}
	var takers := _turn_takers(f, skip)
	if takers.is_empty():
		return out
	if int(f.round) == 0 or str(f.cur) == "":
		f.round = maxi(1, int(f.round))
		f.cur = str(takers[0].id)
		out.new_round = true
		return out
	var e := entry(f, str(f.cur))
	f["last"] = {"id": str(f.cur), "t": turn_key(f)}  # whose turn just ended (core/turn_due.gd)
	if not e.is_empty():
		turn_over(e, turn_key(f))
		for h in (e.get("harm", []) as Array).duplicate() if e.get("harm") is Array else []:
			if int(h.get("left", 0)) > 0:  # 2024's infernal wound: a minute
				for x in h.get("more", []):
					if x.has("left"):
						x["left"] = maxi(1, int(x.left) - 1)
				h.left = int(h.left) - 1
				if int(h.left) == 0:
					e.harm.erase(h)
					out.expired.append({"id": str(e.id), "n": str(h.name), "dev": ""})
		mast_end(f, str(e.id), out.expired)
		for c in e.conds.duplicate():
			if c.get("more") is Array:  # the same one from other effects, each with its own rounds (hold_two)
				for h in c.more:
					h.left = int(h.get("left", -1)) - (1 if int(h.get("left", -1)) > 0 else 0)
				_more_put(c, (c.more as Array).filter(func(h): return int(h.left) != 0))
			if int(c.left) > 0:
				c.left = int(c.left) - 1
				if int(c.left) == 0:
					e.conds.erase(c)
					out.expired.append({"id": str(e.id), "n": str(c.n), "dev": str(e.dev), "sec": c.get("sec", false) == true})
	# The next taker after the current one, in list order (the current may have left the list).
	var i := index_of(f, str(f.cur))
	var nxt := ""
	if i >= 0:
		for k in range(i + 1, f.list.size()):
			if f.list[k] in takers:
				nxt = str(f.list[k].id)
				break
	if nxt == "":
		nxt = str(takers[0].id)
		f.round = int(f.round) + 1
		out.new_round = true
	if i >= 0:
		_pass_by(f, i, nxt, out.expired)
	if out.new_round:  # (whose it was is gone, and nothing says when: Back brought it on again)
		_mast_drop(f, func(_e, m): return _until(m) != "" and entry(f, _until(m)).is_empty(), out.expired)
	f.cur = nxt
	if int(f.round) >= 2:
		for x in f.list:
			for k in ["surp", "surp_over", "two"]:
				x.erase(k)  # surprise is the first round's
	_begins(f, nxt, out.expired)
	return out

# A turn back (the DM's ‹ Back, core/table_net.gd "undo_next"): only what that Next changed goes back
# (whose turn, the round, rounds left, what wore off, surprise, a monster's legendary actions). What
# was put on, taken off or joined since stays. was / after: the fight just before that Next and just after it.
static func unstep(f: Dictionary, was: Dictionary, after: Dictionary) -> void:
	_put_back(f, was, after, ["list", "undo_n", "cur", "round"])
	f["cur"] = str(was.get("cur", ""))  # (as they were, even when someone taken out moved them on since)
	f["round"] = int(was.get("round", 0))
	for e in f.get("list", []):
		var a := entry(was, str(e.get("id", "")))
		var b := entry(after, str(e.get("id", "")))
		if a.is_empty() or b.is_empty():
			continue  # it came since
		_put_back(e, a, b, ["conds", "help", "help_check", "mast", "harm"])
		_harm_back(e, a, b)
		for c in a.get("conds", []):
			var cb := _cond_of(b, str(c.n))
			var cn := _cond_of(e, str(c.n))
			if cb.is_empty() and cn.is_empty():
				e.conds.append(c.duplicate())  # wore off with that Next
			elif not cb.is_empty() and not cn.is_empty() and int(cb.left) != int(c.left) and int(cn.left) == int(cb.left):
				cn.left = int(c.left)
			if not cb.is_empty() and not cn.is_empty() and cb.get("more") != c.get("more") and cn.get("more") == cb.get("more"):
				_more_put(cn, (c.get("more", []) as Array).duplicate(true))
		for k in ["help", "help_check", "mast"]:
			for x in a.get(k, []) if a.get(k) is Array else []:
				if (b.get(k) is Array and x in b[k]) or (e.get(k) is Array and x in e[k]):
					continue
				if k == "mast" and _mast_back(e, b, x):
					continue
				if not (e.get(k) is Array):
					e[k] = []
				e[k].append((x as Dictionary).duplicate())

# What goes on hurting it (core/turn_harm.gd): only what that Next wore off or counted down goes back. (The review,
# 2026-12-25: the whole list did, and a goblin set alight since stopped burning.)
static func _harm_back(e: Dictionary, was: Dictionary, after: Dictionary) -> void:
	var of := func(x: Dictionary) -> Array:
		var l := []
		for r in TurnHarm.of(x):
			l.append_array(TurnHarm.all_of(r))
		return l
	for r in of.call(was):
		var same := func(x): return ["name", "tie", "uid", "from_id"].all(func(k): return str(x.get(k, "")) == str(r.get(k, "")))
		var then: Array = of.call(after).filter(same)
		var now: Array = of.call(e).filter(same)
		if then.is_empty() and now.is_empty():
			var x: Dictionary = r.duplicate(true)
			x.erase("more")
			TurnHarm.put(e, x)
		elif then.size() and now.size() and int(now[0].get("left", 0)) == int(then[0].get("left", 0)) and r.has("left"):
			now[0]["left"] = int(r.left)

# A mastery's record that Next only counted down (Vex, 2014's Stunning Strike): its count goes back, on the same record.
# False when it wore off with that Next. (The review, 2026-12-25: a second one was put beside it, and the first one's end
# took the Stunned off a round early.)
static func _mast_back(e: Dictionary, after: Dictionary, x: Dictionary) -> bool:
	var same := func(m): return m is Dictionary and ["p", "by", "uid"].all(func(k): return str(m.get(k, "")) == str(x.get(k, "")))
	var then: Array = (after.mast as Array).filter(same) if after.get("mast") is Array else []
	if then.is_empty():
		return false
	for m in (e.mast as Array).filter(same) if e.get("mast") is Array else []:
		if int(m.get("ends", 1)) == int(then[0].get("ends", 1)):
			m["ends"] = int(x.get("ends", 1))
	return true

# Whether someone is up, or the fight hasn't begun: a turn back can stop here (the one whose turn it was
# may be out of the fight since: a goblin killed and cleared off the map).
static func lands(f: Dictionary) -> bool:
	return int(f.get("round", 0)) <= 0 or not entry(f, str(f.get("cur", ""))).is_empty()

# The turn went back to one who's gone, with nothing kept from before it: the nearest before them in the
# order (was: the fight then), a round back past the first.
static func land(f: Dictionary, was: Dictionary, skip: Array = []) -> void:
	var takers := _turn_takers(f, skip).map(func(e): return str(e.id))
	var ids: Array = was.get("list", []).map(func(e): return str(e.get("id", "")))
	for k in range(ids.find(str(was.get("cur", ""))) - 1, -1, -1):
		if ids[k] in takers:
			f["cur"] = ids[k]
			return
	if takers.is_empty():
		f["cur"] = ""
	elif int(f.round) > 1:
		f["cur"] = takers[-1]
		f["round"] = int(f.round) - 1
	else:
		f["cur"] = takers[0]

# Whether this one's turn in the round now has come (theirs now, or over).
static func turn_come(f: Dictionary, id: String) -> bool:
	if int(f.get("round", 0)) <= 0:
		return true
	var at := index_of(f, str(f.get("cur", "")))
	return at >= 0 and index_of(f, id) <= at

static func _put_back(now: Dictionary, was: Dictionary, after: Dictionary, but: Array) -> void:
	var keys := was.keys()
	for k in after:
		if not (k in keys):
			keys.append(k)
	for k in keys:
		if k in but or (was.has(k) == after.has(k) and was.get(k) == after.get(k)):
			continue
		if was.has(k):
			now[k] = was[k].duplicate(true) if was[k] is Array or was[k] is Dictionary else was[k]
		else:
			now.erase(k)

static func _cond_of(e: Dictionary, n: String) -> Dictionary:
	for c in e.get("conds", []):
		if str(c.n) == n:
			return c
	return {}

# Back with nothing kept to go back by (the app was closed since, or the DM was with another fight):
# the one before in the order, a round back past the first. Their rounds left go up again; what wore
# off stays off. False at the very first turn.
static func back(f: Dictionary, skip: Array = [], dry := false) -> bool:
	var takers := _turn_takers(f, skip)
	if takers.is_empty() or int(f.get("round", 0)) <= 0:
		return false
	var i := index_of(f, str(f.get("cur", "")))
	var to := {}
	for k in range(i - 1, -1, -1):
		if f.list[k] in takers:
			to = f.list[k]
			break
	if to.is_empty() and int(f.round) <= 1:
		return false
	if dry:
		return true
	if to.is_empty():
		to = takers[-1]
		f.round = int(f.round) - 1
	f.cur = str(to.id)
	f.erase("last")
	for c in to.get("conds", []):
		if int(c.get("left", -1)) > 0:
			c.left = int(c.left) + 1
		for h in c.get("more", []):
			if int(h.get("left", -1)) > 0:
				h.left = int(h.left) + 1
	return true

# A turn starts: their Help is over, and the Sap and Slow of their hits. over: what wore off with it, as next's expired.
static func _begins(f: Dictionary, id: String, over := []) -> void:
	help_end(f, id)
	# A monster's Dodge, and 2014's Reckless: "until the start of its next turn" (a player's come from their sheet).
	var me := entry(f, id)
	if not me.is_empty() and str(me.get("dev", "")) == "":
		me.conds = (me.conds as Array).filter(func(c): return not str(c.n) in ["Dodging", "Reckless"])
	_mast_drop(f, func(e, m): return (str(m.get("by", "")) == id and (str(m.get("p", "")) in ["Sap", "Slow", "Hamstring", "Stagger", "Sunder"] and str(m.get("till", "")) == "" or str(m.get("till", "")) == "start" and _until(m) == "")) or (_until(m) == id and str(m.get("till", "")) == "start") \
		or (str(e.get("id", "")) == id and str(m.get("till", "")) == "its"), over)

# A turn ends: 2014's surprise with it, reactions are back. key: turn_key's, kept on one who's outside the fight's room.
static func turn_over(e: Dictionary, key := "") -> void:
	if e.get("off", false):
		e["over"] = key
	if str(e.get("surp", "")) != "":
		e["surp_over"] = true

# The start of a monster's turn (e: its entry): its legendary actions come back, and each spent
# breath rolls its d6 ("Recharge 5–6": back on a 5 or 6). Returns [{name, d, back}], the rolls.
static func turn_start(e: Dictionary, d6 := Callable()) -> Array:
	e.erase("leg")
	e.erase("leg_once")
	e.erase("rolled")
	var out := []
	if not (e.get("spent") is Dictionary):
		return out
	for nm in (e.spent as Dictionary).keys():
		var d: int = int(d6.call()) if d6.is_valid() else randi_range(1, 6)
		var back := d >= int(e.spent[nm])
		if back:
			e.spent.erase(nm)
		out.append({"name": str(nm), "d": d, "back": back})
	# What each d6 rolled, for its card this turn ("Back · d6: 5", ui/dm_card.gd _attack_row).
	e["rolled"] = {}
	for x in out:
		e.rolled[x.name] = x.d
	if (e.spent as Dictionary).is_empty():
		e.erase("spent")
	return out

# 2024's Sleep: Incapacitated first (its "wake": damage ends it), Unconscious on the second failed save.
static func sleeps_on(e: Dictionary, n: String) -> bool:
	return n == "Unconscious" and _cond_of(e, n).is_empty() and not asleep(e).is_empty()

# That first failure's Incapacitated, whatever else has it Incapacitated too: its record (hold), {} for none.
static func asleep(e: Dictionary) -> Dictionary:
	var l := holds_of(e, "Incapacitated").filter(func(h): return h.get("wake", false) == true)
	return l[0] if l.size() else {}

# A condition on, with rounds left (-1: until removed), or off.
# Unconscious brings Prone with it ("falls prone", 2014; "You have the Incapacitated and Prone conditions", 2024)
# and leaves it when it ends (Duet's night list, 2026-12-24). falls: not a creature that can't be Prone. undo:
# taken back (the DM's Undo, "It saved"), so the Prone it brought goes too.
static func set_cond(f: Dictionary, id: String, n: String, on: bool, left := -1, falls := true, undo := false) -> bool:
	if n == "Unconscious":
		var x := entry(f, id)
		if on and falls and not x.is_empty() and _cond_of(x, n).is_empty() and _cond_of(x, "Prone").is_empty():
			x.conds.append({"n": "Prone", "left": -1, "fell": true})
		elif not on and undo and not x.is_empty():
			if not hold_off(x, "Prone", func(h): return h.get("fell", false) == true):
				x.conds = x.conds.filter(func(c): return str(c.n) != "Prone")
	var e := entry(f, id)
	if e.is_empty():
		return false
	var had := false
	for c in e.conds.duplicate():
		if str(c.n) == n:
			had = true
			if on:
				c.left = left
			else:
				e.conds.erase(c)
	if on and n.begins_with("Exhaustion "):  # a level of it (core/attack_mode.gd tired): one at a time
		e.conds = e.conds.filter(func(c): return str(c.n) == n or not str(c.n).begins_with("Exhaustion "))
	if on and n.begins_with("Hidden "):  # its Stealth total (core/hide.gd creature): the last one rolled
		e.conds = e.conds.filter(func(c): return str(c.n) == n or not str(c.n).begins_with("Hidden "))
	if on and not had:
		e.conds.append({"n": n, "left": left})
	return true

# The same condition from two effects at once: "each instance of the condition has its own duration, but the
# condition's effects don't get worse" (SRD 5.1). The one shown is the one that lasts longest, and the others wait
# in its "more", so an effect's end (its rounds, its spell, the DM's undo of its hit: uid) takes only its own off.
# hold: the shown one as such a record {uid, left, wake, fell, again ("CON save, DC 15": as each of its turns ends), since (the turn it was put on in), then (what a second failure does instead: core/monster_saves.gd), only (Abjure Foes: its turn is one of move, action, bonus action), of (what put it on, {n, dev, magic, ed, hurt}: core/turn_due.gd cause), by (e.by_spell), src (e.src)}, {} when it's not on.
static func hold(e: Dictionary, n: String) -> Dictionary:
	var h := {}
	var c := _cond_of(e, n)
	for k in ["uid", "left", "wake", "fell", "again", "since", "then", "only", "of"]:
		if c.has(k):
			h[k] = c[k]
	for k in [["by", "by_spell"], ["src", "src"]]:
		if not c.is_empty() and e.get(k[1]) is Dictionary and e[k[1]].get(n) is Dictionary:
			h[k[0]] = (e[k[1]][n] as Dictionary).duplicate()
	return h

# Every effect it's on from, the shown one first.
static func holds_of(e: Dictionary, n: String) -> Array:
	var c := _cond_of(e, n)
	return [] if c.is_empty() else [hold(e, n)] + (c.get("more", []) if c.get("more") is Array else [])

# It has that condition from this very spell (a second Restrained of another's isn't the Web's).
static func held_from(e: Dictionary, n: String, spell: String) -> bool:
	return holds_of(e, n).any(func(h): return spell in [str(U.dg(h, "by").get("spell", "")), str(U.dg(h, "of").get("n", ""))])

static func _more_put(c: Dictionary, l: Array) -> void:
	if l.is_empty():
		c.erase("more")
	else:
		c["more"] = l.slice(0, 8)

static func _hold_show(e: Dictionary, n: String, l: Array) -> void:
	var top: Dictionary = l[0]
	for h in l:
		if int(top.get("left", -1)) > 0 and (int(h.get("left", -1)) <= 0 or int(h.left) > int(top.left)):
			top = h
	var c := _cond_of(e, n)
	for k in ["uid", "wake", "fell", "again", "since", "then", "only", "of"]:
		c.erase(k)
	for k in ["uid", "wake", "fell", "again", "since", "then", "only", "of"]:
		if top.has(k):
			c[k] = top[k]
	c["left"] = int(top.get("left", -1))
	for k in [["by", "by_spell"], ["src", "src"]]:
		var d: Dictionary = e[k[1]] if e.get(k[1]) is Dictionary else {}
		d.erase(n)
		if top.get(k[0]) is Dictionary:
			d[n] = top[k[0]]
		if d.is_empty():
			e.erase(k[1])
		else:
			e[k[1]] = d
	_more_put(c, l.filter(func(h): return not is_same(h, top)))

# One more effect put it on (it's the shown one now); was: holds_of before. The same effect again, or the same
# caster's same spell, isn't a second one.
static func hold_two(e: Dictionary, n: String, was: Array) -> void:
	var now_ := hold(e, n)
	_hold_show(e, n, [now_] + was.filter(func(h): return not (str(h.get("uid", "")) != "" and h.get("uid") == now_.get("uid")) and not (now_.has("by") and h.get("by") == now_.by)))

# A save that takes three of a kind (Flesh to Stone, Contagion), as "again" has it, "CON save, DC 15: 1 made, 2 failed":
# {save: "CON save, DC 15", made, failed}, {} for any other. (An older host's app cuts it at 40 letters.)
static func three(again: String) -> Dictionary:
	var m := RegEx.create_from_string("^(.*): (\\d) made(?:, (\\d))?").search(again)
	return {"save": m.get_string(1), "made": int(m.get_string(2)), "failed": int(m.get_string(3))} if m != null else {}

static func three_said(save: String, made: int, failed: int) -> String:
	return "%s: %d made, %d failed" % [save, made, failed]

# Those effects over (which: Callable of a record): true when another still holds it, or none of them was one of
# these; false when nothing does (the condition itself is the caller's to take off).
static func hold_off(e: Dictionary, n: String, which: Callable) -> bool:
	var l := holds_of(e, n)
	var stay := l.filter(func(h): return not which.call(h))
	if stay.is_empty():
		return false
	if stay.size() < l.size():
		_hold_show(e, n, stay)
	return true

# The Help action (both years' free rules; ui/turn_ui.gd _help_list), kept in the fight so every
# device sees it, until the helper's next turn starts (next, remove, help_end).
# On the foe's entry, "help": [{by, name, for}]: the next attack on it has advantage; for is the
# ally's entry id (2014: the ally you aid, their first attack on it), "" for any ally (2024).
# On the ally's entry, "help_check": [{by, name, skill, ab}]: their next check of that kind has
# advantage. 2024: skill is one of the helper's skill or tool proficiencies; 2014: the task's skill,
# or ab its ability ("str") for a plain ability check. Neither: no check counts (Codex's review,
# 2026-12-15: it was any check). 2014 also knows: the helper's tools, as they can only help with what
# they could try alone ("trying to open a lock requires proficiency with thieves' tools").
static func help_add(f: Dictionary, id: String, field: String, rec: Dictionary) -> bool:
	var e := entry(f, id)
	if e.is_empty() or not (field in ["help", "help_check"]):
		return false
	var list: Array = e.get(field, []) if e.get(field) is Array else []
	list = list.filter(func(x): return x is Dictionary and str(x.get("by", "")) != str(rec.get("by", "")))
	list.append(rec)
	e[field] = list
	return true

# One helper's Help on that entry, used (the first attack on the foe, the ally's next check).
static func help_use(f: Dictionary, id: String, field: String, by: String) -> bool:
	var e := entry(f, id)
	if e.is_empty() or not (e.get(field) is Array):
		return false
	var n: int = e[field].size()
	e[field] = (e[field] as Array).filter(func(x): return x is Dictionary and str(x.get("by", "")) != by)
	if (e[field] as Array).is_empty():
		e.erase(field)
	return e.get(field, []).size() != n

# Every Help by one helper, gone: their turn starts, they leave, or "Not used after all".
static func help_end(f: Dictionary, by: String) -> bool:
	var any := false
	for e in f.get("list", []):
		for field in ["help", "help_check"]:
			if e is Dictionary and e.get(field) is Array:
				any = help_use(f, str(e.get("id", "")), field, by) or any
	return any

# ---------- 2024's Weapon Mastery (core/mastery.gd) ----------
# On the creature hit, "mast": [{p ("Sap", "Slow", "Vex"), by (the attacker's entry id), name, uid (the
# hit's), ends}]. Sap and Slow go at the start of the attacker's next turn (_begins); Vex at the end of
# their next turn: ends counts the ends of their turns left, two when the hit was on their own turn. The
# DM's device puts them on and off with the hit (ui/hit_card.gd _mast_apply).
# What a hit's card asked for (core/after_hit.gd) is kept here too, with till: the "start" or the "end" of the
# attacker's next turn, or the start ("its") or the end ("own") of its own. Stun has the condition with it, under the same uid, and
# takes it off when it ends. Oil dries after a minute: ten ends of the thrower's turns (ends: what it had, put back).
static func mast_put(f: Dictionary, id: String, rec: Dictionary) -> bool:
	var e := entry(f, id)
	var by := str(rec.get("by", ""))
	if e.is_empty() or by == "" or not (str(rec.get("p", "")) in load("res://core/mastery.gd").KEPT):
		return false
	# (A mummy's glare holds two conditions: only the same one of that hit's goes.)
	_mast_drop(f, func(_e, m): return str(rec.get("uid", "")) != "" and str(m.get("uid", "")) == str(rec.uid) and str(m.get("cond", "")) == str(rec.get("cond", "")))
	var l: Array = e.get("mast", []) if e.get("mast") is Array else []
	if str(rec.p) == "Hamstring":  # "can be affected by only one Hamstring Blow at a time—the most recent one"
		l = l.filter(func(m): return m is Dictionary and str(m.get("p", "")) != "Hamstring")
	var m := {"p": str(rec.p), "by": by, "name": str(entry(f, by).get("name", rec.get("name", "?"))), "uid": str(rec.get("uid", "")),
		"ends": 2 if str(f.get("cur", "")) == by else 1}
	for k in ["cond", "spell", "dev"]:  # a spell's: the condition it times (Held), the concentration it ends with, whose
		if str(rec.get(k, "")) != "":
			m[k] = str(rec[k])
	if str(rec.get("till", "")) in ["start", "end", "its", "own"]:
		m["till"] = str(rec.till)
	if str(rec.p) == "Oil":
		m["ends"] = clampi(int(rec.get("ends", 10)), 1, 10) if int(rec.get("ends", 10)) > 0 else 10
	if str(rec.get("till", "")) == "own":
		m["ends"] = 2 if str(f.get("cur", "")) == id else 1
	l.append(m)
	e["mast"] = l
	return true

# Every record of these gone, in the whole fight. gone: (the entry, the record) -> bool. over: as _begins'.
static func _mast_drop(f: Dictionary, gone: Callable, over := []) -> bool:
	var any := false
	for e in f.get("list", []):
		if e is Dictionary and e.get("mast") is Array:
			var n: int = e.mast.size()
			var off := (e.mast as Array).filter(func(m): return not (m is Dictionary) or gone.call(e, m))
			e["mast"] = (e.mast as Array).filter(func(m): return m is Dictionary and not off.any(func(o): return is_same(o, m)))
			for m in off:
				if m is Dictionary and str(m.get("p", "")) in ["Stun", "Held"]:
					_stun_over(f, e, str(m.get("uid", "")), over, str(m.get("cond", "Stunned")))
			any = any or e.mast.size() != n
			if (e.mast as Array).is_empty():
				e.erase("mast")
	return any

# One hit's, taken back (the DM: "It misses").
static func mast_off(f: Dictionary, id: String, uid: String) -> bool:
	return uid != "" and not entry(f, id).is_empty() and _mast_drop(f, func(_e, m): return str(m.get("uid", "")) == uid)

# A Stunning Strike's end: its Stunned goes, unless something else stuns it still, or the DM took it off already.
# So does a spell's condition that lasts until the caster's next turn ("Held": Ray of Sickness's Poisoned).
static func _stun_over(f: Dictionary, e: Dictionary, uid: String, over: Array, n := "Stunned") -> void:
	var its := func(h): return uid != "" and str(h.get("uid", "")) == uid
	if not holds_of(e, n).any(its):
		return
	var sec: bool = _cond_of(e, n).get("sec", false) == true
	if hold_off(e, n, its):
		return
	set_cond(f, str(e.id), n, false)
	over.append({"id": str(e.id), "n": n, "dev": str(e.get("dev", "")), "sec": sec})

# The roll it counted for is made: a sapped creature's attack (p Sap, by "": everyone's), or the
# attacker's own next attack on it (Vex, by them). Staggering Blow's save: only that is over ("saved"); "it
# can't make Opportunity Attacks until the start of your next turn" goes on. 2024's Stunning Strike, saved against:
# the next attack's advantage is over, its Speed stays halved.
static func mast_use(f: Dictionary, id: String, p: String, by := "") -> bool:
	var e := entry(f, id)
	if e.is_empty() or not (e.get("mast") is Array):
		return false
	if p in ["Stagger", "Daze"]:
		var due: Array = (e.mast as Array).filter(func(m): return str(m.get("p", "")) == p and not m.get("saved", false) and (by == "" or str(m.get("by", "")) == by))
		for m in due:
			m["saved"] = true
		return due.size() > 0
	var n: int = e.mast.size()
	e["mast"] = (e.mast as Array).filter(func(m): return not (str(m.get("p", "")) == p and (by == "" or str(m.get("by", "")) == by)))
	var used: bool = e.mast.size() != n
	if (e.mast as Array).is_empty():
		e.erase("mast")
	return used

# A turn ends (by: whose): their Vex counts down, and what lasts until the end of their next turn, or of its own.
static func mast_end(f: Dictionary, by: String, over := []) -> void:
	for e in f.get("list", []):
		for m in e.get("mast", []) if e is Dictionary and e.get("mast") is Array else []:
			if str(e.get("id", "") if str(m.get("till", "")) == "own" else m.get("by", "")) == by:
				m["ends"] = int(m.get("ends", 1)) - 1
	_mast_drop(f, func(_e, m): return (str(m.get("p", "")) in ["Vex", "Oil"] or str(m.get("till", "")) in ["end", "own"]) and int(m.get("ends", 1)) <= 0, over)

# A spell's concentration is over (dev: the caster's): its marks go. Returns them, [{id, m}], for "it goes on after all".
static func mast_spell_end(f: Dictionary, dev: String, spell: String) -> Array:
	var off := []
	_mast_drop(f, func(e, m):
		var its: bool = str(m.get("spell", "")) == spell and spell != "" and str(m.get("dev", "")) == dev
		if its:
			off.append({"id": str(e.get("id", "")), "m": m})
		return its)
	return off

# The names of those whose p is on this entry, each once (by: only theirs); [] for none.
static func mast_by(e: Dictionary, p: String, by := "") -> Array:
	var out := []
	for m in e.get("mast", []) if e.get("mast") is Array else []:
		if m is Dictionary and str(m.get("p", "")) == p and (by == "" or str(m.get("by", "")) == by) and not (str(m.get("name", "?")) in out):
			out.append(str(m.get("name", "?")))
	return out

# How many different things slow it 10 ft: the Slow mastery once, however many hits ("doesn't exceed 10 feet" is said of the
# weapons with it), and Ray of Frost or a goliath's Frost's Chill beside it, once each (a spell doesn't add to itself).
static func slows(e: Dictionary) -> int:
	var of := {}
	for m in e.get("mast", []) if e.get("mast") is Array else []:
		if m is Dictionary and str(m.get("p", "")) == "Slow":
			of[str(m.get("spell", ""))] = true
	return of.size()

# Those whose Staggering Blow still waits for its next save.
static func staggered(e: Dictionary) -> Array:
	return mast_by({"mast": (e.mast as Array).filter(func(m): return m is Dictionary and not m.get("saved", false))}, "Stagger") if e.get("mast") is Array else []

# It can't take the opportunity attack: 2024's Staggering Blow and Addle, 2014's Open Hand and what slows it (no
# reactions at all: core/lasting.gd).
static func no_opp(e: Dictionary) -> bool:
	return load("res://core/lasting.gd").no_react(e.get("conds", [])) != "" or ["Stagger", "Addle", "NoReact"].any(func(p): return mast_by(e, p).size() > 0)

const SHINING := "Shining Smite"  # 2024's: Faerie Fire's outline, but the attacker needn't see it

# 2024's Starry Wisp: it "can't benefit from the Invisible condition".
static func lit(e: Dictionary) -> bool:
	return mast_by(e, "Lit").size() > 0 or mast_by(e, "Outlined").size() > 0 \
			or (e.get("conds", []) as Array).any(func(c): return c is Dictionary and str(c.get("n", "")) == "Outlined")  # a monster's Faerie Fire (core/lasting.gd)

# A mark a cantrip left (core/mastery.gd OF_SPELL), told by the cantrip's name. The other spells' marks name theirs only for
# the concentration they end with, and have words of their own.
static func cantrip(m: Dictionary) -> bool:
	return m.has("spell") and not str(m.get("p", "")) in ["Guiding", "Outlined", "Baned", "Held"]

# Why its next attack has disadvantage: "sapped by Eri", "Eri's Vicious Mockery".
static func sap_why(e: Dictionary) -> Array:
	var out := []
	for m in e.get("mast", []) if e.get("mast") is Array else []:
		if m is Dictionary and str(m.get("p", "")) == "Sap":
			var w := "%s's %s" % [str(m.get("name", "?")), str(m.spell)] if m.has("spell") else "sapped by %s" % str(m.get("name", "?"))
			if not w in out:
				out.append(w)
	return out

# What gives my next attack roll on it (me: my entry's id) advantage, once: my own Vex, and anybody's 2024 Stunning
# Strike it saved against. {why: [...], uses: [{p, by}]}, {} for none. own: how my Vex is told.
# A spell's marks too, anybody's: Guiding Bolt's one attack, and Faerie Fire's outline, which no attack uses up (sees:
# the attacker can see it).
static func next_adv(e: Dictionary, me: String, own := "Vex, from your last hit on it", sees := true) -> Dictionary:
	var out := {"why": [], "uses": []}
	if me != "" and not mast_by(e, "Vex", me).is_empty():
		out.why.append(own)
		out.uses.append({"p": "Vex", "by": me})
	for m in e.get("mast", []) if e.get("mast") is Array else []:
		if m is Dictionary and str(m.get("p", "")) == "Daze" and not m.get("saved", false):
			out.why.append("%s's Stunning Strike" % str(m.get("name", "?")))
			out.uses.append({"p": "Daze", "by": str(m.get("by", ""))})
		elif m is Dictionary and str(m.get("p", "")) == "Guiding":
			out.why.append("%s's Guiding Bolt" % str(m.get("name", "?")))
			out.uses.append({"p": "Guiding", "by": str(m.get("by", ""))})
		elif m is Dictionary and str(m.get("p", "")) == "Outlined" and (sees or str(m.get("spell", "")) == SHINING):
			out.why.append(("lit by %s's Shining Smite" if str(m.get("spell", "")) == SHINING else "outlined by %s") % str(m.get("name", "?")))
	if sees and (e.get("conds", []) as Array).any(func(c): return c is Dictionary and str(c.get("n", "")) == "Outlined"):  # a monster's Faerie Fire (core/lasting.gd)
		out.why.append("Faerie Fire")
	return out if out.why.size() else {}

# "Sapped by Eri", for the turn order and the monster's card, and what it does. "": nothing to say (a Stun's Stunned
# has a chip of its own). A cantrip's goes by its name: "Ray of Frost by Eri".
static func mast_word(m: Dictionary) -> String:
	if str(m.get("p", "")) in ["Stun", "Held"]:
		return ""
	if cantrip(m):
		return ("%s by %s" if str(m.get("p", "")) != "Grave" else "%s: worse against %s") % [str(m.spell), str(m.get("name", "?"))]
	return "%s by %s" % [{"Sap": "Sapped", "Slow": "Slowed", "Vex": "Vexed", "Hamstring": "Hamstrung", "Stagger": "Staggered", "Sunder": "Sundered", "Daze": "Half speed", "Addle": "Addled", "NoReact": "No reactions", "Dazed": "Dazed", "Guiding": "Guiding Bolt", "Oil": "Oiled", "Wither": "Withered"}.get(str(m.get("p", "")), str(m.get("p", ""))), str(m.get("name", "?"))]

static func mast_why(m: Dictionary) -> String:
	var who := str(m.get("name", "?"))
	if cantrip(m):
		var w := spell_said(m, who)
		return "%s. Tap: off" % (w.left(1).to_upper() + w.substr(1))
	match str(m.get("p", "")):
		"Sap": return "Disadvantage on its next attack roll, until %s's turn. Tap: off" % who
		"Slow": return "10 ft less speed until %s's turn. Tap: off" % who
		"Vex": return "%s's next attack on it has advantage. Tap: off" % who
		"Hamstring": return "15 ft less speed until %s's turn. Tap: off" % who
		"Stagger": return ("No opportunity attacks until %s's turn (its save is made). Tap: off" if m.get("saved", false) else "Disadvantage on its next save and no opportunity attacks, until %s's turn. Tap: off") % who
		"Sunder": return "The next attack on it by anyone but %s gets +5, until %s's turn. Tap: off" % [who, who]
		"Daze": return ("Half its speed until %s's turn. Tap: off" if m.get("saved", false) else "Half its speed, and the next attack on it has advantage, until %s's turn. Tap: off") % who
		"Oil": return "Fire that hurts it deals 5 more, once, till the oil dries (a minute). Tap: off"
		"Wither": return "Disadvantage on its Strength and Constitution checks and saves, for an hour. Tap: off"
		"Addle": return "No opportunity attacks until its own turn starts. Tap: off"
		"NoReact": return "No reactions until %s's next turn ends. Tap: off" % who
		"Guiding": return "The next attack roll on it has advantage, until %s's next turn ends. Tap: off" % who
		"Outlined": return "Attacks on it have advantage%s, and it can't be invisible, while %s concentrates. Tap: off" % ["" if str(m.get("spell", "")) == SHINING else " if the attacker can see it", who]
		"Baned": return "1d4 off each of its attack rolls and saves while %s concentrates. Tap: off" % who
		"Dazed": return "On its next turn it only moves, or takes an action, or a bonus action. Tap: off"
	return ""

# What a cantrip left on it does, and till when (core/mastery.gd OF_SPELL).
static func spell_said(m: Dictionary, who: String) -> String:
	var what: String = {"Sap": "disadvantage on its next attack", "Slow": "10 ft less speed", "NoReact": "no reactions", "Addle": "no opportunity attacks",
		"NoHeal": "it can't regain hit points", "Grave": "disadvantage on its attacks against %s" % who, "Lit": "it can't be invisible, and sheds dim light for 10 ft"}.get(str(m.get("p", "")), "")
	return "%s, until %s" % [what, {"its": "its own turn starts", "own": "its own next turn ends", "end": "%s's next turn ends" % who}.get(str(m.get("till", "")), "%s's next turn starts" % who)]

# Whether a helper's Help is still waiting somewhere in the fight (not used yet, not over).
static func help_by(f: Dictionary, by: String) -> bool:
	for e in f.get("list", []):
		for field in ["help", "help_check"]:
			if e is Dictionary and e.get(field) is Array and (e[field] as Array).any(func(x): return x is Dictionary and str(x.get("by", "")) == by):
				return true
	return false

# Every Help that counts for me (my entry's id) on this foe's entry: not my own, and for me or for
# any ally. One attack uses them all (Codex's review, 2026-12-15: two helpers, the second Help was
# left for the next attack).
static func help_all(e: Dictionary, me: String) -> Array:
	var out := []
	for x in e.get("help", []) if e.get("help") is Array else []:
		if x is Dictionary and str(x.get("by", "")) != me and str(x.get("for", "")) in ["", me]:
			out.append(x)
	return out

# The first of them, {} when none.
static func help_for(e: Dictionary, me: String) -> Dictionary:
	var all := help_all(e, me)
	return all[0] if all.size() else {}

# Every Help on my next check (my entry) that counts for this one: skill, the check's skill ("" a
# plain ability check); ab, its ability ("str"); tool, the tool it's made with ("" none); task: a
# task's check (a door's: ui/door_card.gd), which 2014's ability Help counts for even with its
# skill (a lock is Dexterity (Sleight of Hand)). A skill roll from the sheet isn't a task: a
# Dexterity Help for the lock doesn't go on a Stealth check (Codex's review, 2026-12-15).
static func help_checks(e: Dictionary, skill: String, ab := "", tool := "", task := false) -> Array:
	var out := []
	for x in e.get("help_check", []) if e.get("help_check") is Array else []:
		if not (x is Dictionary):
			continue
		if tool != "" and x.get("knows") is Array and not (x.knows as Array).any(func(k): return _key(str(k)) == _key(tool)):
			continue  # 2014: a task with a tool the helper can't use
		var sk := _key(str(x.get("skill", "")))
		if (sk != "" and (sk == _key(skill) or sk == _key(tool))) or (str(x.get("ab", "")) != "" and str(x.ab) == ab and (skill == "" or task)):
			out.append(x)
	return out

static func help_check_for(e: Dictionary, skill: String, ab := "", tool := "", task := false) -> Dictionary:
	var all := help_checks(e, skill, ab, tool, task)
	return all[0] if all.size() else {}

# The Help records a roll uses, as ui/sheet.gd _help_spent takes them: {bys, name ("Holt's Help,
# Kas's Help"), id (whose entry they're on), kind}, {} when none.
static func help_got(recs: Array, id: String, kind: String) -> Dictionary:
	if recs.is_empty():
		return {}
	return {"bys": recs.map(func(x): return str(x.get("by", ""))), "name": ", ".join(recs.map(func(x): return "%s's Help" % str(x.get("name", "an ally")))),
		"id": id, "kind": kind}

# A skill's or tool's name as Help matches it: "Thieves' Tools" and "thieves tools" are the same.
static func _key(s: String) -> String:
	var out := ""
	for c in s.to_lower():
		if c >= "a" and c <= "z":
			out += c
	return out

# A player's sheet says which conditions they have: rounds kept for those already there. left: {name: rounds}
# for one that's back (a 2014 Rage held it off, core/table_net.gd _mind_rounds).
static func sheet_conds(f: Dictionary, id: String, names: Array, left := {}) -> bool:
	var e := entry(f, id)
	if e.is_empty():
		return false
	var before := JSON.stringify(e.conds)
	var keep: Array = e.conds.filter(func(c): return str(c.n) in names)
	for n in names:
		if not keep.any(func(c): return str(c.n) == str(n)):
			keep.append({"n": str(n), "left": clampi(int(left.get(n, -1)), -1, 100) if int(left.get(n, -1)) != 0 else -1})
			if sleeps_on(e, str(n)):
				keep[-1]["wake"] = true
	e.conds = keep
	return JSON.stringify(keep) != before

# Where this entry is in the turn order, 1-based, among those who have rolled.
static func place(f: Dictionary, id: String) -> int:
	var n := 0
	for e in f.get("list", []):
		if e.init != null:
			n += 1
		if str(e.id) == id:
			return n if e.init != null else 0
	return 0

# Spells in one turn (Duet's night list, 2026-12-19: Healing Word then Fireball went through, and in
# 2024 two slotted spells with Action Surge). A spell, as the turn keeps it: {lv, ct ("action",
# "bonus", "reaction", "other": a minute or more), slot (it spends a spell slot: not a cantrip, an
# item's or scroll's, or one of its own uses)}. ch: the caster's sheet, when known: 2024's spell
# with its free casts spent takes a slot, and a Favored Enemy counter's Hunter's Mark doesn't (core/
# play.gd spends_slot; Duet's SRD gaps, 2026-12-20, #23). quick: cast with Quickened Spell (#15): a
# bonus-action spell this time, kept as quick for 2024's rule (spell_block).
static func spell_info(sp: Dictionary, ch := {}, quick := false) -> Dictionary:
	var ct := str(sp.get("castingTime", "")).to_lower().get_slice(" or ", 0)
	var lv := int(U.num(sp.get("level", 0)))
	var u = sp.get("uses")
	var own_use: bool = u is Dictionary and int(U.num(u.get("max"))) > int(U.num(u.get("used"))) and not u.has("with")
	var slot: bool = lv > 0 and not (sp.get("item") is Dictionary) and not own_use and sp.get("usesSlot") != false
	if not ch.is_empty():
		slot = load("res://core/play.gd").spends_slot(ch, sp)
	if quick:
		return {"lv": lv, "slot": slot, "ct": "bonus", "quick": true}
	return {"lv": lv, "slot": slot, "ct": "bonus" if ct.contains("bonus") else ("reaction" if ct.contains("reaction") else ("other" if ct.contains("minute") or ct.contains("hour") else "action"))}

# Why this spell can't be cast now, given the ones cast this turn (done), or "". year: the caster's.
# 2014 (SRD 5.1, Casting Time, Bonus Action): with a bonus-action spell in the turn, the only other
# spell is a cantrip with a casting time of 1 action, whichever is cast first (the official reading).
# 2024 (SRD 5.2, One Spell with a Spell Slot per Turn): one slot spent on a spell in a turn.
# Quickened Spell (quick, #15): a bonus-action spell, so 2014's rule above counts it; 2024 (SRD 5.2,
# Metamagic): "You can't modify a spell in this way if you've already cast a level 1+ spell on the
# current turn, nor can you cast a level 1+ spell on this turn after modifying a spell in this way."
static func spell_block(year: String, done: Array, sp: Dictionary) -> String:
	if year == "2024":
		if sp.get("quick", false) and done.any(func(d): return d is Dictionary and int(d.get("lv", 0)) >= 1):
			return "A spell of level 1 or higher was cast this turn: no Quickened Spell now."
		if int(sp.get("lv", 0)) >= 1 and done.any(func(d): return d is Dictionary and d.get("quick", false)):
			return "After a Quickened Spell, only cantrips this turn."
		if sp.get("slot", false) and done.any(func(d): return d is Dictionary and d.get("slot", false)):
			return "A spell slot is spent this turn already: one a turn (cantrips and free casts are fine)."
		return ""
	var act_cantrip := func(d: Dictionary) -> bool: return int(d.get("lv", 0)) == 0 and str(d.get("ct", "")) == "action"
	if str(sp.get("ct", "")) == "bonus":
		if done.any(func(d): return d is Dictionary and not act_cantrip.call(d)):
			return "Another spell was cast this turn: a bonus-action spell can only go with a cantrip of 1 action."
	elif done.any(func(d): return d is Dictionary and str(d.get("ct", "")) == "bonus") and not act_cantrip.call(sp):
		return "You cast a bonus-action spell this turn: only a cantrip of 1 action now."
	return ""

# What turn_kit depends on: while it's the same, the kit is (the turn lock's, core/table_net.gd _kit, and the strip's,
# ui/turn_ui.gd). The words themselves, not that there are some: Weakened and then Slowed too were one and the same, and
# the strip kept its speed whatever came on (a review, 2026-12-26).
static func kit_key(ch: Dictionary) -> String:
	if ch.is_empty():
		return ""
	var st: Dictionary = ch.state if ch.get("state") is Dictionary else {}
	var lv := 0
	for c in ch.get("classes", []) if ch.get("classes") is Array else []:
		lv += int(c.get("level", 0)) if c is Dictionary else 0
	var on: Array = load("res://core/item_play.gd").all_on(ch).map(func(r): return "%s %s" % [str(r.get("key", "")), str(r.get("under", false))])
	return JSON.stringify([str(ch.get("id", "")), (ch.features as Array).size() if ch.get("features") is Array else 0, lv, str(st.shape.get("key", "")) if st.get("shape") is Dictionary else "",
		load("res://core/play.gd").conditions(ch), load("res://core/play.gd").exhaustion(ch), on, load("res://core/effects.gd").active(ch)])

# What a character may do on a turn, from the sheet: attacks per Attack action (Extra Attack),
# speeds. {attacks, walk, fly, swim, climb, surge: Action Surge, cunning: Cunning Action, horde:
# Horde Breaker's one more weapon attack a turn}. The
# bonus actions are core/bonus.gd's.
static func turn_kit(ch: Dictionary, computed: Dictionary) -> Dictionary:
	var attacks := 1
	var surge := false
	var cunning := false
	var horde := false
	for f in ch.get("features", []):
		if not (f is Dictionary):
			continue
		var n := str(f.get("name", ""))
		if n.begins_with("Extra Attack"):
			var m := RegEx.create_from_string("\\((\\d)\\)").search(n)
			attacks = maxi(attacks, (int(m.get_string(1)) + 1) if m != null else 2)
		elif n == "Two Extra Attacks" or n == "Three Extra Attacks":
			# 2024's Fighter at 11 and 20 (SRD 5.2): three and four attacks (Duet's night list, 2026-12-19:
			# a level 11 fighter got two).
			attacks = maxi(attacks, 3 if n.begins_with("Two") else 4)
		elif n.contains("Thirsting Blade") or n.contains("Devouring Blade"):
			# The pact weapon twice whenever you take the Attack action (SRD 5.1); 2024: Extra Attack
			# with it, two extra with Devouring Blade (Duet's SRD gaps, 2026-12-20, #3d). Any weapon
			# here: the app doesn't know which one is the pact weapon.
			attacks = maxi(attacks, 3 if n.contains("Devouring Blade") else 2)
		elif n.contains("Horde Breaker"):
			horde = true
		elif n.begins_with("Action Surge"):
			# By its start: the 2014 data says "Action Surge (1 use)" and "(2 uses)" (a review, 2026-12-22:
			# a fighter made or levelled in the app had no chip).
			surge = true
		elif n == "Cunning Action":
			cunning = true
	# A beast's shape (Wild Shape): its Multiattack (Duet's SRD gaps, 2026-12-20, #3c: a bear's bite
	# and claws were refused, "Your attack is used").
	var shp = ch.get("state", {}).get("shape") if ch.get("state") is Dictionary else null
	if shp is Dictionary and str(shp.get("key", "")) != "":
		var M = load("res://core/monsters.gd")
		attacks = maxi(attacks, int(M.attacks_per_turn(M.stats(str(shp.key), str(shp.get("rules", ""))))))
	if load("res://core/lasting.gd").one_attack(load("res://core/play.gd").conditions(ch), load("res://core/edition.gd").is_2024(ch)):  # the Slow spell
		attacks = 1
		horde = false
	var sp := {"walk": 30, "fly": 0, "swim": 0, "climb": 0}
	var walk_set := false
	for s in computed.get("speeds", []):
		if s is Dictionary and sp.has(str(s.get("type", ""))):
			sp[str(s.type)] = int(s.get("value", 0))
			if str(s.type) == "walk":
				walk_set = true
	if not walk_set:
		# None listed: 0 now (2024's Exhaustion, a heavy load), not a speed nobody wrote down.
		sp.walk = 0 if load("res://core/item_play.gd").cloud(ch) or ch.get("speeds") is Dictionary and float(ch.speeds.get("walk", 0) if ch.speeds.get("walk") != null else 0) > 0 else 30
	return {"attacks": attacks, "walk": sp.walk, "fly": sp.fly, "swim": sp.swim, "climb": sp.climb, "surge": surge, "cunning": cunning, "horde": horde}

# The free square beside goal (a token's rect) nearest to near: where a summoned weapon appears
# (beside its target, else beside its caster). others: every token's rect; cols / rows: the map's
# squares (0: no edge). null when every square around is taken.
static func beside(goal: Rect2i, near: Vector2i, others: Array, cols: int, rows: int):
	var best = null
	var best_d := 1 << 30
	for y in range(goal.position.y - 1, goal.end.y + 1):
		for x in range(goal.position.x - 1, goal.end.x + 1):
			var at := Vector2i(x, y)
			if goal.has_point(at) or x < 0 or y < 0 or (cols > 0 and x >= cols) or (rows > 0 and y >= rows):
				continue
			if others.any(func(o): return (o as Rect2i).has_point(at)):
				continue
			var d := squares_between(at, near) * 100 + absi(at.x - near.x) + absi(at.y - near.y)
			if d < best_d:
				best_d = d
				best = at
	return best

# Who already stands where a token would stop, or {}. The rules (SRD 5.1, Moving Around Other
# Creatures; 5.2 the same): friend or enemy, "you can't willingly end your move in its space" (game
# night 2026-12-18: two players on one square). toks: the map's, without the players not here.
static func in_the_way(toks: Array, me: Dictionary, at: Vector2i) -> Dictionary:
	if _shares(me):
		return {}
	var n := Monsters.squares(Monsters.token_size(me))
	var mine := Rect2i(at, Vector2i(n, n))
	for tk in toks:
		if not (tk is Dictionary) or is_same(tk, me) or not tk.has("c") or _shares(tk):
			continue
		if str(tk.get("id", "")) != "" and str(tk.id) == str(me.get("id", "")):
			continue
		var k := Monsters.squares(Monsters.token_size(tk))
		if mine.intersects(Rect2i(int(tk.c), int(tk.r), k, k)):
			return tk
	return {}

# Those that share a square: a summoned weapon, a steed under its rider ("of"), a monster's body,
# and a swarm ("can occupy another creature's space and vice versa").
static func _shares(tk: Dictionary) -> bool:
	var player: bool = tk.get("me", false) or str(tk.get("owner", "")) != ""
	return tk.has("of") or (not player and tk.has("hp") and int(tk.hp) <= 0) or "swarm" in str(tk.get("art", "")).to_lower()

# The free square nearest to at, the side they came from first (from), never past a wall: for two
# who moved onto one square at the same moment. null when none is near.
static func free_near(toks: Array, me: Dictionary, at: Vector2i, from: Vector2i, cols: int, rows: int, walls: Array):
	var n := Monsters.squares(Monsters.token_size(me))
	for ring in [1, 2, 3]:
		var best = null
		var best_d := 1 << 30
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var q := at + Vector2i(x, y)
				if maxi(absi(x), absi(y)) != ring or q.x < 0 or q.y < 0 or (cols > 0 and q.x + n > cols) or (rows > 0 and q.y + n > rows):
					continue
				var d := squares_between(q, from) * 100 + absi(q.x - from.x) + absi(q.y - from.y)
				if d < best_d and in_the_way(toks, me, q).is_empty() and not Walls.blocks(walls, at, q, n):
					best_d = d
					best = q
		if best != null:
			return best
	return null

# Squares between two squares, as the user's table counts them: a diagonal step is one square.
static func squares_between(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

# A monster walking into reach (the user, 2026-12-07: a melee attack moves it into place first,
# by 5e's rules: it may pass through a friend's square, not a foe's, and never stops on anyone).
# from: its square (top-left), n: its size in squares, goal: the target's rect, reach: squares
# (1 = side by side), foes / others: rects it may not cross / may not stop on (others = everyone
# but itself), cols / rows: the map's squares (0: no edge), steps: how far it may go.
# Returns {path: [Vector2i...] (each square stepped onto, not the start), reached: bool}. Out of
# reach this turn: the path toward the target as far as it may go and still stop.
# Reach needs a clear line: no wall, window or shut door between them (the user, 2026-12-10: two
# bandits attacked Eri from "the other side of the wall"; core/walls.gd reach_line).
# doors: it goes through a shut door, opening it (the user: "check through a door and to use it /
# walk through"); then doors: [[k, wall index]…], each shut door opened before step k of the path
# (path.size(): the one its attack goes through, from where it stops).
# bash: a locked door counts as one it opens too (it bashes it on the way: ui/map_view.gd
# walk_into_reach, core/checks.gd).
# foot: what the ground costs and whose squares are closed (core/footing.gd); steps is then squares of movement.
static func approach(from: Vector2i, n: int, goal: Rect2i, reach: int, foes: Array, others: Array, cols: int, rows: int, steps: int, walls: Array = [], nogo := {}, doors := false, bash := false, foot := {}) -> Dictionary:
	var shut_walls := walls
	if doors or bash:
		doors = true
		walls = Walls.doors_open(walls, bash)
	var by := Walls.by_square(walls, cols, rows)  # the walls near each step, looked up (a big map)
	var me := func(at: Vector2i) -> Rect2i: return Rect2i(at, Vector2i(n, n))
	var clear := func(at: Vector2i) -> bool: return walls.is_empty() or Walls.in_reach(walls, me.call(at), goal, reach)
	var dist := func(at: Vector2i) -> int:
		var dx := maxi(0, maxi(goal.position.x - (at.x + n - 1), at.x - (goal.end.x - 1)))
		var dy := maxi(0, maxi(goal.position.y - (at.y + n - 1), at.y - (goal.end.y - 1)))
		return maxi(dx, dy)
	var hits := func(r: Rect2i, list: Array) -> bool:
		for o in list:
			if r.intersects(o):
				return true
		return false
	if dist.call(from) <= reach and clear.call(from):
		return {"path": [], "reached": true, "doors": _doors_opened(shut_walls, from, [], n, goal, reach, bash) if doors else []}
	var plain := maxi(1, int(foot.get("a", 1)))
	var slow := maxi(plain, int(foot.get("b", 2)))
	var rough: Dictionary = foot.get("rough", {})
	var shut_sq: Dictionary = foot.get("shut", {})
	var prev := {from: from}
	var depth := {from: 0}  # what it costs to get there
	var by_cost := [[from]]  # the cheapest first; the squares that cost the same in the order they were found
	var c := 0
	var q: Array = by_cost[0]
	var best := from
	var best_d: int = dist.call(from)
	var found := false
	var head := 0
	while true:
		while head >= q.size() and c + 1 < by_cost.size():
			c += 1
			q = by_cost[c]
			head = 0
		if head >= q.size():
			break
		var at: Vector2i = q[head]
		head += 1
		var stop_ok: bool = at == from or not hits.call(me.call(at), others)
		var d: int = dist.call(at)
		if stop_ok and d <= reach and at != from and clear.call(at):
			best = at
			found = true
			# Of the squares as few steps away, the one most in line with the target (beside it, not
			# at its corner).
			var mid := Vector2(goal.position) + Vector2(goal.size) / 2.0
			var bd := (Vector2(at) + Vector2(n, n) / 2.0).distance_to(mid)
			for k in range(head, q.size()):
				var o: Vector2i = q[k]
				if int(depth[o]) != int(depth[at]):
					break
				if not hits.call(me.call(o), others) and dist.call(o) <= reach and clear.call(o):
					var od := (Vector2(o) + Vector2(n, n) / 2.0).distance_to(mid)
					if od < bd - 0.01:
						best = o
						bd = od
			break
		if stop_ok and (d < best_d or (d == best_d and int(depth[at]) < int(depth[best]))):
			best = at
			best_d = d
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var nx := at + Vector2i(dx, dy)
				if (dx == 0 and dy == 0) or prev.has(nx):
					continue
				if nx.x < 0 or nx.y < 0 or (cols > 0 and nx.x + n > cols) or (rows > 0 and nx.y + n > rows):
					continue
				if hits.call(me.call(nx), foes) or goal.intersects(me.call(nx)):
					continue
				if Walls.blocks_by(by, at, nx, n):
					continue  # a wall or a closed door (core/walls.gd)
				if Walls.nogo_hits(nogo, nx, n) or Walls.nogo_hits(shut_sq, nx, n):
					continue  # a no-go square the DM put down (a river, a pit), or an enemy's
				prev[nx] = at
				depth[nx] = c + (slow if Walls.nogo_hits(rough, nx, n) else plain)
				while by_cost.size() <= int(depth[nx]):
					by_cost.append([])
				by_cost[depth[nx]].append(nx)
	var path := []
	var cur := best
	while cur != from:
		path.push_front(cur)
		cur = prev[cur]
	# As short and straight, when nothing's in the way: it walks straight at it. The search finds a
	# zigzag as soon as a straight line (up first, then down: found 2026-12-12), which a charge
	# can't be (ui/dm_card.gd charge_read), and looks wrong.
	var span := maxi(absi(best.x - from.x), absi(best.y - from.y))
	if span > 1 and path.size() == span:
		var line := []
		var last := from
		for i in range(1, span + 1):
			var p := from + Vector2i(roundi(float(best.x - from.x) * i / span), roundi(float(best.y - from.y) * i / span))
			if p.x < 0 or p.y < 0 or (cols > 0 and p.x + n > cols) or (rows > 0 and p.y + n > rows) or hits.call(me.call(p), foes) or goal.intersects(me.call(p)) \
					or Walls.blocks_by(by, last, p, n) or Walls.nogo_hits(nogo, p, n) or Walls.nogo_hits(shut_sq, p, n):
				line = []
				break
			line.append(p)
			last = p
		if line.size() == span and Walls.path_cost(line, n, foot) <= Walls.path_cost(path, n, foot):
			path = line
	if Walls.path_cost(path, n, foot) <= steps:
		return {"path": path, "reached": found, "doors": _doors_opened(shut_walls, from, path, n, goal, reach if found else -1, bash) if doors else []}
	# Too far this turn: as far along as it may go, back to a square it may stop on.
	var cut := path.duplicate()
	while cut.size() and Walls.path_cost(cut, n, foot) > steps:
		cut.pop_back()
	while cut.size() and hits.call(me.call(cut[cut.size() - 1]), others):
		cut.pop_back()
	return {"path": cut, "reached": false, "doors": _doors_opened(shut_walls, from, cut, n, goal, -1, bash) if doors else []}

# The shut doors a walk opens: [[k, wall index]…], before step k of the path; at k = path.size(),
# the one between where it stops and the target its attack goes through (reach -1: no attack).
static func _doors_opened(walls: Array, from: Vector2i, path: Array, n: int, goal: Rect2i, reach: int, bash := false) -> Array:
	var out := []
	var seen := {}
	var at := from
	for k in path.size():
		for wi in Walls.doors_on(walls, at, path[k], n):
			if not seen.has(wi):
				seen[wi] = true
				out.append([k, wi])
		at = path[k]
	if reach >= 1 and not Walls.in_reach(walls, Rect2i(at, Vector2i(n, n)), goal, reach):
		var line := Walls.reach_line(Walls.doors_open(walls, bash), Rect2i(at, Vector2i(n, n)), goal, reach)
		if line.size():
			for wi in Walls.doors_on(walls, line[0], line[1]):
				if not seen.has(wi):
					seen[wi] = true
					out.append([path.size(), wi])
	return out
