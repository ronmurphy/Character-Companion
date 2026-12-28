# Which of a turn's buttons fit now. Those stay in view, the rest go under "More ›" (ui/more_fold.gd): the user's pick A,
# 2026-12-28, mockups/shots/app/button-fold-options.jpg ("only showing what's applicable, the rest on a fold").
# Nothing is taken away and nothing is decided here: a button that doesn't fit is one tap further, that's all. When the
# app can't know (no map, nobody on it), the button shows. The one asking leaves out the foes this screen doesn't show
# its player, so a button coming into view never tells of one hidden from them.
extends RefCounted

const Monsters := preload("res://core/monsters.gd")
const Opp := preload("res://core/opp.gd")
const Walls := preload("res://core/walls.gd")

const UNKNOWN := {"reach": true, "touch": true}

# Who's close to `me`: {reach: one of the foes reaches it (a step away may draw an attack), touch: one is right beside
# it, for a Grapple or a Shove}. No wall or shut door between. foes: the tokens on the other side, the dead and the down
# too (they don't count, but with them on the map the app knows). rec: the map. feet: a square's.
# up: Callable(token) -> bool, whether a player's is still up. It and a player's reach are worked out from their whole
# sheet, so only for one near enough to matter.
static func near(net, me: Dictionary, foes: Array, rec: Dictionary, feet: int, up := Callable()) -> Dictionary:
	if me.is_empty() or foes.is_empty():
		return UNKNOWN
	var walls: Array = Walls.of(rec)
	var at := _rect(me)
	var out := {"reach": false, "touch": false}
	for o in foes:
		var to := _rect(o)
		if int(o.get("hp", 1)) <= 0 or (out.reach and not Walls.in_reach(walls, at, to, 1)):
			continue
		var far := Opp.reach(net, o, feet) if Opp.is_monster(o) else maxi(1, 10 / maxi(1, feet))
		if not Walls.in_reach(walls, at, to, far) or (up.is_valid() and not up.call(o)):
			continue
		if Walls.in_reach(walls, at, to, 1):
			return {"reach": true, "touch": true}
		out.reach = Opp.is_monster(o) or Walls.in_reach(walls, at, to, Opp.reach(net, o, feet))
	return out

static func _rect(tk: Dictionary) -> Rect2i:
	var n := Monsters.squares(Monsters.token_size(tk))
	return Rect2i(int(tk.get("c", 0)), int(tk.get("r", 0)), n, n)

# Whether a player is trained in a skill ("stealth", "athletics"). computed: core/engine.gd compute's.
static func trained(computed: Dictionary, skill: String) -> bool:
	for sk in computed.get("skills", []):
		if sk is Dictionary and str(sk.get("id", "")) == skill:
			return float(sk.get("prof", 0)) >= 1.0
	return false

# Whether a player is good at a Grapple or a Shove: trained in Athletics, or strong (+3; core/grapple.gd strength).
static func holds(ch: Dictionary, computed: Dictionary) -> bool:
	return trained(computed, "athletics") or load("res://core/grapple.gd").strength(ch, computed) >= 3

# Whether a monster is one that hides: Stealth in its stat block, or a bonus action for it (core/hide.gd bonus_of).
static func sneaks(st: Dictionary) -> bool:
	return str(st.get("skills", "")).contains("Stealth") or load("res://core/hide.gd").bonus_of(st) != ""

# "Water or climbing here", the DM's switch for a map (a monster's More list, ui/dm_card.gd move_line): Climb and Swim
# stay in view for everyone, the monsters and the players (ui/turn_ui.gd _move_tile). The app can't tell water by itself.
static func ways(rec: Dictionary) -> bool:
	return rec.get("ways", false) == true
