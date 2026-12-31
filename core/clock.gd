# The table's game clock (the user's pick A, 2026-12-16, mockups/shots/app/clock-options.jpg): the DM
# moves it (+1 min … +1 day, ui/clock_card.gd), a fight's round adds 6 seconds, and every device at
# the table has it (core/table_net.gd clock), so what lasts an hour ends when the hour is up.
#
# The clock: {id, e: seconds passed since the start (only this counts for effects), off: the calendar's
# seconds at e = 0 (Set changes only this: nothing runs out), on: the DM has used it, u: the seconds
# the DM's last step added, at: when it last changed (this world's time)}.
#
# undo: how many of the DM's steps can be taken back.
#
# On a sheet, state.clk = {id, on, e (as last seen), t: {key: the second it began}}: when each thing
# with a time was first seen by the clock (stamp), so no cast has to know about it. state.clkBack =
# the last few that ran out, to put back when the DM takes the time back. state.clkWas = the same of the
# last few other clocks, for when one comes back (the table opened before its DM came, Start over undone).
# While the DM uses the clock (on) only its time counts, at home too: not this world's
# (core/item_play.gd prune, play.gd inspired).
#
# A player in a fight has that fight's time (core/table_net.gd _my_time): the clock with e its rounds',
# and g: the table's own second, f: the fight's id, slack: 6 until their turn has come this round.
extends RefCounted

const U := preload("res://core/util.gd")
const DAY := 86400
const START := 8 * 3600  # Day 1, 8:00 am
const REST := 8 * 3600
const REST_GAP := 16 * 3600

static func fresh() -> Dictionary:
	return {"id": "%x-%x" % [int(Time.get_unix_time_from_system()), randi() % 65536], "e": 0, "off": START, "on": false, "u": 0, "undo": 0, "tag": "", "at": 0}

# What came from the settings or another device, as a clock ({}: it isn't one).
static func clean(c) -> Dictionary:
	if not (c is Dictionary) or str(c.get("id", "")) == "":
		return {}
	return {"id": str(c.id).left(40), "e": clampi(int(U.num(c.get("e"))), 0, 1 << 40), "off": clampi(int(U.num(c.get("off"))), -(1 << 40), 1 << 40), "on": c.get("on", false) == true,
		"u": clampi(int(U.num(c.get("u"))), 0, 400 * DAY), "undo": clampi(int(U.num(c.get("undo"))), 0, 99), "tag": str(c.get("tag", "")).left(24), "at": int(U.num(c.get("at")))}

# ---------- in words ----------

static func secs(c: Dictionary) -> int:
	return maxi(0, int(c.get("off", START)) + int(c.get("e", 0)))

static func day(c: Dictionary) -> int:
	return secs(c) / DAY + 1

# "9:40 am"
static func time(c: Dictionary) -> String:
	var m := (secs(c) % DAY) / 60
	var h := m / 60
	return "%d:%02d %s" % [12 if h % 12 == 0 else h % 12, m % 60, "am" if h < 12 else "pm"]

static func words(c: Dictionary) -> String:
	return "Day %d · %s" % [day(c), time(c)]

static func part(c: Dictionary) -> String:
	var h := (secs(c) % DAY) / 3600
	return "night" if h < 5 or h >= 21 else ("dawn" if h < 7 else ("morning" if h < 12 else ("afternoon" if h < 17 else ("evening" if h < 19 else "dusk"))))

# Its picture in the icon font: the sun, dawn and dusk, the moon.
static func icon(c: Dictionary) -> String:
	return {"night": "night", "dawn": "dawn", "dusk": "dawn"}.get(part(c), "sun")

# Time passed, only the units reached (the user, 2026-12-16: "3d 4h 20m"): a month is 30 days, a year 365.
static func passed(s: int) -> String:
	if s < 60:
		return "%d sec" % maxi(0, s)
	var out := []
	for u in [["y", 365 * DAY], ["mo", 30 * DAY], ["w", 7 * DAY], ["d", DAY], ["h", 3600], ["m", 60]]:
		if s >= int(u[1]):
			out.append("%d%s" % [s / int(u[1]), u[0]])
			s = s % int(u[1])
	return " ".join(out)

# A step or a spell's length: "10 minutes", "1 hour", "8 hours", "1 day" ("1d 5h 40m" for an odd one).
static func long(s: int) -> String:
	for u in [["day", DAY], ["hour", 3600], ["minute", 60]]:
		if s >= int(u[1]) and s % int(u[1]) == 0:
			var n: int = s / int(u[1])
			if n > 90:
				break
			return "%d %s%s" % [n, u[0], "" if n == 1 else "s"]
	return passed(s)

# Time left, never less than it is: "2h 5m", "40m", "30 sec".
static func left_words(s: int) -> String:
	return passed(s if s < 60 else int(ceilf(s / 60.0)) * 60)

# ---------- what runs on a sheet ----------

# How long an item's or a spell's record lasts (core/item_play.gd), 0 when it isn't the clock's: no end,
# or rounds counted in its fight. Whole minutes: "hours" of 0.17 is a potion's 10 minutes.
static func item_secs(r: Dictionary) -> int:
	if int(U.num(r.get("secs"))) > 0:  # what a switch had left of its time in all (in_all)
		return int(U.num(r.secs))
	var h := float(r.get("hours", 0))
	if h > 0.0:
		return maxi(1, roundi(h * 60.0)) * 60
	return maxi(0, int(r.get("rounds", 0))) * 6 if str(r.get("fight", "")) == "" and not r.get("tired", false) else 0

# Everything on this character with a time of its own: [{k (its key), name, s (how long), what, …}].
# In a fight a minute or less is counted by the rounds where it's kept (core/item_play.gd), a Rage by
# its own clock (core/effects.gd): not here.
static func running(ch: Dictionary, fighting := false) -> Array:
	var Play = load("res://core/play.gd")
	var ItemPlay = load("res://core/item_play.gd")
	var st: Dictionary = ch.get("state", {}) if ch.get("state") is Dictionary else {}
	var out := []
	for r in ItemPlay.all_on(ch):
		var s := item_secs(r)
		if s > 0:
			out.append({"k": "item:" + str(r.get("key", "")), "name": str(r.get("name", "?")), "s": s, "what": "item", "key": str(r.get("key", ""))})
	var conc: String = Play.concentration(ch)
	if conc != "":
		var n: int = Play.spell_secs(ch, conc, int(U.num(st.get("concLevel", 0))))
		if n > 0:
			out.append({"k": "conc:%s:%s" % [conc, str(int(U.num(st.get("concAt", 0))))], "name": conc, "s": n, "what": "conc"})
	var bard = st.get("inspired")
	if bard is Dictionary and int(U.num(bard.get("die", 0))) > 0:
		out.append({"k": "bard:%d" % int(U.num(bard.get("at", 0))), "name": "%s's Bardic Inspiration" % str(bard.get("from", "?")), "s": Play.inspired_for(bard), "what": "bard"})
	if st.get("later") is Dictionary:
		for n in st.later:
			var s: int = Play.spell_secs(ch, str(n)) if str(n) != conc else 0
			if s > 0:
				out.append({"k": "later:%s:%d" % [n, int(U.num(st.later[n].get("at", 0))) if st.later[n] is Dictionary else 0], "name": str(n), "s": s, "what": "later", "key": str(n)})
	if not fighting:
		var y: String = Play._rules(ch)
		for fx in [["Rage", 600 if y == "2024" else 60], ["Innate Sorcery", 60], ["Large Form", 600], ["Draconic Flight", 600], ["Holy Nimbus", 600 if y == "2024" else 60], ["Superior Defense", 60], ["Empty Body", 60]] + ([["Dragon Wings", 3600]] if y == "2024" else [["Elemental Affinity", 3600]]):
			if fx[0] in U.ag(st, "effects"):
				out.append({"k": "fx:" + fx[0], "name": fx[0], "s": fx[1], "what": "fx", "key": fx[0]})
	var sh: Dictionary = Play.shape(ch)
	if not sh.is_empty() and Play.druid_level(ch) >= 2:
		# Both years: "for a number of hours equal to half your druid level (rounded down)".
		out.append({"k": "shape:%s" % str(sh.get("key", "")), "name": "Wild Shape: " + str(sh.get("name", "")), "s": Play.druid_level(ch) / 2 * 3600, "what": "shape"})
	if int(U.num(st.get("stableH", 0))) > 0 and Play.death_state(ch) == "stable":
		out.append({"k": "stable", "name": "Stable at 0 HP", "s": int(st.stableH) * 3600, "what": "stable"})
	return out

static func _clk(ch: Dictionary, c: Dictionary) -> Dictionary:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	var k = ch.state.get("clk")
	if k is Dictionary and str(k.get("id", "")) == str(c.id) and k.get("t") is Dictionary:
		return k
	# Another clock: what runs starts from now, unless this one was here before. The one that was is kept.
	var was: Array = ch.state.clkWas if ch.state.get("clkWas") is Array else []
	was = was.filter(func(x): return x is Dictionary and x.get("t") is Dictionary)
	var mine := {"id": str(c.id), "t": {}}
	for x in was:
		if str(x.get("id", "")) == str(c.id):
			mine = x
	was = was.filter(func(x): return str(x.get("id", "")) != str(c.id))
	if k is Dictionary and k.get("t") is Dictionary:
		k["back"] = ch.state.clkBack if ch.state.get("clkBack") is Array else []
		k["rback"] = ch.state.clkRegen if ch.state.get("clkRegen") is Array else []
		was.append(k)
	if was.is_empty():
		ch.state.erase("clkWas")
	else:
		ch.state["clkWas"] = was.slice(-CLOCKS_KEPT)
	ch.state["clkBack"] = mine.get("back", [])
	ch.state["clkRegen"] = mine.get("rback", [])
	mine.erase("back")
	mine.erase("rback")
	ch.state["clk"] = mine
	return mine

const CLOCKS_KEPT := 3

# What's new since the last look began at c.e; what's gone is forgotten. True when there's something new
# to keep on the device: what began or ended, or the clock moved on while something runs.
static func stamp(ch: Dictionary, c: Dictionary, fighting := false) -> bool:
	var run := running(ch, fighting)
	var reg: Array = load("res://core/play.gd").regen_items(ch)
	if run.is_empty() and reg.is_empty() and not (ch.get("state") is Dictionary and ch.state.has("clk")):
		return false
	var k := _clk(ch, c)
	var e := int(c.e)
	var t := {}
	for r in run:
		t[r.k] = mini(e, int(U.num(k.t.get(r.k, e))))  # (the DM took time back: it began now at the latest)
	var rg_was: Dictionary = k.get("regen", {}) if k.get("regen") is Dictionary else {}
	var rg := {}
	for r in reg:
		rg[r.key] = mini(e, int(U.num(rg_was.get(r.key, e))))
	var same: bool = k.get("on") == c.on and t.size() == k.t.size() and t.keys().all(func(x): return k.t.has(x)) \
		and rg.size() == rg_was.size() and rg.keys().all(func(x): return rg_was.has(x)) \
		and ((t.is_empty() and rg.is_empty()) or int(U.num(k.get("e", -1))) == e)
	for x in ch.state.get("clkWas", []):
		for y in x.t.keys():
			if not t.has(y):
				x.t.erase(y)  # over since: another Rage isn't that one
		if x.get("regen") is Dictionary:
			for y in x.regen.keys():
				if not rg.has(y):
					x.regen.erase(y)
	k["t"] = t
	k["regen"] = rg
	k["on"] = c.on
	k["e"] = e
	return not same

# The clock keeps this one's time (its key in running), not this world's.
static func holds(ch: Dictionary, key: String) -> bool:
	var k = ch.state.get("clk") if ch.get("state") is Dictionary else null
	return k is Dictionary and k.get("on", false) == true and k.get("t") is Dictionary and k.t.has(key)

# The DM uses the clock, as this sheet last saw it.
static func used(ch: Dictionary) -> bool:
	var k = ch.state.get("clk") if ch.get("state") is Dictionary else null
	return k is Dictionary and k.get("on", false) == true

# It was running when a clock was last seen, one the DM uses or not (a fight's rounds move it either way).
static func seen(ch: Dictionary, key: String) -> bool:
	var k = ch.state.get("clk") if ch.get("state") is Dictionary else null
	return k is Dictionary and k.get("t") is Dictionary and k.t.has(key)

# It begins anew at the next look.
static func forget(ch: Dictionary, key: String) -> void:
	if seen(ch, key):
		ch.state.clk.t.erase(key)

# Seconds left of one that lasts `s`, as the clock was last seen.
static func left_of(ch: Dictionary, key: String, s: int) -> int:
	var k: Dictionary = ch.state.clk
	return maxi(0, int(U.num(k.t[key])) + s - int(U.num(k.get("e", 0))))

# What's running while the DM uses the clock, with the seconds left (left); [] when it isn't used.
static func left(ch: Dictionary, fighting := false) -> Array:
	return _once(running(ch, fighting).filter(func(r): return holds(ch, r.k)).map(func(r):
		r["left"] = left_of(ch, r.k, int(r.s))
		return r))

# A spell you concentrate on that's on you too (Bless) is one thing: its concentration's row.
static func _once(rows: Array) -> Array:
	var conc := rows.filter(func(r): return r.what == "conc").map(func(r): return r.name)
	return rows.filter(func(r): return r.what != "item" or not (r.name in conc))

# The clock is at c.e now: what has run out ends. (c.slack: seconds more in a fight till it's this
# player's turn: it lasts to their own turn, not the round's first.) Returns the rows ended.
static func run_out(ch: Dictionary, c: Dictionary, fighting := false) -> Array:
	stamp(ch, c, fighting)
	if not (ch.get("state") is Dictionary) or not ch.state.has("clk"):
		return []
	var e := int(c.e) - int(c.get("slack", 0))
	var k: Dictionary = ch.state.clk
	var due := running(ch, fighting).filter(func(r): return e >= int(k.t[r.k]) + int(r.s))
	if due.is_empty():
		return []
	var at := {}
	for r in due:
		at[r.k] = int(k.t[r.k])
		k.t.erase(r.k)
	var undo: Dictionary = load("res://core/play.gd").time_up(ch, due)
	for r in due:  # wings folded by the clock: their wait began then, not now
		if str(r.k).begins_with("item:sw:"):
			k.t["item:wait:" + str(r.k).trim_prefix("item:sw:")] = int(at[r.k]) + int(r.s)
		elif str(r.what) == "stable":
			r["woke"] = int(at[r.k]) + int(r.s)
	if not (ch.state.get("clkBack") is Array):
		ch.state["clkBack"] = []
	due = _once(due)
	ch.state.clkBack.append({"e": e, "g": int(c.get("g", c.e)), "f": str(c.get("f", "")), "at": at, "undo": undo, "names": due.map(func(r): return r.name)})
	while ch.state.clkBack.size() > 6:
		ch.state.clkBack.pop_front()
	return due

# Whether this ran out later than it is now: by the fight's own time in the fight it ended in (a turn
# back too), else by the table's clock.
static func _later(x: Dictionary, c: Dictionary) -> bool:
	if str(x.get("f", "")) == str(c.get("f", "")):
		return int(U.num(x.get("e", 0))) > int(c.e) - int(c.get("slack", 0))
	return int(U.num(x.get("g", x.get("e", 0)))) > int(c.get("g", c.e))

# The DM took time back: what ran out after c.e is on again, with the time it had. Returns the names.
static func time_back(ch: Dictionary, c: Dictionary) -> Array:
	var st = ch.get("state")
	if not (st is Dictionary) or not (st.get("clk") is Dictionary) or str(st.clk.get("id", "")) != str(c.id):
		return []
	var out := []
	while st.get("clkBack") is Array and not st.clkBack.is_empty() and _later(st.clkBack[-1], c):
		out.append_array(_restore(ch, st.clkBack.pop_back(), {}))
	return out

# Regeneration items (Ring of Regeneration: 1d6 each 10 min; Ioun Stone of Regeneration: 15 each hour)
# as the clock advances to c.e. woke_at: the second a stable character came to with 1 HP during this step. fighting: as
# for stamp and run_out, or what counts its rounds goes on and off the clock at every look (a save of the file each time).
static func regen_tick(ch: Dictionary, c: Dictionary, woke_at := -1, fighting := false) -> Array:
	stamp(ch, c, fighting)
	if not (ch.get("state") is Dictionary) or not (ch.state.get("clk") is Dictionary):
		return []
	var k: Dictionary = ch.state.clk
	var rg: Dictionary = k.get("regen", {}) if k.get("regen") is Dictionary else {}
	if rg.is_empty():
		return []
	var Play = load("res://core/play.gd")
	var e := int(c.e) - int(c.get("slack", 0))  # in a fight, on their own turn, as run_out: regen_back (_later) goes by it too
	var before := {}
	var healed := []
	var total_got := 0
	for r in Play.regen_items(ch):
		var t0 := int(U.num(rg.get(r.key, e)))
		var step := int(r.secs)
		if e - t0 < step:
			continue
		before[r.key] = t0
		var ticks := 0
		if woke_at > t0:
			ticks = maxi(0, e - woke_at) / step
			rg[r.key] = mini(e, woke_at + ticks * step)
		else:
			ticks = (e - t0) / step
			rg[r.key] = t0 + ticks * step
		if ticks > 0:
			var h: Dictionary = Play.regen_step(ch, r, ticks)
			if not h.is_empty():
				healed.append(h)
				total_got += int(h.got)
	if total_got > 0:
		if not (ch.state.get("clkRegen") is Array):
			ch.state["clkRegen"] = []
		ch.state.clkRegen.append({"e": e, "g": int(c.get("g", c.e)), "f": str(c.get("f", "")), "regen": before, "healed": total_got})
		while ch.state.clkRegen.size() > 6:
			ch.state.clkRegen.pop_front()
	return healed

# The DM took time back: undo hit points regenerated after c.e and restore the items' anchors. Hit since: 1 is
# left (it knocks nobody out). A long rest since: nothing to give back (core/play.gd long_rest).
static func regen_back(ch: Dictionary, c: Dictionary) -> int:
	var st = ch.get("state")
	if not (st is Dictionary) or not (st.get("clk") is Dictionary) or str(st.clk.get("id", "")) != str(c.id):
		return 0
	var undone := 0
	var hp_max := -1
	while st.get("clkRegen") is Array and not st.clkRegen.is_empty() and _later(st.clkRegen[-1], c):
		var was: Dictionary = st.clkRegen.pop_back()
		var n := int(U.num(was.get("healed")))
		if n > 0:
			if hp_max < 0:
				hp_max = int(load("res://core/engine.gd").compute(ch).hitPoints.max)
			var d := int(U.num(st.get("damage")))
			st["damage"] = clampi(d + n, d, maxi(d, hp_max - 1))
			undone += int(st.damage) - d
		if st.clk.get("regen") is Dictionary and was.get("regen") is Dictionary:
			st.clk.regen.merge(was.regen, true)
	return undone

# "Keep it" on the message: the last ones to run out are on again, their time from now (round: their
# fight's, for what counts its rounds).
static func keep(ch: Dictionary, round := 0) -> Array:
	var st = ch.get("state")
	if not (st is Dictionary) or not (st.get("clkBack") is Array) or st.clkBack.is_empty() or not (st.get("clk") is Dictionary):
		return []
	return _restore(ch, st.clkBack.pop_back(), {"now": int(U.num(st.clk.get("e", 0))), "round": round})

static func _restore(ch: Dictionary, was: Dictionary, how: Dictionary) -> Array:
	if how.has("now"):
		for r in was.get("undo", {}).get("items", []):
			r["at"] = int(Time.get_unix_time_from_system())
			if str(r.get("fight", "")) != "":
				r["round"] = int(how.round)
	load("res://core/play.gd").time_up_back(ch, was.get("undo", {}))
	if ch.state.get("clk") is Dictionary:
		for x in was.get("at", {}):
			ch.state.clk.t[x] = int(how.get("now", was.at[x]))
	return was.get("names", [])

# ---------- a long rest ----------

# Both years come to 16 hours from the end of one to the start of the next: SRD 5.1, "can't benefit
# from more than one long rest in a 24-hour period" (a rest is 8 of them); SRD 5.2, "you must wait at
# least 16 hours before starting another one".
#
# state.longRest = {id, e: the second it ended, wait: the DM hasn't moved the clock for it yet}. The
# player taps Long rest before the DM's +8 hours, or after it (the DM offers it): both are the same.

static func _slept(ch: Dictionary, c: Dictionary) -> bool:
	var r = ch.state.get("longRest") if ch.get("state") is Dictionary else null
	var f := int(U.num(r.get("e", 0))) if r is Dictionary and str(r.get("id", "")) == str(c.id) else -(1 << 40)
	return int(c.u) >= REST and f <= int(c.e) - int(c.u)  # the DM's last step was the night, and no rest is in it yet

static func rested(ch: Dictionary, c: Dictionary) -> void:
	if c.get("on", false) != true:
		return  # no clock at this table (its DM's app is an older one), or one not used: it can't say when
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	ch.state["longRest"] = {"id": str(c.id), "e": int(c.e), "wait": not _slept(ch, c)}

# The same with no table at hand (the assistant's rest, core/agent_desk.gd): by the clock as this sheet last saw it.
static func rested_here(ch: Dictionary) -> void:
	var k = ch.state.get("clk") if ch.get("state") is Dictionary else null
	if k is Dictionary and k.get("on", false) == true:
		rested(ch, {"id": str(k.get("id", "")), "on": true, "e": int(U.num(k.get("e", 0))), "u": 0})

# The clock moved from `was` to c: a rest tapped just before the DM's 8 hours ended with them.
static func rest_moved(ch: Dictionary, was: Dictionary, c: Dictionary) -> void:
	var r = ch.state.get("longRest") if ch.get("state") is Dictionary else null
	if not (r is Dictionary) or str(r.get("id", "")) != str(c.id) or int(c.e) == int(was.get("e", 0)):
		return
	if int(c.e) < int(was.get("e", 0)):
		if int(U.num(r.get("e", 0))) > int(c.e):
			r["e"] = int(c.e)  # that night taken back
			r["wait"] = true
	elif r.get("wait", false) == true:
		if int(c.e) - int(was.e) >= REST and int(c.u) >= REST:
			r["e"] = int(was.e) + REST
		r["wait"] = false

# Hours since the last long rest ended when this one would begin, if that's too soon, else -1.
static func rest_soon(ch: Dictionary, c: Dictionary) -> int:
	var r = ch.state.get("longRest") if ch.get("state") is Dictionary else null
	if not (r is Dictionary) or c.get("on", false) != true or str(r.get("id", "")) != str(c.id):
		return -1
	var from := int(c.e) - (REST if _slept(ch, c) else 0)
	var gap := from - int(U.num(r.get("e", 0)))
	return -1 if gap >= REST_GAP else maxi(0, gap) / 3600
