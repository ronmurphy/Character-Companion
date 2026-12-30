# A monster's spell that goes on hurting whoever is in it (Spirit Guardians, Cloudkill, Insect Plague, Moonbeam, Wall of
# Fire…). Pure but for the map it reads. The app says when one starts or ends a turn in it; a person decides about the rest
# (the user, 2026-12-29: docs/srd-rulings.md, "A monster's spell that lasts"). ui/dm_cast.gd keeps the casting on its
# token (tk.keeps[name].zone, what hurt() says, and where it is); core/turn_due.gd _zoned makes the DM's lines of it.
#   rule(name, year) = {} (none of these) or {at: "start" | "end" of a turn begun or ended in it ("": never by itself),
#     round: feet round its caster, or ft: its radius where the DM puts it, or wall: only the DM knows who's in it,
#     now: whoever it's put on, as it's cast ("When the area appears…"), foes: it spares its caster's side, sweep: moved onto somebody it asks at once, step: any step within it does,
#     plain: later no save, moves: "action" (its caster moves it) or "drift" (10 ft away from it, as its turn starts)}
#   on(net) = those that are on now: [{by: the caster's token, who, n, w: its rule, h: hurt(), since: the turn it was cast, at}]
extends RefCounted

const Fight := preload("res://core/fight.gd")
const Monsters := preload("res://core/monsters.gd")
const Walls := preload("res://core/walls.gd")
const Veils := preload("res://core/veils.gd")
const Area := preload("res://core/area.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const U := preload("res://core/util.gd")

const WHEN := {
	# 2014 "enters the area for the first time on a turn or starts its turn there"; 2024 "whenever the Emanation enters a
	# creature's space and whenever a creature enters the Emanation or ends its turn there".
	"Spirit Guardians": {"2014": {"at": "start", "round": 15, "foes": true}, "2024": {"at": "end", "round": 15, "foes": true, "sweep": true}},
	"Cloudkill": {"2014": {"at": "start", "ft": 20, "moves": "drift"}, "2024": {"at": "end", "ft": 20, "now": true, "sweep": true, "moves": "drift"}},
	"Insect Plague": {"2014": {"at": "end", "ft": 20, "now": true}, "2024": {"at": "end", "ft": 20, "now": true}},
	"Moonbeam": {"2014": {"at": "start", "ft": 5, "moves": "action"}, "2024": {"at": "end", "ft": 5, "now": true, "sweep": true, "moves": "action"}},
	"Blade Barrier": {"2014": {"at": "start", "wall": true}, "2024": {"at": "end", "wall": true}},
	# "… when it enters the wall for the first time on a turn or ends its turn there", or within 10 ft of its hot side: no save.
	"Wall of Fire": {"2014": {"at": "end", "wall": true, "plain": true}, "2024": {"at": "end", "wall": true, "plain": true}},
	# "Any creature hostile to you that moves to a space within 10 feet of the guardian": a Large one, so 15 from its middle.
	"Guardian of Faith": {"2014": {"at": "", "ft": 15, "foes": true, "step": true}, "2024": {"at": "", "ft": 15, "foes": true, "step": true}},
}

static func rule(name: String, year: String) -> Dictionary:
	return WHEN.get(name, {}).get(year, {})

# Whether the DM puts it somewhere on the map as it's cast.
static func placed(name: String, year: String) -> bool:
	return rule(name, year).has("ft")

static func on(net) -> Array:
	var out := []
	if net == null or not net.in_fight():
		return out
	for e in net.fight.get("list", []):
		var tk: Dictionary = net.table_token(str(e.get("id", ""))) if str(e.get("dev", "")) == "" else {}
		for n in tk.keeps if tk.get("keeps") is Dictionary else {}:
			var k := U.dg(tk.keeps, str(n))
			var h := U.dg(k, "zone")
			var w := rule(str(n), str(h.get("y", "")))
			if w.is_empty() or str(k.get("fight", "")) != str(net.fight.get("id", "")) or int(net.fight.get("round", 0)) - int(U.num(k.get("round"))) >= int(U.num(h.get("rounds"))) \
					or (h.get("conc", false) == true and net.conc_of(str(e.id)) != str(n)):
				continue
			out.append({"by": str(e.id), "who": str(e.get("name", "?")), "n": str(n), "w": w, "h": h, "since": str(k.get("turn", "")), "at": h.get("at")})
	return out

# Whether the map can say who's in it.
static func known(z: Dictionary) -> bool:
	return z.w.has("round") or z.get("at") is Array

static func inside(net, z: Dictionary, tk: Dictionary, walls: Array) -> bool:
	if not tk.has("c"):
		return false
	if z.w.has("round"):
		var from: Dictionary = net.table_token(str(z.by))
		var TP = load("res://ui/target_pick.gd")
		return from.has("c") and TP.gap(from, tk) * net.grid_feet() <= int(z.w.round) and not TP.walled(walls, from, tk, true)
	if not z.get("at") is Array:
		return false
	var got := Veils.squares(net.host_rec(), [], {"id": "zone:%s:%s" % [z.by, z.n], "k": "zone", "ft": int(z.w.ft), "at": z.at, "round": Area.goes_round(SrdSpells.find(str(z.n), str(z.h.y)))})
	var n := Monsters.squares(Monsters.token_size(tk))
	for dx in n:
		for dy in n:
			if got.has(Vector2i(int(tk.c) + dx, int(tk.r) + dy)):
				return true
	return false

# The party's side: a player, what they called up, an NPC the DM made friendly.
static func party(net, tk: Dictionary) -> bool:
	return str(tk.get("owner", "")) != "" or tk.get("me", false) == true or str(tk.get("of", "")) != "" or net._friend(tk)

# Whether it can hurt this one at all: not one it spares, nor a creature that's down or that nothing of it touches.
static func hurts(net, z: Dictionary, x: Dictionary, tk: Dictionary) -> bool:
	if z.w.get("foes", false) and party(net, tk) == party(net, net.table_token(str(z.by))):
		return false
	if str(x.get("dev", "")) != "":
		return load("res://core/play.gd").death_state(net.sheet_for(str(x.dev))) != "dead"
	if tk.is_empty() or (tk.has("hp") and int(tk.hp) <= 0 and not load("res://core/turn_due.gd").clings(net, str(x.id))):
		return false
	return int(Monsters.after_defences(Monsters.now(net, tk), 10, str(z.h.type))[0]) > 0 or Monsters.absorbed(Monsters.of(tk), 10, str(z.h.type)) > 0

# 2014's Cloudkill "moves 10 feet away from you at the start of each of your turns": where that is, [c, r].
static func drifted(net, z: Dictionary) -> Array:
	var from := Veils.mid(net.table_token(str(z.by)))
	var at := Vector2(float(z.at[0]), float(z.at[1]))
	var to := at + (at - from).normalized() * (10.0 / maxi(1, net.grid_feet()))
	return [roundf(to.x), roundf(to.y)]

# The ring a caster's token shows (core/srd_spells.gd AURAS), for every screen: Spirit Guardians' spirits.
static func rings(net, id: String) -> Array:
	return on(net).filter(func(z): return z.by == id and z.w.has("round") and SrdSpells.AURAS.has(z.n)).map(func(z):
		var a: Dictionary = SrdSpells.AURAS[z.n]
		return {"kind": a.kind, "name": z.n, "feet": int(z.w.round), "dt": str(z.h.type), "side": "party" if party(net, net.table_token(id)) else "foe"})

static func ring_sig(list: Array) -> String:
	return "/".join(list.map(func(a): return "%s|%d|%s|%s" % [a.get("name", ""), int(U.num(a.get("feet"))), a.get("dt", ""), a.get("side", "")]))

# As the host keeps it on its caster's token (core/table_net.gd's token fields).
static func clean(z: Dictionary) -> Dictionary:
	var out := {"y": str(z.get("y", "")).left(4), "ab": str(z.get("ab", "")).left(3), "dc": clampi(int(U.num(z.get("dc"))), 0, 99), "dice": str(z.get("dice", "")).left(20),
		"type": str(z.get("type", "")).left(20), "half": z.get("half") == true, "conc": z.get("conc") == true, "rounds": clampi(int(U.num(z.get("rounds"))), 0, 100000)}
	if z.get("at") is Array and z.at.size() == 2:
		out["at"] = [U.num(z.at[0]), U.num(z.at[1])]
	return out
