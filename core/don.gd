# How long armor and shields take to put on and take off: the same table in both years' free rules (SRD 5.1 page 64,
# 5.2.1 page 92). The user's pick, 2026-12-25: A of mockups/shots/app/srd-7-14-options-armor-time.jpg, "it asks first",
# and only in a fight: outside one it's on with one tap. The card: ui/sheet.gd _don. What waits is on the character:
#   state.donLater = {id, on, fight, at: "turn" (a shield: a line as your next turn starts, core/turn_due.gd) or "end"
#     (armor: on or off by itself as the fight ends, core/table_net.gd _don_over), since: the turn of yours it was put off
#     in ("" for somebody else's), box: the bag it goes in once it's off}
extends RefCounted

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Edition := preload("res://core/edition.gd")
const MINUTES := {"light": [1, 1], "medium": [5, 1], "heavy": [10, 5]}  # [on, off]; a shield: an action, both ways

const IN_A_FIGHT := "In a fight a shield takes the player's action, and armor takes minutes: the player taps it in Gear, which asks them."

# This player's fight once its turns have begun, running or waiting while the DM is with the others (the party split):
# {} for none, and on the DM's own device. In it, armor and shields ask first.
static func fight(net) -> Dictionary:
	if net == null or net.role == "" or net.is_dm():
		return {}
	var f: Dictionary = net.my_fight()
	return f if int(f.get("round", 0)) > 0 else {}

# "shield", "light", "medium" or "heavy"; "" for anything else.
static func kind(it) -> String:
	if not (it is Dictionary) or not (it.get("armor") is Dictionary):
		return ""
	var k := str(it.armor.get("type", "")).to_lower().get_slice(" ", 0)
	return k if k == "shield" or MINUTES.has(k) else ""

# The suit worn now, {} for none.
static func suit(ch: Dictionary) -> Dictionary:
	for it in U.ag(ch, "items"):
		if it is Dictionary and U.truthy(it.get("equipped")) and MINUTES.has(kind(it)):
			return it
	return {}

# The shield held now, but this one: {} for none. "One at a Time": it comes off first, with an action of its own.
static func held(ch: Dictionary, id: String) -> Dictionary:
	for it in U.ag(ch, "items"):
		if it is Dictionary and U.truthy(it.get("equipped")) and kind(it) == "shield" and str(it.get("id", "")) != id:
			return it
	return {}

# Armor's minutes, on or off, and with them those of the suit that has to come off first: [this one's, that one's, its name].
static func minutes(ch: Dictionary, it: Dictionary, on: bool) -> Array:
	var worn := suit(ch) if on else {}
	var first: bool = not worn.is_empty() and str(worn.get("id", "")) != str(it.get("id", ""))
	return [int(MINUTES[kind(it)][0 if on else 1]), int(MINUTES[kind(worn)][1]) if first else 0, str(worn.get("name", "")) if first else ""]

static func _min(n: int) -> String:
	return "%d minute%s" % [n, "" if n == 1 else "s"]

# The armor card's words: [its title, what it says].
static func words(ch: Dictionary, it: Dictionary, on: bool) -> Array:
	var m := minutes(ch, it, on)
	var all: int = int(m[0]) + int(m[1])
	var said := "Too long for a fight: that's %d rounds." % (all * 10)
	if int(m[1]) > 0:
		said = "Too long for a fight: with %s off first (%s), that's %d rounds." % [m[2], _min(m[1]), all * 10]
	if not on and not Edition.is_2024(ch):
		said += " Somebody helping halves it."  # (SRD 5.1's words are about taking it off only)
	return [("%s takes %s" if on else "Taking %s off takes %s") % [str(it.get("name", "")), _min(m[0])], said]

# The AC with it on, or off.
static func ac_with(ch: Dictionary, id: String, on: bool) -> int:
	var c := ch.duplicate(true)
	Play.set_equipped(c, id, on)
	return int(load("res://core/engine.gd").compute(c).armorClass.total)

# 2024: "You gain the Armor Class benefit of a Shield only if you have training with it."
static func untrained(ch: Dictionary, id: String) -> bool:
	if not Edition.is_2024(ch):
		return false
	var c := ch.duplicate(true)
	Play.set_equipped(c, id, true)
	return load("res://core/item_rules.gd").untrained(c, [], false, "shield") != ""

# ---------- what waits ----------

static func later(ch: Dictionary) -> Dictionary:
	var st = ch.get("state")
	return st.donLater if st is Dictionary and st.get("donLater") is Dictionary else {}

static func set_later(ch: Dictionary, id: String, on: bool, in_fight: String, at: String, since := "") -> void:
	Play._state(ch)["donLater"] = {"id": id, "on": on, "fight": in_fight, "at": at, "since": since}

# It's off: into the bag it was on its way to.
static func put_away(ch: Dictionary, l: Dictionary) -> void:
	if l.has("box") and Play.item(ch, str(l.box)) is Dictionary:
		Play.move_item(ch, str(l.get("id", "")), str(l.box))

static func clear(ch: Dictionary) -> void:
	if not later(ch).is_empty():
		ch.state.erase("donLater")

# What waits in this fight for that moment, while it's still to do: {id, on, name}. now: the turn it is, for a line that
# isn't there yet in the turn it was put off in.
static func due(ch: Dictionary, in_fight: String, at: String, now := "") -> Dictionary:
	var l := later(ch)
	if l.is_empty() or str(l.get("at", "")) != at or str(l.get("fight", "")) != in_fight or (now != "" and str(l.get("since", "")) == now):
		return {}
	var it = Play.item(ch, str(l.get("id", "")))
	if not (it is Dictionary) or U.truthy(it.get("equipped")) == (l.get("on", false) == true):
		return {}
	return {"id": str(l.id), "on": l.get("on", false) == true, "name": str(it.get("name", ""))}

# The fight's over: the armor that waited for it goes on (or comes off), in words; "" when none did.
static func fight_over(ch: Dictionary, was: String) -> String:
	var d := due(ch, was, "end")
	var l := later(ch)
	clear(ch)
	if d.is_empty():
		return ""
	var it: Dictionary = Play.item(ch, d.id)
	var m := minutes(ch, it, d.on)
	Play.set_equipped(ch, d.id, d.on)
	if not d.on:
		put_away(ch, l)
	return "%s is %s now: it took %s." % [d.name, "on" if d.on else "off", _min(int(m[0]) + int(m[1]))]
