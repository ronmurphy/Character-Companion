# Fighting in the dark: who sees whom in the map's light, for attack rolls (SRD 5.1 pages 65, 86 and 94;
# SRD 5.2 pages 11 and 14: the same). "When you attack a target that you can't see, you have disadvantage on the
# attack roll", "when a creature can't see you, you have advantage on attack rolls against it"; both at once cancel
# (core/attack_mode.gd). A creature in the dark isn't seen but with darkvision, blindsight or truesight that reaches it,
# or Devil's Sight. Dim light takes nothing off an attack.
# What counts is the light where the one looked at stands, by its middle, as the map draws it (ui/fx/map_shade.gd hides).
# Night eyes (the grey 5 ft round a token without darkvision) show where a creature is; they don't see it.
# The spells Darkness and Fog Cloud on the map count too, by day as well (core/veils.gd; "veil_dark", "veil_fog"): nobody
# sees into, through or out of them but with the senses that do. The table's switch: the rule "dark"
# (core/table_net.gd HOUSE_DEFAULT; "Light from the map" in ui/house_rules.gd).
extends RefCounted

const Walls := preload("res://core/walls.gd")
const MP := preload("res://core/map_photo.gd")
const Veils := preload("res://core/veils.gd")
const Monsters := preload("res://core/monsters.gd")

const DEVIL_FT := 120

# How a creature sees: {dark: how far into the dark, in feet; only: past this it sees nothing at all, in any light
# (0: no such thing), blindsight, truesight: how far, when it has it; devil: how far into magical darkness (a devil's
# darkvision, a warlock's Devil's Sight)}. {}: not known (no stat block), so nothing's said of it.
# deaf: 2014's bats, darkmantle and killer whale "can't use its blindsight while deafened", a grimlock's is "10 ft. while
# deafened" (of_tok knows whether it is).
static func of_block(st: Dictionary, deaf := false) -> Dictionary:
	if st.is_empty():
		return {}
	var s := str(st.get("senses", "")).to_lower()
	if deaf:
		s = RegEx.create_from_string("blindsight \\d+ ft\\. or (\\d+ ft\\. while deafened)").sub(s, "blindsight $1")
		if (st.get("traits", []) if st.get("traits") is Array else []).any(func(x): return x is Dictionary and str(x.get("desc", "")).contains("can't use its blindsight while deafened.")):
			s = s.replace("blindsight", "")
	var out := {"dark": 0, "only": 0}
	for m in RegEx.create_from_string("(darkvision|blindsight|truesight) (\\d+)").search_all(s):
		out.dark = maxi(out.dark, m.get_string(2).to_int())
		if m.get_string(1) != "darkvision":
			out[m.get_string(1)] = m.get_string(2).to_int()
	if s.contains("blind beyond"):
		out.only = out.dark
	if s.contains("magical darkness") or Monsters.has_trait(st, "Devil's Sight"):  # 2024's senses, 2014's trait
		out["devil"] = out.dark
	return out

# A creature's on the table's map, as it is now: Deafened, or in a Silence, some see less.
static func of_tok(net, tk: Dictionary) -> Dictionary:
	var id := str(tk.get("id", ""))
	var deaf: bool = net != null and (net.hushed(id) or (net.fight is Dictionary and (load("res://core/fight.gd").entry(net.fight, id).get("conds", []) as Array).any(func(c): return str(c.get("n", "")) == "Deafened")))
	return of_block(Monsters.of(tk), deaf)

# A player's: their sheet as it's worked out (core/engine.gd compute: its senses, a Wild Shape's too).
static func of_sheet(ch: Dictionary, computed: Dictionary) -> Dictionary:
	if ch.is_empty():
		return {}
	var ft := int(load("res://ui/fx/map_shade.gd").dark_of(computed.get("senses", []) if computed.get("senses") is Array else []).ft)
	var out := {"dark": maxi(ft, DEVIL_FT) if load("res://core/effects.gd").has_feature(ch, "Devil's Sight") else ft, "only": 0}
	for s in computed.get("senses", []) if computed.get("senses") is Array else []:
		if s is Dictionary and str(s.get("name", "")).to_lower() in ["blindsight", "truesight"] and int(s.get("value", 0)) > 0:
			out[str(s.name).to_lower()] = int(s.value)
	if out.dark >= DEVIL_FT and load("res://core/effects.gd").has_feature(ch, "Devil's Sight"):
		out["devil"] = DEVIL_FT
	return out

# Whether these eyes see something Invisible this many feet away: blindsight, and truesight unless blinded (2024's
# Invisible: "If a creature can somehow see you, you don't gain this benefit against that creature"; 2014: "impossible to
# see without the aid of magic or a special sense").
static func sees_unseen(eyes: Dictionary, ft: int, blinded := false) -> bool:
	return ft <= int(eyes.get("blindsight", 0)) or (not blinded and ft <= int(eyes.get("truesight", 0)))

# The light where a token stands: Walls.BRIGHT, DIM or DARK. dm: the DM's map (a torch on a monster the players don't
# see lights nothing on theirs).
static func light_at(rec: Dictionary, toks: Array, tk: Dictionary, dm := false) -> int:
	if Walls.place(rec) == "day" or not tk.has("c"):
		return Walls.BRIGHT
	var Shade = load("res://ui/fx/map_shade.gd")
	var at: Vector2 = Shade.mid(tk)
	var a := at - Vector2.ONE
	var b := at + Vector2.ONE
	# Only the lights that reach this far: a map with 160 of them took a quarter of a second a time (the review, 2026-12-27).
	var lights: Array = Shade.light_list(rec, toks, maxf(1.0, float(MP.feet(rec))), dm).filter(func(l): return at.distance_to(l.at) <= maxf(float(l.bright), float(l.dim)) + 1.5)
	return Walls.light_at(Walls.light_image(Walls.sight_walls(rec), Walls.place(rec), lights, a, b), a, b, at)

# Why a looker with these eyes doesn't see a token this many feet away: "dark", "far" (blind past its blindsight), or
# "" (it sees it, or that isn't known).
static func unseen(eyes: Dictionary, light: int, ft: int) -> String:
	if eyes.is_empty():
		return ""
	if int(eyes.only) > 0 and ft > int(eyes.only):
		return "far"
	return "dark" if light == Walls.DARK and ft > int(eyes.dark) else ""

# For one attack: {no_see: why the attacker doesn't see the target, not_seen: why the target doesn't see the attacker},
# each "dark", "far", "veil_dark", "veil_fog" or "" (in words: Veils.said). ae, te: the attacker's and the target's eyes;
# ft: between them; fight: the one they're in.
static func between(rec: Dictionary, toks: Array, att: Dictionary, tgt: Dictionary, ae: Dictionary, te: Dictionary, ft: int, fight = null, dm := false) -> Dictionary:
	var out := {"no_see": veiled(rec, toks, att, tgt, ae, ft), "not_seen": veiled(rec, toks, tgt, att, te, ft)}
	if out.no_see == "":
		out.no_see = unseen(ae, _on(rec, toks, tgt, fight, dm), ft)
	if out.not_seen == "":
		out.not_seen = unseen(te, _on(rec, toks, att, fight, dm), ft)
	return out

# A Darkness or a Fog Cloud between a looker with these eyes and a token: "veil_dark", "veil_fog" or "".
static func veiled(rec: Dictionary, toks: Array, looker: Dictionary, tk: Dictionary, eyes: Dictionary, ft: int) -> String:
	if Veils.of(rec).is_empty() or not looker.has("c") or not tk.has("c"):
		return ""
	var got: String = Veils.between(rec, toks, Veils.mid(looker), Veils.mid(tk), {"dark": maxi(int(eyes.get("devil", 0)), maxi(int(eyes.get("truesight", 0)), int(eyes.get("blindsight", 0)))), "fog": int(eyes.get("blindsight", 0))}, ft)
	return "veil_" + got if got != "" else ""

# The light on a token, its own glow too: Faerie Fire and Starry Wisp have it "shed dim light" (core/fight.gd lit).
static func _on(rec: Dictionary, toks: Array, tk: Dictionary, fight, dm: bool) -> int:
	var v := light_at(rec, toks, tk, dm)
	var Fight = load("res://core/fight.gd")
	return Walls.DIM if v == Walls.DARK and fight is Dictionary and Fight.lit(Fight.entry(fight, str(tk.get("id", "")))) else v

static func on(net) -> bool:
	return net != null and net.map_here() and str(net.house_rule("dark")) == "map"
