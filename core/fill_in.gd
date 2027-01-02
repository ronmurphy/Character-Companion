# The wizard fills in a feature, feat or spell the free rules don't have (the user, 2026-12-12: "the
# wizard, when filling in information, know and understand that it needs to fill it in, in a way
# that the app works so that it can find and read the new info and make use of it").
#
# The wizard reads a page on the web, then asks for a `fill_in` change: the name, a short text in
# its OWN words, the page it read, and the numbers the app runs (uses per rest, bonuses,
# resistances, a spell's damage, save and area). Here that's checked and turned into the app's own
# entries (features, modifiers, resources, spells), each marked with where it came from, so the
# sheet shows "This information came from <site>". Only the player's Yes (or "Level up, add 1")
# puts it on the sheet (core/agent_desk.gd).
#
# The line the user drew (2026-12-12): reading and then "making it our own words while keeping the
# numbers and math the same". So a text that copies the page it came from is turned down.
extends RefCounted

const U := preload("res://core/util.gd")

const TEXT_MAX := 700
const YOURS := "your book"  # the site of what the player typed in themselves: kept in their files, so it stays
# …and as it's said on the screen (the user, 2026-12-23: "your book" read as the Wizard's spellbook).
static func said_site(site: String) -> String:
	return "your rulebook" if site == YOURS else site
# This many words in a row, the same as on the page: copied, not own words. 8 (was 10, 2026-12-13:
# lightly reworded copies got through); own words share 5 or 6 at most ("damage rolls against one target").
const COPY_RUN := 8

# ---------- where it came from ----------

# The site's name for the source line: "dnd5e.wikidot.com" (no "www.").
static func site_of(url: String) -> String:
	var u := url.strip_edges()
	var i := u.find("://")
	if i < 0:
		return ""
	var host := u.substr(i + 3).get_slice("/", 0).get_slice("?", 0).get_slice("#", 0).to_lower()
	if host.begins_with("www."):
		host = host.substr(4)
	return host

# The page the fill-in names must be one the wizard read through the app (pages: desk.pages).
# A wizard with its own web tools (the relay to the owner's computer) names its own: checked = false.
# Returns the page's link as read, or "" when it wasn't read.
static func read_link(url: String, pages: Dictionary) -> String:
	var u := url.strip_edges()
	if pages.has(u):
		return u
	var want := _bare(u)
	for k in pages:
		if _bare(str(k)) == want:
			return str(k)
	return ""

static func _bare(url: String) -> String:
	var u := url.strip_edges().to_lower().get_slice("#", 0)
	for p in ["https://", "http://"]:
		if u.begins_with(p):
			u = u.substr(p.length())
	if u.begins_with("www."):
		u = u.substr(4)
	return u.trim_suffix("/")

# ---------- own words ----------

static func words(s: String) -> PackedStringArray:
	var w := RegEx.create_from_string("[a-z0-9']+").search_all(s.to_lower())
	var out := PackedStringArray()
	for m in w:
		out.append(m.get_string())
	return out

# Does the text share COPY_RUN words in a row with the page?
static func copied(text: String, page: String) -> bool:
	return shared(text, page).size() > 0

# What it shares, each run as long as it goes on.
static func shared(text: String, page: String) -> Array:
	var a := words(text)
	if a.size() < COPY_RUN:
		return []
	var b := words(page)
	var runs := {}
	for i in range(b.size() - COPY_RUN + 1):
		runs[" ".join(b.slice(i, i + COPY_RUN))] = true
	var out := []
	var from := -1
	for i in range(a.size() - COPY_RUN + 2):
		if i <= a.size() - COPY_RUN and runs.has(" ".join(a.slice(i, i + COPY_RUN))):
			from = i if from < 0 else from
		elif from >= 0:
			out.append(" ".join(a.slice(from, i + COPY_RUN - 1)))
			from = -1
	return out

# ---------- what the app runs (the catalogue the wizard writes to) ----------

const Rules := preload("res://core/engine.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

const KINDS := ["feature", "feat", "spell"]
const FEATURE_KINDS := ["class", "species", "background", "feat", "option", "other"]
const ACTIVATIONS := ["action", "bonus action", "reaction", "no action", "special", "minute", "hour"]
const RESETS := ["short", "long", "dawn"]
const DAMAGE := ["acid", "bludgeoning", "cold", "fire", "force", "lightning", "necrotic", "piercing", "poison", "psychic", "radiant", "slashing", "thunder"]
const MonsterSaves := preload("res://core/monster_saves.gd")
const AGAIN := "It repeats the save at the end of each of its turns."
const AOE := ["sphere", "cone", "cube", "line", "cylinder", "emanation"]
const ORIGINS := ["Ranged", "Self", "Touch", "Sight", "Unlimited", "Special"]
const BONUS_SUBS := ["saving-throws", "ability-checks", "passive-perception", "passive-investigation", "passive-insight",
	"initiative", "hit-points-per-level", "armor-class", "armored-armor-class", "unarmored-armor-class", "speed",
	"speed-walking", "weapon-attacks", "melee-weapon-attacks", "ranged-weapon-attacks", "spell-save-dc", "spell-attacks"]
const SPEEDS := ["walking", "flying", "swimming", "climbing", "burrowing"]

static func _skills() -> Array:
	return Rules.SKILLS.map(func(s): return str(s[0]))

static func _abil_full() -> Array:
	return Rules.FULL.values()

static func _is_slug(s: String) -> bool:
	return s != "" and RegEx.create_from_string("^[a-z0-9]+(-[a-z0-9]+)*$").search(s) != null

# "" when the app gives this modifier a meaning (core/engine.gd), else why not.
static func mod_error(m) -> String:
	if not (m is Dictionary):
		return "a modifier must be an object"
	var ty := str(m.get("type", "")).strip_edges().to_lower()
	var sub := str(m.get("subType", "")).strip_edges().to_lower()
	var full := _abil_full()
	var skills := _skills()
	var abil_sub := func(suffix: String) -> bool:
		for a in full:
			if sub == "%s-%s" % [a, suffix]:
				return true
		return false
	var ok := false
	match ty:
		"bonus":
			ok = sub in BONUS_SUBS or sub in skills or abil_sub.call("score") or abil_sub.call("saving-throws") or abil_sub.call("ability-checks") \
				or (sub.begins_with("spell-damage-") and sub.substr(13) in DAMAGE)
		"set":
			ok = abil_sub.call("score") or sub == "unarmored-armor-class" or (sub.begins_with("innate-speed-") and sub.substr(13) in SPEEDS)
		"set-base", "sense":
			ok = sub in Rules.SENSES
		"proficiency":
			ok = abil_sub.call("saving-throws") or sub in skills or _is_slug(sub)
		"expertise":
			ok = sub in skills or sub == "thieves-tools"  # (2014's rogue)
		"half-proficiency":
			ok = sub in skills or sub == "ability-checks"
		"resistance", "immunity", "vulnerability":
			ok = sub in DAMAGE
		"advantage", "disadvantage":
			ok = sub in skills or sub == "initiative" or (_is_slug(sub) and str(m.get("restriction", "")).strip_edges() != "")
		"language":
			ok = _is_slug(sub)
		_:
			ok = _is_slug(ty) and sub in ["bonus-damage", "bonus-range"]  # one spell's own: {type: "eldritch-blast", subType: "bonus-damage"}
	if not ok:
		return "%s/%s isn't one the app uses" % [ty, sub]
	var ab = m.get("ability")
	if ab != null and not (str(ab) in Rules.ABILS):
		return "ability must be one of str, dex, con, int, wis, cha"
	var v = m.get("value")
	if v != null and not (v is int or v is float):
		return "value must be a number"
	return ""

# ---------- the wizard's format guide (tool fill_in_guide) ----------

# The modifiers' part of it (core/book_page.gd tells a page's reader the same).
static func mods_guide() -> Array:
	return [
		"## modifiers the app uses (anything else stays as words)",
		"Each {type, subType, value?, ability?, restriction?}; value is a number, ability (str…cha) adds that modifier.",
		"- bonus: <ability>-score (strength-score…), saving-throws, <ability>-saving-throws, a skill (stealth, sleight-of-hand…), ability-checks, <ability>-ability-checks, passive-perception, initiative, hit-points-per-level (Tough: 2), armor-class, unarmored-armor-class, speed, weapon-attacks (to hit), spell-save-dc, spell-attacks, spell-damage-<damage type> (added to a spell's damage of that type, e.g. spell-damage-radiant with ability cha; with restriction \"one target\" when the rules give it to one target only: the app then leaves it off area spells, whose one roll hits every target).",
		"- set: <ability>-score (raises it to the value), unarmored-armor-class (10 + DEX + ability + value), innate-speed-flying / -swimming / -climbing / -burrowing / -walking (feet).",
		"- sense: darkvision, blindsight, tremorsense, truesight (feet).",
		"- proficiency: <ability>-saving-throws, a skill, an armor, weapon or tool (as a slug). expertise: a skill, or thieves-tools. half-proficiency: a skill or ability-checks.",
		"- resistance / immunity / vulnerability: a damage type (%s)." % ", ".join(DAMAGE),
		"- advantage / disadvantage: a skill or initiative; with restriction (\"against being frightened\") it's shown as a reminder.",
		"- language: its name as a slug.",
		"- One spell's own: {type: \"<spell name as a slug>\", subType: \"bonus-damage\" | \"bonus-range\"} (Agonizing Blast: eldritch-blast, bonus-damage, ability cha).",
	]

static func guide(ch: Dictionary) -> String:
	var year := str(load("res://core/edition.gd").own(ch))
	var casters := []
	for c in U.ag(ch, "classes"):
		if c.get("spellcasting") is Dictionary:
			casters.append(str(c.get("name", "")))
	return "\n".join([
		"# Filling in a feature, feat or spell so the app can use it",
		"This character uses the %s rules: use only %s sources and say so. Rules from the other year are different (2024 moved subclasses to level 3, changed feats and many spells)." % [year, year],
		"",
		"1. Read a page first: web_search, then web_fetch the best page. Any site is fine; the app writes \"This information came from <site>\" on the sheet from the page you name.",
		"2. Then propose_change with one fill_in op per feature, feat or spell. The player sees each as a card and says Yes (or ticks it in the level-up window).",
		"3. text: YOUR OWN WORDS, short (under %d characters): what it does, for a player at the table. Never paste the page: the app turns down a text that shares %d words in a row with the page you read. Keep every number exactly as the rules give it." % [TEXT_MAX, COPY_RUN],
		"4. Put what the app can RUN in the fields below, not only in the text: the app reads no numbers from text.",
		"",
		"## fill_in op",
		"{\"op\": \"fill_in\", \"kind\": \"feature\" | \"feat\" | \"spell\", \"name\": \"Radiant Soul\", \"source_url\": \"<the page you read>\", \"text\": \"<your own words>\", ...}",
		"- A feature or feat: group (where it shows on the Features tab: \"Warlock 6\" for a class or subclass feature at that level, \"Feat\", or the species' name), feature_kind (class, species, background, feat, option: an invocation, a fighting style, a metamagic), activation (action, bonus action, reaction, no action, special: a bonus action or reaction puts it in the turn strip's lists), uses {max: a number, or \"prof\" (the proficiency bonus) or an ability (str…cha: its modifier, at least 1), reset: short | long | dawn} for a feature with limited uses (the app shows its uses and refills them on that rest), modifiers [...].",
		"- A spell: level (0 for a cantrip), castingTime (\"1 action\", \"1 bonus action\", \"1 reaction\", \"1 minute\"), school, range {feet, origin: Ranged | Self | Touch | Sight | Unlimited}, area {shape: sphere | cone | cube | line | cylinder | emanation, size: feet} (the app places it on the map), components (\"V, S, M (a pinch of salt)\"), duration (\"Instantaneous\", \"Concentration, up to 1 minute\"), concentration (true/false), ritual, attack (melee | ranged) or save (str…cha), damage {dice: \"8d6\", type, per_slot: \"1d6\" (added for each slot level above the spell's), cantrip_grows: true (a cantrip's dice grow at levels 5, 11 and 17)}, healing (\"2d8\"), healing_per_slot (\"1d8\": the same die), add_modifier: true (your spellcasting ability modifier is added to the damage or healing).%s" % (" Its class: one of %s (class)." % ", ".join(casters) if casters.size() else ""),
		"- What the spell DOES, for the app to do it (leave out what the page doesn't say):",
		"  on_save: \"half\" | \"none\" | \"all\": the damage on a made save (all: the damage comes either way, and the save is only against on_fail). Always give it with a save and damage, but not with an attack.",
		"  on_fail {conditions: [%s], pick_one: true (the caster picks one of them), words: \"pushed 10 ft away\" (an effect that is no condition, 40 characters at most), repeats: true (it saves again at the end of each of its turns), turns: how many of its turns it lasts (only without concentration; a minute is 10), more_per_slot: 1 (one more creature for each slot level above; not with an attack or an area), when: \"cast\" (only with damage.when: it comes just at the cast; else with that damage each time)}: with a save, on a failed one; with an attack and no save, on a hit; with both, the save comes after the hit and the DM does it." % ", ".join(MonsterSaves.CONDS),
		"  damage.when: \"later\" (not at the cast: as a creature enters it or starts its turn there) | \"again\" (at the cast, and again on later turns); damage.takes: \"action\" | \"bonus action\": what that later damage takes of the caster's turn (always with an attack).",
		"  teleport {feet: 30, seen: true (to a space you can see) | false}: the caster's own token moves on the map.",
		"  A bonus or protection on an ally (AC, temporary hit points, advantage) has no field yet: say it in the text.",
		"",
		"## species op (another race, for a character made in the app)",
		"{\"op\": \"species\", \"name\": \"<its name>\", \"source_url\": \"<the page you read>\", \"size\": \"Small\" | \"Medium\", \"speed\": 30, \"traits\": [{\"name\": \"Brave\", \"text\": \"<your own words>\", \"modifiers\": [{\"type\": \"advantage\", \"subType\": \"saving-throws\", \"restriction\": \"against being frightened\"}]}, {\"name\": \"Quick Hands\", \"text\": \"…\", \"modifiers\": [{\"type\": \"proficiency\", \"subType\": \"sleight-of-hand\"}]}], \"spells\": [{\"name\": \"Light\", \"level\": 1}]}",
		"Every trait goes in this ONE change, each with text and the fields of a feature above (modifiers, uses, activation). The old race's traits, resistances and spells come off by themselves. spells: only those the race gives, level = the character level it comes at. languages: a list. %s" % ("up: the race's ability score increases, e.g. {\"dex\": 2, \"cha\": 1}: ask the player when they may choose." if year == "2014" else "In 2024 a race adds nothing to the ability scores (the background does)."),
		"A race of the free rules needs only {\"op\": \"species\", \"name\": \"Dwarf\"}, and skills: [\"…\"] where it gives skills of the player's choice; a 2024 Human also feat: the Origin feat they choose (ask them).",
		"",
		"\n".join(mods_guide()),
		"",
		"When the player must choose something (an ability, a skill, a damage type), ask them in the chat first. Where you can't ask (the level-up window), leave the choice out and say so in one line.",
	])

# ---------- checking it, and making the app's entries ----------

# A fill_in op → {ok, error?, kind, name, feature?, spell?, mods, resources, fill, view}.
# pages: the desk's pages read (link → text); checked: false for a wizard with its own web tools
# (the relay), whose page the app can't see.
# by_hand: the player typed it from their book (core/book_page.gd): no page, and the words are theirs.
static func build(c: Dictionary, o: Dictionary, pages: Dictionary, checked := true, by_hand := false) -> Dictionary:
	var kind := str(o.get("kind", "")).strip_edges().to_lower()
	if not kind in KINDS:
		return _err("bad_kind", "kind must be feature, feat or spell")
	var name := str(o.get("name", "")).strip_edges()
	if name == "" or name.length() > 80:
		return _err("bad_name", "give its name (under 80 characters)")
	var text := str(o.get("text", "")).strip_edges()
	if text == "" or text.length() > TEXT_MAX:
		return _err("bad_text", "text: your own words, 1 to %d characters" % TEXT_MAX)
	var url := str(o.get("source_url", "")).strip_edges()
	if by_hand:
		checked = false
	elif not (url.begins_with("http://") or url.begins_with("https://")) or site_of(url) == "":
		return _err("no_source", "source_url: the link of the page you read (web_fetch it first)")
	var page := ""
	if checked:
		var got := read_link(url, pages)
		if got == "":
			return _err("source_not_read", "read that page with web_fetch first, then give its link as source_url")
		url = got
		page = str(pages[got])
		if copied(text, page):
			return _err("copied", "the text copies the page: write it in your own words (keep the numbers)")
	# Something with its own text already (from D&D Beyond or the free rules) isn't written over.
	for e in U.ag(c, "spells" if kind == "spell" else "features"):
		if e is Dictionary and str(e.get("name", "")).to_lower() == name.to_lower() and not (e.get("fill") is Dictionary) \
				and str(e.get("srd", "-")) != "" and plain_text(e.get("description")) != "":  # (srd "": only "This spell isn't in the free rules…")
			return _err("has_text", "%s already has its text on the sheet; fill in only what has none" % name)
	var hand := by_hand and site_of(url) == ""
	var fill := {"site": YOURS if hand else site_of(url), "url": "" if hand else url, "at": Time.get_date_string_from_system(), "t": int(Time.get_unix_time_from_system()), "read": checked or by_hand}
	var out := {"ok": true, "kind": kind, "name": name, "fill": fill, "mods": [], "resources": [], "text": text}
	var chips := []
	if kind == "spell":
		var sp := _spell(c, o, name, text, fill)
		if sp.has("error"):
			return sp
		out["spell"] = sp
		chips = spell_chips(sp)
	else:
		var group := str(o.get("group", "")).strip_edges()
		if group == "":
			group = "Feat" if kind == "feat" else "Other"
		var fk := str(o.get("feature_kind", "feat" if kind == "feat" else "class")).strip_edges().to_lower()
		if not fk in FEATURE_KINDS:
			fk = "feat" if kind == "feat" else "other"
		var f := {"name": name, "source": group, "kind": fk, "description": text, "fill": fill}
		var act := str(o.get("activation", "")).strip_edges().to_lower()
		if act != "":
			if not act in ACTIVATIONS:
				return _err("bad_activation", "activation must be one of " + ", ".join(ACTIVATIONS))
			f["activation"] = act
		out["feature"] = f
		var u = o.get("uses")
		if u is Dictionary:
			var r := _resource(c, u, name, group, text, act, fill)
			if r.has("error"):
				return r
			out.resources.append(r)
		var ms = o.get("modifiers", [])
		if not (ms is Array):
			return _err("bad_modifier", "modifiers must be a list")
		for m in ms:
			var e := mod_error(m)
			if e != "":
				return _err("bad_modifier", e + ". " + "Leave it out (say it in the text) if the app has no field for it.")
			var mm := {"type": str(m.get("type", "")).strip_edges().to_lower(), "subType": str(m.get("subType", "")).strip_edges().to_lower(),
				"value": m.get("value"), "ability": m.get("ability"), "restriction": m.get("restriction"),
				"source": group, "from": name, "fillOf": name, "fill": fill}
			out.mods.append(mm)
		chips = feature_chips(c, f, out.resources, out.mods)
	out["view"] = {"name": name, "group": str(out.spell.get("source", "Spell")) + (" · cantrip" if int(out.spell.level) == 0 else " · level %d" % int(out.spell.level)) if kind == "spell" else str(out.feature.source),
		"text": text, "chips": chips, "site": fill.site, "read": checked}
	return out

static func plain_text(html) -> String:
	var t := str(html) if html != null else ""
	return RegEx.create_from_string("<[^>]+>").sub(t, "", true).strip_edges()

static func _err(code: String, why: String) -> Dictionary:
	return {"ok": false, "error": code, "why": why}

static func _resource(c: Dictionary, u: Dictionary, name: String, group: String, text: String, act: String, fill: Dictionary) -> Dictionary:
	var reset := str(u.get("reset", "")).strip_edges().to_lower()
	if not reset in RESETS:
		return _err("bad_uses", "uses.reset must be short, long or dawn")
	var mx = u.get("max")
	var from := ""
	if mx is String:
		from = str(mx).strip_edges().to_lower()
		if not (from == "prof" or from in Rules.ABILS):
			return _err("bad_uses", "uses.max: a number, \"prof\", or an ability (str…cha)")
	elif not (mx is int or mx is float) or int(mx) < 1 or int(mx) > 20:
		return _err("bad_uses", "uses.max: a number from 1 to 20, \"prof\", or an ability")
	var r := {"name": name, "max": int(mx) if from == "" else 1, "used": 0, "reset": reset, "source": group, "description": text,
		"activation": act, "fillOf": name, "fill": fill}
	if from != "":
		r["maxFrom"] = from
		r.max = max_from(c, from)
	return r

# A counter's maximum from the proficiency bonus or an ability's modifier (at least 1).
static func max_from(c: Dictionary, from: String) -> int:
	if from == "prof":
		var lv := 0
		for k in U.ag(c, "classes"):
			lv += int(U.num(k.get("level")))
		return U.prof_bonus(lv)
	if c.is_empty():
		return 1  # nobody's yet (core/my_book.gd): counted once it's on a character
	var abil: Dictionary = Rules.compute(c).abilities
	return maxi(1, int(abil[from].mod)) if abil.has(from) else 1

static func _dice_ok(s: String) -> bool:
	return RegEx.create_from_string("^\\d+d\\d+(\\s*[+-]\\s*\\d+)?$").search(s.strip_edges()) != null

# What an AI writes for a yes, a word or a number (the review, 2026-12-26: "repeats": "true" was a script error, and every
# field after it went without a word): true, "true", "yes", 1; null as nothing; "3" as 3.
static func _yes(v, unsaid := false) -> bool:
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0
	return v.strip_edges().to_lower() in ["true", "yes", "1"] if v is String and v.strip_edges() != "" else unsaid

static func _txt(o: Dictionary, k: String) -> String:
	return "" if o.get(k) == null else str(o[k]).strip_edges()

static func _n(v) -> int:
	return int(v.strip_edges().to_float()) if v is String and v.strip_edges().is_valid_float() else int(U.num(v))

# A field that should be an object and isn't (nothing at all is fine): it was left out without a word.
static func _odd(v) -> bool:
	return v != null and not (v is Dictionary) and not (str(v).strip_edges() in ["", "[]", "false"])

static func _spell(c: Dictionary, o: Dictionary, name: String, text: String, fill: Dictionary) -> Dictionary:
	for x in [["range", "{feet: 60, origin: Ranged}"], ["area", "{shape: sphere, size: 20}"], ["damage", "{dice: \"8d6\", type: \"fire\"}"],
			["on_fail", "{conditions: [\"Prone\"]} or {words: \"pushed 10 ft away\"}"]]:
		if _odd(o.get(x[0])):
			return _err("bad_spell", "%s: an object, %s" % x)
	var lv = o.get("level")
	if not (lv is int or lv is float) or int(lv) < 0 or int(lv) > 9:
		return _err("bad_spell", "level: 0 (a cantrip) to 9")
	var ct := _txt(o, "castingTime")
	if ct == "":
		return _err("bad_spell", "castingTime, e.g. \"1 action\"")
	var casters := []
	for k in U.ag(c, "classes"):
		if k.get("spellcasting") is Dictionary:
			casters.append(str(k.get("name", "")))
	var cls := _txt(o, "class")
	for k in casters:
		if k.to_lower() == cls.to_lower():
			cls = k
	if not cls in casters:
		cls = casters[0] if casters.size() else ""
	var rg = o.get("range", {})
	var rng := {"origin": "Ranged", "feet": 0, "aoeType": null, "aoeValue": null}
	if rg is Dictionary:
		rng.feet = maxi(0, _n(rg.get("feet", 0)))
		var org := _txt(rg, "origin")
		for x in ORIGINS:
			if x.to_lower() == org.to_lower():
				rng.origin = x
		if org == "" and rng.feet == 0:
			rng.origin = "Self"
	var ar = o.get("area")
	if ar is Dictionary:
		var shape := _txt(ar, "shape").to_lower()
		var size := _n(ar.get("size", 0))
		if not shape in AOE or size < 5 or size > 300:
			return _err("bad_spell", "area: {shape: sphere | cone | cube | line | cylinder | emanation, size: 5 to 300 feet}")
		rng.aoeType = U.title(shape)
		rng.aoeValue = size
	var atk := _txt(o, "attack").to_lower()
	if atk != "" and not atk in ["melee", "ranged"]:
		return _err("bad_spell", "attack: melee or ranged")
	var sv := _txt(o, "save").to_lower()
	if sv != "" and not sv in Rules.ABILS:
		return _err("bad_spell", "save: str, dex, con, int, wis or cha")
	var damage = null
	var dm = o.get("damage")
	if dm is Dictionary:
		var dice := _txt(dm, "dice")
		var ty := _txt(dm, "type").to_lower()
		if not _dice_ok(dice) or not ty in DAMAGE:
			return _err("bad_spell", "damage: {dice: \"8d6\", type: a damage type}")
		damage = {"dice": dice, "type": ty, "scaling": null, "steps": []}
		var per := _txt(dm, "per_slot")
		if per != "" and int(lv) > 0:
			if not _dice_ok(per) or SrdSpells.die_of(per) != SrdSpells.die_of(dice):
				return _err("bad_spell", "damage.per_slot: dice of the same kind as damage.dice, e.g. \"1d6\" with \"3d6\"")
			damage.scaling = "slot-level"
			damage.steps = [{"level": 1, "dice": per}]
		elif _yes(dm.get("cantrip_grows")) and int(lv) == 0:
			var m := RegEx.create_from_string("^(\\d+)d(\\d+)").search(dice)
			if m != null:
				damage.scaling = "character-level"
				for i in 3:
					damage.steps.append({"level": [5, 11, 17][i], "dice": "%dd%s" % [int(m.get_string(1)) * (i + 2), m.get_string(2)] + dice.substr(m.get_end())})
	var heal := _txt(o, "healing")
	if heal != "" and not _dice_ok(heal):
		return _err("bad_spell", "healing: dice, e.g. \"2d8\"")
	var hu := _txt(o, "healing_per_slot")
	if heal != "" and hu != "" and int(lv) > 0:
		if RegEx.create_from_string("^\\d+d\\d+$").search(hu) == null or SrdSpells.die_of(hu) != SrdSpells.die_of(heal):
			return _err("bad_spell", "healing_per_slot: dice of the same kind as healing, e.g. \"1d8\"")
	var lasts := _txt(o, "duration")
	var conc: bool = _yes(o.get("concentration")) or lasts.to_lower().begins_with("concentration")
	var own := _does(o, dm if damage != null else {}, sv, atk, int(lv), rng.aoeType != null, conc)
	if own.has("error"):
		return own
	var out := {"name": name, "level": int(lv), "school": _txt(o, "school").capitalize() if _txt(o, "school") != "" else null,
		"source": cls, "ability": null, "prepared": true, "alwaysPrepared": false, "castingTime": ct, "range": rng,
		"components": _txt(o, "components"), "duration": lasts,
		"concentration": conc, "ritual": _yes(o.get("ritual")),
		"attack": atk if atk != "" else null, "save": sv if sv != "" else null, "damage": damage,
		"healing": heal if heal != "" else null, "usesSlot": int(lv) > 0, "uses": null, "description": text, "srd": "mine", "fill": fill}
	if heal != "" and hu != "" and int(lv) > 0:
		out["healUp"] = hu
	if _yes(o.get("add_modifier")) and (damage != null or heal != ""):
		out["addMod"] = true
	if own.has("sc") and not own.sc.has("turns") and not out.concentration and RegEx.create_from_string("(?i)\\d+ (?:round|minute)").search(out.duration) != null:
		own.sc["turns"] = SrdSpells.rounds_of(out.duration)
	out.merge(own)
	if SrdSpells.saves_after(out) and int(U.dg(out, "sc").get("up", 0)) > 0:
		return _err("bad_spell", "on_fail.more_per_slot: not when the damage comes either way. Say it in the text.")
	return out

# What a spell does, for the app to do it (2026-12-26, the user's idea: "the srd script for new spells or such the wizard
# may bring in"): the same fields the free rules' spells have, on the spell itself. sc: data/in_app.json's save_cond
# (core/in_app.gd save_cond_in); onSave, damageWhen, againCost: core/srd_spells.gd; jump, jumpTo: teleport_in.
# area, conc: it has one. A field the app can't do is turned down with why, so the card never says more than a cast does
# (the review, 2026-12-26).
static func _does(o: Dictionary, dm: Dictionary, sv: String, atk: String, lv: int, area: bool, conc: bool) -> Dictionary:
	var out := {}
	var os := _txt(o, "on_save").to_lower()
	if os != "":
		if not os in ["half", "none", "all"] or sv == "":
			return _err("bad_spell", "on_save: half, none or all (the damage either way), for a spell with a save")
		if os == "half" and atk != "":
			return _err("bad_spell", "on_save: leave it out with an attack (its damage comes on the hit)")
		if os == "all" and area:
			return _err("bad_spell", "on_save \"all\": not for a spell with an area. Leave the save and on_fail out and say them in the text.")
		if atk == "" and not dm.is_empty():
			out["onSave"] = os
	var wh := _txt(dm, "when").to_lower()
	if wh != "" and wh != "cast":
		if not wh in ["later", "again"]:
			return _err("bad_spell", "damage.when: later or again (leave it out for damage at the cast)")
		out["damageWhen"] = wh
		var tk := _txt(dm, "takes").to_lower().trim_suffix(" action")
		if not tk in ["", "action", "bonus"]:
			return _err("bad_spell", "damage.takes: action or bonus action")
		if tk == "" and atk != "":
			return _err("bad_spell", "damage.takes: with an attack, say what each later attack takes: action or bonus action")
		out["againCost"] = tk
	var of = o.get("on_fail")
	if of is Dictionary and not of.is_empty():
		if sv == "" and atk == "":
			return _err("bad_spell", "on_fail needs a save (or an attack: then it's on a hit)")
		if atk != "" and area:
			return _err("bad_spell", "on_fail: not for an attack with an area too. Say it in the text.")
		var of_c = of.get("conditions")
		if of_c is String:
			of_c = [of_c] if of_c.strip_edges() != "" else []
		if of_c != null and not (of_c is Array):
			return _err("bad_spell", "on_fail.conditions: a list, [\"Prone\"]")
		var cs := []
		for x in of_c if of_c != null else []:
			var n := str(x).strip_edges().capitalize()
			if not n in MonsterSaves.CONDS:
				return _err("bad_spell", "on_fail.conditions: any of %s. Another effect goes in on_fail.words." % ", ".join(MonsterSaves.CONDS))
			if not n in cs:
				cs.append(n)
		var w := _txt(of, "words")
		if cs.is_empty() and w == "" or w.length() > 40 or cs.size() > 3:
			return _err("bad_spell", "on_fail: conditions (3 at most), or words (40 characters at most)")
		var sc := {"cond": cs} if not (_yes(of.get("pick_one")) and cs.size() > 1) else {"cond": [], "choose": cs}
		if w != "":
			sc["fail"] = w
		if _yes(of.get("repeats")) and sv != "":
			sc["resave"] = true
			sc["note"] = AGAIN
		if _n(of.get("turns", 0)) > 0 and not conc:
			sc["turns"] = mini(600, _n(of.turns))
		# With damage on later turns: with that damage each time, or only at the cast.
		var first := _txt(of, "when").to_lower()
		if not first in ["", "cast", "damage"]:
			return _err("bad_spell", "on_fail.when: cast (only at the cast), or leave it out")
		if out.has("damageWhen") and first == "cast" and wh == "later" and (sv == "" or atk != ""):
			return _err("bad_spell", "on_fail.when: cast needs a save at the cast, and no attack")
		if out.has("damageWhen") and first != "cast":
			sc["again"] = true
			if wh == "later":
				sc["later"] = true
		if _n(of.get("more_per_slot", 0)) > 0 and lv > 0:
			if atk != "" or area or sc.has("later"):
				return _err("bad_spell", "on_fail.more_per_slot: only for a save by single creatures at the cast (no attack, no area). Say it in the text.")
			sc["up"] = mini(3, _n(of.more_per_slot))
		out["sc"] = sc
	var tp = o.get("teleport")
	if tp is int or tp is float or tp is String and _n(tp) > 0:
		tp = {"feet": _n(tp)}
	if _odd(tp):
		return _err("bad_spell", "teleport: {feet: 5 to 1000, seen: true | false}")
	if tp is Dictionary and not tp.is_empty():
		var ft := _n(tp.get("feet", 0))
		if ft < 5 or ft > 1000:
			return _err("bad_spell", "teleport: {feet: 5 to 1000, seen: true | false}")
		out["jump"] = ft
		out["jumpTo"] = "you can see" if _yes(tp.get("seen"), true) else "in range, seen or not"
	return out

# ---------- in words: what the app will use ----------

static func mod_words(c: Dictionary, m: Dictionary) -> String:
	var ty := str(m.get("type", ""))
	var sub := str(m.get("subType", ""))
	var v := U.num(m.get("value"))
	var ab = m.get("ability")
	var amount := ""
	if ab != null and str(ab) in Rules.ABILS:
		var mod := 0
		if not c.is_empty():
			var a: Dictionary = Rules.compute(c).abilities
			mod = int(a[str(ab)].mod) if a.has(str(ab)) else 0
		amount = "%s (%s)" % [U.signed(int(v) + mod), Rules.SHORT[str(ab)]]
	else:
		amount = U.signed(int(v))
	match ty:
		"resistance", "immunity", "vulnerability":
			return "%s: %s" % [U.title(ty), sub]
		"sense", "set-base":
			return "%s %d ft" % [U.title(sub), int(v)]
		"language":
			return "Language: " + U.title(sub)
		"proficiency", "expertise", "half-proficiency":
			return "%s: %s" % [U.title(ty), U.title(sub)]
		"advantage", "disadvantage":
			return "%s on %s%s" % [U.title(ty), U.title(sub), (" " + str(m.restriction)) if str(m.get("restriction", "")).strip_edges() != "" and m.get("restriction") != null else ""]
		"set":
			if sub.begins_with("innate-speed-"):
				return "%s speed %d ft" % [U.title(sub.substr(13)), int(v)]
			return "%s %d" % [U.title(sub), int(v)]
		"bonus":
			if sub.begins_with("spell-damage-"):
				return "%s to a spell's %s damage%s" % [amount, sub.substr(13), " (one target: not on area spells)" if str(m.get("restriction", "")) == "one target" else ""]
			if sub == "hit-points-per-level":
				return "%s hit points per level" % amount
			if sub.ends_with("-score"):
				return "%s %s score" % [amount, U.title(sub.trim_suffix("-score"))]
			return "%s %s" % [amount, U.title(sub).replace("Armor Class", "AC")]
	if sub == "bonus-damage":
		return "%s to %s damage" % [amount, U.title(ty)]
	if sub == "bonus-range":
		return "+%d ft %s range" % [int(v), U.title(ty)]
	return "%s %s" % [U.title(ty), U.title(sub)]

static func feature_chips(c: Dictionary, f: Dictionary, res: Array, mods: Array) -> Array:
	var out := []
	var act := str(f.get("activation", ""))
	if act in ["bonus action", "reaction", "action"]:
		out.append({"bonus action": "In your bonus actions", "reaction": "A reaction", "action": "An action"}[act])
	for r in res:
		if c.is_empty() and str(r.get("maxFrom", "")) != "":
			out.append("Uses: your %s, %s" % ["proficiency bonus" if r.maxFrom == "prof" else Rules.SHORT[r.maxFrom] + " bonus", "back at dawn" if r.reset == "dawn" else "per %s rest" % r.reset])
			continue
		out.append("%d use%s per %s rest" % [int(r.max), "" if int(r.max) == 1 else "s", str(r.reset)] if r.reset != "dawn" else "%d use%s, back at dawn" % [int(r.max), "" if int(r.max) == 1 else "s"])
	for m in mods:
		out.append(mod_words(c, m))
	return out

static func spell_chips(sp: Dictionary) -> Array:
	var out := []
	var dm = sp.get("damage")
	if dm is Dictionary:
		out.append("%s %s" % [dm.dice, dm.type] + (" (+%s a slot)" % dm.steps[0].dice if str(dm.get("scaling", "")) == "slot-level" else "") + (" (grows)" if str(dm.get("scaling", "")) == "character-level" else "") + (" + your modifier" if sp.get("addMod", false) else ""))
	if sp.get("healing") != null:
		out.append("Heals " + str(sp.healing) + (" + your modifier" if sp.get("addMod", false) else "") + (" (+%s a slot)" % sp.healUp if sp.has("healUp") else ""))
	if sp.get("attack") != null:
		out.append("%s spell attack" % U.title(sp.attack))
	if sp.get("save") != null:
		# After the hit or the damage (a smite's): the damage goes with no save, and the DM's card says the save in words.
		if SrdSpells.saves_after(sp):
			out.append_array(["Then a %s save" % Rules.SHORT[str(sp.save)], "The DM does that save"])
		else:
			out.append("%s save" % Rules.SHORT[str(sp.save)] + (str({"half": ", half on a made one", "none": ", no damage on a made one"}.get(str(sp.get("onSave", "")), "")) if dm is Dictionary else ""))
	# Short ones, a chip each: a chip doesn't wrap, and a phone's card is narrow.
	if sp.get("sc") is Dictionary:
		var on := "Failed save: " if sp.get("save") != null else "On a hit: "
		if str(sp.get("damageWhen", "")) in ["later", "again"] and not sp.sc.get("again", false):
			on = "At the cast, f" + on.substr(1) if sp.get("save") != null else "On the first hit: "
		if sp.sc.get("choose") is Array:
			out.append(on + " or ".join(sp.sc.choose))
		elif (sp.sc.get("cond", []) as Array).size():
			out.append(on + ", ".join(sp.sc.cond.slice(0, -1)) + (" and " if sp.sc.cond.size() > 1 else "") + str(sp.sc.cond[-1]))
		if str(sp.sc.get("fail", "")) != "":
			out.append(on + str(sp.sc.fail))
		var dms := SrdSpells.saves_after(sp)  # the DM keeps its turns too: in the words on their card
		if sp.sc.get("resave", false) and not dms:
			out.append("Saves again each turn")
		if int(sp.sc.get("turns", 0)) > 0 and not dms:
			out.append("Lasts %d turn%s" % [int(sp.sc.turns), "" if int(sp.sc.turns) == 1 else "s"])
		if int(sp.sc.get("up", 0)) > 0:
			out.append("+%d creature%s a slot" % [int(sp.sc.up), "" if int(sp.sc.up) == 1 else "s"])
	if str(sp.get("damageWhen", "")) in ["later", "again"]:
		out.append("Damage comes later" if str(sp.damageWhen) == "later" else "Damage again on later turns")
		if str(sp.get("againCost", "")) != "":
			out.append("Later damage: your " + ("bonus action" if str(sp.againCost) == "bonus" else "action"))
	if int(U.num(sp.get("jump", 0))) > 0:
		out.append("Teleports you %d ft" % int(sp.jump) + (", seen or not" if str(sp.get("jumpTo", "you can see")) != "you can see" else ""))
	var rg: Dictionary = sp.get("range", {})
	if rg.get("aoeType") != null:
		out.append("%d-ft %s on the map" % [int(rg.aoeValue), str(rg.aoeType).to_lower()])
	if sp.get("concentration", false):
		out.append("Concentration")
	return out

# The chips and site of something already on the sheet (the Features tab, a spell's card).
static func view_of(c: Dictionary, kind: String, entry: Dictionary) -> Dictionary:
	var fill: Dictionary = entry.get("fill", {}) if entry.get("fill") is Dictionary else {}
	if kind == "spell":
		return {"chips": spell_chips(entry), "site": str(fill.get("site", "")), "read": fill.get("read", true) != false}
	var nm := str(entry.get("name", ""))
	var res := U.ag(c, "resources").filter(func(r): return str(r.get("fillOf", "")) == nm)
	var mods := U.ag(c, "modifiers").filter(func(m): return str(m.get("fillOf", "")) == nm)
	return {"chips": feature_chips(c, entry, res, mods), "site": str(fill.get("site", "")), "read": fill.get("read", true) != false}

# ---------- putting it on the sheet ----------

# Puts a build on the character: a feature or spell of the same name is filled in (one with no
# text, or an earlier fill-in) or added; its earlier fill-in modifiers and counter are replaced.
# tag: a level-up's id, so − on that level takes it back (core/level_up.gd).
static func put(c: Dictionary, b: Dictionary, tag := "") -> void:
	var name := str(b.name)
	for k in ["modifiers", "resources"]:
		if not (c.get(k) is Array):
			c[k] = []
	var used := 0
	for r in c.resources:
		if str(r.get("fillOf", "")) == name:
			used = int(U.num(r.get("used")))
	c["modifiers"] = c.modifiers.filter(func(m): return str(m.get("fillOf", "")) != name)
	c["resources"] = c.resources.filter(func(r): return str(r.get("fillOf", "")) != name)
	for m in b.get("mods", []):
		var mm: Dictionary = (m as Dictionary).duplicate(true)
		if tag != "":
			mm["levelUp"] = tag
		c.modifiers.append(mm)
	for r in b.get("resources", []):
		var rr: Dictionary = (r as Dictionary).duplicate(true)
		rr["used"] = mini(used, int(rr.max))
		if tag != "":
			rr["levelUp"] = tag
		c.resources.append(rr)
	if b.get("spell") is Dictionary:
		_put_entry(c, "spells", b.spell, tag, ["prepared", "alwaysPrepared", "source", "ability", "uses", "usesSlot"])
	elif b.get("feature") is Dictionary:
		_put_entry(c, "features", b.feature, tag, ["source", "kind", "level", "levelUp"])
	regrow(c)

# The same thing at another place on the sheet (a feat: "Feat (level 4)").
static func placed(b: Dictionary, source: String) -> Dictionary:
	var out: Dictionary = b.duplicate(true)
	if out.get("feature") is Dictionary:
		out.feature["source"] = source
	for k in ["mods", "resources"]:
		for e in out.get(k, []):
			e["source"] = source
	return out

static func _put_entry(c: Dictionary, key: String, e: Dictionary, tag: String, keep: Array) -> void:
	if not (c.get(key) is Array):
		c[key] = []
	var nw: Dictionary = e.duplicate(true)
	if tag != "":
		nw["levelUp"] = tag
	for i in c[key].size():
		var old = c[key][i]
		if old is Dictionary and str(old.get("name", "")).to_lower() == str(e.name).to_lower():
			# Its place on the sheet stays (a feat stays a feat, a spell stays prepared).
			for k in keep:
				if old.has(k) and old[k] != null and str(old[k]) != "":
					nw[k] = old[k]
			c[key][i] = nw
			return
	c[key].append(nw)

# Counters whose maximum follows the proficiency bonus or an ability (after a level-up, a new score).
static func regrow(c: Dictionary) -> void:
	for r in U.ag(c, "resources"):
		if str(r.get("maxFrom", "")) != "":
			r["max"] = max_from(c, str(r.maxFrom))
			r["used"] = mini(int(U.num(r.get("used"))), int(r.max))
	for s in U.ag(c, "spells"):  # a spell's free casts too (a 2024 Forest Gnome's Speak with Animals)
		var u = s.get("uses")
		if u is Dictionary and str(u.get("maxFrom", "")) != "":
			u["max"] = max_from(c, str(u.maxFrom))
			u["used"] = mini(int(U.num(u.get("used"))), int(u.max))

# Takes a fill-in off again (the feature or spell, its modifiers and counter).
static func remove(c: Dictionary, name: String) -> void:
	for k in ["features", "spells"]:
		c[k] = U.ag(c, k).filter(func(e): return not (str(e.get("name", "")) == name and e.get("fill") is Dictionary))
	for k in ["modifiers", "resources"]:
		c[k] = U.ag(c, k).filter(func(e): return str(e.get("fillOf", "")) != name)

# After a Refresh from D&D Beyond (core/refresh.gd): the wizard's fill-ins stay, unless D&D Beyond
# now has that feature or spell with its own text (then D&D Beyond's wins). A level-up's own come
# back with the level-up (LevelUp.replay), so they're left to it.
static func carry(old: Dictionary, out: Dictionary) -> void:
	for pair in [["features", "feature"], ["spells", "spell"]]:
		for e in U.ag(old, pair[0]):
			if not (e.get("fill") is Dictionary) or str(e.get("levelUp", "")) != "":
				continue
			var nm := str(e.get("name", ""))
			var theirs := U.ag(out, pair[0]).filter(func(x): return str(x.get("name", "")).to_lower() == nm.to_lower())
			if theirs.size() and str(theirs[0].get("description", "")).strip_edges() != "":
				continue
			var b := {"name": nm, "mods": U.ag(old, "modifiers").filter(func(m): return str(m.get("fillOf", "")) == nm),
				"resources": U.ag(old, "resources").filter(func(r): return str(r.get("fillOf", "")) == nm)}
			b[pair[1]] = e
			put(out, b)

# ---------- asking ----------

# The question for the level-up window (ui/level_up.gd): what the free rules don't have at this level.
static func levelup_question(ch: Dictionary, p: Dictionary, also: Array) -> String:
	var who := str(U.dg(ch, "identity").get("name", "This character"))
	var year := str(load("res://core/edition.gd").own(ch))
	var asks := []
	if str(p.get("sub_note", "")) != "":
		asks.append("what %s gives at %s level %d (only that level's new features)" % [p.sub, p["class"], int(p.to)])
	asks.append_array(also)
	var lines := [
		"[From the app's level-up window, not typed by the player] %s (the %s rules) is levelling up: %s %d → %d%s." % [who, year, p["class"], int(p.from), int(p.to), (", subclass " + str(p.sub)) if str(p.sub) != "" else ""],
		"The app has the free rules' class features already. Look up %s on the web (%s rules only)." % ["; and ".join(asks), year],
		"Call fill_in_guide first for the format. Then one propose_change with a fill_in op for each new feature (group \"%s %d\"; a feat: group \"Feat\"). The player ticks them in the level-up window." % [p["class"], int(p.to)],
		"If nothing is new at this level, say so in one line and propose nothing.",
	]
	if str(load("res://core/agent_prefs.gd").value("kind", "")) == "relay":
		lines.append("\n" + guide(ch))
	return "\n".join(lines)

# The "Fill in with the wizard" question for one feature, feat or spell on the sheet.
static func fill_question(ch: Dictionary, kind: String, name: String, where := "") -> String:
	var year := str(load("res://core/edition.gd").own(ch))
	var what: String = {"feature": "feature", "feat": "feat", "spell": "spell"}.get(kind, "feature")
	var q := "Please fill in my %s \"%s\"%s (%s rules) so the app can use it. Call fill_in_guide first, read a page about it, then ask me with a fill_in change." % [what, name, (" (" + where + ")") if where != "" else "", year]
	if str(load("res://core/agent_prefs.gd").value("kind", "")) == "relay":
		q += "\n\n" + guide(ch)
	return q
