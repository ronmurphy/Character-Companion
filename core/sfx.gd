# Sounds at the table (the user, 2026-12-10, after listening to each: "they sound good"; of the
# second takes of the sword, the spell and the critical hit: "i like them all! ... randomize between
# the variants"): a natural 20 or 1, your turn, a weapon's swing and its hit or miss, a spell cast,
# a critical hit, a beast hurt, a wolf's howl. An event with several takes plays one at random, not
# the same one twice running. Made with earshot (MIT; what it renders is ours: CREDITS.md).
# A sound plays on the device of whoever acted, not on every phone at once (one room, one sound):
# a player's attack on their device, a monster's on the DM's; your turn and your own roll on yours.
# A switch in Settings, on by default, kept on the device (as core/buzz.gd).
#   Sfx.play(tree, "crit", after)   # an event, in `after` seconds
#   Sfx.natural(tree, d)            # a d20 that came up 20 or 1
#   Sfx.for_line(net, e)            # a new line in the table's history (core/table_net.gd _log_merge)
extends RefCounted

const AttackFx := preload("res://ui/fx/attack_fx.gd")
const SpellFx := preload("res://ui/fx/spell_fx.gd")
const Monsters := preload("res://core/monsters.gd")

const PREFS := "user://app.cfg"
const DIR := "res://sounds/"
const TAKES := {
	"nat20": ["nat20_roar", "nat20_fanfare"],
	"nat1": ["nat1_womp", "nat1_fall"],
	"turn": ["your_turn"],
	"move": ["your_move"],  # your move outside a fight: softer (two harp notes)
	"blade_swing": ["sword_swing_1", "sword_swing_2", "sword_swing_3"],
	"blade_hit": ["sword_hit_1", "sword_hit_2", "sword_hit_3"],
	"blunt_swing": ["club_swing"],
	"blunt_hit": ["club_hit"],
	"shot": ["bow_shot"],
	"shot_hit": ["arrow_hit"],
	"blocked": ["miss_blocked"],
	"past": ["miss_flies_past"],
	"spell": ["spell_cast_1", "spell_cast_2", "spell_cast_3"],
	"fire_bolt": ["fire_bolt"],
	"fireball": ["fireball"],
	"crit": ["critical_hit_1", "critical_hit_2", "critical_hit_3"],
	"beast_hurt": ["beast_hurt"],
	"howl": ["wolf_howl"],
}
const FRESH := 4.0  # a line older than this plays nothing (a map opened later: attack_fx.gd's FRESH)
const FELL_MS := 6000  # ms: an attack's natural 1 isn't sounded again on the map this soon after its die fell
const BEAST_GAP := 8000  # ms: a beast's growl at most this often (a pack of wolves, hit after hit)

# The weapon's kind (ui/fx/attack_fx.gd kind_of) to its swing and its hit.
const BLADES := ["sword", "axe", "rapier", "dagger", "spear"]
const BLUNT := ["club", "mace", "hammer", "staff", "slam", "claw", "bite", "stone", "shot", "throw_hammer"]
const SHOTS := ["arrow", "bolt", "dart", "throw_spear", "throw_dagger", "throw_axe"]
const MAGIC := ["missiles", "spell", "touch"]

static var last: Array = []  # the sounds asked for, newest last (the tests read it)
static var _prev := {}  # each event's last take, not picked again next time
static var _beast_ms := -BEAST_GAP
static var _fell_ms := -FELL_MS  # when a 3D die's natural 1 last sounded
static var _asked := {}  # each event: when it was last asked for (µs), for natural_later

static func on() -> bool:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", "sounds", "on")) != "off"

static func set_on(yes: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "sounds", "on" if yes else "off")
	cf.save(PREFS)

# One of an event's takes, not the one it played last time.
static func take(what: String) -> String:
	var list: Array = TAKES.get(what, [])
	if list.is_empty():
		return ""
	var pick := list.filter(func(x): return x != _prev.get(what, "")) if list.size() > 1 else list
	var f := str(pick[randi() % pick.size()])
	_prev[what] = f
	return f

static func play(tree: SceneTree, what: String, after := 0.0, only := "") -> void:
	if not TAKES.has(what) or not on():
		return
	var f := take(what) if only == "" else only
	_asked[what] = Time.get_ticks_usec()
	last.append(what)
	if last.size() > 30:
		last = last.slice(last.size() - 30)
	if tree == null:
		return
	if after > 0.0:
		await tree.create_timer(after).timeout
	var st = load(DIR + f + ".ogg")
	if not (st is AudioStream) or tree.root == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = st
	tree.root.add_child(p)
	p.finished.connect(p.queue_free)
	# Freed in any case (a device whose audio doesn't run never says finished); freed first, the
	# timer's link goes with it.
	tree.create_timer(st.get_length() + 1.0).timeout.connect(p.queue_free)
	p.play()

# A d20 that came up 20 or 1, on the device that rolled it. dice: a 3D die just landed on it (ui/
# dice_hand.gd): always the fanfare with its golden burst, the fall with its crumbling (the user's
# picks, 2026-12-21); without the 3D dice, either of each one's takes.
static func natural(tree: SceneTree, d: int, dice := false) -> void:
	if d == 20:
		play(tree, "nat20", 0.0, "nat20_fanfare" if dice else "")
	elif d == 1:
		play(tree, "nat1", 0.0, "nat1_fall" if dice else "")
		if dice:
			_fell_ms = Time.get_ticks_msec()

# A 20 or a 1 on an attack at a table: its critical hit or its womp sounds as the attack lands on
# the map (attack_sounds). Should that not come within `wait` seconds (the DM's device didn't answer,
# no token to fly from: the user, 2026-12-10, "let's do #4"), the 20's or the 1's own sound then.
static func natural_later(tree: SceneTree, d: int, wait := 2.0) -> void:
	if tree == null or not (d == 20 or d == 1):
		return
	var t0 := Time.get_ticks_usec()
	var what := "crit" if d == 20 else "nat1"
	await tree.create_timer(wait).timeout
	if int(_asked.get(what, -1)) < t0:
		natural(tree, d)

# A new line in the table's history, on every device: its sound, on the device of whoever acted.
static func for_line(net, e: Dictionary) -> void:
	if net == null or not net.is_inside_tree() or not on() or e.get("undone", false) == true:
		return
	if net.line_age(e) > FRESH:
		return
	var tree: SceneTree = net.get_tree()
	match str(e.get("k", "")):
		"fx":
			if str(e.get("fx", "")) == "attack":
				_attack(tree, net, e)
		"area":
			if str(e.get("dev", "")) == str(net.device_id()) and str(e.get("dev", "")) != "":
				_area(tree, e)
		"fight":
			# A wolf in the fight howls as it begins, on the DM's device.
			if str(e.get("text", "")).begins_with("The fight begins") and net.is_dm() and _wolf_near(net):
				play(tree, "howl", 0.6)

# Who acted here: a player's token (or what they summoned) on their device; a monster's or an
# NPC's (nobody's) on the DM's.
static func acted_here(net, tk: Dictionary) -> bool:
	var dev := str(net.device_id())
	if tk.get("me", false) == true or (dev != "" and (str(tk.get("owner", "")) == dev or str(tk.get("of", "")) == dev)):
		return true
	return str(tk.get("owner", "")) == "" and str(tk.get("of", "")) == "" and net.is_dm()

# The sounds of an attack line, timed with its effect on the map (ui/fx/attack_fx.gd start): the
# swing or the shot at once, the hit or the miss as it reaches the target. [[event, seconds]…].
static func attack_sounds(e: Dictionary, from_tk: Dictionary, to_tk: Dictionary) -> Array:
	var p := AttackFx.start(e, from_tk, to_tk)
	var k := str(p.kind)
	var how := str(p.how)
	var at := float(p.hit_t)
	var fire := str(p.glow) == "fire"
	var out := []
	if k in BLADES:
		out.append(["blade_swing", 0.0])
	elif k in SHOTS.slice(0, 3) or k in ["stone", "shot"]:
		out.append(["shot", 0.0])
	elif k.begins_with("throw_") or k in BLUNT and k != "bite":
		out.append(["blunt_swing", 0.0])
	elif k in MAGIC:
		out.append(["fire_bolt" if fire else "spell", 0.0])
	if e.get("nat1", false) == true:
		out.append(["nat1", at])
	elif how in ["hit", "resist"]:
		if p.crit:
			out.append(["crit", at])
		elif k in BLADES:
			out.append(["blade_hit", at])
		elif k in SHOTS:
			out.append(["shot_hit", at])
		elif k in BLUNT:
			out.append(["blunt_hit", at])
	elif how == "save" or AttackFx.is_shot(k):
		out.append(["past", at])
	else:
		out.append(["blocked", at])
	return out

static func _attack(tree: SceneTree, net, e: Dictionary) -> void:
	var a: Dictionary = net.table_token(str(e.get("from_id", "")))
	var b: Dictionary = net.table_token(str(e.get("to_id", "")))
	if a.is_empty() or b.is_empty() or not acted_here(net, a):
		return
	var list := attack_sounds(e, a, b)
	var t := Time.get_ticks_msec()
	for s in list:
		if str(s[0]) == "nat1" and t - _fell_ms < FELL_MS:
			continue  # its 3D die just fell with that sound
		play(tree, str(s[0]), float(s[1]))
	if str(e.get("how", "")) == "hit" and beast(b) and t - _beast_ms > BEAST_GAP:
		_beast_ms = t
		play(tree, "beast_hurt", (float(list[-1][1]) if list.size() else 0.0) + 0.3)

# An area spell its caster put down: Fireball's blast as it lands, another fire spell's flames, any
# other's cast.
static func _area(tree: SceneTree, e: Dictionary) -> void:
	var fx := str(e.get("fx", ""))
	if fx == "fire_ball" and e.get("later", false) != true:
		play(tree, "fireball", SpellFx.FLY - 0.1 if e.has("fc") else 0.0)  # as the flying spark lands
	elif str(e.get("dt", "")).to_lower() == "fire":
		play(tree, "fire_bolt")
	else:
		play(tree, "spell")

static func beast(tk: Dictionary) -> bool:
	return str(Monsters.of(tk).get("type", "")).to_lower().begins_with("beast")

static func _wolf_near(net) -> bool:
	for tk in net.table_tokens():
		if tk is Dictionary:
			var w := (str(tk.get("art", "")) + " " + str(tk.get("name", ""))).to_lower()
			if w.contains("wolf") or w.contains("worg"):
				return true
	return false
