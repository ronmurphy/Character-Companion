# The rules a character plays by, "2014" or "2024". The sheet's own: meta.rules, the import's guess
# (2024 when a class comes from a 2024 book) or the player's pick in the name menu (meta.rulesSet:
# the user's pick A, 2026-12-11, mockups/shots/app/edition-options.jpg; a Refresh from D&D Beyond
# keeps it). Everything that differs between the editions asks here: potions, Wild Shape,
# exhaustion, Inspiration, spells' text, the agent's answers.
# lock: an edition for every sheet on this device ("" for each sheet's own), for a DM's table that
# plays one edition (the user's idea, 2026-12-11: the DM picks one and enforces it).
extends RefCounted

const U := preload("res://core/util.gd")
const EDITIONS := ["2014", "2024"]

static var lock := ""
# The table's rule on carried weight, for every sheet on this device ("" for each sheet's own setting):
# "on" by the rules (15 x Strength, coins too), "off" not counted (core/engine.gd carrying).
static var weigh := ""

static func of(ch: Dictionary) -> String:
	if lock in EDITIONS:
		return lock
	return own(ch)

# The sheet's own, whatever the table says.
static func own(ch: Dictionary) -> String:
	return "2024" if str(U.dg(ch, "meta").get("rules", "2014")) == "2024" else "2014"

static func is_2024(ch: Dictionary) -> bool:
	return of(ch) == "2024"

# The player's pick: the sheet's own edition from now on (meta.rulesSet: chosen, not guessed).
static func set_own(ch: Dictionary, ed: String) -> void:
	if not ed in EDITIONS:
		return
	if not (ch.get("meta") is Dictionary):
		ch["meta"] = {}
	ch.meta["rules"] = ed
	ch.meta["rulesSet"] = true

# What changes for a player, in a line (the note after switching).
static func what_changes(ed: String) -> String:
	if ed == "2024":
		return "Potions are a bonus action. Wild Shape gives temp HP and keeps your own. Exhaustion is −2 to d20s a level. Heroic Inspiration."
	return "Potions take your action. Wild Shape uses the beast's hit points. Exhaustion is the six levels of trouble. Inspiration."
