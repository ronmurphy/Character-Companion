extends RefCounted
# The free rules' example traps, ready to send (SRD 5.1 pages 196 to 198, SRD 5.2 pages 199 to 202), and 2014's save
# DCs, attack bonuses and damage by how bad a trap is (5.1 page 196). ui/trap_pick.gd lists them; a step fills in
# Call a save (ui/save_call.gd fill_trap) or Hurt (ui/hurt_heal.gd fill_trap), which the DM still sends.
# Left out: 2014's Sphere of Annihilation, which rolls nothing ("any matter that enters it is instantly obliterated").

const TIERS := ["1–4", "5–10", "11–16", "17–20"]  # the levels both years' tables go by

# {name, spot: finding it and stopping it, steps: [{card: "save", ab, dc, dmg, half, conds, secs} or {card: "hurt", dmg,
# hit: it rolls to hit with that} or {card: "fall", ft}, say: what comes with it}]}. A list of four in dc, dmg, ft, die or
# say: by TIERS. die: each dart's, with 1d3 of them.
const ALL := {
	"2014": [
		{"name": "Collapsing roof", "spot": "The trip wire: DC 10 to spot, thieves' tools DC 15.", "steps": [
			{"card": "save", "ab": "DEX", "dc": 15, "dmg": "4d10 bludgeoning", "half": true, "say": "Everyone under it. The rubble is difficult terrain."}]},
		{"name": "Falling net", "spot": "The trip wire and the net: DC 10 to spot, thieves' tools DC 15.", "steps": [
			{"card": "save", "ab": "STR", "dc": 10, "conds": ["Prone"], "say": "A 10-foot square. All under it are Restrained, whatever they roll: put that on too. A DC 10 Strength check (an action) or 5 slashing damage to the net (AC 10) frees one."}]},
		{"name": "Fire-breathing statue", "spot": "The pressure plate: DC 15 to spot. An iron spike under it, or Dispel Magic (DC 13) on the statue.", "steps": [
			{"card": "save", "ab": "DEX", "dc": 13, "dmg": "4d10 fire", "half": true, "say": "A 30-foot cone."}]},
		{"name": "Pit", "spot": "Under a cloth: DC 10 to spot. Under a lid: Perception DC 15, and Investigation DC 15 to be sure. One that locks: Strength DC 20 to pry it open.", "steps": [
			{"card": "fall", "ft": 10, "say": "10 or 20 feet deep, or more."}]},
		{"name": "Spiked pit", "spot": "Found and stopped as a pit is.", "steps": [
			{"card": "fall", "ft": 10, "say": "The fall first, then the spikes."},
			{"card": "hurt", "dmg": "2d10 piercing", "say": "The spikes, for whoever fell."},
			{"card": "save", "ab": "CON", "dc": 13, "dmg": "4d10 poison", "half": true, "say": "Only with poison on the spikes, for whoever they hurt."}]},
		{"name": "Poison darts", "spot": "The holes: DC 15 to spot. The plate: Investigation DC 15; an iron spike under it, or the holes stuffed.", "steps": [
			{"card": "hurt", "hit": 8, "dmg": "1d4 piercing", "say": "Four darts, each at someone at random within 10 feet of the plate."},
			{"card": "save", "ab": "CON", "dc": 15, "dmg": "2d10 poison", "half": true, "say": "For each dart that hit."}]},
		{"name": "Poison needle", "spot": "In a lock: Investigation DC 20, thieves' tools DC 15. Failing to pick the lock sets it off.", "steps": [
			{"card": "hurt", "dmg": "1 piercing plus 2d10 poison", "say": "Whoever opened it, with no save. Then the poison."},
			{"card": "save", "ab": "CON", "dc": 15, "conds": ["Poisoned"], "secs": 3600}]},
		{"name": "Rolling sphere", "spot": "Trapdoor and plate: Perception DC 15 or Investigation DC 15. An iron spike under the plate.", "steps": [
			{"card": "save", "ab": "DEX", "dc": 15, "dmg": "10d10 bludgeoning", "conds": ["Prone"], "say": "Everyone rolls initiative, the sphere with +8. It rolls 60 feet a turn; whoever it reaches saves. A DC 20 Strength check within 5 feet (an action) slows it by 15 feet."}]},
	],
	"2024": [
		{"name": "Collapsing roof", "spot": "Search: Perception DC 11. Then the wire is cut or stepped over, with no roll.", "steps": [
			{"card": "save", "ab": "DEX", "dc": [13, 15, 17, 19], "dmg": ["2d10 bludgeoning", "4d10 bludgeoning", "10d10 bludgeoning", "18d10 bludgeoning"], "half": true, "say": "Everyone under it. The rubble is Difficult Terrain."}]},
		{"name": "Falling net", "spot": "Search: Perception DC 11. Then the wire is cut or stepped over, with no roll.", "steps": [
			{"card": "save", "ab": "DEX", "dc": [10, 12, 14, 16], "conds": ["Restrained"], "say": [
				"The one who crossed the wire. An action and Athletics DC 10 frees them.", "The one who crossed the wire. An action and Athletics DC 12 frees them.",
				"The one who crossed the wire. An action and Athletics DC 14 frees them.", "The one who crossed the wire. An action and Athletics DC 16 frees them."]}]},
		{"name": "Fire-casting statue", "spot": "The glyph: Perception DC 10 within 5 feet, then Arcana DC 15; a sharp tool ruins it. The plate: Perception DC 15; an iron spike under it.", "steps": [
			{"card": "save", "ab": "DEX", "dc": 15, "dmg": ["2d10 fire", "4d10 fire", "10d10 fire", "18d10 fire"], "half": true, "say": ["A 15-foot Cone.", "A 30-foot Cone.", "A 60-foot Cone.", "A 120-foot Cone."]}]},
		{"name": "Hidden pit", "spot": "Study: Investigation DC 15. An iron spike by the lid, or Arcane Lock.", "steps": [
			{"card": "fall", "ft": [10, 30, 60, 120], "say": "Smooth walls: only a Climb Speed, climbing gear or magic gets them out."}]},
		{"name": "Poisoned darts", "spot": "The holes: Perception DC 15; plug them. The plate: Perception DC 15; an iron spike under it.", "steps": [
			{"card": "save", "ab": "DEX", "dc": 13, "die": ["1d6", "2d6", "4d6", "7d6"], "say": "Everyone in the darts' path."}]},
		{"name": "Poisoned needle", "spot": "In a lock: Perception DC 15, then Sleight of Hand DC 15 (an action). Failing sets it off; Knock doesn't.", "steps": [
			{"card": "save", "ab": "CON", "dc": [11, 13, 15, 17], "dmg": ["1d10 poison", "2d10 poison", "4d10 poison", "10d10 poison"], "half": true, "conds": ["Poisoned"], "secs": 3600}]},
		{"name": "Rolling stone", "spot": "The plate: Investigation DC 15; an iron spike under it. For level 11 and up.", "steps": [
			{"card": "save", "ab": "DEX", "dc": 15, "dmg": "10d10 bludgeoning", "conds": ["Prone"], "say": "Everyone near rolls Initiative, the stone with +8. It rolls 60 feet a turn; whoever it reaches saves. Athletics DC 20 (an action) slows it by 15 feet. AC 17, 100 HP, damage under 10 does nothing."}]},
		{"name": "Spiked pit", "spot": "Study: Investigation DC 15. An iron spike by the lid, or Arcane Lock.", "steps": [
			{"card": "fall", "ft": [10, 30, 60, 120], "say": "The fall first, then the spikes."},
			{"card": "hurt", "dmg": ["2d8 piercing", "3d8 piercing", "8d8 piercing", "13d8 piercing"], "say": "The spikes, for whoever fell."}]},
	],
}

# 2014's three: [its name, the save DCs, the attack bonuses, the DC and the bonus filled in, the damage by TIERS].
const HOW_BAD := [
	["Setback", "10–11", "+3 to +5", 10, 4, ["1d10", "2d10", "4d10", "10d10"]],
	["Dangerous", "12–15", "+6 to +8", 13, 7, ["2d10", "4d10", "10d10", "18d10"]],
	["Deadly", "16–20", "+9 to +12", 18, 10, ["4d10", "10d10", "18d10", "24d10"]],
]

static func tier(level: int) -> int:
	return 0 if level < 5 else (1 if level < 11 else (2 if level < 17 else 3))

# That year's traps, at these levels: ALL's rows with one number each.
static func list(year: String, at: int) -> Array:
	return (ALL["2024" if year == "2024" else "2014"] as Array).map(func(tr):
		return {"name": tr.name, "spot": tr.spot, "steps": tr.steps.map(_at.bind(at))})

static func _at(step: Dictionary, at: int) -> Dictionary:
	var out := step.duplicate(true)
	for k in ["dc", "dmg", "ft", "die", "say"]:
		if out.get(k) is Array:
			out[k] = out[k][at]
	return out

# One of the DM's own, by how bad it is (2014's table; 2024's free rules have none): [] for 2024.
static func own(year: String, at: int) -> Array:
	if year == "2024":
		return []
	return HOW_BAD.map(func(h): return {"name": h[0], "spot": "Save DC %s, or %s to hit." % [h[1], h[2]], "own": true, "steps": [
		{"card": "save", "ab": "DEX", "dc": h[3], "dmg": h[5][at], "half": true}, {"card": "hurt", "hit": h[4], "dmg": h[5][at]}]})

# What a step does, for its button: "DEX DC 15 · 4d10 fire, half", "+8 to hit · 1d4 piercing", "Falls 10 ft · 1d6".
static func words(step: Dictionary) -> String:
	match str(step.card):
		"fall":
			return "Falls %d ft · %dd6" % [int(step.ft), mini(int(step.ft) / 10, 20)]
		"hurt":
			return ("+%d to hit · " % int(step.hit) if step.has("hit") else "") + str(step.dmg)
	var bits := ["%s DC %d" % [step.ab, int(step.dc)]]
	if step.has("die"):
		bits.append("1d3 darts, %s poison each" % step.die)
	elif str(step.get("dmg", "")) != "":
		bits.append(str(step.dmg) + (", half" if step.get("half", false) else ""))
	bits.append_array(step.get("conds", []).map(func(c): return str(c) + (", 1 hour" if int(step.get("secs", 0)) == 3600 else "")))
	return " · ".join(bits)

# The darts counted (1d3), for the card: the same number for everyone who fails.
static func rolled(step: Dictionary) -> Dictionary:
	if not step.has("die"):
		return step
	var n := randi_range(1, 3)
	return step.merged({"dmg": "%dd6 poison" % (n * int(str(step.die).get_slice("d", 0))), "say": "%s 1d3: %d dart%s." % [step.say, n, "" if n == 1 else "s"]}, true)
