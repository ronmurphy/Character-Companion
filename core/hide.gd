# Hiding: the Hide action, on the sheet, on the map and in attacks (the user's picks D + 2, 2026-12-10:
# mockups/shots/app/stealth-options.jpg).
#   2024 (SRD 5.2 page 183): a DC 15 Stealth check, out of every enemy's sight; hidden, you have the Invisible
#     condition, and the total is the DC to find you.
#   2014 (SRD 5.1 pages 80, 81 and 94): no DC and no condition: the total against each creature's passive
#     Perception. One that doesn't notice you gives your attacks advantage, and has disadvantage on its own.
# Both end with an attack roll (hit or miss), a spell with a spoken part (ui/sheet.gd _spoke), being found, or the player's
# own word.
# Kept with what's in play (core/item_play.gd), kind "hide", with its own "e", so an older build of the app still
# ends it with an attack. The others see it by the token's "hid", the total (core/table_net.gd _hid_tick).
# Whether they can hide there at all is the DM's and the player's to say: seen_by only names who seems to see them.
extends RefCounted

const U := preload("res://core/util.gd")
const Checks := preload("res://core/checks.gd")
const Monsters := preload("res://core/monsters.gd")
const Edition := preload("res://core/edition.gd")
const Walls := preload("res://core/walls.gd")

static func rec(ch: Dictionary) -> Dictionary:
	for r in load("res://core/item_play.gd").records(ch):
		if str(r.get("kind", "")) == "hide":
			return r
	return {}

# The Stealth total they're hidden with, 0 when they aren't.
static func total(ch: Dictionary) -> int:
	return int(U.num(rec(ch).get("n", 0)))

# Does this total hide them: 2024's DC 15; 2014 has none (each creature's passive Perception is).
static func made(ch: Dictionary, n: int) -> bool:
	return n >= (int(Checks.of("hide").dc) if Edition.is_2024(ch) else 1)

static func start(ch: Dictionary, n: int) -> void:
	stop(ch)
	var ItemPlay = load("res://core/item_play.gd")
	var Play = load("res://core/play.gd")
	var y24 := Edition.is_2024(ch)
	var e := {"breaks": ["attack"], "text": ("Invisible while hidden: your attacks have advantage, attacks against you have disadvantage. A creature finds you with a Perception check of %d or more." if y24
		else "A creature whose passive Perception is under %d doesn't notice you: your attack on it has advantage, its attacks on you have disadvantage.") % n
		+ " It ends when you attack (hit or miss), cast a spell with a spoken part, make a noise, or are found."}
	if y24:
		e["cond"] = "Invisible"
	var r := {"key": "hide", "kind": "hide", "name": "Hidden", "fam": "Hide", "n": n, "at": int(Time.get_unix_time_from_system()), "rounds": 0, "hours": 0.0,
		"e": e, "had": y24 and Play.has_condition(ch, "Invisible")}  # (had: invisible already, from something else: that stays)
	ItemPlay._put(ch, ItemPlay.all_on(ch) + [r])
	if y24:
		Play.set_condition(ch, "Invisible", true)

static func stop(ch: Dictionary) -> void:
	if not rec(ch).is_empty():
		load("res://core/item_play.gd").end(ch, "hide")

# 2014: hidden with no condition for it, so an attack roll asks here.
static func plain(ch: Dictionary) -> bool:
	return total(ch) > 0 and not U.dg(rec(ch), "e").has("cond")

# Is Invisible only from hiding: a creature that finds them sees them then (not so with the spell or a potion).
static func only(ch: Dictionary) -> bool:
	var r := rec(ch)
	var ItemPlay = load("res://core/item_play.gd")
	return not r.is_empty() and not r.get("had", false) and not ItemPlay.records(ch).any(func(x): return str(x.get("kind", "")) != "hide" and str(ItemPlay.entry_of(ch, x).get("cond", "")) == "Invisible")

# The total on a player's token: this device's own from its sheet, another's from the map ("hid"), and for the DM at
# an older host's table from their sheet.
static func on_token(tk: Dictionary, net, my_ch: Dictionary) -> int:
	var owner := str(tk.get("owner", ""))
	if tk.get("me", false) or (net != null and owner != "" and owner == str(net.device_id())):
		return total(my_ch) if not my_ch.is_empty() else 0
	if owner == "":
		return 0
	if tk.has("hid"):
		return int(U.num(tk.hid))
	return total(net.sheet_for(owner)) if net != null else 0

# A creature's passive Perception: its stat block's; 5 less while its checks have disadvantage (both years).
static func passive(tk: Dictionary, conds: Array = []) -> int:
	var st := Monsters.of(tk)
	var m := RegEx.create_from_string("(?i)passive perception (\\d+)").search(str(st.get("senses", "")))
	var n := int(m.get_string(1)) if m != null else 10 + Checks.monster_bonus(st, Checks.of("search"))
	return n - (5 if Checks.monster_bad(conds, "wis").size() else 0)

# Hidden from this creature with total n.
static func from(n: int, tk: Dictionary, conds: Array = []) -> bool:
	return n > 0 and passive(tk, conds) < n

# ---------- a creature that hides (the DM's card; the read of the SRD, 2026-12-28) ----------
# Its Stealth total is a condition in the fight, the DM's alone, with the number in its name as Exhaustion's is
# (core/attack_mode.gd tired): "Hidden 17". It ends as the players' does: with an attack roll, hit or miss
# (ui/dm_card.gd _roll_used), or when the DM says so. A passive Perception that reaches it notices it, both years.
const CREATURE := "Hidden "

static func creature(conds: Array) -> int:
	return load("res://core/attack_mode.gd").names(conds).reduce(func(most, n): return maxi(most, str(n).trim_prefix(CREATURE).to_int()) if str(n).begins_with(CREATURE) else most, 0)

# A player's passive Perception, from their sheet; 10 when the DM's device hasn't got it.
static func passive_of(sh: Dictionary) -> int:
	for p in load("res://core/engine.gd").compute(sh).get("passives", []) if not sh.is_empty() else []:
		if str(p.get("id", "")) == "perception":
			return int(p.total)
	return 10

# What lets it hide as a bonus action: Nimble Escape, Cunning Action, a shadow's Shadow Stealth, a weretiger's Prowl; "" for
# none (then it's its action).
static func bonus_of(st: Dictionary) -> String:
	for part in ["traits", "bonus"]:
		for x in st.get(part, []) if st.get(part) is Array else []:
			if x is Dictionary and str(x.get("desc", "")).contains("Hide action") and (part == "bonus" or str(x.desc).contains("bonus action")):
				return str(x.get("name", ""))
	return ""

# ch: who casts it, when that's a character. A 2014 Archdruid "can ignore the verbal and somatic components of your druid
# spells" (SRD 5.1 page 21); 2024's has no such words.
static func voiced(sp: Dictionary, ch := {}) -> bool:
	if str(sp.get("source", "")) == "Druid" and not ch.is_empty() and not Edition.is_2024(ch) and load("res://core/effects.gd").has_feature(ch, "Archdruid"):
		return false
	# A spell with a spoken part. From an item it has none, but a scroll is read aloud, and one a class feature casts (no
	# item's id: ui/sheet.gd cast_by) is cast as any. One that doesn't say: it has.
	if sp.get("item") is Dictionary and str(sp.item.get("id", "?")) != "" and not str(sp.item.get("name", "")).contains("Scroll"):
		return false
	var c := str(sp.get("components", "")).get_slice("(", 0)
	return c.strip_edges() == "" or c.contains("V")

# The creatures on the map this player knows of that seem to see them there: no wall between, not three-quarters
# cover, not in the dark, and not looking the other way when that counts (core/look.gd; its figure shows it on their
# screen too). Only a word on the roll: the map doesn't know every crate and curtain.
static func seen_by(tree: SceneTree) -> Array:
	var TP = load("res://ui/target_pick.gd")
	var f: Dictionary = TP.table_toks(tree)
	if f.net == null or f.mine < 0:
		return []
	var me: Dictionary = f.toks[f.mine]
	var rec_: Dictionary = f.map.current() if f.map != null else f.net.host_rec()
	if in_dark(rec_, f.toks, me):
		return []
	var walls: Array = TP.walls_of(f)
	var hides: Callable = TP.hides_of(f)
	var Look = load("res://core/look.gd")
	var looks: bool = Look.on(f.net)
	var out := []
	for tk in f.toks:
		if not (tk is Dictionary) or not TP._monster(tk) or str(tk.get("npc", "")) != "" or (tk.has("hp") and int(tk.hp) <= 0) or TP._veiled(f, tk) or (hides.is_valid() and hides.call(str(tk.get("id", "")))):
			continue
		if looks and not Look.all_round(tk) and not Look.ahead(Look.mid(tk), Look.facing(tk), Look.mid(me)):
			continue
		if TP.walled(walls, tk, me, true) or int(TP.cover_of(tree, str(tk.get("id", "")), str(me.get("id", ""))).get("n", 0)) >= 5:
			continue
		out.append(str(tk.get("name", "It")))
	return out

# In the dark: a dark place, and no light's reach (walls aren't looked at, so near one it may say lit); or in a Darkness or
# a Fog Cloud (core/veils.gd).
static func in_dark(rec_: Dictionary, toks: Array, me: Dictionary) -> bool:
	if load("res://core/veils.gd").stands_in(rec_, toks, me) != "":
		return true
	if Walls.place(rec_) != "dark":
		return false
	var Shade = load("res://ui/fx/map_shade.gd")
	var feet := maxf(1.0, float(load("res://core/table_net.gd").MP.feet(rec_)))
	var at: Vector2 = Shade.mid(me)
	return not Shade.light_list(rec_, toks, feet).any(func(l): return at.distance_to(l.at) <= maxf(float(l.bright), float(l.dim)))

# The light where this player's token stands, as they see it: "dim", "dark", or "" (bright, no map, no token). For a
# Perception check by sight (SRD 5.1 page 86, 5.2 page 11): in dim light it has disadvantage, in the dark you're as good
# as blinded. Darkvision sees dark as dim (and dim as bright) within its reach; Truesight and Devil's Sight see it all.
# What they look at may be lit another way than their own square: so it's only ever asked, never put on a roll unsaid.
static func gloom(tree: SceneTree, ch: Dictionary) -> String:
	var f: Dictionary = load("res://ui/target_pick.gd").table_toks(tree)
	if ch.is_empty() or f.net == null or f.net.is_dm() or not f.net.map_here() or f.mine < 0:  # (map_here: the last one, put away)
		return ""
	return gloom_at(f.map.current() if f.map != null else f.net.host_rec(), f.toks, f.toks[f.mine], ch)

static func gloom_at(rec_: Dictionary, toks: Array, me: Dictionary, ch: Dictionary) -> String:
	var Veils = load("res://core/veils.gd")
	if Veils.of(rec_).size() and Veils.stands_in(rec_, toks, me, Veils.of_sheet(ch)) != "":
		return "dark"  # heavily obscured, whatever the light
	if Walls.place(rec_) == "day" or not me.has("c"):
		return ""
	var v: int = load("res://core/sight.gd").light_at(rec_, toks, me)
	if v == Walls.BRIGHT or load("res://core/effects.gd").has_feature(ch, "Devil's Sight"):
		return ""
	var eyes: Array = load("res://core/engine.gd").compute(ch).get("senses", [])
	var sees := func(n: String) -> bool: return eyes.any(func(s): return s is Dictionary and str(s.get("name", "")).to_lower() == n and int(s.get("value", 0)) > 0)
	if sees.call("truesight"):
		return ""
	if sees.call("darkvision"):
		return "dim" if v == Walls.DARK else ""
	return "dark" if v == Walls.DARK else "dim"

# "Bandit can see you there, by the map" ("" when nobody seems to).
static func seen_said(names: Array) -> String:
	if names.is_empty():
		return ""
	var who := str(names[0]) if names.size() == 1 else ("%s and %s" % [names[0], names[1]] if names.size() == 2 else "%s and %d more" % [names[0], names.size() - 1])
	return "By the map, %s can see you there: the DM decides" % who
