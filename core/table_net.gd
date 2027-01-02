# Play together in the room (the user's pick, 2026-12-06, option C of
# mockups/shots/app/host-join-options.png): one device hosts a table on the Wi-Fi, the others
# find it in a list and ask to join, and the host taps "Let in". No internet, no accounts.
#
# Finding: a joining device asks "who's hosting?" by UDP broadcast on DISCOVER_PORT every second;
# a host answers it directly (unicast). Android needs the multicast lock for the broadcast to come
# in (export permission change_wifi_multicast_state; Godot takes the lock itself).
# Playing: TCP on GAME_PORT, one JSON message per line. The host is the authority: it sends the
# map it shows (record + picture, once) and every token change; a guest moves only its own token
# ("owner" its device id) and sends just that.
#   guest → host: hello {device, name, char, frame, pic (base64 JPEG, small)}; move {file, c, r}; bye
#   host → guest: wait; welcome {table}; no; players {list}; map {rec, data (base64)}; tokens {file, tokens};
#                 pics {device → base64 JPEG}; bye
#   both ways: ping every 3 s (a sleeping phone or a host gone quiet is noticed in ~12 s);
#   guest → host: me {frame, pic} when the player changes their frame or portrait.
#   both ways: away (going to the background: screen off, another app), here (back).
# Android stops the app's code in the background, so a device says "away" as it goes; the host
# keeps an away player's spot (their token stays, marked) and they come straight back on waking.
# A guest that loses the host keeps trying to get back in; the host lets a device it let in
# before straight back in (kept in CFG). What happened shows in `alert` (ui/table_banner.gd).
# Each player's portrait and frame go on their token (the user, 2026-12-06: "keep the player chosen
# frame"); the host passes the portraits of the players at the table on to everyone.
# Nothing here goes off the Wi-Fi.
extends Node

const Channel := preload("res://core/channel.gd")

# Tests move every port by CC_TABLE_PORTS (tests/all.sh: about 20000 down, below the ports Linux lends
# to outgoing connections), so they never find a real table on the laptop (2026-12-06: a test joined
# the user's live table).
static var _shift: int = int(OS.get_environment("CC_TABLE_PORTS")) if OS.get_environment("CC_TABLE_PORTS").is_valid_int() else 0
static var DISCOVER_PORT: int = 47231 + _shift
static var GAME_PORT: int = 47232 + _shift
static var ANSWER_PORT: int = 47233 + _shift  # a joining device hears the answers here
const APP := "charcompanion-table"
const TrailLog := preload("res://core/trail.gd")  # the debug log's trail: the table's status and history lines
# Apps of another version can't share a table. Raise it in any release that changes what happens at one (the user,
# 2027-01-01, asked whether the next version should turn old apps away: "yes, please yes. we chased down 3 different
# problems for a single player", who hadn't updated: no fog, and a walk through someone blocking a door).
const VERSION := 9  # 9: the apps from before 2027-01-02 stay out; 8: the fight (turn order, initiative, conditions); 7: hits, reactions, the combat history (2026-12-07); 2: ping, me, pics; 3: the DM, token ids (2026-12-06); 4: the DM's maps (2026-12-07); 5: the players' sheets to the DM; 6: targets (aim)
const LINE_MAX := 64 * 1024 * 1024  # a map picture in one line, base64
const SEND_PER_FRAME := 512 * 1024
const CFG := "user://table.cfg"
const Portraits := preload("res://core/portraits.gd")
const MP := preload("res://core/map_photo.gd")
const Buzz := preload("res://core/buzz.gd")
const Reminders := preload("res://core/reminders.gd")
const Lasting := preload("res://core/lasting.gd")
const Bodies := preload("res://core/bodies.gd")
const Walls := preload("res://core/walls.gd")
const StartArea := preload("res://core/start_area.gd")
const Look := preload("res://core/look.gd")
const Things := preload("res://core/things.gd")
const Veils := preload("res://core/veils.gd")
const Edition := preload("res://core/edition.gd")
const Monsters := preload("res://core/monsters.gd")
const Zones := preload("res://core/monster_zones.gd")
const U := preload("res://core/util.gd")
const Eff := preload("res://core/effects.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const TurnHarm := preload("res://core/turn_harm.gd")
const HitBack := preload("res://core/hit_back.gd")
const TurnDue := preload("res://core/turn_due.gd")
const Clock := preload("res://core/clock.gd")
const GearUse := preload("res://core/gear_use.gd")
const AB_WORD := {"str": "Strength", "dex": "Dexterity", "con": "Constitution", "int": "Intelligence", "wis": "Wisdom", "cha": "Charisma"}

signal changed  # the table's state changed: redraw the Play together sheet and the bar
signal sheets_changed  # the DM got a player's sheet, or a change to one
signal map_changed  # the shared map or its tokens changed: redraw the map, save the character
signal aims_shown  # someone showed (or hid) attack arrows for the whole table
signal pointed(file: String, sq: Vector2i, who: String)  # someone held a square: Point here (ui/map_view.gd)

# Arrows shown at the table (the user's pick, 2026-12-07: option C of
# mockups/shots/app/target-arrows-buttons-options.png): a token's id (a player's "My target",
# for 5 s), "all" (the DM's "All targets", until hidden), or "" for none. Same on every device.
const AIM_SHOW_MS := 5000
var aim_show := ""
var aim_show_until := 0  # ticks ms; 0 = until hidden
var aims_all := false  # the DM's All targets, also while a player's own arrow shows for its 5 seconds

var role := "":  # "" | "host" | "guest"
	set(v):
		if v != role:
			if as_dev == "":
				TrailLog.add("table: " + (v if v != "" else "off the table"))
		role = v
var status := "":  # one line for the sheet ("Asking Tamsin's table…", "Couldn't reach it")
	set(v):
		if v != status and v != "":
			if as_dev == "":
				TrailLog.add("table: " + v)
		status = v
var table_name := ""
var ch: Dictionary  # this device's character (its maps hold the shared one)
var save_cb := Callable()  # saves ch after a remote change

# Host
var _server: TCPServer
var _udp: PacketPeerUDP  # host: answers; guest: asks and hears answers
var peers := {}  # id → {tcp, buf, out, device, name, char, state: "waiting"|"in"}
var _next_peer := 1
var shared_file := ""  # the map shared (its file name)

# Guest
var found := {}  # "ip:port" → {name, device, players, ip, port, at}
var _tcp = null  # a StreamPeerTCP, or a test player's end of core/loop_pipe.gd
var _buf := PackedByteArray()
var _out: Array = []
var _ask_at := 0
var maps_dir := ""  # where a guest keeps the host's map ("" = MP.maps_dir(); tests use their own)

# Both: the portraits of the players at the table, device → base64 JPEG, and as textures.
var pics := {}
var _pic_tex := {}
const PIC_SIDE := 128
const PING_MS := 3000
const HOST_QUIET_MS := 12000  # a guest gives the host up after this long without a word
const GUEST_QUIET_MS := 15000  # the host gives a guest up
const RETRY_MS := 3000
const SEAT_MIN := 60  # minutes: an app restarted within this long of being at a table goes back to it
const REJOIN_MS := 60000  # …trying this long
const AWAY_SAID_MS := 30 * 60 * 1000  # a player who said "away" keeps their spot this long
const AWAY_QUIET_MS := 3 * 60 * 1000  # one who just went quiet (the user, 2026-12-06: less noise)
const KNOWN_DAYS := 30  # a device let in comes straight back in for a month (it was a week: a game missed, and Let in again; the user, 2026-12-23)

# Host: players away (asleep, another app, gone quiet), device → {char, name, until, said}.
var away := {}
var _host_away := false  # guest: the host said it went to the background
var _paused_at := 0

# A message for the screen (ui/table_banner.gd): {kind, text, n, until (ms, 0 = until closed)}.
var alert := {}
# The DM's End (ui/turn_ui.gd _end_now): puts the fight's targets back, from the banner's Undo
# (ui/table_banner.gd), till the next End.
var aims_undo := Callable()
var _alert_n := 0
var _ping_at := 0
var _heard := 0  # guest: when the host last said anything
var _retry := {}  # guest: {ip, port, at} while trying to get back to a lost table ({since}: after a restart)
var _seat_at := 0  # when the seat was last kept (_save_seat)
var _sent_me := {}
# The DM (the user, 2026-12-06: "the DM isn't always the host"; the host makes someone DM). The DM
# adds monsters and moves any token. Host: the DM's device ("" = the host); guest: from the host.
var dm := ""
var _dm := ""  # a guest: the table's DM (a device id), as the host said
var _me_check_at := 0

# ---------- the players' sheets, for the DM only ----------
# The user, 2026-12-07: the DM sees each player's sheet (AC, hit points, later Send damage). A
# player's device sends its whole sheet to the host once, then only the parts that changed; the
# host keeps them and passes them on to the DM, and to nobody else. The DM's profile has no sheet.
var sheets := {}  # device → the player's character, without its maps (on the host, and on the DM)
var _sheet_sent := {}  # this device's sheet as last sent: key → hash
var _sheet_check_at := 0
const SHEET_SKIP := ["maps", "maps_removed", "meta", "ddbBase", "dice", "handouts", "handouts_dm"]  # (dice: counted at each roll, core/dice_feats.gd)

static func sheet_of(c: Dictionary) -> Dictionary:
	var out := {}
	for k in c:
		if not (k in SHEET_SKIP):
			out[k] = c[k]
	# Which year's rules it plays by (core/edition.gd own): without it every phone's sheet read as 2014 at the DM's.
	out["meta"] = {"rules": Edition.own(c)}
	return out

# The sheet behind a token (its owner's device), or {}: for the DM's card.
func sheet_for(device: String) -> Dictionary:
	if device == "" or not is_dm():
		return {}
	if device == my_id():
		return {} if is_dm_profile(ch) else sheet_of(ch)
	return sheets.get(device, {})

func _take_sheet(device: String, m: Dictionary) -> void:
	if device == "":
		return
	if m.get("full") is Dictionary:
		sheets[device] = m.full
		_party_kept.call_deferred()
		return
	var sh: Dictionary = sheets.get(device, {})
	if m.get("set") is Dictionary:
		for k in m.set:
			sh[k] = m.set[k]
	if m.get("gone") is Array:
		for k in m.gone:
			sh.erase(str(k))
	sheets[device] = sh

# Who's here and their level, for the DM's next encounter set up away from the table (core/enc_budget.gd).
func _party_kept() -> void:
	var Budget = load("res://core/enc_budget.gd")
	var p: Dictionary = Budget.at_table(self, true)
	if not p.is_empty():
		Budget.keep(p, "last")

func _dm_peer() -> Dictionary:
	if role != "host" or dm == "":
		return {}
	for id in peers:
		if peers[id].state == "in" and str(peers[id].device) == dm:
			return peers[id]
	return {}

# Host: a sheet (or a change to one) goes on to the DM when the DM is a guest, not back to its owner.
func _sheet_to_dm(device: String, m: Dictionary) -> void:
	var p := _dm_peer()
	if p.is_empty() or str(p.device) == device:
		return
	var out := {"t": "sheet", "device": device}
	for k in ["full", "set", "gone"]:
		if m.has(k):
			out[k] = m[k]
	_send_to(p, out)

# Host: a new DM (a guest) gets every sheet, the host's own too.
func _all_sheets_to_dm() -> void:
	var p := _dm_peer()
	if p.is_empty():
		return
	for d in sheets:
		if d != str(p.device):
			_send_to(p, {"t": "sheet", "device": d, "full": sheets[d]})
	if not is_dm_profile(ch) and not ch.is_empty():
		_send_to(p, {"t": "sheet", "device": my_id(), "full": sheet_of(ch)})
		_sheet_sent = _sheet_hashes()

func _sheet_hashes() -> Dictionary:
	var out := {}
	var sh := sheet_of(ch)
	for k in sh:
		out[k] = JSON.stringify(sh[k]).hash()
	return out

# Every 2 seconds: this device's sheet changed (hit points, a spell slot)? The parts that did go.
func _check_sheet() -> void:
	var now := Time.get_ticks_msec()
	if now - _sheet_check_at < 2000 or ch.is_empty() or is_dm_profile(ch):
		return
	_sheet_check_at = now
	var guest_ok := role == "guest" and _tcp != null and status.begins_with("At ") and not is_dm()
	var host_ok := role == "host" and not _dm_peer().is_empty()
	if not guest_ok and not host_ok:
		return
	var hs := _sheet_hashes()
	if hs == _sheet_sent:
		return
	var m := {"t": "sheet"}
	if _sheet_sent.is_empty():
		m["full"] = sheet_of(ch)
	else:
		var sh := sheet_of(ch)
		var set_ := {}
		for k in hs:
			if _sheet_sent.get(k) != hs[k]:
				set_[k] = sh[k]
		var gone := []
		for k in _sheet_sent:
			if not hs.has(k):
				gone.append(k)
		m["set"] = set_
		m["gone"] = gone
	_sheet_sent = hs
	if guest_ok:
		_queue(_out, m)
	else:
		_sheet_to_dm(my_id(), m)

# ---------- the fight: damage the DM sends, reactions, the combat history ----------
# The user, 2026-12-07: the DM's damage goes straight onto the player's sheet (not disputed); the
# player sees a card for 4 seconds (8 with a reaction to tap); only the DM can undo. Everyone sees
# the combat history; the host keeps it and passes each line on.
# Messages to one device go through the host: a guest sends "relay" {to, m}; the host hands it on
# as "relayed" {from, m} (or takes it itself). Only the DM's "hit" and "hit_fix" are taken.
signal react_came(r: Dictionary)  # the DM: a player used a reaction (ui/hit_card.gd shows it)
signal combat_changed  # the combat history changed
const LOG_MAX := 300
var combat_log: Array = []  # {id, k: "hit" | "react" | "down", ...}, oldest first
var _hits := {}  # this device's hits taken, by id, oldest first: core/play.gd hit_lands' records (for the DM's Undo)

# The DM: damage on a player's character (their device). h: {from, from_id, art, to, attack,
# roll, ac, crit, dmg, type, dice}. Returns its id.
func send_hit(device: String, h: Dictionary) -> String:
	if not is_dm() or device == "":
		return ""
	# A given id: the DM's card's miss line, overruled to this hit (ui/dm_card.gd miss_line).
	var given := str(h.get("id", ""))
	h["id"] = given if given != "" and not log_entry(given).is_empty() else new_id()
	h["to_dev"] = device
	var e := {"id": h.id, "k": "hit", "from": str(h.get("from", "")), "from_id": str(h.get("from_id", "")), "art": str(h.get("art", "")), "to": str(h.get("to", "")), "to_dev": device,
		"attack": str(h.get("attack", "")), "dmg": int(h.get("dmg", 0)), "type": str(h.get("type", "")), "roll": int(h.get("roll", 0)), "ac": int(h.get("ac", 0)), "at": Time.get_unix_time_from_system()}
	if h.get("crit", false) == true:
		e["crit"] = true  # (a Lore bard's phone asks: _cut_in)
	if h.has("nat20"):
		e["nat20"] = h.nat20 == true
	if int(h.get("cover", 0)) > 0:
		e["cover"] = int(h.cover)  # core/cover.gd: in the AC, or on a DEX save
	if given != "" and h.id == given:
		e.merge({"miss": false, "undone": false})  # no "taken" yet: sent, its answer to come
	var rl: Array = load("res://ui/combat_log.gd").clean_rolls(h.get("rolls", []))
	if rl.size():
		e["rolls"] = rl
	h.erase("rolls")  # the player's device needs none of it
	if h.get("ask", false) == true:
		e.merge({"ask": true, "save_ab": str(h.get("save_ab", "")), "dc": int(h.get("dc", 0)), "save_only": h.get("save_only", false) == true,
			"from_card": h.get("from_card", false) == true, "half": h.get("half", true) == true, "hide_dc": h.get("hide_dc", false) == true,
			"cond_fail": str(h.get("cond_fail", "")), "cond_secs": int(h.get("cond_secs", 0))})  # "Roll my save" rebuilds the save from this line (roll_missed)
		if h.get("parts") is Array:
			e["parts"] = h.parts
		if int(h.get("tire", 0)) > 0:
			e["tire"] = 1
		for k in ["with", "rider", "ed", "adv", "again_of", "for"]:  # the save that goes with a monster's hit (core/monster_saves.gd); a spell's year, one made again (call_save)
			if h.has(k):
				e[k] = h[k]
	log_put(e)
	_route(device, {"t": "hit", "h": h})
	return str(h.id)

# The DM calls for a save (ui/save_call.gd, ui/dm_card.gd "Ask them to roll"): each player's phone
# asks them to roll it (ui/save_ask.gd), and the damage, if any, follows the roll (take_hit).
# c: {what, from?, art?, ab: "dex", dc, dmg, type, half}. Returns the hits' ids.
func call_save(devs: Array, c: Dictionary) -> Array:
	var ids := []
	var names := {}
	for pl in players():
		names[str(pl.get("id", ""))] = str(pl.get("name", ""))
	for dev in devs:
		var h := {"from": str(c.get("from", c.get("what", "The DM"))), "from_id": str(c.get("from_id", "")), "art": str(c.get("art", "")),
			"to": str(names.get(str(dev), "")), "attack": str(c.get("what", "")) if c.has("from") else "",
			"dmg": maxi(0, int(c.get("dmg", 0))), "type": str(c.get("type", "")), "save_ab": str(c.get("ab", "dex")).substr(0, 3).to_lower(),
			"dc": int(c.get("dc", 10)), "half": c.get("half", true) == true, "ask": true, "save_only": int(c.get("dmg", 0)) <= 0,
			"hide_dc": c.get("hide_dc", false) == true, "cond_fail": str(c.get("cond", "")), "fail": str(c.get("fail", "")), "from_card": c.get("from_card", false) == true}
		if c.get("parts") is Array and (c.parts as Array).size():
			h["parts"] = (c.parts as Array).duplicate(true)  # a breath's second type (take_hit)
		if int(c.get("cond_secs", 0)) > 0:
			h["cond_secs"] = int(c.cond_secs)  # how long it lasts; an older app leaves it on till it's taken off
		if int(c.get("tire", 0)) > 0:
			h["tire"] = 1  # a level of Exhaustion on a fail; an older app leaves it out
		if str(c.get("with", "")) != "":
			h["with"] = str(c.with)  # the hit it goes with: one card for both (_hit_in); an older app asks for it on its own
		if c.get("rider") is Dictionary:
			h["rider"] = (c.rider as Dictionary).duplicate(true)  # what a failure does, and for how long (core/monster_saves.gd wire)
		# A spell's year, and that it's magic; why this save has advantage; made again against what holds them already
		# (again_of: the save that began it), for which damage or whose turn's end (for: core/turn_due.gd _players).
		# ft, unseen: where a creature's came from, for a reaction to it (core/reactions.gd).
		for k in ["ed", "magic", "adv", "again_of", "for", "ft", "unseen"]:
			if c.has(k):
				h[k] = c[k]
		if h.save_ab == "dex" and int(c.get("cover", 0)) > 0:
			h["cover"] = int(c.cover)  # half or three-quarters cover: on DEX saves only (core/cover.gd)
		ids.append(send_hit(str(dev), h))
	return ids

# ---------- the DM asks for a check (core/check_call.gd; the user's pick, 2026-12-25) ----------

# Each player in devs is asked for it on their own phone (ui/check_ask.gd). c: {ab: "dex", skill: "stealth" or "", why,
# dc, hide_dc, together, edge (core/check_call.gd)}. Returns the call's id, for the DM's card (ui/check_card.gd). Never sent as a "hit": an
# older app would roll a save for it. (That one shows the line in the history, and the DM can type their number.)
func call_check(devs: Array, c: Dictionary) -> String:
	var CC = load("res://core/check_call.gd")
	var group := new_id()
	var names := {}
	for pl in players():
		names[str(pl.get("id", ""))] = str(pl.get("name", ""))
	for dev in devs:
		var e := {"id": new_id(), "k": "check", "ask": true, "group": group, "to_dev": str(dev), "who": str(names.get(str(dev), "?")), "what": CC.title(c),
			"ab": str(c.get("ab", "dex")).substr(0, 3).to_lower(), "skill": str(c.get("skill", "")), "why": str(c.get("why", "")).left(120), "said": "asked to roll",
			"dc": clampi(int(c.get("dc", 10)), 1, 40), "hide_dc": c.get("hide_dc", false) == true, "together": c.get("together", false) == true and devs.size() > 1,
			"at": Time.get_unix_time_from_system()}
		if str(c.get("edge", "")) != "":
			e["edge"] = str(c.edge)
		if str(c.get("tool", "")) != "":
			e["tool"] = str(c.tool)
		log_put(e)
		_route(str(dev), {"t": "check_ask", "q": e.duplicate(true)})
	return group

# 2024's Influence: the player picked the skill, and the DM says how the creature feels about them (ui/check_card.gd
# influence), which sends the check. A line in the history, so an older DM's app shows it too: there, and with a DM who
# isn't looking, "Roll it now" on the line is the player's way on.
func influence(ab: String, skill: String) -> void:
	var id := new_id()
	if my_turn().size():
		my_turn()["grapple_ids"] = my_turn().get("grapple_ids", []) + [id]  # "Not used after all" takes this line back too (ui/turn_ui.gd _grapple_undo)
	log_put({"id": id, "k": "check", "influence": true, "who": str(ch.get("identity", {}).get("name", "")), "what": "Influence (%s)" % load("res://core/checks.gd").skill_name(skill),
		"ab": ab, "skill": skill, "dev": my_id(), "said": "the DM says how it feels", "at": Time.get_unix_time_from_system()})

# One the DM hasn't answered.
func influence_waits(e: Dictionary) -> bool:
	return e.get("influence", false) == true and e.get("answered", false) != true and e.get("undone", false) != true

# The DM's answer. edge: "adv" (Friendly), "dis" (Hostile) or "". dc: hidden, since past 15 it's the creature's
# Intelligence. Returns the check's id. influence_none: no check, the creature is willing or never will be.
func influence_call(id: String, edge: String, dc: int) -> String:
	var e := log_entry(id)
	if not is_dm() or not influence_waits(e):
		return ""
	log_put({"id": id, "answered": true, "said": "asked to roll"})
	return call_check([str(e.dev)], {"ab": str(e.ab), "skill": str(e.skill), "why": "Influence", "dc": dc, "hide_dc": true, "edge": edge})

func influence_none(id: String) -> void:
	if is_dm() and influence_waits(log_entry(id)):
		log_put({"id": id, "answered": true, "said": "no roll needed"})

var _check_pads := {}  # a check's id → its card on this device, open now

# This device's player is asked: their card, then what it came to goes in the history for everyone.
func _check_in(q: Dictionary) -> void:
	var id := str(q.get("id", ""))
	var have := log_entry(id)
	if id == "" or ch.is_empty() or is_dm_profile(ch) or not is_inside_tree() or _check_pads.has(id) or have.has("total") or have.get("undone", false) == true:
		return
	var CC = load("res://core/check_call.gd")
	var help: Dictionary = load("res://core/help_out.gd").got(self, ch, load("res://core/checks.gd").skill_name(str(q.get("skill", ""))), str(q.get("ab", "")), str(q.get("tool", "")))
	var w: Dictionary = CC.rolls_with(ch, q, str(help.get("name", "")))
	var r := {}
	if as_dev != "":
		r = CC.app_roll(ch, w)  # a test player's: the app rolls it
	else:
		_buzz("save")
		if str(q.get("skill", "")) == "perception":  # in the dark or dim light, by sight is another roll
			w["gloom"] = load("res://core/hide.gd").gloom(get_tree(), ch)
			if w.gloom == "dim":
				w["by_sight"] = str(CC.rolls_with(ch, q, str(help.get("name", "")), "dim light").mode)
		var p = load("res://ui/check_ask.gd").new()
		p.setup_check(_my_theme(), ch, q, w)
		_check_pads[id] = p
		get_tree().root.add_child(p)
		r = await p.done
		_check_pads.erase(id)
	if r.get("skip", false) == true and r.get("typed", false) != true:
		return  # the DM went on without it
	# The one-roll advantage, "not this time" and a Help are used up, whoever typed the number.
	load("res://core/play.gd").d20_used(ch)
	if help.get("out", false) == true:
		help_out_done(help.bys)
	else:
		for by in help.get("bys", []):
			fight_op({"op": "help_used", "id": str(help.id), "kind": "check", "by": str(by)})
	have = log_entry(id)  # the DM may have typed it, or gone on, while something that could still help was asked
	if r.has("n") and not have.has("total") and have.get("undone", false) != true:
		_check_put(q, CC.result(ch, q, w, r), my_id())
		if str(q.get("why", "")) == "Influence" and my_turn().size():
			my_turn()["rolls"] = int(my_turn().get("rolls", 0)) + 1  # rolled: no "Not used after all"
	have = log_entry(id)
	if as_dev == "" and have.has("total"):
		_check_note(have)
		load("res://core/sfx.gd").natural(get_tree(), int(r.get("nat", r.get("n", 0))))
	_saved()
	_tell_sheets(0)

# This device's player hears what their check came to. first: words before it.
func _check_note(e: Dictionary, first := "") -> void:
	var hid: bool = e.get("hide_dc", false) == true
	var made: bool = e.get("made", false) == true
	load("res://ui/hit_card.gd").note(get_tree(), ch, "%s%s: %s%s" % [first, load("res://core/check_call.gd").title(e), str(e.get("sum", "")), " (%s)" % str(e.note) if str(e.get("note", "")) != "" else ""],
		str(int(e.total)) + ("" if hid else (" · made it" if made else " · missed")), hid or not made)

# A check's roll in its line of the history. dev: whose roll it is.
func _check_put(q: Dictionary, got: Dictionary, dev: String) -> void:
	var CL = load("res://ui/combat_log.gd")
	var e := q.duplicate(true)  # the whole line: the history may have been cleared since it was asked
	e.merge({"dev": dev, "said": str(q.get("why", ""))}.merged(got), true)
	e["rolls"] = ([CL.roll("", str(got.note))] if str(got.note) != "" else []) + [CL.roll(str(q.get("what", "")), "d20 %s = %d" % [str(got.sum), int(got.total)], "DC %d" % int(q.get("dc", 0)), q.get("hide_dc", false) != true)]
	log_put(e)

# The DM typed the number a player said for their check: worked out here from the DM's copy of their sheet, so it
# counts at once whatever their phone does (asleep, an older app). Their card closes.
func check_typed(id: String, n: int) -> void:
	var q := log_entry(id)
	var sh := sheet_for(str(q.get("to_dev", "")))
	if not is_dm() or sh.is_empty() or q.has("total") or q.get("undone", false) == true:
		return
	var CC = load("res://core/check_call.gd")
	_check_put(q, CC.result(sh, q, CC.rolls_with(sh, q), {"n": clampi(n, 1, 20)}).merged({"typed": true}), str(q.to_dev))
	_route(str(q.to_dev), {"t": "check_off", "id": id, "typed": true})

# The DM goes on without the ones who haven't rolled: they don't count in the group, and their cards close.
func check_leave(group: String) -> void:
	if not is_dm():
		return
	var CC = load("res://core/check_call.gd")
	for e in CC.lines(combat_log, group).filter(CC.waits):
		log_put({"id": str(e.id), "k": "check", "undone": true, "why_off": "left out"})
		_route(str(e.to_dev), {"t": "check_off", "id": str(e.id)})

func _check_off(id: String, typed: bool) -> void:
	var p = _check_pads.get(id)
	if p != null and is_instance_valid(p):
		p._finish({"skip": true, "typed": typed})

# A group's last roll came in (the DM's device): its end is a line of its own, the DM's alone when the DC is hidden.
func _check_end(group: String) -> void:
	var CC = load("res://core/check_call.gd")
	var list: Array = CC.lines(combat_log, group)
	var y: Dictionary = CC.tally(list)
	if not y.over or int(y.of) == 0 or list[0].get("together", false) != true:
		return
	var said: String = CC.group_said(y)
	if str(log_entry(group).get("said", "")) != said:
		log_put({"id": group, "k": "check", "group_end": true, "who": "Together", "what": str(list[0].what), "said": said, "made": y.ok, "dm_only": list[0].get("hide_dc", false) == true,
			"at": Time.get_unix_time_from_system()})

# A check asked of this device that it never rolled (its card went with the app): "Roll my check" in the history.
func check_missed(e: Dictionary) -> bool:
	return str(e.get("k", "")) == "check" and e.get("ask", false) == true and str(e.get("to_dev", "")) == my_id() and my_id() != "" \
		and not e.has("total") and e.get("undone", false) != true and not _check_pads.has(str(e.get("id", "")))

func roll_check(id: String) -> void:
	var e := log_entry(id)
	if check_missed(e):
		_check_in(e.duplicate(true))

# A player's area spell caught another player (or the caster): a hit with a saving throw, which
# their device rolls (take_hit: save_ab, dc, half). In the history like the DM's hits, so the DM
# can Undo it.
func send_area_hit(device: String, h: Dictionary) -> void:
	if device == "":
		return
	h["id"] = new_id()
	h["to_dev"] = device
	h["area"] = true
	var e := {"save_only": true, "save_ab": str(h.get("save_ab", "")), "dc": int(h.get("dc", 0))} if h.get("save_only", false) == true else {}
	if h.get("at_turn", false) == true and in_fight():
		e["at_turn"] = true  # ui/combat_log.gd: "saves as their turn starts"
	log_put(e.merged({"id": h.id, "k": "hit", "from": str(h.get("from", "")), "to": str(h.get("to", "")), "to_dev": device, "area": true,
		"attack": str(h.get("attack", "")), "dmg": int(h.get("dmg", 0)), "type": str(h.get("type", "")), "at": Time.get_unix_time_from_system()}))
	_route(device, {"t": "hit", "h": h})

# An area spell's damage (ui/sheet.gd _send_area): the monsters' to the DM (one card), the
# players' to their devices, sent now. Each device waits `secs` for the effect to play out only
# when its map is showing it (fx_wait; last night's downside: the DM waited 3.6 s with no map).
func area_after(secs: float, attacks: Array, hits: Array) -> void:
	for r in attacks:
		r["fx_wait"] = secs
		send_attack(r)
	for x in hits:
		x.h["fx_wait"] = secs
		send_area_hit(str(x.dev), x.h)

# Whether a map is on this device's screen (where an area spell's effect plays).
func map_showing() -> bool:
	if not is_inside_tree():
		return false
	for m in get_tree().get_nodes_in_group("cc_maps"):
		if m.is_inside_tree() and m.is_visible_in_tree() and m.size.x > 0:
			return true
	return false

# An area spell's effect playing on this screen first (area_after).
func _fx_wait(x: Dictionary) -> void:
	var secs := float(x.get("fx_wait", 0.0))
	if secs > 0.0 and map_showing():
		await get_tree().create_timer(secs).timeout

# The DM: give back some of a hit's damage (back < 0: all of it, an Undo). why: "Shield", "Undo"…
# how: what gave some of it back (core/reactions.gd use: {cut: n}, {half: true}…), for their device to work the hit out
# again; back alone for an older app.
func fix_hit(id: String, back: int, why := "", how := {}) -> void:
	var e := log_entry(id)
	if not is_dm() or e.is_empty():
		return
	_route(str(e.get("to_dev", "")), {"t": "hit_fix", "id": id, "back": back, "why": why, "how": how})
	if back < 0:
		_hit_puts_off(id, e.get("ask", false) != true)

func _hit_puts_off(id: String, conds := true) -> void:
	if conds:
		_hit_conds_off(id)
	for x in fight.get("list", []) if in_fight() else []:  # …and what it went on doing (core/turn_harm.gd)
		if TurnHarm.from_hit(x, id):
			harm_off(str(x.id), "", id)

# What a hit put on with no save (2024's wolf: Prone) goes with its Undo, wherever that came from: its card, the
# history, or a Shield that made it miss. A save's own are the player's device's to take off (_fix_hp).
func _hit_conds_off(id: String) -> void:
	for x in fight.get("list", []) if in_fight() else []:
		for c in (x.get("conds", []) as Array).duplicate():
			if Fight.holds_of(x, str(c.n)).any(func(q): return str(q.get("uid", "")) == id):
				fight_op({"op": "cond", "id": str(x.id), "n": str(c.n), "on": false, "undo": true, "uid": id})

# A player heals another player (Healing Light, a potion given; ui/turn_ui.gd _bonus_go), or
# gives them something to remember (Bardic Inspiration: n 0, text, and the die and the bard's year,
# which their sheet holds: _heal_in): their device applies it and shows a card, and everyone sees it
# in the history. g: {from, to, what, n, text, die?, rules?}. A heal of your
# own (Second Wind, a potion drunk) is only a line in the history: heal_said.
func send_heal(device: String, g: Dictionary) -> String:
	g["id"] = new_id()
	g["from_dev"] = my_id()
	var le := {"id": g.id, "k": "heal", "who": str(g.get("from", "")), "to": str(g.get("to", "")), "what": str(g.get("what", "")),
		"n": int(g.get("n", 0)), "text": str(g.get("text", "")), "to_dev": device, "from_dev": my_id(), "at": Time.get_unix_time_from_system()}
	if int(g.get("temp", 0)) > 0:
		le["temp"] = int(g.temp)
	if g.get("cure") is Array:
		le["cure"] = g.cure  # Lay on Hands ends Poisoned (core/lay_hands.gd)
	_heal_rolls(le, g)
	log_put(le)
	if device == my_id():
		_heal_in(g)
	else:
		_route(device, {"t": "heal", "g": g})
	return str(g.id)

# This player's Inspiration for another (ui/sheet.gd _give_insp): 2014 gives up its own, 2024 passes on one more
# than it can have. By the way of a gift, so an older app shows the words and its player switches it on.
# False: this phone is on its way back to the table, where what waits to go out is dropped (_connect): nothing given.
func give_inspiration(device: String, to: String, y24: bool) -> bool:
	if role == "guest" and (_tcp == null or not status.begins_with("At ")):
		return false
	if not y24:
		load("res://core/play.gd").set_inspiration(ch, false)
	send_heal(device, {"from": char_name(ch), "to": to, "what": "Heroic Inspiration" if y24 else "Inspiration", "insp": true, "keeps": y24, "text": "it's on your Status"})
	return true

# It came, or (back) the other has theirs already and the giver has it again.
func _insp_in(g: Dictionary) -> void:
	var Play = load("res://core/play.gd")
	var card = load("res://ui/hit_card.gd")
	var what := str(g.get("what", "Inspiration")).left(40)
	var who := str(g.get("from", "Someone")).left(40)
	if g.get("back", false) == true:
		if g.get("keeps", false) != true:
			Play.set_inspiration(ch, true)
		card.note(get_tree(), ch, "%s has %s already: %s" % [str(g.get("to", "They")).left(40), what, "the new one can go to somebody else." if g.get("keeps", false) == true else "yours is back."], "", true)
	elif Play.inspiration(ch):
		log_put({"id": str(g.get("id", "")), "k": "heal", "text": "they have it already"})
		_route(str(g.get("from_dev", "")), {"t": "heal", "g": g.merged({"back": true, "to": char_name(ch)}, true)})
		return
	else:
		Play.set_inspiration(ch, true)
		card.note(get_tree(), ch, "%s gives you %s. It's on your Status." % [who, what])
	_saved()
	_tell_sheets(0)

# Damage a player put on their own sheet with the HP pad (ui/hp_pad.gd: a fall, a trap, a hit the
# DM said out loud): a line in the history as the DM's hits have, so the table sees it and the DM's
# Undo can give it back (_fix). h: {dmg, type, taken, note, hp_lost, temp_lost, fails, hp, hp_max,
# down, dead}. Its id, or "" away from a table. h.id: the same line again, with new totals (the
# sheet's − taps a few seconds apart make one line, ui/sheet.gd _step_said).
func hurt_said(h: Dictionary) -> String:
	if role == "":
		return ""
	var id := str(h.get("id", ""))
	if id == "":
		id = new_id()
	# (A record as take_hit's, from what the sheet did already.)
	var P = load("res://core/play.gd")
	var now: Dictionary = P.hit_state(ch)
	var was: Dictionary = now.merged({"hp": int(now.hp) + int(h.get("hp_lost", 0)), "temp": int(now.temp) + int(h.get("temp_lost", 0)), "fail": maxi(0, int(now.fail) - int(h.get("fails", 0)))}, true)
	var n := int(h.get("taken", 0))
	var fell: bool = int(was.hp) > 0 and int(now.hp) <= 0
	var st: Dictionary = P._state(ch)
	_hits.erase(id)
	_hits[id] = {"id": id, "dmg": n, "taken": n, "raw": [{"n": n, "type": ""}], "was": was, "now": now, "tried": true, "up": int(now.hp) if n >= int(was.hp) + int(was.temp) else 0,
		"rests": int(U.num(st.get("rests"))), "f": str(my_fight().get("id", "")), "shape": U.dg(st, "downShape").duplicate() if fell else {},
		"drop": {"on": ["Rage"] if st.get("downRage", false) == true else [], "at": {}, "fx": U.ag(st, "downFx").duplicate(true)} if fell else {}, "conc": n}
	var e := {"id": id, "k": "hit", "own": true, "from": char_name(ch), "to": char_name(ch), "to_dev": my_id(),
		"dmg": int(h.get("dmg", 0)), "type": str(h.get("type", "")), "taken": int(h.get("taken", 0)), "note": str(h.get("note", "")),
		"hp": int(h.get("hp", 0)), "hp_max": int(h.get("hp_max", 0)), "at": Time.get_unix_time_from_system()}
	if h.get("dead", false):
		e["dead"] = true
	elif h.get("down", false):
		e["down"] = true
	if int(h.get("fails", 0)) > 0:
		e["fails"] = int(h.fails)
	if n > 0 and _hurt_under(id).size():
		e["hurts"] = _hurt_under(id)
	log_put(e)
	return id

# Your own heal (Second Wind, a potion drunk, a spell on yourself): a line in the history, with
# what it gave (got), so "Not used after all" and the DM's Undo can take it back. Its id.
# saves: your death saves before it, when it got you up from 0 HP (an Undo gives them back).
# beast: it healed a 2014 Wild Shape beast's hit points (temporary HP here), so an Undo takes them
# from those (_heal_fix_in).
func heal_said(what: String, n: int, hp: int, hp_max: int, got := -1, saves := [], beast := false, rolls := []) -> String:
	var id := new_id()
	var e := {"id": id, "k": "heal", "who": char_name(ch), "to": char_name(ch), "what": what, "n": n, "got": got if got >= 0 else n,
		"hp": hp, "hp_max": hp_max, "to_dev": my_id(), "from_dev": my_id(), "at": Time.get_unix_time_from_system()}
	_heal_rolls(e, {"rolls": rolls})
	if beast:
		e["beast"] = true
	if saves.size() == 2:
		e["saves"] = saves
	log_put(e)
	return id

# A heal for a player who's away from the table (not connected): nothing can reach their device,
# so the caster says it out loud and the history keeps it (the user, 2026-12-08: the verbal
# "X gets back +N HP" is logged). Its id.
func heal_told(device: String, g: Dictionary) -> String:
	var id := new_id()
	var e := {"id": id, "k": "heal", "who": str(g.get("from", "")), "to": str(g.get("to", "")), "what": str(g.get("what", "")),
		"n": int(g.get("n", 0)), "text": str(g.get("text", "")), "to_dev": device, "from_dev": my_id(), "told": true, "at": Time.get_unix_time_from_system()}
	if g.get("cure") is Array:
		e["cure"] = g.cure
	_heal_rolls(e, g)
	log_put(e)
	return id

# A heal's dice (core/heal_to.gd give: g.rolls) in its History line (the roll log, ui/combat_log.gd).
static func _heal_rolls(e: Dictionary, g: Dictionary) -> void:
	var rl: Array = load("res://ui/combat_log.gd").clean_rolls(g.get("rolls", []))
	if rl.size():
		e["rolls"] = rl

# A heal for a creature on the table's map (an NPC, a familiar, a monster): the DM's device keeps
# the tokens' hit points, so it goes there (_heal_tok_in). g: {from, to (its name), what, n}. Its id.
# The DM's device away (or no DM yet): nothing can take it, so the history says "not delivered"
# (dm_away) and the caster tells the DM; back at the table, the DM's "Heal it" gives it (late_heal).
func send_heal_token(tok_id: String, g: Dictionary) -> String:
	g["id"] = new_id()
	g["tok"] = tok_id
	var e := {"id": g.id, "k": "heal", "who": str(g.get("from", "")), "to": str(g.get("to", "")), "what": str(g.get("what", "")),
		"n": int(g.get("n", 0)), "tok": tok_id, "from_dev": my_id(), "at": Time.get_unix_time_from_system()}
	if g.get("cure") is Array:
		e["cure"] = g.cure
	_heal_rolls(e, g)
	if not dm_here():
		e["told"] = true
		e["dm_away"] = true
		log_put(e)
		return str(g.id)
	log_put(e)
	if dm_device() == my_id():
		_heal_tok_in(g)
	elif dm_device() != "":
		_route(dm_device(), {"t": "heal_tok", "g": g})
	return str(g.id)

func _heal_tok_in(g: Dictionary) -> void:
	# What it ends (Lay on Hands): the creature's conditions in the fight, the DM's to take off.
	var cured := []
	for c in load("res://core/lay_hands.gd").clean(g.get("cure")):
		if in_fight() and (Fight.entry(fight, str(g.get("tok", ""))).get("conds", []) as Array).any(func(x): return str(x.get("n", "")) == c):
			fight_op({"op": "cond", "id": str(g.tok), "n": c, "on": false})
			cured.append(c)
	if cured.size():
		log_put({"id": str(g.get("id", "")), "k": "heal", "cured": cured})
	var n := maxi(0, int(g.get("n", 0)))
	# Beacon of Hope on it (send_buff_token): the most the dice could give, as a player's (_heal_in).
	if n > 0 and int(g.get("most", 0)) > n and in_fight() and not Fight._cond_of(Fight.entry(fight, str(g.get("tok", ""))), "Beacon of Hope").is_empty():
		n = clampi(int(g.most), n, 999)
		log_put({"id": str(g.get("id", "")), "k": "heal", "n": n, "text": "Beacon of Hope: the most it can give"})
	# A swarm can't: the healer reads why in the history.
	var tk := table_token(str(g.get("tok", "")))
	var no: String = load("res://core/monsters.gd").no_heal(load("res://core/monsters.gd").of(tk)) if n > 0 and not tk.is_empty() else ""
	if no != "":
		log_put({"id": str(g.get("id", "")), "k": "heal", "got": 0, "no": no})
		return
	var cold: Array = Fight.mast_by(Fight.entry(fight, str(g.get("tok", ""))), "NoHeal") if n > 0 and in_fight() else []
	if cold.size():
		n = 0
		log_put({"id": str(g.get("id", "")), "k": "heal", "n": 0, "text": "%s's Chill Touch: it can't regain hit points" % " and ".join(cold)})
	var r := hurt_token(str(g.get("tok", "")), -n, "%s's %s" % [str(g.get("from", "")), str(g.get("what", ""))], "", str(g.get("id", "")))
	if r.is_empty():
		return
	log_put({"id": str(g.get("id", "")), "k": "heal", "got": int(r.hp) - int(r.was), "hp": int(r.hp), "hp_max": int(r.hp_max), "up": int(r.was) <= 0 and int(r.hp) > 0})

# The DM, back at the table: a creature's heal that reached nobody (dm_away) goes on its token now.
func late_heal(id: String) -> void:
	var e := log_entry(id)
	if not is_dm() or e.is_empty() or e.get("undone", false) or not e.get("dm_away", false) or str(e.get("tok", "")) == "":
		return
	log_put({"id": id, "dm_away": false, "told": false, "late": true})
	_heal_tok_in({"id": id, "tok": str(e.tok), "n": int(e.get("n", 0)), "from": str(e.get("who", "")), "what": str(e.get("what", "")), "cure": e.get("cure", [])})

# Whether the DM's device can take a message now: this one, or one at the table that isn't away.
func dm_here() -> bool:
	if is_dm():
		return true
	var d := dm_device()
	for pl in players():
		if d != "" and str(pl.get("id", "")) == d:
			return not pl.get("away", false)
	return false

# The DM takes a heal back (the history's Undo; the user, 2026-12-08: the DM's Undo for heals too):
# a creature's token at once, a player's on their device, one told out loud only in the history.
func fix_heal(id: String) -> void:
	var e := log_entry(id)
	if not is_dm() or e.is_empty() or e.get("undone", false):
		return
	if str(e.get("tok", "")) != "":
		for c in load("res://core/lay_hands.gd").clean(e.get("cured")):
			if in_fight() and not Fight.entry(fight, str(e.tok)).is_empty():
				fight_op({"op": "cond", "id": str(e.tok), "n": c, "on": true})
		var r := hurt_token(str(e.tok), int(e.get("got", 0)), "Undo", "", id)
		log_put({"id": id, "undone": true, "hp": int(r.get("hp", e.get("hp", 0))), "hp_max": int(r.get("hp_max", e.get("hp_max", 0)))})
	elif e.get("told", false) or str(e.get("to_dev", "")) == "":
		log_put({"id": id, "undone": true})
	else:
		_route(str(e.to_dev), {"t": "heal_fix", "id": id})
	# The player who cast it gets back what it cost (the user's test, 2026-12-15: the DM undid Holt's
	# Cure Wounds and Holt "was locked out": his action and slot stayed spent). The DM's own heals
	# (ui/hurt_heal.gd) cost nothing.
	if str(e.get("from_dev", "")) != "" and str(e.get("who", "")) != "The DM":
		_route(str(e.from_dev), {"t": "heal_back", "id": id})

# On the caster's device, kept with the character (state.healSpent, so an app restart keeps it;
# Codex's review, 2026-12-15): heal id → what casting it spent (core/play.gd last_spent), the turn
# it was cast in and with what (action, bonus, ready), for heal_back. The last 10; a rest clears them
# (core/play.gd short_rest, long_rest: what they spent may be back already).
func heal_spent() -> Dictionary:
	if ch.is_empty():
		return {}
	var st: Dictionary = load("res://core/play.gd")._state(ch)
	if not (st.get("healSpent") is Dictionary):
		st["healSpent"] = {}
	return st.healSpent

func heal_spent_keep(id: String, what: String, spent: Dictionary, with_turn: String) -> void:
	var hs := heal_spent()
	if id == "" or ch.is_empty():
		return
	hs[id] = {"what": what, "spent": spent.duplicate(), "turn": with_turn, "key": str(turn.get("key", "")) if is_my_turn() or with_turn == "ready" else ""}
	while hs.size() > 10:
		hs.erase(hs.keys()[0])
	_saved()

# A heal that came with that one, on the caster themself (Life's Blessed Healer): the DM's Undo takes both.
func heal_spent_also(id: String, also: String) -> void:
	if id != "" and also != "" and heal_spent().get(id) is Dictionary:
		heal_spent()[id]["also"] = also
		_saved()

# The DM took back a heal this player cast: its slot (or use) back, and the action or bonus action
# too while it's still the turn it was cast in. Out of the turn lock's rolls as well, so the spell can
# be cast again, at someone else or rolled again, as the DM says.
func _heal_back_in(id: String) -> void:
	var hs := heal_spent()
	var r: Dictionary = hs.get(id, {})
	hs.erase(id)
	if r.is_empty() or ch.is_empty():
		return
	if str(r.get("also", "")) != "":
		_heal_fix_in(str(r.also))
	var back := []
	if r.get("spent") is Dictionary:
		spell_uncast(str(r.spent.get("told", "")))
	var slot: String = load("res://core/play.gd").unspend(ch, r.get("spent", {}))
	if slot != "":
		back.append(slot)
	if str(r.get("turn", "")) == "ready":  # readied: the reaction, until your next turn brings it back by itself
		if not is_my_turn() and reaction_used and str(turn.get("key", "")) == str(r.key):
			ready_back()
			back.append("your reaction")
	elif str(r.get("key", "")) != "" and is_my_turn() and str(turn.get("key", "")) == str(r.key):
		var what := str(r.get("what", ""))
		if str(r.get("turn", "")) == "bonus":
			turn["bonus"] = false
			turn["did"] = (turn.get("did", []) as Array).filter(func(x): return str(x) != "Bonus: " + what)
			back.append("your bonus action")
		elif str(r.get("turn", "")) == "action":
			turn["acts"] = maxi(0, other_acts(turn) - 1)
			turn["action"] = int(turn.acts) > 0
			turn["did"] = (turn.get("did", []) as Array).filter(func(x): return str(x) != what)
			turn["rolls"] = maxi(0, int(turn.get("rolls", 0)) - 1)
			back.append("your action")
	if back.is_empty():
		return
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
		load("res://ui/hit_card.gd").note(get_tree(), ch, "The DM took back %s. Given back: %s." % [str(r.get("what", "your heal")), ", ".join(back)], "", false)  # the sentence on the left; big is a short word (seen 2026-12-15: a long one squeezed the text to a letter a line)
	turn_changed.emit()

# On the healed player's device: the hit points the heal gave go again.
func _heal_fix_in(id: String) -> void:
	var e := log_entry(id)
	if ch.is_empty() or e.is_empty() or e.get("undone", false):
		return
	var Play = load("res://core/play.gd")
	var Rules = load("res://core/engine.gd")
	if e.get("rested", false):  # 2024's Prayer of Healing, not had after all
		Play._state(ch).erase("prayed")
	# Temporary HP the DM gave (ui/hurt_heal.gd): back to what they had, if these still stand.
	if int(e.get("temp", 0)) > 0:
		var now := int(Rules.compute(ch).hitPoints.temp)
		if not e.get("kept", false):
			Play.set_temp(ch, mini(now, int(e.get("temp_was", 0))))
		_saved()
		_tell_sheets(0)
		turn_changed.emit()
		log_put({"id": id, "undone": true})
		load("res://ui/hit_card.gd").note(get_tree(), ch, "The DM took back the temporary hit points", "", true)
		return
	var got := maxi(0, int(e.get("got", 0)))
	# What it ended (Lay on Hands): on again.
	var cured: Array = load("res://core/lay_hands.gd").clean(e.get("cured"))
	load("res://core/lay_hands.gd").back_on(ch, cured)
	if got == 0 and cured.size():
		_saved()
		_tell_sheets(0)
		turn_changed.emit()
		log_put({"id": id, "undone": true})
		load("res://ui/hit_card.gd").note(get_tree(), ch, "The DM took back %s: %s on again." % [str(e.get("what", "a heal")), " and ".join(cured)], "", false)
		return
	# A heal of a Wild Shape beast's hit points (temporary HP here): taken from those.
	if e.get("beast", false):
		var st0: Dictionary = Play._state(ch)
		st0["tempHp"] = maxi(0, int(st0.get("tempHp", 0) if st0.get("tempHp") != null else 0) - got)
		_saved()
		_tell_sheets(0)
		turn_changed.emit()
		log_put({"id": id, "undone": true})
		load("res://ui/hit_card.gd").note(get_tree(), ch, "The DM took back %s" % str(e.get("what", "a heal")), "−%d HP" % got, true)
		return
	var c0: Dictionary = Rules.compute(ch)
	var st: Dictionary = Play._state(ch)
	st["damage"] = mini(int(c0.hitPoints.max), int(st.get("damage", 0) if st.get("damage") != null else 0) + got)
	var c: Dictionary = Rules.compute(ch)
	# It had got them up from 0 HP: back down, with the death saves they had then (the user, 2026-12-08).
	var sv = e.get("saves")
	if sv is Array and sv.size() == 2 and int(c.hitPoints.current) <= 0:
		Play.set_death_saves(ch, int(sv[0]), int(sv[1]))
	Play.back_down(ch)  # at 0 HP again: Unconscious again
	_saved()
	_tell_sheets(0)
	turn_changed.emit()
	log_put({"id": id, "undone": true, "hp": int(c.hitPoints.current), "hp_max": int(c.hitPoints.max)})
	load("res://ui/hit_card.gd").note(get_tree(), ch, "The DM took back %s: now %d / %d HP" % [str(e.get("what", "a heal")), int(c.hitPoints.current), int(c.hitPoints.max)], "−%d HP" % got, true)

# ---------- the table's own rules (the DM's switches) ----------
# The user, 2026-12-08: "we treat a potion as a bonus action, but only 1 bonus action potion per
# turn, another potion is your action, although the dm could have a switch for that". The DM sets
# them in the DM menu (ui/map_view.gd _table_menu); the host keeps them and passes them on with
# the players. potion: "bonus" (the table's way) or "action" (the 2014 rules as written).
# init: "roll" (everyone rolls at Fight!, as always) or "order" (the players go in the party's order,
# first, then the monsters by their rolls; the user, 2026-12-21: "do we use the party order as combat
# inititive (a DM's option in the map), or roll, my group does roll").
# potion "srd": by each sheet's year. ammo: core/ammo.gd. cover: core/cover.gd, worked out from the map,
# or only the DM's own tap. mon_init: one initiative roll per kind of monster (both years' rule), one for
# every enemy ("all": "some DMs do all enemies use the same init (i do this)"), or each its own (Gabe).
# max_hp: Max is offered beside the roll and the average at a level-up (ui/level_up.gd).
# weight: what you carry, by each sheet's own setting, not counted, or counted by the rules (Edition.weigh;
# the user, 2026-12-22: "carrying weight, counting ammo is definitely a house rules, on or off thing").
# materials: what a spell needs in the gear (core/materials.gd): nothing, what has a cost or is used up
# (Revivify's diamond), or by the rules (a pouch or a focus for the rest too).
# dark: who sees whom in the map's light counts in attacks (core/sight.gd), or it's the DM's to say.
# hurt: the History says Bloodied and Barely standing to everyone (core/hurt.gd; the user, 2026-12-24).
# look: which way each guard looks, for sneaking past outside a fight (core/look.gd; the user, 2026-12-28).
# attune: what's worn or in hand is attuned, with no limit of three (core/play.gd worn_rule; the user, 2026-12-30).
# use: the House rules window's main switch (ui/house_rules.gd; the user, 2026-12-22: "use house rules is
# the main slide toggle, if this is off, then the game runs by the srd rules always"). Off sets every
# rule in HOUSE_SRD to the free rules' way, and house.kept holds the DM's own for when it's on again.
const HOUSE_DEFAULT := {"use": "on", "potion": "bonus", "rules": "own", "ammo": "off", "init": "roll", "cover": "map", "dark": "map", "mon_init": "group", "max_hp": "on", "weight": "own", "materials": "off", "hurt": "on", "look": "off", "attune": "off"}
const HOUSE_CHOICES := {"use": ["on", "off"], "potion": ["bonus", "action", "srd"], "rules": ["own", "2014", "2024"], "ammo": ["off", "on"], "init": ["roll", "order"], "cover": ["map", "off"], "dark": ["map", "off"], "mon_init": ["group", "all", "each"], "max_hp": ["on", "off"], "weight": ["own", "off", "on"], "materials": ["off", "costly", "all"], "hurt": ["on", "off"], "look": ["off", "on"], "attune": ["off", "on"]}
const HOUSE_SRD := {"potion": "srd", "ammo": "on", "init": "roll", "mon_init": "group", "max_hp": "off", "weight": "on", "materials": "all", "hurt": "off", "look": "off", "attune": "off"}
var house := {}

# The rules saved on this device: each DM's own ("house_of", by their device: the group takes turns, and
# Gabe rolls for every monster where the user rolls once), else the ones last set here ("house").
static func _house_saved(dev: String, only_own := false) -> Dictionary:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var of = cf.get_value("table", "house_of", {})
	var h = of.get(dev) if of is Dictionary else null
	if not (h is Dictionary):
		h = {} if only_own else cf.get_value("table", "house", {})
	var out: Dictionary = h.duplicate(true) if h is Dictionary else {}
	if str(out.get("potion", "")) == "action":
		out["potion"] = "srd"  # the old 2014 pick: by each sheet's year now
	return out

# This device's own saved rule (the DM's table's), with no table running: the DM's screen at home
# picks monsters by it (core/monsters.gd dm_year).
static func saved_house_rule(k: String) -> String:
	return str(_house_saved(device_id()).get(k, HOUSE_DEFAULT.get(k, "")))

func house_rule(k: String) -> String:
	if role != "guest" and house.is_empty():
		house = _house_saved(dm_device())
		if house.is_empty():
			house["use"] = "on"  # read once, not at every question
	if str(house.get("use", "on")) == "off" and HOUSE_SRD.has(k) and not house.has(k):
		return HOUSE_SRD[k]  # a rule newer than the day this table switched them off
	return str(house.get(k, HOUSE_DEFAULT.get(k, "")))

func set_house(k: String, v: String) -> void:
	if not is_dm() or not v in HOUSE_CHOICES.get(k, []):
		return
	if not _house_put(k, v):
		return
	if k == "rules":
		Monsters.dm_year = v
	if role == "guest":
		_queue(_out, {"t": "house", "k": k, "v": v})
		_save_house()  # on the DM's own device too, for their screen at home
	else:
		_save_house()
		if role == "":
			var cf := ConfigFile.new()
			cf.load(_cfg())
			cf.set_value("table", "house_new", true)
			cf.save(_cfg())
		else:
			_send_players()
	_sync_edition()
	changed.emit()

# One rule set, on the host and on the DM's device. A house rule can't change while house rules are off.
func _house_put(k: String, v: String) -> bool:
	var off := house_rule("use") == "off"
	if k == "use":
		if (v == "off") == off:
			return false
		if v == "off":
			var kept := {}
			for r in HOUSE_SRD:
				kept[r] = house_rule(r)
				house[r] = HOUSE_SRD[r]
			house["kept"] = kept
		else:
			var kept: Dictionary = house.get("kept", {}) if house.get("kept") is Dictionary else {}
			for r in HOUSE_SRD:
				house[r] = str(kept.get(r, HOUSE_DEFAULT[r]))
			house.erase("kept")
	elif off and HOUSE_SRD.has(k):
		return false
	house[k] = v
	if k in ["look", "use"] and role == "host" and _lift_seen(host_rec()):
		_send_seen(host_rec())  # players see all round again: what was behind them is lifted at once
	return true

# The table's rules edition (house "rules", the user's idea, 2026-12-11: the DM picks one and
# enforces it, or lets it be mixed; my pick B in mockups/shots/app/dm-edition-options.jpg): while
# this device is at the table, every sheet on it plays that edition (core/edition.gd lock). "own",
# or away from the table: each sheet its own. Said once when it changes, on a player's device.
func _sync_edition() -> void:
	_sync_attune()
	if as_dev != "":
		return  # the host's node keeps the rules for every sheet on this device
	_sync_weight()
	_sync_materials()
	var want := ""
	if role != "":
		var r := house_rule("rules")
		want = r if r in Edition.EDITIONS else ""
	if want == Edition.lock:
		return
	var was := Edition.lock
	Edition.lock = want
	if not ch.is_empty() and not is_dm_profile(ch):
		# Only when this player's rules change (a 2024 sheet at a 2024 table hears nothing).
		var before := was if was != "" else Edition.own(ch)
		var now := want if want != "" else Edition.own(ch)
		if before != now and want != "":
			say("rules", "This table plays %s rules: your sheet follows them while you're here (potions, Wild Shape, exhaustion, Inspiration)." % want, 7)
		elif before != now:
			say("rules", "Each sheet plays its own rules again: yours, %s." % now, 6)
	if is_inside_tree():
		get_tree().call_group("cc_sheets", "rebuild")

# "Worn counts as attuned" is kept on the character itself (core/play.gd worn_rule), so away from a table the sheet
# stays as it last was. A guest waits for the table's rules: they come with its players list.
func _sync_attune() -> void:
	if role == "" or (role == "guest" and house.is_empty()) or ch.is_empty() or is_dm_profile(ch):
		return
	var Play = load("res://core/play.gd")
	var on := house_rule("attune") == "on"
	if on == Play.worn_rule(ch):
		return
	var names: Array = Play.set_worn_rule(ch, on)
	_saved()
	if names.size():
		var which := ", ".join(names.slice(0, 3)) + (" and %d more" % (names.size() - 3) if names.size() > 3 else "")
		say("attune", ("At this table, what you wear or hold is attuned by itself. Now it's: %s." if on else "This table counts attunement again. Not attuned any more: %s (the Gear tab).") % which, 8)
	if is_inside_tree():
		get_tree().call_group("cc_sheets", "rebuild")

# The table's word on carried weight, for every sheet on this device while it's here (core/edition.gd
# weigh). A player is told when it changes how they walk.
func _sync_weight() -> void:
	var want := house_rule("weight") if role != "" else "own"
	if want == "own":
		want = ""
	if want == Edition.weigh:
		return
	var mine := not ch.is_empty() and not is_dm_profile(ch)
	var Rules = load("res://core/engine.gd")
	var was: String = str(Rules.compute(ch).weight.status) if mine else ""
	Edition.weigh = want
	if mine:
		var now := str(Rules.compute(ch).weight.status)
		if now != was and now == "over":
			say("weight", "This table counts weight, and you carry more than you can: your speed is 5 feet (the Gear tab).", 8)
		elif now != was:
			say("weight", "What you carry doesn't slow you down at this table." if want != "" else "What you carry counts by your own sheet again.", 6)
	if is_inside_tree():
		get_tree().call_group("cc_sheets", "rebuild")

# The table's word on spell materials, for every sheet on this device while it's here (core/materials.gd
# rule). A player hears which of their spells have none.
func _sync_materials() -> void:
	var M = load("res://core/materials.gd")
	var want := house_rule("materials") if role != "" else "off"
	if want == M.rule:
		return
	var was: String = M.rule
	M.rule = want
	if not ch.is_empty() and not is_dm_profile(ch) and role != "":
		var none: Array = M.missing(ch) if want != "off" else []
		if none.size():
			say("materials", "This table asks for spell materials. You have none for %s%s: open the spell to see what it needs." % [", ".join(none.slice(0, 3)),
				" and %d more" % (none.size() - 3) if none.size() > 3 else ""], 9)
		elif want == "off" and was != "off" and U.ag(ch, "spells").size():
			say("materials", "This table doesn't ask for spell materials any more.", 5)
	if is_inside_tree():
		get_tree().call_group("cc_sheets", "rebuild")

# The DM's rules set at home (ui/dm_home.gd), for a table another device hosts: the host keeps its own copy
# of each DM's, so they're sent over when it makes this device the DM. Marked in the settings till then.
func _rules_to_table() -> void:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	if cf.get_value("table", "house_new", false) != true:
		return
	cf.set_value("table", "house_new", false)
	cf.save(_cfg())
	var mine := _house_saved(my_id(), true)
	if mine.is_empty():
		return
	var kept: Dictionary = mine.get("kept", {}) if mine.get("kept") is Dictionary else {}
	_queue(_out, {"t": "house", "k": "use", "v": "on"})
	for k in HOUSE_DEFAULT:
		if k != "use":
			_queue(_out, {"t": "house", "k": k, "v": str(kept.get(k, mine.get(k, HOUSE_DEFAULT[k])))})
	if str(mine.get("use", "on")) == "off":
		_queue(_out, {"t": "house", "k": "use", "v": "off"})
	say("rules", "Your house rules from home are on at this table.", 5)

func _save_house() -> void:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	cf.set_value("table", "house", house)
	var of = cf.get_value("table", "house_of", {})
	if not (of is Dictionary):
		of = {}
	of[dm_device()] = house
	cf.set_value("table", "house_of", of)
	cf.save(_cfg())

# ---------- the DM's switches, kept (the user, 2026-12-31: "any switches the dm flips (house rules, turns, movement,
# speed, etc) is saved on being switch, and loaded and applied on start up … Gabe and I always have to set the speed
# and such every time we play") ----------
# Those at the table that aren't house rules: Turns, Free | Speed, All targets, Swap each round. Kept as the house rules
# are, for each DM by their device ("switches_of"), else as last set here ("switches"): on the host, and on the DM's
# own device for a table another one hosts. Not the Freeze: that's for the moment.
const SWITCH_OPS := {"on": ["turns", true], "off": ["turns", false], "speed_on": ["speed", true], "speed_off": ["speed", false]}

static func switches_saved(dev: String, only_own := false) -> Dictionary:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var of = cf.get_value("table", "switches_of", {})
	var s = of.get(dev) if of is Dictionary else null
	if not (s is Dictionary):
		s = {} if only_own else cf.get_value("table", "switches", {})
	return s.duplicate() if s is Dictionary else {}

func _switch_keep(k: String, on: bool) -> void:
	if role == "":
		return
	var mine := switches_saved(dm_device(), true)
	if mine.get(k) == on:
		return
	if mine.is_empty():
		# Their first flip here: the rest as the table has it now. It was the last DM's set, on or not (the review, 2026-12-31).
		mine = {"turns": walk_on(), "speed": pace_on(), "aims": aims_all, "swap": swap_rounds}
	mine[k] = on
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var of = cf.get_value("table", "switches_of", {})
	if not (of is Dictionary):
		of = {}
	of[dm_device()] = mine
	cf.set_value("table", "switches_of", of)
	cf.set_value("table", "switches", mine)
	cf.save(_cfg())

# All targets: on, or off again (a player's own arrow for 5 seconds is neither).
func _aims_keep(who: String) -> void:
	if role != "" and (who == "all" or (who == "" and aims_now() == "all")):
		_switch_keep("aims", who == "all")
		aims_all = who == "all"

# When a player's own arrow goes again, everyone's are back, where the DM has them on.
func _aims_rest() -> String:
	return "all" if role == "host" and aims_all else ""

func set_swap(on: bool) -> void:
	swap_rounds = on
	_switch_keep("swap", on)

# The host: this DM's switches as they left them, those that differ now. True when one did.
func _switches_on(only_own := false) -> bool:
	if role != "host" or testing():
		return false
	var s := switches_saved(dm_device(), only_own)
	var moved := false
	if s.has("turns") and s.turns != walk_on():
		_walk_apply(dm_device(), "on" if s.turns else "off", "")
		moved = true
	if s.has("speed") and s.speed != pace_on():
		_walk_apply(dm_device(), "speed_on" if s.speed else "speed_off", "")
		moved = true
	if s.has("aims") and s.aims != aims_all:
		_aims_out("all" if s.aims else "")
		moved = true
	if s.has("swap"):
		swap_rounds = s.swap
	return moved

# The DM at someone else's table, as they become its DM: theirs go with them (the host may never have had them).
# The whole set in one message, for the host to compare: its older copy of them comes on one switch at a time, and
# what this device compared by itself was the table partway (the review, 2026-12-31).
func _switches_to_table() -> void:
	var s := switches_saved(my_id(), true)
	if s.has("swap"):
		swap_rounds = s.swap
	s.erase("swap")  # (each device's own)
	if s.size():
		_queue(_out, {"t": "switches", "s": s})

# The host: the DM's own set, from their device. Kept here too, and on.
func _switches_in(s) -> void:
	if not (s is Dictionary):
		return
	for k in ["turns", "speed", "aims"]:
		if s.get(k) is bool:
			_switch_keep(k, s[k])
	_switches_on(true)

# Turns on before anyone was there (kept from last time): the first one to come has the move, and keeps it as the
# others join. One who's the DM now, or a test player gone with the test, passes it on for good: left as theirs, it
# went to whoever stood after them in the list, another one as players came and went (the review, 2026-12-31).
# True when it changed.
func _walk_check() -> bool:
	if role != "host" or not walk_on() or walk_by_rounds():
		return false
	var cur := str(walk.get("cur", ""))
	if cur != "" and cur != dm_device() and (testing() or not is_tester(cur)):
		return false
	var now := walk_mover()  # "" with nobody there: the first to come
	if now == cur:
		return false
	walk["cur"] = now
	walk["seen"] = walk_order()
	return true

# ---------- the game clock (core/clock.gd; the user's pick A, 2026-12-16) ----------
# The host keeps it, a clock for each DM (the group takes turns), and every device has it: with the
# players list, and when it moves. The DM's steps go through clock_op; a fight's round adds 6
# seconds (_clock_round), its ‹ Back takes them off. Each player's device ends what has run out
# (_clock_tick). A play test's rounds don't move it.
var clock := {}
var _clock_dev := ""  # the host: whose clock it is
var _clock_steps := []  # the DM's steps, for Undo: the clock before each, {c, n: the seconds it added}
const CLOCK_KEPT := 20

static func _clock_saved(dev: String) -> Dictionary:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var of = cf.get_value("table", "clock_of", {})
	return Clock.clean(of.get(dev)) if of is Dictionary else {}

func _clock_keep(dev: String) -> void:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var of = cf.get_value("table", "clock_of", {})
	if not (of is Dictionary):
		of = {}
	of[dev] = clock
	cf.set_value("table", "clock_of", of)
	cf.save(_cfg())

# Whose clock the host shows: the DM's. Before they come (a player hosts: the table just opened, or its
# app started again) the last DM's as it was, so nothing on the players' sheets starts its time again;
# the host's own once they move it themselves (_clock_apply).
var _clock_own := false
var _clock_last = null  # the last DM here with a clock (null: not looked up yet)

func _clock_who() -> String:
	if dm != "" or _clock_own or is_dm_profile(ch):
		return dm_device()
	if _clock_last == null:
		var d := last_dm()
		_clock_last = d if d != "" and not _clock_saved(d).is_empty() else my_id()
	return _clock_last

# The table's clock; {} off a table, or at one whose host's app is older than the clock.
func the_clock() -> Dictionary:
	if role == "host" and _clock_dev != _clock_who():
		_clock_dev = _clock_who()
		clock = _clock_saved(_clock_dev)
		if clock.is_empty():
			clock = Clock.fresh()
		clock["undo"] = 0
		clock["tag"] = ""
		_clock_steps = []
		for f in [fight] + held:
			_clock_anchor(f)
	return clock if role != "" else {}

func _clock_gone() -> void:
	clock = {}
	_clock_dev = ""
	_clock_own = false
	_clock_last = null
	_clock_steps = []
	clock_changed.emit()

# The DM's: {op: "add", s: seconds}, {op: "set", to: the calendar's seconds, day 1 midnight 0},
# {op: "undo"}, {op: "new"} (day 1 again; Undo brings the old one back).
func clock_op(op: Dictionary) -> void:
	if role == "guest" and is_dm():
		_queue(_out, {"t": "clock_op", "op": op})
	elif role == "host":
		_clock_apply(my_id(), op)

func _clock_apply(from: String, op: Dictionary) -> void:
	if from != dm_device():
		return
	the_clock()
	if _clock_dev != from:
		_clock_own = true  # the host runs the game themselves: their own, the last DM's stays as it was
	var was := the_clock().duplicate()
	var c := was.duplicate()
	var n := 0
	match str(op.get("op", "")):
		"add":
			n = clampi(int(U.num(op.get("s"))), 0, 400 * Clock.DAY)
			if n <= 0:
				return
			c.e = int(c.e) + n
			c.u = n
		"set":
			c.off = clampi(int(U.num(op.get("to"))), 0, 100000 * Clock.DAY) - int(c.e)
			c.u = 0
		"new":
			c = Clock.fresh()
		"undo":
			if _clock_steps.is_empty() or (op.has("tag") and str(op.tag) != str(was.get("tag", ""))):
				return  # (the wizard's Undo, core/dm_do.gd: only its own step, while it's the last)
			var step: Dictionary = _clock_steps.pop_back()
			# Only that step: a fight's rounds since stay counted.
			if str(step.c.id) == str(c.id):
				c.e = maxi(0, int(c.e) - int(step.n))
				c.off = int(step.c.off)
				c.on = step.c.on
			else:
				c = (step.c as Dictionary).duplicate()
			c.u = 0
			c.undo = _clock_steps.size()
			c["tag"] = str(step.c.get("tag", ""))
			_clock_shift(-int(step.n))
			_clock_go(c)
			if int(step.n) > 0:
				_fight_log("The DM took back %s: %s." % [Clock.long(int(step.n)), Clock.words(c)])
			_clock_fights_told()
			return
		"put":
			# The DM's own, from their device: this host doesn't know it yet, or has an older copy.
			var mine := Clock.clean(op.get("c"))
			if mine.is_empty() or not mine.on or (was.on and (str(mine.id) != str(was.id) or int(mine.at) <= int(was.at))):
				return
			mine["undo"] = 0
			mine["tag"] = ""
			_clock_steps = []
			_clock_go(mine)
			_clock_fights_told()
			return
		_:
			return
	_clock_steps.append({"c": was, "n": n})
	while _clock_steps.size() > CLOCK_KEPT:
		_clock_steps.pop_front()
	c.on = str(op.op) != "new"
	c.undo = _clock_steps.size()
	c["tag"] = str(op.get("tag", "")).left(24)  # whose step the last one was: the wizard's plan, or "" (the DM's)
	_clock_shift(n)
	_clock_go(c)
	if n > 0:  # History has the day and time, for the story after
		_fight_log("%s passed: %s." % [Clock.long(n), Clock.words(c)])
	_clock_fights_told()

# The fights' own times moved with it (t0): every device has them, for what runs on its player (_my_time).
func _clock_fights_told() -> void:
	if in_fight():
		_fight_send()

# The host's clock is `c` now: a clock of another id starts every fight's count again.
func _clock_go(c: Dictionary) -> void:
	var was := clock
	c["at"] = int(Time.get_unix_time_from_system())
	clock = c
	if str(was.get("id", "")) != str(c.id):
		for f in [fight] + held:
			_clock_anchor(f)
	_clock_keep(_clock_dev)
	_to_all({"t": "clock", "c": clock})
	_clock_moved(was)
	load("res://core/shine.gd").burn_down(self)

# A guest's copy; on the DM's own device it's kept too, for the next table (_clock_to_table).
func _clock_in(raw) -> void:
	var c := Clock.clean(raw)
	if c == clock:
		return
	var was := clock
	clock = c
	if is_dm() and c.get("on", false) == true:
		_clock_keep(my_id())
	_clock_moved(was)

func _clock_moved(was: Dictionary) -> void:
	if _clock_runs() and not was.is_empty():
		var same: bool = str(was.get("id", "")) == str(clock.get("id", "-"))
		if same:
			# Cast just before it moved: from then (in a fight, from its own time then).
			Clock.stamp(ch, _my_was if my_fight().size() and str(_my_was.get("id", "")) == str(was.id) and str(_my_was.get("f", "")) == str(my_fight().get("id", "")) else was, _clock_fighting())
			Clock.rest_moved(ch, was, clock)
	clock_changed.emit()
	if not my_fight().has("t0"):
		_clock_tick()  # (in a fight its rounds say when: _fight_send, _buzz_turn)

# The DM at someone else's table: their own clock goes with them, kept on their device.
func _clock_to_table(mine: Dictionary) -> void:
	if role != "guest" or not is_dm() or clock.is_empty() or not mine.get("on", false):
		return
	if not clock.get("on", false) or (str(mine.id) == str(clock.id) and int(mine.at) > int(clock.at)):
		_queue(_out, {"t": "clock_op", "op": {"op": "put", "c": mine}})

# ---- a fight's time: its t0 + 6 seconds a round. Fights side by side (the party split) share the
# clock, so the same seconds aren't counted twice: it goes to the furthest one's.

func _clock_anchor(f) -> void:
	if f is Dictionary and int(f.get("round", 0)) > 0:
		f["t0"] = int(clock.get("e", 0)) - Fight.ROUND_SECS * int(f.round)
	elif f is Dictionary:
		f.erase("t0")

func _clock_shift(n: int) -> void:
	for f in [fight] + held:
		if f is Dictionary and f.has("t0"):
			f["t0"] = int(f.t0) + n

# This round of the running fight has begun: returns the seconds it added.
func _clock_round() -> int:
	if role != "host" or testing() or not in_fight() or int(fight.get("round", 0)) <= 0:
		return 0
	var c := the_clock().duplicate()
	if not fight.has("t0"):
		fight["t0"] = int(c.e) - Fight.ROUND_SECS * (int(fight.round) - 1)
	var n := int(fight.t0) + Fight.ROUND_SECS * int(fight.round) - int(c.e)
	if n <= 0:
		return 0
	c.e = int(c.e) + n
	c.u = 0
	_clock_go(c)
	return n

# ‹ Back: those seconds off again, but never behind another fight's.
# The round went up with no Next (the last in the order left the fight on their own turn): its seconds,
# kept with the last turn change for ‹ Back.
func _clock_alone(id: String, rd: int) -> void:
	if not in_fight() or str(fight.get("id", "")) != id or int(fight.get("round", 0)) <= rd:
		return
	var n := _clock_round()
	if n > 0 and not _fight_undo.is_empty():
		_fight_undo[-1]["sec"] = int(_fight_undo[-1].get("sec", 0)) + n

func _clock_unround(n: int) -> void:
	if role != "host" or testing() or n <= 0:
		return
	var c := the_clock().duplicate()
	var least := 0
	for f in held:
		if f is Dictionary and f.has("t0"):
			least = maxi(least, int(f.t0) + Fight.ROUND_SECS * int(f.get("round", 0)))
	var to := maxi(least, int(c.e) - n)
	if to >= int(c.e):
		return
	c.e = to
	c.u = 0
	_clock_go(c)

# ---- on a player's device

func _clock_runs() -> bool:
	return as_dev == "" and role != "" and not ch.is_empty() and not is_dm_profile(ch)

func _clock_fighting() -> bool:
	return in_fight() and not my_any_entry().is_empty()

var _clock_at := 0
var _grapple_at := 0  # when the DM's device last looked at the grapples (_process)
var _my_was := {}  # this player's own time at the last look (_my_time)

# This player's own time (core/clock.gd). In a fight it's that fight's rounds, not the table's clock: the
# party split, a fight that waits stands still while the other's rounds go by; and the message with a
# new round's seconds comes before the one with whose turn it is. What lasts a minute ends as their
# turn starts, ten rounds on: 6 seconds less until it has come this round.
func _my_time() -> Dictionary:
	var c := the_clock()
	var f := my_fight()
	if c.is_empty() or f.is_empty():
		return c
	c = c.duplicate()
	c["g"] = int(c.e)
	c["f"] = str(f.get("id", ""))
	if f.has("t0") and int(f.get("round", 0)) > 0:
		c["e"] = maxi(0, int(f.t0) + Fight.ROUND_SECS * int(f.round))
	c["slack"] = 0 if Fight.turn_come(f, str(my_any_entry().get("id", ""))) else Fight.ROUND_SECS
	return c

func _clock_tick() -> void:
	_clock_at = Time.get_ticks_msec()
	if not _clock_runs():
		return
	var c := _my_time()
	if c.is_empty():
		return
	_my_was = c
	var fighting := _clock_fighting()
	# Your token's light went out some other way (the DM's Light tool, another map): what burnt it stops burning.
	var burns: Dictionary = GearUse.light_of(ch)
	# On the token last looked at: a new map's has none yet (blade_light lights it). A spell's: core/shine.gd tick.
	if not burns.is_empty() and str(burns.get("k", "")) != "light" and table_tokens().any(func(tk): return tk is Dictionary and _mine_tk(tk) and Walls.token_light(tk) == "" and _lit_on == "%s|%s" % [shared_file, tk.get("id", "")]):
		load("res://core/shine.gd").keep_held(self, ch)  # (till the DM puts it back)
		GearUse.light_off(ch)
		burns = {}
	var news := Clock.stamp(ch, c, fighting)
	var back := Clock.time_back(ch, c)
	var rback := Clock.regen_back(ch, c)
	var over := Clock.run_out(ch, c, fighting)
	var woke := -1
	for r in over:
		if str(r.what) == "stable":
			woke = int(r.get("woke", int(c.e)))
	var healed := Clock.regen_tick(ch, c, woke, fighting)
	_light_after(burns)
	_light_ages()
	if back.is_empty() and rback <= 0 and over.is_empty() and healed.is_empty():
		if news:
			_saved()  # when it began, and the time by now: kept if the app is closed
		return
	if back.size():
		_conc_again()
		say("time_back", "%s: on again. The DM took the time back." % " and ".join(back), 7.0)
	for r in over.filter(func(x): return str(x.what) == "stable"):
		say("time_awake", "You come to with 1 hit point, after %s." % Clock.long(int(r.s)), 12.0)
		log_put({"k": "fight", "text": "%s comes to with 1 hit point, stable for %s." % [char_name(ch), Clock.long(int(r.s))], "at": Time.get_unix_time_from_system()})
	over = over.filter(func(x): return str(x.what) != "stable")
	if over.size():
		var one: bool = over.size() == 1
		say("time_up", "Time's up: %s ended%s." % [" and ".join(over.map(func(r): return str(r.name))), (" after " + Clock.long(int(over[0].s))) if one else ""], 12.0)
	if healed.size():
		for h in healed:
			var rl: Array = [load("res://ui/combat_log.gd").roll("healing", str(h.dice))] if str(h.get("dice", "")) != "" else []
			heal_said(str(h.name), int(h.rolled), int(h.hp), int(h.hp_max), int(h.got), [], false, rl)
		if back.is_empty() and over.is_empty() and woke < 0:
			say("time_heal", "%s (now %d / %d HP)." % [", ".join(healed.map(func(h): return "%s: +%d HP" % [h.name, int(h.got)])), int(healed[-1].hp), int(healed[-1].hp_max)], 7.0)
	_clock_told()

# The minutes left of my lights, shown on the sheet's row and on the map's Light button: drawn again as they change.
var _light_times := []

func _light_ages() -> void:
	var now: Array = load("res://core/shine.gd").times(ch)
	if now == _light_times:
		return
	_light_times = now
	light_aged.emit()
	if is_inside_tree():
		for sh in get_tree().get_nodes_in_group("cc_sheets"):
			if sh.has_method("lights_aged") and is_same(sh.ch, ch):
				sh.lights_aged()

# Your torch burnt down, or the time came back: your token's light with it.
func _light_after(was: Dictionary) -> void:
	if str(GearUse.light_of(ch).get("key", "")) != str(was.get("key", "")):
		light_my_token(_own_light(ch))

# "Keep it" on that message (ui/table_banner.gd): the DM lets it go on.
func clock_keep() -> void:
	if ch.is_empty():
		return
	var burns: Dictionary = GearUse.light_of(ch)
	var names := Clock.keep(ch, int(my_fight().get("round", 0)))
	_light_after(burns)
	dismiss()
	if names.is_empty():
		return
	_conc_again()
	_clock_told()

# ---- rests: a player's asks the DM for its hours; the DM's hours offer every player the rest.

var _rest_asked := []  # the DM's device: [the clock, long] asked already (once for a party's rest)

# This player rested (ui/sheet.gd).
func rest_told(long: bool) -> void:
	if role != "" and as_dev == "" and the_clock().get("on", false) == true:
		_route(dm_device(), {"t": "rested", "long": long, "name": char_name(ch)})

func _rested_in(m: Dictionary) -> void:
	var c := the_clock()
	var long: bool = m.get("long", false) == true
	if not is_dm() or c.get("on", false) != true or int(c.u) >= (Clock.REST if long else 3600) or [int(c.e), long] in _rest_asked:
		return
	_rest_asked = _rest_asked.filter(func(x): return x[0] == int(c.e)) + [[int(c.e), long]]
	say("rest_ask", "%s took a %s rest. Move the game clock on by %s?" % [str(m.get("name", "A player")).left(40), "long" if long else "short", "8 hours" if long else "an hour"], 0.0, {"long": long})

func rest_time(long: bool) -> void:
	dismiss()
	clock_op({"op": "add", "s": Clock.REST if long else 3600})
	# The monsters on the map rested as long: what they do so many times a day is back.
	var toks := table_tokens()
	if not in_fight() and toks.map(func(tk): return tk is Dictionary and load("res://core/monsters.gd").rested(tk, long)).has(true):
		_tokens_put(toks)

# The DM's "Offer everyone a long rest" (ui/clock_card.gd).
func offer_rest(long: bool) -> void:
	if not is_dm() or role == "":
		return
	for pl in players():
		var dev := str(pl.get("id", ""))
		if dev != "" and not pl.get("dm", false) and dev != dm_device() and not is_tester(dev):
			_route(dev, {"t": "rest_offer", "long": long})

# A player takes the rest the DM offered: their sheet does it (its warnings, its toast); with no sheet
# open, here.
func rest_taken(long: bool) -> void:
	dismiss()
	for sh in get_tree().get_nodes_in_group("cc_sheets") if is_inside_tree() else []:
		if is_same(sh.ch, ch):
			sh.rest_offered(long)
			return
	var Play = load("res://core/play.gd")
	if ch.is_empty() or in_fight() or Play.rest_blocked(ch, long) != "":
		return
	if long:
		Play.long_rest(ch)
		Clock.rested(ch, the_clock())
	else:
		Play.short_rest(ch)
	_saved()
	turn_changed.emit()

func _clock_told() -> void:
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
	turn_changed.emit()

func _heal_in(g: Dictionary) -> void:
	if ch.is_empty() or is_dm_profile(ch) or not is_inside_tree():
		return
	if g.get("insp", false) == true:
		_insp_in(g)
		return
	var Play = load("res://core/play.gd")
	var Rules = load("res://core/engine.gd")
	var n := maxi(0, int(g.get("n", 0)))
	# Beacon of Hope on this character: the most its dice could give (core/heal_to.gd most).
	var beacon: bool = int(g.get("most", 0)) > n and n > 0 and load("res://core/item_play.gd").max_heal(ch) != ""
	if beacon:
		n = clampi(int(g.most), n, 999)
	if g.get("to_half", false) == true:  # Preserve Life: never above half, whatever happened since it was sent
		n = mini(n, int(Channel.hurt_of(ch)[0]))
		if n <= 0 and Play.heal_blocked(ch) == "":
			log_put({"id": str(g.get("id", "")), "k": "heal", "got": 0})
			load("res://ui/hit_card.gd").note(get_tree(), ch, "%s's Preserve Life: you're at half your hit points already, so it gives nothing." % str(g.get("from", "Someone")))
			return
	# Dead: a heal does nothing (core/play.gd heal_blocked); the history and the healer see why.
	var LH = load("res://core/lay_hands.gd")
	var cure: Array = LH.clean(g.get("cure"))  # what it ends (Lay on Hands)
	if Play.heal_blocked(ch) != "" and (n > 0 or int(g.get("temp", 0)) > 0 or cure.size() > 0):
		log_put({"id": str(g.get("id", "")), "k": "heal", "got": 0, "dead": true})
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s's %s does nothing: you're dead. Revivify (within a minute of dying) or another spell that brings you back comes first." % [str(g.get("from", "Someone")), str(g.get("what", "healing"))], "")
		return
	# Temporary hit points (the DM's Hurt or heal, ui/hurt_heal.gd): the higher stays.
	if int(g.get("temp", 0)) > 0:
		var had := int(Rules.compute(ch).hitPoints.temp)
		var up: bool = Play.give_temp(ch, int(g.temp))
		_saved()
		_tell_sheets(0)
		turn_changed.emit()
		log_put({"id": str(g.get("id", "")), "k": "heal", "temp": int(g.temp), "got": 0, "temp_was": had, "kept": not up})
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s gives you %d temporary hit points%s" % [str(g.get("from", "The DM")), int(g.temp),
			"" if up else " (you had %d: the higher stays)" % had], "+%d temp" % int(g.temp) if up else "")
		return
	var hp0 := int(Rules.compute(ch).hitPoints.current)
	var ds: Dictionary = Play.death_saves(ch)  # before the heal clears them (an Undo gives them back)
	var beast: bool = Play.in_beast(ch)  # a 2014 Wild Shape: the beast's hit points heal (Play.heal)
	var pool0: int = Play.heal_pool(ch)
	if g.get("rest", false) == true and not rested_by(str(g.get("what", "")), str(g.get("from", "Someone")), str(g.get("id", ""))):
		return
	if n > 0:
		Play.heal(ch, n)
	var cured: Array = LH.end_on(ch, cure)
	var ends: String = "" if cure.is_empty() else (" · " + LH.words(cure))
	if cured.size():
		log_put({"id": str(g.get("id", "")), "k": "heal", "cured": cured})
	var c: Dictionary = Rules.compute(ch)
	var hp1 := int(c.hitPoints.current)
	if beast and n > 0:
		var got_b: int = Play.heal_pool(ch) - pool0
		log_put({"id": str(g.get("id", "")), "k": "heal", "got": got_b, "beast": true, "hp": hp1, "hp_max": int(c.hitPoints.max)})
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s's %s heals the %s: %d / %d HP" % [str(g.get("from", "Someone")), str(g.get("what", "")),
			str(Play.shape(ch).get("name", "beast")), int(c.hitPoints.temp), int(Play.shape(ch).get("temp", 0))] + ends, "+%d HP" % got_b)
		_saved()
		_tell_sheets(0)
		turn_changed.emit()
		return
	_saved()
	_tell_sheets(0)
	turn_changed.emit()
	var who := str(g.get("from", "Someone"))
	var what := str(g.get("what", ""))
	if n > 0:
		var e := {"id": str(g.get("id", "")), "k": "heal", "got": hp1 - hp0, "hp": hp1, "hp_max": int(c.hitPoints.max), "up": hp0 <= 0 and hp1 > 0}
		if hp0 <= 0:
			e["saves"] = [int(ds.success), int(ds.fail)]
		if beacon:
			e["n"] = n
			e["text"] = "Beacon of Hope: the most it can give"
		log_put(e)
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s's %s: now %d / %d HP%s%s" % [who, what, hp1, int(c.hitPoints.max),
			" · you're back up" if hp0 <= 0 and hp1 > 0 else "", " · the most it can give (Beacon of Hope)" if beacon else ""] + ends, "+%d HP" % (hp1 - hp0))
	elif cure.size():
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s's %s %s." % [who, what, LH.words(cure)])
	elif int(g.get("die", 0)) > 0:
		# Bardic Inspiration: the die held on this sheet, a new one in place of an old (core/play.gd
		# inspired; Duet's SRD gaps, 2026-12-20, #8). Its chip on Status; a d20 roll offers it.
		Play.set_inspired(ch, clampi(int(g.die), 4, 12), who.substr(0, 40), str(g.get("rules", "")))
		_saved()
		_tell_sheets(0)
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s gives you %s: %s. It's on your Status: after a d20 roll, + d%d Inspiration adds it." % [who, what, str(g.get("text", "")), int(g.die)], "d%d" % int(g.die))
	else:
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s gives you %s: %s" % [who, what, str(g.get("text", ""))])

# 2024's Prayer of Healing on this character (core/play.gd prayed), the Hit Dice asked after the heal.
func rested_by(what: String, from: String, id: String) -> bool:
	var Play = load("res://core/play.gd")
	if not Play.prayed(ch):
		log_put({"id": id, "k": "heal", "got": 0})
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s's %s does nothing: you had it since your last long rest." % [from, what])
		return false
	log_put({"id": id, "k": "heal", "rested": true})  # (the DM's Undo lets the next one help: _heal_fix_in)
	for sh in get_tree().get_nodes_in_group("cc_sheets") if is_inside_tree() else []:
		if is_same(sh.ch, ch):
			sh.hit_dice_now.call_deferred(what)
			break
	return true

# A player: a reaction to a hit, for the DM to resolve (core/reactions.gd use()).
func send_react(r: Dictionary) -> void:
	if r.get("misses", false) == true and str(r.get("hit", "")) != "":
		_missed[str(r.hit)] = "%s: it missed" % str(r.get("name", "A reaction"))  # its save isn't asked (_with_hit)
	use_reaction(true)
	r["id"] = str(r.get("hit", "")) + (":cw" if str(r.get("name", "")) == "Cutting Words" else ":r")  # (the one hit may use a Shield too)
	r["dev"] = my_id()
	log_put({"id": r.id, "k": "react", "who": str(r.get("who", "")), "name": str(r.get("name", "")), "lines": r.get("lines", []), "hit": str(r.get("hit", "")), "at": Time.get_unix_time_from_system()})
	if dm_device() == my_id():
		_react_ui(r)
	elif not _dm_asleep(str(r.get("name", "reaction"))):
		_route(dm_device(), {"t": "react", "r": r})

# A player's attack or spell on a monster (the user, 2026-12-07: Sela's Magic Missile hit the
# bandit, but its HP stayed full): the roll goes to the DM, who says hit or miss and applies the
# damage to the token (ui/hit_card.gd player_attack). r: {attack, to, to_id, roll, dmg, type,
# save (a saving throw spell), crit}.
signal attack_came(r: Dictionary)

func send_attack(r: Dictionary) -> void:
	r["id"] = new_id()
	r["dev"] = my_id()
	if dm_device() == my_id():
		_attack_ui(r)
	elif _dm_asleep(str(r.get("attack", "attack"))):
		# Nothing can take it there, so its line says "not delivered" (as send_heal_token's), and the player says it.
		var note := "%s save, DC %d" % [str(r.save_ab).to_upper(), int(r.get("dc", 0))] if r.get("save", false) == true and str(r.get("save_ab", "")) != "" else ""
		log_put({"id": str(r.log) if str(r.get("log", "")) != "" and not r.get("again", false) else r.id, "k": "hit", "from": "%s (%s)" % [str(r.get("attack", "")), str(r.get("who", ""))], "to": str(r.get("to", "")), "to_id": str(r.get("to_id", "")),
			"by_dev": my_id(), "dmg": int(r.get("dmg", 0)), "type": str(r.get("type", "")), "note": note, "rolls": r.get("rolls", []), "told": true, "dm_away": true, "at": Time.get_unix_time_from_system()})
	elif dm_device() != "":
		_route(dm_device(), {"t": "attack", "r": r})

# The DM plays from a phone of their own, not the host's, and it's asleep or in another app: what goes there now is lost,
# so the player's told to say it. (A host that's away gets it once it's back.)
func dm_asleep() -> bool:
	return players().any(func(pl): return str(pl.get("id", "")) == dm_device() and pl.get("away", false) == true)

func _dm_asleep(what: String) -> bool:
	if not dm_asleep():
		return false
	say("turn", "The DM is away: tell them about your %s (it's in the history)." % what, 8.0)
	return true

func _attack_ui(r: Dictionary) -> void:
	await _fx_wait(r)
	if not is_inside_tree():
		return
	# "Whenever an enemy starts its turn" in the light: only this device knows an NPC's mood.
	if str(r.get("attack", "")) == "Holy Nimbus" and mood_of(table_token(str(r.get("to_id", "")))) != "hostile":
		return
	# Web, Stinking Cloud, Sleet Storm: a creature saves as its turn starts there, as a player does (_hit_in).
	if r.get("at_turn", false) == true and in_fight() and not Fight.entry(fight, str(r.get("to_id", ""))).is_empty():
		_zone_add(r)
		return
	attack_came.emit(r)
	if is_inside_tree():
		var t: Dictionary = load("res://ui/themes.gd").get_theme(str(ch.get("display", {}).get("theme", "obsidian")) if ch.get("display") is Dictionary else "obsidian")
		load("res://ui/hit_card.gd").player_attack(get_tree(), t, r, self)

# ---------- "each creature that starts its turn there" (data/in_app.json at_turn) ----------
# On the DM's device: the saves of an area that stays, asked as each creature's turn starts in it, turn after turn,
# while its caster holds the spell (their fight entry's conc). Placed on the map, whoever stands in it then counts;
# else the one it was aimed at, once. Kept while the app runs.
var _zones := []  # [{dev, spell, line (the area's in History), area ({}: none), of: {token's id: its message}, conc, held}]

func _zone_add(r: Dictionary) -> void:
	r.erase("at_turn")
	r.erase("fx_wait")
	var dev := str(r.get("dev", ""))
	var spell := str(r.get("attack", ""))
	var e := _zone_line(dev, spell)
	_zones = _zones.filter(func(z): return z.dev != dev or z.spell != spell or z.line == str(e.get("id", "")))  # cast again: the new one
	var at := _zones.filter(func(z): return z.dev == dev and z.spell == spell)
	if at.is_empty():
		at = [{"dev": dev, "spell": spell, "line": str(e.get("id", "")), "area": _zone_shape(e, str(r.get("ed", "2014"))), "of": {}, "conc": r.get("conc", false) == true, "held": _conc_of(dev) == spell.left(40)}]
		_zones.append(at[0])
	at[0].of[str(r.get("to_id", ""))] = r
	say("save", "%s: %s saves as its turn starts, if it's still in it." % [spell, ", ".join(at[0].of.values().map(func(x): return str(x.get("to", ""))))], 6.0)

# The last area this player placed with that spell: its line in the history, and its shape on the map ({}: none).
func _zone_line(dev: String, spell: String) -> Dictionary:
	var e := {}
	for x in combat_log:
		if x is Dictionary and str(x.get("k", "")) == "area" and str(x.get("name", "")) == spell and str(x.get("dev", "")) == dev:
			e = x
	return e

func _zone_shape(e: Dictionary, ed: String) -> Dictionary:
	if e.is_empty():
		return {}
	var Area = load("res://core/area.gd")
	return Area.walled(Area.from_entry(e), Walls.sight_walls(host_rec(), "burst"), grid_feet(), Vector2(float(e.fc), float(e.fr)) if e.has("fc") and e.has("fr") else null, false, Area.goes_round(load("res://core/srd_spells.gd").find(str(e.get("name", "")), ed)))

# whole: "completely within the cloud", every square of a big one (2014's Stinking Cloud; 2024: "starts its turn in").
func _in_zone(tk: Dictionary, a: Dictionary, whole := false) -> bool:
	if whole and tk.has("c"):
		var n := Monsters.squares(Monsters.token_size(tk))
		return load("res://core/area.gd").in_area(range(n * n).map(func(i): return {"c": int(tk.c) + i % n, "r": int(tk.r) + i / n}), a, grid_feet(), func(_x): return 1).size() == n * n
	return not load("res://core/area.gd").in_area([tk], a, grid_feet(), func(x): return Monsters.squares(Monsters.token_size(x))).is_empty()

func _wholly(spell: String, r: Dictionary) -> bool:
	return spell == "Stinking Cloud" and str(r.get("ed", "2014")) == "2014"

func _conc_of(dev: String) -> String:
	for x in fight.get("list", []):
		if str(x.get("dev", "")) == dev:
			return str(x.get("conc", ""))
	return ""

# Their lines in History, each while its caster holds the spell: cast where nobody stood, or before this app was closed
# and opened again. The line has what it asks ("zone": ui/sheet.gd _send_area; an older app's caster sends none).
func _zones_back() -> Array:
	var out := []
	for x in fight.get("list", []) if in_fight() else []:
		var e := _zone_line(str(x.dev), str(x.get("conc", ""))) if str(x.get("dev", "")) != "" and str(x.get("conc", "")) != "" else {}
		if e.get("zone") is Dictionary and e.get("over", false) != true and e.get("undone", false) != true and str(e.zone.get("map", "")) == shared_file:
			out.append(e)
	return out

# Its caster's device: it's over (or back, by an Undo), so a later casting that isn't placed doesn't bring it back.
func _zone_over(spell: String, over: bool) -> void:
	var e := _zone_line(my_id(), spell) if spell != "" else {}
	if (e.has("zone") or e.has("veil") or e.has("stays")) and (e.get("over", false) == true) != over:
		log_put({"id": str(e.id), "over": over})
	elif over and e.is_empty() and Veils.kind(spell) != "" and host_rec().get("veils") is Array:  # its line has left the history
		veil_off("", Veils.kind(spell))

# ---------- Darkness, Fog Cloud and Silence on the map (core/veils.gd) ----------

# The host: a cast's line in History (ui/sheet.gd _send_area) puts one on the map, and takes it off when it's over.
func _veil_line(e: Dictionary) -> void:
	if role != "host" or as_dev != "" or not (e.get("veil") is Dictionary):
		return
	if Veils.over(e):
		_veil_drop(func(v): return str(v.id) == str(e.id))
	elif str(e.veil.get("map", "")) == shared_file and not host_rec().is_empty() and Veils.put(host_rec(), Veils.from_line(e)):
		_veils_sent(host_rec())

# A creature's goes with it, and with its concentration in the fight it was cast in; and comes back when that does, by an
# Undo on the same turn (conc_put). The host's to watch, whoever is the DM.
var _veil_at := 0

func _veil_tick(now: int) -> void:
	if role != "host" or as_dev != "" or now - _veil_at < 500:
		return
	_veil_at = now
	_fought = _fought or in_fight()
	for v in Veils.of(host_rec()).duplicate():
		if str(v.get("mon", "")) != "" and not _veil_held(v, str(v.id)):
			if log_entry(str(v.id)).is_empty():
				_veil_drop(func(x): return str(x.id) == str(v.id))
			else:
				log_put({"id": str(v.id), "over": true})
	if in_fight():
		for e in combat_log.slice(-40):
			if e.get("veil") is Dictionary and e.veil.get("conc", false) == true and e.get("over", false) == true and str(e.veil.get("map", "")) == shared_file and _veil_held(e.veil, str(e.id)):
				log_put({"id": str(e.id), "over": false})

var _fought := false  # a fight ran here since this table was hosted

# v: one on the map, or a line's; id: the line's. Its creature is up, this is its newest casting of the spell (cast again,
# "the spell ends": the review, 2026-12-29), and it still concentrates on it: in the fight that runs, in one that waits
# (the party split: it stands still), or in one saved here that nobody has picked up yet (the app was closed in it).
func _veil_held(v: Dictionary, id: String) -> bool:
	var mon := str(v.get("mon", ""))
	var tk := table_token(mon)
	if tk.is_empty() or (tk.has("hp") and int(tk.hp) <= 0):
		return false
	for i in range(combat_log.size() - 1, -1, -1):
		var e = combat_log[i]
		# (One the DM took back isn't an "area" line any more: ui/dm_cast.gd.)
		if e is Dictionary and e.get("veil") is Dictionary and str(e.get("k", "")) == "area" and str(e.veil.get("mon", "")) == mon and str(e.veil.get("k", "")) == str(v.k) and e.get("undone", false) != true:
			if str(e.get("id", "")) != id:
				return false
			break
	if v.get("conc", false) != true:
		return true
	var fights: Array = ([fight] if in_fight() else []) + held
	var s = _fight_offers.get(shared_file)
	if s is Dictionary:
		fights += [s.get("fight")] + U.ag(s, "held")
	elif not _fought and not is_dm_profile(ch):
		return true  # the DM is a guest here: a saved fight is on their device, and they may be about to pick it up
	return fights.any(func(f): return f is Dictionary and Veils.kind(str(Fight.entry(f, mon).get("mconc", ""))) == str(v.k))

# On whichever map it lies: the table may be on another by now.
func _veil_drop(gone: Callable) -> void:
	for r in ch.get("maps", []):
		if r is Dictionary and Veils.drop(r, gone):
			_veils_sent(r)

func _veils_sent(rec: Dictionary) -> void:
	MP.touch(rec)
	_saved()
	walls_changed(rec)
	map_changed.emit()

# Off the map: the DM's (id), or my own last one of a kind, whose line has left the history. The line is marked, so an
# Undo on the caster's sheet doesn't bring back what the DM took away.
func veil_off(id: String, k := "") -> void:
	if role == "guest":
		_queue(_out, {"t": "veil_off", "id": id, "k": k})
	elif role == "host":
		_veil_gone(my_id(), is_dm(), id, k)

func _veil_gone(dev: String, dm: bool, id: String, k: String) -> void:
	if id != "" and dm:
		if not log_entry(id).is_empty():
			log_put({"id": id, "cleared": true})
		_veil_drop(func(v): return str(v.id) == id)
	elif id == "" and k != "":
		_veil_drop(func(v): return str(v.by) == dev and str(v.k) == k)

# A token entirely inside a Silence.
func hushed(id: String) -> bool:
	if id == "" or Veils.of(host_rec()).is_empty():
		return false
	var tk := table_token(id)
	return not tk.is_empty() and Veils.hushed(host_rec(), table_tokens(), tk)

# This player's own: kept on their sheet (state.hushed), where Deafened, thunder and casting read it (core/play.gd
# conditions, after_defenses; core/effects.gd no_casting).
func _hush_tick() -> void:
	if ch.is_empty() or is_dm_profile(ch):
		return
	var on: bool = U.dg(ch, "state").get("hushed", false) == true
	if not on and Veils.of(host_rec()).is_empty():
		return
	var me := {}
	for tk in table_tokens() if role != "" and map_here() else []:
		if tk is Dictionary and not tk.has("of") and (tk.get("me", false) or str(tk.get("owner", "")) == my_id()):
			me = tk
	var now := Veils.hushed(host_rec(), table_tokens(), me)
	if now == on:
		return
	var st: Dictionary = load("res://core/play.gd")._state(ch)
	if now:
		st["hushed"] = true
	else:
		st.erase("hushed")
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
	if role != "":
		say("cond", "You're inside a Silence: Deafened, immune to thunder, and no spell with words." if now else "You're out of the Silence.", 6)

# What it asks, as its caster's own message has it.
func _zone_ask(e: Dictionary) -> Dictionary:
	var r: Dictionary = (e.zone as Dictionary).merged({"who": str(e.get("who", "")), "attack": str(e.name), "dmg": 0, "type": "", "magic": true, "save_only": true}, true)
	r.erase("map")
	return r

# Asked for this turn already, by this line (kept with the fight): the hit's id, "" for not.
func _zone_asked(id: String, line: String) -> String:
	var hits: Array = U.ag(U.dg(dids(), "%s|zone|%s|%s" % [_turn_key(), id, line]), "hits")
	return str(hits[0]) if hits.size() else ""

# A creature's turn starts: its save against each that lies where it stands.
func _zones_turn(id: String) -> void:
	for e in _zones_back():
		if not _zones.any(func(z): return z.line == str(e.id)):
			_zones.append({"dev": str(e.dev), "spell": str(e.name), "line": str(e.id), "area": _zone_shape(e, str(e.zone.get("ed", "2014"))), "of": {}, "conc": true, "held": true, "ask": _zone_ask(e)})
	for z in _zones.duplicate():
		var now := _conc_of(z.dev)
		if now == str(z.spell).left(40):
			z.held = true
		elif z.held or (z.conc and now != ""):
			_zones.erase(z)  # their concentration ended
			continue
		var tk := table_token(id)
		var r: Dictionary = z.of.get(id, {})
		if (z.area as Dictionary).is_empty():
			z.of.erase(id)
		elif not tk.is_empty() and not _in_zone(tk, z.area, _wholly(str(z.spell), r if not r.is_empty() else (z.of.values()[0] if z.of.size() else U.dg(z, "ask")))):
			continue
		elif r.is_empty():  # come in since
			r = (z.of.values()[0] if z.of.size() else z.ask.merged({"dev": z.dev, "save": true, "crit": false, "nofx": true}) as Dictionary).merged({"to_id": id, "to": str(tk.get("name", ""))}, true)
			r.erase("at_turn")
			r.erase("seen")
			r["unseen"] = tk.get("hide", false) == true
		if r.is_empty() or tk.is_empty() or (tk.has("hp") and int(tk.hp) <= 0):
			continue
		var fe := Fight.entry(fight, id)
		if r.get("cond") is Array and r.cond.size() and r.cond.all(func(c): return (c == "Prone" and not Fight._cond_of(fe, c).is_empty()) or Fight.held_from(fe, str(c), str(z.spell))) and (conc_of(id) == "" or not (r.has("breaks") or r.has("conc_dc"))):
			continue  # caught in it already (Web); Restrained by something else, it saves all the same
		if str(z.line) != "":
			if _zone_asked(id, z.line) != "":
				continue  # (this app was opened again on this very turn)
			due_did("%s|zone|%s|%s" % [_turn_key(), id, z.line], {"t": "asked", "hits": ["card"]})
		_attack_ui(r.merged({"id": new_id()}, true))

# The DM: a token on the table's map loses n hit points (n < 0 gives them back), whatever screen is
# open (the review, 2026-12-07: a player's damage was lost when the DM's map wasn't showing). The
# maps on screen hold the same token, and redraw on map_changed. Logged as a hit; a monster at 0 HP
# is down (nobody aims at it, it aims at nobody). Returns {name, art, was, hp, hp_max}, or {}.
# A monster down at 0 HP: nobody attacks it and it attacks nobody. Who aimed at whom is kept on it
# (aims_was), so coming back up (an Undo, "Stays up at 1", healing) puts the arrows back.
static func drop_aims(toks: Array, tk: Dictionary) -> void:
	var id := str(tk.get("id", ""))
	var at := []
	for x in toks:
		if x is Dictionary and id != "" and str(x.get("target", "")) == id:
			at.append(str(x.get("id", "")))
			x["target"] = ""
	tk["aims_was"] = {"own": str(tk.get("target", "")), "at": at}
	tk["target"] = ""

# At Fight!: a token still aiming at someone who isn't in the fight (a player who didn't come
# tonight, aimed at last session) aims at nobody (the review, 2026-12-09: the Goblin's "Target: Eri").
# True when one was cleared.
func _clear_absent_aims() -> bool:
	var here := _busy_ids()  # in this fight or a waiting one (the party split)
	var changed := false
	for tk in host_rec().get("tokens", []):
		if tk is Dictionary and str(tk.get("target", "")) != "" and not here.has(str(tk.target)):
			tk["target"] = ""
			changed = true
	return changed

# A token aimed at one now fighting in another room's fight (the player walked from one fight
# into the other): the arrow goes (the downside of 2026-12-13: the monster's old dot stayed on
# them until the DM picked again).
func _clear_split_aims() -> bool:
	if held.is_empty() or not in_fight():
		return false
	var changed := false
	for tk in host_rec().get("tokens", []):
		if tk is Dictionary and str(tk.get("target", "")) != "" and elsewhere_ids(str(tk.get("id", ""))).has(str(tk.target)):
			tk["target"] = ""
			changed = true
	return changed

# Back up from 0 HP: the arrows it had (its own, and those at it) come back, unless one was aimed
# elsewhere since or its token has gone.
static func restore_aims(toks: Array, tk: Dictionary) -> void:
	var was = tk.get("aims_was")
	tk.erase("aims_was")
	if not (was is Dictionary) or int(tk.get("hp", 0)) <= 0:
		return
	var id := str(tk.get("id", ""))
	var by_id := {}
	for x in toks:
		if x is Dictionary:
			by_id[str(x.get("id", ""))] = x
	var own := str(was.get("own", ""))
	if own != "" and own != id and str(tk.get("target", "")) == "" and by_id.has(own):
		tk["target"] = own
	for a in was.get("at", []):
		var x = by_id.get(str(a))
		if x is Dictionary and x != tk and str(x.get("target", "")) == "":
			x["target"] = id

# log_id: the DM's damage card's own history line (ui/hit_card.gd _dm_log), which it keeps up to
# date as the DM changes the call, instead of a line per change; then only "down" is logged here. That card
# rolls a zombie's Undead Fortitude too; without a card (Hellish Rebuke, the wizard) it's rolled here.
# secret: the players weren't told of it (core/channel.gd records), or don't see it: what hurts it, and that it falls, is
# the DM's to say.
# wakes: false when that hit is older than its sleep (the DM changed the damage of a hit from before it), or when it
# loses hit points and takes no damage (an infernal wound): no concentration save either.
func hurt_token(id: String, n: int, why := "", type := "", log_id := "", secret := false, by := "", wakes := true) -> Dictionary:
	if id == "" or n == 0 or not is_dm():
		return {}
	var toks := table_tokens()
	for tk in toks:
		if not (tk is Dictionary) or str(tk.get("id", "")) != id:
			continue
		var mx := int(tk.get("hp_max", load("res://core/monsters.gd").of(tk).get("hp", 1)))
		tk["hp_max"] = mx
		var was := int(tk.get("hp", mx))
		tk["hp"] = clampi(was - n, 0, mx)
		var monster: bool = not tk.get("me", false) and str(tk.get("owner", "")) == ""
		# The hit that dropped it was a miss, or is undone: it never burst.
		if was <= 0 and int(tk.hp) > 0 and monster and (why == "Undo" or (log_id != "" and str(log_entry(log_id).get("k", "")) == "hit")):
			load("res://ui/turn_due.gd").burst_back(self, id)
		var bare := log_id == "" and n > 0 and why != "Undo"
		var now := Time.get_unix_time_from_system()
		var fx := log_id if not bare else new_id() if by == "" else "%s:%d" % [id, int(now * 1000)]  # its line, and what it sets off: for its Undo (ui/turn_due.gd undo)
		if n < 0 and (log_id != "" or why == "Undo"):
			_asleep_again(id, -n, log_id)
		var M = load("res://core/monsters.gd")
		var fort := {}
		if log_id == "" and n > 0 and M.fort_rolls(M.of(tk), was, n, type, false):
			var kept: Array = load("res://core/save_edge.gd").staggered_d20(self, id, randi_range(1, 20))
			var got: Dictionary = M.fort_save(M.of(tk), n, int(kept[0]), load("res://core/save_edge.gd").bane_d4(self, id), load("res://core/save_edge.gd").tired_at(self, id))
			fort = {"fort": "Undead Fortitude: it stays up" if got.up else "Undead Fortitude fails",
				"rolls": [load("res://ui/combat_log.gd").roll("Undead Fortitude, CON save", str(got.dice) + ((", " + str(kept[1])) if str(kept[1]) != "" else ""), "DC %d" % int(got.dc), false, true)]}
			if got.up:
				tk["hp"] = 1
		elif bare and HitBack.holds(M.of(tk), was, n) and not HitBack.tough_used(tk):
			fort = {"fort": "Relentless: it stays up", "tough": true}
			tk["hp"] = 1
			tk["day"] = HitBack.day_with(tk, true)
		if n > 0 and why != "Undo" and wakes:
			wake(id, was - int(tk.hp), fx)  # (what it lost, not all the dice said: its Undo gives back no more)
		if log_id != "":
			pass  # the card keeps its own line
		elif n > 0:
			var e := {"k": "hit", "from": why, "to": str(tk.get("name", "")), "art": str(tk.get("art", "")), "taken": was - int(tk.hp), "type": type, "hp": int(tk.hp), "hp_max": mx, "monster": monster, "at": now}
			e.merge(fort)
			e.erase("tough")
			if secret:
				e["dm_only"] = true
			if by != "":
				e["by_dev"] = by  # a player's reaction (Hellish Rebuke): Dark One's Blessing, the rewards
			if fx != "":
				e["id"] = fx  # its down line's too, below
			log_put(e)
		else:
			log_put({"k": "fight", "text": "%s gets %d HP back (%s)" % [str(tk.get("name", "")), int(tk.hp) - was, why], "hp": int(tk.hp), "hp_max": mx, "at": now}.merged({"dm_only": true} if secret else {}))
		if was > 0 and int(tk.hp) == 0 and monster:
			drop_aims(toks, tk)
			log_put({"id": (fx + ":down") if fx != "" else "", "k": "down", "who": str(tk.get("name", "")), "art": str(tk.get("art", "")), "undone": false, "at": now}.merged({"dm_only": true} if secret else {"tid": id}).merged({"friend": true} if _friend(tk) else {}))
		elif was <= 0 and int(tk.hp) > 0 and monster:
			restore_aims(toks, tk)
			if log_id != "" and not log_entry(log_id + ":down").is_empty():
				log_put({"id": log_id + ":down", "undone": true})
		if role == "host":
			_saved()
			_send_tokens()
		elif role == "guest":
			dm_tokens(shared_file, toks)
		map_changed.emit()
		if bare:
			if wakes:
				conc_hurt(id, n)
			if averse_to(M.of(tk), type):
				averse(id, true, fx)
			if TurnHarm.stops(M.of(tk), type):
				no_regen(id, true, fx)
		return {"fx": fx, "name": str(tk.get("name", "")), "art": str(tk.get("art", "")), "was": was, "hp": int(tk.hp), "hp_max": mx, "fort": str(fort.get("fort", "")), "tough": fort.has("tough")}
	return {}

# A troll's Regeneration (both years): "If the troll takes acid or fire damage, this trait doesn't function at the start
# of the troll's next turn." Kept as averse's is, for the DM (core/turn_due.gd reads it).
func no_regen(id: String, on: bool, uid := "") -> void:
	if in_fight() and not Fight.entry(fight, id).is_empty():
		fight_op({"op": "cond", "id": id, "n": TurnDue.NO_REGEN, "on": on, "left": (2 if str(fight.get("cur", "")) == id else 1) if on else -1, "secret": true, "uid": uid})

# ---------- what happens by itself as a turn starts or ends (core/turn_harm.gd, core/turn_due.gd) ----------

# rec goes on that one's fight entry: Burning, swallowed. uid: the hit that did it (its Undo takes it off again), by: the
# monster's token.
func harm_put(id: String, rec: Dictionary, uid := "", by := {}) -> void:
	if in_fight() and id != "" and not rec.is_empty():
		fight_op({"op": "harm", "id": id, "on": true, "rec": rec.merged({"uid": uid, "from_id": str(by.get("id", "")), "from": str(by.get("name", ""))}, true)})

# Off again: by its word ("Burning"), by the hit that put it on, or both.
func harm_off(id: String, tie: String, uid := "") -> void:
	if in_fight() and id != "":
		fight_op({"op": "harm", "id": id, "on": false, "tie": tie, "uid": uid})

# A line of this turn is done, with what came of it ({t, hits, toks}), or not done after all ({}). On a guest's screen at
# once, before the host has answered: a second tap meanwhile did it twice (the review, 2026-12-25).
var _did_here := {}  # {k: {r, at}}
const DID_WAIT := 10000  # ms: no answer by then, and the line is to do again

func due_did(k: String, r: Dictionary) -> void:
	if role == "guest":
		_did_here[k] = {"r": r, "at": Time.get_ticks_msec(), "had": _did_said(k)}
	fight_op({"op": "did", "k": k, "r": r})

# A condition's record as a done line keeps it, for its Undo (core/fight.gd hold; ui/turn_due.gd _held_op).
func _held_clean(h: Dictionary) -> Dictionary:
	var out := {"n": str(h.get("n", "")).left(20), "left": int(U.num(h.get("left", -1)))}
	for k in ["uid", "again", "since"]:
		out[k] = str(h.get(k, "")).left(100)
	for k in ["wake", "only", "sec", "seen"]:
		if h.get(k, false) == true:
			out[k] = true
	for k in ["by", "src"]:
		if U.dg(h, k).size():
			out[k] = {}
			for x in ["dev", "spell", "id"]:
				if h[k].has(x):
					out[k][x] = str(h[k][x]).left(60)
	if _then_clean(h.get("then")).size():
		out["then"] = _then_clean(h.then)
	if _of_clean(h.get("of")).size():
		out["of"] = _of_clean(h.of)
	return out

# What put it on (core/turn_due.gd cause), as the fight keeps it: History can be cleared, or be full.
static func _of_clean(d) -> Dictionary:
	if not (d is Dictionary) or d.is_empty():
		return {}
	return {"n": str(d.get("n", "")).left(60), "dev": str(d.get("dev", "")).left(40), "magic": d.get("magic", false) == true, "ed": str(d.get("ed", "")).left(4), "hurt": str(d.get("hurt", "")).left(60)}

# What a second failure does (core/monster_saves.gd "then"), as the fight keeps it: its conditions and how long.
static func _then_clean(d) -> Dictionary:
	var conds: Array = U.ag(d, "conds").filter(func(c): return str(c) in load("res://core/monster_saves.gd").CONDS).slice(0, 3) if d is Dictionary else []
	if conds.is_empty():
		return {}
	var left := clampi(int(U.num(d.get("left", -1))), -1, 100)
	return {"conds": conds.map(func(c): return str(c)), "left": left if left != 0 else -1, "wake": d.get("wake", false) == true, "again": d.get("again", false) == true}

# What the host has said of that line: "" for nothing.
func _did_said(k: String) -> String:
	return JSON.stringify(fight.did[k]) if fight.get("did") is Dictionary and fight.did.has(k) else ""

# What's done of what's due: the fight's own, and this device's till the host has it too (what it says of that line has
# changed: a creature that died again already had one, from the first time it burst).
func dids() -> Dictionary:
	var l: Dictionary = fight.did if fight.get("did") is Dictionary else {}
	if _did_here.is_empty():
		return l
	l = l.duplicate()
	for k in _did_here.keys():
		var x: Dictionary = _did_here[k]
		if Time.get_ticks_msec() - int(x.at) > DID_WAIT or _did_said(k) != str(x.get("had", "")):
			_did_here.erase(k)
		elif (x.r as Dictionary).is_empty():
			l.erase(k)
		else:
			l[k] = (x.r as Dictionary).merged({"on": _turn_key()})
	return l

# The same for a button with no line of its own: true when it was just tapped here, and the host hasn't answered.
var _tapped := {}

func tapped(k: String) -> bool:
	var again: bool = role == "guest" and Time.get_ticks_msec() - int(_tapped.get(k, -DID_WAIT)) < DID_WAIT
	_tapped[k] = Time.get_ticks_msec()
	return again

# This device's player takes what a turn does to them (Burning): their own dice, a line in the history as a monster's
# hit has. Its id.
func turn_harm(h: Dictionary, n: int, parts := []) -> String:
	var from := str(h.get("from", ""))
	var x := {"id": new_id(), "to_dev": my_id(), "to": char_name(ch), "from": from if from != "" else str(h.name), "from_id": str(h.get("from_id", "")), "art": str(table_token(str(h.get("from_id", ""))).get("art", "")),
		"attack": str(h.name) if from != "" else "", "dmg": n, "type": str(h.get("type", "")), "parts": parts, "is_save": true, "lost": str(h.get("type", "")) == ""}
	if str(h.get("ab", "")) != "":  # a Wall of Thorns: the save first, on the card
		x.erase("is_save")
		x.merge({"save_ab": str(h.ab), "dc": int(h.dc), "half": h.get("half", false) == true, "ask": true, "save_only": false, "hide_dc": h.get("hide_dc", false) == true, "ed": str(h.get("ed", "")), "magic": true})
	log_put(x.merged({"k": "hit", "at": Time.get_unix_time_from_system()}))
	_hit_in(x)
	return str(x.id)

# The host, with every fight sent: what no longer holds. A poison that's over, a toad that's dead; a troll that's up again isn't "dead".
func _harm_tidy() -> void:
	for f in [fight] + held:
		if f is Dictionary and int(f.get("round", 0)) > 0:
			var up: Dictionary = Fight.entry(f, str(f.get("cur", "")))
			if not up.is_empty():
				TurnDue.begins(self, f, up)
		for e in f.get("list", []) if f is Dictionary else []:
			var own: Dictionary = table_token(str(e.get("id", "")))
			var alive: bool = not own.is_empty() and int(own.get("hp", 1)) > 0  # (no token: another map is on screen, and it's as dead as it was)
			if e.get("slain", false) == true and alive:
				e.erase("slain")
			if f.get("did") is Dictionary and f.did.get("burst|" + str(e.get("id", ""))) is Dictionary and alive:
				f.did["burst|" + str(e.id)]["up"] = true  # up again: the next time it dies, it bursts again (core/turn_due.gd bursts)
			var all := []
			for r in TurnHarm.of(e):
				all.append_array(TurnHarm.all_of(r))
			for r in all:
				var by := str(r.get("from_id", ""))
				var tk: Dictionary = table_token(by)
				var gone: bool = r.get("held", false) == true and not Fight.holds_of(e, str(r.tie)).any(func(h): return str(h.get("uid", "")) == str(r.get("uid", "")))
				if str(r.tie) in ["Swallowed", "Engulfed", "Attached"] and by != "":
					gone = Fight.entry(f, by).is_empty() or (tk.has("hp") and int(tk.hp) <= 0 and not TurnDue.clings(self, by))
				if gone:
					TurnHarm.off(e, str(r.tie), str(r.get("uid", "")))
					_harm_over(f, e, r)

# What came with it goes too: Blinded and Restrained inside a toad (each only as that hit's own).
func _harm_over(f: Dictionary, e: Dictionary, r: Dictionary) -> void:
	if str(r.tie) in TurnHarm.OWN and (str(r.tie) == "Attached" or not str(r.tie) in TurnHarm.words(e)):
		var sec := TurnDue.unseen(self, str(e.id))
		_fight_log("%s: %s off." % [line_name(e, sec), str(r.tie)], sec)
	if not str(r.tie) in ["Swallowed", "Engulfed"] or str(r.get("uid", "")) == "":
		return
	for c in ["Blinded", "Restrained"]:
		if not Fight.holds_of(e, c).any(func(h): return str(h.get("uid", "")) == str(r.uid)):
			continue
		if not Fight.hold_off(e, c, func(h): return str(h.get("uid", "")) == str(r.uid)):
			Fight.set_cond(f, str(e.id), c, false)
			if str(e.get("dev", "")) != "":
				_route(str(e.dev), {"t": "fight_cond", "n": c, "on": false, "undo": true})

# A grapple's over, whatever ended it (freed: its holds, core/fight.gd hold): what that hit brought with it goes too, "restrained
# until this grapple ends". Only that hit's own: a Web's Restrained stays.
func _grip_over(e: Dictionary, freed: Array) -> void:
	for h in freed.filter(func(x): return str(x.get("uid", "")) != ""):
		for n in e.conds.map(func(c): return str(c.n)).filter(func(c): return c != "Prone" and c != "Grappled"):
			if Fight.holds_of(e, n).any(func(x): return str(x.get("uid", "")) == str(h.uid)):
				_fight_apply_one(dm_device(), {"op": "cond", "id": str(e.id), "n": n, "on": false, "undo": true, "uid": str(h.uid)})

# An NPC the DM made friendly: no "hostile creature", no "enemy" (Dark One's Blessing).
func _friend(tk: Dictionary) -> bool:
	return mood_of(tk) == "friendly"

# A monster is hostile, an NPC as the DM made them.
func mood_of(tk: Dictionary) -> String:
	return str(load("res://core/map_prep.gd").npc(host_rec(), str(tk.npc)).get("mood", "hostile")) if str(tk.get("npc", "")) != "" else "hostile"

# A flesh golem's Aversion to Fire (both years): "If the golem takes fire damage, it has disadvantage on attack rolls
# and ability checks until the end of its next turn." On its fight entry, for the DM (core/attack_mode.gd reads it).
const AVERSE := "Aversion to Fire"

func averse(id: String, on: bool, uid := "") -> void:
	if in_fight() and not Fight.entry(fight, id).is_empty():
		fight_op({"op": "cond", "id": id, "n": AVERSE, "on": on, "left": (2 if str(fight.get("cur", "")) == id else 1) if on else -1, "secret": true, "uid": uid})

# (2014 calls it "Aversion of Fire".)
static func averse_to(st: Dictionary, type: String) -> bool:
	return type.to_lower().contains("fire") and ["Aversion of Fire", AVERSE].any(func(n): return load("res://core/monsters.gd").has_trait(st, n))

# The DM sets a monster's own counts on the table's map (lr: Legendary Resistance used today; lair:
# in its lair), for every device. 0 and false are kept as such here, so a guest DM's change is sent.
func token_put(id: String, fields: Dictionary) -> void:
	if id == "" or not is_dm():
		return
	var toks := table_tokens()
	for tk in toks:
		if tk is Dictionary and str(tk.get("id", "")) == id:
			for k in fields:
				if k in ["lr", "lair", "body", "hp_max", "day", "keeps"]:
					tk[k] = fields[k]
			_tokens_put(toks)
			return

func _tokens_put(toks: Array) -> void:
	if role == "host":
		_saved()
		_send_tokens()
	elif role == "guest":
		dm_tokens(shared_file, toks)
	map_changed.emit()

# ---------- dead enemies (core/bodies.gd): the DM's device says when a skull becomes a loot bag ----------

var _fell := {}  # token id → {key: the turn it fell on, at: when, done: said once}
var _body_at := 0
var _body_file := "?"  # the map it last looked at

func _body_tick(now: int, every := 500) -> void:
	if now - _body_at < every or not is_dm():
		return
	_body_at = now
	# A map that has just come up: its bodies from before (an older fight, a corpse the DM put there)
	# stay as they are; only those of the fight going on count.
	var fresh := _body_file != shared_file
	_body_file = shared_file
	if fresh:
		_fell.clear()
	var toks := table_tokens()
	if not toks.any(func(tk): return tk is Dictionary and (tk.has("body") or Bodies.fallen(tk))):
		_fell.clear()
		return
	var key := _turn_key()
	var want := Bodies.way()
	var seen := Bodies.players_see()
	var put := {}
	for tk in toks:
		if not (tk is Dictionary) or not Bodies.is_foe(tk) or str(tk.get("id", "")) == "":
			continue
		var id := str(tk.id)
		var body := str(tk.get("body", ""))
		if not Bodies.fallen(tk) or TurnDue.clings(self, id):  # (a troll at 0 isn't dead yet)
			_fell.erase(id)
			if Bodies.fallen(tk):
				continue
		elif body == "" and not _fell.has(id):
			_fell[id] = {"key": key, "at": now, "done": fresh and not _in_a_fight(id)}
		var f: Dictionary = _fell.get(id, {})
		var moved: bool = not f.is_empty() and (str(f.key) != key or (key == "" and now - int(f.at) >= Bodies.WAIT_MS))
		if body == "" and f.get("done", false):
			continue  # said already: a host on an older build doesn't keep it
		var to = Bodies.next(tk, moved, want, seen, _loot_state(id) if want == "bag" and body != "" else "")
		if to == null:
			continue
		put[id] = to
		if not f.is_empty():
			f.done = str(to) != ""
	bodies_put(put)

func _in_a_fight(id: String) -> bool:
	return ([fight] + held).any(func(f): return f is Dictionary and not Fight.entry(f, id).is_empty())

# The DM changed the setting (the map's View menu): it counts for every body on the map, old ones too.
func bodies_again() -> void:
	for id in _fell:
		_fell[id].done = false

# How far the rewards of the fight it fell in are: "" (none), "waiting" (not given out yet), "sharing"
# (the players are taking turns at the loot) or "done". A few seconds' grace: the claim starts just after they're given out.
func _loot_state(id: String) -> String:
	if _in_a_fight(id):
		return ""  # still going: an older fight it lived through says nothing of this one
	var list := rewards()
	for i in range(list.size() - 1, -1, -1):
		var r = list[i]
		if not (r is Dictionary) or not r.get("foes", []).any(func(fo): return str(fo.get("id", "")) == id and Rewards.left_gear(fo)):
			continue
		if not r.get("given", false):
			return "waiting"
		if (str(claim.get("rid", "")) == str(r.id) and claim.get("on", false)) or Time.get_unix_time_from_system() - float(r.get("given_at", 0)) < 5.0:
			return "sharing"
		return "done"
	return ""

# The DM says how these bodies are drawn, on every device: {token id: its "body" (core/bodies.gd)}.
func bodies_put(put: Dictionary) -> void:
	if put.is_empty() or not is_dm():
		return
	var toks := table_tokens()
	for tk in toks:
		if tk is Dictionary and put.has(str(tk.get("id", ""))):
			tk["body"] = str(put[str(tk.id)])  # "" is kept, so a guest DM's change is sent
	_tokens_said()

# The DM takes these tokens off the table's map (enemies that fled): [[its place in the list, the token]],
# for tokens_back (the End's Undo).
func tokens_off(ids: Array) -> Array:
	var out := []
	if not is_dm() or ids.is_empty():
		return out
	var toks := table_tokens()
	for i in range(toks.size() - 1, -1, -1):
		if toks[i] is Dictionary and str(toks[i].get("id", "")) in ids and Bodies.is_foe(toks[i]):
			out.push_front([i, toks[i]])
			toks.remove_at(i)
	if out.size():
		_tokens_said()
	return out

func tokens_back(list: Array) -> void:
	if not is_dm() or list.is_empty():
		return
	var toks := table_tokens()
	for x in list:
		if not toks.any(func(tk): return tk is Dictionary and str(tk.get("id", "")) == str(x[1].get("id", ""))):
			toks.insert(mini(int(x[0]), toks.size()), x[1])
	_tokens_said()

# The tokens of enemies that fled, kept in the fight's rewards ("off": [place, token, map]) so the DM can
# bring one back after the End's Undo has gone (ui/rewards_log.gd). Called when they go, and when the
# rewards are made (a DM who isn't the host has those a moment later).
var _fled := {}
func fled_keep(off := []) -> void:
	for x in off:
		_fled[str(x[1].get("id", ""))] = [x[0], x[1], shared_file]
	if _fled.is_empty():
		return
	for r in rewards_open():
		for fo in r.get("foes", []):
			if _fled.has(str(fo.get("id", ""))) and str(fo.get("fate", "")) == "fled":
				fo["off"] = _fled[str(fo.id)]
				_fled.erase(str(fo.id))
	_saved()

# One that fled can come back: the map it left is up, and it isn't there already (the End's Undo).
func fled_here(fo: Dictionary) -> bool:
	var off = fo.get("off")
	return off is Array and off.size() == 3 and str(off[2]) == shared_file and table_token(str(fo.get("id", ""))).is_empty()

func fled_back(fo: Dictionary) -> void:
	if fled_here(fo):
		tokens_back([fo.off])
	if not table_token(str(fo.get("id", ""))).is_empty():
		fo.erase("off")

# A fight's rewards thrown away: its loot bags go too.
func reward_drop(r: Dictionary) -> void:
	rewards().erase(r)
	var put := {}
	for fo in r.get("foes", []):
		var tk := table_token(str(fo.get("id", "")))
		if Bodies.fallen(tk) and str(tk.get("body", "")) in ["bag", "open"]:
			put[str(fo.id)] = "shared"
	bodies_put(put)
	reward_changed()

# The DM's change to the table's tokens, to everyone.
func _tokens_said() -> void:
	if role == "host":
		_saved()
		_send_tokens()
	elif role == "guest":
		dm_tokens(shared_file, table_tokens())
	map_changed.emit()

# A token on the table's map, by id, or {}.
func table_token(id: String) -> Dictionary:
	for tk in table_tokens():
		if tk is Dictionary and id != "" and str(tk.get("id", "")) == id:
			return tk
	return {}

# Damage ends Sleep on whoever takes it (SRD 5.1 and 5.2; Duet's night list, 2026-12-24): the conditions a
# spell put on it that say so (data/in_app.json "wake") come off. Kept with the damage that did it, hit by hit,
# so that taking it all back ("It misses", Undo) puts them on again, and a hit made smaller, or one of two
# taken back, doesn't (the review, 2026-12-24).
var _woken := {}  # creature → {conds: [{n, left, by, spell}], hits: {hit's line: damage still on it}, fight, round, at}
var _my_woke := {}  # the same for this device's own character

func _woke_rec(conds: Array, before: Dictionary) -> Dictionary:
	var now := Time.get_ticks_msec()
	# (A guest DM's fight says they're asleep until the host's answer comes: a second hit in that moment.)
	var hits: Dictionary = before.hits if not before.is_empty() and now - int(before.at) < 2000 else {}
	return {"conds": conds, "hits": hits, "fight": str(fight.get("id", "")), "round": int(fight.get("round", 0)), "at": now}

# Whether damage would end something on it now, or have it save again.
func naps(id: String) -> bool:
	var e: Dictionary = Fight.entry(fight, id) if in_fight() else {}
	return e.get("conds", []).any(func(c): return Fight.holds_of(e, str(c.n)).any(func(x): return x.get("wake", false) == true)) or TurnDue.hurting(self, e).size() > 0

# Not what this same swing put on: a rogue's Knock Out (ui/after_hit.gd _turn, its line's id and a k) comes "immediately after
# the attack's damage is dealt", and that's all its dice, a smite's or a gift's that come after it too (Duet, 2027-01-02, M3).
func _same_swing(key: String, uid: String) -> bool:
	var A = load("res://ui/after_hit.gd")
	return key != "" and uid.ends_with("k") and A.swing(uid.trim_suffix("k")) == A.swing(key)

func wake(id: String, n := 0, key := "") -> Array:
	var off := []
	if in_fight():
		var e: Dictionary = load("res://core/fight.gd").entry(fight, id)
		for c in e.get("conds", []):
			for h in Fight.holds_of(e, str(c.n)).filter(func(x): return x.get("wake", false) == true and not _same_swing(key, str(x.get("uid", "")))).slice(0, 1):
				var by: Dictionary = h.by if h.get("by") is Dictionary else {}
				off.append({"n": str(c.n), "uid": str(h.get("uid", "")), "left": int(h.get("left", -1)), "by": str(by.get("dev", "")), "spell": str(by.get("spell", "")), "sec": c.get("sec", false) == true, "seen": c.get("seen", false) == true, "again": str(h.get("again", "")), "since": str(h.get("since", "")), "then": U.dg(h, "then"), "only": h.get("only", false) == true, "of": U.dg(h, "of")})
	if off.size():
		_woken[id] = _woke_rec(off, _woken.get(id, {}))
	for c in off:
		fight_op({"op": "cond", "id": id, "n": c.n, "on": false, "wake": true})  # (only what damage ends)
	if _woken.has(id):
		_woken[id].hits[key] = int(_woken[id].hits.get(key, 0)) + n
	# "Each time it takes damage" it saves again (Hideous Laughter, Dominate Person): a line for the DM (core/turn_due.gd
	# _hurts), one for each hit, the same one when the DM counts that hit again, whether the spell is still on it or not.
	var had: Array = _hurt_by.keys().filter(func(x): return str(x).begins_with("hurt|%s|%s|" % [id, key]))
	for k in had:
		_hurt_by[k] += n
	for uid in TurnDue.hurting(self, Fight.entry(fight, id)) if in_fight() and had.is_empty() else []:
		var open: Array = _hurt_hand(id).filter(func(x): return str(x).ends_with("|" + uid)) if key == "" else []
		var k: String = open[0] if open.size() else "hurt|%s|%s|%s" % [id, key if key != "" else "hand" + new_id(), uid]
		_hurt_by[k] = int(_hurt_by.get(k, 0)) + n
		if open.is_empty():
			due_did(k, {"t": TurnDue.HURT})
	return off

var _hurt_by := {}  # each of those lines → what that hit took

# Damage the DM typed (ui/dm_card.gd set_hp) has no hit to go by: more of it on the same turn is the same line's, till
# its save is rolled.
func _hurt_hand(id: String) -> Array:
	var l := dids()
	return l.keys().filter(func(x): return str(x).begins_with("hurt|%s|hand" % id) and str(l[x].t) == TurnDue.HURT and str(l[x].get("on", "")) == _turn_key())

# Hit points typed back on: with all of it back, there's no save to make.
func hurt_hand_back(id: String, n: int) -> void:
	for k in _hurt_hand(id):
		_hurt_by[k] = int(_hurt_by.get(k, 0)) - n
		if _hurt_by[k] <= 0:
			_hurt_by.erase(k)
			due_did(k, {})

# The DM's map: whoever holds a creature moved off without it, said on its token at once, with Bring along
# (ui/map_view.gd drag_flash; the user, 2026-12-24).
func _grapple_tick(now: int) -> void:
	if now - _grapple_at <= 500 or not is_dm() or as_dev != "" or not in_fight():
		return
	_grapple_at = now
	load("res://ui/hit_card.gd").grapple_watch(self)
	load("res://ui/hit_card.gd").knocked_watch(self)
	_drag_watch()

func _drag_watch() -> void:
	var all: Array = Reminders.dragging(self)
	for m in get_tree().get_nodes_in_group("cc_maps"):
		if m.has_method("drag_flash") and m.is_visible_in_tree():
			m.drag_flash(all)

# ---------- a monster's concentration (both years; the DM says on what: ui/turn_ui.gd conc_pop) ----------

var _mconc_at := 0
var _mconc_off := {}  # a monster → {spell, key: the turn it ended on, down: by dropping, or being Incapacitated}
var _mconc_ask := {}  # a save the DM called for it: the hit's id → {id, spell, conds, had: which of them something else had on them already}

func conc_of(id: String) -> String:
	return str(Fight.entry(fight, id).get("mconc", "")) if in_fight() else ""

func conc_put(id: String, spell: String, down := false) -> void:
	var was := conc_of(id)
	if not is_dm() or was == spell:
		return
	var off: Dictionary = _mconc_off.get(id, {})
	_mconc_off.erase(id)
	if was != "":
		_mconc_off[id] = {"spell": was, "key": _turn_key(), "down": down}
	_mconc_on[id] = _turn_key()
	# The same one again on the turn it ended: a tap or a hit taken back, so what it held is held again.
	fight_op({"op": "conc", "id": id, "spell": spell, "again": spell != "" and str(off.get("spell", "")) == spell and str(off.get("key", "")) == _turn_key()})
	# The DM on a guest's device: its own copy now, not when the host's comes back. What's asked next read the old one
	# (a golem's second Slow ended the first and never began: a review, 2026-12-26).
	var e: Dictionary = Fight.entry(fight, id) if role == "guest" else {}
	if not e.is_empty() and spell == "":
		e.erase("mconc")
	elif not e.is_empty():
		e["mconc"] = spell

# What had it Incapacitated is over by a save it made (or that save was undone): its concentration ended for good, though
# it's up again on the same turn (_mconc_tick takes any other end on that turn for an Undo).
func mconc_over(id: String, real: bool) -> void:
	if _mconc_off.has(id):
		_mconc_off[id]["real"] = real

# Damage with no card of its own (the DM's −, a reaction): its save, rolled here, and what came of it.
func conc_hurt(id: String, n: int) -> void:
	var spell := conc_of(id)
	var tk := table_token(id)
	if spell == "" or n <= 0 or not is_dm() or int(tk.get("hp", 1)) <= 0:
		return  # (dropped: _mconc_tick)
	var M = load("res://core/monsters.gd")
	var d: Array = load("res://core/save_edge.gd").staggered_d20(self, id, randi_range(1, 20))
	var got: Dictionary = M.conc_save(M.of(tk), n, int(d[0]), str(tk.get("ed", M.table_year())), load("res://core/save_edge.gd").bane_d4(self, id), load("res://core/save_edge.gd").tired_at(self, id))
	var said: String = M.conc_said(spell, got, got.up, str(d[1]))
	_fight_log("%s: %s" % [str(tk.get("name", "")), said], true)
	say("mconc", "%s: %s" % [str(tk.get("name", "")), said], 7.0)
	if not got.up:
		conc_put(id, "")

# The DM called for a save against what it holds (ui/save_call.gd): the ones who fail are held by it.
func conc_asked(hits: Array, id: String, conds: Array) -> void:
	for i in hits.size():
		var p := id_of_dev(str(log_entry(str(hits[i])).get("to_dev", "")))
		var had: Array = Fight.entry(fight, p).get("conds", []).map(func(c): return str(c.n))
		var also := U.ag(U.dg(log_entry(str(hits[i])), "rider"), "with")  # (2024's Hideous Laughter: Prone till it ends)
		var mine := conds.filter(func(n): return n != "Prone" or n in also)
		if p != "" and mine.size() and conc_of(id) != "":
			_mconc_ask[str(hits[i])] = {"id": id, "spell": conc_of(id), "conds": mine, "to": p, "had": had}

# A monster casts that spell now (ui/save_call.gd): the same one again on a later turn is a new casting, and whoever the
# last one held is free. On the same turn it's the same one, asked of somebody more.
var _mconc_on := {}  # a monster → the turn its concentration began on

func conc_cast(id: String, spell: String) -> void:
	if conc_of(id) == spell and str(_mconc_on.get(id, _turn_key())) != _turn_key():
		conc_put(id, "")
		_mconc_off.erase(id)
	conc_put(id, spell)

func id_of_dev(dev: String) -> String:
	return Reminders.id_of_dev(self, dev)

# The wall spells on the map stop a look and a shot (core/spell_walls.gd lay): seen here as one is cast, is over or the map changes.
var _spell_walls_at := 0
func _spell_walls_tick(now: int) -> void:
	if now - _spell_walls_at <= 250 or (role == "" and not Walls.spell_lines.has(get_instance_id()) and not Walls.spell_lights.has(get_instance_id())):
		return
	_spell_walls_at = now
	var walls: bool = load("res://core/spell_walls.gd").lay(self)
	if (load("res://core/spell_light.gd").lay(self) or walls) and is_inside_tree():
		var rec := host_rec()
		if role == "host" and not rec.is_empty() and _lift_seen(rec):
			_send_seen(rec)  # one is gone, or shines: what the players see now
		map_changed.emit()
	_clash_tick(now)

# Where a Darkness and a spell's light meet, the rules end one of them (core/spell_light.gd clashes): the DM is asked, once
# while they meet, one at a time (ui/map_view.gd _clash_note); then the two names glow on the DM's map (ui/clash_tags.gd).
signal clash_came(c: Dictionary)
signal clashes_changed  # other ones meet now, or the DM leaves one be
const CLASH_SECS := 6.0
var _clash_on := {}  # those that meet now, by their keys
var _clash_left := {}  # those the DM leaves be ("Leave it"), till they part
var _clash_said := {}  # a clash's key → true, while they meet
var _clash_last := ["", 0]  # the last one asked about, and when

func _clash_tick(now: int) -> void:
	if role == "" or not is_dm() or (Veils.of(host_rec()).is_empty() and _clash_said.is_empty()):
		return
	var on := {}
	for c in load("res://core/spell_light.gd").clashes(self):
		on[c.key] = c
	for k in _clash_said.keys():
		if not on.has(k):
			_clash_said.erase(k)
			_clash_left.erase(k)
	var other: bool = on.keys() != _clash_on.keys()
	_clash_on = on
	if other:
		clashes_changed.emit()
	if on.has(_clash_last[0]) and now - int(_clash_last[1]) < CLASH_SECS * 1000.0:
		return  # (its note is still up)
	for k in on:
		if not _clash_said.has(k):
			_clash_said[k] = true
			_clash_last = [k, now]
			clash_came.emit(on[k])
			return

# Those still to settle, for the glow.
func clashing() -> Array:
	return _clash_on.values().filter(func(c): return not _clash_left.has(c.key)) if role != "" and is_dm() else []

func clash_leave(c: Dictionary) -> void:
	_clash_left[c.key] = true
	clashes_changed.emit()

# The DM's yes: it's off the map, and its caster stops concentrating on it.
func clash_end(c: Dictionary) -> void:
	if not is_dm():
		return
	var mon := str(c.get("mon", ""))
	var who := str(c.get("whose", ""))
	if mon != "":
		if load("res://core/srd_spells.gd").called(conc_of(mon)) == str(c.n):
			conc_put(mon, "")
			mconc_over(mon, true)
		if table_token(mon).get("hide", false) == true:
			who = "Something"
	if str(c.id) != "":
		veil_off(str(c.id))
	if mon == "" and str(c.dev) != "" and str(c.dev) != my_id():
		_route(str(c.dev), {"t": "put_out", "spell": str(c.n), "by": "Darkness" if c.end == "light" else "Daylight", "glow": str(c.get("glow", ""))})
	if str(c.get("glow", "held")) != "held":  # one of the map's lights: off now, its caster away or not
		var rec := host_rec()
		rec["lights"] = Walls.lights_of(rec).filter(func(l): return not (l is Dictionary) or str(l.get("id", "")) != str(c.glow))
		MP.touch(rec)
		_saved()
		walls_changed(rec)
		map_changed.emit()
	log_put({"k": "fight", "text": "%s %s" % ["%s's %s" % [who, c.n] if who != "" else "The " + str(c.n), "goes out in the Darkness." if c.end == "light" else "is gone: Daylight ended it."], "at": Time.get_unix_time_from_system()})

# Mine was, by another spell on the map: I stop concentrating on it.
func _put_out_in(spell: String, by: String, glow := "") -> void:
	var Play = load("res://core/play.gd")
	if glow != "" and not ch.is_empty() and not is_dm_profile(ch):  # a Light or a Flame of mine
		var gone: String = load("res://core/shine.gd").dispelled(self, ch, glow)
		if gone != "":
			_saved()
			if is_inside_tree():
				_tell_sheets(0)
			say("light", "%s ended your %s." % [by, gone], 8.0)
		return
	if ch.is_empty() or is_dm_profile(ch) or load("res://core/srd_spells.gd").called(Play.concentration(ch)) != spell:
		return
	Play.end_concentration(ch)
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
	say("buff", "%s ended your %s: you stopped concentrating on it." % [by, spell], 8.0)

# It ends when the monster drops, is Incapacitated or leaves; and goes on when that was undone on the same turn.
func _mconc_tick(now: int) -> void:
	if now - _mconc_at <= 500 or not is_dm() or not in_fight():
		return
	_mconc_at = now
	for e in fight.get("list", []).duplicate():
		var id := str(e.get("id", ""))
		var off: Dictionary = _mconc_off.get(id, {})
		if str(e.get("dev", "")) != "" or (str(e.get("mconc", "")) == "" and not off.get("down", false)):
			continue
		var tk := table_token(id)
		var gone: bool = tk.is_empty() or (tk.has("hp") and int(tk.hp) <= 0) or (e.get("conds", []) as Array).any(func(c): return str(c.n) in load("res://core/play.gd").INCAPACITATING)
		if gone and str(e.get("mconc", "")) != "":
			conc_put(id, "", true)
		elif not gone and str(e.get("mconc", "")) == "" and str(off.key) == _turn_key() and off.get("real", false) != true:
			conc_put(id, str(off.spell))
	for hid in _mconc_ask.keys():
		var q: Dictionary = _mconc_ask[hid]
		var l := log_entry(hid)
		if not l.has("saved") and not l.is_empty() and l.get("undone", false) != true:
			continue  # their save isn't in yet
		var pe: Dictionary = Fight.entry(fight, str(q.to))
		q.conds = (q.conds as Array).filter(func(n):
			# That save's own hold, beside another's (two mages' Hold Person); a plain call's has no name.
			var l0 := Fight.holds_of(pe, n)
			var l1 := l0.filter(func(x): return str(x.get("uid", "")) == hid)
			if l1.is_empty() and l0.size() == 1 and str(l0[0].get("uid", "")) == "" and not n in U.ag(q, "had"):
				l1 = l0
			if l1.size() and conc_of(str(q.id)) == str(q.spell):
				var c: Dictionary = l1[0]
				var op := {"op": "cond", "id": str(q.to), "n": n, "on": true, "left": int(c.get("left", -1)), "by": "m:" + str(q.id), "spell": str(q.spell), "who": str(q.id), "again": str(c.get("again", "")), "then": U.dg(c, "then"), "wake": c.get("wake", false) == true, "of": U.dg(c, "of"), "uid": str(c.get("uid", ""))}
				if c.has("since"):
					op["since"] = str(c.since)
				fight_op(op)
			return l1.is_empty())
		q["n"] = int(q.get("n", 0)) + 1
		if l.get("saved", true) != false or (q.conds as Array).is_empty() or int(q.n) > 20:  # (their sheet's word is a moment behind their save)
			_mconc_ask.erase(hid)

# n of a hit's damage taken back off a creature: asleep again when none is left of any.
func _asleep_again(id: String, n: int, key: String) -> void:
	for k in dids().keys().filter(func(x): return str(x).begins_with("hurt|%s|%s|" % [id, key])):
		_hurt_by[k] = int(_hurt_by.get(k, 0)) - n
		if _hurt_by[k] <= 0:  # a miss after all: no save for it, and one that was made counts no more
			var was: Dictionary = dids()[k]
			_hurt_by.erase(k)
			due_did(k, {})
			if was.has("nap"):
				load("res://ui/turn_due.gd")._nap_back(self, {"id": id, "l": [], "did": was})
	var w: Dictionary = _woken.get(id, {})
	if w.is_empty() or not w.hits.has(key):
		return
	w.hits[key] = maxi(0, int(w.hits[key]) - n)
	if w.hits.values().any(func(x): return int(x) > 0):
		return
	_woken.erase(id)
	for c in _still_on(w):
		fight_op({"op": "cond", "id": id, "n": c.n, "on": true, "left": c.left, "wake": true, "uid": str(c.get("uid", "")) if str(c.get("uid", "")) != "" else "woke", "by": c.by, "spell": c.spell, "secret": c.get("sec", false) == true, "seen": c.get("seen", false) == true, "again": str(c.get("again", "")), "since": str(c.get("since", "")), "then": U.dg(c, "then"), "only": c.get("only", false) == true, "of": U.dg(c, "of")})

# What of it would still be on now: the same fight, rounds left, its caster still concentrating.
func _still_on(w: Dictionary) -> Array:
	if not in_fight() or str(fight.get("id", "")) != str(w.fight):
		return []
	var out := []
	for c in w.conds:
		var left := int(c.left)
		if left > 0:
			left -= maxi(0, int(fight.get("round", 0)) - int(w.round))
			if left <= 0:
				continue
		if str(c.by).begins_with("m:") and conc_of(str(c.by).substr(2)) != str(c.spell):
			continue  # a monster's, and it has stopped
		var sh: Dictionary = sheet_for(str(c.by)) if not str(c.spell) in ["", Channel.TURN] else {}  # (turning isn't concentrated on)
		if sh.is_empty() or load("res://core/play.gd").concentration(sh) == str(c.spell):
			out.append((c as Dictionary).merged({"left": left}, true))
	return out

# This device's own character took n damage (key: the DM's hit): their Sleep ends, on their sheet too. At 0 HP
# they stay unconscious, for that and no longer for the spell.
func wake_me(n := 0, key := "") -> void:
	var e := my_entry()
	if e.is_empty() or ch.is_empty():
		return
	var Play = load("res://core/play.gd")
	var up: bool = int(load("res://core/engine.gd").compute(ch).hitPoints.current) > 0
	var held = Play._state(ch).get("heldConds")
	var off := []
	for c in e.get("conds", []):
		if c.get("wake", false) and Play.has_condition(ch, str(c.n)):
			var by: Dictionary = held[str(c.n)] if held is Dictionary and held.get(str(c.n)) is Dictionary else {}
			off.append({"n": str(c.n), "left": int(c.get("left", -1)), "by": str(by.get("from", "")), "spell": str(by.get("spell", "")), "uid": str(c.get("uid", "")), "again": str(c.get("again", "")), "since": str(c.get("since", ""))})
	if off.size():
		_my_woke = _woke_rec(off, _my_woke)
	for c in off:
		if up or c.n != "Unconscious":
			Play.set_condition(ch, c.n, false)
			fight_op({"op": "cond", "id": str(e.id), "n": c.n, "on": false})
		else:
			Play.drop_takes(ch, c.n)
			fight_op({"op": "cond", "id": str(e.id), "n": c.n, "on": true, "left": -1})
	if not _my_woke.is_empty():
		_my_woke.hits[key] = int(_my_woke.hits.get(key, 0)) + n

# The DM gave a hit back, all of it or some (_fix_hp): asleep again when none is left of any.
func _fix(id: String, back: int, why: String, how := {}) -> void:
	_fix_hp(id, back, why, how)
	var rec: Dictionary = _hits.get(id, {})
	if back < 0:
		_again_drop(id)
		# The save that went with it goes too: rolled already, or still to roll (_with_hit).
		for k in _hits.keys():
			if id in [str(_hits[k].get("with", "")), str(log_entry(k).get("for", ""))] and log_entry(k).get("undone", false) != true:  # (for: one it had them make against what holds them)
				_fix(k, -1, why)
		for k in _save_pads.keys():
			if id in [str(log_entry(k).get("with", "")), str(log_entry(k).get("for", ""))]:
				_skip_save(k, why)
		_three_less(id, U.dg(rec, "ended"), why)
		# A save made as a turn ended, undone: they're in it again, as they were.
		# Not when what put them in it was itself undone since.
		if rec.get("ended") is Dictionary and rec.ended.has("rec") and log_entry(str(rec.ended.rec.uid)).get("undone", false) != true:
			var was: Dictionary = rec.ended
			rec.ended = {}
			var P = load("res://core/play.gd")
			var by := str(was.rec.get("by", was.rec.get("conc", "")))
			var sp := str(was.rec.attack).substr(0, 60) if by != "" else ""
			var held: bool = was.rec.has("does") or was.get("stays", false) == true
			for c in was.holds:
				for x in was.holds[c]:
					var left := int(x.get("left", -1))
					var mon: Dictionary = U.dg(x, "by") if str(U.dg(x, "by").get("dev", "")).begins_with("m:") else {}  # a monster's concentration held it
					if in_fight():  # its rounds have run out since, or its caster has stopped concentrating
						var still := _still_on({"fight": str(was.rec.get("f", fight.get("id", ""))), "round": int(was.get("round", fight.get("round", 0))), "conds": [{"left": left, "by": str(mon.get("dev", by)), "spell": str(mon.get("spell", sp))}]})
						if still.is_empty():
							continue
						left = int(still[0].left)
					held = true
					var also: bool = P.has_condition(ch, str(c))  # something else has them in it too: that one's stays as it is
					_cond_more(str(c), str(was.rec.uid), sp, by, also, left > 0 and by == "")
					if not also:
						P.set_condition(ch, str(c), true)
						if by != "":
							P.hold_cond(ch, str(c), sp, by)
					elif left <= 0 or by != "":
						P.hold_also(ch, str(c), sp, by)
					if in_fight() and not my_entry().is_empty():
						var op := {"op": "cond", "id": str(my_entry().id), "n": str(c), "on": true, "left": left, "wake": x.get("wake", false) == true, "uid": str(was.rec.uid), "again": str(x.get("again", "")), "then": U.dg(x, "then"), "only": x.get("only", false) == true, "of": U.dg(x, "of")}
						if mon.size():
							op.merge({"by": str(mon.dev), "spell": str(mon.get("spell", ""))})
						if x.has("since"):
							op["since"] = str(x.since)
						if str(U.dg(x, "src").get("id", "")) != "":
							op["who"] = str(x.src.id)
							_cond_src[str(c)] = op.who
						fight_op(op)
			if held and ch.get("state") is Dictionary:
				ch.state["turnSaves"] = (ch.state.get("turnSaves", []) if ch.state.get("turnSaves") is Array else []) + [was.rec]
			_saved()
			_tell_sheets(0)
			log_put({"id": id, "k": "hit", "undone": true, "why": why})
		if not rec.is_empty() and log_entry(id).get("undone", false) != true:
			log_put({"id": id, "k": "hit", "undone": true, "why": why})  # nothing to give back: a save that was made, only words
	if rec.is_empty() or _my_woke.is_empty() or not _my_woke.hits.has(id):
		return
	_my_woke.hits[id] = 0 if back < 0 else int(rec.dmg)
	if _my_woke.hits.values().any(func(x): return int(x) > 0):
		return
	var Play = load("res://core/play.gd")
	var on := _still_on(_my_woke)
	_my_woke = {}
	for c in on:
		Play.set_condition(ch, c.n, true)
		if c.spell != "":
			Play.hold_cond(ch, c.n, c.spell, c.by)
		fight_op({"op": "cond", "id": str(my_entry().get("id", "")), "n": c.n, "on": true, "left": c.left, "wake": true, "uid": str(c.get("uid", "")), "again": str(c.get("again", "")), "since": str(c.get("since", ""))})
	if on.size():
		_saved()
		_tell_sheets(0)
		turn_changed.emit()
		say("cond", "The DM undid the hit that woke you: you're %s again." % _and(on.map(func(c): return c.n)).to_lower(), 6.0)

# This device's player's token's target, when it's a monster or NPC: the token, or {}.
func my_target() -> Dictionary:
	var toks := table_tokens()
	var aim := ""
	var mine := ""
	for tk in toks:
		if tk is Dictionary and (tk.get("me", false) or (str(tk.get("owner", "")) == my_id() and my_id() != "")):
			aim = str(tk.get("target", ""))
			mine = str(tk.get("id", ""))
	if aim == "" or elsewhere_ids(mine).has(aim):
		return {}  # none, or one fighting in another room's fight now (aimed at before the party split)
	for tk in toks:
		if tk is Dictionary and str(tk.get("id", "")) == aim and not tk.get("me", false) and str(tk.get("owner", "")) == "":
			return tk if is_dm() or tk.get("hide", false) != true else {}  # one the DM hid since: nothing here names it
	return {}

# A player: a problem report (core/report.gd) to the host, who keeps it in a folder for the user's
# agent. False when not at a table as a guest.
func send_report(text: String, who: String) -> bool:
	if role != "guest" or _tcp == null or not status.begins_with("At "):
		return false
	_queue(_out, {"t": "report", "who": who.substr(0, 60), "text": text})
	# No answer in 20 s (a host with an older app ignores it): say so, so it isn't lost unseen.
	_report_waiting = true
	get_tree().create_timer(20.0).timeout.connect(func():
		if _report_waiting:
			_report_waiting = false
			say("report", "%s didn't answer about your report: use Save as a file instead." % table_name, 8))
	return true

var _report_waiting := false

func log_entry(id: String) -> Dictionary:
	for e in combat_log:
		if str(e.get("id", "")) == id:
			return e
	return {}

# Add a line to the combat history, or change one (the same id): everyone gets it.
func log_put(e: Dictionary) -> void:
	if str(e.get("id", "")) == "":
		e["id"] = new_id()
	_log_merge(e)
	if role == "guest":
		_queue(_out, {"t": "log", "e": e})
	elif role == "host":
		_to_all({"t": "log", "e": e})

# When each history line reached this device, by this device's own clock: its effect on the map and
# its sound play by when it came, not by the clock of the device that made it (the user,
# 2026-12-10: "#2 for the sounds and the animations may be a important thing": a phone whose clock
# is a few seconds off played neither). {id: unix time}.
var _came := {}

# Seconds since a history line reached this device. One from the whole history sent at joining:
# long ago; one from before this device kept track (a history read back): by its own stamp.
func line_age(e: Dictionary) -> float:
	var now := Time.get_unix_time_from_system()
	var id := str(e.get("id", ""))
	if _came.has(id):
		return now - float(_came[id])
	return now - float(e.get("at", 0))

# A history line for the debug log: its words, else its fields (not its id, time or device).
static func _trail_line(e: Dictionary) -> String:
	if str(e.get("text", "")) != "":
		return str(e.text)
	var d := e.duplicate()
	for k in ["id", "at", "dev", "to_dev", "pic"]:
		d.erase(k)
	if d.get("hide_dc", false) == true:
		d["dc"] = "hidden"  # (a player can read their own log)
	return JSON.stringify(d)

func _log_merge(e: Dictionary) -> void:
	var have := log_entry(str(e.id))
	if load("res://core/check_call.gd").late(have, e):
		return
	# My attack, turned aside by a monster's Parry (ui/hit_back.gd): said here, once.
	if str(e.get("parry", "")) != "" and str(e.get("by_dev", "")) == my_id() and not is_dm() and e.get("dm_only", false) != true and str(have.get("parry", "")) == "" and is_inside_tree():
		load("res://ui/hit_card.gd").note(get_tree(), ch, str(e.parry), "Parried!", true)
	if have.is_empty():
		combat_log.append(e.duplicate(true))
		_came[str(e.id)] = Time.get_unix_time_from_system()
		# (Not the whole history sent at joining, nor on a player's device a line that's the DM's alone.)
		if as_dev == "" and Time.get_unix_time_from_system() - float(e.get("at", 0)) < 120 and (is_dm() or e.get("dm_only", false) != true):
			TrailLog.add("history: " + _trail_line(e))
		if combat_log.size() > LOG_MAX:
			combat_log = combat_log.slice(combat_log.size() - LOG_MAX)
			var kept := {}
			for x in combat_log:
				if _came.has(str(x.get("id", ""))):
					kept[str(x.id)] = _came[str(x.id)]
			_came = kept
		# A player's death save: the DM sees the pass or fail (the user, 2026-12-07).
		if str(e.get("k", "")) == "dsave" and is_dm() and str(e.get("dev", "")) != my_id() and is_inside_tree():
			load("res://ui/hit_card.gd").death_card(get_tree(), _my_theme(), e)
		# A player down by their own hit points (a line already down): a grapple they hold ends.
		if str(e.get("k", "")) == "hit" and e.get("down", false) == true and is_dm() and str(e.get("to_dev", "")) != "" and is_inside_tree():
			load("res://ui/hit_card.gd").grapple_end_by(self, str(e.to_dev), "%s went down: let go" % str(e.get("to", "they")))
		# A player's Grapple or Shove: the DM's device rolls the monster's side and shows it (the user,
		# 2026-12-11). Not one from long ago (the history sent at joining).
		if str(e.get("k", "")) == "grapple" and is_dm() and not e.has("them") and not e.get("undone", false) and is_inside_tree() \
				and absf(Time.get_unix_time_from_system() - float(e.get("at", 0))) < 900.0:  # a phone's clock may be minutes off
			load("res://ui/hit_card.gd").dm_grapple(get_tree(), _my_theme(), e, self)
		# A held player's try to get free: against the stat block of what holds them.
		if e.get("free") is Dictionary and is_dm() and as_dev == "" and in_fight() and not e.has("won") and absf(Time.get_unix_time_from_system() - float(e.get("at", 0))) < 900.0:
			load("res://ui/hit_card.gd").player_escape(self, e)
		if influence_waits(e) and is_dm() and as_dev == "" and str(e.get("dev", "")) != my_id() and is_inside_tree() and absf(Time.get_unix_time_from_system() - float(e.get("at", 0))) < 900.0:
			load("res://ui/check_card.gd").influence(get_tree(), _my_theme(), self, str(e.id))
		# Its sound, on the device of whoever acted (core/sfx.gd).
		if as_dev == "":
			load("res://core/sfx.gd").for_line(self, e)
		if str(e.get("k", "")) == "feat" and as_dev == "":
			load("res://ui/dice_moment.gd").came(self, e)  # a dice skin someone earned
	else:
		# A Grapple or Shove the player took back ("Not used after all"): its condition comes off.
		if str(have.get("k", "")) == "grapple" and e.get("undone", false) == true and not have.get("undone", false) and have.get("won", false) and is_dm():
			load("res://ui/hit_card.gd").grapple_cond(self, have, false)
		# A player went down: a grapple they hold ends (the DM's device).
		if str(have.get("k", "")) == "hit" and e.get("down", false) == true and not have.get("down", false) and is_dm() and str(have.get("to_dev", "")) != "":
			load("res://ui/hit_card.gd").grapple_end_by(self, str(have.to_dev), "%s went down: let go" % str(have.get("to", "they")))
		# A Mirror Image's duplicate took it: what the hit put on with no save comes off (2024's wolf: Prone).
		if e.get("image", false) == true and have.get("image", false) != true and is_dm():
			_hit_puts_off(str(e.id))
		# The player who grappled or shoved: how it went, when the DM's device rolled the target's side
		# or the DM overruled it (the user, 2026-12-11: "no notif if the shove 5 feet worked or not").
		var g_mine: bool = str(have.get("k", "")) == "grapple" and str(have.get("dev", "")) == my_id() and not is_dm()
		var g_dice: bool = e.has("them") and (not have.has("them") or str(e.them) != str(have.them))  # rolled, or the DM's own die typed
		var g_call: bool = e.has("won") and have.has("them") and (e.get("won") == true) != (have.get("won", false) == true)
		var g_new := g_mine and (g_dice or g_call)
		var g_said := "" if not have.has("them") else ("The DM's dice" if g_dice else "The DM's call")
		# My check, rolled just as the DM typed a number for it: theirs counts, and I hear so.
		var c_typed: bool = str(have.get("k", "")) == "check" and str(have.get("to_dev", "")) == my_id() and as_dev == "" and have.has("total") \
				and e.get("typed", false) == true and have.get("typed", false) != true and int(e.get("total", 0)) != int(have.total)
		var no_roll: bool = influence_waits(have) and str(have.get("dev", "")) == my_id() and str(e.get("said", "")) == "no roll needed"
		var got_free: bool = have.get("free") is Dictionary and e.has("won") and not have.has("won") and str(have.get("dev", "")) == my_id()
		for k in e:
			have[k] = e[k]
		if c_typed and is_inside_tree():
			_check_note(have, "The DM's number counts. ")
		if no_roll:
			say("info", "Influence: the DM needs no roll.", 5)
		if got_free and is_inside_tree():
			load("res://ui/hit_card.gd").note(get_tree(), ch, "%s %d to get free:" % [str(have.free.get("ab", "")), int(have.free.get("tot", 0))], "You're free" if have.won == true else "Still held", have.won != true)
		if g_new and is_inside_tree():
			var G = load("res://core/grapple.gd")
			var to := str(have.get("to", "It"))
			var big: String = ("%s is %s" % [to, G.won_said(have)]) if have.get("won", false) else "%s resists" % to
			load("res://ui/hit_card.gd").note(get_tree(), ch, ("%s: " % g_said if g_said != "" else "") + G.them_said(have), big, not have.get("won", false))
	if as_dev == "":
		load("res://ui/dice_moment.gd").line(self, log_entry(str(e.id)))  # this player's last blow, for the skins
	_blessed_by(str(e.id))
	_cut_in(str(e.id))
	drained(str(e.id))
	_veil_line(log_entry(str(e.id)))
	if str(e.get("k", "")) == "check" and is_inside_tree():
		_check_line(log_entry(str(e.id)))
	combat_changed.emit()

# A called check's line came in: the DM's device sees whether the group is done, and the players who rolled hear it.
func _check_line(e: Dictionary) -> void:
	if e.get("group_end", false) == true:
		if e.get("dm_only", false) != true and as_dev == "" and not is_dm() and line_age(e) < 120.0 \
				and load("res://core/check_call.gd").lines(combat_log, str(e.id)).any(func(x): return str(x.to_dev) == my_id()):
			load("res://ui/hit_card.gd").note(get_tree(), ch, "%s, together: %s" % [str(e.what), str(e.said)], "", e.get("made", false) != true)
	elif str(e.get("group", "")) != "" and is_dm() and as_dev == "" and (e.has("total") or e.get("undone", false) == true):
		_check_end.call_deferred(str(e.group))

# A creature hit another player, and this one is a Lore bard who can still cut in (both years: "a creature that you can
# see within 60 feet of you"): their card, once, as the hit's own device says what it took. Not for a hit with no
# attack roll (a breath, a spell with a save): its one damage roll is a line for each it hurt.
var _cuts := {}

func _cut_in(id: String) -> void:
	var e := log_entry(id)
	if str(e.get("k", "")) != "hit" or as_dev != "" or not is_inside_tree():
		return
	if e.get("undone", false) == true:
		load("res://ui/hit_card.gd").ally_off(get_tree(), id)
		return
	if not e.has("taken") or _cuts.has(id) or line_age(e) > 60.0 or str(e.get("to_dev", "")) in ["", my_id()] or ch.is_empty() or is_dm_profile(ch) \
			or reaction_spent() or surprised() or load("res://core/play.gd").death_state(ch) != "":
		return
	var can: Array = load("res://core/reactions.gd").cutting(ch, e)
	if can.is_empty():
		return
	var TP = load("res://ui/target_pick.gd")
	var me: Dictionary = load("res://ui/table_map.gd").my_token(self)
	var it := table_token(str(e.get("from_id", "")))
	if not me.is_empty() and not it.is_empty():  # (no map, or one of them not on it: the table's eye)
		var hid: Callable = TP.hides_of({"map": null, "net": self})
		if not TP.reaches(me, it, 60, Walls.sight_walls(host_rec(), "aim"), grid_feet()) or (hid.is_valid() and hid.call(str(it.id))) or load("res://core/fight.gd").invisible(it, self, ch):
			return
	_cuts[id] = true
	_buzz("hit")
	load("res://ui/hit_card.gd").ally_hit(get_tree(), ch, e, can)

# Vampiric Touch's healing (state.drained: line -> {name, own, all, n: healed for, got: gained}, ui/sheet.gd _drain_ask) goes
# by what its hit did: the DM calls that a miss, undoes or changes it, and the healing goes with it. What I gained.
# It has its place among the hits I took (_hits, "heal:" and its line), so either one's change works out the other again
# (core/play.gd hits_again). An app opened again since knows only what was gained (_drained_late).
func drained(id: String, first := false) -> int:
	var Play = load("res://core/play.gd")
	var r: Dictionary = U.dg(U.dg(Play._state(ch), "drained"), id) if as_dev == "" and not ch.is_empty() else {}
	var e := log_entry(id)
	if r.is_empty() or e.is_empty():
		return 0
	var n := 0 if e.get("miss", false) or e.get("undone", false) else int(e.get("taken", 0)) * int(r.own) / maxi(1, int(r.all)) / 2
	var more := n - int(r.n)
	var key := "heal:" + id
	if (more == 0 and not first) or (more > 0 and not _hits.has(key) and Play.heal_blocked(ch) != ""):
		return 0
	var was := int(Play.hit_state(ch).hp)
	if first:
		_hits.erase(key)
		_hits[key] = {"id": key, "heal": n, "dmg": 0, "raw": [], "rests": int(U.num(Play._state(ch).get("rests"))), "f": str(my_fight().get("id", ""))}
		Play.hit_lands(ch, _hits[key])
		_drains_kept()
	elif _hits.has(key):
		_hits[key].heal = n
		_again_from(key)
	else:
		_drained_late(r, n)
	r["n"] = n
	_saved()
	if first or not is_inside_tree():
		return more
	_tell_sheets(0)
	turn_changed.emit()
	var hp := int(Play.hit_state(ch).hp)
	if hp != was:
		load("res://ui/hit_card.gd").note(get_tree(), ch, "The DM changed %s's hit, and its healing with it: now %d HP" % [str(r.name), hp], "%s%d HP" % ["+" if hp > was else "−", absi(hp - was)], hp < was)
	return more

# What each such healing gained, as the hits before it stand now: kept on the sheet, for an app opened again.
func _drains_kept() -> void:
	var had := U.dg(U.dg(ch, "state"), "drained")
	for k in _hits:
		if _hits[k].has("heal") and had.has(str(k).trim_prefix("heal:")):
			had[str(k).trim_prefix("heal:")]["got"] = int(_hits[k].now.hp) - int(_hits[k].was.hp)

func _drained_late(r: Dictionary, n: int) -> void:
	var Play = load("res://core/play.gd")
	var was := int(Play.hit_state(ch).hp)
	var got := int(r.get("got", 0))
	if n > int(r.n):
		if was <= 0 and not r.has("owe"):
			return  # down by a hit since, so far as anyone knows: the healing came before it
		Play.heal(ch, maxi(0, n - int(r.n) - int(U.num(r.get("owe")))))
		r["got"] = got + int(Play.hit_state(ch).hp) - was
		r.erase("owe")
		return
	r["got"] = mini(got, n)
	var st: Dictionary = Play._state(ch)
	st["damage"] = mini(int(Play.hit_state(ch).max), int(U.num(st.get("damage"))) + got - int(r.got))
	if was > 0:
		Play.back_down(ch)
		if int(Play.hit_state(ch).hp) <= 0:
			r["owe"] = got - int(r.got) - was  # (down by this: healed again, they're up)

# Dark One's Blessing (core/class_play.gd blessing), when a creature falls: its "down" line comes first and the hit's
# own, which says who did it, right after, so either may be the one that settles it. Once for each fall; one the DM
# takes back leaves the points (they can be lowered on the sheet).
var _blessings := {}

func _blessed_by(id: String) -> void:
	if ch.is_empty() or is_dm_profile(ch) or not is_inside_tree():
		return
	var hit := id.trim_suffix(":down")
	var fell := log_entry(hit + ":down") if id.ends_with(":down") or not log_entry(hit + ":down").is_empty() else log_entry(id)
	if str(fell.get("k", "")) != "down" or fell.get("undone", false) == true or fell.get("dm_only", false) == true or fell.get("friend", false) == true or _blessings.has(str(fell.id)):
		return
	var by := str(log_entry(hit).get("by_dev", ""))
	var near := false
	var TM = load("res://ui/table_map.gd")
	var me: Dictionary = TM.my_token(self)
	for tk in table_tokens():
		if tk is Dictionary and not me.is_empty() and str(fell.get("tid", "")) != "" and str(tk.get("id", "")) == str(fell.tid):
			near = load("res://ui/target_pick.gd").gap(me, tk) * grid_feet() <= 10
	var n: int = load("res://core/class_play.gd").blessing(ch, by == my_id(), near)
	if n > 0 or by == my_id():
		_blessings[str(fell.id)] = true
	if n <= 0:
		return
	_saved()
	_tell_sheets(0)
	turn_changed.emit()
	load("res://ui/hit_card.gd").note(get_tree(), ch, "Dark One's Blessing: %s fell. Temporary hit points:" % str(fell.get("who", "it")), str(n))

# The DM ends the fight: the history starts again.
func clear_log() -> void:
	if not is_dm():
		return
	combat_log = []
	combat_changed.emit()
	if role == "guest":
		_queue(_out, {"t": "log_clear"})
	elif role == "host":
		_to_all({"t": "log_all", "list": []})

# Opportunity attacks (the user's pick A, 2026-12-11): the mover's device (ui/map_view.gd) asks the
# attacker's (a player's, or the DM's for a monster: ui/opp_card.gd); its answer comes back here.
signal opp_answered(a: Dictionary)  # {id, yes}
signal opp_asked(q: Dictionary, from: String)  # a test player is asked (core/play_test.gd)
var opp_walk := {}  # my own move from the upright phone, stopped as it left a reach (core/opp.gd stopped)

# A spell's effect for another player (ui/sheet.gd _buff_cast; data/in_app.json "buff"): their
# device puts it on their sheet, from its own in_app.json and their rules year; one held by the
# caster's concentration ends there when it does (_conc_watch).
var _buff_sent := {}  # a concentration spell → {device: the record sent}
var _buff_ended := {}  # the last ones ended with their concentration (a fight's end: Keep them sends them again)
var _conc_was := ""

func send_buff(to_dev: String, rec: Dictionary) -> void:
	if to_dev == "":
		return
	if str(rec.get("conc", "")) != "":
		if not (_buff_sent.get(str(rec.conc)) is Dictionary):
			_buff_sent[str(rec.conc)] = {}
		_buff_sent[str(rec.conc)][to_dev] = rec.duplicate()
		_held_keep()
	_route(to_dev, {"t": "buff", "rec": rec})

# One with no concentration, not cast after all (Dust of Disappearance, undone) or cast again ("once"): off their sheet too.
func take_back_buff(to_dev: String, name: String) -> void:
	if to_dev != "":
		_route(to_dev, {"t": "buff_end", "spell": name, "undo": true})

# Beacon of Hope on a creature ("any number of creatures", both years): an NPC or an ally's token has no sheet, so
# the DM's device keeps the spell's name on it in the fight, as it keeps Hold Person's Paralyzed: off after its
# minute, or when the caster's concentration ends (spell_end). Its Wisdom saves (core/save_edge.gd) and the heals it
# gets (_heal_tok_in) read it there. False when nothing keeps it (no fight, or the DM away): the DM counts it.
func send_buff_token(tok_id: String, spell: String, left: int) -> bool:
	if not in_fight() or not dm_here() or Fight.entry(fight, tok_id).is_empty():
		return false
	var b := {"tok": tok_id, "spell": spell, "left": left}
	if dm_device() == my_id():
		_buff_tok_in(b, my_id())
	else:
		_route(dm_device(), {"t": "buff_tok", "b": b})
	return true

func _buff_tok_in(b: Dictionary, from: String) -> void:
	var spell := str(b.get("spell", "")).substr(0, 60)
	if load("res://core/in_app.gd").buff_of(spell, "2014").get("heal_max", false):
		fight_op({"op": "cond", "id": str(b.get("tok", "")), "n": spell, "on": true, "left": clampi(int(b.get("left", 10)), 1, 100), "by": from, "spell": spell})

# Dispel Magic on another player: their own device ends what the slot's level ends (d.lv), and answers with the higher
# ones, for the caster's checks; then those it made (d.keys). On a creature: the DM's device takes off the conditions a
# player's spell of that level holds on it, and tells the DM the rest. An older app hears nothing: the DM's word.
func send_dispel(dev: String, d: Dictionary) -> void:
	_route(dev, {"t": "dispel", "d": d.merged({"by": char_name(ch).substr(0, 40)})})

func send_dispel_token(tok_id: String, d: Dictionary) -> void:
	d = d.merged({"tok": tok_id, "by": char_name(ch).substr(0, 40)})
	if dm_device() == my_id():
		_dispel_tok_in(d)
	elif dm_device() != "":
		_route(dm_device(), {"t": "dispel_tok", "d": d})

func _dispel_in(d: Dictionary, from: String) -> void:
	if ch.is_empty() or is_dm_profile(ch):
		return
	var IP = load("res://core/item_play.gd")
	var got: Dictionary = IP.dispel(ch, clampi(int(d.get("lv", 0)), 0, 9), d.keys if d.get("keys") is Array else [])
	dispelled(got.held)
	if got.ended.size():
		_saved()
		if is_inside_tree():
			_tell_sheets(0)
		log_put({"k": "fight", "text": "%s's Dispel Magic on %s: %s ended." % [str(d.get("by", "")).left(40), char_name(ch), _and(got.ended)], "at": Time.get_unix_time_from_system()})
		say("buff", "%s's Dispel Magic: %s ended." % [str(d.get("by", "")).left(40), _and(got.ended)], 8.0)
	if d.get("ask", false) == true:
		_route(from, {"t": "dispel_left", "d": {"left": got.left, "none": got.ended.is_empty() and got.left.is_empty(), "name": char_name(ch).substr(0, 40), "ab": str(d.get("ab", "int")).left(3), "lv": int(d.get("lv", 0))}})

# What a Dispel Magic on me ended (core/item_play.gd dispel's held): its caster hears it, me too when that's me.
func dispelled(held: Array) -> void:
	for x in held:
		if x[0] == "":
			_conc_empty(x[1], "")
		else:
			_route(x[0], {"t": "buff_gone", "spell": x[1]})

# Dispel Magic ended my concentration spell on somebody: "the spell ends", so I stop concentrating, unless it's still on
# another one: a player, me, a creature it holds, or one only the DM counts (state.concMore: ui/sheet.gd _buff_cast).
# why: what the one it was on did that ended it (Invisibility: BROKE), "" a Dispel Magic.
const BROKE := {"attack": "attacked", "cast": "cast a spell", "damage": "dealt damage"}

func _conc_empty(spell: String, who: String, why := "") -> void:
	var Play = load("res://core/play.gd")
	if Play.concentration(ch) != spell or _buff_sent.has(spell) or str(Play._state(ch).get("concMore", "")) == spell \
			or load("res://core/item_play.gd").records(ch).any(func(r): return str(r.get("conc", "")) == spell and str(r.get("from", "")) == "") \
			or (in_fight() and (fight.list as Array).any(func(e): return (e.get("conds", []) as Array).any(func(c): return Fight.holds_of(e, str(c.n)).any(func(h): return str(U.dg(h, "by").get("dev", "")) == my_id() and str(U.dg(h, "by").get("spell", "")) == spell)))):
		return
	Play.end_concentration(ch)
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
	if BROKE.has(why):
		say("buff", "Your %s ended as %s %s: you stopped concentrating on it." % [spell, who if who != "" else "you", BROKE[why]], 8.0)
		return
	say("buff", "Dispel Magic ended your %s%s: you stopped concentrating on it." % [spell, " on " + who if who != "" else ""], 8.0)

func _dispel_tok_in(d: Dictionary) -> void:
	var lv := clampi(int(d.get("lv", 0)), 0, 9)
	var id := str(d.get("tok", ""))
	var e: Dictionary = Fight.entry(fight, id) if in_fight() else {}
	var ended := []
	for c in (e.get("conds", []) as Array).duplicate():
		for h in Fight.holds_of(e, str(c.n)):
			var spell := str(U.dg(h, "by").get("spell", ""))
			var own: Dictionary = load("res://core/srd_spells.gd").find(spell, "2024") if spell != "" else {}
			if not own.is_empty() and maxi(int(own.level), _held_level(str(h.by.get("dev", "")), spell)) <= lv and Fight.holds_of(e, str(c.n)).size() == 1:
				fight_op({"op": "cond", "id": id, "n": str(c.n), "on": false})
				if not spell in ended:
					ended.append(spell)
	say("buff", "%s's Dispel Magic on %s: %s any spell of level %d or lower on it ends. A higher one: their check." % [str(d.get("by", "")).left(40), str(table_token(id).get("name", "it")), (_and(ended) + " ended;") if ended.size() else "", lv], 10.0)

# The slot level a player holds this spell at (their sheet's concentration), 0 when they don't.
func _held_level(dev: String, spell: String) -> int:
	var st := U.dg(_rules_sheet(dev), "state")
	return int(U.num(st.get("concLevel", 0))) if str(st.get("concentration", "")) == spell else 0

# A player caught in my concentration spell's area (Entangle; ui/sheet.gd _send_area): their failed save may
# have put its condition on them, so their device hears when it ends (buff_end), as a friend's with my Haste does.
func hold_on(to_dev: String, spell: String) -> void:
	if to_dev == "" or spell == "":
		return
	if not (_buff_sent.get(spell) is Dictionary):
		_buff_sent[spell] = {}
	if not _buff_sent[spell].has(to_dev):
		_buff_sent[spell][to_dev] = {}  # nothing to send again (undo_fight_end)
	_held_keep()

# Whose devices hear that my spell has ended: those it's on, and for an area that asks at each turn's start (Web)
# everyone here now (who joined after the cast may be caught in it too: a review, 2026-12-26).
func _held_devs(spell: String) -> Array:
	var out: Array = (_buff_sent[spell] as Dictionary).keys().map(func(d): return str(d)) if spell != "" and _buff_sent.get(spell) is Dictionary else []
	if spell != "" and _zone_line(my_id(), spell).has("zone"):
		for pl in players():
			if pl.get("dm", false) != true and not str(pl.get("id", "")) in out + ["", my_id()]:
				out.append(str(pl.id))
	return out

# The same concentration spell cast again (Haste on another friend, Hold Person on another goblin):
# what the last casting put on others ends first (the concentration name didn't change, so
# _conc_watch wouldn't see it).
func conc_recast(spell: String) -> void:
	for dev in _held_devs(spell):
		_route(dev, {"t": "buff_end", "spell": spell})
	_zone_over(spell, true)
	if _buff_sent.get(spell) is Dictionary:
		_buff_sent.erase(spell)
		_held_keep()
	if in_fight():
		fight_op({"op": "spell_end", "spell": spell})

# Who this character's concentration holds a spell on, kept with the character (state.heldOn): after
# an app restart, or a new table, its end still reaches their devices (it was only in memory, so a
# friend's Shield of Faith stayed on for good; found 2026-12-22).
func _held_keep() -> void:
	if ch.is_empty():
		return
	var st: Dictionary = load("res://core/play.gd")._state(ch)
	if _buff_sent.is_empty():
		st.erase("heldOn")
	else:
		st["heldOn"] = _buff_sent.duplicate(true)
	_saved()

# The ones kept from before: taken up again, or ended if the concentration ended meanwhile.
func _held_back(now: String) -> void:
	var held_on = load("res://core/play.gd")._state(ch).get("heldOn")
	if not (held_on is Dictionary) or not _buff_sent.is_empty() or not (role == "host" or status.begins_with("At ")):
		return
	for spell in held_on:
		if str(spell) == now or str(spell) == "Warding Bond":  # (no concentration: bond_over)
			_buff_sent[spell] = held_on[spell]
		elif held_on[spell] is Dictionary:
			for dev in held_on[spell]:
				_route(str(dev), {"t": "buff_end", "spell": str(spell)})
	_held_keep()

# An Invisibility this character broke (core/item_play.gd broken_by): their own, or a friend's, whose device hears it.
func _broke_watch() -> void:
	var IP = load("res://core/item_play.gd")
	if IP.broke_from.is_empty() or is_dm_profile(ch):
		return
	var mine: Array = IP.broke_from.filter(func(b): return is_same(b[0], ch))
	IP.broke_from = IP.broke_from.filter(func(b): return not is_same(b[0], ch)).slice(-20)
	for b in mine:
		if b[1] == "":
			_conc_empty(b[2], "", b[3])
		else:
			_route(b[1], {"t": "buff_gone", "spell": b[2], "why": b[3]})

func _conc_watch() -> void:
	if ch.is_empty() or is_dm_profile(ch):
		return
	var IP = load("res://core/item_play.gd")
	for u in IP.used_from:  # a friend's Guidance, used up here
		_route(u[0], {"t": "buff_used", "spell": u[1]})
	IP.used_from = []
	var now := str(load("res://core/play.gd").concentration(ch))
	if _buff_sent.is_empty():
		_held_back(now)
	if now == _conc_was:
		return
	for dev in _held_devs(_conc_was):
		_route(dev, {"t": "buff_end", "spell": _conc_was})
	if _conc_was != "" and _buff_sent.get(_conc_was) is Dictionary:
		_buff_ended = {"spell": _conc_was, "sent": _buff_sent[_conc_was]}
		_buff_sent.erase(_conc_was)
		_held_keep()
	_zone_over(_conc_was, true)
	if _conc_was != "" and in_fight():
		fight_op({"op": "spell_end", "spell": _conc_was})  # its conditions on creatures (Hold Person) come off
	_conc_was = now
	if IP.conc_check(ch, now).size():
		_saved()
		if is_inside_tree():
			_tell_sheets(0)
		var tired: String = load("res://core/item_play.gd").lethargy(ch)  # your own Haste on you ended
		if tired != "":
			say("buff", "%s: you can't move or act until your next turn is over." % tired, 8.0)

func _buff_in(from: String, r) -> void:
	if not (r is Dictionary) or ch.is_empty() or is_dm_profile(ch):
		return
	var IP = load("res://core/item_play.gd")
	var name := str(r.get("name", "")).substr(0, 60)
	if load("res://core/in_app.gd").buff_of(name, IP.year_of(ch)).is_empty():
		return  # nothing this device's rules count for it
	var rec := {"name": name, "level": clampi(int(r.get("level", 0)), 0, 9), "by": str(r.get("by", "")).substr(0, 40),
		"pick": str(r.get("pick", "")).substr(0, 20), "choose": str(r.get("choose", "")).substr(0, 20), "mod": clampi(int(r.get("mod", 0)), -5, 10),
		"conc": str(r.get("conc", "")).substr(0, 60), "from": from, "at": int(Time.get_unix_time_from_system()),
		"fight": str(r.get("fight", "")).substr(0, 40), "round": maxi(0, int(r.get("round", 0))), "rounds": clampi(int(r.get("rounds", 0)), 0, 10),
		"hours": clampf(float(r.get("hours", 0)), 0.0, 24.0)}
	if r.has("hp"):
		rec["hp"] = clampi(int(r.hp), 0, 50)
	if r.has("temp"):
		rec["temp"] = clampi(int(r.temp), 0, 50)
	if int(rec.rounds) > 0 and str(rec.fight) != "" and not _busy_fight_ids().has(str(rec.fight)):
		return  # a minute's spell from a fight that's over (it waited while their phone was away)
	var said: String = IP.add_spell(ch, rec)
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
	say("buff", "%s's %s: %s%s" % [rec.by if rec.by != "" else "A player", name, IP.text_of(ch, rec).get_slice(" (from", 0), (" " + said) if said != "" else ""], 10.0)

# Stabilize (a DC 10 Wisdom (Medicine) check) or Spare the Dying, from another player (ui/turn_ui.gd
# _stable_list, spare_the_dying; both years' free rules): the downed player's own device makes them
# Stable (three successes: no more death saves, still at 0 HP). Waits for a device that's away.
func send_stable(dev: String, by: String, how: String, nat := 0) -> void:
	if dev != "":
		_route(dev, {"t": "stable", "by": by.substr(0, 40), "how": how.substr(0, 60), "nat": nat})

# from: the device that sent it, told when this one isn't down (Spare the Dying outside a fight
# lists every player in reach: ui/turn_ui.gd _spare_out).
func _stable_in(by: String, how: String, from := "", nat := 0) -> void:
	if ch.is_empty() or is_dm_profile(ch):
		return
	var Play = load("res://core/play.gd")
	var now: String = Play.death_state(ch)
	if now != "down":
		if from != "" and from != my_id():
			_route(from, {"t": "stable_no", "name": char_name(ch).substr(0, 40), "state": now})
		return  # healed meanwhile, stable already, or dead
	var was: Dictionary = Play.death_saves(ch)
	Play.set_death_saves(ch, 3, 0)
	_saved()
	# stab, to_dev, was: the DM's Undo puts the death saves back (fix_stable).
	log_put({"k": "fight", "text": "%s stabilized %s%s." % [by if by != "" else "A friend", char_name(ch), (" (%s)" % how) if how != "" else ""], "at": Time.get_unix_time_from_system(),
		"stab": true, "to_dev": my_id(), "was": [int(was.success), int(was.fail)]}.merged({"nat": nat, "roller": from, "who": by if by != "" else "A friend"} if nat in [1, 20] else {}))
	if is_inside_tree():
		_tell_sheets(0)
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s stabilized you: no more death saves. You're still unconscious at 0 HP, until someone heals you." % (by if by != "" else "A friend"), "Stable", false)
	turn_changed.emit()

# Back from the dead (the user, 2026-12-16; my pick A with D, mockups/shots/app/revive-options.jpg):
# Revivify and the like cast on a dead player (ui/turn_ui.gd revive), or the DM's Bring back
# (ui/dm_card.gd): their own device brings them back (core/play.gd revive).
func send_revive(dev: String, by: String, spell: String) -> void:
	if dev != "":
		_route(dev, {"t": "revive", "by": by.substr(0, 40), "spell": spell.substr(0, 40)})

func _revive_in(by: String, spell: String, from := "") -> void:
	if ch.is_empty() or is_dm_profile(ch):
		return
	var Play = load("res://core/play.gd")
	var now: String = Play.death_state(ch)
	var r: Dictionary = Play.revive(ch, spell)
	if r.is_empty():
		if from != "" and from != my_id():
			_route(from, {"t": "revive_no", "name": char_name(ch).substr(0, 40), "state": now})
		return  # not dead (healed, or brought back already)
	_saved()
	var who := by if by != "" else "Someone"
	var how := ("%s's %s" % [who, spell]) if spell != "" and by != "The DM" else who
	var hp := int(r.hp)
	log_put({"k": "fight", "text": "%s brought %s back to life: %d HP%s." % [how, char_name(ch), hp, (", −%d on d20 rolls until long rests" % int(r.minus)) if int(r.minus) > 0 else ""],
		"at": Time.get_unix_time_from_system(), "revive": true, "to_dev": my_id(), "was": r.was})
	_me_check_at = 0  # every map: up again at once (_check_me)
	if is_inside_tree():
		_tell_sheets(0)
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s: you're back with %d HP. Awake, still lying where you fell (Prone).%s" % [how if by != "The DM" else "The DM brought you back", hp,
			((" −%d on attack rolls, saves and checks, one less each long rest." % int(r.minus)) if int(r.minus) > 0 else "")
			+ ((" You're no longer attuned to %s: a short rest with it brings that back." % ", ".join(r.loose)) if (r.loose as Array).size() else "")], "+%d HP" % hp, false)
	turn_changed.emit()

# The latest bringing back of the player on this device, its history id ("" none): only it can be undone.
func last_revive(dev: String) -> String:
	for i in range(combat_log.size() - 1, -1, -1):
		var x: Dictionary = combat_log[i]
		if x.get("revive", false) and str(x.get("to_dev", "")) == dev:
			return str(x.get("id", ""))
	return ""

# The DM takes it back (the history's Undo): dead again, on their device.
func fix_revive(id: String) -> void:
	var e := log_entry(id)
	if not is_dm() or e.is_empty() or e.get("undone", false) or str(e.get("to_dev", "")) == "" or last_revive(str(e.to_dev)) != id:
		return
	_route(str(e.to_dev), {"t": "revive_fix", "id": id})

func _revive_fix_in(id: String) -> void:
	var e := log_entry(id)
	if e.is_empty() or e.get("undone", false) or ch.is_empty() or is_dm_profile(ch) or last_revive(my_id()) != id:
		return
	var Play = load("res://core/play.gd")
	Play.unrevive(ch, e.get("was", []) if e.get("was") is Array else [])
	_saved()
	log_put({"id": id, "undone": true})
	_me_check_at = 0
	if is_inside_tree():
		_tell_sheets(0)
		load("res://ui/hit_card.gd").note(get_tree(), ch, "The DM took it back: you're dead again.", "", true)
	turn_changed.emit()

# When this device's character died (state.died: the fight and round, the time, the game clock's second
# e while the DM uses it), for Revivify's minute: kept while dead, gone once alive (_fight_tick, _check_me).
func _died_watch(dstate: String) -> void:
	var st = ch.get("state") if ch is Dictionary else null
	if not (st is Dictionary) or is_dm_profile(ch):
		return
	if dstate == "dead":
		if not (st.get("died") is Dictionary):
			st["died"] = {"fight": str(fight.get("id", "")) if in_fight() else "", "round": int(fight.get("round", 0)) if in_fight() else 0, "at": Time.get_unix_time_from_system()}
			var c := the_clock()
			if c.get("on", false) == true and as_dev == "":
				st.died["clk"] = str(c.id)
				st.died["e"] = int(c.e)
			_saved()
	elif st.has("died"):
		st.erase("died")
		_saved()

# The game clock's second this device's character died, -1 when it wasn't on.
func _died_e() -> int:
	var d = ch.state.get("died") if ch.get("state") is Dictionary else null
	return int(U.num(d.get("e", -1))) if d is Dictionary and d.has("e") and str(d.get("clk", "")) == str(the_clock().get("id", "-")) else -1

# Seconds since they died by the game clock (e: their device's word, _died_e), -1 when nobody knows.
func died_ago(e: int) -> int:
	return maxi(0, int(clock.get("e", 0)) - e) if e >= 0 and clock.get("on", false) == true else -1

# The DM takes a stabilize back (the history's Undo: too far, or the DM's call): the player's death
# saves as they were, on their device.
func fix_stable(id: String) -> void:
	var e := log_entry(id)
	if not is_dm() or e.is_empty() or e.get("undone", false) or str(e.get("to_dev", "")) == "" or last_stab(str(e.to_dev)) != id:
		return
	_route(str(e.to_dev), {"t": "stable_fix", "id": id})

# The latest stabilize of the player on this device, its history id ("" none): only that one can be
# undone (Codex's review, 2026-12-15: undoing an older one, after damage and a second stabilize,
# put back the first one's death saves and undid the second).
func last_stab(dev: String) -> String:
	for i in range(combat_log.size() - 1, -1, -1):
		var x: Dictionary = combat_log[i]
		if x.get("stab", false) and str(x.get("to_dev", "")) == dev:
			return str(x.get("id", ""))
	return ""

func _stable_fix_in(id: String) -> void:
	var e := log_entry(id)
	if e.is_empty() or e.get("undone", false) or ch.is_empty() or is_dm_profile(ch) or last_stab(my_id()) != id:
		return
	var Play = load("res://core/play.gd")
	var up: bool = Play.death_state(ch) != "stable"  # healed since, or down again: nothing to put back
	if not up:
		var was: Array = e.get("was", [0, 0]) if e.get("was") is Array and (e.was as Array).size() == 2 else [0, 0]
		Play.set_death_saves(ch, clampi(int(was[0]), 0, 2), clampi(int(was[1]), 0, 2))
		_saved()
	log_put({"id": id, "undone": true})
	if is_inside_tree() and not up:
		_tell_sheets(0)
		var ds: Dictionary = Play.death_saves(ch)
		load("res://ui/hit_card.gd").note(get_tree(), ch, "The DM took back the stabilize: death saves again (%s)." % Play.death_count(int(ds.success), int(ds.fail)), "", true)
	turn_changed.emit()

# The Help action (ui/turn_ui.gd _help_list): the allies it's for hear it on their own device
# ("Holt helps you: …"); the advantage itself is in the fight (Fight.help_add).
func help_tell(devs: Array, text: String) -> void:
	for d in devs:
		if str(d) != "" and str(d) != my_id():
			_route(str(d), {"t": "helped", "text": text.substr(0, 200)})

# Help on a check outside a fight (core/help_out.gd): this player helps to_dev's. Their device keeps it
# until a check uses it; one at a time, so the last one helped loses it. rec: {skill, ab, knows}.
func help_out(to_dev: String, to_name: String, rec: Dictionary) -> void:
	var HO = load("res://core/help_out.gd")
	if to_dev == "" or to_dev == my_id() or not HO.at_ease(self):
		return
	var was: Dictionary = HO.helping(self, ch)
	if not was.is_empty() and str(was.dev) != to_dev:
		_route(str(was.dev), {"t": "help_end"})
	HO.set_helping(ch, to_dev, to_name.left(40), str(rec.get("skill", "")), str(rec.get("ab", "")))
	_route(to_dev, {"t": "helped", "text": "", "rec": rec})
	_help_over(my_id())
	log_put({"k": "fight", "text": "%s helps %s: advantage on their next %s check." % [char_name(ch), to_name.left(40), HO.what(rec)], "at": Time.get_unix_time_from_system(), "help": {"by": my_id(), "to": to_dev}})
	_help_seen()

# The helper: not helping after all.
func help_out_stop() -> void:
	var HO = load("res://core/help_out.gd")
	var was: Dictionary = HO.helping(self, ch)
	HO.stop(ch)
	if not was.is_empty():
		_route(str(was.dev), {"t": "help_end"})
		_help_over(my_id())
		log_put({"k": "fight", "text": "%s isn't helping %s after all." % [char_name(ch), str(was.name)], "at": Time.get_unix_time_from_system()})
	_help_seen()

# The one helped: these helpers' Help is used by a check, or not wanted (used false).
func help_out_done(bys: Array, used := true) -> void:
	var HO = load("res://core/help_out.gd")
	for by in bys:
		if HO.off(ch, str(by)):
			_route(str(by), {"t": "help_done", "used": used, "name": char_name(ch)})
			_help_over(str(by))
	_help_seen()

# Its line in the History has no Undo from now on: used, stopped, or the helper helps someone else.
func _help_over(by: String) -> void:
	for i in range(combat_log.size() - 1, -1, -1):
		var e = combat_log[i]
		if e is Dictionary and e.get("help") is Dictionary and str(e.help.get("by", "")) == by:
			if e.get("help_over", false) != true:
				log_put({"id": str(e.id), "help_over": true})
			return

# The DM: no Help on this one (their Undo on its line in the History). Both players hear it.
func help_out_refuse(id: String) -> void:
	var e := log_entry(id)
	if not is_dm() or not (e.get("help") is Dictionary) or e.get("undone", false):
		return
	_route(str(e.help.get("to", "")), {"t": "help_end", "by": str(e.help.get("by", ""))})
	_route(str(e.help.get("by", "")), {"t": "help_done", "used": false, "to": str(e.help.get("to", ""))})
	log_put({"id": id, "undone": true, "help_over": true})

# This player is in a fight now: Help from before it is over (there it takes the Help action).
func _help_fight() -> void:
	if not ch.is_empty() and not my_fight().is_empty() and load("res://core/help_out.gd").clear(ch):
		_help_seen()

func _help_seen() -> void:
	_saved()
	if is_inside_tree():
		for sh in get_tree().get_nodes_in_group("cc_sheets"):
			if is_same(sh.ch, ch) if as_dev != "" else sh.ch.get("tester", false) != true:
				sh.help_seen()
	changed.emit()

# Another player's Help comes, ends, or was used. Both ends keep it on their own character.
func _help_out_in(from: String, m: Dictionary) -> void:
	var HO = load("res://core/help_out.gd")
	if ch.is_empty() or is_dm_profile(ch) or from == "" or from == my_id():
		return
	match str(m.t):
		"helped":
			if not HO.at_ease(self):
				return  # in a fight by now: there it takes the Help action
			var r: Dictionary = m.rec
			var who := "An ally"
			for pl in players():
				if str(pl.get("id", "")) == from:
					who = str(pl.get("name", who)).left(40)
			var rec := {"by": from, "name": who, "skill": str(r.get("skill", "")).left(30)}
			if str(r.get("ab", "")) in AB_WORD:
				rec["ab"] = str(r.ab)
			if r.get("knows") is Array:
				rec["knows"] = (r.knows as Array).slice(0, 30).map(func(k): return str(k).left(30))
			if HO.what(rec) == "":
				return
			HO.add(ch, rec)
			_route(from, {"t": "help_got"})
			say("help", "%s helps you: advantage on your next %s check." % [who, HO.what(rec)], 10.0)
		"help_got":
			# Their device has it (an older build never says so: the helper's row tells them).
			var hg: Dictionary = HO.helping(self, ch)
			if str(hg.get("dev", "")) != from:
				return
			hg["got"] = true
		"help_end":
			# by: the DM says so of that helper.
			var says_dm: bool = from == dm_device() and str(m.get("by", "")) != ""
			var helper: String = str(m.by) if says_dm else from
			var had: Array = HO.on_me(self, ch).filter(func(x): return str(x.by) == helper)
			if not HO.off(ch, helper):
				return
			if had.size():
				say("help", ("The DM says %s can't help you with this one." if says_dm else "%s isn't helping you now.") % str(had[0].get("name", "An ally")), 5.0)
		"help_done":
			var h: Dictionary = HO.helping(self, ch)
			if from == dm_device() and str(m.get("to", "")) != "" and str(h.get("dev", "")) == str(m.to):
				HO.stop(ch)
				say("help", "The DM says you can't help %s with this one." % str(h.get("name", "them")), 8.0)
				_help_seen()
				return
			if str(h.get("dev", "")) != from:
				return
			HO.stop(ch)
			say("help", ("%s rolled with your Help." if m.get("used", true) == true else "%s doesn't need your Help now.") % str(h.get("name", "Your ally")), 5.0)
	_help_seen()

func opp_ask(to_dev: String, q: Dictionary) -> void:
	_route(to_dev, {"t": "opp_ask", "q": q})

func opp_answer(q: Dictionary, yes: bool) -> void:
	var m := {"t": "opp_said", "id": str(q.get("id", "")), "yes": yes}
	if str(q.get("steed_id", "")) != "" and str(q.get("mover_id", "")) == str(q.steed_id):
		m["steed"] = true  # (2014: the DM picked the steed, not its rider)
	_route(str(q.get("from_dev", "")), m)

# Whether a device is at the table now (connected, not asleep or away): a question for one that
# isn't would go nowhere, and whoever asked would wait for nothing.
func device_here(dev: String) -> bool:
	if dev == "":
		return false
	if role == "" or dev == my_id():
		return true
	for pl in players():
		if pl is Dictionary and str(pl.get("id", "")) == dev:
			return pl.get("away", false) != true
	return false

# A message for one device: straight to it (the host), through the host (a guest), or this one.
func _route(device: String, m: Dictionary) -> void:
	if role == "guest":
		_queue(_out, {"t": "relay", "to": device, "m": m})
	elif role == "host" and device != my_id():
		_relay_or_wait(device, my_id(), m)
	else:
		_combat_in(my_id(), m)

# The host passes a message on to a player's device. A save the DM asked for waits for a player
# who's away (their phone asleep), like a note, and comes when they're back (let_in).
func _relay_or_wait(to: String, from: String, m: Dictionary) -> void:
	var out := {"t": "relayed", "from": from, "m": m}
	# Hits, heals, the DM's Undo of a hit, a fight's conditions and Help wait too (the review,
	# 2026-12-17: a phone asleep past 15 s never got the goblin's 7, though the DM's card said Sent).
	var waits: bool = str(m.get("t", "")) in ["hit", "heal", "hit_fix", "fight_cond", "helped", "help_end", "help_done", "help_got", "buff", "buff_end", "buff_used", "buff_gone", "dispel", "put_out", "heal_fix", "heal_back", "stable", "stable_fix", "revive", "revive_fix", "rest_offer", "found", "check_ask", "check_off", "charm"]
	for id in peers:
		if peers[id].state == "in" and str(peers[id].device) == to:
			if waits and peers[id].get("away", false):
				break  # asleep (screen off): it waits for "here", not the sleeping socket
			_send_to(peers[id], out)
			return
	# A spell on them (buff, buff_end) waits too, like a note: their phone asleep when Bless was cast
	# still gets it (and its end) when it's back. So does the DM's Undo of a heal (heal_fix: the HP
	# go again; heal_back: the caster's slot back; Codex's review, 2026-12-15).
	if waits:
		if not _note_wait.has(to):
			_note_wait[to] = []
		_note_wait[to].append(out)

func _combat_in(from: String, m: Dictionary) -> void:
	match str(m.get("t", "")):
		"opp_ask":
			if m.get("q") is Dictionary and in_fight() and as_dev != "":
				opp_asked.emit(m.q, from)  # a test player's: core/play_test.gd answers
			elif m.get("q") is Dictionary and in_fight():
				var q := {}
				for k in ["id", "mover", "mover_id", "mover_art", "foe", "foe_id", "foe_art", "steed", "steed_id", "steed_art"]:
					q[k] = str(m.q.get(k, "")).substr(0, 80)
				q["from_dev"] = from  # the answer goes back to who asked
				q["quiet"] = m.q.get("quiet", false) == true  # (it was lost here: History told the players of one they don't see)
				q["at"] = U.ag(m.q, "at")  # the square it leaves from, for the light there
				load("res://ui/opp_card.gd").open(get_tree(), self, q)
		"opp_said":
			var at_it: bool = U.truthy(m.get("steed"))
			opp_answered.emit({"id": str(m.get("id", "")), "yes": m.get("yes", false) == true, "steed": at_it})
			load("res://core/opp.gd").heard(self, str(m.get("id", "")), m.get("yes", false) == true, at_it)
		"buff":
			_buff_in(from, m.get("rec"))
		"rested":
			_rested_in(m)
		"rest_offer":
			if from == dm_device() and as_dev == "" and not ch.is_empty() and not is_dm_profile(ch) and not in_fight():
				var lg: bool = m.get("long", false) == true
				say("rest_offer", "The DM: %s passed. Take a %s rest?" % ["the hours have" if lg else "an hour has", "long" if lg else "short"], 0.0, {"long": lg})
		"stable":
			# Another player stabilized this one (send_stable).
			_stable_in(str(m.get("by", "")).substr(0, 40), str(m.get("how", "")).substr(0, 60), from, int(m.get("nat", 0)))
		"stable_no":
			# The one this device tried to stabilize wasn't down (_stable_in).
			var st := str(m.get("state", ""))
			say("turn", "%s %s: nothing to stabilize." % [str(m.get("name", "They")).substr(0, 40), {"stable": "is stable already", "dead": "is dead"}.get(st, "isn't down")], 5.0)
		"stable_fix":
			# The DM took it back (fix_stable).
			if from == dm_device():
				_stable_fix_in(str(m.get("id", "")))
		"revive":
			# Revivify and the like on this player, or the DM's Bring back (send_revive).
			_revive_in(str(m.get("by", "")).substr(0, 40), str(m.get("spell", "")).substr(0, 40), from)
		"revive_no":
			var rs := str(m.get("state", ""))
			say("turn", "%s isn't dead%s: nothing to bring back." % [str(m.get("name", "They")).substr(0, 40), {"down": " (down: a heal brings them up)", "stable": " (stable: a heal brings them up)"}.get(rs, "")], 6.0)
		"revive_fix":
			if from == dm_device():
				_revive_fix_in(str(m.get("id", "")))
		"helped":
			# Another player's Help for this one (help_tell); rec: outside a fight (help_out).
			if m.get("rec") is Dictionary:
				_help_out_in(from, m)
			elif in_fight() and not ch.is_empty() and not is_dm_profile(ch):
				say("help", str(m.get("text", "")).substr(0, 200), 10.0)
		"help_end", "help_done", "help_got":
			_help_out_in(from, m)
		"charm":
			# A friend's save rolled again by my Countercharm (charm_used).
			if my_charm() == 24:
				var gone := reaction_spent()
				use_reaction(true)
				say("help", "Your Countercharm: %s rolls the failed save again (%s), with advantage. %s" % [str(m.get("who", "a friend")).substr(0, 40), str(m.get("what", "")).substr(0, 60), "Your reaction was spent already: tell the DM." if gone else "That's your reaction."], 10.0)
		"buff_end":
			var sp_e := str(m.get("spell", "")).substr(0, 60)
			_turn_saves = _turn_saves.filter(func(h): return not (str(h.get("attack", "")) == sp_e and str(h.get("from_dev", "")) == from))
			_cond_ended(sp_e, from)
			var free: Array = load("res://core/play.gd").free_held(ch, sp_e, from) if not ch.is_empty() else []  # its condition on this player (Entangle)
			if not _my_woke.is_empty():
				_my_woke.conds = _my_woke.conds.filter(func(c): return not (c.spell == sp_e and c.by == from))
			for k in _hits:  # …nor does the Undo of a later save against it put it back (_fix)
				var past: Dictionary = U.dg(_hits[k], "ended")
				if past.has("rec") and str(past.rec.get("by", "")) == from and str(past.rec.get("attack", "")).substr(0, 60) == sp_e:
					past["holds"] = {}
			if free.size():
				_saved()
				_conds_at = 0
				if is_inside_tree():
					_tell_sheets(0)
				say("cond", "%s ended: you're not %s any more." % [sp_e, _and(free).to_lower()], 6.0)
			var gone: Array = load("res://core/item_play.gd").end_spell(ch, sp_e, from, m.get("undo", false) == true) if not ch.is_empty() else []
			if gone.size():
				_saved()
				if is_inside_tree():
					_tell_sheets(0)
				var tired: String = load("res://core/item_play.gd").lethargy(ch)
				if load("res://core/item_play.gd").records(ch).any(func(r): return str(r.get("kind", "")) == "spell" and str(r.get("name", "")) == str(gone[0])):
					return  # another caster's is still on (two clerics' Bless)
				say("buff", "%s ended%s.%s" % [str(gone[0]), "" if str(gone[0]) == "Warding Bond" or m.get("undo", false) == true else ": its caster stopped concentrating", (" %s: you can't move or act until your next turn is over." % tired) if tired != "" else ""], 8.0 if tired != "" else 6.0)
		"hit":
			# From the DM; or a player's area spell that caught this one (ui/area_place.gd), whose
			# save this device rolls (take_hit).
			if m.get("h") is Dictionary and (from == dm_device() or m.h.get("area", false) == true) and not ch.is_empty() and not is_dm_profile(ch):
				_hit_in(m.h)
		"found":
			# The DM: a creature found this player, who was hidden (core/hide.gd).
			if from == dm_device() and not ch.is_empty() and not is_dm_profile(ch):
				_found_in(str(m.get("by", "")).left(40), m.get("back", false) == true)
		"heal":
			# Another player's Healing Light, potion or Bardic Inspiration (send_heal).
			if m.get("g") is Dictionary:
				_heal_in(m.g)
		"buff_used":
			# The one I cast it on used it up (2014's Guidance, Resistance): "the spell then ends".
			var sp_u := str(m.get("spell", "")).substr(0, 60)
			if _buff_sent.get(sp_u) is Dictionary and _buff_sent[sp_u].has(from) and load("res://core/play.gd").concentration(ch) == sp_u:
				load("res://core/play.gd").end_concentration(ch)
				_saved()
				if is_inside_tree():
					_tell_sheets(0)
				say("buff", "Your %s was used, so it's over." % sp_u, 6.0)
		"buff_gone":
			# A Dispel Magic ended my spell on that player (dispelled), or they did (_broke_watch).
			var sp_g := str(m.get("spell", "")).substr(0, 60)
			_held_back(str(load("res://core/play.gd").concentration(ch)))  # (this app was opened again, and it waited for that)
			if _buff_sent.get(sp_g) is Dictionary:
				_buff_sent[sp_g].erase(from)
				if (_buff_sent[sp_g] as Dictionary).is_empty():
					_buff_sent.erase(sp_g)
				_held_keep()
				var whose: Array = players().filter(func(p): return str(p.get("id", "")) == from)
				_conc_empty(sp_g, str(whose[0].name) if whose.size() else "them", str(m.get("why", "")))
		"buff_tok":
			# The DM: a player's Beacon of Hope on a creature (send_buff_token).
			if is_dm() and m.get("b") is Dictionary:
				_buff_tok_in(m.b, from)
		"dispel":
			if m.get("d") is Dictionary:
				_dispel_in(m.d, from)
		"put_out":
			_put_out_in(str(m.get("spell", "")).left(60), "Daylight" if str(m.get("by", "")) == "Daylight" else "A Darkness", str(m.get("glow", "")).left(24))
		"dispel_left":
			if m.get("d") is Dictionary and is_inside_tree():
				for sh in get_tree().get_nodes_in_group("cc_sheets"):
					if is_same(sh.ch, ch) and not sh.area:
						sh.dispel_left(from, m.d)
						break
		"dispel_tok":
			if is_dm() and m.get("d") is Dictionary:
				_dispel_tok_in(m.d)
		"heal_tok":
			# The DM: a player healed a creature on the map (send_heal_token).
			if is_dm() and m.get("g") is Dictionary:
				_heal_tok_in(m.g)
		"heal_fix":
			# The DM took back a heal this player got (fix_heal).
			if from == dm_device():
				_heal_fix_in(str(m.get("id", "")))
		"heal_back":
			# The DM took back a heal this player cast: what it cost comes back (fix_heal).
			if from == dm_device():
				_heal_back_in(str(m.get("id", "")))
		"check_ask":
			if from == dm_device() and m.get("q") is Dictionary:
				_check_in(m.q)
		"check_off":
			if from == dm_device():
				_check_off(str(m.get("id", "")), m.get("typed", false) == true)
		"save_wait":
			# A player rolls their own save for an area spell: the DM's card shows it waiting.
			if is_dm() and m.get("w") is Dictionary:
				if m.w.get("from_card", false) and _card_shows(str(m.w.get("hid", ""))):
					return  # asked from a monster's card that's open: it shows there (ui/dm_card.gd _asked_rows)
				var th: Dictionary = load("res://ui/themes.gd").get_theme(str(ch.get("display", {}).get("theme", "obsidian")) if ch.get("display") is Dictionary else "obsidian")
				load("res://ui/hit_card.gd").save_wait(get_tree(), th, m.w, self)
		"save_num":
			# The DM typed the number this player said: their pad closes with it.
			if from == dm_device():
				var pad = _save_pads.get(str(m.get("id", "")))
				if pad != null and is_instance_valid(pad):
					pad._finish({"n": int(m.get("n", 0)), "dm": true})
				elif _save_pads.has(str(m.get("id", ""))) and int(m.get("n", 0)) > 0:
					_typed[str(m.id)] = int(m.n)  # not asked yet (their Shield card is up): used then
		"fight_cond":
			# From the DM, or from the host that keeps the fight (it passes them on in its own name).
			if from == dm_device() or from == my_id() or (host_device != "" and from == host_device):
				_fight_cond_in(str(m.get("n", "")), m.get("on", false) == true, m.get("undo", false) == true, str(m.get("why", "")).substr(0, 80), clampi(int(m.get("secs", 0)), 0, 86400))
		"hit_fix":
			if from == dm_device():
				var fid := str(m.get("id", ""))
				if not _hits.has(fid) and log_entry(fid).get("ask", false) == true and not log_entry(fid).has("taken") and int(m.get("back", -1)) < 0:
					_skip_save(fid, str(m.get("why", "")))  # not rolled yet: it won't be
				else:
					_fix(fid, int(m.get("back", -1)), str(m.get("why", "")), U.dg(m, "how"))
		"react":
			if is_dm() and m.get("r") is Dictionary:
				_react_ui(m.r)
		"attack":
			if is_dm() and m.get("r") is Dictionary:
				_attack_ui(m.r)

func _react_ui(r: Dictionary) -> void:
	react_came.emit(r)
	if is_inside_tree():
		load("res://ui/hit_card.gd").react(get_tree(), _my_theme(), r, self)

func _my_theme() -> Dictionary:
	return load("res://ui/themes.gd").get_theme(str(ch.get("display", {}).get("theme", "obsidian")) if ch.get("display") is Dictionary else "obsidian")

# This player rolled a death save (ui/death_saves.gd roll; r from core/play.gd death_save): it
# shows on their turn strip, goes in the history, and the DM's device shows it (_log_merge).
func death_saved(r: Dictionary) -> void:
	var tu := my_turn()
	if not tu.is_empty():
		tu["dsave"] = r
	log_put({"k": "dsave", "who": char_name(ch), "dev": my_id(), "d": int(r.get("d", 0)), "said": str(r.get("said", "")),
		"success": int(r.get("success", 0)), "fail": int(r.get("fail", 0)), "state": str(r.get("state", "")), "real": r.get("real", false) == true,
		"at": Time.get_unix_time_from_system()})
	_saved()
	turn_changed.emit()

# This device's character takes a hit: resistance halves it, immunity stops it, vulnerability
# doubles it; temporary HP soaks it first (Play.damage). The card shows; the sheet redraws.
# A hit for this character. With a save to make and real dice chosen (the roll pad; last night's
# downside: an ally's save in a Fireball was always the app's), the player rolls it first; closing
# the pad lets the app roll.
func _hit_in(h: Dictionary) -> void:
	h["_mine"] = is_my_turn()  # hit on your own turn: "its next turn" is the one after (_rider_op)
	if h.get("ask", false) == true:
		_save_pads[str(h.get("id", ""))] = null  # on its way: no "Roll my save" in the history meanwhile
		# The DM asks for a turn's save this phone was late with, and it has asked since.
		var twin := again_line(str(h.get("again_of", "")), str(h.get("for", "")), str(h.id))
		if not twin.is_empty() and twin.get("undone", false) != true:
			_skip_save(str(h.id), "Asked already")
			_skipped.erase(str(h.id))
			_save_pads.erase(str(h.id))
			return
	if not _again_of(str(h.get("again_of", ""))).is_empty():
		_again_fill(h, _again_of(str(h.again_of)))
	await _fx_wait(h)
	if not is_inside_tree():
		return
	# Web, Stinking Cloud: the save is for one who starts their turn in it, so it's asked then (_buzz_turn).
	if h.get("at_turn", false) == true and in_fight() and not my_entry().is_empty():
		h.erase("fx_wait")
		_turn_saves.append(h)
		say("save", "You're in %s: you save as your turn starts, if you're still in it." % str(h.get("from", "it")), 8.0)
		return
	var sab := str(h.get("save_ab", "")).substr(0, 3).to_lower()
	var asked: bool = h.get("ask", false) == true  # the DM's call for a save
	# Every save asks (the user, 2026-12-11: "the saves needs to ask, roll on device or enter a rolled
	# dice number"): the DM's call, and a save against another player's spell (their Fireball) too,
	# which the app used to roll unasked unless Settings had real dice. The same card: Roll, or I rolled.
	var rolls: bool = sab != "" and int(h.get("dc", 0)) > 0
	# Unconscious, Paralyzed, Petrified, Stunned: a STR or DEX save fails by itself (both years), so
	# no pad to roll on (take_hit says why; Codex's review, 2026-12-15).
	if rolls and (as_dev != "" or str(load("res://core/play.gd").d20_effects(ch, "save", sab).fail) != ""):
		rolls = false  # a test player's: the app rolls it
	# 2024's Sleep: "Creatures that don't sleep, such as elves, or that have Immunity to the Exhaustion condition
	# automatically succeed" (2014's has no save: core/hp_pool.gd).
	if sab != "" and load("res://core/srd_spells.gd").called(str(h.get("attack", ""))) == "Sleep" and str(h.get("save_by", "")) == "" and load("res://core/hp_pool.gd").no_sleep(ch) != "":
		h["save_by"] = load("res://core/hp_pool.gd").no_sleep(ch)
	if str(h.get("save_by", "")) != "":  # Careful Spell: it succeeds, nothing to roll
		rolls = false
	if asked and not await _with_hit(h, rolls):
		return
	_buzz("save" if rolls else "hit")
	if rolls and is_inside_tree():
		var c: Dictionary = load("res://core/engine.gd").compute(ch)
		# Less by 2024's Exhaustion (−2 a level) and Raise Dead's −4 (core/play.gd d20_effects minus):
		# the card and the DM's pad show the bonus with it taken off (Duet's SRD check, 2026-12-17).
		var b := int(c.get("saves", {}).get(sab, {}).get("total", 0)) - int(load("res://core/play.gd").d20_effects(ch, "save", sab).minus) + save_cover(h)
		var th: Dictionary = load("res://ui/themes.gd").get_theme(str(ch.get("display", {}).get("theme", "obsidian")) if ch.get("display") is Dictionary else "obsidian")
		var what := str(h.get("attack", "")) if str(h.get("attack", "")) != "" else str(h.get("from", ""))
		# The DM sees it waiting, and may type the number the player says out loud (the user's pick,
		# 2026-12-08: A in mockups/shots/app/dm-save-wait-options.png); that closes this pad.
		var hid := str(h.get("id", ""))
		if dm_device() != "" and dm_device() != my_id():
			# The DM's call: the card on the DM's screen is the trap's or the monster's ("A pit trap · DEX save ×2").
			var who := str(h.get("from", "")) if asked else str(h.get("who", ""))
			var w_what := (str(h.get("attack", "")) if str(h.get("attack", "")) != "" else sab.to_upper() + " save") if asked else what
			_route(dm_device(), {"t": "save_wait", "w": {"hid": hid, "dev": my_id(), "who": who, "what": w_what,
				"to": str((ch.identity as Dictionary).get("name", h.get("to", ""))) if ch.get("identity") is Dictionary else str(h.get("to", "")),
				"ab": sab, "dc": int(h.dc), "bonus": b, "half": h.get("half", true), "only": h.get("save_only", false) == true,
				"from_card": h.get("from_card", false) == true,
				# For the DM's "Type the number" pad (ui/hit_card.gd save_pad_note): Evasion's words, a halfling's 1.
				"ev": load("res://core/play.gd").evasion(ch, sab, h.get("half", true) == true), "luck": load("res://core/play.gd").lucky(ch)}})
		var r: Dictionary = {"n": int(_typed[hid]), "dm": true} if _typed.has(hid) else {}
		_typed.erase(hid)
		if r.size() and h.get("told") is Dictionary:
			load("res://ui/hit_card.gd").hit(get_tree(), ch, h.told)  # its damage hasn't been said yet
		if r.is_empty():
			load("res://ui/roll_box.gd").drop_save(get_tree(), sab)
			var p = load("res://ui/save_ask.gd").new()
			p.setup(th, ch, h, sab, b, get_tree())
			get_tree().root.add_child(p)
			_save_pads[hid] = p
			r = await p.done
		_save_pads.erase(hid)
		if r.get("skip", false) == true:
			return  # the DM: no save after all (_skip_save)
		if r.has("n"):
			h["save_d"] = int(r.n)
			h["save_app"] = r.get("app", false) == true
			h["save_how"] = str(r.get("how", ""))
			# The card offered what can still help this roll (ui/save_ask.gd _again): Bless's d4 rolled there to
			# say whether it fails, a bard's die if it was used, and what else was added (Indomitable's level).
			if int(r.get("b4", 0)) > 0:
				h["save_b4"] = int(r.b4)
			if int(r.get("insp", 0)) > 0:
				h["save_insp"] = int(r.insp)
			if r.get("plus") is Array:
				h["save_plus"] = r.plus
			if r.get("made", false):
				h["save_sure"] = true
		elif r.get("fail", false) == true:
			h["save_give"] = true
	take_hit(h)

# A monster's hit that asks for a save too (core/monster_saves.gd; the user's pick, 2026-12-25: "The bite asks by
# itself"). The hit lands first; its red card shows only when there's a reaction to offer (or it dropped them), and
# the save waits till that closes: a Shield that made it miss leaves no save. Else one card, the save's, says both:
# h.told, for ui/save_ask.gd. False: no save after all.
var _told := {}  # a hit that landed with its save on the way: its id → the hit (its card is the save's)
var _skipped := {}  # the saves the DM called off before they were asked
var _typed := {}  # the d20s the DM typed or rolled before they were asked: the save's id → the number

func _with_hit(h: Dictionary, rolls: bool) -> bool:
	var hid := str(h.get("id", ""))
	var wid := str(h.get("with", ""))
	var card = load("res://ui/hit_card.gd")
	if wid != "":
		var hit: Dictionary = _told.get(wid, {})
		_told.erase(wid)
		if not hit.is_empty():
			if rolls:
				h["told"] = hit
			else:
				card.hit(get_tree(), ch, hit)  # nothing to roll: the hit's own card after all
		while is_inside_tree() and card.up_for(wid) and not _skipped.has(hid):
			await get_tree().create_timer(0.1).timeout
		if not is_inside_tree():
			return false
		var why := ""
		if log_entry(wid).get("undone", false) == true or _missed.has(wid):
			why = "The hit was undone" if not _missed.has(wid) else str(_missed[wid])
		elif load("res://core/play.gd").death_state(ch) == "dead":
			why = "Dead"
		if why != "" and not _skipped.has(hid):
			_skip_save(hid, why)
	if _skipped.has(hid):
		_skipped.erase(hid)
		_save_pads.erase(hid)
		return false
	return true

var _missed := {}  # a hit this player's own reaction made miss (Shield): its id → by what

# The save won't be rolled: the DM's Skip, or its hit is undone. An open card closes.
func _skip_save(hid: String, why: String) -> void:
	_skipped[hid] = true
	log_put({"id": hid, "k": "hit", "undone": true, "skipped": true, "why": why})
	var pad = _save_pads.get(hid)
	if pad != null and is_instance_valid(pad):
		_skipped.erase(hid)
		pad._finish({"skip": true})

# The hit's save never came (a message lost): its own card, late.
func _told_late(wid: String) -> void:
	await get_tree().create_timer(3.0).timeout
	if is_inside_tree() and _told.has(wid):
		var hit: Dictionary = _told[wid]
		_told.erase(wid)
		load("res://ui/hit_card.gd").hit(get_tree(), ch, hit)

# "It can repeat the saving throw at the end of each of its turns": kept in this character's state.turnSaves as
# {uid: the hit that did it, conds, ab, dc, hide, from, from_id, art, attack, then: what a second failure does,
# not: the turn it doesn't count for, by: whose concentration holds it, with: what else that ends with it (Prone), f: the fight it's in, does: what it does in words, when no condition goes with it (a copper dragon's
# Slowing Breath), till: the round it's over in, since: the turn it began on (none from an older app), turns: false when it isn't saved against as turns end, hurt: each
# time they take damage ("plain", "adv", "ours"), unseen: only out of the caster's sight, three: {then}, till three of a kind,
# count: {its save's id: made}}, and asked here as their turn ends (_buzz_turn).
var _again_key := ""

func _again_turns() -> void:
	if not (ch is Dictionary) or ch.is_empty() or is_dm_profile(ch):
		return
	var mine := _turn_key() if is_my_turn() else ""
	if mine == _again_key:
		return
	var was := _again_key
	if was != "" and _turn_fight(was) == "waits":
		return
	_again_key = mine
	var l: Array = U.dg(ch, "state").get("turnSaves", []) if U.dg(ch, "state").get("turnSaves") is Array else []
	if l.is_empty() or was == "":
		return
	if _turn_fight(was) != "here":  # the fight is over
		ch.state.erase("turnSaves")
		_saved()
		return
	if not _turn_past(was):
		return  # the DM's Undo of a Next
	var asks := []  # each has its line before the first card opens: the DM's screen knows they're coming
	for r in l.duplicate():
		if not _still_held(r):
			_again_drop(str(r.get("uid", "")))
			continue
		if str(r.get("not", "")) == was or r.get("turns", true) == false or not again_line(str(r.uid), was).is_empty():
			continue
		if dids().has("%s|save|%s|%s" % [was, str(my_any_entry().get("id", "")), str(r.uid)]):
			continue  # the DM asked for it, or said not this time, this phone asleep (core/turn_due.gd _missed)
		if r.get("unseen", false) == true and not _out_of_sight(str(r.get("from_id", ""))):
			continue
		var h := {"id": new_id(), "for": was, "to_dev": my_id(), "to": char_name(ch), "from": str(r.get("from", "")), "from_id": str(r.get("from_id", "")), "art": str(r.get("art", "")),
			"attack": str(r.get("attack", "")), "dmg": 0, "type": "", "half": false, "save_only": true, "save_ab": str(r.get("ab", "con")), "dc": int(r.get("dc", 10)),
			"hide_dc": r.get("hide", false) == true, "ask": true, "again_of": str(r.uid)}
		_again_fill(h, r)
		var e: Dictionary = h.duplicate()
		e.merge({"k": "hit", "at": Time.get_unix_time_from_system()})
		log_put(e)
		_save_pads[str(h.id)] = null  # (its card comes: no "Roll my save" in the history)
		asks.append(h)
	for h in asks:
		if _again_on(str(h.again_of)):
			await _hit_in(h)
		else:  # over while an earlier card was open
			_skip_save(str(h.id), AGAIN_OVER)
			_skipped.erase(str(h.id))
			_save_pads.erase(str(h.id))

# What a save against that one always has, whoever asks for it: this phone as a turn ends, or the DM.
func _again_fill(h: Dictionary, r: Dictionary) -> void:
	if r.get("heavy", false) == true:
		h["heavy"] = true  # 2024's Heightened Spell: every save against it
	if r.get("sight", false) == true and _in_sight(str(r.get("from_id", ""))):
		h["sight"] = true
	if r.has("conc"):  # a spell's, over when its caster stops concentrating
		h.merge({"conc": true, "from_dev": str(r.conc)}, true)
	if str(h.get("for", "")).contains("/"):
		r["last"] = str(h["for"])  # that turn's is asked for (core/turn_due.gd _missed)

# "With disadvantage if the tarrasque is within line of sight": it's up, and no wall between (core/walls.gd).
func _in_sight(id: String, me: Dictionary = load("res://ui/table_map.gd").my_token(self)) -> bool:
	var it := table_token(id)
	return not it.is_empty() and int(it.get("hp", 1)) > 0 and not me.is_empty() and not load("res://ui/target_pick.gd").walled(Walls.sight_walls(host_rec(), "aim"), me, it, true)

# "If the creature ends its turn in a space where it doesn't have line of sight to you" (Fear, both years): a wall between.
# With no map, or one of them not on it, nobody knows: not asked by itself.
func _out_of_sight(id: String, me: Dictionary = load("res://ui/table_map.gd").my_token(self)) -> bool:
	return not table_token(id).is_empty() and not me.is_empty() and not _in_sight(id, me)

# The last save asked against what that hit did (uid) for this damage or this turn's end (why), one taken back only when
# there's no other; {} for none. but: not this one.
func again_line(uid: String, why: String, but := "") -> Dictionary:
	var off := {}
	for i in range(combat_log.size() - 1, -1, -1) if uid != "" and why != "" else []:
		var e = combat_log[i]
		if e is Dictionary and str(e.get("again_of", "")) == uid and str(e.get("for", "")) == why and str(e.get("id", "")) != but:
			if e.get("undone", false) != true:
				return e
			if off.is_empty():
				off = e
	return off

# What has this character save each time they take damage (Hideous Laughter, a Dominate spell), as it hurts them now: for the
# DM's line (core/turn_due.gd _players). Not what this same hit put on.
func _hurt_under(hid: String) -> Array:
	var l: Array = U.ag(U.dg(ch, "state"), "turnSaves")
	return l.filter(func(r): return str(r.get("hurt", "")) != "" and str(r.get("uid", "")) != hid and _still_held(r)).map(func(r): return str(r.uid))

# One of three (Flesh to Stone) taken back: only its own comes off the count; when a later one ended it, it's as that one
# found it, less this. (Not when this was of the other kind: there are three still.)
func _three_less(id: String, was: Dictionary, why: String) -> void:
	var uid := str(was.get("three", ""))
	if uid == "" or was.has("rec") or log_entry(uid).get("undone", false) == true:
		return
	if _again_of(uid).is_empty():
		for k in _hits.keys():
			var x: Dictionary = U.dg(_hits[k], "ended")
			if k != id and str(U.dg(x, "rec").get("uid", "")) == uid:
				if log_entry(k).get("saved", false) != log_entry(id).get("saved", false):
					U.dg(x.rec, "count").erase(id)
					break
				_fix(k, -1, why)
				if not _again_of(uid).is_empty():
					U.dg(_again_of(uid), "count")[k] = log_entry(k).get("saved", false) == true
				_hits[k].erase("undone")
				_hits[k]["ended"] = {"three": uid}
				log_put({"id": k, "k": "hit", "undone": false, "why": ""})
				break
	if not _again_of(uid).is_empty():
		U.dg(_again_of(uid), "count").erase(id)
		_saved()

# Whether that hit still holds this character in what it did.
func _still_held(r: Dictionary) -> bool:
	if str(r.get("f", "")) != "" and str(r.f) != str(my_fight().get("id", "")):
		return false  # that fight is over
	if r.has("does"):
		return int(my_fight().get("round", 0)) < int(r.get("till", 0))
	return (r.get("conds", []) as Array).any(func(c): return Fight.holds_of(my_any_entry(), str(c)).any(func(x): return str(x.get("uid", "")) == str(r.get("uid", ""))))

# The same as its save is answered: its card may have been open a while, and the spell ended or damage woke them
# meanwhile (this sheet knows first, the fight a moment later).
const AGAIN_OVER := "It was over already"

func _again_on(uid: String) -> bool:
	var r := _again_of(uid)
	if r.is_empty() or r.has("does"):
		return not r.is_empty() and _still_held(r)
	var e := my_any_entry()
	return (r.get("conds", []) as Array).any(func(c): return load("res://core/play.gd").has_condition(ch, str(c)) and (e.is_empty() or Fight.holds_of(e, str(c)).any(func(x): return str(x.get("uid", "")) == uid)))

# An open card for one that's over closes by itself.
func _again_shut() -> void:
	for k in _save_pads.keys():
		var uid := str(log_entry(k).get("again_of", ""))
		if uid != "" and is_instance_valid(_save_pads[k]) and not _again_on(uid):
			_skip_save(k, AGAIN_OVER)

func _again_of(uid: String) -> Dictionary:
	for r in (U.dg(ch, "state").get("turnSaves", []) if U.dg(ch, "state").get("turnSaves") is Array else []):
		if str(r.get("uid", "")) == uid and uid != "":
			return r
	return {}

func _again_drop(uid: String) -> void:
	if ch.get("state") is Dictionary and ch.state.get("turnSaves") is Array:
		ch.state.turnSaves = (ch.state.turnSaves as Array).filter(func(r): return str(r.get("uid", "")) != uid)
		if (ch.state.turnSaves as Array).is_empty():
			ch.state.erase("turnSaves")

# What that hit put on is over (its save made, or a second failure's worse one instead). The ones that came off.
func _again_over(r: Dictionary, but := []) -> Array:
	var Play = load("res://core/play.gd")
	var uid := str(r.get("uid", ""))
	var off: Array = (r.get("conds", []) + U.ag(r, "with")).filter(func(c): return not c in but and Play.has_condition(ch, c))
	for c in off.duplicate():
		if _cond_less(str(c), uid):
			off.erase(c)  # something else still holds them in it
		else:
			Play.set_condition(ch, str(c), false)
	_again_drop(uid)
	return off

# A condition from a hit's save, as the fight keeps it: its rounds, whose turn ends it, what wakes them, the save again.
func _rider_op(h: Dictionary, cf: String) -> Dictionary:
	var left := int(h.get("cond_left", -1)) if cf != "Prone" or not h.has("rider") else -1
	var its: bool = str(h.get("cond_till", "")) == "its"
	if left == 1 and h.has("rider") and not its and h.get("cond_turn", false) != true and h.get("_mine", false) == true and is_my_turn():
		left = 2  # this turn's end isn't "the end of its next turn" (over already when they answered late: the next one is)
	var op := {"op": "cond", "id": str(my_entry().get("id", "")), "n": cf, "on": true, "left": clampi(left, 1, 100) if left > 0 else -1, "uid": str(h.get("id", "")),
		# (A drow's bolt, a pseudodragon's sting: damage wakes them, and they're still Poisoned.)
		"wake": h.get("cond_wake", false) == true and not (cf == "Poisoned" and str(h.get("cond_fail", "")).contains("Unconscious"))}
	if its and h.get("_mine", false) == true:
		op.merge({"till": "its", "till_by": str(op.id)})  # (asked before their turn, it lasts through that one)
	elif cf != "Prone" and not its and str(h.get("cond_till", "")) != "":
		op.merge({"till": str(h.cond_till), "till_by": str(h.get("from_id", ""))})
	elif cf != "Prone" and str(h.get("till", "")) in ["start", "end"]:  # a friend's spell (Color Spray, Sunbeam)
		op.merge({"till": str(h.till), "till_by": Reminders.id_of_dev(self, str(h.get("from_dev", "")))})
	if cf != "Prone" and str(h.get("cond_again", "")) != "":
		op["again"] = str(h.cond_again) if h.get("hide_dc", false) != true else RegEx.create_from_string(", DC \\d+").sub(str(h.cond_again), "")  # (every screen reads it)
		if U.dg(h, "rider").get("next", false) == true and U.dg(h.rider, "then").size():
			op["then"] = h.rider.then  # (a medusa's gaze: what the reminder says a second failure does)
		op["of"] = _of_hit(h)
	op.merge(U.dg(h, "held_by"))  # a second failure's (Petrified), held by what held the first
	return op

# What a hit's condition is from, as its line and the fight keep it (core/turn_due.gd cause): {} when its phone didn't say.
func _of_hit(h: Dictionary) -> Dictionary:
	return {"n": str(h.get("attack", "")).left(60), "magic": h.get("magic", false) == true, "ed": str(h.ed).left(4)} if str(h.get("ed", "")) != "" else {}

# The saves that wait for this player's turn to start (_hit_in at_turn), one after the other. An area on the map asks
# again at the start of every turn begun in it, as a creature's does (_zones_turn), till its spell ends (buff_end;
# not Zone of Truth: no concentration, so nothing would say it's over).
var _turn_saves: Array = []

func _turn_saves_go() -> void:
	var due := _turn_saves
	_turn_saves = []
	var me := table_token(str(my_entry().get("id", "")))
	for m in load("res://core/lying.gd").drifts(self, me):
		log_put({"id": m[0]}.merged(m[1]))
		say("cond", "Your %s moves 10 ft away from you." % str(log_entry(m[0]).get("name", "cloud")), 5.0)
	for e in _zones_back():
		if not due.any(func(h): return str(h.get("from_dev", "")) == str(e.dev) and str(h.get("attack", "")) == str(e.name)):
			var r := _zone_ask(e)
			due.append(r.merged({"from": "%s's %s" % [str(e.get("who", "")), str(e.name)], "to": char_name(ch), "from_dev": str(e.dev), "cond_fail": ", ".join(U.ag(r, "cond")), "asked": true}, true))
			due[-1].erase("cond")
	var go := []
	for h in due:
		var line := _zone_line(str(h.get("from_dev", "")), str(h.get("attack", "")))
		var a := _zone_shape(line, str(h.get("ed", "2014")))
		if a.is_empty() or me.is_empty() or h.get("conc", false) != true:
			if h.get("asked", false) != true:  # (a held area's own ask is for who stands in it: with no token, nobody knows)
				go.append(h)  # aimed at them, with no map: once
			continue
		var next: Dictionary = h.duplicate(true)
		next["asked"] = true
		_turn_saves.append(next)
		var conds := Array(str(h.get("cond_fail", "")).split(", ", false)).filter(func(c): return c != "Prone")
		if not _in_zone(me, a, _wholly(str(h.get("attack", "")), h)) or (conds.size() and conds.all(_caught_by.bind(str(h.get("attack", ""))))):  # out of it, or caught in it already (Web)
			if h.get("asked", false) != true:
				log_put({"id": str(h.id), "k": "hit", "undone": true, "skipped": true, "why": "Not in it as their turn started"})
			continue
		var was := _zone_asked(str(me.id), str(line.id))  # (this app was closed on this very turn: not asked twice)
		if was != "" and log_entry(was).has("taken"):
			continue
		if was != "":
			h["id"] = was
		elif h.get("asked", false) == true:  # a later turn's: a line of its own
			h["id"] = new_id()
			log_put({"id": h.id, "k": "hit", "from": str(h.get("from", "")), "to": str(h.get("to", "")), "to_dev": my_id(), "area": true, "attack": str(h.get("attack", "")),
				"dmg": int(h.get("dmg", 0)), "type": str(h.get("type", "")), "save_only": h.get("save_only", false) == true, "save_ab": str(h.get("save_ab", "")), "dc": int(h.get("dc", 0)),
				"at": Time.get_unix_time_from_system()})
		if was == "":
			due_did("%s|zone|%s|%s" % [_turn_key(), str(me.id), str(line.id)], {"t": "asked", "hits": [str(h.id)]})
		go.append(h)
	for h in go:
		h.erase("at_turn")
		h.erase("asked")
		await _hit_in(h)

# This player has that condition from this very spell: not one something else put on.
func _caught_by(c: String, spell: String) -> bool:
	var Play = load("res://core/play.gd")
	if not Play.has_condition(ch, c):
		_cond_by.erase(c)  # (broken free: what held them then says nothing of the next time)
		return false
	return Fight.held_from(my_entry(), c, spell) or (Play.holds(ch, c) + _cond_by.get(c, [])).any(func(h): return str(h.get("spell", "")) == spell)

var _save_pads := {}  # hit id → the roll pad open for its save (_hit_in), for the DM's number

# A save the DM asked of this device that it never rolled: no pad open for it, nothing taken
# (ui/combat_log.gd "Roll my save", the player's backup; the user, 2026-12-11).
func save_missed(e: Dictionary) -> bool:
	return str(e.get("k", "")) == "hit" and e.get("ask", false) == true and str(e.get("to_dev", "")) == my_id() and my_id() != "" \
		and not e.has("taken") and not e.get("undone", false) and not _save_pads.has(str(e.get("id", "")))

# Rolls it from its history line, as the card would have (_hit_in: the player's dice or the app's).
func roll_missed(hid: String) -> void:
	var e := log_entry(hid)
	if e.is_empty() or not save_missed(e):
		return
	var h: Dictionary = e.duplicate(true)
	h.erase("k")
	_hit_in(h)

# Whether a monster's card on this device's map shows this asked save (ui/map_view.gd asked_open).
func _card_shows(hid: String) -> bool:
	for mv in get_tree().get_nodes_in_group("cc_maps"):
		if mv.has_method("asked_open") and mv.asked_open(hid):
			return true
	return false

# The DM typed the number a player said for their save (ui/hit_card.gd save_wait).
func send_save_num(device: String, hid: String, n: int) -> void:
	_route(device, {"t": "save_num", "id": hid, "n": n})

# The cover a hit's save has: +2 or +5 on a DEX save, nothing on another (core/cover.gd; both years).
static func save_cover(h: Dictionary) -> int:
	return int(h.get("cover", 0)) if str(h.get("save_ab", "")).substr(0, 3).to_lower() == "dex" and int(h.get("cover", 0)) in [2, 5] else 0

func take_hit(h: Dictionary) -> void:
	if str(h.get("again_of", "")) != "" and not _again_on(str(h.again_of)):
		_skip_save(str(h.get("id", "")), AGAIN_OVER)
		_skipped.erase(str(h.get("id", "")))
		return
	var Play = load("res://core/play.gd")
	var Rules = load("res://core/engine.gd")
	var c: Dictionary = Rules.compute(ch)
	var st: Dictionary = Play._state(ch)
	var hp0 := int(c.hitPoints.current)
	var temp0 := int(st.get("tempHp", 0) if st.get("tempHp") != null else 0)
	var sh0: Dictionary = Play.shape(ch).duplicate()
	var dmg := maxi(0, int(h.get("dmg", 0)))
	var ty := str(h.get("type", "")).strip_edges().capitalize()
	# Another player's spell with a second part of another type (Ice Storm's cold): halved on its own on
	# a save, and through this character's resistances on its own (Duet's SRD gaps, 2026-12-20, #7).
	var dmg2 := maxi(0, int(h.get("dmg2", 0)))
	var ty2 := str(h.get("type2", "")).strip_edges().capitalize()
	# A rider of its own type, inside dmg (core/play.gd hit_parts: Hex's necrotic beside a sword's
	# slashing): halved and through the resistances on its own, as the DM's card does (the audit, 2026-12-22).
	var parts: Array = Play.hit_parts(h)
	dmg -= Play.parts_sum(parts)
	ty = Play.own_type(h, parts).capitalize()
	var note := ""
	var only: bool = h.get("save_only", false) == true  # a save with nothing to take (a trap that knocks you prone)
	# A spell with a saving throw (a player's Fireball): this character's own save, d20 + bonus.
	var sab := str(h.get("save_ab", "")).substr(0, 3).to_lower()
	if sab != "" and int(h.get("dc", 0)) > 0:
		var fx: Dictionary = Play.d20_effects(ch, "save", sab, "", save_more(sab, h))
		var d := int(h.get("save_d", 0))  # the player's own die (_hit_in), else the app's
		var own: bool = d > 0 and not h.get("save_app", false)
		var how := str(h.get("save_how", ""))
		if d <= 0:
			# The app's die: two, kept higher or lower, when something gives advantage or disadvantage
			# (Restrained: a DEX save at disadvantage).
			d = randi_range(1, 20)
			var a2: bool = fx.adv.size() > 0
			var b2: bool = fx.dis.size() > 0
			var dice := [d]
			if a2 != b2:
				dice.append(randi_range(1, 20))
			# A halfling's 1 rolled again (core/play.gd luck_dice), one die of the two.
			var lk: Dictionary = Play.luck_dice(ch, "save", dice, ("adv" if a2 else "dis") if a2 != b2 else "")
			if not lk.is_empty():
				dice = lk.dice
			if a2 != b2:
				how = "%s: %d and %d" % ["advantage" if a2 else "disadvantage", int(dice[0]), int(dice[1])]
				d = maxi(int(dice[0]), int(dice[1])) if a2 else mini(int(dice[0]), int(dice[1]))
			else:
				d = int(dice[0])
			if not lk.is_empty():
				how = ", ".join([how, str(lk.said)].filter(func(x): return x != ""))
		var b := int(c.get("saves", {}).get(sab, {}).get("total", 0))
		var mn := int(fx.minus)  # 2024's Exhaustion, Raise Dead's −4: off the roll (SRD 5.1 and 5.2)
		# Bless (or a Potion of Heroism): +1d4 on saving throws, the DM's call and another player's
		# spell too (both years; Duet's six-area check, 2026-12-17: only the sheet's own save had it).
		# The app's d4, kept on the hit so a second look gives the same.
		var b4 := 0
		if load("res://core/item_play.gd").bless(ch) != "":
			b4 = int(h.get("save_b4", 0)) if int(h.get("save_b4", 0)) > 0 else randi_range(1, 4)
			h["save_b4"] = b4
		# What the player added on the save card (ui/save_ask.gd _again): a bard's die, and Indomitable's level,
		# Dark One's Own Luck.
		var bi := maxi(0, int(h.get("save_insp", 0)))
		var more_n := 0
		var more_said := ""
		for p in h.get("save_plus", []):
			more_n += int(p[0])
			more_said += " + %d %s" % [int(p[0]), str(p[1])]
		var cov := save_cover(h)
		var might: int = load("res://core/class_play.gd").might(ch, "save", sab)  # 2024's Indomitable Might
		var made: bool = h.get("save_sure", false) == true or maxi(might, d + b - mn + b4 + bi + more_n + cov) >= int(h.dc)
		var auto := "By choice" if h.get("save_give", false) == true else str(fx.fail)  # Unconscious, Paralyzed, Petrified, Stunned: STR and DEX saves fail
		var by := str(h.get("save_by", "")).left(40)  # "A chosen creature automatically succeeds" (Careful Spell)
		if by != "":
			made = true
			auto = ""
			h["_d"] = 0
			h["save_said"] = "%s save: succeeds, %s" % [sab.to_upper(), by]
		elif auto != "":
			made = false
			h["_d"] = 0  # no roll for the log
			h["save_said"] = "%s save: fails, %s%s" % [sab.to_upper(), auto.to_lower(), "" if h.get("hide_dc", false) else " (DC %d)" % int(h.dc)]
		else:
			Play.d20_used(ch)
			h["_d"] = d  # for the roll log, below
			h["_b"] = b - mn
			h["_b4"] = b4
			h["_bi"] = bi
			h["_more"] = more_n
			h["_more_said"] = more_said
			h["save_how"] = how
			h["save_said"] = "%s save: %s (%d%s) %s%s%s%s%s = %d%s%s" % [sab.to_upper(), "their d20" if own else "d20", d, (", " + how) if how != "" else "",
				("+ %d" % b) if b >= 0 else ("− %d" % -b), (" − %d %s" % [mn, str(fx.minus_why)]) if mn > 0 else "", (" + %d Bless" % b4) if b4 > 0 else "",
				((" + %d Bardic Inspiration" % bi) if bi > 0 else "") + more_said, (" + %d cover" % cov) if cov > 0 else "", d + b - mn + b4 + bi + more_n + cov,
				(" (Indomitable Might: %d)" % might if might > d + b - mn + b4 + bi + more_n + cov else "") + ("" if h.get("hide_dc", false) else " vs DC %d" % int(h.dc)), ": made it" if made else ": failed"]
		h["save_made"] = made
		# A monster's hit or power (core/monster_saves.gd): what this failure does, by 5 or more or not. One saved
		# against again as a turn ends: it's over, or a second failure does something worse.
		var rec0: Dictionary = _again_of(str(h.get("again_of", "")))
		var rider: Dictionary = h.rider if h.get("rider") is Dictionary else {}
		var worse: Dictionary = rec0.get("then", {}) if not made and rec0.get("then") is Dictionary else {}
		var over: bool = made
		if rec0.has("three"):  # Flesh to Stone, Contagion: till three are made, or three failed
			var l3: Array = U.dg(rec0, "count").values() + [made]
			var n1 := l3.count(true)
			over = n1 >= 3
			worse = {"conds": U.ag(rec0.three, "then")} if l3.size() - n1 >= 3 and U.ag(rec0.three, "then").size() else {}
			h["three_said"] = "%d made, %d failed" % [n1, l3.size() - n1]
			h["save_said"] = "%s; %s so far" % [str(h.save_said), h.three_said]
			if not over and worse.is_empty():
				h["ended"] = {"three": str(rec0.uid)}
				if l3.size() - n1 >= 3:  # the third failure, and it stays for good: no more saves
					h["ended"] = {"rec": rec0.duplicate(true), "holds": {}, "stays": true}
					_again_drop(str(rec0.uid))
					for c0 in rec0.conds:  # (every screen's reminder of it: no save as the turn ends any more)
						for x in Fight.holds_of(my_entry(), str(c0)).filter(func(q): return str(q.get("uid", "")) == str(rec0.uid)):
							fight_op({"op": "cond", "id": str(my_entry().id), "n": str(c0), "on": true, "left": int(x.get("left", -1)), "uid": str(rec0.uid), "of": U.dg(x, "of"), "quiet": true})
				else:
					rec0["count"] = U.dg(rec0, "count").merged({str(h.get("id", "")): made})
		if not rec0.is_empty():
			h["cond_next"] = MonsterSaves.next_words(rec0) if h.get("ended", {}).get("stays", false) != true else ""
		if not rec0.is_empty() and (over or worse.size()):
			var back := {"rec": rec0.duplicate(true), "holds": {}, "round": int(my_fight().get("round", 0))}
			for c1 in rec0.conds + U.ag(rec0, "with"):
				back.holds[c1] = Fight.holds_of(my_any_entry(), str(c1)).filter(func(x): return str(x.get("uid", "")) == str(rec0.uid))
			h["ended"] = back
			for l0 in back.holds.values() if worse.size() else []:
				for x in l0:
					if str(U.dg(x, "by").get("dev", "")).begins_with("m:"):
						h["held_by"] = {"by": str(x.by.dev), "spell": str(x.by.get("spell", ""))}
			h["cond_ended"] = ", ".join(_again_over(rec0, worse.get("conds", [])))
			if made and rec0.has("does"):
				h["does_over"] = str(rec0.does)
			rider = worse
		elif not rec0.is_empty():
			h["cond_stay"] = ", ".join(rec0.conds)
			if rec0.has("does"):
				h["does_stay"] = str(rec0.does)
		if not made and rider.size():
			h["rider"] = rider
			var tot := 0 if auto != "" else maxi(might, d + b - mn + b4 + bi + more_n + cov)
			rider = MonsterSaves.failed_as(h, rider, auto == "" and tot + 5 <= int(h.dc), in_fight() and not my_entry().is_empty())
		# The DM's call put a condition on a failed save (ui/save_call.gd "On a fail, also").
		# Two of them from two rays (Prismatic Spray's 8): "Restrained, Blinded".
		var cfs: Array = Array(str(h.get("cond_fail", "")).split(", ", false))
		if h.get("cond_all", false) == true and cfs.size() and Play.immune_to(ch, cfs[0]) != "":
			cfs = [cfs[0]]  # Hypnotic Pattern: Incapacitated only while Charmed by it
		for cf in cfs:
			var by_sp := str(h.get("conc_sp", h.get("attack", ""))).substr(0, 60) if h.get("conc", false) == true and not (h.get("cond_stays") is Array and cf in h.cond_stays) else ""
			var timed: bool = int(h.get("cond_left", -1)) > 0 and h.get("conc", false) != true and not (cf == "Prone" and h.has("rider"))
			if not made and Play.has_condition(ch, cf):
				_cond_more(cf, str(h.get("id", "")), by_sp, str(h.get("from_dev", "")), true, timed)
				if not timed:
					Play.hold_also(ch, cf, by_sp, str(h.get("from_dev", "")))
				h["cond_also"] = (str(h.cond_also) + ", " if h.has("cond_also") else "") + cf
				# Its own rounds beside the first one's (core/fight.gd hold_two), as on a creature.
				if h.get("conc", false) != true and in_fight() and not Fight._cond_of(my_entry(), cf).is_empty():
					fight_op(_rider_op(h, cf).merged({"who": str(h.get("from_id", ""))}))
			if made or Play.has_condition(ch, cf):
				continue
			var imm: String = Play.immune_to(ch, cf)
			if imm == "" and h.get("magic", false) == true and cf in load("res://core/item_play.gd").FREES:
				imm = load("res://core/item_play.gd").free_of(ch)  # Freedom of Movement, a Ring of Free Action
			if imm != "":
				h["save_said"] = str(h.save_said) + " (immune to %s: %s)" % [cf.to_lower(), imm]
			else:
				var raged: bool = Eff.is_on(ch, "Rage")
				Play.set_condition(ch, cf, true)  # the fight hears of it as any condition does (_fight_tick)
				_cond_more(cf, str(h.get("id", "")), by_sp, str(h.get("from_dev", "")), false, timed)
				if int(h.get("cond_secs", 0)) > 0 and cf != "Prone":
					load("res://core/item_play.gd").cond_for(ch, cf, clampi(int(h.cond_secs), 6, 86400), str(h.get("from", "the DM")).substr(0, 40), str(my_fight().get("id", "")), int(my_fight().get("round", 0)))
				var who := str(h.get("from_id", ""))
				if who == "":
					who = Reminders.id_of_dev(self, str(h.get("from_dev", "")))
				if cf in Reminders.FROM and who != "":
					_cond_src[cf] = who  # "Frightened of Kenny" (core/reminders.gd)
				h["cond_put"] = (str(h.cond_put) + ", " if h.has("cond_put") else "") + cf
				# Another player's spell: off when their concentration ends (buff_end), or after so many of this
				# player's turns (2024 Color Spray); one that stays (Earthquake's Prone) is theirs to end.
				if h.get("conc", false) == true and not (h.get("cond_stays") is Array and cf in h.cond_stays):
					Play.hold_cond(ch, cf, by_sp, str(h.get("from_dev", "")))
				var naps: bool = h.get("cond_wake", false) == true  # 2024 Sleep: damage ends it (wake_me)
				if (int(h.get("cond_left", -1)) > 0 or naps or h.has("cond_again") or h.has("rider")) and in_fight() and not my_entry().is_empty():
					fight_op(_rider_op(h, cf))
				h["save_said"] = str(h.save_said) + " (now %s%s)" % [cf.to_lower(), "; your Rage ends" if raged and not Eff.is_on(ch, "Rage") else ""]
		# It saves again as each of their turns ends (_again_turns).
		if not made and (h.has("cond_again") or h.has("cond_kept")):
			var got: Array = Array((str(h.get("cond_put", "")) + ", " + str(h.get("cond_also", ""))).split(", ", false)).filter(func(x): return x != "Prone")
			var words := "; ".join(h.does) if (rider.get("conds", []) as Array).is_empty() and h.get("does") is Array else ""
			if (got.size() or words != "") and ch.get("state") is Dictionary:
				_again_drop(str(h.get("id", "")))
				var rec := {"uid": str(h.get("id", "")), "conds": got, "ab": sab, "dc": int(h.dc), "hide": h.get("hide_dc", false) == true, "from": str(h.get("from", "")), "from_id": str(h.get("from_id", "")),
					"art": str(h.get("art", "")), "attack": str(h.get("attack", "")), "f": str(my_fight().get("id", "")), "since": _turn_key()}
				for k in ["hurt", "unseen", "three"]:  # a monster's spell (core/monster_saves.gd spell)
					if rider.has(k):
						rec[k] = rider[k]
				if not h.has("cond_again") and not rec.has("unseen"):
					rec["turns"] = false
				if U.ag(rider, "with").size():
					rec["with"] = rider.with
				# 2024's Sleep, a friend's: "at the end of its next turn"; a second failure is Unconscious, the spell's still.
				if h.get("conc", false) == true and h.get("cond_wake", false) == true and got == ["Incapacitated"]:
					rec.merge({"from": str(h.get("who", h.get("from", ""))), "conc": str(h.get("from_dev", "")), "then": {"conds": ["Unconscious"], "wake": true}}, true)
					if h.get("_mine", false) == true and is_my_turn():
						rec["not"] = _turn_key()
				if h.get("conc", false) == true:  # a friend's spell: whose, for the Undo of a save that ended it (_fix)
					rec["by"] = str(h.get("from_dev", ""))
					# What it holds beside them ends with it: 2024's Hideous Laughter, Prone (2014's only falls).
					if Play.has_condition(ch, "Prone") and "Prone" in (str(h.get("cond_put", "")) + ", " + str(h.get("cond_also", ""))).split(", ", false) and not (h.get("cond_stays") is Array and "Prone" in h.cond_stays):
						rec["with"] = ["Prone"]
				if got.is_empty():
					rec["does"] = words
					rec["till"] = int(my_fight().get("round", 0)) + (int(h.cond_left) if int(h.get("cond_left", 0)) > 0 else 10)
				if h.get("heavy", false) == true and h.get("heavy_all", false) == true:
					rec["heavy"] = true
				if rider.get("sight", false) == true:
					rec["sight"] = true
				if rider.get("next", false) == true and rider.get("then") is Dictionary:
					rec["then"] = rider.then
					if h.get("_mine", false) == true and is_my_turn():
						rec["not"] = _turn_key()  # "at the end of its next turn": not this one's
				ch.state["turnSaves"] = (ch.state.get("turnSaves", []) if ch.state.get("turnSaves") is Array else []) + [rec]
		# What goes on hurting them after it (core/turn_harm.gd): a pit fiend's poison, being swallowed.
		if not made and U.dg(h, "rider").get("harm") is Dictionary and in_fight() and not my_entry().is_empty():
			harm_put(str(my_entry().id), h.rider.harm, str(h.get("id", "")), {"id": str(h.get("from_id", "")), "name": str(h.get("from", ""))})
		# Evasion on a DEX save for half (core/play.gd evasion): none on a success, half on a fail.
		var ev: String = Play.evasion(ch, sab, h.get("half", true) == true)
		if ev != "" and dmg + dmg2 + Play.parts_sum(parts) > 0:
			dmg = 0 if made else dmg / 2
			dmg2 = 0 if made else dmg2 / 2
			for p in parts:
				p.n = 0 if made else int(p.n) / 2
			h["evasion"] = true
			h["save_said"] = str(h.save_said) + " (%s: %s)" % [ev, "no damage" if made else "half damage"]
		elif made:
			# Each type halved and rounded down on its own: the user's pick of the two readings (2026-12-23), don't change it.
			dmg = dmg / 2 if h.get("half", true) else 0
			dmg2 = dmg2 / 2 if h.get("half", true) else 0
			for p in parts:
				p.n = int(p.n) / 2 if h.get("half", true) else 0
	# Mirror Image: a hit with an attack roll may be on a duplicate (not one from a creature that sees through it:
	# ui/dm_card.gd "sees"). The hit is settled here, on this device; the DM's Undo brings the duplicate back.
	var image: Dictionary = load("res://core/item_play.gd").image_hit(ch, h) if int(h.get("roll", 0)) > 0 and h.get("sees", false) != true else {}
	if image.get("gone", false):
		h["image"] = true
		_missed[str(h.get("id", ""))] = "Mirror Image: not you"  # its save isn't asked (_with_hit)
	# Shield up (cast as a reaction, until your next turn): no damage from Magic Missile (both years).
	if dmg > 0 and load("res://core/reactions.gd").magic_missile(h) and load("res://core/item_play.gd").shielded(ch):
		dmg = 0
		note = "Shield: no damage from Magic Missile"
	elif dmg > 0 and load("res://core/reactions.gd").magic_missile(h) and not load("res://core/item_rules.gd").wearing(ch, "Brooch of Shielding").is_empty():
		dmg = 0
		note = "Brooch of Shielding: no damage from Magic Missile"
	elif dmg > 0 and load("res://core/item_play.gd").soft_fall(ch, int(h.get("fall", 0))):
		dmg = 0
		note = "Cat's Grace: no damage from a fall of 20 ft or less"
	# Immunity, a cut by a roll (2024's Ring of Warmth), resistance (2014's Armor of Invulnerability
	# against a hit that isn't magic), vulnerability: core/play.gd after_defenses, as the HP pad has it.
	# A Shield of Missile Attraction (both years): resistance to a ranged weapon attack's damage, all of it.
	var shot: bool = str(h.get("kind", "")) == "ranged" and ty in ["Bludgeoning", "Piercing", "Slashing"] and not load("res://core/item_rules.gd").wearing(ch, "Shield of Missile Attraction").is_empty()
	var lost: bool = h.get("lost", false) == true  # hit points lost, not damage (core/turn_harm.gd): nothing resists it
	var less: int = Play.resisted(ch, dmg, ty, self) if not only and not lost else 0
	var done := {"n": dmg, "type": ty, "unsure": not h.has("magic")}  # each type's part as it came, and what became of it (_fix_part)
	var raw := [done]
	var ad: Array = Play.after_defenses(ch, dmg - less, ty, h.get("magic", false) == true, shot, done) if not lost else [dmg, ""]
	done["less"] = int(done.get("less", 0)) + less
	dmg = int(ad[0])
	var each := {ty: dmg}  # what they take of each type (a vampire's bite: the necrotic part lowers the maximum)
	if str(ad[1]) != "" and note == "":
		note = str(ad[1])
	var halved := [ty] if str(ad[1]).contains("resistant") else []  # for Superior Hunter's Defense: resistance counts once
	for pt in ([[dmg2, ty2]] if dmg2 > 0 else []) + parts.filter(func(p): return int(p.n) > 0).map(func(p): return [int(p.n), str(p.type).capitalize()]):
		var less2: int = Play.resisted(ch, int(pt[0]), str(pt[1]), self) if not only else 0
		less += less2
		var done2 := {"n": int(pt[0]), "type": str(pt[1]), "unsure": not h.has("magic")}
		raw.append(done2)
		var ad2: Array = Play.after_defenses(ch, int(pt[0]) - less2, str(pt[1]), h.get("magic", false) == true, shot, done2)
		done2["less"] = int(done2.get("less", 0)) + less2
		dmg += int(ad2[0])
		each[str(pt[1])] = int(each.get(str(pt[1]), 0)) + int(ad2[0])
		if str(ad2[1]).contains("resistant"):
			halved.append(str(pt[1]))
		if str(ad2[1]) != "":
			note = (note + "; " if note != "" else "") + str(ad2[1])
	if less > 0:
		note = "Resistance: %d less" % less + ("; " + note if note != "" else "")
	var ds0: Dictionary = Play.death_saves(ch)
	if image.size():
		note = "Mirror Image: %s" % image.said + ("; " + note if note != "" and not image.gone else "")
	# Hit points lost, not damage (an infernal wound, a stirge: core/turn_harm.gd): nobody wakes, no concentration save,
	# no failed death save.
	if lost and hp0 <= 0:
		dmg = 0
	if only or image.get("gone", false):
		dmg = 0
		note = "" if only else note
	# 2014's Harm, saved or not: "The damage can't reduce the target's hit points below 1."
	var least := int(U.dg(h, "rider").get("least", 0))
	if least > 0 and hp0 > 0 and dmg > 0:
		var most := maxi(0, hp0 + int(U.num(st.get("tempHp"))) - least)
		if dmg > most:
			dmg = most
			note = (note + "; " if note != "" else "") + "it can't bring you under %d hit point" % least
	# The damage, and if … then … (core/effects.gd): Relentless Endurance at 0 HP.
	var rec := {"id": str(h.get("id", "")), "dmg": dmg, "crit": h.get("crit", false) == true, "lost": lost, "raw": raw, "halved": halved}
	if least > 0:
		rec["least"] = least
	var zero := U.dg(h, "zero") if h.has("zero") else U.dg(U.dg(h, "rider"), "zero")
	if zero.size():
		rec["zero"] = zero.merged({"from": str(h.get("from", "the DM")).left(40)})
	var caught: String = Play.hit_lands(ch, rec)
	if caught != "":
		note = (note + "; " if note != "" else "") + caught
	var zeroed := _zero_on(rec)
	if zeroed != "":
		h["cond_put"] = str(rec.cond)
		h["cond_also"] = str(rec.cond_also)
		note = (note + "; " if note != "" else "") + zeroed
	if dmg > 0:
		# ("?": one from before the app was started again, which no Undo finds.)
		_cloak_by = ((_cloak_by if _cloak_by.size() else ["?"]) if st.get("displacedOff", false) == true else []) + [str(rec.id)]
		st["displacedOff"] = true  # a Cloak of Displacement stops until the start of your next turn (my_turn), or the fight's end
		if not lost:
			wake_me(dmg, str(h.get("id", "")))
	# A failed save that tires (ui/save_call.gd): after the damage, as 2014's level 4 halves the maximum.
	var tired := 0
	if int(h.get("tire", 0)) > 0 and h.get("save_made", true) == false and Play.exhaustion(ch) < 6:
		var no_tire: String = Play.immune_to(ch, "Exhaustion")
		if no_tire == "":
			Play.set_exhaustion(ch, Play.exhaustion(ch) + 1)
			tired = 1
		h["save_said"] = str(h.save_said) + (" (Exhaustion %d now)" % Play.exhaustion(ch) if tired else " (immune to exhaustion: %s)" % no_tire)
	# A fall (ui/hurt_heal.gd), both years: "The creature lands prone, unless it avoids taking damage from the fall."
	var lands := ""
	if int(h.get("fall", 0)) > 0 and TurnDue.up(turn):
		turn["mode"] = "walk"  # down on the ground (the DM isn't asked how high they were)
		turn.erase("up")
	if int(h.get("fall", 0)) > 0 and dmg > 0 and not Play.has_condition(ch, "Prone") and Play.immune_to(ch, "Prone") == "":
		Play.set_condition(ch, "Prone", true)
		h["cond_put"] = "Prone"
		lands = "now Prone"
	# Sleet Storm: a failure ends their concentration (2024), or it's a CON save of its own (2014: core/play.gd concentration_dc).
	var owed := 0
	var broke := {}
	var broke_fx := []  # and what it did for them (core/item_play.gd conc_check ends it: here, or as their sheet is drawn)
	if Play.concentration(ch) != "" and hp0 > 0:
		if h.get("breaks", false) == true and h.get("save_made", true) == false:
			for k in ["concentration", "concFight", "concLevel", "concAt", "grown"]:
				if st.has(k):
					broke[k] = st[k]
			broke_fx = load("res://core/item_play.gd").all_on(ch).filter(func(r): return str(r.get("kind", "")) == "spell" and str(r.get("from", "")) == "" and str(r.get("conc", "")) == str(broke.get("concentration", "-"))).map(func(r): return r.duplicate(true))
			h["save_said"] = str(h.get("save_said", "")) + "; %s ends" % Play.end_concentration(ch)
		elif int(h.get("conc_dc", 0)) > 0 and dmg <= 0:
			owed = -clampi(int(h.conc_dc), 1, 40)
	var cut := _lowered(h, each, dmg)
	if cut.has("said"):
		note = (note + "; " if note != "" else "") + str(cut.said)
	if h.has("save_said"):
		note = str(h.save_said) + (("; " + note) if note != "" else "")
	var c2: Dictionary = Rules.compute(ch)
	var hp1 := int(c2.hitPoints.current)
	var ds1: Dictionary = Play.death_saves(ch)
	var dstate: String = Play.death_state(ch)
	# A hit while down: its failed saves (an Undo takes them back, _fix).
	var fails := int(ds1.fail) - int(ds0.fail) if hp0 <= 0 else 0
	_hits.erase(rec.id)
	_hits[rec.id] = rec.merged({"conc": (dmg if dmg > 0 else owed) if not lost else 0, "cond": str(h.get("cond_put", "")), "cond_also": str(h.get("cond_also", "")), "tired": tired, "with": str(h.get("with", "")), "ended": h.get("ended", {}),
		"image": image.r if image.get("gone", false) and not image.get("missed", false) else {}, "fix": {}, "taken": dmg, "fall": int(h.get("fall", 0)) > 0, "f": str(my_fight().get("id", "")),
		"broke": broke, "broke_fx": broke_fx, "drain": str(U.dg(h, "drain").get("type", "")) if h.has("drain") and int(cut.get("n", 0)) > 0 else null, "now": Play.hit_state(ch),
		"shape0": sh0 if Play.shape(ch).is_empty() else {}, "temp0": temp0}, true)  # (a save that put them out ended the shape before the damage)
	h["taken"] = dmg
	h["each"] = each
	h["halved"] = halved
	h["raw"] = raw
	h["note"] = note
	h["hp_was"] = hp0
	h["temp_was"] = temp0
	h["hp"] = hp1
	h["hp_max"] = int(c2.hitPoints.max)
	h["death"] = dstate
	h["fails"] = maxi(0, fails)
	h["saves"] = ds1
	_saved()
	_tell_sheets((dmg if dmg > 0 else owed) if not lost else 0)
	turn_changed.emit()
	var e := {"id": str(h.get("id", "")), "k": "hit", "taken": dmg, "note": "; ".join([note, lands].filter(func(x): return x != "")), "hp": hp1, "hp_max": h.hp_max, "hp_was": hp0, "temp_was": temp0, "down": hp1 <= 0, "dead": dstate == "dead", "fails": maxi(0, fails)}
	if dmg != int(h.get("dmg", 0)):
		e["raw"] = raw  # for a bard's Cutting Words (core/reactions.gd _taken_less)
	if h.get("image", false) == true:
		e["image"] = true
	if dmg > 0 and not lost and _hurt_under(rec.id).size():
		e["hurts"] = _hurt_under(rec.id)
	if h.has("cond_again") and _of_hit(h).size():  # (which year's Confusion: core/turn_due.gd cause)
		e["of"] = _of_hit(h)
	if h.has("save_made"):
		e["saved"] = h.save_made == true
		e["save_only"] = only
		# The roll log (ui/combat_log.gd): this save's d20 and bonus, beside the DM's dice (its own key,
		# so neither overwrites the other); the DC shown to the players unless the DM hid it.
		var sd := int(h.get("_d", 0))  # the d20 the save used (theirs, or the app's)
		if sd > 0:
			var sb := int(h.get("_b", 0))
			var s4 := int(h.get("_b4", 0))  # Bless's d4
			var si := int(h.get("_bi", 0))  # a Bardic Inspiration die
			e["save_roll"] = load("res://ui/combat_log.gd").roll("%s save" % sab.to_upper(), "d20 (%d%s) %s %d%s%s%s = %d" % [sd, (", " + str(h.get("save_how", ""))) if str(h.get("save_how", "")) != "" else "",
				"+" if sb >= 0 else "−", absi(sb), (" + %d Bless" % s4) if s4 > 0 else "", ((" + %d Bardic Inspiration" % si) if si > 0 else "") + str(h.get("_more_said", "")),
				(" + %d cover" % save_cover(h)) if save_cover(h) > 0 else "", sd + sb + s4 + si + int(h.get("_more", 0)) + save_cover(h)], "DC %d" % int(h.get("dc", 0)), not h.get("hide_dc", false)).merged({"d": sd})
	if int(cut.get("n", 0)) > 0:
		e["cut"] = int(cut.n)
	log_put(e)
	bond_hurt(0 if h.get("bond", false) == true or lost else dmg)
	if only:
		load("res://ui/hit_card.gd").save_card(get_tree(), ch, h)
	elif h.get("then_save", false) == true and hp1 > 0 and ch.get("tester", false) != true and as_dev == "" and load("res://ui/hit_card.gd").reacts_now(get_tree(), ch, h)[0].is_empty():
		_told[str(h.get("id", ""))] = h  # one card with its save, on its way (_with_hit)
		_told_late(str(h.id))
	else:
		load("res://ui/hit_card.gd").hit(get_tree(), ch, h)

# A hit point maximum that goes down by the damage taken (core/monster_saves.gd drain_of): with the hit (a vampire's
# bite, by its necrotic part: h.drain), or by the save it asks for, failed (h.rider.drain): the save's own damage
# (2024's wight), else that of the hit it came with (2014's). Damage taken: after resistances, what temporary hit
# points soaked included. {n, said}, {} for none.
func _lowered(h: Dictionary, each: Dictionary, dmg: int) -> Dictionary:
	var Play = load("res://core/play.gd")
	var d := U.dg(h, "drain")
	if d.is_empty():
		d = U.dg(U.dg(h, "rider"), "drain")
		if h.get("save_made", true) == true and d.get("both", false) != true:
			return {}
	if d.is_empty() or Play.death_state(ch) == "dead":
		return {}
	var n := dmg if str(d.get("type", "")) == "" else mini(dmg, int(each.get(str(d.type), 0)))  # (0 on a Mirror Image)
	if h.get("save_only", false) == true:
		var wid := str(h.get("with", ""))
		n = int(_hits[wid].get("conc", 0)) if _hits.has(wid) else maxi(0, int(log_entry(wid).get("taken", 0)) - int(log_entry(wid).get("back", 0)))  # (the app closed in between: History's)
	if int(d.get("least", 0)) > 0:  # Harm: 2024's "can't reduce a target's Hit Point maximum below 1"; 2014's can't kill either
		n = mini(n, int(load("res://core/engine.gd").compute(ch).hitPoints.max) - int(d.least))
	if n <= 0:
		return {}
	# 2024's Aura of Life: "your Hit Point maximums can't be reduced" (SRD 5.2).
	if load("res://core/item_play.gd").lifts(ch).size():
		return {"n": 0, "said": "Aura of Life: your hit point maximum can't go down"}
	var dead: bool = Play.hp_cut(ch, str(h.get("id", "")), n, str(h.get("from", "")), d.get("stay", false) == true)
	var said := "hit point maximum down %d" % n + (", to 0: dead" if dead else " to %d, until %s" % [int(load("res://core/engine.gd").compute(ch).hitPoints.max), "Greater Restoration" if d.get("stay", false) == true else "a long rest"])
	if h.get("does") is Array:
		h["does"] = [said]  # in place of "down by the damage taken"
	return {"n": n, "said": said}

# The hits (this one and the saves that came with it) that lowered the maximum.
func _cut_ids(id: String) -> Array:
	return [id] + _hits.keys().filter(func(k): return str(_hits[k].get("with", "")) == id)

# Warding Bond on this character (both years): "each time it takes damage, you take the same amount of damage". The
# caster's own device takes it as a hit (as an area spell's, so an older app does too). The DM's Undo of the hit
# gives back this character's hit points only: the caster's hit is a line of its own in History, to undo there.
func bond_hurt(n: int) -> void:
	if _buff_sent.has("Warding Bond") and int(load("res://core/engine.gd").compute(ch).hitPoints.current) <= 0:
		bond_over()  # this character is its caster, down now
	if n <= 0 or role == "":
		return
	for r in load("res://core/item_play.gd").bonds(ch):
		var h := {"id": new_id(), "area": true, "bond": true, "from": "Warding Bond on %s" % str(ch.identity.get("name", "a friend") if ch.get("identity") is Dictionary else "a friend"), "to": str(r.get("by", "")), "attack": "Warding Bond", "dmg": n, "type": "", "magic": true}
		log_put({"id": h.id, "k": "hit", "from": h.from, "to": h.to, "to_dev": str(r.from), "attack": "Warding Bond", "dmg": n, "type": "", "at": Time.get_unix_time_from_system()})
		_route(str(r.from), {"t": "hit", "h": h})

# "The spell ends if you drop to 0 hit points", and when it's cast again: this character's own Warding Bond, on a
# friend. (Sent with the spell's name as what holds it, so their device ends it as it does a concentration spell.)
func bond_over() -> void:
	if _buff_sent.has("Warding Bond"):
		conc_recast("Warding Bond")

# Which effects have this character in a condition: condition → [{id: the hit, spell, from}], spell "" for one
# that no spell's end takes off. core/play.gd's heldConds knows only the spells; an Undo of one hit has to know
# them all. had: they were in it already (from before the app knew: one with no hit's id).
var _cond_by := {}

func _cond_more(n: String, hid: String, spell: String, from: String, had: bool, timed := false) -> void:
	var Play = load("res://core/play.gd")
	var l: Array = _cond_by.get(n, []) if had else []
	if had and l.is_empty():
		l = Play.holds(ch, n).map(func(x): return {"id": "", "spell": str(x.get("spell", "")), "from": str(x.get("from", ""))})
	_cond_by[n] = l.filter(func(x): return x.id != hid) + [{"id": hid, "spell": spell, "from": from}.merged({"timed": true} if timed else {})]

# That hit is undone: true when something else still has them in it (held by what's left).
func _cond_less(n: String, hid: String) -> bool:
	var Play = load("res://core/play.gd")
	var on_now: Array = Fight.holds_of(my_any_entry(), n).map(func(x): return str(x.get("uid", "")))
	var l: Array = (_cond_by.get(n, []) as Array).filter(func(x): return x.id != hid and (x.get("timed", false) != true or x.id in on_now))  # (its rounds are over)
	_cond_by[n] = l
	if l.is_empty():
		return false
	Play.holds_put(ch, n, l)
	if hid in on_now and on_now.size() > 1:
		fight_op({"op": "cond", "id": str(my_any_entry().id), "n": n, "on": false, "uid": hid})  # only its rounds go
	return true

# A spell ended: it holds nothing any more.
func _cond_ended(spell: String, from: String) -> void:
	for n in _cond_by:
		_cond_by[n] = (_cond_by[n] as Array).filter(func(x): return not (x.spell == spell and x.from == from))

# A hit that stopped a Cloak of Displacement did no damage after all: it works again, unless another one stands.
var _cloak_by := []  # the hits since it stopped
func _cloak_back(rec: Dictionary) -> void:
	if str(rec.get("id", "")) in _cloak_by:
		_cloak_by.erase(str(rec.id))
		if _cloak_by.is_empty():
			load("res://core/play.gd")._state(ch).erase("displacedOff")

# The DM took a hit back, all of it (back < 0) or some (_fix_part).
func _fix_hp(id: String, back: int, why: String, how := {}) -> void:
	var rec: Dictionary = _hits.get(id, {})
	if rec.is_empty():
		_fix_none(id, why, "This phone doesn't know that hit any more (the app was started again): nothing changed. Put the hit points right by hand.")
		return
	if back >= 0:
		_fix_part(id, rec, back, why, how)
		return
	if rec.get("undone", false) == true:
		return
	rec["undone"] = true  # nothing more to give back of it (30 HP, hit for 12, undone, "Give back 6": 24; 2026-12-26)
	_cloak_back(rec)
	var Play = load("res://core/play.gd")
	if not U.dg(rec, "image").is_empty():  # Mirror Image's duplicate it took
		load("res://core/item_play.gd").images_put(ch, rec.image, int(rec.image.get("left", 0)) + 1)
	var said := []
	# The maximum it lowered first, so what it gives back of the hit points has room; and a level of Exhaustion.
	if Play.hp_uncut(ch, _cut_ids(id)) > 0:
		said.append("your hit point maximum is %d again" % int(Play.hit_state(ch).max))
	if int(rec.get("tired", 0)) > 0:
		Play.set_exhaustion(ch, Play.exhaustion(ch) - 1)
		said.append("a level of Exhaustion less")
	if U.dg(rec, "broke").size() and Play.concentration(ch) == "":
		(ch.state as Dictionary).merge(rec.broke, true)
		_conc_again()
		load("res://core/item_play.gd").undo_end(ch, U.ag(rec, "broke_fx"))  # what it did for them too: Bless, Haste
		said.append("you keep %s" % str(rec.broke.concentration))
	var off := _conds_back(id, rec)
	if off.size():
		said.push_front("you're not %s any more" % ", ".join(off).to_lower())
	if not U.dg(rec, "shape0").is_empty() and U.dg(rec, "shape").is_empty():
		rec["shape"] = rec.shape0
		rec["was"] = (rec.was as Dictionary).merged({"temp": int(rec.temp0)}, true)
	var was: Dictionary = Play.hit_state(ch)
	rec.dmg = 0
	said.append_array(_again_from(id))
	var now: Dictionary = Play.hit_state(ch)
	var n := maxi(0, int(now.hp) - int(was.hp)) + maxi(0, int(now.temp) - int(was.temp))
	_saved()
	_tell_sheets(0)
	turn_changed.emit()
	log_put({"id": id, "k": "hit", "back": int(rec.get("taken", 0)), "undone": true, "why": why, "hp": int(now.hp)})
	load("res://ui/hit_card.gd").note(get_tree(), ch, ("The DM gave back %d HP%s" % [n, (" (%s)" % why) if why != "" else ""] if n > 0 else "The DM undid it") + (": " + "; ".join(said) if said.size() else ""),
		"HP %d" % int(now.hp) if now != was else "")

# The DM's card says it gave something back, and nothing was: said on the DM's screen and in History, as a reaction is
# (an older app shows those too).
func _fix_none(id: String, why: String, text: String) -> void:
	var r := {"id": new_id(), "who": char_name(ch), "name": why if why != "" else "Undo", "effect": "tell", "hit": id, "dev": my_id(), "lines": [text]}
	log_put({"id": r.id, "k": "react", "who": r.who, "name": r.name, "lines": r.lines, "hit": id, "at": Time.get_unix_time_from_system()})
	_route(dm_device(), {"t": "react", "r": r})

# The conditions that hit put on, off again: those that went. Another effect has them in it too: it stays, held by that
# one alone; the last one's Undo takes it off (a review, 2026-12-25: Web undone while Entangle held them set them free).
func _conds_back(id: String, rec: Dictionary) -> Array:
	var Play = load("res://core/play.gd")
	var l := Array(str(rec.get("cond", "")).split(", ", false)) + Array(str(rec.get("cond_also", "")).split(", ", false))
	l = l.filter(func(c): return Play.has_condition(ch, c) and not _cond_less(c, id))
	for c in l:
		Play.set_condition(ch, c, false, true)  # the fight hears of it as any condition does (_fight_tick)
	rec.cond = ""
	rec.cond_also = ""
	return l

# A spider's poison (core/monster_saves.gd zero) that brought them to 0 hit points: they're stable (core/play.gd hit_lands),
# but Poisoned for its time "even after regaining hit points", and Paralyzed while they are. In words, "" when it didn't.
func _zeroes(rec: Dictionary) -> bool:
	return rec.has("zero") and int(rec.was.hp) > 0 and int(rec.now.hp) <= 0 and int(rec.now.fail) < 3

func _zero_on(rec: Dictionary) -> String:
	var Play = load("res://core/play.gd")
	if not _zeroes(rec):
		return ""
	var put := []
	var also := []
	for c in ["Poisoned", "Paralyzed"]:
		if Play.immune_to(ch, c) != "" or (c == "Paralyzed" and not Play.has_condition(ch, "Poisoned")):
			continue
		var had: bool = Play.has_condition(ch, c)
		_cond_more(c, str(rec.id), "", "", had)
		if had:
			Play.hold_also(ch, c, "", "")
			also.append(c)
			if in_fight() and not Fight._cond_of(my_entry(), c).is_empty():  # (a shorter one's end leaves this one)
				fight_op({"op": "cond", "id": str(my_entry().id), "n": c, "on": true, "uid": str(rec.id)})
		else:
			Play.set_condition(ch, c, true)
			put.append(c)
		load("res://core/item_play.gd").cond_for(ch, c, clampi(int(rec.zero.get("secs", 3600)), 6, 86400), str(rec.zero.get("from", "the DM")), str(my_fight().get("id", "")), int(my_fight().get("round", 0)))
		if c == "Paralyzed" and not had:
			load("res://core/item_play.gd").cond_time(ch, c)["while"] = "Poisoned"
	rec["cond"] = ", ".join(put)
	rec["cond_also"] = ", ".join(also)
	return "stable: no death saves" + (", but %s for %s, healed or not" % [" and ".join(put + also).to_lower(), load("res://core/clock.gd").long(int(rec.zero.get("secs", 3600)))] if put.size() + also.size() else "")

# That hit for what's left of it (rec.dmg), and every hit after it again (core/play.gd hits_again), with its
# concentration save, if it isn't made yet, and the later ones' lines in History. In words, what's different.
func _again_from(id: String) -> Array:
	var Play = load("res://core/play.gd")
	var rec: Dictionary = _hits[id]
	var recs: Array = _hits.keys().slice(_hits.keys().find(id)).map(func(k): return _hits[k])
	for r in recs:
		if str(r.get("f", "")) != str(my_fight().get("id", "")) and not U.dg(r, "drop").is_empty():  # that fight is over, and what ends with one
			r.drop = {"on": (r.drop.on as Array).filter(func(x): return not x in Play.FIGHT_EFFECTS), "at": {}, "fx": []}
	var olds := recs.map(func(r): return [r.was, r.now, int(r.dmg)])
	var dead: bool = Play.death_state(ch) == "dead"
	var fails := int(Play.death_saves(ch).fail)
	var said: Array = Play.hits_again(ch, recs)
	var now: Dictionary = Play.hit_state(ch)
	if dead and Play.death_state(ch) != "dead":
		said.append("not dead" if int(now.hp) > 0 else "down, not dead")
	elif int(now.hp) <= 0 and int(now.fail) < fails:
		said.append("its failed death save is gone" if fails - int(now.fail) == 1 else "%d failed death saves less" % (fails - int(now.fail)))
	if rec.get("lost", false) != true:
		Play.conc_due_change(ch, int(rec.get("conc", 0)), int(rec.dmg))
		rec["conc"] = int(rec.dmg)
	_drains_kept()
	# A spider's poison: whether it's this one that brings them to 0 hit points, now.
	for r in recs.filter(func(x): return x.has("zero")):
		if str(r.get("cond", "")) + str(r.get("cond_also", "")) == "":
			said.append(_zero_on(r))
		elif not _zeroes(r):
			var off := _conds_back(str(r.id), r)
			said.append("you're not %s any more" % " and ".join(off).to_lower() if off.size() else "")
	said = said.filter(func(x): return x != "")
	for k in range(1, recs.size()):
		if not recs[k].has("heal") and olds[k] != [recs[k].was, recs[k].now, int(recs[k].dmg)]:
			log_put({"id": str(recs[k].id), "k": "hit", "hp": int(recs[k].now.hp), "back": int(recs[k].get("taken", 0)) - int(recs[k].dmg)}.merged(_hit_line(recs[k])))
	return said

# What a hit did to them, for its line in History.
func _hit_line(rec: Dictionary) -> Dictionary:
	return {"hp_was": int(rec.was.hp), "temp_was": int(rec.was.temp), "down": int(rec.now.hp) <= 0, "dead": int(rec.now.hp) <= 0 and int(rec.now.fail) >= 3,
		"fails": maxi(0, int(rec.now.fail) - int(rec.was.fail)) if int(rec.was.hp) <= 0 else 0}

# Some of a hit's damage goes (Cutting Words, Uncanny Dodge, Stone's Endurance): the hit is worked out again from its
# roll, whatever order they came in (core/play.gd hit_left): what's cut off the roll or taken off the damage, what this
# character resists, then the half. Their hit points are those from before the hit less what's left of it: 20 on 5 HP,
# 4 of it gone, is still 0 (4 HP came back, 2026-12-26).
func _fix_part(id: String, rec: Dictionary, back: int, why: String, how: Dictionary) -> void:
	var was := int(rec.dmg)
	if was <= 0:
		_fix_none(id, why, "None of that hit's damage is left to give back: nothing changed.")
		return
	var Play = load("res://core/play.gd")
	var fx: Dictionary = U.dg(rec, "fix")
	rec["fix"] = fx
	if how.has("cut") or how.has("off"):  # its roll, or the damage as dealt: both before a resistance, which comes last
		fx["cut"] = int(fx.get("cut", 0)) + clampi(int(how.get("cut", how.get("off", 0))), 0, 200)
	elif how.get("half", false) == true or how.get("guard", false) == true:
		fx["half" if how.get("half", false) == true else "guard"] = true
	else:
		fx["off"] = int(fx.get("off", 0)) + back  # an older DM's app: a number off what they took
	var got: Array = Play.hit_left(rec.raw, U.ag(rec, "halved"), fx)
	var each: Dictionary = got[1]
	var sum: int = each.values().reduce(func(a, b): return a + b, 0)
	var left := mini(was, int(got[0]))
	rec.dmg = left
	var said := []
	# The maximum it lowered: that much less off it.
	var low: Array = Play.hp_cuts(ch).filter(func(x): return str(x.get("id", "")) in _cut_ids(id))
	if low.size():
		var most: int = int(low[0].n) * left / was if rec.get("drain") == null or str(rec.drain) == "" else (0 if sum <= 0 else int(each.get(str(rec.drain).capitalize(), 0)) * left / sum)
		if Play.hp_uncut(ch, _cut_ids(id), most) > 0:
			said.append("your hit point maximum is %d" % int(Play.hit_state(ch).max))
	if left <= 0:
		_cloak_back(rec)
	if left <= 0 and rec.get("fall", false) == true and _conds_back(id, rec).size():  # "unless it avoids taking damage from the fall"
		said.append("you're not prone")
	said.append_array(_again_from(id))
	_saved()
	_tell_sheets(0)
	turn_changed.emit()
	var hp := int(Play.hit_state(ch).hp)
	log_put({"id": id, "k": "hit", "back": int(rec.taken) - left, "undone": left <= 0, "why": why, "hp": hp}.merged(_hit_line(rec)))
	load("res://ui/hit_card.gd").note(get_tree(), ch, "%s: %d damage, not %d%s" % [why if why != "" else "The DM", left, was, "".join(said.map(func(x): return "; " + x))], "HP %d" % hp)

# ---------- rewards (core/rewards.gd) ----------
# When a fight ends, the DM's device makes a record of it: who fought, what was beaten, who did the
# damage (ui/rewards_log.gd, the DM's drawer, opens by itself). Give out sends each player in it their
# XP, coins and items, through the host like notes; on their device they go onto the sheet and a
# card shows them (ui/reward_card.gd). Kept on the DM's profile (state.rewards) until given out.
signal clock_changed  # the game clock moved, or the DM set it
signal light_aged  # a light of mine has another time left to show (core/shine.gd badge)
signal rewards_changed
signal rewards_ready(id: String)  # a fight ended: the DM's map opens the drawer
const Rewards := preload("res://core/rewards.gd")
const TAKE_BACK_H := 12  # a fight given out can be taken back for this many hours (tonight)

func rewards() -> Array:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	if not (ch.state.get("rewards") is Array):
		ch.state["rewards"] = []
	return ch.state.rewards

func rewards_open() -> Array:
	return rewards().filter(func(r): return r is Dictionary and not r.get("given", false))

# Given out in the last 12 hours, newest first: each can be taken back (take_back_reward).
func rewards_given() -> Array:
	var now := Time.get_unix_time_from_system()
	var out := rewards().filter(func(r): return r is Dictionary and r.get("given", false) and r.get("sent") is Dictionary and now - float(r.get("given_at", 0)) < TAKE_BACK_H * 3600)
	out.sort_custom(func(a, b): return float(a.given_at) > float(b.given_at))
	return out

func reward(id: String) -> Dictionary:
	for r in rewards():
		if r is Dictionary and str(r.get("id", "")) == id:
			return r
	return {}

# The DM changed a record (ticks, the way, loot): saved, and the drawer redrawn.
func reward_changed() -> void:
	_saved()
	rewards_changed.emit()

# The DM's device: what they said at End fight of the enemies still standing, for the rewards made when
# the fight is over (a DM who isn't the host hears that later): the fight's id → {entry id: fate}.
var fates := {}
var quiet_end := false  # "End only": its rewards wait in the list, the drawer doesn't open by itself

func _fight_over(was: Dictionary) -> void:
	if role == "" or not is_dm() or ch.is_empty():
		return
	# What the DM said of those still standing (ui/turn_ui.gd _end_fight): fled, surrendered.
	var said: Dictionary = fates.get(str(was.get("id", "")), {})
	fates.erase(str(was.get("id", "")))
	var r: Dictionary = Rewards.from_fight(was, combat_log, table_tokens(), Time.get_unix_time_from_system(), said)
	# Half the arrows and javelins the monsters spent can be picked up (core/ammo.gd); counted
	# or not, the fight's spent counts end here.
	var picked: Dictionary = load("res://core/ammo.gd").pick_up(table_tokens())
	r.who = r.who.filter(func(x): return not is_tester(str(x.get("dev", ""))))  # a test party takes no XP or loot
	if r.who.is_empty() or not Rewards.worth_keeping(r):
		return  # no players, or nothing beaten or hurt
	r["pool"] = Loot.build(r) + Loot.ammo_rows(picked)  # the loot claim: what they carried, the random drops, arrows picked up
	_roll_enc_loot(r)
	var list := rewards()
	list.append(r)
	while list.size() > 30:
		list.pop_front()
	fled_keep()
	reward_changed()
	rewards_ready.emit(str(r.id))
	quiet_end = false

# The DM's own record of the table's map (its encounters and loot tables: core/map_prep.gd).
func dm_prep_rec() -> Dictionary:
	if role == "host":
		return host_rec()
	if shared_file == "":
		return {}  # no map up: a map with no file of its own doesn't match
	for m in ch.get("maps", []) if ch.get("maps") is Array else []:
		if m is Dictionary and MP.map_file(m) == shared_file:
			return m
	return {}

# Each encounter whose creatures were beaten, with a loot table: rolled once into the claim.
func _roll_enc_loot(r: Dictionary, rng: RandomNumberGenerator = null) -> void:
	var MapPrep = load("res://core/map_prep.gd")
	var rec := dm_prep_rec()
	var done := {}
	for fo in r.get("foes", []):
		var en := str(fo.get("enc", ""))
		if en == "" or done.has(en) or not Rewards.left_gear(fo):
			continue
		done[en] = true
		var e: Dictionary = MapPrep.encounter(rec, en)
		var lt: Dictionary = MapPrep.loot_table(rec, str(e.get("loot", "")))
		if not lt.is_empty():
			Loot.add_roll(r, MapPrep.roll_loot(lt, rng, Edition.of(ch)), "%s (%s)" % [str(lt.name), str(e.name)])

# A loot table rolled at the table (a chest, outside a fight): a record of its own for the
# Rewards, the players at the table to get it (the DM unticks who wasn't there). Its id, or "".
func reward_found(lt: Dictionary, rng: RandomNumberGenerator = null) -> String:
	if role == "" or not is_dm() or ch.is_empty():
		return ""
	var MapPrep = load("res://core/map_prep.gd")
	var who := []
	for pl in players():
		if not pl.get("dm", false) and not (pl.get("host", false) and role == "host") and str(pl.id) != my_id():  # a hosting DM isn't a player; a host who plays is
			who.append({"dev": str(pl.id), "name": str(pl.name), "on": not pl.get("away", false)})
	if who.is_empty():
		return ""
	var now := Time.get_unix_time_from_system()
	var t := Time.get_datetime_dict_from_unix_time(int(now) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	var r := {"id": "found-%d-%03d" % [int(now), randi() % 1000], "at": now, "title": "%s · %02d:%02d" % [str(lt.name), int(t.hour), int(t.minute)],
		"way": "split", "given": false, "foes": [], "extra": [], "who": who, "loot": [], "pool": []}
	Loot.add_roll(r, MapPrep.roll_loot(lt, rng, Edition.of(ch)), str(lt.name))
	var list := rewards()
	list.append(r)
	while list.size() > 30:
		list.pop_front()
	reward_changed()
	rewards_ready.emit(str(r.id))
	return str(r.id)

# This device's character when a fight ends: what ends with it (core/play.gd end_of_fight), said
# on the banner with an Undo, for a spell meant to go on (Hunter's Mark can last an hour).
var _fight_end_undo := {}
var _fight_end_said := []  # what ended, for the sheet's status row (fight_end_kept)
var _fight_end_at := 0

func _my_fight_over(was: Dictionary) -> void:
	if role == "" or ch.is_empty() or is_dm_profile(ch):
		return
	if not (_dev_in(was, my_id()) or _mine_in(was.get("went"))):
		_don_late()  # (the DM took them out of it: their armor waited all the same)
		return  # another room's fight (the party split): nothing of this player's ends with it
	var Play = load("res://core/play.gd")
	if Play._state(ch).erase("displacedOff"):  # no turn comes any more: a Cloak of Displacement works again
		_saved()
	var conc: String = Play.concentration(ch)
	var gone := false
	if conc != "":
		# A mark whose creature is down, or off the map.
		var mk: Dictionary = load("res://core/srd_spells.gd").mark_of(ch, conc)
		if not mk.is_empty():
			gone = not table_tokens().any(func(tk): return tk is Dictionary and str(tk.get("id", "")) == str(mk.id) and not (tk.has("hp") and int(tk.hp) <= 0))
	var r: Dictionary = Play.end_of_fight(ch, str(was.get("id", "")), gone)
	# Half the arrows this player shot, back in their Gear (core/ammo.gd; the rules: "you can recover
	# half your expended ammunition"), said with the fight's end.
	var got: Dictionary = load("res://core/ammo.gd").pick_up_mine(ch)
	var back := []
	for k in got:
		back.append("%d of the %d %s you shot" % [int(got[k][0]), int(got[k][1]), k])
	var don := _don_over(str(was.get("id", "")))  # armor that waited for this
	if don != "":
		don = " " + don
	if (r.ended as Array).is_empty():  # (a Rage that ended is in it)
		if not back.is_empty() or don != "":
			_saved()
			if is_inside_tree():
				_tell_sheets(0)
			say("fight_over", "The fight is over.%s%s" % [(" You pick up %s." % _and(back)) if not back.is_empty() else "", don], 10)
		return
	_fight_end_undo = r.undo
	_fight_end_said = r.ended
	_fight_end_at = Time.get_ticks_msec()
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
	turn_changed.emit()
	say("fight_over", "The fight is over. Ended with it: %s.%s%s" % [_and(r.ended), (" " + str(r.said)) if str(r.said) != "" else "",
		((" You pick up %s." % _and(back)) if not back.is_empty() else "") + don], 12, {"undo_fx": true})

# Armor that waits for a fight's end (core/don.gd), once that fight isn't on any more: this one (id), or one whose end this
# device missed. In words; "" for none.
func _don_over(id := "") -> String:
	var Don = load("res://core/don.gd")
	var f := str(Don.later(ch).get("fight", ""))
	if Don.later(ch).is_empty() or (f != id and _busy_fight_ids().has(f)):
		return ""
	return Don.fight_over(ch, f)

# The same with nothing else to say: taken out of the fight before it ended, or the app was closed then.
func _don_late() -> void:
	var Don = load("res://core/don.gd")
	if role == "" or ch.is_empty() or is_dm_profile(ch) or Don.later(ch).is_empty():
		return
	var said := _don_over()
	if not Don.later(ch).is_empty():
		return
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
	if said != "":
		say("fight_over", "The fight is over. " + said, 10)

# What ended with the last fight, for 10 minutes after it (the sheet's status row: Keep them;
# the banner's Undo goes after 12 seconds). [] when nothing, kept or forgotten.
func fight_end_kept() -> Array:
	if _fight_end_undo.is_empty() or Time.get_ticks_msec() - _fight_end_at > 600000:
		return []
	return _fight_end_said

func fight_end_forget() -> void:
	_fight_end_undo = {}
	_fight_end_said = []

func undo_fight_end() -> void:
	if _fight_end_undo.is_empty() or ch.is_empty():
		return
	load("res://core/play.gd").undo_end_of_fight(ch, _fight_end_undo)
	_conc_again()
	fight_end_forget()
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
	turn_changed.emit()
	if str(alert.get("kind", "")) == "fight_over":
		dismiss()

# A concentration is back (an Undo): what it held on other players goes to them again.
func _conc_again() -> void:
	var back := str(load("res://core/play.gd").concentration(ch))
	_zone_over(back, false)
	if back != "" and _conc_was != back and in_fight():
		fight_op({"op": "spell_again", "spell": back})  # and its conditions on creatures (Hold Person)
	if back != "" and str(_buff_ended.get("spell", "")) == back and _buff_ended.get("sent") is Dictionary:
		_conc_was = back
		for dev in _buff_ended.sent:
			# The fight is over now: kept until the concentration ends, not dropped as a minute's
			# spell from a fight gone (Antigravity's read).
			var rec: Dictionary = (_buff_ended.sent[dev] as Dictionary).duplicate()
			if rec.is_empty():
				hold_on(str(dev), back)  # caught in its area, not given it: they hear when it ends, still
				continue
			rec["fight"] = ""
			rec["rounds"] = 0
			send_buff(str(dev), rec)
		_buff_ended = {}

# Give out a record: each player in it gets their part. True when sent.
func give_reward(id: String) -> bool:
	var r := reward(id)
	if r.is_empty() or r.get("given", false) or role == "" or not is_dm():
		return false
	var all: Dictionary = Rewards.parts(r)
	var foes: Array = r.foes.filter(func(f): return f.get("on", false)).map(func(f): return str(f.name))
	var n := int(r.get("give_n", 0))  # given out again after a take back: new ids, so it arrives again
	r["give_n"] = n + 1
	r["sent"] = {}
	for dev in all:
		var part: Dictionary = all[dev]
		var m := {"id": str(r.id) + ":" + str(dev) + (":%d" % n if n > 0 else ""), "from": char_name(ch), "at": Time.get_unix_time_from_system(), "title": str(r.get("title", "")),
			"way": str(r.way), "xp": int(part.xp), "coins": part.coins, "items": part.items, "foes": foes,
			"loot_coins": Rewards.coins_text(_loot_coins(r))}
		r.sent[str(dev)] = {"id": m.id, "xp": m.xp, "coins": m.coins, "items": m.items}
		if role == "guest":
			_queue(_out, {"t": "reward", "to": str(dev), "r": m})
		else:
			_reward_to(str(dev), m)
	r["given"] = true
	r["given_at"] = Time.get_unix_time_from_system()
	var bits := []
	for dev in all:
		var who := str(r.who.filter(func(w): return str(w.dev) == str(dev))[0].name)
		bits.append("%s %d XP" % [who, int(all[dev].xp)] if str(r.way) != "milestone" else who)
	_fight_log("Rewards given out: " + ", ".join(bits) + ".")
	reward_changed()
	return true

# Take a record back (the user's pick, 2026-12-09: D of mockups/shots/app/rewards-undo-options.png:
# Undo on the "Given out" message, and Take back in the Rewards list): each player's device takes
# the XP, coins and items back off and says so; the record is open again, to fix and give out.
func take_back_reward(id: String) -> bool:
	var r := reward(id)
	if r.is_empty() or not r.get("given", false) or not (r.get("sent") is Dictionary) or role == "" or not is_dm():
		return false
	var names := []
	for dev in r.sent:
		var mid := str(r.sent[dev].get("id", ""))
		if role == "guest":
			_queue(_out, {"t": "reward_back", "to": str(dev), "id": mid})
		else:
			_reward_back_to(str(dev), mid)
		names.append(_name_in(r, str(dev)))
	# What they took in its loot claim comes back off too, and a claim still going ends.
	var cl: Dictionary = r.get("claim", {}) if r.get("claim") is Dictionary else {}
	if str(claim.get("rid", "")) == id and claim.get("on", false):
		claim_op({"op": "end", "why": "The DM took the rewards back."})
	for tk in cl.get("taken", []):
		if role == "guest":
			_queue(_out, {"t": "reward_back", "to": str(tk.dev), "id": str(tk.id)})
		else:
			_reward_back_to(str(tk.dev), str(tk.id))
	r.erase("claim")
	r["given"] = false
	r.erase("given_at")
	r.erase("sent")
	_fight_log("Rewards taken back from %s (%s)." % [_and(names), str(r.get("title", "a fight"))])
	reward_changed()
	say("rewards", "Taken back from %s. It's in Rewards again, to fix and give out." % _and(names), 6)
	rewards_ready.emit(id)  # the DM's map opens Rewards on it
	return true

static func _name_in(r: Dictionary, dev: String) -> String:
	for w in r.get("who", []):
		if str(w.get("dev", "")) == dev:
			return str(w.get("name", "?"))
	return "?"

static func _and(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + str(names[-1])

# The host: a take back on to the player's device. Still waiting for them (away): the reward is
# dropped from what waits, and nothing more is needed.
func _reward_back_to(device: String, mid: String) -> void:
	var waiting: Array = _note_wait.get(device, [])
	for m in waiting.duplicate():
		if str(m.get("t", "")) == "reward_in" and m.get("r") is Dictionary and str(m.r.get("id", "")) == mid:
			waiting.erase(m)
			return
	if device == my_id():
		_reward_back_in(mid)
		return
	_send_or_wait(device, {"t": "reward_back_in", "id": mid})

# A player: what that reward put on the sheet comes off (coins and items as far as they're still
# there), once; a card says so. One that never came is marked, so it doesn't come late.
func _reward_back_in(mid: String) -> void:
	if ch.is_empty() or is_dm_profile(ch) or mid == "":
		return
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	var got: Array = ch.state.get("rewards_got", []) if ch.state.get("rewards_got") is Array else []
	var parts: Dictionary = ch.state.get("rewards_parts", {}) if ch.state.get("rewards_parts") is Dictionary else {}
	if not (mid in got):
		got.append(mid)  # it never came: if it comes now, it's ignored
		ch.state["rewards_got"] = got.slice(maxi(0, got.size() - 60))
		_saved()
		return
	if not parts.has(mid):
		return  # taken back already (or from before parts were kept)
	var p: Dictionary = parts[mid]
	parts.erase(mid)
	ch.state["rewards_parts"] = parts
	if p.has("things") and is_inside_tree():
		load("res://ui/dice_moment.gd").loot(get_tree(), ch, p.get("coins", {}) if p.get("coins") is Dictionary else {}, int(p.things), -1)
	var Play = load("res://core/play.gd")
	var said := []
	var xp := int(p.get("xp", 0))
	if xp > 0:
		if not (ch.get("identity") is Dictionary):
			ch["identity"] = {}
		ch.identity["xp"] = maxi(0, Rewards.xp_of(ch) - xp)
		said.append("−%d XP" % xp)
	var short := []
	var coins: Dictionary = p.get("coins", {}) if p.get("coins") is Dictionary else {}
	var took := {}
	for k in Rewards.COINS:
		var n := int(coins.get(k, 0))
		if n <= 0:
			continue
		var have := int(float((ch.get("currency", {}) if ch.get("currency") is Dictionary else {}).get(k, 0)))
		Play.set_coin(ch, k, have - mini(n, have))
		if mini(n, have) > 0:
			took[k] = mini(n, have)
		if have < n:
			short.append("%d %s" % [n - have, k])
	if not took.is_empty():
		said.append(Rewards.coins_text(took))
	for it in (p.get("items", []) if p.get("items") is Array else []):
		var name := str(it.get("name", "")).strip_edges()
		var q := maxi(1, int(it.get("qty", 1)))
		var have := {}
		for x in (ch.get("items", []) if ch.get("items") is Array else []):
			if x is Dictionary and str(x.get("name", "")).to_lower() == name.to_lower() and not x.get("isContainer", false):
				have = x
		if have.is_empty():
			var gone = Play.take_pack(ch, name, q)  # an equipment pack came as its things
			short.append_array([name] if gone == null else gone)
			if gone != null:
				said.append(name if q == 1 else "%d × %s" % [q, name])
			continue
		var left := int(float(have.get("quantity", 1))) - q
		if left > 0:
			Play.set_quantity(ch, str(have.get("id", "")), left)
		else:
			Play.remove_item(ch, str(have.get("id", "")))
			if left < 0:
				short.append("%d %s" % [-left, name])
		said.append(name if q == 1 else "%d × %s" % [q, name])
	_saved()
	if short.size() and role != "":
		_fight_log("%s had already used some of it: %s." % [char_name(ch), ", ".join(short)])  # the DM's history says so
	if is_inside_tree():
		_tell_sheets(0)
		var text := "The DM took back the spoils: " + (", ".join(said) if said.size() else "nothing was left to take") + "."
		if short.size():
			text += " Already gone: %s." % ", ".join(short)
		load("res://ui/hit_card.gd").note(get_tree(), ch, text, ("XP %d" % Rewards.xp_of(ch)) if xp > 0 else "", true)

static func _loot_coins(r: Dictionary) -> Dictionary:
	var c := {}
	for l in r.get("loot", []):
		if l.get("coins") is Dictionary and str(l.get("to", "party")) == "party":
			Rewards.add_coins(c, l.coins)
	return c

func _reward_to(device: String, r: Dictionary) -> void:
	if device == my_id():
		_reward_in(r)
		return
	var m := {"t": "reward_in", "r": r}
	_send_or_wait(device, m)

# A player: their XP, coins and items onto the sheet, once; then the card.
func _reward_in(r: Dictionary) -> void:
	if ch.is_empty() or is_dm_profile(ch):
		return
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	var got: Array = ch.state.get("rewards_got", []) if ch.state.get("rewards_got") is Array else []
	var id := str(r.get("id", ""))
	if id == "" or id in got:
		return
	got.append(id)
	ch.state["rewards_got"] = got.slice(maxi(0, got.size() - 60))
	# What it put on, for a take back (_reward_back_in); the last 20.
	var parts: Dictionary = ch.state.get("rewards_parts", {}) if ch.state.get("rewards_parts") is Dictionary else {}
	parts[id] = {"xp": maxi(0, int(r.get("xp", 0))), "coins": r.get("coins", {}) if r.get("coins") is Dictionary else {},
		"items": r.get("items", []) if r.get("items") is Array else []}
	while parts.size() > 20:
		parts.erase(parts.keys()[0])
	ch.state["rewards_parts"] = parts
	var Play = load("res://core/play.gd")
	var SRD = load("res://core/srd_items.gd")
	var was_xp: int = Rewards.xp_of(ch)
	var xp := maxi(0, int(r.get("xp", 0)))
	if xp > 0:
		if not (ch.get("identity") is Dictionary):
			ch["identity"] = {}
		ch.identity["xp"] = was_xp + xp
	var coins: Dictionary = r.get("coins", {}) if r.get("coins") is Dictionary else {}
	for k in Rewards.COINS:
		if int(coins.get(k, 0)) > 0:
			Play.receive(ch, int(coins[k]), k)
	for it in (r.get("items", []) if r.get("items") is Array else []):
		var name := str(it.get("name", "")).strip_edges().substr(0, 80)
		if name == "":
			continue
		var q := clampi(int(it.get("qty", 1)), 1, 999)
		var have := {}
		for x in (ch.get("items", []) if ch.get("items") is Array else []):
			if x is Dictionary and str(x.get("name", "")).to_lower() == name.to_lower() and not (x.get("charges") is Dictionary) and not x.get("isContainer", false):
				have = x
				break
		if not have.is_empty():
			Play.set_quantity(ch, str(have.get("id", "")), int(float(have.get("quantity", 1))) + q)  # more of what they have
			continue
		var d: Dictionary = SRD.find(name, Edition.of(ch))
		if d.is_empty():
			d = {"name": name}
		d["quantity"] = q
		Play.add_item(ch, d)
	if is_inside_tree():  # treasure earns dice (core/dice_feats.gd); arrows picked up again aren't any
		var things: int = parts[id]["items"].size() if r.get("ammo", false) != true else 0
		if load("res://ui/dice_moment.gd").loot(get_tree(), ch, coins, things):
			parts[id]["things"] = things  # counted: a take back counts them off
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
		r["was_xp"] = was_xp
		if r.get("claim", false) != true:  # a claimed item: the claim's own card says so
			load("res://ui/reward_card.gd").came(get_tree(), r, self)

# ---------- the loot claim (core/loot.gd) ----------
# After Give out, the players claim the loot in turn (the user's pick, 2026-12-12: D of
# mockups/shots/app/loot-claim-D.png). Like the fight: the host keeps the claim and sends it whole
# after each change ("claim" {c}); anyone asks for a change with "claim_op" {op…}, which the host
# checks (the DM starts, skips and ends it; a player claims or passes on their own turn only). A
# claimed item goes to its player like a reward (it waits for a phone that's away, and a take back
# takes it off again); the DM's record keeps the claim (what was taken, what's left, what happened).
signal claim_changed
const Loot := preload("res://core/loot.gd")
var claim := {}

func claim_op(op: Dictionary) -> void:
	if role == "guest":
		_queue(_out, {"t": "claim_op", "op": op})
	elif role == "host":
		_claim_apply(my_id(), op)

# The DM: start the claim on a record just given out. False when there's nothing in it or nobody.
func claim_start(rid: String) -> bool:
	var r := reward(rid)
	if r.is_empty() or role == "" or not is_dm():
		return false
	var items: Array = Loot.in_claim(r.get("pool", []) if r.get("pool") is Array else [])
	var order: Array = r.get("who", []).filter(func(w): return w.get("on", true)).map(func(w): return {"dev": str(w.dev), "name": str(w.name)})
	if items.is_empty() or order.is_empty():
		return false
	claim_op({"op": "start", "rid": rid, "order": order, "items": items})
	return true

func _claim_apply(from: String, op: Dictionary) -> void:
	var dm_ok := from != "" and from == dm_device()
	var now := Time.get_unix_time_from_system()
	match str(op.get("op", "")):
		"start":
			if not dm_ok or not (op.get("order") is Array) or not (op.get("items") is Array):
				return
			var items := []
			for x in op.items.slice(0, 80):
				if x is Dictionary and str(x.get("k", "")) != "" and str(x.get("name", "")) != "":
					items.append({"k": str(x.k).substr(0, 60), "name": str(x.name).substr(0, 80), "y14": str(x.get("y14", "")).substr(0, 80),
						"y24": str(x.get("y24", "")).substr(0, 80), "art": str(x.get("art", "")).substr(0, 60), "kind": str(x.get("kind", "gear")).substr(0, 10),
						"qty": clampi(int(x.get("qty", 1)), 0, 99), "size": str(x.get("size", "")).substr(0, 12)})
			Loot.end(claim, "A new claim started.", now)
			claim = Loot.start(str(op.get("rid", "")).substr(0, 80), op.order.slice(0, 12), items, now)
		"claim":
			var tk := Loot.claim(claim, from, str(op.get("k", "")), str(op.get("as", "")).substr(0, 80), now)
			if tk.is_empty():
				return
			_reward_to(from, {"id": str(tk.id), "from": str(claim.names.get(from, "")), "at": now, "xp": 0, "coins": {},
				"items": [{"name": str(tk.item), "qty": 1}], "claim": true, "ammo": str(Loot.item(claim, str(tk.k)).get("kind", "")) == "ammo"})
		"pass":
			if not Loot.pass_turn(claim, from, false, now):
				return
		"skip":
			if not dm_ok or not Loot.pass_turn(claim, Loot.cur(claim), true, now):
				return
		"end":
			if not dm_ok or not claim.get("on", false):
				return
			Loot.end(claim, str(op.get("why", "The DM ended the claim.")).substr(0, 80), now)
		_:
			return
	_claim_send()

# The host: the one choosing isn't at the table: skipped like the DM's Skip, after a minute when
# their phone dropped off, after 3 when it said it was going to sleep (screen off, another app: the
# user, 2026-12-12, yes to both). The claim says when (away_at, away_s for this turn, away_turn),
# so the DM's list can say it; back in time, the count stops.
const CLAIM_AWAY_MS := 60 * 1000
const CLAIM_ASLEEP_MS := 3 * 60 * 1000
var claim_away_ms := CLAIM_AWAY_MS  # the tests shorten these
var claim_asleep_ms := CLAIM_ASLEEP_MS

# The host: a device said it was going to sleep (still connected and marked away, or dropped after
# saying so), not just gone quiet.
func _asleep(dev: String) -> bool:
	for id in peers:
		if str(peers[id].device) == dev and peers[id].state == "in":
			return peers[id].get("away", false) == true
	return away.has(dev) and away[dev].get("said", false) == true

func _claim_tick() -> void:
	if not claim.get("on", false):
		return
	var dev := Loot.cur(claim)
	var key := Loot.turn_key(claim)
	var now := Time.get_unix_time_from_system()
	if device_here(dev):
		if claim.has("away_at"):
			claim.erase("away_at")
			claim.erase("away_turn")
			claim.erase("away_s")
			_claim_send()
		return
	var wait := (claim_asleep_ms if _asleep(dev) else claim_away_ms) / 1000.0
	if str(claim.get("away_turn", "")) != key:
		claim["away_turn"] = key
		claim["away_at"] = now
		claim["away_s"] = wait
		_claim_send()
	elif not is_equal_approx(float(claim.get("away_s", 0)), wait):
		claim["away_s"] = wait  # asleep, then dropped off (or the other way): the time from the start
		_claim_send()
	elif now - float(claim.away_at) >= wait:
		claim.erase("away_at")
		claim.erase("away_turn")
		claim.erase("away_s")
		if Loot.skip_away(claim, dev, now):
			_claim_send()

func _claim_send() -> void:
	if role == "host":
		_to_all({"t": "claim", "c": claim})
	_claim_here()

# The claim changed (sent by the host, or this device is the host): the DM's record keeps it; a
# player's card comes up on their turn (with a buzz), else the strip waits (ui/loot_strip.gd).
var _claim_turn_seen := ""

func _claim_here() -> void:
	claim_changed.emit()
	if claim.is_empty():
		return
	if is_dm():
		var r := reward(str(claim.get("rid", "")))
		if not r.is_empty() and r.get("given", false):
			r["claim"] = claim.duplicate(true)
			reward_changed()
		return
	if ch.is_empty() or is_dm_profile(ch) or not (my_id() in claim.get("order", [])) or not is_inside_tree():
		return
	load("res://ui/loot_strip.gd").follow(get_tree(), self)
	var key := "%s/%d/%d" % [str(claim.get("cid", "")), int(claim.get("round", 0)), int(claim.get("at", 0))]
	if Loot.cur(claim) == my_id() and key != _claim_turn_seen:
		_claim_turn_seen = key
		if load("res://ui/reward_card.gd").showing(get_tree()) == null:
			load("res://ui/reward_card.gd").came(get_tree(), {"claim_only": true, "rid": str(claim.rid), "at": Time.get_unix_time_from_system()}, self)
		_buzz("turn")
		_sound("turn")

# ---------- notes carried by familiars ----------
# The user's design (2026-12-08 and 12-09, mockups/shots/app/familiar-notes-options.png, A): a note
# to one player, the DM or everyone; on their screen a familiar crosses, drops it, and it opens
# (ui/familiar_note.gd). Through the host, like heals; a note for a device that's away waits until
# it's back. The DM is told of every note (a copy, read with a tap: "often the DM won't"); the DM's
# note to everyone opens at once, ahead of any other. Not in the combat history: notes are private.
signal notes_changed  # a note came or went: the DM's list (ui/notes_log.gd), the bar's count

const FAMILIARS := ["raven", "owl", "bat", "cat", "rat", "frog"]  # ui/familiars.gd draws them
const NOTE_MAX := 1000
var notes: Array = []  # this device's: received, sent ("mine") and, on the DM's, the copies; oldest first
var _note_wait := {}  # the host: device → messages waiting for it to come back

# to: a player's device id, "all" or "dm"; fam: who carries it ("" = one at random). Its id, or "".
func send_note(to: String, text: String, fam := "") -> String:
	text = text.strip_edges().substr(0, NOTE_MAX)
	if text == "" or role == "" or to == "":
		return ""
	var n := {"id": new_id(), "from_dev": my_id(), "from": char_name(ch), "to": to, "to_name": note_to_name(to),
		"text": text, "fam": fam if fam in FAMILIARS else FAMILIARS[randi() % FAMILIARS.size()],
		"at": Time.get_unix_time_from_system(), "dm": is_dm()}
	notes.append(n.merged({"mine": true, "read": true}))
	notes_changed.emit()
	if role == "guest":
		_queue(_out, {"t": "note", "n": n})
	else:
		_note_host(my_id(), n)
	return str(n.id)

# "everyone", "the DM", or the player's character's name.
func note_to_name(to: String) -> String:
	if to == "all":
		return "everyone"
	if to == "dm" or (to != "" and to == dm_device()):
		return "the DM"
	for pl in players():
		if str(pl.get("id", "")) == to:
			return str(pl.get("name", "?"))
	return "?"

# Unread copies of other people's notes (the DM's count on the bar).
func notes_unread() -> int:
	return notes.filter(func(x): return x.get("copy", false) and not x.get("read", false)).size()

func note_read(id: String) -> void:
	for x in notes:
		if str(x.get("id", "")) == id and not x.get("read", false):
			x["read"] = true
			notes_changed.emit()

# The host: a note from `from` (checked) to each of its devices, and a copy to the DM.
func _note_host(from: String, n: Dictionary) -> void:
	n = {"id": str(n.get("id", "")).substr(0, 40), "from_dev": from, "from": str(n.get("from", "?")).substr(0, 60),
		"to": str(n.get("to", "")).substr(0, 40), "to_name": str(n.get("to_name", "")).substr(0, 60),
		"text": str(n.get("text", "")).substr(0, NOTE_MAX), "fam": str(n.get("fam", "")) if str(n.get("fam", "")) in FAMILIARS else "raven",
		"at": float(n.get("at", Time.get_unix_time_from_system())), "dm": from == dm_device() and from != ""}
	if n.id == "" or n.text == "":
		return
	var dm := dm_device()
	var devs := []
	if n.to == "all":
		for pl in players():
			if str(pl.get("id", "")) != from:
				devs.append(str(pl.id))
	elif n.to == "dm":
		devs.append(dm)
	else:
		devs.append(n.to)
	for d in devs:
		if d != "" and d != from:
			_note_to(d, n, false)
	if dm != "" and dm != from and not (dm in devs):
		_note_to(dm, n, true)

func _note_to(device: String, n: Dictionary, copy: bool) -> void:
	if device == my_id():
		_note_in(n, copy)
		return
	var m := {"t": "note_in", "n": n, "copy": copy}
	_send_or_wait(device, m)

# The host: to a player's device now, or when it's back: one that said "away" (its screen off) keeps
# its connection for up to 15 s, and what goes into it then is lost (the review, 2026-12-25: a note,
# a reward or a handout sent in those seconds never came).
func _send_or_wait(device: String, m: Dictionary) -> void:
	for id in peers:
		if peers[id].state == "in" and str(peers[id].device) == device and not peers[id].get("away", false):
			_send_to(peers[id], m)
			return
	if not _note_wait.has(device):
		_note_wait[device] = []
	_note_wait[device].append(m)

func _note_in(n: Dictionary, copy: bool) -> void:
	for x in notes:
		if str(x.get("id", "")) == str(n.get("id", "")):
			return  # twice (back after a drop): once
	var x := n.duplicate()
	x["copy"] = copy
	x["read"] = false
	notes.append(x)
	notes_changed.emit()
	if not copy and is_inside_tree() and is_dm() and load("res://core/oath.gd").asked(str(x.get("text", ""))) and load("res://ui/sense_card.gd").came(get_tree(), x, self):
		x["read"] = true  # a paladin's Divine Sense: a card with the answer ready, no familiar
		return
	if not copy and is_inside_tree():
		load("res://ui/familiar_note.gd").came(get_tree(), x, self)

# ---------- handouts: a letter or a picture from the DM (core/handouts.gd) ----------
# The user's picks, 2026-12-25 (docs/DECISIONS.md). The DM's device sends one to the host with the
# devices it's for, the host passes it on as it does notes (one away gets it when they're back), and
# each player's device says when it was opened, for the DM's "2 of 3 opened it". Only the DM shows
# one, and never to the test players. An app from before this doesn't know it: it counts as not opened.
const Handouts := preload("res://core/handouts.gd")
signal handouts_changed  # one was shown, opened or came in: the DM's list, the player's Notes tab

# The devices it would go to: every player but the DM, or the one named.
func handout_devs(to: String) -> Array:
	var out := []
	for pl in players():
		var id := str(pl.get("id", ""))
		if id != "" and id != dm_device() and not is_tester(id) and (to == "all" or to == id):
			out.append(id)
	return out

# Whether what this device sends gets there: a guest whose connection is lost or not yet made sends
# into nothing (_connect empties what waited to go).
func linked() -> bool:
	return role == "host" or (role == "guest" and status.begins_with("At "))

# The DM shows it: to "all" or a player's device. How many it went to (0: nobody there, the table
# isn't reached just now, or its picture is gone from this device).
func show_handout(h: Dictionary, to: String) -> int:
	if not linked() or not is_dm():
		return 0
	var devs := handout_devs(to)
	var sid := Handouts.new_id()
	var m: Dictionary = Handouts.pack(h, sid) if devs.size() else {}
	if m.is_empty():
		return 0
	Handouts.mark_shown(h, sid, to, note_to_name(to), devs)
	_saved()
	if role == "guest":
		_queue(_out, {"t": "handout", "devs": devs, "h": m})
	else:
		_handout_host(m, devs, char_name(ch), my_id())
	handouts_changed.emit()
	return devs.size()

func _handout_host(h, devs, from: String, by: String) -> void:
	var c: Dictionary = Handouts.clean(h)
	if c.is_empty() or not (devs is Array):
		return
	_handout_by[str(c.sid)] = by
	var m := {"t": "handout_in", "h": c, "from": from.left(60), "at": Time.get_unix_time_from_system()}
	for d in handout_devs("all"):
		if d in devs:
			_handout_to(d, m)

func _handout_to(device: String, m: Dictionary) -> void:
	if device == my_id():
		if str(m.t) == "handout_in":
			_handout_in(m)
		else:
			_handout_opened_by(str(m.dev), str(m.id), str(m.sid))
		return
	if str(m.t) == "handout_in" and _note_wait.has(device):  # shown again while they're away: only the last one waits (a picture is big)
		_note_wait[device] = _note_wait[device].filter(func(x): return not (str(x.get("t", "")) == "handout_in" and str(x.h.id) == str(m.h.id)))
	_send_or_wait(device, m)

func _handout_in(m: Dictionary) -> void:
	var c: Dictionary = Handouts.clean(m.get("h"))
	if c.is_empty() or ch.is_empty() or as_dev != "":
		return
	if str(Handouts.get_one(ch, str(c.id)).get("sid", "")) == str(c.sid):
		return  # twice (back after a drop): once
	var h: Dictionary = Handouts.take(ch, c, str(m.get("from", "The DM")), float(m.get("at", Time.get_unix_time_from_system())))
	if h.is_empty():
		say("handout", "The DM showed you a picture, but this device couldn't save it.", 8)
		return
	_saved()
	handouts_changed.emit()
	if is_inside_tree():
		load("res://ui/handout_view.gd").came(get_tree(), h, self)

# This player opened it (ui/handout_view.gd): the DM's row counts it.
func handout_opened(h: Dictionary) -> void:
	_tell_opened(h)
	if h.get("seen", false) == true:
		return
	h["seen"] = true
	_saved()
	handouts_changed.emit()

func _tell_opened(h: Dictionary) -> void:
	if as_dev != "" or not linked():
		return
	if role == "guest":
		_queue(_out, {"t": "handout_seen", "id": str(h.get("id", "")), "sid": str(h.get("sid", ""))})
	else:
		_handout_seen(my_id(), str(h.get("id", "")), str(h.get("sid", "")))

# In at a table (again): what was opened meanwhile, at home or with the connection lost, is said once
# more. The DM's device counts each player once.
func _tell_opened_again() -> void:
	for h in Handouts.list(ch).slice(0, 10):
		if h is Dictionary and h.get("seen", false) == true:
			_tell_opened(h)

# The host: a player opened one; the DM who showed it hears of it (another may be the DM by now).
var _handout_by := {}  # a show's id → the device that showed it

func _handout_seen(dev: String, id: String, sid: String) -> void:
	_handout_to(str(_handout_by.get(sid, dm_device())), {"t": "handout_seen_in", "dev": dev, "id": id, "sid": sid})

func _handout_opened_by(dev: String, id: String, sid: String) -> void:
	if Handouts.mark_seen(ch, id, sid, dev):
		_saved()
		handouts_changed.emit()

# ---------- the fight: turn order, initiative, conditions (core/fight.gd) ----------
# The user, 2026-12-07: the DM starts it, everyone rolls initiative (the app's dice or their own),
# the tracker shows whose turn and each one's conditions; it works the same for a player who only
# uses the sheet, so every step goes through here. The host keeps the fight and sends it whole
# after each change ("fight" {f}); anyone asks for a change with "fight_op" {op...}, which the
# host checks (the DM does anything; a player rolls, ends their own turn, says their conditions).
# Off a table, the device keeps its own fight (a DM with one tablet).
signal fight_changed
const Fight := preload("res://core/fight.gd")
var fight := {}
# The party split (the user as a DM, 2026-12-13: "the DM needs a way to run multiple combat sessions,
# in multiple rooms"; their pick B + A of mockups/shots/app/split-fights-options.jpg; "we have had as
# many as 12 fights, each in a different room ... this does not need to have a max fight code
# limit"): one fight runs (fight), the others wait here as they stopped (same round, same turn), the
# one waiting longest first. No limit on how many.
var held: Array = []
var swap_rounds := true  # the DM's: at the end of a round, the next fight's round (ui/fight_chips.gd)

# The fight kept on the host's own storage (2026-12-14, the user: "yes to your suggested fixes"):
# it lived only in the host's memory, so when Android closed the app (the screen off too long, a
# call) it was gone. Every change writes it (the fight, the waiting fights, Turns, Speed, the
# History) under its map's file name; hosting that map again asks "Pick up Eri's fight where it
# stopped?" (ui/table_banner.gd). A fight that ends takes its save with it; one still on when the
# table ends stays, to finish next time. The DM's maps already keep the tokens and the monsters'
# hit points. Later (the Adventures plan, TASKLIST) this file moves into the adventure's folder.
var _fight_offers := {}  # map file → the fight saved there, until the host answers (read at hosting)
var _fight_save_due := false
# The map the fight began on (or was picked up on): its save stays under that map while the DM shows
# another (Antigravity's review, 2026-12-14: saved under whatever map was shared, it overwrote that
# map's own save and left the first one behind).
var _fight_map := ""

static func _fight_file() -> String:
	var args := OS.get_cmdline_args()
	var si := args.find("-s")
	if si >= 0 and si + 1 < args.size() and str(args[si + 1]).begins_with("res://"):
		return OS.get_cache_dir().path_join("cc-test-table-fight.json")  # a check or a tool: never the player's
	return "user://table_fight.json"

static func _fight_store() -> Dictionary:
	var fa := FileAccess.open(_fight_file(), FileAccess.READ)
	if fa == null:
		return {}
	var j = JSON.parse_string(fa.get_as_text())
	return j if j is Dictionary else {}

static func _fight_ok(s) -> bool:
	return s is Dictionary and s.get("fight") is Dictionary and s.fight.get("on", false) == true and s.fight.get("list") is Array

# Every saved fight, map file → {at, fight, held, walk, pace, swap, log}; the numbers whole again
# (JSON reads 3 back as 3.0).
static func fights_saved() -> Dictionary:
	var j := _fight_store()
	if not (j.get("maps") is Dictionary):
		return {}
	var out := {}
	for k in j.maps:
		var s = j.maps[k]
		if _fight_ok(s):
			out[str(k)] = _whole(s)
	return out

# The paused fights (the user's pick B, 2026-12-21, mockups/shots/app/fight-resume-options.jpg): a fight
# saved on a map that the DM didn't pick up, starting a new one in another room. Map file → [{at, fight,
# held}], kept until the DM taps its chip (it joins the fights) or holds it (it ends).
static func fights_paused() -> Dictionary:
	var j := _fight_store()
	var out := {}
	if j.get("paused") is Dictionary:
		for k in j.paused:
			var l: Array = (j.paused[k] as Array).filter(func(x): return _fight_ok(x)) if j.paused[k] is Array else []
			if not l.is_empty():
				out[str(k)] = _whole(l)
	return out

static func _whole(v):
	if v is float and v == floorf(v) and absf(v) < 9.0e15:
		return int(v)
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _whole(v[k])
		return d
	if v is Array:
		return (v as Array).map(func(x): return _whole(x))
	return v

static func _fights_write(all: Dictionary, paused = null) -> void:
	var file := _fight_file()
	if not (paused is Dictionary):
		paused = fights_paused()
	if all.is_empty() and (paused as Dictionary).is_empty():
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
		return
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var fa := FileAccess.open(file + ".new", FileAccess.WRITE)
	if fa == null:
		return
	fa.store_string(JSON.stringify({"v": 1, "maps": all, "paused": paused}, "", false, true))
	fa.close()
	DirAccess.rename_absolute(file + ".new", file)  # whole or not at all (the app closed mid-write)

# Only the DM's device keeps a fight (the user, 2026-12-21: "a players device does not save a fight"):
# the DM hosting, or the DM at a player's table (what the host sends, under the table's map). A player who
# hosts keeps none and is never asked.
func keeps_fights() -> bool:
	return role != "" and is_dm_profile(ch) and is_dm() and not testing()  # a test party's fight isn't kept

func _fight_save_soon() -> void:
	if not keeps_fights():
		return
	if in_fight() and _fight_map == "":
		_fight_map = shared_file  # now, as it starts (the save runs later, maybe after a map change)
	if not _fight_save_due:
		_fight_save_due = true
		_fight_save.call_deferred()

func _fight_save() -> void:
	_fight_save_due = false
	if not keeps_fights():
		return
	if in_fight() and _fight_map == "":
		_fight_map = shared_file
	if _fight_map == "":
		return  # no fight here since hosting began: nothing of ours to save or remove
	var all := fights_saved()
	if in_fight():
		all[_fight_map] = {"at": Time.get_unix_time_from_system(), "table": table_name, "fight": fight, "held": held,
			"walk": walk, "pace": pace, "swap": swap_rounds, "log": combat_log}
		if _fight_offers.has(_fight_map):
			# A new fight here: the old one's question goes, and the old fight is paused (a chip by its
			# room), not lost. Fight!'s No in its own room drops it before (fight_drop_saved).
			var old: Dictionary = _fight_offers[_fight_map]
			_fight_offers.erase(_fight_map)
			if str(old.fight.get("id", "")) != str(fight.get("id", "")):
				_pause_saved(_fight_map, old)
			if str(alert.get("kind", "")) == "fight_saved":
				dismiss()
	else:
		all.erase(_fight_map)  # its fight is over
		_fight_map = ""
	_fights_write(all)

# This map has a fight saved: the DM is asked once everyone in it is back (again after another message
# passes); with someone missing, or after Not now, Fight! asks (ui/fight_pick.gd). Not on another map.
var _fight_not_now := {}  # map file → true: Not now said to its question

func _fight_ask() -> void:
	if not keeps_fights() or in_fight() or not _fight_offers.has(shared_file) or _fight_not_now.has(shared_file) \
			or str(alert.get("kind", "")) == "fight_saved" or not fight_missing(_fight_offers[shared_file]).is_empty():
		return
	say("fight_saved", fight_back_text(_fight_offers[shared_file]))

# The saved fight on the map shown now, for the DM ({} if none).
func saved_here() -> Dictionary:
	var s: Dictionary = _fight_offers.get(shared_file, {}) if keeps_fights() else {}
	return {} if s.is_empty() or _busy_fight_ids().has(str(s.fight.get("id", ""))) else s

# Who of a saved fight's players isn't at the table now (their names): passed over until they're back.
func fight_missing(s: Dictionary) -> Array:
	var here := {}
	for pl in players():
		if pl is Dictionary and not pl.get("away", false):
			here[str(pl.get("id", ""))] = true
	here[my_id()] = true
	var out := []
	for f in [s.get("fight", {})] + (s.get("held", []) if s.get("held") is Array else []):
		for e in (f.get("list", []) if f is Dictionary and f.get("list") is Array else []):
			var d := str(e.get("dev", "")) if e is Dictionary else ""
			if d != "" and not here.has(d) and not out.has(str(e.get("name", "?"))):
				out.append(str(e.get("name", "?")))
	return out

# Not now: the question goes, the fight stays saved; Fight! offers it.
func fight_not_now() -> void:
	_fight_not_now[shared_file] = true
	if str(alert.get("kind", "")) == "fight_saved":
		dismiss()

# A saved fight set aside: paused, kept with the map's others.
func _pause_saved(file: String, s: Dictionary) -> void:
	var p := fights_paused()
	var l: Array = p.get(file, [])
	l.append({"at": s.get("at", Time.get_unix_time_from_system()), "fight": s.fight, "held": s.get("held", [])})
	p[file] = l
	_fights_write(fights_saved(), p)

# Fight!'s No in the saved fight's own room (or the whole map): it's over; everyone rolls anew.
func fight_drop_saved() -> void:
	fight_forget()

# The paused fights of the map shown now (the DM's).
func paused_here() -> Array:
	return fights_paused().get(shared_file, []) if keeps_fights() else []

# A paused fight's chip tapped: it joins the fights (the rotation of the party split), or runs when none does.
func fight_unpause(id: String) -> void:
	var p := fights_paused()
	var l: Array = p.get(shared_file, [])
	var s := {}
	for x in l:
		if str(x.fight.get("id", "")) == id:
			s = x
	if s.is_empty() or not keeps_fights():
		return
	l.erase(s)
	if l.is_empty():
		p.erase(shared_file)
	else:
		p[shared_file] = l
	_fights_write(fights_saved(), p)
	if role == "guest":
		_queue(_out, {"t": "fight_back", "s": s, "join": true})
	else:
		_fight_back_in(s, true)

# A paused fight's chip held, End it: gone.
func fight_end_paused(id: String) -> void:
	var p := fights_paused()
	var l: Array = (p.get(shared_file, []) as Array).filter(func(x): return str(x.fight.get("id", "")) != id)
	if l.is_empty():
		p.erase(shared_file)
	else:
		p[shared_file] = l
	_fights_write(fights_saved(), p)
	map_changed.emit()

# "Pick up Eri and Jenna's fight where it stopped? Round 3, the Bandit's turn, and 1 more fight
# waiting. Saved Friday at 21:40." (the day and time only when it's from another session)
# Where a saved fight stopped: "Round 3, the Bandit's turn, and 1 more fight waiting".
static func fight_at_text(s: Dictionary) -> String:
	var f: Dictionary = s.get("fight", {})
	var net = running(Engine.get_main_loop()) if Engine.get_main_loop() is SceneTree else null
	var ce: Dictionary = Fight.entry(f, str(f.get("cur", "")))
	var cur: String = net.turn_name(ce, false, "") if net != null else str(ce.get("name", ""))  # (one the DM hides isn't named)
	var at := ("Round %d, %s's turn" % [int(f.round), cur]) if int(f.get("round", 0)) > 0 and cur != "" else \
		("Round %d over, the moves outside" % (int(f.round) - 1) if int(f.get("round", 0)) > 1 else "Rolling initiative")
	var more: int = (s.held as Array).size() if s.get("held") is Array else 0
	if more > 0:
		at += ", and %d more fight%s waiting" % [more, "" if more == 1 else "s"]
	return at

static func fight_back_text(s: Dictionary) -> String:
	var f: Dictionary = s.get("fight", {})
	var t := "Pick up %s where it stopped? %s." % [Fight.label(f), fight_at_text(s)]
	var when := float(s.get("at", 0))
	if when > 0 and Time.get_unix_time_from_system() - when > 6 * 3600:
		var d := Time.get_datetime_dict_from_unix_time(int(when) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
		var days := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
		t += " Saved %s at %02d:%02d." % [days[int(d.weekday) % 7], int(d.hour), int(d.minute)]
	return t

# The host's Pick it up: the fight as it stopped. The players not back yet keep their spot (away,
# as when a phone sleeps), so the fight waits for them instead of seeing them gone and ending.
func fight_resume() -> void:
	var s: Dictionary = saved_here()
	_fight_offers.erase(shared_file)
	if str(alert.get("kind", "")) == "fight_saved":
		dismiss()
	if s.is_empty() or in_fight():
		return
	if role == "guest":
		_queue(_out, {"t": "fight_back", "s": s})  # the DM at a player's table: the host runs it
		return
	_fight_back_in(s, false)

# The host takes a saved fight back: its own DM's, or one the DM at its table sent ("fight_back"). join: a
# paused fight's chip, into the waiting fights when one runs (the party split's rotation).
func _fight_back_in(s: Dictionary, join: bool) -> void:
	if role != "host" or not _fight_ok(s):
		return
	if in_fight():
		if not join or _busy_fight_ids().has(str(s.fight.get("id", ""))):
			return
		var more: Array = [s.fight] + (s.held as Array).filter(func(x): return _fight_ok({"fight": x})) if s.get("held") is Array else [s.fight]
		the_clock()
		for f in more:
			f.erase("undo_n")
			_clock_anchor(f)
			held.append(f)
		_fight_away(more)
		_fight_log("%s joins the fights, as it stopped." % Fight.label(s.fight))
		_fight_send()
		_send_tokens()
		map_changed.emit()
		changed.emit()
		return
	fight = s.fight
	fight.erase("undo_n")  # its Undo was for this app's memory, gone with it (a dead ‹ Undo chip else)
	_fight_map = shared_file
	held = (s.held as Array).filter(func(x): return x is Dictionary and x.get("on", false) == true) if s.get("held") is Array else []
	walk = s.walk if s.get("walk") is Dictionary else {}
	pace = s.pace if s.get("pace") is Dictionary else {}
	if s.get("swap") is bool:
		swap_rounds = s.swap
	the_clock()
	for f in [fight] + held:
		_clock_anchor(f)  # its seconds from now: the clock went on without it, or it's another day
	_fight_undo = []
	if s.get("log") is Array:
		# The saved History, with the lines that came since hosting (a player's check, a Wild Shape
		# back on joining) after it: those alone once wiped it (Antigravity's review, 2026-12-14). Its
		# lines came long ago: their effects and sounds don't play again.
		var have := {}
		var back: Array = (s.log as Array).filter(func(x): return x is Dictionary and str(x.get("id", "")) != "")
		for x in back:
			have[str(x.id)] = true
			_came[str(x.id)] = 0.0
		combat_log = back + combat_log.filter(func(x): return not have.has(str(x.get("id", ""))))
		if combat_log.size() > LOG_MAX:
			combat_log = combat_log.slice(combat_log.size() - LOG_MAX)
	_fight_away([fight] + held)
	_to_all({"t": "log_all", "list": combat_log})
	combat_changed.emit()
	_fight_log(_on_to_line(fight, "Picked up"))
	_send_players()
	_send_tokens()
	_fight_send()
	_walk_here()
	_switches_on(dm != "")  # the fight's own Turns and Speed came with it: as the DM has them now (a DM new here: the fight's, not another DM's)
	map_changed.emit()
	changed.emit()

# The players of fights picked up who aren't back yet keep their spot (away, as when a phone sleeps), so a
# fight waits for them (passed over) instead of seeing them gone and ending.
func _fight_away(fights: Array) -> void:
	var here := {}
	for pid in peers:
		if peers[pid].state == "in":
			here[str(peers[pid].device)] = true
	var now := Time.get_ticks_msec()
	for f in fights:
		for e in f.get("list", []):
			var d := str(e.get("dev", "")) if e is Dictionary else ""
			if d != "" and d != my_id() and not here.has(d) and not away.has(d):
				away[d] = {"char": str(e.get("name", "?")), "name": "", "until": now + AWAY_SAID_MS, "said": true}

# The host's No: that fight is over; its save goes, and the phones back already let it go (they
# kept it on screen from before the host closed: Antigravity's review, 2026-12-14). Quietly: no
# rewards for a fight nobody finished.
func fight_forget() -> void:
	_fight_offers.erase(shared_file)
	var all := fights_saved()
	if all.has(shared_file):
		all.erase(shared_file)
		_fights_write(all)
	if str(alert.get("kind", "")) == "fight_saved":
		dismiss()
	if role == "host" and not in_fight():
		_to_all({"t": "fight", "f": {}, "held": [], "dropped": true})
		_don_late()

# A map replaced by an imported copy, or removed (ui/map_view.gd): a fight saved on it goes too, or
# hosting it again would offer to pick up a fight whose tokens aren't there (the user, 2026-12-21:
# "removing active combat from a map is a good idea too"). net: the running table, whose question about
# that map goes as well. Never the fight running now (the Maps list offers neither for its map).
static func forget_saved_fight(file: String, net = null) -> void:
	if file == "":
		return
	var all := fights_saved()
	var paused := fights_paused()
	if all.has(file) or paused.has(file):
		all.erase(file)
		paused.erase(file)  # its paused ones too
		_fights_write(all, paused)
	if net != null:
		net._fight_offers.erase(file)
		if file == str(net.shared_file) and str(net.alert.get("kind", "")) == "fight_saved":
			net.dismiss()

# The map a fight runs on now (its waiting fights are on it too): "" with no fight.
func fight_on_map() -> String:
	if not in_fight():
		return ""
	return _fight_map if _fight_map != "" else shared_file

var host_device := ""  # a guest: the host's device id (in its welcome)
var _conds_sent := ""  # this device's conditions as last told to the fight
var _conds_at := 0

func in_fight() -> bool:
	return fight.get("on", false) == true

# A fight on at this device's table: no rests until it ends (core/play.gd NO_REST).
static func fight_now(tree: SceneTree = null) -> bool:
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	var n = running(tree) if tree != null else null
	return n != null and n.in_fight()

# A teleport waiting for its square (core/in_app.gd: Misty Step): {what, ft, sight, at, when}. The map
# lights the squares within ft of your token, and the move there spends no feet. It lasts until
# it's used, the turn moves on, or 5 minutes pass.
# sight: only to a square your token sees (core/landing.gd); where: "you can see", or the spell's own words (Dimension
# Door's needs none), by its name when it isn't said.
var jump := {}

func start_jump(what: String, ft: int, where := "") -> void:
	jump = {"what": what, "ft": ft, "sight": load("res://core/in_app.gd").needs_sight(where if where != "" else load("res://core/in_app.gd").teleport_to(what)), "at": Time.get_ticks_msec(), "when": _turn_key()}
	map_changed.emit()

func jump_now() -> Dictionary:
	if not jump.is_empty() and (Time.get_ticks_msec() - int(jump.at) > 300000 or str(jump.when) != _turn_key()):
		jump = {}
	if jump.is_empty() and ready_walk_ft() > 0:
		return {"what": "The move you readied" if off_walk_ft() <= 0 else "Remarkable Athlete", "ft": ready_walk_ft() / step_cost(), "walk": true}  # round the walls, and it can draw opportunity attacks
	return jump

# Why your token can't go from was to to (squares; feet: a square's), or "". A teleport goes there off your turn too
# (a Dimension Door you readied: a review, 2026-12-25), only not while the DM's Freeze is on.
func move_why(was: Vector2i, to: Vector2i, feet: int) -> String:
	var jp := jump_now()
	if not frozen and not jp.is_empty() and Fight.squares_between(was, to) * feet <= int(jp.ft):
		return ""
	return act_block("move")

var _jumped_until := 0  # msec: the move about to be sent is a teleport's

func jump_done(landed := false) -> void:
	if landed:
		_jumped_until = Time.get_ticks_msec() + 2000
	jump = {}

func _turn_key() -> String:
	return "%s/%s/%s" % [str(fight.get("id", "")), str(int(fight.get("round", 0))), str(fight.get("cur", ""))] if in_fight() else ""

# This device's entry in the fight (its player's token), or {}.
func my_entry() -> Dictionary:
	for e in fight.get("list", []):
		if str(e.get("dev", "")) == my_id() and my_id() != "":
			return e
	return {}

# The fight this device's player is in, running or waiting; {} when none (the party split: a spell
# cast outside every fight belongs to none, not to another room's).
func my_fight() -> Dictionary:
	if not in_fight():
		return {}
	for f in [fight] + held:
		if _dev_in(f, my_id()):
			return f
	return {}

# This device's entry in its own fight, running or waiting (the party split: a phone in a waiting
# fight rolls initiative and sends its conditions there, HELD_OPS; Antigravity's review,
# 2026-12-14: my_entry() is the running fight's alone, so neither happened), or {}.
func my_any_entry() -> Dictionary:
	for e in my_fight().get("list", []):
		if str(e.get("dev", "")) == my_id() and my_id() != "":
			return e
	return {}

func is_my_turn() -> bool:
	var e := my_entry()
	return in_fight() and int(fight.get("round", 0)) > 0 and not e.is_empty() and str(fight.get("cur", "")) == str(e.id)

# ---------- the turn lock and the DM's Freeze (the user's pick A, 2026-12-12:
# mockups/shots/app/turn-lock-options.jpg) ----------
# In a fight a player acts on their own turn only, and an Attack action has as many attacks as they
# have (Extra Attack; Action Surge doubles; the DM's +1); the DM's Freeze stops every player. What's
# locked shows greyed with a lock and the reason; the sheet, the map to look at, reactions (an
# opportunity attack, Shield), saves the DM calls for, initiative and checks stay open. The DM is
# never stopped, and has the final say (Freeze, +1 attack).
signal frozen_changed
var frozen := false  # the host keeps it; guests hear it with the players list
var _act_kit := {}
var _act_kit_for := ""

# Why this player can't do kind now, or "" when they can. kind: "move", "attack", "cast" (a spell
# that takes the action), "action" (Dash, Grapple…), "bonus", "turn" (anything else on their turn:
# a damage roll), "reaction" (only the Freeze stops it). n: attacks this action has instead of
# Extra Attack's (Eldritch Blast's beams). a: the attack tapped, for the cantrip rule (_cantrip_block);
# {} asks about "an attack at all" (the turn strip).
var lock_off := false  # tests of other things only

func act_block(kind: String, n := 0, a := {}) -> String:
	if role == "" or is_dm() or lock_off:
		return ""
	if frozen:
		return "Paused by the DM."
	if fight_waits():
		return "Your fight waits: the DM is with the others."
	# Incapacitated, Stunned, Paralyzed, Petrified, Unconscious: no actions, bonus actions or
	# reactions, in a fight or not (the sheet's buttons too; the review, 2026-12-15).
	if (kind in ["attack", "cast", "action", "bonus", "reaction"] or a.get("spell") is Dictionary) and ch is Dictionary and not ch.is_empty():
		var stop: String = load("res://core/play.gd").cant_act(ch)
		if stop != "":
			return "%s: no actions, bonus actions or reactions." % stop
		if kind == "reaction" and no_reacts() != "":
			return "%s: no reactions." % no_reacts()
		var Items = load("res://core/item_play.gd")
		if (kind in ["attack", "cast"] or a.get("spell") is Dictionary) and Items.cloud(ch):
			return Items.CLOUD_WHY
	var e := my_entry()
	if kind == "reaction":
		return "Surprised: no reaction until your first turn is over." if surprised() else spell_why(a)
	if not in_fight() or e.is_empty():
		if kind == "move" and walk_by_rounds() and walk_mover() != my_id():
			return outside_wait_line()
		if kind == "move" and walk_on() and walk_mover() != my_id():
			return "Not your move: %s is up." % walk_name()
		if kind == "move" and pace_done_here():
			return "You're done moving: the others are still going."
		return ""
	if int(fight.get("round", 0)) <= 0:
		return "Not yet: initiative first."
	if not is_my_turn():
		if kind in ["attack", "cast"] and _ready_kept() and no_reacts() != "":
			return "%s: no reactions, so not what you readied." % no_reacts()
		if kind in ["attack", "cast"] and not a.get("ritual", false) and readied(a):
			var w := spell_why(a, turn)
			return "" if w == "" else "%s A readied spell counts as cast on the turn you readied it." % w
		return "Not your turn: %s is up." % cur_name()
	# Surprised, by 2014's rule (core/fight.gd cant_yet). A bonus action goes with the action: SRD 5.1,
	# "anything that deprives you of your ability to take actions also prevents you from taking a bonus
	# action". A 2014 barbarian's Feral Instinct: rage first (the bonus action), then the turn is theirs.
	if surprised():
		var feral := feral_instinct()
		if feral == "":
			return "Surprised: you can't move or act on your first turn."
		if feral == "rage" and kind != "bonus":
			return "Surprised: rage first (Feral Instinct), then you can move and act."
	# 2014 Haste's end (SRD 5.1): "can't move or take actions until after its next turn" (core/item_play.gd
	# lethargy; 2024's is the Incapacitated condition, above). No bonus action either (the same words);
	# reactions aren't named, so they stay open (Duet's SRD gaps, 2026-12-20, #21).
	if kind in ["attack", "cast", "action", "bonus", "turn"] and ch is Dictionary and not ch.is_empty():
		var tired: String = load("res://core/item_play.gd").lethargy(ch, true)
		if tired != "":
			return "%s: you can't move or take actions or a bonus action. Reactions are still yours." % tired
	if kind == "bonus" and TurnDue.wild_24(self, e):
		return "Confused: no bonus actions."
	var tu := my_turn()
	var used := int(tu.get("attacks", 0))
	# Haste's one attack (ui/turn_ui.gd); Flurry of Blows' two unarmed strikes, the bonus action's own
	# (Duet's classes check, 2026-12-17: the ki was spent, then "Both attacks used").
	var more := more_attacks() + own_more() + (1 if tu.get("hasteAtk", false) else 0) + int(tu.get("flurry", 0))
	var acts := attack_acts(tu)
	var allowed := attacks_allowed() if n <= 0 else n * acts + more
	var surge: bool = tu.get("surge", false)
	var sb := spell_why(a) if kind in ["cast", "bonus", "turn"] else ""
	match kind:
		"attack":
			if used > 0 and one_attack():
				return "Slowed: one attack a turn, and it's used."
			var cw := _cantrip_block(tu, used, more, a)
			if cw == "ok":
				return ""
			if cw != "":
				return cw
			if acts == 0 and used >= more:
				return "Your actions are used." if surge else "Your action is used."
			if used >= allowed:
				if allowed == 1:
					return "Your attack is used."
				return "%s used (%d of %d)." % ["Both attacks" if allowed == 2 else "All %d attacks" % allowed, allowed, allowed]
		"cast", "action":
			# A whole action left: not taken by the Attack action (begun or done), a cantrip or
			# another action (Antigravity's review, 2026-12-16: with Action Surge, both actions on
			# attacks and then Dash made three). Haste's one weapon attack is its own action.
			var k := per_action()
			var main := main_swings(tu)
			if ceili(float(main) / k) + other_acts(tu) >= (2 if surge else 1):
				# The Attack action under way, with swings of it left (Extra Attack's second): that's what
				# took the action, and those swings are still to come (the user's test, 2026-12-20: "Your
				# action is used." with an attack left). Counted as the Action tile's dots count: the
				# Attack action's own, not Haste's or the DM's extra one; those come after, in a sentence
				# of their own (_still_yours).
				var left := (k - main % k) if main % k != 0 and ceili(float(main) / k) <= attack_acts(tu) else 0
				var still := _still_yours(tu)
				if left > 0:
					var lw := "%d attack%s left" % [left, "" if left == 1 else "s"]
					return (("Both your actions are taken: the Attack action has %s." % lw) if surge else "Your action is the Attack action: %s." % lw) + still
				return ("Your actions are used." if surge else "Your action is used.") + still
			if kind == "cast" and _magic_twice(tu):
				return SURGE_MAGIC
		"bonus":
			if tu.get("bonus", false):
				return "Your bonus action is used."
	return sb

# The spells already cast on this turn of yours (core/fight.gd spell_block) and the one tapped, a.spell: why it
# can't be cast now, or "". A reaction spell too: "on a turn" (2024), "during the same turn" (2014), so Shield
# against an opportunity attack on your own turn; on anyone else's turn it's free.
# tu: the turn it counts in. A readied spell's is the one it was readied in: "When you ready a spell, you cast it as
# normal but hold its energy" (SRD 5.1; 5.2 the same).
func spell_why(a: Dictionary, tu := my_turn()) -> String:
	var done = tu.get("spells")
	if not (a.get("spell") is Dictionary) or not (done is Array):
		return ""
	return Fight.spell_block(Edition.of(ch) if ch is Dictionary else "2014", done, Fight.spell_info(a.spell, ch if ch is Dictionary else {}, a.get("quick", false) == true))

# 2024's Action Surge (SRD 5.2, Fighter 2): "you can take one additional action, except the Magic action": one
# action's worth of spells in the turn (a cantrip in place of an attack is the Attack action's). 2014's may be
# any action. Whether this turn's Magic action is taken already.
const SURGE_MAGIC := "Action Surge's extra action can't be for a spell (2024 rules): your other action was one."

func _magic_twice(tu: Dictionary) -> bool:
	if not tu.get("surge", false) or not (ch is Dictionary) or ch.is_empty() or not Edition.is_2024(ch):
		return false
	var cast: bool = tu.get("spells") is Array and tu.spells.any(func(s): return s is Dictionary and str(s.get("ct", "")) == "action" and not s.get("quick", false))
	return cast or (int(tu.get("cantrip_casts", 0)) > 0 and not load("res://core/play.gd").cantrip_swings(ch))

const CANTRIP_WHOLE := "A cantrip takes your whole action, so it can't be one of the Attack action's swings."

# The Attack action and a cantrip with an attack roll (the gauntlet and Codex, 2026-12-15). Without
# a feature that lets one replace an attack (core/play.gd cantrip_swings), a cantrip is a whole
# action: its first roll takes the rest of the Attack action under way and one whole action's
# attacks (cantrip_used), so with one action: not after a swing, no swing after it, one cast; with
# Action Surge's two: two casts, or one and an Attack action. With such a feature: one attack, one
# cantrip per action. Eldritch Blast's other beams take nothing. The turn keeps cantrip (the last
# cast), cantrip_n (its rolls: 1, or the beams), cantrip_rolls, cantrip_casts, cantrip_took (the
# attacks the casts took). Returns a reason, "ok" (allowed: the counts don't apply), or "" (the
# counts decide). Haste's and the DM's extra attack are weapon attacks: not for a cantrip.
func _cantrip_block(tu: Dictionary, used: int, more: int, a: Dictionary) -> String:
	var cn := str(tu.get("cantrip", ""))
	var spell := str(a.get("kind", "")) == "spell"
	if cn == "" and not spell:
		return ""
	var beam_left: bool = cn != "" and int(tu.get("cantrip_rolls", 0)) < int(tu.get("cantrip_n", 1))
	var surge: bool = tu.get("surge", false)
	var acts := attack_acts(tu)  # one, two with Action Surge, less those another action took
	var k := per_action()
	var main := main_swings(tu)  # not Haste's one weapon attack: its own action
	var swap: bool = load("res://core/play.gd").cantrip_swings(ch)
	if spell:
		if beam_left and cn == str(a.get("name", "")):
			return "ok"  # its next beam
		if acts == 0:
			return "Your actions are used." if surge else "Your action is used."
		if swap:
			if int(tu.get("cantrip_casts", 0)) >= acts:
				return "One cantrip in place of an attack, each Attack action: %s was it." % cn
			return "ok" if main < k * acts else ("Your attacks are used." if surge else "Your action is used.")
		if _magic_twice(tu):
			return SURGE_MAGIC
		if ceili(float(main) / k) * k + k <= k * acts:
			return "ok"
		if surge:
			return "Your actions are used."
		return CANTRIP_WHOLE if cn == "" else "Your action is used: %s took it." % cn
	# A weapon swing, or "an attack at all" (the turn strip).
	if a.is_empty() and beam_left:
		return "ok"
	if not swap and used >= k * acts + more:
		return "Your actions are used." if surge else "Your action is used: %s took it." % cn
	return ""

# The turn's swings that belong to its actions: Haste's one weapon attack (ui/turn_ui.gd _haste_list)
# is an action of its own, not one of the Attack action's (Antigravity's review, 2026-12-16: taken
# first, it kept a cantrip out).
# Flurry of Blows' strikes are the bonus action's, not the Attack action's either (Codex's review,
# 2026-12-17: after Flurry, Action Surge's action counted as used): the ones made since it (flurry_at).
static func main_swings(tu: Dictionary) -> int:
	var used := int(tu.get("attacks", 0))
	var fl := mini(int(tu.get("flurry", 0)), maxi(0, used - int(tu.get("flurry_at", 0))))
	return maxi(0, used - (1 if haste_made(tu) else 0) - fl)

# Haste's one attack picked and made. It's a weapon's (ui/turn_ui.gd HASTE_WEAPON), so a cantrip's
# roll isn't it: Fire Bolt, then Haste's attack picked, counted Fire Bolt's as Haste's and said
# "Your action is the Attack action: 1 attack left." (the user's report on these words, 2026-12-20).
# Nor is a swing from before it was picked (haste_at, ui/turn_ui.gd _haste_list, as flurry_at): a
# swing, then Haste's attack picked, counted that swing as Haste's, and a spell was let through
# with the Attack action begun.
static func haste_made(tu: Dictionary) -> bool:
	return tu.get("hasteAtk", false) == true and weapon_swings(tu) - int(tu.get("haste_at", 0)) > 0

# The turn's rolls that weren't a cantrip's: weapon attacks (and unarmed strikes).
static func weapon_swings(tu: Dictionary) -> int:
	return int(tu.get("attacks", 0)) - int(tu.get("cantrip_took", 0))

# Actions this turn taken by something other than attacking or a cantrip (Dash, Help, a spell).
static func other_acts(tu: Dictionary) -> int:
	return int(tu.get("acts", 1 if tu.get("action", false) else 0))

# Whole actions this turn left for the Attack action and cantrips: one (two with Action Surge),
# less those another action took (the review: Surge, Fireball, then two Fire Bolts made three).
static func attack_acts(tu: Dictionary) -> int:
	return maxi(0, (2 if tu.get("surge", false) else 1) - other_acts(tu))

# Attacks one Attack action has: Extra Attack's, at least 1.
func per_action() -> int:
	attacks_allowed()  # fills the kit
	return maxi(1, int(_act_kit.attacks))

# A cantrip with an attack roll, rolled as the action (ui/sheet.gd _turn_used): its first roll takes
# a whole action's attacks, and the rest of the Attack action under way (one attack with a feature
# that lets it replace one); Eldritch Blast's other beams take none (_cantrip_block).
func cantrip_used(a: Dictionary, beams: int) -> void:
	var tu := my_turn()
	if tu.is_empty():
		return
	var nm := str(a.get("name", ""))
	if str(tu.get("cantrip", "")) == nm and int(tu.get("cantrip_rolls", 0)) < int(tu.get("cantrip_n", 1)):
		tu.cantrip_rolls = int(tu.cantrip_rolls) + 1  # its next beam
		turn_changed.emit()
		return
	var used := int(tu.get("attacks", 0))
	var k := per_action()
	var main := main_swings(tu)  # Haste's one weapon attack isn't the Attack action's
	var take := 1 if load("res://core/play.gd").cantrip_swings(ch) else ceili(float(main) / k) * k + k - main
	tu.cantrip = nm
	tu.cantrip_n = maxi(1, beams)
	tu.cantrip_rolls = 1
	tu.cantrip_casts = int(tu.get("cantrip_casts", 0)) + 1
	tu.cantrip_took = int(tu.get("cantrip_took", 0)) + take
	tu.attacks = used + take
	turn_changed.emit()

# Attacks this turn: Extra Attack's, doubled by Action Surge, plus the DM's.
func attacks_allowed() -> int:
	return int(_kit().attacks) * attack_acts(turn) + more_attacks() + own_more() + (1 if turn.get("hasteAtk", false) else 0) + int(turn.get("flurry", 0))

# Slowed (core/lasting.gd), 2014: "it can't make more than one melee or ranged attack during its turn", whatever would
# give another. 2024's is one attack in the Attack action (core/fight.gd turn_kit).
func one_attack() -> bool:
	return ch is Dictionary and not ch.is_empty() and not Edition.is_2024(ch) and Lasting.one_attack(load("res://core/play.gd").conditions(ch), false)

# The sheet's turn kit (core/fight.gd turn_kit), kept for the character as it is: a level up (Extra
# Attack at 5), a feature added or a beast's shape (its Multiattack) makes it anew.
func _kit() -> Dictionary:
	var id := Fight.kit_key(ch if ch is Dictionary else {})
	if _act_kit.is_empty() or _act_kit_for != id:
		_act_kit = Fight.turn_kit(ch, load("res://core/engine.gd").compute(ch)) if ch is Dictionary and not ch.is_empty() else Fight.turn_kit({}, {})
		_act_kit_for = id
	return _act_kit

# One more weapon attack a turn from the sheet: the Hunter's Horde Breaker (at another creature
# within 5 ft of the first: the player's call). Duet's SRD gaps, 2026-12-20, #3b. It comes with an
# attack with a weapon (SRD 5.1 and 5.2: "Once on each of your turns when you make an attack with a
# weapon, you can make another attack"), so not before one, nor after only a cantrip: after Dash
# alone it was let through. 2024's "that you haven't attacked this turn" is the player's call: the
# turn doesn't keep who was attacked.
func own_more() -> int:
	return 1 if _kit().get("horde", false) and weapon_swings(turn) > 0 else 0

# The DM's +1 attacks for this player's turn now.
func more_attacks() -> int:
	var mo = my_entry().get("more", {})
	return int(mo.get("n", 0)) if mo is Dictionary and str(mo.get("key", "")) == _turn_key() and _turn_key() != "" else 0

# The attacks this turn still has past the Attack action's own, said after the turn lock's words for
# a spell or another action (the user's report, 2026-12-20: "1 attack left" left out the DM's +1,
# Haste's attack and Horde Breaker's): " The DM's extra attack is still yours.", or "". Counted as
# act_block counts them. The swings past the Attack actions' own are the DM's and Horde Breaker's
# (with both, which one was made the app can't tell: then only how many are left); Haste's attack and
# a bonus action's strikes are main_swings' own.
# - Haste (SRD 5.1: "the Attack (one weapon attack only)"; SRD 5.2: "the Attack (one attack only)"):
#   its action not taken yet, or its attack picked and not made.
# - Horde Breaker (SRD 5.1 and 5.2: "Once on each of your turns when you make an attack with a
#   weapon, you can make another attack with the same weapon against a different creature"): only
#   after an attack that wasn't a cantrip's (own_more).
# - Flurry of Blows' strikes, Martial Arts' strike, 2014 Frenzy's attack (ui/turn_ui.gd _bonus_mark).
func _still_yours(tu: Dictionary) -> String:
	var used := int(tu.get("attacks", 0))
	var over := maxi(0, main_swings(tu) - per_action() * attack_acts(tu))
	var dm := more_attacks()
	var hb := own_more()
	var said := []
	var many := false  # one of them is more than one: "are"
	if over > 0 and dm > 0 and hb > 0:
		var n := dm + hb - over
		if n > 0:
			said.append("%d more attack%s" % [n, "" if n == 1 else "s"])
			many = n > 1
	else:
		if hb - over > 0:
			said.append("Horde Breaker's attack")
		var dl := dm - over
		if dl > 0:
			said.append("the DM's extra attack" if dl == 1 else "the DM's %d extra attacks" % dl)
			many = dl > 1
	var c: Dictionary = ch if ch is Dictionary else {}
	if (tu.get("hasteAtk", false) == true and not haste_made(tu)) or (not tu.get("haste", false) and not c.is_empty() and load("res://core/item_play.gd").haste(c) != ""):
		said.append("Haste's one attack" if Edition.of(c) == "2024" else "Haste's one weapon attack")
	var fl := int(tu.get("flurry", 0))
	var fl_left := fl - mini(fl, maxi(0, used - int(tu.get("flurry_at", 0))))
	if fl_left > 0:
		var by := str(tu.get("bonus_by", ""))
		var src := "your bonus action's"
		for nm in ["Flurry of Blows", "Martial Arts", "Frenzy"]:
			if by.begins_with(nm):
				src = nm + ("'" if nm.ends_with("s") else "'s")
		var what := "attack" if by.begins_with("Frenzy") else "strike"
		said.append("%s %s" % [src, ("%d %ss" % [fl_left, what]) if fl_left > 1 else (("last " if fl > 1 else "") + what)])
		many = many or fl_left > 1
	if said.is_empty():
		return ""
	var s: String = said[0] if said.size() == 1 else ", ".join(said.slice(0, -1)) + " and " + said[-1]
	return " %s%s %s still yours." % [s.left(1).to_upper(), s.substr(1), "are" if many or said.size() > 1 else "is"]

# Whose turn it is, by name.
func cur_name() -> String:
	for e in fight.get("list", []):
		if str(e.get("id", "")) == str(fight.get("cur", "")):
			return turn_name(e)
	return "someone else"

# A creature in the fight as every player may read it: one the DM hides by hand (ui/map_eye.gd) isn't named.
# start: at the start of a sentence.
func turn_name(e: Dictionary, start := false, none := "?") -> String:
	var id := str(e.get("id", ""))
	if id != "" and table_tokens().any(func(tk): return tk is Dictionary and tk.get("hide", false) == true and str(tk.get("id", "")) == id):
		return "A hidden creature" if start else "a hidden creature"
	return str(e.get("name", none))

# …and in a History line: one for the DM alone (sec) has its name.
func line_name(e: Dictionary, sec: bool) -> String:
	return str(e.get("name", "?")) if sec else turn_name(e, true)

# The DM pauses every player (on) or lets them go on.
func set_frozen(on: bool) -> void:
	if not is_dm():
		return
	if role == "guest":
		_queue(_out, {"t": "freeze", "on": on})
		frozen = on  # the DM's own button shows it at once; the host's list confirms
		frozen_changed.emit()
	elif role == "host":
		_set_frozen(on)

# ---------- who still has an old app (the user, 2027-01-01: two of five came with one and couldn't see the map) ----------
# Everyone at the table whose app is older than the newest release this device knows of (latest: its 12 digits), not
# this device: [{id, name, tell}]. tell: false for an app that says no build, older than these words, so it can't be
# reminded from here. A newer one than the release (a build being tried) is fine. Someone away whose build nobody here
# knows (a saved fight keeps their spot) isn't called old: they haven't been here yet.
func old_apps(latest: String) -> Array:
	var out := []
	if role == "" or latest.length() != 12:
		return out
	for p in players():
		if not (p is Dictionary) or str(p.get("id", "")) in ["", my_id()] or is_tester(str(p.get("id", ""))):
			continue
		var b := str(p.get("b", ""))
		if b == "" and p.get("away", false):
			continue
		if b.length() != 12 or b < latest:
			out.append({"id": str(p.id), "name": str(p.get("name", "A player")), "tell": b.length() == 12})
	return out

# An app too old for this table (VERSION): what its own screen says. It's written for the apps already out, whose
# update is on the character list, behind the gear.
const OLD_APP := "Your app is an old version. Update it first: on your character list tap the gear, then Check now under Updates. Then join again."
var _turned := {}  # device → when the host was told (ticks ms): an old app may knock again and again

# The host hears who was turned away, or it looks as if nobody knocked. Not over a question that waits for an answer.
func _turned_away(dev: String, who: String) -> void:
	var now := Time.get_ticks_msec()
	if _turned.has(dev) and now - int(_turned[dev]) < 120000:
		return
	if not alert.is_empty() and int(alert.get("until", 0)) == 0:
		return
	_turned[dev] = now
	say("left", "%s can't join yet: their app is an old version. They need to update it first." % who, 12)

# The DM's Remind them: the card comes up on their devices (ui/update_bar.gd; in a fight, once it's over).
var update_asked := 0  # how often the DM has asked this device

func remind_update(ids: Array) -> void:
	if role == "guest":
		_queue(_out, {"t": "update_ask", "ids": ids.slice(0, 20)})
	elif role == "host":
		_update_ask(ids)

# A phone asleep gets it when it's back: the DM has been told "Reminded", and isn't asked about them again.
func _update_ask(ids: Array) -> void:
	for d in ids:
		if str(d) == my_id():
			update_asked += 1
		elif players().any(func(p): return str(p.id) == str(d)):
			_send_or_wait(str(d), {"t": "update_ask"})

func _set_frozen(on: bool) -> void:
	if frozen == on:
		return
	frozen = on
	_send_players()
	_frozen_here()

# The host: whether this device's player may move their token now (the turn lock, the Freeze).
# A teleport off its turn, in the fight on now.
func _may_jump(dev: String) -> bool:
	return not frozen and in_fight() and int(fight.get("round", 0)) > 0 and _dev_in(fight, dev)

func _may_walk(dev: String) -> bool:
	if dev == dm_device():
		return true
	if frozen:
		return false
	for e in fight.get("list", []) if in_fight() else []:
		if str(e.get("dev", "")) == dev:
			return int(fight.get("round", 0)) > 0 and str(fight.get("cur", "")) == str(e.id)
	if in_fight() and held.any(func(h): return _dev_in(h, dev)):
		return false  # their fight waits while the DM is with another
	if pace_on() and not walk_on() and dev in (pace.get("done", []) as Array):
		return false  # Speed: they tapped Done, so they wait for the others
	return not walk_on() or walk_mover() == dev  # outside the fight: the DM's Turns

# ---------- Turns outside a fight (the user as a DM, 2026-12-13: "players can always only move on
# their turn, even in free play"; their pick, mockups/shots/app/move-turns-options.jpg: "a combo of A
# and C. the players take turns, and the dm is allowed to move without needing to take their speed or
# movement in to account") ----------
# With the DM's Turns on, the players at the table move one at a time, in the players' order: Done
# passes it on, and the DM can give anyone the move. Only moves wait (sheets, rolls, spells don't);
# a player in a fight goes by the fight's turns instead. The DM moves any token, never counted.
# The host keeps it; guests hear it with the players list. walk: {on, cur: a device}.
signal walk_changed
var walk := {}

func walk_on() -> bool:
	return walk.get("on", false) == true

# The players taking turns: at the table, not the DM, not in the fight; in the party's order. Someone away
# (their phone asleep, another app) keeps their place and their move: the table waits, or the DM's Next
# passes it on (game night, 2027-01-01: looking at another app lost them their turn). Each device works it
# out the same from the list and the fight.
# with_away false: those who can move now (Speed without Turns waits for nobody who's away).
func walk_order(with_away := true) -> Array:
	return party_list(with_away).filter(func(d): return not (in_fight() and ([fight] + held).any(func(f): return _dev_in(f, d))))

# ---------- The party's order (the user, 2026-12-21: "we can give the DM a small modal with the player
# tokens, and a number per player, sequential, the DM can click to assign the order (the players can
# either roll at the table, use the built in dice, or the dm just has a preferred order)"; their pick
# B of mockups/shots/app/party-order-options.jpg, ui/party_order.gd) ----------
# The players at the table in the DM's order: Turns go by it, and with the house rule init "order"
# the fight's turns too. Those not placed yet (joined since) come after, in the players' order. The
# host keeps it (saved, so the next game has it) and sends it with the players list.
var porder: Array = []
var _porder_read := false

func party_order() -> Array:
	if role != "guest" and not _porder_read:
		_porder_read = true
		var cf := ConfigFile.new()
		cf.load(_cfg())
		var v = cf.get_value("table", "porder", [])
		porder = (v as Array).map(func(x): return str(x).left(40)) if v is Array else []
	return porder

# The players (not the DM; away ones only with_away), in the party's order.
func party_list(with_away := false) -> Array:
	var out := []
	var dmd := dm_device()
	for pl in players():
		var d := str(pl.get("id", ""))
		if d == "" or d == dmd or pl.get("dm", false) or (pl.get("away", false) and not with_away) or d in out:
			continue
		out.append(d)
	var po := party_order()
	var keyed := []
	for i in out.size():
		var k := po.find(out[i])
		keyed.append([k if k >= 0 else 1000 + i, out[i]])
	keyed.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	return keyed.map(func(x): return x[1])

# The DM sets it (ui/party_order.gd Done): devices, first to last.
func set_party_order(list: Array) -> void:
	if not is_dm():
		return
	var clean: Array = list.slice(0, 30).map(func(x): return str(x).left(40))
	if role == "guest":
		_queue(_out, {"t": "porder", "list": clean})
	else:
		_porder_set(clean)

func _porder_set(clean: Array) -> void:
	party_order()
	porder = clean
	var cf := ConfigFile.new()
	cf.load(_cfg())
	cf.set_value("table", "porder", porder)
	cf.save(_cfg())
	if walk_on() and not walk_by_rounds():
		walk["seen"] = walk_order()
	_send_players()
	_walk_here()
	changed.emit()

# A player's last d20 roll from their sheet at the table in the last 5 minutes (History's check lines:
# a Dexterity check, initiative), for the order's box: {total, what}, or {}.
func last_roll(dev: String, secs := 300) -> Dictionary:
	var now := Time.get_unix_time_from_system()
	for i in range(combat_log.size() - 1, -1, -1):
		var e = combat_log[i]
		if not (e is Dictionary) or str(e.get("dev", "")) != dev or str(e.get("k", "")) != "check" or not e.has("total") or e.get("undone", false) == true:
			continue
		var at := float(_came.get(str(e.get("id", "")), e.get("at", 0)))
		if now - at > secs:
			return {}
		return {"total": int(e.total), "what": str(e.get("what", ""))}
	return {}

# Whose move it is: the one the DM or Done gave it to; gone from the order (left, or in the fight
# now), the next one after them.
func walk_mover() -> String:
	if not walk_on():
		return ""
	var order := walk_order()
	if order.is_empty():
		return ""
	if walk_by_rounds():
		# A fight has begun: their moves come between its rounds, once the DM has said so.
		var left := between_left()
		if left.is_empty() or walk.btw.get("ask", false) == true:
			return ""
		var c := str(walk.get("cur", ""))
		return c if c in left else str(left[0])
	var cur := str(walk.get("cur", ""))
	if cur in order:
		return cur
	# Who was taking turns when it became theirs (they may have left the table since).
	var all: Array = party_list(true)
	if not (cur in all) and walk.get("seen") is Array:
		all = walk.seen
	var at := all.find(cur)
	if at >= 0:
		for k in range(1, all.size() + 1):
			var d := str(all[(at + k) % all.size()])
			if d in order:
				return d
	return order[0]

# ---------- The moves outside a fight, between its rounds (the user, 2026-12-21, after Boston's phone
# said "Your move" while the DM's screen showed Bee's fight: "the fight should happen for a round,
# then go to the non combatants, letting them walk ... then eventually back to the fight in
# progress, however, the DM should have a, agreed upon by the players, all of them, way to skip all
# non combat and stay with combat"; their pick B of mockups/shots/app/walk-in-fight-options.jpg) ----------
# With Turns on and a fight begun, the players outside it wait while its round runs. When the round
# is over they move one at a time in the order (Done passes it on, the DM's Next skips one), and the
# last one's Done begins the fight's next round. The first time, the DM is asked (Their moves / Stay
# with the fight); Stay skips them until the DM's Let them move or the fights' end. The party split:
# once every fight has had its round (or one has had two). The host keeps it in walk:
# btw {f: the fight, cur: whose turn begins its next round, r: that round, ask: the DM's question
# open, left: [devices still to move]}; stay; asked; rd: the fights whose round ended since.
func walk_by_rounds() -> bool:
	return walk_on() and in_fight() and ([fight] + held).any(func(f): return int(f.get("round", 0)) >= 1)

func between_on() -> bool:
	return walk_on() and walk.get("btw") is Dictionary and not (walk.btw as Dictionary).is_empty()

func walk_stay() -> bool:
	return walk_on() and walk.get("stay", false) == true

# Who is still to move between the rounds, in the order (one who left or joined the fight drops out).
func between_left() -> Array:
	if not between_on():
		return []
	var order := walk_order()
	return (walk.btw.get("left", []) as Array).filter(func(d): return d in order)

# The host, after a Next that began a new round: the moves outside, if theirs now. True when they
# began (the fight's turn waits: cur "").
func _between_start() -> bool:
	if not walk_on() or walk_stay() or int(fight.get("round", 0)) < 2:
		return false
	var order := walk_order()
	if order.is_empty():
		return false
	var fid := str(fight.get("id", ""))
	var rd: Array = (walk.get("rd", []) as Array).duplicate() if walk.get("rd") is Array else []
	var again := fid in rd  # this fight's second round since their last moves: theirs anyway
	if not again:
		rd.append(fid)
	walk["rd"] = rd
	if not again and ([fight] + held).any(func(f): return int(f.get("round", 0)) >= 1 and not (str(f.get("id", "")) in rd)):
		return false  # the party split: another fight hasn't had its round yet
	walk["rd"] = []
	walk["btw"] = {"f": fid, "cur": str(fight.get("cur", "")), "r": int(fight.round), "ask": walk.get("asked", false) != true, "left": order}
	walk["cur"] = order[0]
	walk["n"] = int(walk.get("n", 0)) + 1  # a new move: their whole speed
	walk["seen"] = order
	fight.cur = ""
	_fight_log("Round %d is over. The moves outside the fight: %s." % [int(fight.round) - 1, ", ".join(order.map(func(d): return walk_name(d)))])
	_send_players()
	_walk_here()
	return true

# The host: the moves outside are over (the last one's Done, the DM's Next or Stay): the fight's
# next round begins, with the one whose turn it was to be.
func _between_end() -> void:
	var b: Dictionary = walk.get("btw", {}) if walk.get("btw") is Dictionary else {}
	walk.erase("btw")
	if b.is_empty():
		return
	if in_fight() and str(fight.get("id", "")) == str(b.get("f", "")) and str(fight.get("cur", "")) == "":
		var e := Fight.entry(fight, str(b.get("cur", "")))
		if e.is_empty() or e.get("init") == null or str(e.id) in _down_ids():
			Fight.next(fight, _down_ids())  # gone since: the first one now
		else:
			fight.cur = str(e.id)
			Fight._begins(fight, str(e.id))
		var cur := Fight.entry(fight, str(fight.get("cur", "")))
		if not cur.is_empty():
			cur.erase("reacted")
			_fight_log("Round %d. %s's turn." % [int(fight.round), turn_name(cur, true)])
			_turn_start(cur)
		_fight_send()
	_send_players()
	_walk_here()

# Why a player outside the fight waits (their move lock, the bar's line): "" when it's their move.
func outside_wait_line() -> String:
	if not walk_by_rounds():
		return ""
	if walk_stay():
		return "The table is staying with the fight: you move when it's over, or when the DM adds you."
	if between_on():
		if walk.btw.get("ask", false) == true:
			return "Round %d is over: the DM is asking the table about your moves." % (int(walk.btw.get("r", 1)) - 1)
		var now := walk_mover()
		return "" if now == my_id() or now == "" else "Not your move: %s is up." % walk_name(now)
	var cur := turn_name(Fight.entry(fight, str(fight.get("cur", ""))), false, "")
	return "Waiting: round %d of %s%s. Your move comes after the round." % [maxi(1, int(fight.get("round", 1))), Fight.label(fight), (" (%s's turn)" % cur) if cur != "" else ""]

# The step left behind without its round (the DM's Undo, Make it their turn, a swap, the fight's end):
# gone, the fight as it is.
func _between_drop() -> void:
	if walk.has("btw"):
		walk.erase("btw")
		_send_players()
		_walk_here()

# Whether they're away now (the bar's "z"): their move waits for them.
func walk_away(dev: String) -> bool:
	return players().any(func(pl): return str(pl.get("id", "")) == dev and pl.get("away", false) == true)

func walk_name(dev := "") -> String:
	var d := dev if dev != "" else walk_mover()
	for pl in players():
		if str(pl.get("id", "")) == d:
			return str(pl.get("name", "?"))
	return "someone else"

# op: "on", "off" (the DM), "done" (the one whose move it is, or the DM: the next one's move),
# "give" with dev (the DM: theirs now).
func walk_op(op: String, dev := "") -> void:
	if is_dm() and SWITCH_OPS.has(op):
		_switch_keep(SWITCH_OPS[op][0], SWITCH_OPS[op][1])
	if role == "guest":
		_queue(_out, {"t": "walk", "op": op, "dev": dev})
	elif role == "host":
		_walk_apply(my_id(), op, dev)

func _walk_apply(from: String, op: String, dev: String) -> void:
	var dm_ok := from == dm_device()
	var was := JSON.stringify(walk)
	var was_pace := JSON.stringify(pace)
	match op:
		"on":
			if dm_ok and not walk_on():
				var order := walk_order()
				walk = {"on": true, "cur": order[0] if order.size() else "", "n": _fresh_n()}
		"off":
			if dm_ok:
				if between_on():
					_between_end()  # their moves cut short: the fight's round begins
				walk = {}
				if pace_on():
					pace["n"] = _fresh_n()  # Speed without Turns: everyone's speed again
					pace["done"] = []
		"done":
			var now := walk_mover()
			if walk_on() and now != "" and (dm_ok or (from == now and not frozen)):
				if walk_by_rounds():
					# Between the fight's rounds: the next one still to move, or the round begins.
					var left := between_left().filter(func(d): return d != now)
					walk.btw["left"] = left
					if left.is_empty():
						_between_end()
					else:
						walk.cur = left[0]
						walk.n = int(walk.get("n", 0)) + 1
				else:
					var order := walk_order()
					walk.cur = order[(order.find(now) + 1) % order.size()]
					walk.n = int(walk.get("n", 0)) + 1  # a new move: the next one's whole speed
		"give":
			if dm_ok and walk_on() and dev in walk_order() and (not walk_by_rounds() or (dev in between_left() and walk.btw.get("ask", false) != true)):
				walk.cur = dev
				walk.n = int(walk.get("n", 0)) + 1
		"out_go":  # the DM, the first time: their moves now
			if dm_ok and between_on() and walk.btw.get("ask", false) == true:
				walk.btw["ask"] = false
				walk["asked"] = true
				var left := between_left()
				if left.is_empty():
					_between_end()
				else:
					walk.cur = left[0]
					walk.n = int(walk.get("n", 0)) + 1
		"out_stay":  # the DM, with the table: Stay with the fight, no moves outside it
			if dm_ok and walk_on():
				walk["stay"] = true
				walk["asked"] = true
				if between_on():
					_between_end()
		"out_let":  # the DM: Let them move, after the round
			if dm_ok and walk_on():
				walk.erase("stay")
		"speed_on":
			if dm_ok and not pace_on():
				pace = {"on": true, "n": _fresh_n(), "done": []}
		"speed_off":
			if dm_ok:
				pace = {}
		"pace_done":  # a player, Speed without Turns: done moving this round
			if pace_on() and not walk_on() and not frozen and from in walk_order() and not (from in pace.done):
				pace.done.append(from)
				if walk_order(false).all(func(d): return d in pace.done):
					_pace_next()
		"pace_next":  # the DM: everyone's speed again
			if dm_ok and pace_on() and not walk_on():
				_pace_next()
	if walk_on():
		walk["seen"] = walk_order()
	if JSON.stringify(walk) != was or JSON.stringify(pace) != was_pace:
		_send_players()
		_walk_here()

# This device's player has the move, with the DM's Turns (outside a fight, or between its rounds).
func my_walk() -> bool:
	return walk_on() and not is_dm() and walk_mover() == my_id()

# Your move: once each time it comes to you, big words across the screen, a soft sound and the buzz (the
# user, 2027-01-01: "we need a big banner when people run the app"; their pick D, 2027-01-02, mockups/shots/app/
# your-turn-options.jpg); then the move bar stays gold (ui/walk_bar.gd). Alone in the order, or with the
# words switched off in Settings: the small line, as before.
var _walk_told := ""

func _walk_call() -> void:
	var key := waits_key()
	if key == _walk_told or key == "":
		return
	_walk_told = key
	_turn_ms = Time.get_ticks_msec()
	_called_ms = _turn_ms
	if not _walk_alone():
		_buzz("turn")
		_sound("move")
		if _on_screen({"name": char_name(ch), "dev": my_id()}, "%s, when you're ready" % char_name(ch), "Your move"):
			if str(alert.get("kind", "")) == "walk":
				dismiss()
			return
	say("walk", "Your move. Tap Done on the map when you're there.", 5.0)

# The move can come without the DM's Turns changing: whoever had it left the table. And it can come back as it was: a
# fight that cut it short is over. So it's looked at here, and one that's gone is forgotten, to be called again (the
# review, 2027-01-02: nobody was called after either). Not while this device is off the table: that isn't a change.
func _walk_watch() -> void:
	_walk_forget()
	if my_walk() and waits_key() != _walk_told:
		_walk_here()

func _walk_forget() -> void:
	if _walk_told != "" and not my_walk() and (role == "host" or (_retry.is_empty() and status.begins_with("At "))):
		_walk_told = ""
		if _reminded.begins_with("walk|"):
			_reminded = ""

# Nobody waits for this move: one player in the order, and no fight's next round after it.
func _walk_alone() -> bool:
	return walk_order().size() < 2 and not walk_by_rounds()

# What the table waits for on this device: its turn in a fight, its move outside one, or "" for neither.
func waits_key() -> String:
	if role == "" or is_dm():
		return ""
	if in_fight() and int(fight.get("round", 0)) > 0 and is_my_turn():
		return _turn_key()
	return "walk|%d" % int(walk.get("n", 0)) if my_walk() else ""

# Turns changed here: the locks and the map's bar redraw; your move: the big words say so.
func _walk_here() -> void:
	var fresh := pace_counts() and str(free_turn.get("key", "")) != pace_key() and not free_turn.is_empty()
	my_free_move()  # a new move: it starts from where the token stands now (Reset's square)
	_walk_forget()
	if my_walk():
		_walk_call()
	elif fresh and not walk_on():
		say("pace", "Everyone's moved: your whole speed again.", 4.0)
	elif str(alert.get("kind", "")) == "walk":
		dismiss()
	walk_changed.emit()
	map_changed.emit()

# ---------- Speed outside a fight (the user as a DM, 2026-12-13: "a simple slide toggle, free / speed,
# and it works on either move even if turns is or is not enforced. the DM would set it, like turns,
# and the players would have to use it") ----------
# Speed on: outside a fight a player moves up to their speed, with the blue squares and Reset as on
# a fight turn (ui/map_view.gd _draw_reach and _drop, ui/walk_bar.gd, ui/table_map.gd). With Turns:
# their whole speed each time the move comes to them. Without: everyone at once, up to their speed;
# when they've all tapped Done, or the DM taps Next, everyone has it again. The DM is never counted.
# The host keeps it; guests hear it with the players list. pace: {on, n (a new round), done: [devices]}.
signal pace_changed  # this device's feet outside a fight changed (a move, Reset)
var pace := {}
var free_turn := {}  # this device's move outside a fight: {key, moved (feet), from: [c, r]}

func pace_on() -> bool:
	return pace.get("on", false) == true

static func _fresh_n() -> int:
	return int(Time.get_unix_time_from_system()) % 1000000 * 10  # never an old move's again

# Whether this device's moves are counted: Speed on, a player at the table, not in a fight.
func pace_counts() -> bool:
	if not pace_on() or role == "" or is_dm():
		return false
	var me := my_id()
	return not (in_fight() and ([fight] + held).any(func(f): return _dev_in(f, me)))

# Which move it is: with Turns, each time the move comes round; without, the round.
func pace_key() -> String:
	return ("w%d" % int(walk.get("n", 0))) if walk_on() else ("p%d" % int(pace.get("n", 0)))

func pace_done_here() -> bool:
	return pace_counts() and not walk_on() and my_id() in (pace.get("done", []) as Array)

func my_free_move() -> Dictionary:
	if not pace_counts():
		return {}
	var key := pace_key()
	if str(free_turn.get("key", "")) != key:
		var sq := _my_square()
		free_turn = {"key": key, "moved": 0, "from": sq, "at": sq}
	elif (free_turn.get("from", []) as Array).is_empty() and int(free_turn.get("moved", 0)) == 0:
		free_turn["from"] = _my_square()  # no token on the map when the move began: from where it is now
		free_turn["at"] = free_turn.from
	return free_turn

# Before this device's own move (ui/map_view.gd _drop, ui/table_map.gd _move_to, Reset): the move
# begun from where the token stands, and when someone else moved it since this device's last step
# (the DM's drag), Reset's square is where they put it; the feet spent so far stay spent.
func free_start() -> Dictionary:
	var fm := my_free_move()
	if fm.is_empty():
		return fm
	var sq := _my_square()
	var at = fm.get("at", [])
	if sq.size() == 2 and at is Array and at.size() == 2 and (int(at[0]) != int(sq[0]) or int(at[1]) != int(sq[1])):
		fm["from"] = sq
		fm["at"] = sq
	return fm

# In a fight now: Speed's move outside it starts fresh after (no feet from before the fight, and
# Reset never takes them back to where they stood before it).
func _free_fight_check() -> void:
	var me := my_id()
	if not free_turn.is_empty() and in_fight() and ([fight] + held).any(func(f): return _dev_in(f, me)):
		free_turn = {}

# Feet left outside a fight (kit: core/fight.gd turn_kit's speeds), or -1 when they aren't counted.
func free_left(kit: Dictionary) -> int:
	var fm := my_free_move()
	if fm.is_empty():
		return -1
	if pace_done_here():
		return 0
	return maxi(0, free_speed(kit) - int(fm.moved))

# The faster of walking and flying (the downside of 2026-12-13: a character who flies got only
# their walking speed outside a fight; in a fight they pick Walk or Fly on their turn).
static func free_speed(kit: Dictionary) -> int:
	var best := maxi(int(kit.get("walk", 30)), int(kit.get("fly", 0)))
	return best if best > 0 else 30

# rough: how many of the squares are rough ground.
func free_moved(squares: int, feet: int, rough := 0) -> void:
	var fm := my_free_move()
	if fm.is_empty():
		return
	fm.moved = int(fm.moved) + (squares + rough) * feet
	fm["at"] = _my_square()  # where this device's own move left it
	pace_changed.emit()

# Reset: the square this move started on (the caller puts the token there), the feet back.
func free_reset() -> Array:
	var fm := free_start()
	if fm.is_empty() or frozen or pace_done_here() or (fm.get("from", []) as Array).size() != 2:
		return []  # the Freeze: no moves, Reset's neither (the review, 2026-12-14)
	fm.moved = 0
	fm["at"] = (fm.from as Array).duplicate()  # the caller puts the token there
	pace_changed.emit()
	return fm.get("from", []) if fm.get("from") is Array else []

func _pace_next() -> void:
	pace.n = int(pace.get("n", 0)) + 1
	pace.done = []

# The host, Speed without Turns: Done only counts those still moving here (one who left, went away
# or joined a fight drops out of it), and when all who are left are done, everyone moves again
# (the review, 2026-12-14: one leaving stalled the others on "Done" until the DM's Next). True when
# it changed.
func _pace_check() -> bool:
	if role != "host" or not pace_on() or walk_on():
		return false
	var order := walk_order(false)
	var was := JSON.stringify(pace)
	pace.done = (pace.get("done", []) as Array).filter(func(d): return d in order)
	if order.size() and order.all(func(d): return d in pace.done):
		_pace_next()
	return JSON.stringify(pace) != was

# The Freeze changed here: the locks redraw; a player sees the strip (it lets touches through).
func _frozen_here() -> void:
	if frozen and not is_dm():
		say("frozen", "Paused by the DM. Your sheet still works; no moves or rolls.")
	elif not frozen and str(alert.get("kind", "")) == "frozen":
		dismiss()
	frozen_changed.emit()
	turn_changed.emit()
	map_changed.emit()

# Ask for a change to the fight. op: {op: start|end|next|init|cond|order|remove|sheet_conds, ...}.
# tokens: off a table, the map's tokens (for start).
# The fight's turn changes, for the DM's ‹ Back; gone when the fight ends.
var _fight_undo: Array = []  # [{f: the fight before it, g: just after it, x: what wore off with it}]
const BACK_KEPT := 80

# Keep the fight as it is: a turn change comes (_kept_after when it's made).
func _keep_undo() -> void:
	var was: Dictionary = fight.duplicate(true)
	was.erase("undo_n")
	_fight_undo.append({"f": was, "x": []})
	while _fight_undo.size() > BACK_KEPT:
		_fight_undo.pop_front()

func _kept_after() -> void:
	if not _fight_undo.is_empty():
		_fight_undo[-1]["g"] = fight.duplicate(true)
	fight["undo_n"] = _fight_undo.size()

# One turn back (Fight.unstep, or plainly with nothing kept), past the turns of those who have left the
# fight since (a goblin killed and cleared off the map). False when there's nothing before.
func _turn_back() -> bool:
	var rd := int(fight.get("round", 0))
	if _fight_undo.is_empty():
		var went: bool = Fight.back(fight, _down_ids())
		_clock_unround((rd - int(fight.get("round", 0))) * Fight.ROUND_SECS)
		return went
	var step := {}
	while not _fight_undo.is_empty():
		step = _fight_undo.pop_back()
		if _comes_back(step.f):
			Fight.again(fight, str(step.f.get("cur", "")))  # out of its room as that turn ended: in it again
		if step.get("g") is Dictionary:
			Fight.unstep(fight, step.f, step.g)
		if str(step.get("fell", "")) != "":
			_fight_apply_one(dm_device(), {"op": "cond", "id": str(step.fell), "n": "Prone", "on": false, "undo": true, "secret": TurnDue.unseen(self, str(step.fell))})
		_clock_unround(int(step.get("sec", 0)))
		for x in step.get("x", []):
			if str(x.get("dev", "")) != "":
				_route(str(x.dev), {"t": "fight_cond", "n": str(x.n), "on": true})
		if Fight.lands(fight):
			break
	fight["undo_n"] = _fight_undo.size()
	if not Fight.lands(fight):
		rd = int(fight.get("round", 0))
		Fight.land(fight, step.f, _down_ids())
		_clock_unround((rd - int(fight.get("round", 0))) * Fight.ROUND_SECS)
	return true

# Whether the one whose turn it was then is in the fight again when that turn comes back: they walked out as it ended,
# their token is still on the map, and they aren't in another fight now.
func _comes_back(was: Dictionary) -> bool:
	var up := str(was.get("cur", ""))
	return role == "host" and Fight.left_then(fight, was) and _tokens_for_guests(host_rec()).any(func(tk): return str(tk.get("id", "")) == up) \
		and not held.any(func(f): return Fight.ids_in(f).has(up))

# Whether the turn before this one is in the same round (one more step back, for the round's start).
func _back_in_round() -> bool:
	for i in range(_fight_undo.size() - 1, -1, -1):
		var f: Dictionary = _fight_undo[i].f
		if int(f.get("round", 0)) > 0 and Fight.entry(fight, str(f.get("cur", ""))).is_empty() and not _comes_back(f):
			continue  # they've left the fight: Back goes past them
		return int(f.get("round", 0)) == int(fight.get("round", 0)) and int(f.get("round", 0)) > 0
	var i := Fight.index_of(fight, str(fight.get("cur", "")))
	var down := _down_ids()
	return range(i).any(func(k): return fight.list[k].get("init") != null and not (str(fight.list[k].id) in down))

func fight_op(op: Dictionary, tokens: Array = []) -> void:
	if str(op.get("op", "")) == "init" and not op.has("dex"):
		var dex := _init_dex(str(op.get("id", "")))
		if dex > 0:
			op = op.merged({"dex": dex})
	if role == "guest":
		_queue(_out, {"t": "fight_op", "op": op})
	else:
		_fight_apply(my_id(), op, tokens)

# The Dexterity that breaks a tie in initiative (core/fight.gd _insert), a player's: from their own sheet, or
# the DM's copy of it when the DM types the total. 0: a monster (it has its own), or no sheet to ask.
func _init_dex(id: String) -> int:
	var e: Dictionary = load("res://core/fight.gd").entry(my_fight(), id)
	var dev := str(e.get("dev", ""))
	if dev == "":
		return 0
	var sh: Dictionary = ch if dev == my_id() and not is_dm_profile(ch) else sheet_for(dev)
	if sh.is_empty():
		return 0
	return int(load("res://core/engine.gd").compute(sh).abilities.dex.score)

# A player's roll, their sheet's conditions, a condition, a spell ending, the DM's Out of the fight:
# to a waiting fight when it has them (it's swapped in while the op runs, quietly).
const HELD_OPS := ["init", "init_swap", "sheet_conds", "cond", "harm", "slain", "conc", "remove", "spell_end", "spell_again", "mastery", "mastery_used"]
const SPELL_OPS := ["spell_end", "spell_again"]  # every fight's
var _held_quiet := false
var _spell_off := {}  # what a player's spell held when it ended, for "spell_again": "device|spell|fight" → [{id, n, left, wake, by}]

func _fight_apply(from: String, op: Dictionary, tokens: Array = []) -> void:
	var o := str(op.get("op", ""))
	if o in HELD_OPS and not held.is_empty() and in_fight():
		var ks: Array = range(held.size()) if o in SPELL_OPS else [_held_index(op, from)]
		if o in SPELL_OPS:
			_held_quiet = true
			_fight_apply_one(from, op, tokens)  # the running fight's too
			_held_quiet = false
		var was_held := JSON.stringify(held)
		for k in ks:
			if k < 0:
				continue
			var run := fight
			fight = held[k]
			_held_quiet = true
			_fight_apply_one(from, op, tokens)
			_held_quiet = false
			held[k] = fight
			fight = run
		if ks != [-1]:
			# A waiting fight the DM took its last player out of: over (as when they walk out).
			var hf: Dictionary = held[ks[0]] if o == "remove" and ks.size() == 1 and int(ks[0]) >= 0 else {}
			if not hf.is_empty() and not Fight.has_players(hf):
				held.erase(hf)
				_close_fight(hf, "Nobody's left in %s: it's over." % Fight.label(hf))
			if JSON.stringify(held) != was_held or o in SPELL_OPS:
				_fight_send()
			return
	_fight_apply_one(from, op, tokens)
	# A player out of the fight's room when their turn ended: out of the fight now (Fight.follow_tokens, on_turn).
	if in_fight() and fight.get("list", []).any(func(x): return x is Dictionary and x.has("over")):
		_fight_follow()

# The waiting fight an op is for: the entry it names, else the player's own; -1: the running one's.
func _held_index(op: Dictionary, from: String) -> int:
	var id := str(op.get("id", ""))
	if id != "":
		if not Fight.entry(fight, id).is_empty():
			return -1
		for k in held.size():
			if not Fight.entry(held[k], id).is_empty():
				return k
		return -1
	if _dev_in(fight, from):
		return -1
	for k in held.size():
		if _dev_in(held[k], from):
			return k
	return -1

# What a turn's change ended (core/fight.gd next's expired): said, and off a player's own sheet.
func _wore_off(list: Array, f := fight) -> void:
	for x in list:
		var ex: Dictionary = Fight.entry(f, str(x.id))
		_fight_log("%s: %s wore off." % [line_name(ex, x.get("sec", false) == true), str(x.n)], x.get("sec", false) == true)
		if str(x.get("dev", "")) != "":
			_route(str(x.dev), {"t": "fight_cond", "n": str(x.n), "on": false})

static func _dev_in(f: Dictionary, dev: String) -> bool:
	return dev != "" and f.get("list", []).any(func(x): return x is Dictionary and str(x.get("dev", "")) == dev)

# Every token id in a fight, running or waiting.
func _busy_ids() -> Dictionary:
	var out := {}
	for f in [fight] + held:
		out.merge(Fight.ids_in(f))
	return out

# The tokens fighting elsewhere: in every fight but the one this token is in (the party split: a
# monster in one room never picks someone fighting in another; the user, 2026-12-13, Ivo's
# "Who is it attacking?" listed Eri from the other fight). None when it isn't in a fight.
func elsewhere_ids(id: String) -> Dictionary:
	var out := {}
	if id == "" or held.is_empty() or not in_fight():
		return out
	var inside := false
	for f in [fight] + held:
		var ids := Fight.ids_in(f)
		if ids.has(id):
			inside = true
		else:
			out.merge(ids)
	return out if inside else {}

# Who is in id's fight, the one running or a waiting one: {} when id is in none (or no fight).
func fight_mates(id: String) -> Dictionary:
	if id == "" or not in_fight():
		return {}
	for f in [fight] + held:
		var ids := Fight.ids_in(f)
		if ids.has(id):
			return ids
	return {}

func _busy_fight_ids() -> Dictionary:
	var out := {}
	for f in [fight] + held:
		if f.get("on", false) == true:
			out[str(f.get("id", ""))] = true
	return out

# This device's player is in a waiting fight: they wait too.
func fight_waits() -> bool:
	return in_fight() and my_entry().is_empty() and held.any(func(h): return _dev_in(h, my_id()))

var _was_waiting := false

func _wait_note() -> void:
	var w := fight_waits()
	if w and not _was_waiting:
		say("fight_wait", "Your fight waits: the DM is with the others. Your place in its turns is kept.", 8.0)
	elif _was_waiting and not w and not my_entry().is_empty():
		say("fight_back", "The DM is back with your fight.", 6.0)
	_was_waiting = w

# 2024: "If you somehow end a turn in a space with another creature, you have the Prone condition … unless you are Tiny or
# are of a larger size than the other creature." e: whose turn ends; its id when it went down so, else "". Not one that
# flies over them (the map has no heights), one that may share a space (a ghost, a swarm), nor a smaller one with a
# bigger one of its own side, or on a horse: a rider; nor one that's been swallowed or engulfed. One the players don't see
# tells them nothing: the DM reads it, and what this device can't tell: whether a player on an older app flies, and, hosting
# for another DM, whether an NPC is a friend (the DM's list of them isn't sent).
func _shares_space(e: Dictionary, fly: bool) -> String:
	var id := str(e.get("id", ""))
	var tk := table_token(id)
	var Footing = load("res://core/footing.gd")
	if tk.is_empty() or not tk.has("c") or Footing.year(self, tk) != "2024" or not Fight._cond_of(e, "Prone").is_empty():
		return ""
	var mine: int = Footing.rank(self, tk)
	if mine == 0 or fly or Footing._through(tk) or Footing.monster_flies(tk, false) or "Prone" in load("res://ui/hit_card.gd")._immune_to(Monsters.of(tk)):
		return ""
	if TurnHarm.of(e).any(func(h): return str(h.get("tie", "")) in ["Swallowed", "Engulfed"]):
		return ""
	var rec := host_rec()
	var on_it := table_tokens().filter(func(o): return o is Dictionary and (role != "host" or present(o)) and Footing.rank(self, o) >= mine \
		and not (Footing.rank(self, o) > mine and (Footing.side(rec, o) == Footing.side(rec, tk) or str(o.get("art", "")) in Footing.MOUNTS)) and not Fight.in_the_way([o], tk, Vector2i(int(tk.c), int(tk.r))).is_empty())
	if on_it.is_empty():
		return ""
	if str(e.get("dev", "")) != "" and on_it.all(func(o): return TurnDue.unseen(self, str(o.get("id", "")))):
		_fight_log("%s ended the turn in %s's space, unseen there: Prone by the rules, if you say so." % [str(e.get("name", "?")), str(on_it[0].get("name", "?"))], true)
		return ""
	if str(e.get("dev", "")) != "" and (not e.has("fly") or (not is_dm() and on_it.all(func(o): return Footing.rank(self, o) > mine and str(o.get("npc", "")) != ""))):
		_fight_log("%s ended the turn in %s's space: Prone by the rules, unless they fly over it or ride it." % [str(e.get("name", "?")), str(on_it[0].get("name", "?"))], true)
		return ""
	_fight_apply_one(dm_device(), {"op": "cond", "id": id, "n": "Prone", "on": true, "left": -1, "secret": TurnDue.unseen(self, id), "why": "Your turn ended in another's space"})
	return "" if Fight._cond_of(e, "Prone").is_empty() else id

# Something that flies is Prone, or can't move, and wasn't before (down): the turn it came in, for the DM's line
# (core/turn_due.gd _falls).
func _air(e: Dictionary, down: bool) -> void:
	if not down and TurnDue.drops(e, Reminders.year_of(self, e)).size():
		e["air"] = {"t": _turn_key()}

func _fight_apply_one(from: String, op: Dictionary, tokens: Array = []) -> void:
	var dm_ok := from == dm_device()
	var o := str(op.get("op", ""))
	var id := str(op.get("id", ""))
	var e: Dictionary = Fight.entry(fight, id) if id != "" else {}
	var own := not e.is_empty() and str(e.get("dev", "")) == from and from != ""
	match o:
		"start":
			if not dm_ok:
				return
			if role == "host" and Look.ruled(self):
				_lift_round.call_deferred()
			var toks: Array = _tokens_for_guests(host_rec()) if role == "host" else tokens
			# A fight in one room (ui/fight_pick.gd): who's in it, the room or box, and who in it the
			# DM left out; none: everyone on the map.
			var ids: Array = (op.get("ids", []) as Array).slice(0, 300).map(func(x): return str(x).left(40)) if op.get("ids") is Array else []
			var left_out: Array = (op.get("out", []) as Array).slice(0, 300).map(func(x): return str(x).left(40)) if op.get("out") is Array else []
			# Another fight while one is on (the party split): those already in one stay in theirs;
			# the one running waits, as it stopped.
			var another := in_fight()
			if not another and walk_on():
				for k in ["btw", "stay", "asked", "rd"]:
					walk.erase(k)
			if another:
				var busy := _busy_ids()
				if ids.is_empty():
					ids = toks.filter(func(tk): return tk is Dictionary and str(tk.get("id", "")) != "" and not tk.has("of")).map(func(tk): return str(tk.id))
				ids = ids.filter(func(x): return not busy.has(x))
				if ids.is_empty():
					return
				fight.erase("undo_n")
				held.append(fight)
			var area := _fight_area(op.get("area"))
			var rooms: Array = Walls.rooms_of(host_rec()) if role == "host" else []
			var surp := _surprised_from(toks, op.get("surp"))
			fight = Fight.start(toks, my_id(), ids, area, left_out, func(tk): return Fight.in_area(area, rooms, tk), surp.years, house_rule("mon_init"))
			_fight_undo = []
			# Aims at one not fighting, and (another fight begun) at one now in the other fight.
			var aims_absent := role == "host" and _clear_absent_aims()
			if (role == "host" and _clear_split_aims()) or aims_absent:
				_saved()
				_send_tokens()
				map_changed.emit()
			var by_order := house_rule("init") == "order"
			if by_order:
				Fight.party_first(fight, party_list(true))  # the party first, in its order: no rolls
			_fight_log(("Another fight begins" if another else "The fight begins") + (": the party in its order, then the monsters." if by_order else ": roll for initiative!"))
			_surprise_log(surp.cant)
			_monster_inits(fight.get("list", []))
		"surprise":
			# The DM says one is surprised, or not after all (the conditions list, ui/turn_ui.gd).
			if not dm_ok or e.is_empty():
				return
			var yr := _surprise_year(str(e.get("dev", "")))
			var on_s: bool = op.get("on", true) != false
			if not Fight.surprise_open(fight, e, yr if on_s else str(e.get("surp", ""))):
				return
			var cant_s := _no_surprise(str(e.get("dev", ""))) if on_s else ""
			if cant_s != "":
				_fight_log("%s can't be surprised (%s)." % [str(e.name), cant_s])
				if from == my_id():
					say("turn", "%s can't be surprised (%s)." % [str(e.name), cant_s], 5.0)
			elif not Fight.set_surprise(fight, id, yr if on_s else ""):
				return
			else:
				_fight_log("%s is %s." % [turn_name(e, true), "surprised" if on_s else "not surprised after all"])
				if yr == "2024" and str(e.get("dev", "")) == "":
					_monster_inits([e])
		"end":
			if not dm_ok or not in_fight():
				return
			_end_fight(_over_line(fight))
		"swap":
			# The DM goes to a waiting fight (This fight by its room, or Go after a round): the running
			# one waits, as it stopped.
			if not dm_ok or not in_fight():
				return
			var k := -1
			for i in held.size():
				if str(held[i].get("id", "")) == id:
					k = i
			if k < 0:
				return
			if between_on():
				_between_end()  # the moves outside are over: this fight's round begins, then waits
			var to: Dictionary = held[k]
			held.remove_at(k)
			fight.erase("undo_n")
			held.append(fight)
			fight = to
			_fight_undo = []
			_fight_log(_on_to_line(fight, "The DM went to"))
		"next":
			if not in_fight() or not (dm_ok or (str(fight.get("cur", "")) != "" and from == str(Fight.entry(fight, str(fight.cur)).get("dev", "-")))):
				return
			if between_on():
				# The DM's Next while the players outside move: Back to the fight, its next round.
				if dm_ok and str(walk.btw.get("f", "")) == str(fight.get("id", "")):
					_between_end()
				return
			var said := str(op.get("said", "")).substr(0, 200)
			if said != "":
				_fight_log(said)
			# Kept for the DM's Undo (Gabe at the game, 2026-12-11: "undo moves incase accidentally
			# clicking a next button twice"): the fight as it was, the last 3 turns.
			_keep_undo()
			# "It dies only if it starts its turn with 0 hit points and doesn't regenerate" (a troll, both years).
			var was_up: Dictionary = Fight.entry(fight, str(fight.get("cur", "")))
			if TurnDue.dies(self, was_up):
				was_up["slain"] = true
			# (Their own End turn says it as it is; a DM's Next goes by what their app said last.)
			_fight_undo[-1]["fell"] = _shares_space(was_up, op.get("fly", false) == true or (from != str(was_up.get("dev", "")) and int(was_up.get("fly", 0)) > 0))
			# 2014's stirge: "It does so after it drains 10 hit points of blood".
			for x in fight.get("list", []):
				for h in TurnHarm.of(x).duplicate():
					if int(h.get("drink", 0)) > 0 and int(h.get("drunk", 0)) >= int(h.drink):
						for g in TurnHarm.off(x, str(h.tie), str(h.get("uid", ""))):
							_harm_over(fight, x, g)
			var r: Dictionary = Fight.next(fight, _down_ids())
			Fight.entry(fight, str(fight.get("cur", ""))).erase("began")
			_fight_undo[-1]["x"] = r.expired
			if r.new_round:
				_fight_undo[-1]["sec"] = _clock_round()
			_kept_after()  # (again below, once the turn has begun)
			_wore_off(r.expired)
			if Fight.entry(fight, str(fight.get("cur", ""))).has("over"):
				return  # nobody else takes turns, and they're outside: _fight_apply takes them out, and the fight ends
			# A new round: the players outside the fight move first (Turns), or (Speed without Turns)
			# have their whole speed again.
			if r.new_round and _between_start():
				pass
			else:
				if r.new_round and int(fight.round) >= 2 and pace_on() and not walk_on() and walk_order().size():
					_pace_next()
					_send_players()
					_walk_here()
				var cur: Dictionary = Fight.entry(fight, str(fight.cur))
				cur.erase("reacted")  # its turn: its reaction is back
				_fight_log(("Round %d. " % int(fight.round) if r.new_round else "") + "%s's turn." % turn_name(cur, true))
				# A monster's turn: its legendary actions back, and a d6 for each spent breath (Recharge 5–6),
				# rolled where only the DM sees it ("DMs roll in secret").
				_turn_start(cur)
				_harm_tidy()  # (a poison that wore off with this Next: Back brings it and its damage again)
				_kept_after()
		"undo_next", "undo_round":
			# The DM's ‹ Back (the user's pick A, 2026-12-16, mockups/shots/app/tracker-options.jpg): a
			# turn back, or (held) to the round's start; at its start already, the round before's. Only
			# what the turn change did goes back, with what wore off on the players' sheets: what
			# was put on since stays (Fight.unstep).
			if not dm_ok or not in_fight():
				return
			var was_name := turn_name(Fight.entry(fight, str(fight.get("cur", ""))))
			var was_btw := walk.has("btw")
			_between_drop()  # the moves outside that Next began go with it
			if not _turn_back():
				return
			if o == "undo_round":
				while _back_in_round() and _turn_back():
					pass
			var back_to := turn_name(Fight.entry(fight, str(fight.get("cur", ""))))
			if int(fight.get("round", 0)) <= 0:
				_fight_log("The DM went back to the initiative rolls.")
			elif o == "undo_round":
				_fight_log("The DM went back to the start of round %d: %s's turn." % [int(fight.round), back_to])
			elif was_name == "?" and was_btw:  # the round's end, the moves outside it (walk_by_rounds): nobody's turn yet
				_fight_log("The DM took back the end of round %d: %s's turn again." % [int(fight.get("round", 1)), back_to])
			else:
				_fight_log("The DM took back the turn change: %s's turn again%s." % [back_to, (", not %s's" % was_name) if was_name != "?" else ""])
		"set_turn":
			# The DM makes it someone's turn (a turn-order face's Make it their turn): from now on, the
			# order goes on from them. Undo puts it back.
			if not dm_ok or not in_fight() or e.is_empty() or e.get("init") == null or str(fight.get("cur", "")) == id:
				return
			_keep_undo()
			fight["last"] = {"id": str(fight.get("cur", "")), "t": _turn_key()}
			_between_drop()  # the moves outside, cut short: from them on
			Fight.turn_over(Fight.entry(fight, str(fight.get("cur", ""))), _turn_key())
			var over := []
			Fight.mast_end(fight, str(fight.get("cur", "")), over)
			fight.cur = id
			e.erase("began")  # its turn starts now, though it had one this round (core/turn_due.gd begins)
			fight.round = maxi(1, int(fight.get("round", 0)))
			_fight_undo[-1]["sec"] = _clock_round()  # (round 1, when it hadn't begun)
			Fight._begins(fight, id, over)
			_wore_off(over)
			e.erase("reacted")
			_fight_log("The DM made it %s's turn." % turn_name(e))
			_turn_start(e)
			_kept_after()
		"leg":
			# A monster's counts (ui/dm_card.gd, the user's pick B, 2026-12-12, mockups/shots/app/
			# legendary-options.jpg), in the fight so a second DM sees them too: k "use" a legendary
			# action (n: its cost; once: a 2024 one taken once a round), "spend" a breath (n: the d6 it
			# comes back on), "back" a breath ready again by hand. Back by themselves at its turn ("next").
			if not dm_ok or e.is_empty() or str(e.get("dev", "")) != "":
				return
			var nm := str(op.get("name", "")).substr(0, 60)
			match str(op.get("k", "")):
				"use":
					e["leg"] = maxi(0, int(e.get("leg", 0)) + clampi(int(op.get("n", 1)), -4, 4))
					if op.get("once", false) == true and int(op.get("n", 1)) < 0 and e.get("leg_once") is Array:  # not taken after all
						e.leg_once.erase(nm)
					elif op.get("once", false) == true and nm != "":
						if not (e.get("leg_once") is Array):
							e["leg_once"] = []
						if not (nm in e.leg_once):
							e.leg_once.append(nm)
					if int(op.get("n", 1)) > 0 and nm != "":
						_fight_log("%s: %s (a legendary action)." % [turn_name(e, true), nm])
				"spend":
					if nm != "":
						if not (e.get("spent") is Dictionary):
							e["spent"] = {}
						e.spent[nm] = clampi(int(op.get("n", 6)), 2, 6)
						if e.get("rolled") is Dictionary:
							e.rolled.erase(nm)
				"back":
					if e.get("rolled") is Dictionary:
						e.rolled.erase(nm)
					if e.get("spent") is Dictionary:
						e.spent.erase(nm)
						if e.spent.is_empty():
							e.erase("spent")
		"init":
			if e.is_empty() or not (dm_ok or own):
				return
			# pack (the DM's): for all those that share its roll. A kind: the total. Every enemy: the d20
			# they share, each with its own bonus.
			var mates: Array = Fight.mates(fight, id) if dm_ok and op.get("pack", false) == true else [id]
			var one_d := clampi(int(op.get("d", 0)), 0, 20) if mates.size() > 1 and str(e.get("pack", "")) == Fight.ALL else 0
			if one_d > 0:
				for mid in mates:
					var x: Dictionary = Fight.entry(fight, mid)
					x.erase("two")  # the DM's own die now (core/fight.gd _init_lower)
					Fight.set_init(fight, mid, one_d + int(x.get("mod", 0)), one_d)
				_fight_log("Every enemy: a d20 of %d, each with its own bonus." % one_d)
			else:
				for mid in mates:
					Fight.set_init(fight, mid, int(op.get("total", 0)), int(op.get("d", 0)), int(op.get("dex", 0)) if str(e.get("dev", "")) != "" else 0)
				var it := {"k": "fight", "text": "%s: initiative %d%s." % [Fight.mates_name(e, mates.size()), int(op.get("total", 0)), " (real dice)" if op.get("real", false) else ""], "at": Time.get_unix_time_from_system()}
				# The roll log (ui/combat_log.gd): the d20 and the bonus (none when the DM typed the total).
				if int(op.get("d", 0)) > 0:
					var b := int(op.get("total", 0)) - int(op.d)
					it["rolls"] = [load("res://ui/combat_log.gd").roll("initiative", "d20 (%d) %s %d = %d" % [int(op.d), "+" if b >= 0 else "−", absi(b), int(op.get("total", 0))])]
					if str(e.get("dev", "")) != "":
						it.merge({"nat": int(op.d), "roller": str(e.dev), "who": str(e.get("name", "?"))})
				log_put(it)
		"init_swap":
			# 2024's Alert (core/fight.gd swap_with): the ally said yes at the table.
			var mate: Dictionary = Fight.entry(fight, str(op.get("with", "")))
			if not (dm_ok or own) or not (mate in Fight.swap_with(fight, id)) or not load("res://core/gifts.gd").swaps_init(_rules_sheet(str(e.dev))):
				return
			if int(op.get("has", e.init)) != int(e.init) or int(op.get("sees", mate.init)) != int(mate.init):
				return  # not the numbers that player saw: another swap came first
			Fight.swap_init(fight, id, str(mate.id))
			_fight_log("%s swaps initiative with %s (Alert): %s %d, %s %d." % [str(e.name), str(mate.name), str(e.name), int(e.init), str(mate.name), int(mate.init)])
		"cond":
			var n := str(op.get("n", ""))
			var on: bool = op.get("on", false) == true
			# A player lets go of whoever they hold (core/reminders.gd let_go).
			var frees: bool = not on and n == "Grappled" and from != "" and Reminders.grips(self, e).any(func(g): return str(Fight.entry(fight, str(g.by_id)).get("dev", "")) == from)
			if e.is_empty() or not (dm_ok or own or frees):
				return
			if op.get("swap", false) == true and Fight._cond_of(e, n).is_empty():
				return  # an Exhaustion's old level: gone as the new one came (core/fight.gd set_cond). An older host has it still
			var uid := str(op.get("uid", "")).left(40)
			# Until the end of the caster's next turn (2024 Ray of Sickness): their turn ends it, not its own (core/fight.gd
			# "Held"). A host older than that goes by "left", the rounds sent with it.
			var till: bool = on and uid != "" and str(op.get("till", "")) in ["start", "end", "its"] and not Fight.entry(fight, str(op.get("till_by", ""))).is_empty() and Fight.mast_put(fight, id, {"p": "Held", "cond": n, "by": str(op.get("till_by", "")).left(40), "name": "", "uid": uid, "till": str(op.till)})
			if till:
				op = op.merged({"left": -1}, true)
			elif not on and uid != "" and Fight.mast_by(e, "Held").size():
				Fight.mast_off(fight, id, uid)
			# One effect's end or undo, where another holds the same condition (core/fight.gd hold_two): it stays on.
			# who: only that one's hold is over (one of two crabs let go).
			var whose := str(op.get("who", "")) if not on and uid == "" else ""
			var its := func(h): return str(h.get("uid", "")) == uid if uid != "" else (str(U.dg(h, "src").get("id", "")) == whose if whose != "" else h.get("wake", false) == true)
			var freed: Array = Fight.holds_of(e, n).filter(func(h): return (uid == "" and whose == "") or its.call(h)) if not on and n == "Grappled" else []
			if not on and (uid != "" or whose != "" or op.get("wake", false) == true) and not Fight._cond_of(e, n).is_empty():
				if Fight.hold_off(e, n, its):
					if freed.size():
						_grip_over(e, freed)
						_fight_send()
					return
			# (Two fires on a troll are two too, though they're the DM's to know: one called a miss leaves the other.)
			var held_by: Array = Fight.holds_of(e, n) if on and uid != "" and (n in [AVERSE, TurnDue.NO_REGEN] or (op.get("secret", false) != true and Fight._cond_of(e, n).get("sec", false) != true)) else []
			var up: bool = Fight._cond_of(e, "Prone").is_empty()
			# 2024's Sleep, the second failed save: Unconscious is the spell's as the first one's Incapacitated was.
			if on and Fight.sleeps_on(e, n) and not op.has("wake"):
				var src = Fight.asleep(e).get("by")
				op = op.merged({"wake": true})
				if src is Dictionary and str(op.get("by", "")) == "":
					op.merge({"by": str(src.get("dev", "")), "spell": str(src.get("spell", ""))}, true)
			# secret: from something the players don't know took hold (Turn Undead on one they weren't told is undead).
			# Kept on the condition ("sec"), so what comes of it later is the DM's alone too: its end, its chip.
			# seen: the players may see the chip all the same: a Skeleton that only the fog hid (its name says what it
			# is), or a Frightened they saw before this one (taking its chip away would tell them).
			var was_c: Dictionary = Fight._cond_of(e, n)
			var down: bool = TurnDue.drops(e, Reminders.year_of(self, e)).size() > 0
			var sec: bool = op.get("secret", false) == true or (not on and was_c.get("sec", false) == true)
			var seen: bool = op.get("seen", false) == true or (not was_c.is_empty() and (was_c.get("sec", false) != true or was_c.get("seen", false) == true))
			Fight.set_cond(fight, id, n, on, int(op.get("left", -1)), not ("Prone" in load("res://ui/hit_card.gd")._immune_to(Monsters.of(table_token(id)))), op.get("undo", false) == true)
			if on and (op.get("own", false) != true and TurnDue.flier(table_token(id)) if str(e.get("dev", "")) == "" else int(e.get("fly", 0)) == 2):
				_air(e, down)  # (a player's: put on by the DM, before their own app says so)
			var put: Dictionary = Fight._cond_of(e, n)
			if on and op.get("wake", false) == true:
				put["wake"] = true  # damage ends it (wake)
			else:
				put.erase("wake")
			if on and str(op.get("again", "")) != "":
				put["again"] = str(op.again).left(60)  # "CON save, DC 15": it saves again as each of its turns ends (core/reminders.gd)
				put["since"] = str(op.get("since", _turn_key())).left(100)  # (that turn's end isn't its next one's: core/turn_due.gd _nap)
				put["then"] = _then_clean(op.get("then"))
			else:
				put.erase("again")
				put.erase("then")
			if U.dg(put, "then").is_empty():
				put.erase("then")
			if on and op.get("only", false) == true:
				put["only"] = true  # a paladin's Abjure Foes: its turn is a move, an action or a bonus action (core/reminders.gd)
			else:
				put.erase("only")
			if on and _of_clean(op.get("of")).size():
				put["of"] = _of_clean(op.of)
			else:
				put.erase("of")
			for k in ["sec", "seen"]:
				put.erase(k)
			if on and sec:
				put["sec"] = true
				if seen:
					put["seen"] = true
			# Put on by a player's spell held by their concentration (ui/hit_card.gd _cond_apply): whose,
			# so its end (spell_end) takes it off.
			if not (e.get("by_spell") is Dictionary):
				e["by_spell"] = {}
			if on and str(op.get("by", "")) != "":
				e.by_spell[n] = {"dev": str(op.by).substr(0, 40), "spell": str(op.get("spell", "")).substr(0, 60)}
			else:
				e.by_spell.erase(n)
			_src_put(e, n, str(op.get("who", "")) if on else "", int(op.get("gap", 0)))
			if on:
				put.erase("fell")
				if n == "Grappled" and was_c.is_empty():
					put["since"] = _turn_key()  # what the holder's grip does each turn (core/turn_due.gd harms)
				if uid != "":
					put["uid"] = uid
				if held_by.size():
					Fight.hold_two(e, n, held_by)
				elif uid == "":
					put.erase("more")  # the DM's own word on it
			var fell: bool = on and n == "Unconscious" and up and not Fight._cond_of(e, "Prone").is_empty()
			if op.get("quiet", false) != true:  # (only its count of saves changed: ui/turn_due.gd _nap_end)
				_fight_log("%s: %s %s%s." % [line_name(e, sec), n + (" and Prone" if fell else ""), "on" if on else "off", (" for %d rounds" % int(op.left)) if on and int(op.get("left", -1)) > 0 else ""], sec)
			if str(e.get("dev", "")) != "" and str(e.dev) != from:
				_route(str(e.dev), {"t": "fight_cond", "n": n, "on": on, "undo": op.get("undo", false) == true, "why": str(op.get("why", "")).substr(0, 80)}.merged({"secs": int(op.secs)} if int(op.get("secs", 0)) > 0 else {}))
			_grip_over(e, freed)
		"harm":
			# What goes on hurting it as turns start or end (core/turn_harm.gd), on or off: the DM's, or its own player's.
			if e.is_empty() or not (dm_ok or own):
				return
			if op.get("on", false) == true:
				var hr: Dictionary = TurnHarm.clean(op.get("rec"))
				if hr.is_empty():
					return
				if not hr.tie in TurnHarm.OWN and hr.tie != "Grappled" and hr.at != "now":
					if not Fight.holds_of(e, str(hr.tie)).any(func(q): return str(q.get("uid", "")) == str(hr.get("uid", ""))):
						return  # the condition it goes with never took hold (immune)
					hr["held"] = true
				if hr.get("once", false) == true:
					hr["not"] = _turn_key()  # "at the end of the frog's next turn"
				if str(hr.get("uid", "")) != "":
					hr["since"] = _turn_key()  # (one the DM put on by hand counts at once)
				var had: bool = str(hr.tie) in TurnHarm.words(e)
				TurnHarm.put(e, hr)
				if hr.tie in TurnHarm.OWN and (not had or (hr.tie == "Attached" and int(hr.get("drunk", 0)) == 0)):
					var hsec := TurnDue.unseen(self, id)
					_fight_log("%s: %s." % [line_name(e, hsec), str(hr.tie)], hsec)
				# "The attack hits, the target is swallowed, and the grapple ends."
				if str(hr.tie) == "Swallowed" and Reminders.grips(self, e).any(func(g): return str(g.by_id) == str(hr.get("from_id", "-"))):
					_fight_apply_one(dm_device(), {"op": "cond", "id": id, "n": "Grappled", "on": false, "who": str(hr.from_id)})
			else:
				var went: Array = TurnHarm.off(e, str(op.get("tie", "")).left(20), str(op.get("uid", "")).left(40))
				if went.is_empty():
					return
				for g in went:
					_harm_over(fight, e, g)
		"did":
			# A line of what's due (core/turn_due.gd) is done: what came of it, for every screen; r {}: not after all.
			if not (dm_ok or _dev_in(fight, from)):
				return
			var dl: Dictionary = fight.did if fight.get("did") is Dictionary else {}
			var dk := str(op.get("k", "")).left(200)
			var dr: Dictionary = op.r if op.get("r") is Dictionary else {}
			if dr.is_empty():
				dl.erase(dk)
			else:
				dl[dk] = {"t": str(dr.get("t", "")).left(120), "on": _turn_key(), "hits": (dr.get("hits", []) as Array).slice(0, 20).map(func(x): return str(x).left(40)) if dr.get("hits") is Array else [],
					"toks": (dr.get("toks", []) as Array).slice(0, 20).filter(func(x): return x is Array and x.size() == 2).map(func(x): return [str(x[0]).left(40), int(U.num(x[1]))]) if dr.get("toks") is Array else []}
				if dr.get("was") is Array and dr.was.size() == 2:  # where a Cloudkill was before it moved on, for Undo
					dl[dk]["was"] = [U.num(dr.was[0]), U.num(dr.was[1])]
				if int(U.num(dr.get("drunk"))) > 0:
					dl[dk]["drunk"] = clampi(int(U.num(dr.drunk)), 1, 999)
				if dr.get("fx") is Array:  # what each creature's damage set off, for the Undo: [its id, that damage's]
					dl[dk]["fx"] = (dr.fx as Array).slice(0, 20).filter(func(x): return x is Array and x.size() == 2).map(func(x): return [str(x[0]).left(40), str(x[1]).left(60)])
				if dr.get("nap") is Dictionary:  # a save made again, and what it ended (ui/turn_due.gd _nap_back)
					dl[dk]["nap"] = {"up": dr.nap.get("up", false) == true, "sec": dr.nap.get("sec", false) == true, "seen": dr.nap.get("seen", false) == true}
					for x in ["lr", "made"]:
						if dr.nap.get(x, false) == true:
							dl[dk].nap[x] = true
					if dr.nap.get("l") is Array:
						dl[dk].nap.merge({"lead": str(dr.nap.get("lead", "")).left(60), "now": U.ag(dr.nap, "now").slice(0, 4).map(func(x): return str(x).left(20)), "l": (dr.nap.l as Array).slice(0, 8).filter(func(x): return x is Dictionary).map(_held_clean)})
					for x in ["uid", "again"]:
						dl[dk].nap[x] = str(dr.nap.get(x, "")).left(40)
					for x in ["by", "src"]:
						dl[dk].nap[x] = U.dg(dr.nap, x)
				if dr.get("tough") is Array:  # whose Relentless it used up
					dl[dk]["tough"] = (dr.tough as Array).slice(0, 20).map(func(x): return str(x).left(40))
				if dr.get("oil") is Array:
					dl[dk]["oil"] = (dr.oil as Array).slice(0, 20).filter(func(x): return x is Array and x.size() == 5).map(func(x): return x.slice(0, 4).map(func(y): return str(y).left(40)) + [clampi(int(U.num(x[4])), 1, 10)])
			# (A burst's stays while the fight lasts: forgotten, the dead mephit would ask again. So does a hit's save.)
			var olds := dl.keys().filter(func(x): return not str(x).get_slice("|", 0) in ["burst", "hurt"])
			for old in olds.slice(0, maxi(0, olds.size() - 30)):
				dl.erase(old)
			fight["did"] = dl
		"slain":
			# A troll at 0 hit points, dead for good (or not after all).
			if not dm_ok or e.is_empty() or (e.get("slain", false) == true) == (op.get("on", false) == true):
				return
			if op.get("on", false) == true:
				e["slain"] = true
			else:
				e.erase("slain")
			_fight_log("%s: %s." % [line_name(e, false), "dead" if op.get("on", false) == true else "not dead yet"], op.get("on", false) != true)
		"spell_end":
			# A player's concentration ended: the conditions their spell put on creatures come off
			# (only theirs: by_spell names the device).
			if not in_fight():
				return
			var sp_n := str(op.get("spell", ""))
			var off: Array = Fight.mast_spell_end(fight, from, sp_n)  # its marks (Faerie Fire's outline, Bane)
			_spell_off["%s|%s|%s" % [from, sp_n, str(fight.get("id", ""))]] = off
			for x in fight.get("list", []):
				var its := func(h): return h.get("by") is Dictionary and str(h.by.get("dev", "")) == from and str(h.by.get("spell", "")) == sp_n
				for cn in (x.get("conds", []) as Array).map(func(c): return str(c.n)):
					for h in Fight.holds_of(x, cn).filter(its).slice(0, 1):
						var had: Dictionary = Fight._cond_of(x, cn)
						off.append({"id": str(x.id), "n": cn, "uid": str(h.get("uid", "")), "left": int(h.get("left", -1)), "wake": h.get("wake", false) == true, "sec": had.get("sec", false) == true, "seen": had.get("seen", false) == true, "by": (h.by as Dictionary).duplicate(), "again": str(h.get("again", "")), "since": str(h.get("since", "")), "then": U.dg(h, "then"), "of": U.dg(h, "of")})
						if Fight.hold_off(x, cn, its):
							continue  # something else holds it still (core/fight.gd hold_two)
						Fight.set_cond(fight, str(x.id), cn, false)
						if x.get("by_spell") is Dictionary:
							x.by_spell.erase(cn)
						if str(x.get("dev", "")) != "":
							_route(str(x.dev), {"t": "fight_cond", "n": str(cn), "on": false})
						_fight_log("%s: %s off (%s ended)." % [line_name(x, had.get("sec", false) == true), str(cn), sp_n], had.get("sec", false) == true)
		"spell_again":
			# That concentration goes on after all (Keep it, the DM's ‹ Back): what it held is held again.
			if not in_fight():
				return
			var sp_a := str(op.get("spell", ""))
			var key_a := "%s|%s|%s" % [from, sp_a, str(fight.get("id", ""))]
			var held_a: Array = _spell_off.get(key_a, [])
			_spell_off.erase(key_a)
			if held_a.is_empty():
				return
			for h in held_a:
				var x: Dictionary = Fight.entry(fight, str(h.id))
				if x.is_empty():
					continue  # gone
				if h.has("m"):  # a mark
					x["mast"] = (x.mast if x.get("mast") is Array else []) + [h.m]
					continue
				var others: Array = Fight.holds_of(x, str(h.n))
				if others.size():  # it has it from something else too
					Fight._hold_show(x, str(h.n), others + [{"left": int(h.left), "by": h.by}.merged({"wake": true} if h.get("wake", false) else {}).merged({"uid": h.uid} if str(h.get("uid", "")) != "" else {}).merged({"again": h.again, "since": h.since} if str(h.get("again", "")) != "" else {}).merged({"then": h.then} if U.dg(h, "then").size() else {}).merged({"of": h.of} if U.dg(h, "of").size() else {})])
					continue
				Fight.set_cond(fight, str(h.id), str(h.n), true, int(h.left))
				if h.get("wake", false):
					Fight._cond_of(x, str(h.n))["wake"] = true
				if str(h.get("uid", "")) != "":  # the card it came from still takes it off ("It saved": a review, 2026-12-25)
					Fight._cond_of(x, str(h.n))["uid"] = h.uid
				for k in ["sec", "seen"]:
					if h.get(k, false):
						Fight._cond_of(x, str(h.n))[k] = true
				if str(h.get("again", "")) != "":  # Hold Person, 2024's Sleep: a save is still to come
					Fight._cond_of(x, str(h.n)).merge({"again": h.again, "since": h.since}.merged({"then": h.then} if U.dg(h, "then").size() else {}), true)
				if U.dg(h, "of").size():
					Fight._cond_of(x, str(h.n))["of"] = h.of
				if not (x.get("by_spell") is Dictionary):
					x["by_spell"] = {}
				x.by_spell[str(h.n)] = h.by
				if str(x.get("dev", "")) != "":
					_route(str(x.dev), {"t": "fight_cond", "n": str(h.n), "on": true})
				_fight_log("%s: %s on again (%s goes on)." % [line_name(x, h.get("sec", false) == true), str(h.n), sp_a], h.get("sec", false) == true)
		"conc":
			# What a monster concentrates on, the DM's word ("" nothing): what the last one held ends with it, as a
			# player's does. Held by "m:" + its id. again: the same one goes on after all.
			var on_now := str(op.get("spell", "")).left(60)
			var on_was := str(e.get("mconc", ""))
			if not dm_ok or e.is_empty() or str(e.get("dev", "")) != "" or on_now == on_was:
				return
			if on_was != "":
				_fight_apply_one("m:" + id, {"op": "spell_end", "spell": on_was})
			if on_now == "":
				e.erase("mconc")
			else:
				e["mconc"] = on_now
				if op.get("again", false) == true:
					_fight_apply_one("m:" + id, {"op": "spell_again", "spell": on_now})
			_fight_log("%s: %s." % [str(e.get("name", "?")), ("concentrating on " + on_now) if on_now != "" else "no longer concentrating on " + on_was], true)
		"order":
			if not dm_ok:
				return
			Fight.move_to(fight, id, int(op.get("to", 0)))
		"help":
			# The Help action (ui/turn_ui.gd _help_list): id the foe (kind "attack") or the ally
			# (kind "check"), by the helper's entry, sent by the helper's own device (or the DM's).
			var by := str(op.get("by", "")).left(40)
			var be: Dictionary = Fight.entry(fight, by)
			if e.is_empty() or be.is_empty() or by == id or not (dm_ok or (from != "" and str(be.get("dev", "")) == from)):
				return
			var check := str(op.get("kind", "")) == "check"
			var rec := {"by": by, "name": str(be.get("name", "?")).substr(0, 40)}
			if check:
				rec["skill"] = str(op.get("skill", "")).substr(0, 30)
				if str(op.get("ab", "")) in AB_WORD:
					rec["ab"] = str(op.ab)  # 2014: a plain ability check for the task
				if op.get("knows") is Array:
					rec["knows"] = (op.knows as Array).slice(0, 30).map(func(k): return str(k).left(30))
			else:
				rec["for"] = str(op.get("for", "")).left(40)
			Fight.help_add(fight, id, "help_check" if check else "help", rec)
			var to_n := str(Fight.entry(fight, str(rec.get("for", ""))).get("name", "")) if not check else ""
			if check:
				var what := str(rec.skill) if str(rec.skill) != "" else str(AB_WORD.get(str(rec.get("ab", "")), ""))
				_fight_log("%s helps %s: advantage on their next %scheck." % [rec.name, str(e.get("name", "?")), (what + " ") if what != "" else ""])
			elif to_n != "":
				_fight_log("%s distracts %s: %s's first attack on it has advantage." % [rec.name, str(e.get("name", "?")), to_n])
			else:
				_fight_log("%s distracts %s: the next attack on it by an ally has advantage." % [rec.name, str(e.get("name", "?"))])
		"help_used":
			# The roll it counted for: the foe's first attack (kind "attack"), the ally's check.
			if e.is_empty() or not (dm_ok or _dev_in(fight, from)):
				return
			if not Fight.help_use(fight, id, "help_check" if str(op.get("kind", "")) == "check" else "help", str(op.get("by", "")).left(40)):
				return
		"mastery":
			# 2024's Sap, Slow or Vex on the creature a player hit (core/fight.gd mast_put), or taken back:
			# by the DM's device, which says whether it hit (ui/hit_card.gd _mast_apply). by: the attacker's entry.
			if not dm_ok or e.is_empty():
				return
			if op.get("on", false) == true:
				if not Fight.mast_put(fight, id, {"p": str(op.get("p", "")), "by": str(op.get("by", "")).left(40), "name": str(op.get("name", "?")).left(40), "uid": str(op.get("uid", "")).left(40), "till": str(op.get("till", "")),
						"spell": str(op.get("spell", "")).left(60), "dev": str(op.get("dev", "")).left(40), "ends": int(op.get("ends", 0))}):
					return
			elif not Fight.mast_off(fight, id, str(op.get("uid", ""))):
				return
		"mastery_used":
			# The attack roll it counted for: a sapped monster's (the DM), or a player's next attack on the
			# one they vexed (their own device), or anyone's on one that saved against 2024's Stunning Strike, or has a
			# barbarian's Sundering Blow on it (a natural 1, which the DM's device never gets).
			var mb := str(op.get("by", "")).left(40)
			if e.is_empty() or not (dm_ok or (str(op.get("p", "")) == "Vex" and mb != "" and from != "" and str(Fight.entry(fight, mb).get("dev", "")) == from) or (str(op.get("p", "")) in ["Daze", "Guiding", "Sunder"] and _dev_in(fight, from))):
				return
			if not Fight.mast_use(fight, id, str(op.get("p", "")), mb):
				return
		"help_off":
			# The helper's "Not used after all": their Help is taken back.
			var hb: Dictionary = Fight.entry(fight, str(op.get("by", "")).left(40))
			if hb.is_empty() or not (dm_ok or (from != "" and str(hb.get("dev", "")) == from)):
				return
			if not Fight.help_end(fight, str(hb.id)):
				return
		"reacted":
			# A reaction spent: a monster's by the DM (an opportunity attack, ui/opp_card.gd), a player's
			# by their own device (use_reaction); in the fight, so every map knows: the DM's stops
			# striping that player's reach. on false: given back by hand. It's back at its own turn ("next").
			if not (dm_ok or own) or e.is_empty():
				return
			var on: bool = op.get("on", true) != false
			if (e.get("reacted", false) == true) == on:
				return
			if on:
				e["reacted"] = true
			else:
				e.erase("reacted")
		"more":
			# The DM gives this turn one more attack (Haste, a magic item, a feature the app doesn't
			# know): the turn lock's count (act_block) goes up by one, for this turn only.
			if not dm_ok or e.is_empty() or str(fight.get("cur", "")) != id:
				return
			var mk := _turn_key()
			var mo: Dictionary = e.get("more", {}) if e.get("more") is Dictionary else {}
			e["more"] = {"key": mk, "n": (int(mo.get("n", 0)) if str(mo.get("key", "")) == mk else 0) + 1}
		"remove":
			if not dm_ok:
				return
			var rd_was := int(fight.get("round", 0))
			var over_r := []
			Fight.remove(fight, id, true, _down_ids(), over_r)
			_wore_off(over_r)
			if str(e.get("dev", "")) != "":  # a player: what lasts till somebody's next turn, now nobody counts it
				_wore_off(Fight.moments_over({"list": [e]}), {"list": [e]})
			if not _held_quiet:
				_clock_alone(str(fight.get("id", "")), rd_was)
		"join":
			# The DM brings a token into the fight (the hold menu's Into the fight: someone outside its
			# room, or one taken out): a monster rolls at once, a player is asked.
			if not dm_ok or not in_fight() or id == "" or not e.is_empty() or _busy_ids().has(id):
				return  # in this fight, or in a waiting one
			var toks2: Array = _tokens_for_guests(host_rec()) if role == "host" else tokens
			for tk in toks2:
				if tk is Dictionary and str(tk.get("id", "")) == id and not tk.has("of"):
					if fight.get("out") is Array:
						fight.out.erase(id)
					# One who walked out of the room: their initiative back. Put in by the DM where they
					# stand, they don't leave again until they've been back in the room.
					var en := Fight._came_back(fight, id)
					var back := not en.is_empty()
					if not back:
						en = Fight.entry_for(tk, my_id())
					en.erase("inside")
					Fight._insert(fight, en)
					if not back:
						_monster_inits([en])
					if role == "host" and _clear_split_aims():  # aims across the fights go
						_saved()
						_send_tokens()
						map_changed.emit()
					break
		"sheet_conds":
			var names: Array = op.get("names", []) if op.get("names") is Array else []
			var ds: Dictionary = op.get("ds", {}) if op.get("ds") is Dictionary else {}
			var any := false
			var beast := str(op.get("shape", ""))
			for x in fight.get("list", []):
				if str(x.get("dev", "")) == from and from != "":
					var lefts := {}
					if op.get("left") is Dictionary:
						for n in op.left:
							lefts[str(n)] = int(U.num(op.left[n]))
					var was_down: bool = TurnDue.drops(x, Reminders.year_of(self, x)).size() > 0
					var freed: Array = Fight.holds_of(x, "Grappled") if not "Grappled" in names else []
					any = Fight.sheet_conds(fight, str(x.id), names.map(func(q): return str(q)), lefts) or any
					if op.has("fly"):  # (an older app doesn't say)
						x["fly"] = clampi(int(U.num(op.fly)), 0, 2)
					if op.get("air", false) == true:
						_air(x, was_down)
					# Whose they are, when the save said so (take_hit), and none for the ones that are gone.
					var from_who: Dictionary = op.get("src", {}) if op.get("src") is Dictionary else {}
					for n in Reminders.FROM:
						if not (n in names):
							_src_put(x, n, "")
						elif str(from_who.get(n, "")) != "":
							any = _src_put(x, n, str(from_who[n])) or any
					# Wild Shape: the beast's picture on their token, on every screen (shape_of).
					if str(x.get("shape", "")) != beast:
						if beast == "":
							x.erase("shape")
						else:
							x["shape"] = beast
						any = true
					# What they concentrate on, and their exhaustion (the turn order's chips).
					for kv in [["conc", str(op.get("conc", "")).left(40), ""], ["exh", clampi(int(op.get("exh", 0)), 0, 6), 0]]:
						if x.get(kv[0], kv[2]) != kv[1]:
							any = true
							if kv[1] == kv[2]:
								x.erase(kv[0])
							else:
								x[kv[0]] = kv[1]
					# Its death saves, for everyone (ui/turn_ui.gd _player_death, map_view._player_down).
					if JSON.stringify(x.get("ds", {})) != JSON.stringify(ds):
						if ds.is_empty():
							x.erase("ds")
						else:
							x["ds"] = ds
						any = true
					_grip_over(x, freed)
			if not any:
				return
		_:
			return
	_fight_send()

# Monster tokens at 0 HP: their turns are skipped.
func _down_ids() -> Array:
	var out := []
	for tk in host_rec().get("tokens", []):
		if tk is Dictionary and str(tk.get("owner", "")) == "" and not tk.get("me", false) and tk.has("hp") and int(tk.hp) <= 0:
			if not TurnDue.clings(self, str(tk.get("id", ""))):  # a troll's turn comes: that's when it gets up, or dies
				out.append(str(tk.get("id", "")))
	return out

# A fight's room or box from a message: {room: id} or {box: [c, r, w, h]}, else {} (the whole map).
static func _fight_area(a) -> Dictionary:
	if not (a is Dictionary):
		return {}
	var b = a.get("box")
	if b is Array and b.size() == 4:
		return {"box": b.map(func(x): return clampi(int(x), 0, 1000))}
	var rid := str(a.get("room", "")).left(40)
	return {"room": rid} if rid != "" else {}

func _fight_log(text: String, dm_only := false) -> void:
	log_put({"k": "fight", "text": text, "at": Time.get_unix_time_from_system()}.merged({"dm_only": true} if dm_only else {}))

# A player's sheet for a rule the host applies: the host has them all, DM or not (sheet_for answers
# the DM only, for the screen).
func _rules_sheet(dev: String) -> Dictionary:
	if dev == "":
		return {}
	if dev == my_id():
		return {} if is_dm_profile(ch) else ch
	return sheets.get(dev, {})

# Which year's rule of surprise holds for one: a player's sheet's, a monster's the table's.
func _surprise_year(dev: String) -> String:
	var sh := _rules_sheet(dev)
	return Edition.of(sh) if not sh.is_empty() else Monsters.table_year()

# What keeps this player from being surprised (core/effects.gd no_surprise), "" when nothing does.
func _no_surprise(dev: String) -> String:
	var sh := _rules_sheet(dev)
	return load("res://core/effects.gd").no_surprise(sh) if not sh.is_empty() else ""

# The start's list of the surprised (ids): {years: {id: year}, cant: [[name, why]]}.
func _surprised_from(toks: Array, ids) -> Dictionary:
	var out := {"years": {}, "cant": []}
	if not (ids is Array):
		return out
	for tk in toks:
		if not (tk is Dictionary) or not (str(tk.get("id", "")) in ids):
			continue
		var dev: String = my_id() if tk.get("me", false) else str(tk.get("owner", ""))
		var why := _no_surprise(dev)
		if why != "":
			out.cant.append([str(tk.get("name", "?")), why])
		else:
			out.years[str(tk.id)] = _surprise_year(dev)
	return out

# Who's surprised as the fight starts, for everyone: the players by name, the monsters as a side.
func _surprise_log(cant: Array) -> void:
	var names := []
	var mons := false
	for e in fight.get("list", []):
		if str(e.get("surp", "")) == "":
			continue
		if str(e.get("dev", "")) != "":
			names.append(str(e.get("name", "?")))
		else:
			mons = true
	if mons:
		names.append("the monsters")
	if names.size():
		_fight_log("Surprised: %s." % ", ".join(names))
	for c in cant:
		_fight_log("%s can't be surprised (%s)." % c)

# The monsters' initiative, rolled as the fight starts (core/fight.gd entry_for): one line, its dice
# the DM's (dm_only: a player sees the turn order, not the monsters' rolls). Those that share a roll
# (a kind of monster) are one: "Goblin × 4".
func _monster_inits(list: Array) -> void:
	var CL = load("res://ui/combat_log.gd")
	var rolls := []
	var same := {}
	for e in list:
		if e is Dictionary and str(e.get("dev", "")) == "" and int(e.get("d", 0)) > 0 and e.get("init") != null:
			var b := int(e.init) - int(e.d)
			var two: Array = e.get("two", []) if e.get("two") is Array else []
			var dice := "%d" % int(e.d) if str(e.get("surp", "")) != "2024" or two.size() < 2 else "%d and %d, surprised: the lower" % [int(two[0]), int(two[1])]
			var said := "d20 (%s) %s %d = %d" % [dice, "+" if b >= 0 else "−", absi(b), int(e.init)]
			var pack := str(e.get("pack", ""))
			var kind := "%s/%s/%s/%s" % [pack, str(e.get("art", "")), str(two), said]
			if pack != "" and same.has(kind):
				same[kind].n += 1
				rolls[same[kind].i] = CL.roll("%s × %d" % [str(Monsters.stats(str(e.art)).get("name", e.name)), int(same[kind].n)], said, "", false, true)
				continue
			same[kind] = {"i": rolls.size(), "n": 1}
			rolls.append(CL.roll(str(e.get("name", "?")), said, "", false, true))
	if rolls.size():
		log_put({"k": "fight", "text": "The monsters' initiative" if rolls.size() > 1 or list.size() > 1 else ("%s joins the fight" if int(fight.get("round", 0)) > 0 or str(list[0].get("surp", "")) == "" else "%s's initiative") % str(list[0].get("name", "?")),
			"dm_only": true, "rolls": rolls, "at": Time.get_unix_time_from_system()})

func _fight_send() -> void:
	if _held_quiet:
		return  # a waiting fight's op: sent once it's back in its place
	if not in_fight():
		held = []  # no fight runs: none waits
		_spell_off = {}
	else:
		_start_open = ""  # the start area's question, not answered before the fight: not asked again after it
	_free_fight_check()
	_help_fight()
	if role != "guest":
		_harm_tidy()
	if role == "host":
		_to_all({"t": "fight", "f": fight, "held": held}.merged({"over": _walked_over} if _walked_over.size() else {}))
		if _pace_check():
			_send_players()
			_walk_here()
	_conds_sent = ""  # say this device's conditions again (a new fight)
	fight_changed.emit()
	_wait_note()

# A turn begins: a monster's legendary actions back, and a d6 for each spent breath (Recharge 5–6),
# rolled where only the DM sees it ("DMs roll in secret").
func _turn_start(e: Dictionary) -> void:
	for x in Fight.turn_start(e):
		log_put({"k": "check", "who": str(e.get("name", "?")), "what": "%s recharge" % str(x.name), "total": int(x.d),
			"said": "d6 (%d): %s" % [int(x.d), "it's back" if x.back else "not yet"], "ok": x.back, "dm_only": true,
			"at": Time.get_unix_time_from_system()})

func _end_fight(said: String) -> void:
	var was := fight
	fight = {}
	_fight_undo = []
	_close_fight(was, said)
	# The party split: the fight waiting longest runs now.
	if not held.is_empty():
		fight = held.pop_front()
		_fight_log(_on_to_line(fight, "On to"))
	# The moves outside it: cut short; with no fight left, Stay and the question are over too.
	var wk := JSON.stringify(walk)
	walk.erase("btw")
	if held.is_empty() and fight.is_empty():
		for k in ["stay", "asked", "rd"]:
			walk.erase(k)
	if JSON.stringify(walk) != wk:
		_send_players()
		_walk_here()

func _close_fight(was: Dictionary, said: String) -> void:
	_fight_log(said)
	# (What the fight's end takes off by itself is told with it: _my_fight_over.)
	var all := Fight.with_gone(was)
	_wore_off(Fight.moments_over(all).filter(func(x): return not str(x.n) in load("res://core/play.gd").FIGHT_CONDITIONS), all)
	_fight_over(was)
	_my_fight_over(was)

# "Eri's fight is over." (more than one fight), else "The fight is over."
func _over_line(f: Dictionary) -> String:
	if held.is_empty():
		return "The fight is over."
	var l := Fight.label(f)
	return l.left(1).to_upper() + l.substr(1) + " is over."

# "The DM went to Bram's fight: round 2, the Wolf's turn."
func _on_to_line(f: Dictionary, how: String) -> String:
	var cur := turn_name(Fight.entry(f, str(f.get("cur", ""))), false, "")
	if int(f.get("round", 0)) <= 0:
		return "%s %s: initiative." % [how, Fight.label(f)]
	return "%s %s: round %d%s." % [how, Fight.label(f), int(f.round), (", %s's turn" % cur) if cur != "" else ""]

# The host: tokens came or went; the fight follows (a monster joins rolling, a player waits). A
# player who walks out of the fight's room leaves it; the last one out ends it (the user as a DM,
# 2026-12-13: "with no players in a room, then combat should have stopped for the enemies").
func _fight_follow() -> void:
	if role != "host" or not in_fight():
		return
	var rooms: Array = Walls.rooms_of(host_rec())
	var toks := _tokens_for_guests(host_rec())
	var cur_was := str(fight.get("cur", ""))
	var id_was := str(fight.get("id", ""))
	var rd_was := int(fight.get("round", 0))
	var fights: Array = [fight] + held
	var any := false
	var off_was: bool = my_entry().get("off", false)
	var lefts := []  # [the fight, the entry]
	var joined := []
	# Twice: one who walked from one fight's room into another's leaves the first, then joins the
	# second (a token is in one fight at most).
	for pass_n in 2:
		for f in fights:
			var area: Dictionary = f.get("area", {}) if f.get("area") is Dictionary else {}
			var busy := {}
			for g in fights:
				if not is_same(g, f):
					busy.merge(Fight.ids_in(g))
			var before := Fight.ids_in(f)
			var left := []
			var over_f := []
			# Its room gone: those in it stay, and nobody walks in or out (the room can't say).
			var inside := (func(tk): return before.has(str(tk.get("id", "")))) if Fight.area_gone(area, rooms) else (func(tk): return Fight.in_area(area, rooms, tk))
			if Fight.follow_tokens(f, toks, my_id(), inside, left, busy, _down_ids(), house_rule("mon_init"),
					str(f.get("cur", "")) if is_same(f, fight) and int(f.get("round", 0)) > 0 else "", over_f):
				any = true
				_wore_off(over_f, f)
				for x in left:
					lefts.append([f, x])
				for x in f.list:
					if not before.has(str(x.get("id", ""))):
						joined.append(x)
	if not any:
		return
	# Before a fight its last player left closes: its monsters' aims at them, now in the other
	# room's fight, go too (Antigravity's review, 2026-12-14: after, it was nobody's fight's).
	var split := _clear_split_aims()
	for lx in lefts:
		_fight_log("%s walked out of the fight." % str(lx[1].get("name", "?")))
	# A monster joining a fight rolled at once: its initiative in History too (the DM's line).
	_monster_inits(joined.filter(func(x): return str(x.get("dev", "")) == ""))
	var lost := func(f): return lefts.any(func(lx): return is_same(lx[0], f))
	# A waiting fight its last player walked out of: over.
	for f in held.duplicate():
		if lost.call(f) and not Fight.has_players(f):
			held.erase(f)
			_close_fight(f, "Nobody's left in %s: it's over." % Fight.label(f))
	var over: Array = lefts.filter(func(lx): return not Fight.has_players(lx[0])).map(func(lx): return str(lx[1].get("dev", "")))
	if lost.call(fight) and not Fight.has_players(fight):
		_end_fight("Nobody's left in the fight: it's over.")
	else:
		# The one walking out was up: the next one's turn.
		var cur: Dictionary = Fight.entry(fight, str(fight.get("cur", "")))
		if int(fight.get("round", 0)) > 0 and cur_was != "" and str(fight.get("cur", "")) != cur_was and not cur.is_empty():
			cur.erase("reacted")
			_fight_log("%s's turn." % turn_name(cur, true))
			_turn_start(cur)
		_clock_alone(id_was, rd_was)
	if split:
		_saved()
		_send_tokens()  # its own follow finds nothing new
		map_changed.emit()
	_walked_over = over
	_fight_send()
	_walked_over = []
	if lefts.any(func(lx): return str(lx[1].get("dev", "")) == my_id()):
		_walked_out_note(my_id() in over)
	elif my_entry().get("off", false) and not off_was:
		_edge_note()

func _mine_in(list) -> bool:
	return list is Array and list.any(func(x): return x is Dictionary and str(x.get("dev", "")) == my_id())

var _walked_over := []  # the devices whose walking out ended their fight, for the message that says so (_fight_send)

# This device's player walked out of the fight's room. over: nobody else was in it, so the fight is over (their phone
# said nothing then: the user's ride, 2026-12-29).
func _walked_out_note(over := false) -> void:
	if not over:
		say("fight_left", "You walked out of the fight's room, so you're out of the fight. Walk back in to join it again.", 8.0)
		return
	var text := "You left the fight's area, and no other player is in it: the fight is over."
	if str(alert.get("kind", "")) == "fight_over" and str(alert.get("text", "")).begins_with("The fight is over."):
		alert["text"] = text + str(alert.text).trim_prefix("The fight is over.")  # what ended with it, and its Undo, stay
		changed.emit()
	else:
		say("fight_left", text, 8.0)

# …and on their own turn: still in it until that ends.
func _edge_note() -> void:
	say("fight_edge", "You're outside the fight's area. You can finish your turn, but you're out of the fight when it ends, unless you come back in first.", 10.0)

# ---------- hiding (core/hide.gd) ----------
# Hidden with this Stealth total, 0: not any more. The sheets and the maps follow.
func hide_me(n: int) -> void:
	var Hide = load("res://core/hide.gd")
	if n > 0:
		Hide.start(ch, n)
	else:
		Hide.stop(ch)
	_saved()
	get_tree().call_group("cc_sheets", "help_seen")
	_conds_at = 0
	_hid_at = 0
	_hid_tick()
	map_changed.emit()

# This device's player is hidden or not any more: on their token, for every screen ("hid", the total to beat). A
# guest asks the host. Looked at again whenever the token comes back without it (another map, a new token), a few
# times only: an older host never puts it there.
var _hid_at := 0
var _hid_tries := [0, 0]  # the total asked for, how often

func _hid_tick() -> void:
	if role == "" or ch.is_empty() or is_dm_profile(ch) or Time.get_ticks_msec() < _hid_at:
		return
	_hid_at = Time.get_ticks_msec() + 1000
	var n: int = load("res://core/hide.gd").total(ch)
	var stale := table_tokens().filter(func(tk): return tk is Dictionary and (tk.get("me", false) or str(tk.get("owner", "")) == my_id()) and int(U.num(tk.get("hid", 0))) != n)
	if stale.is_empty():
		return
	for tk in stale:
		tk["hid"] = n
	if role == "host":
		var rec := host_rec()
		MP.touch(rec)
		_saved()
		_send_tokens()
		map_changed.emit()
		return
	_hid_tries = [n, int(_hid_tries[1]) + 1 if int(_hid_tries[0]) == n else 1]
	if int(_hid_tries[1]) <= 5:
		_queue(_out, {"t": "hid", "file": shared_file, "n": n})

# The DM: a creature found this player (its Search, or "Found" in their token's menu). back: Undo.
func found_hid(dev: String, by: String, back := false) -> void:
	_route(dev, {"t": "found", "by": by.left(40), "back": back})

var _found_was := {}  # what they were hidden with, for the DM's Undo

func _found_in(by: String, back: bool) -> void:
	var Hide = load("res://core/hide.gd")
	if back:
		if _found_was.is_empty() or Hide.total(ch) > 0:
			return
		hide_me(int(_found_was.n))
		say("found", "The DM took it back: you're still hidden (%d)." % int(_found_was.n), 5.0)
		_found_was = {}
		return
	if Hide.total(ch) <= 0:
		return
	_found_was = Hide.rec(ch).duplicate()
	hide_me(0)
	say("found", "%s: you're not hidden any more." % ("%s found you" % by if by != "" else "You've been found"), 6.0)

# This device's conditions, from its sheet, to the fight (once a second at most, when they change).
func _fight_tick() -> void:
	if not in_fight() or ch.is_empty() or is_dm_profile(ch) or my_any_entry().is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - _conds_at < 1000:
		return
	_conds_at = now
	_again_shut()
	var Play = load("res://core/play.gd")
	var lefts := _mind_rounds()
	var names: Array = Play.conditions(ch).duplicate()
	# Dodge: attacks against you have disadvantage until your next turn (the DM's card reads it,
	# core/attack_mode.gd).
	if dodging():
		names.append("Dodging")
	# Down at 0 HP: the death saves go with them, so every player sees them (the user, 2026-12-07:
	# "the other players should see what another player is on death saves").
	var dstate: String = Play.death_state(ch)
	var dsv: Dictionary = Play.death_saves(ch)
	var ds := {"state": dstate, "success": int(dsv.success), "fail": int(dsv.fail)} if dstate != "" else {}
	_died_watch(dstate)
	# Dead in this fight: the round, for Revivify's minute on the others' devices (ui/turn_ui.gd revive).
	var died = ch.state.get("died") if ch.get("state") is Dictionary else null
	if dstate == "dead" and died is Dictionary and str(died.get("fight", "")) == str(fight.get("id", "")) and int(died.get("round", 0)) > 0:
		ds["died"] = int(died.round)
	if dstate == "dead" and _died_e() >= 0:
		ds["e"] = _died_e()
	var shp: Dictionary = Play.shape(ch)
	var beast := str(shp.get("key", ""))
	# What they concentrate on and their exhaustion, for the turn order's chips.
	var conc: String = Play.concentration(ch)
	var exh: int = Play.exhaustion(ch)
	for n in _cond_src.keys():
		if not (n in names):
			_cond_src.erase(n)
	# In the air in this fight: 1, or 2 when they'd fall from it. The host asks on the DM's Next, and as the DM knocks them down.
	var fly := 0 if not str(turn.get("key", "")).begins_with(str(fight.get("id", "")) + ":") or not TurnDue.up(turn) else (2 if TurnDue.aloft(ch, turn) else 1)
	var s := JSON.stringify([names, ds, beast, conc, exh, _cond_src, fly])
	if s != _conds_sent:
		_conds_sent = s
		fight_op({"op": "sheet_conds", "names": names, "ds": ds, "shape": beast, "conc": conc, "exh": exh, "src": _cond_src.duplicate(), "fly": fly}.merged({"left": lefts} if lefts.size() else {}).merged({"air": true} if fly == 2 else {}))

# A timed Charmed or Frightened that a 2014 Rage holds off (core/play.gd rage_mind, state.rageMind) runs on
# meanwhile (SRD 5.1: only "suspended"). The turn order had its rounds: kept as the Rage takes it off there, and
# gone when they're over. Back with the Rage's end (state.rageLeft): the rounds left, {name: rounds}.
func _mind_rounds() -> Dictionary:
	var Play = load("res://core/play.gd")
	var st: Dictionary = Play._state(ch)
	var fid := str(fight.get("id", ""))
	var now_r := int(fight.get("round", 0))
	var rest := func(x) -> int: return int(U.num(x.get("left"))) - maxi(0, now_r - int(U.num(x.get("round"))))
	if st.get("rageMind") is Array:
		for e in (st.rageMind as Array).duplicate():
			if not e.has("round"):
				for c in my_any_entry().get("conds", []):
					if str(c.n) == str(e.n) and int(c.get("left", -1)) > 0:
						e.merge({"left": int(c.left), "round": now_r, "fight": fid})
			elif str(e.get("fight", "")) == fid and rest.call(e) <= 0:
				st.rageMind.erase(e)
	var out := {}
	if st.get("rageLeft") is Dictionary:
		for n in st.rageLeft:
			var x: Dictionary = st.rageLeft[n]
			if str(x.get("fight", "")) != fid or not Play.has_condition(ch, str(n)):
				continue
			if rest.call(x) > 0:
				out[str(n)] = rest.call(x)
			else:
				Play.set_condition(ch, str(n), false)
		st.erase("rageLeft")
	return out

# Who put a condition on this player, from the save they failed: the condition → their entry's id.
var _cond_src := {}

# Whose a condition is (core/reminders.gd by): e.src[n] = {id, gap: how far apart they were, for a
# grapple}. who "": nobody's any more, or nobody said. Whether it changed.
func _src_put(e: Dictionary, n: String, who: String, gap := 0) -> bool:
	var src: Dictionary = e.src if e.get("src") is Dictionary else {}
	if not (n in Reminders.FROM) or who == "" or who == str(e.get("id", "")) or Fight.entry(fight, who).is_empty():
		var had := src.erase(n)
		if src.is_empty():
			e.erase("src")
		return had
	if src.get(n) is Dictionary and str(src[n].get("id", "")) == who:
		return false
	src[n] = {"id": who}
	if n == "Grappled":
		var a := table_token(who)
		var b := table_token(str(e.get("id", "")))
		if a.has("c") and b.has("c"):
			# As far as its grapple reaches, not where the two happen to stand: a kraken's 30 ft hold goes on after a push.
			src[n]["gap"] = gap if gap > 0 else maxi(maxi(1, load("res://core/monster_saves.gd").grip_feet(Monsters.of(a)) / maxi(1, grid_feet())), load("res://ui/target_pick.gd").gap(a, b))
	e["src"] = src
	return true

# Wild Shape on this device (the user, 2026-12-09: "picks the form > the effect plays > the druid's
# token becomes that of the shape > ... loses the form > show the effect again > back to their
# normal token"): a change of shape, however it came (the card, the beast's HP gone, a long rest),
# is a line for every screen, in a fight or not: {k: "fx", fx: morph_swirl, dev, shape, was}. The
# first one on joining is "still" (no effect, only the picture).
var _shape_sent = null  # "character id:beast key" last said

func _shape_tick() -> void:
	if ch.is_empty() or is_dm_profile(ch):
		return
	var now := Time.get_ticks_msec()
	if now - _shape_at < 500:
		return
	_shape_at = now
	var key := str(load("res://core/play.gd").shape(ch).get("key", ""))
	var sig := "%s:%s" % [str(ch.get("id", "")), key]
	if _shape_sent != null and sig == str(_shape_sent):
		# The history cleared or trimmed while in a shape: said again, quietly (the picture stays).
		if key != "" and not combat_log.any(func(x): return str(x.get("k", "")) == "fx" and str(x.get("dev", "")) == my_id() and x.has("shape")):
			log_put({"k": "fx", "fx": "morph_swirl", "dev": my_id(), "who": char_name(ch), "shape": key, "was": key,
				"still": true, "at": Time.get_unix_time_from_system()})
		return
	var was := str(_shape_sent).get_slice(":", 1) if _shape_sent != null and str(_shape_sent).get_slice(":", 0) == str(ch.get("id", "")) else ""
	var first: bool = _shape_sent == null or str(_shape_sent).get_slice(":", 0) != str(ch.get("id", ""))
	_shape_sent = sig
	if first and key == "":
		return
	log_put({"k": "fx", "fx": "morph_swirl", "dev": my_id(), "who": char_name(ch), "shape": key, "was": was,
		"still": first, "at": Time.get_unix_time_from_system()})

var _shape_at := 0

# The beast a player's device is in the shape of (Wild Shape), for their token's picture: their
# newest shape line (every screen, in a fight or not), else the fight's list, else the DM's copy of
# their sheet. "" when none.
func shape_of(dev: String) -> String:
	if dev == "":
		return ""
	for i in range(combat_log.size() - 1, -1, -1):
		var e: Dictionary = combat_log[i]
		if str(e.get("k", "")) == "fx" and str(e.get("dev", "")) == dev and e.has("shape"):
			return str(e.shape)
	if in_fight():
		for e in fight.get("list", []):
			if str(e.get("dev", "")) == dev:
				return str(e.get("shape", ""))
	if is_dm():
		var sh: Dictionary = sheet_for(dev)
		var st = sh.get("state")
		if st is Dictionary and st.get("shape") is Dictionary:
			return str(st.shape.get("key", ""))
	return ""

# The rings on this player's token while a spell lasts (core/srd_spells.gd auras: Spirit Guardians'
# spirits, Fire Shield's flames), for every screen, in a fight or not, as Wild Shape's shape: a line
# when they change, {k: "fx", fx: "aura", dev, auras: [{kind, name, feet, dt}]} ([] when they end).
var _aura_sent = null  # "character id:the rings" last said
var _aura_at := 0

func _aura_tick() -> void:
	if ch.is_empty() or is_dm_profile(ch):
		return
	# A guest says it once the host has let them in: said while still asking, the host never had it
	# (the user's test, 2026-12-21: Boston's Fire Shield on his phone, not on the DM's map).
	if role == "guest" and not status.begins_with("At "):
		return
	var now := Time.get_ticks_msec()
	if now - _aura_at < 500:
		return
	_aura_at = now
	var list: Array = load("res://core/srd_spells.gd").auras(ch)
	var sig := "%s:%s" % [str(ch.get("id", "")), JSON.stringify(list)]
	if _aura_sent != null and sig == str(_aura_sent):
		# The history cleared or trimmed while one's on: said again (the ring stays).
		if list.size() and not combat_log.any(func(x): return str(x.get("k", "")) == "fx" and str(x.get("dev", "")) == my_id() and x.has("auras")):
			log_put({"k": "fx", "fx": "aura", "dev": my_id(), "who": char_name(ch), "auras": list, "at": Time.get_unix_time_from_system()})
		return
	var first: bool = _aura_sent == null or str(_aura_sent).get_slice(":", 0) != str(ch.get("id", ""))
	_aura_sent = sig
	if first and list.is_empty() and auras_of(my_id()).is_empty():
		return  # nothing on, nor left on from before (another character, an earlier visit)
	log_put({"k": "fx", "fx": "aura", "dev": my_id(), "who": char_name(ch), "auras": list, "at": Time.get_unix_time_from_system()})

# The rings on a player's token: their newest line. [] when none.
func auras_of(dev: String) -> Array:
	if dev == "":
		return []
	for i in range(combat_log.size() - 1, -1, -1):
		var e: Dictionary = combat_log[i]
		if str(e.get("k", "")) == "fx" and str(e.get("dev", "")) == dev and e.get("auras") is Array:
			return e.auras
	return []

# The ring round a monster that keeps Spirit Guardians up (core/monster_zones.gd rings): the DM's device says it, the same
# line with "m:" and its token's id for dev, and side: whose it is ("foe" or "party"), so whom it slows.
var _mon_aura_at := 0
var _zone_turn := ""

func _mon_aura_tick() -> void:
	var now := Time.get_ticks_msec()
	if not is_dm() or as_dev != "" or role == "" or now - _mon_aura_at < 500:
		return
	_mon_aura_at = now
	if _zone_turn != _turn_key():  # who stands in one as the turn begins, whether the turn order shows here or not
		_zone_turn = _turn_key()
		if in_fight():
			TurnDue.rows(self)
	var ids := {}
	for tk in table_tokens():
		if tk is Dictionary and not U.dg(tk, "keeps").is_empty():
			ids[str(tk.get("id", ""))] = true
	for e in combat_log:
		if str(e.get("k", "")) == "fx" and e.get("auras") is Array and str(e.get("dev", "")).begins_with("m:"):
			ids[str(e.dev).substr(2)] = true
	for id in ids:
		var list := Zones.rings(self, str(id))
		if Zones.ring_sig(list) != Zones.ring_sig(auras_of("m:" + str(id))):
			log_put({"k": "fx", "fx": "aura", "dev": "m:" + str(id), "who": "", "auras": list, "at": Time.get_unix_time_from_system()})

func mon_auras(tk: Dictionary) -> Array:
	return auras_of("m:" + str(tk.get("id", ""))) if in_fight() and str(tk.get("owner", "")) == "" and not tk.get("me", false) else []

# This player in a foe's Spirit Guardians: half their speed there (both years), kept on their sheet as a Silence is
# (state.spirited, read by core/engine.gd _exhausted).
var _spirited_at := 0

func _spirited_tick() -> void:
	var now := Time.get_ticks_msec()
	if now - _spirited_at < 300 or ch.is_empty() or is_dm_profile(ch):
		return
	_spirited_at = now
	var on: bool = U.dg(ch, "state").get("spirited", false) == true
	if not on and (role == "" or not in_fight()):
		return
	var by := []
	for tk in table_tokens() if role != "" and map_here() else []:
		if tk is Dictionary and not tk.has("of") and (tk.get("me", false) or str(tk.get("owner", "")) == my_id()):
			by = spirits_on(tk).filter(func(d): return str(d).begins_with("m:"))
	if on == (by.size() > 0):
		return
	var st: Dictionary = load("res://core/play.gd")._state(ch)
	if on:
		st.erase("spirited")
	else:
		st["spirited"] = true
	_saved()
	if is_inside_tree():
		_tell_sheets(0)
	if role != "":
		say("cond", "You're out of the Spirit Guardians: your full speed again." if on else "You're in Spirit Guardians: your speed is halved there.", 6)

# ---------- this device's turn (the turn strip, ui/turn_ui.gd) ----------
# What the player has used this turn (the user's pick A, 2026-12-07: mockups/shots/app/
# turn-actions-options.png): attacks, the action, the bonus action, feet moved, from which square
# (for Reset). It starts again when their turn comes round; the reaction comes back then too.
# Every chip can be fixed by hand; the turn lock (act_block, below) stops what the turn doesn't allow.
signal turn_changed
var turn := {}
var reaction_used := false

# As a new turn of mine starts: I ended the last one in the air, and nothing has brought me down since.
func _still_up() -> bool:
	if ch.is_empty() or not str(turn.get("key", "")).begins_with(str(fight.get("id", "")) + ":") or not TurnDue.up(turn):
		return false
	var on: Array = load("res://core/play.gd").conditions(ch).map(func(n): return {"n": str(n)})
	return not TurnDue.aloft(ch, turn) or TurnDue.drops({"conds": on}, Edition.of(ch)).is_empty()

func _new_turn(key: String) -> Dictionary:
	return {"key": key, "attacks": 0, "action": false, "bonus": false, "moved": 0, "dash": 0, "surge": false, "from": _my_square(), "mode": "walk", "did": [], "up": _still_up()}

# The turn's record kept on the device: an app closed mid-turn (by Android, in another app; by hand) came back with every
# attack, the bonus action and all its feet unused (game night, 2027-01-01). Written within a quarter of a second of
# each change, read once as the app starts, and put back in that fight, for that character.
# What ends as your turn begins (the reaction, a Dodge) ends too when the turn came and went without this device: the
# app closed or asleep, the DM's Next (the review, the same day).
var _turn_kept := 0  # what was written last (its hash)
var _turn_rec = null  # what the file had as the app started (null: not read yet), until it's put back
var _turn_at := 0
var _reacted_at := 0  # how many of my turns in this fight had begun as the reaction was used

static func _turn_file() -> String:
	return _fight_file().get_base_dir().path_join("cc-test-turn.dat" if _fight_file().begins_with(OS.get_cache_dir()) else "turn.dat")

# How many of my turns in this fight have begun: the round, or one less while mine is still to come (the list is the turn
# order). 0 before the first, or when I'm not in it.
func _turns_begun() -> int:
	var me := Fight.index_of(fight, str(my_entry().get("id", "-")))
	var cur := Fight.index_of(fight, str(fight.get("cur", "")))
	return 0 if me < 0 or cur < 0 else maxi(0, int(fight.get("round", 0)) - int(me > cur))

func _turn_tick(now: int) -> void:
	if as_dev != "" or now - _turn_at < 250:
		return
	_turn_at = now
	if not in_fight():
		return
	if _turn_found() or _turn_missed():
		turn_changed.emit()
	_turn_keep()

# My turn came and went with this device away: what ends as it begins is over. True when something was.
func _turn_missed() -> bool:
	if is_my_turn() or my_entry().is_empty():
		return false
	var n := _turns_begun()
	var out := false
	if _mine_here() and int(str(turn.key).get_slice(":", 1)) < n:
		turn = _new_turn("%s:%d" % [str(fight.get("id", "")), n])  # (it began, and nothing was done in it)
		out = true
	if reaction_spent() and _reacted_at < n:
		reaction_used = false
		out = true
	return out

# The turn in memory is one of this fight's.
func _mine_here() -> bool:
	return str(turn.get("key", "")).begins_with(str(fight.get("id", "")) + ":")

func _turn_keep() -> void:
	if as_dev != "" or not in_fight() or not (_mine_here() or reaction_spent()):
		return
	var had := {"ch": str(ch.get("id", "")), "fight": str(fight.get("id", "")), "turn": turn if _mine_here() else {}, "reaction": reaction_spent(), "reacted_at": _reacted_at}
	var h := had.hash()
	if h == _turn_kept:
		return
	_turn_kept = h
	var file := _turn_file()
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var fa := FileAccess.open(file + ".new", FileAccess.WRITE)
	if fa == null:
		return
	fa.store_var(had)
	fa.close()
	DirAccess.rename_absolute(file + ".new", file)  # whole or not at all

# True when this put it back. Another fight running (the party split): it waits for its own.
func _turn_found() -> bool:
	if _turn_rec == null:
		var fa := FileAccess.open(_turn_file(), FileAccess.READ) if as_dev == "" else null
		var got = fa.get_var() if fa != null and fa.get_length() >= 8 else null
		_turn_rec = got if got is Dictionary and got.get("turn") is Dictionary and (got.turn.is_empty() or got.turn.has_all(["key", "attacks", "action", "bonus", "moved", "dash", "from", "did"])) else {}
	if _turn_rec.is_empty() or not in_fight() or str(_turn_rec.get("fight", "-")) != str(fight.get("id", "")) or str(_turn_rec.get("ch", "-")) != str(ch.get("id", "")) or my_entry().is_empty():
		return false
	var had: Dictionary = _turn_rec
	_turn_rec = {}
	if _mine_here() or reaction_spent():
		return false  # played on already
	turn = had.turn
	if had.get("reaction", false) == true:
		reaction_used = true
		_react_fight = str(fight.get("id", ""))
		_reacted_at = int(had.get("reacted_at", 0))
	_turn_missed()
	return true

func my_turn() -> Dictionary:
	if not is_my_turn():
		return {}
	if as_dev == "":
		_turn_found()
	var key := "%s:%d" % [str(fight.get("id", "")), int(fight.get("round", 0))]
	if str(turn.get("key", "")) != key:
		# Your last turn's key is kept on the character too: after the app restarts between turns the
		# turn here starts empty (Codex's review, 2026-12-17: Reckless Attack then stayed on).
		var st_was: String = str(ch.state.get("turnAt", "")) if ch.get("state") is Dictionary else ""
		var had_turn := str(turn.get("key", "")).begins_with(str(fight.get("id", "")) + ":") \
			or (st_was.begins_with(str(fight.get("id", "")) + ":") and st_was != key)
		if ch.get("state") is Dictionary and st_was != key:
			ch.state["turnAt"] = key
			_saved()
		turn = _new_turn(key)
		reaction_used = false
		_steed_dodge_tick()  # its Dodge: "until the start of your next turn"
		# A readied spell that wasn't used: held "up to the start of your next turn".
		var P = load("res://core/play.gd")
		var unused: String = P.held_spell(ch)
		if unused != "":
			P.end_concentration(ch)
			_saved()
			say("turn", "%s, readied, wasn't used: it's gone." % unused, 5.0)
		if ch.get("state") is Dictionary and ch.state.has("displacedOff"):
			ch.state.erase("displacedOff")  # your turn: a Cloak of Displacement works again
			_saved()
		if ch.get("state") is Dictionary and ch.state.has("smiteAura"):
			ch.state.erase("smiteAura")  # Smite of Protection, "until the start of your next turn"
			_saved()
		# Reckless Attack lasts until the start of your next turn (both years; Duet's paladin check,
		# 2026-12-17: it stayed on all fight). Switched on before your first turn of the fight: kept.
		# Off now, and the turn bar asks whether again this turn (ui/turn_ui.gd; the user's idea: "Continue
		# or Drop Reckless Attack?"; it's decided at your first attack each turn, SRD 5.1 and 5.2).
		var Fx = load("res://core/effects.gd")
		if had_turn and Fx.is_on(ch, "Reckless Attack"):
			Fx.set_on(ch, "Reckless Attack", false)
			turn["reckless_ask"] = true
			_saved()
	# Gaseous Form: flying is all it does, from the moment it's on, and it walks again once it's over.
	if load("res://core/item_play.gd").cloud(ch):
		if str(turn.get("mode", "walk")) != "fly":
			turn.merge({"mode": "fly", "cloud": true}, true)
	elif turn.get("cloud", false) == true:
		turn["mode"] = "walk"
		turn.erase("cloud")
	return turn

# Forceful Blow's walk (2024's Brutal Strike): "move up to half your Speed straight toward the target without
# provoking Opportunity Attacks", on top of the turn's movement (ui/turn_ui.gd move_left). True while it lasts.
func free_walk() -> bool:
	return free_walk_ft() > 0

# How many of its feet are left.
func free_walk_ft() -> int:
	if off_walk_ft() > 0:
		return off_walk_ft()
	var tu := my_turn()
	return maxi(0, int(tu.get("free_at", 0)) + int(tu.free_ft) - int(tu.get("moved", 0))) if int(tu.get("free_ft", 0)) > 0 else 0

# This player's reaction spent (on) or given back by hand (the Reaction tile): here, and in the fight
# for every map (the DM's stops striping this player's reach on a monster's turn).
func use_reaction(on: bool) -> void:
	reaction_used = on
	_react_fight = str(fight.get("id", "")) if fight is Dictionary else ""
	_reacted_at = _turns_begun() if fight is Dictionary else 0
	if on and is_inside_tree() and as_dev == "":
		load("res://ui/hit_card.gd").ally_off(get_tree())  # nothing left to react with
	turn_changed.emit()
	var e := my_entry()
	if in_fight() and not e.is_empty():
		fight_op({"op": "reacted", "id": str(e.id), "on": on})

# Spent in this fight, since your turn (not left over from the last fight: reaction_used is only
# cleared at your turn; the review, 2026-12-17).
var _react_fight := ""
# This device's player is surprised by 2014's rule, and their first turn isn't over (core/fight.gd).
func surprised() -> bool:
	return in_fight() and Fight.cant_yet(my_entry())

# 2014's Feral Instinct (barbarian 7): "if you are surprised at the beginning of combat and aren't
# incapacitated, you can act normally on your first turn, but only if you enter your rage before doing
# anything else on that turn". "": not theirs; "rage": they have to rage first; "on": raging, already before
# the fight too: they act normally (the user's pick of the two readings, 2026-12-23: don't change it).
func feral_instinct() -> String:
	if not (ch is Dictionary) or ch.is_empty() or Edition.is_2024(ch):
		return ""
	var Fx = load("res://core/effects.gd")
	if not (Fx.has_feature(ch, "Feral Instinct") or Fx.class_level(ch, "Barbarian") >= 7):
		return ""
	return "on" if Fx.is_on(ch, "Rage") else "rage"

# Surprised, so this first turn only passes: not once a barbarian rages (feral_instinct).
func turn_lost() -> bool:
	return surprised() and is_my_turn() and feral_instinct() != "on"

func reaction_spent() -> bool:
	return reaction_used and in_fight() and _react_fight == str(fight.get("id", ""))

# The Ready action (SRD 5.1 p. 93, 5.2 glossary): "lets you act using your reaction before the start of your next
# turn". Off your turn with Ready in your last one and the reaction unspent: one attack ("Extra Attack" is for your
# own turn, both years) or one spell cast with an action (act_block, ui/sheet.gd rail_attack and _cast). a: the attack
# tapped: a readied Eldritch Blast's other beams come after its first one spent the reaction (turn.ready_more).
# turn.ready: what for (ui/turn_ui.gd _ready_list): "attack", "spell" (held already: ui/sheet.gd ready_spell), "move"
# (ready_walk_ft) or "other".
func readied(a := {}) -> bool:
	return _ready_open() and str(turn.get("ready", "")) != "move" and (not reaction_used or _ready_beam(a))

# The Slow spell and its like (core/lasting.gd): no reactions, a readied attack, spell or move among them. "" for none.
func no_reacts() -> String:
	return Lasting.no_react(load("res://core/play.gd").conditions(ch)) if ch is Dictionary and not ch.is_empty() else ""

# Ready in your last turn, and your next one hasn't started.
func _ready_open() -> bool:
	return _ready_kept() and no_reacts() == ""

func _ready_kept() -> bool:
	if not in_fight() or is_my_turn() or my_entry().is_empty() or not (turn.get("did") is Array) or "Ready" not in turn.did:
		return false
	var key := str(turn.get("key", "")).rsplit(":", true, 1)
	return key.size() >= 2 and key[0] == str(fight.get("id", "")) and int(fight.get("round", 0)) - int(key[1]) in [0, 1]

# A walk of my own off my turn that nothing gets an opportunity attack for (2024's Remarkable Athlete, after a critical hit with
# an opportunity attack: ui/sheet.gd _walk_ask): {ft (what's left), when (_turn_key: gone when the turn moves on)}.
var off_walk := {}

func off_walk_ft() -> int:
	if not in_fight() or is_my_turn() or str(off_walk.get("when", "")) != _turn_key() or load("res://core/play.gd").speed_zero(ch) != "":
		return 0
	return int(off_walk.ft)

# "you choose to move up to your speed in response": the feet of a readied move that are left (turn.ready_ft). Its
# first step is the reaction.
func ready_walk_ft() -> int:
	if off_walk_ft() > 0:
		return off_walk_ft()
	if str(turn.get("ready", "")) != "move" or not _ready_open() or (reaction_used and turn.get("ready_went", false) != true) or not (ch is Dictionary) or ch.is_empty():
		return 0
	var P = load("res://core/play.gd")
	return 0 if P.speed_zero(ch) != "" or P.cant_act(ch) != "" else int(turn.get("ready_ft", 0))

# It walks ft feet of it to that square, rough_ft of them on rough ground; false: more than is left.
func ready_walk(ft: int, at: Vector2i, rough_ft := 0) -> bool:
	var cost := (ft - rough_ft) * step_cost(at) + rough_ft * step_cost(at, true)
	if cost > ready_walk_ft():
		return false
	if off_walk_ft() > 0:
		off_walk.ft = off_walk_ft() - cost
		_jumped_until = Time.get_ticks_msec() + 2000
		turn_changed.emit()
		return true  # (no reaction: it comes with the hit)
	turn["ready_ft"] = ready_walk_ft() - cost
	_jumped_until = Time.get_ticks_msec() + 2000  # off your turn: the host lets it through, as a teleport (move_mine)
	if turn.get("ready_went", false) != true:
		turn["ready_went"] = true
		use_reaction(true)
	turn_changed.emit()
	return true

# Something readied to aim: not taken yet, or a beam of it still to come.
func ready_aims() -> bool:
	return readied() or (turn.get("ready_more") is Dictionary and readied({"name": str(turn.ready_more.name)}))

func _ready_beam(a: Dictionary) -> bool:
	var m = turn.get("ready_more")
	return m is Dictionary and int(m.left) > 0 and str(m.name) == str(a.get("name", "-"))

# It's taken: the reaction (n: how many beams it has, the others still to come).
func ready_use(a := {}, n := 0) -> void:
	if reaction_used and _ready_beam(a):
		turn.ready_more.left = int(turn.ready_more.left) - 1
		turn_changed.emit()
		return
	turn["ready_more"] = {"name": str(a.get("name", "")), "left": maxi(0, n - 1), "of": n}
	use_reaction(true)

# Not made after all (its to-hit closed with no number): the reaction back, or the beam.
func ready_back() -> void:
	var m = turn.get("ready_more")
	if m is Dictionary and int(m.left) + 1 < int(m.of):
		m.left = int(m.left) + 1
		turn_changed.emit()
		return
	turn.erase("ready_more")
	use_reaction(false)

# Whether this player Dodged (the action, or Patient Defense's) and their next turn hasn't come yet.
# "Not used after all" takes the Dodge out of the turn's list, and with it this.
func dodging() -> bool:
	var key := str(turn.get("key", ""))
	if not in_fight() or key == "" or not key.begins_with(str(fight.get("id", "")) + ":"):
		return false
	if not load("res://core/bonus.gd").did(turn.get("did", []), "Dodge"):
		return false
	# Lost while you're Incapacitated or your speed is 0 (SRD 5.1 and 5.2): Paralyzed, Stunned,
	# Grappled, down at 0 HP (Duet's six-area check, 2026-12-17: a paralyzed dodger cancelled the
	# attacker's advantage).
	var Play = load("res://core/play.gd")
	if Play.cant_act(ch) != "" or Play.speed_zero(ch) != "" or Play.death_state(ch) != "":
		return false
	# Until the start of your next turn.
	return not (is_my_turn() and "%s:%d" % [str(fight.get("id", "")), int(fight.get("round", 0))] != key)

# What the fight gives this player's saving throw of ab, as core/play.gd d20_effects takes it (more): Dodge, "you make
# Dexterity saving throws with advantage" (SRD 5.1 and 5.2). h: the save asked, for what counts against poison only.
func save_more(ab: String, h := {}) -> Dictionary:
	var adv: Array = (["Dodge"] if ab == "dex" and dodging() else []) + (load("res://core/play.gd").poison_adv(ch, ab, h) if not h.is_empty() else [])
	var bard := charmer(h, 14) if not h.is_empty() else {}
	if bard.size():
		adv.append("Countercharm" if str(bard.name) == "Your" else "%s's Countercharm" % str(bard.name))
	if str(h.get("adv", "")) != "":  # the spell's own words give it: "You took damage" (Hideous Laughter)
		adv.append(str(h.adv).left(60))
	var out := {"adv": adv} if adv.size() else {}
	if h.get("heavy", false) == true:
		out["dis"] = ["Heightened Spell"]  # a sorcerer's Metamagic (core/metamagic.gd)
	if h.get("sight", false) == true:
		out["dis"] = out.get("dis", []) + ["%s is in sight" % str(h.get("from", "It"))]
	var by := table_token(str(h.get("from_id", "")))
	var curse: String = load("res://core/item_rules.gd").demon_curse(ch, Monsters.of(by if by.size() else h))  # (h has its art)
	if curse != "":
		out["dis"] = out.get("dis", []) + [curse]
	return out

# ---------- a bard's Countercharm (SRD 5.1 p. 13, 5.2 p. 33) ----------
# 2014: an action, "a performance that lasts until the end of your next turn", and friends within 30 ft who hear it have
# advantage on saves against Charmed and Frightened (state.charming: the turn it began in). 2024: a reaction as one of
# them failed such a save, the whole save again with advantage: asked on the saver's card (ui/again.gd), the bard's player
# saying yes at the table, as for Alert's swap. Each phone tells the others with its frame (_me_now "charm").

# What this bard has for their friends now: 14 (performing), 24 (a reaction can be taken), 0.
func my_charm() -> int:
	if ch.is_empty() or is_dm_profile(ch) or not Eff.has_feature(ch, "Countercharm"):
		return 0
	var out: bool = load("res://core/play.gd").cant_act(ch) != "" or my_down() != "" or (U.dg(ch, "state").get("hushed", false) == true and not Edition.is_2024(ch))
	if Edition.is_2024(ch):
		return 0 if out else 24
	var key := str(U.dg(ch, "state").get("charming", ""))
	if key == "":
		return 0
	if out:
		ch.state.erase("charming")  # "The performance ends early if you are incapacitated or silenced"
		_saved()
		return 0
	var next := "%s/%d/%s" % [key.get_slice("/", 0), int(key.get_slice("/", 1)) + 1, key.get_slice("/", 2)]
	var where := _turn_fight(key)
	return 14 if where == "waits" or (where == "here" and not _turn_past(next)) else 0

# The performance begun, this turn's action (on false: not used after all).
func charm_on(on: bool) -> void:
	if on:
		load("res://core/play.gd")._state(ch)["charming"] = _turn_key()
	else:
		U.dg(ch, "state").erase("charming")
	_saved()
	_me_check_at = 0  # the others know at once

# The bard whose Countercharm helps this save (h, take_hit's), you too: {dev, name}, {} for none. kind: 14 or 24.
func charmer(h: Dictionary, kind: int) -> Dictionary:
	var conds: Array = Array(str(h.get("cond_fail", "")).split(", ", false)) + U.ag(U.dg(h, "rider"), "conds") + U.ag(_again_of(str(h.get("again_of", ""))), "conds")
	if role == "" or not ("Charmed" in conds or "Frightened" in conds) or (kind == 14 and load("res://core/play.gd").has_condition(ch, "Deafened")):
		return {}
	var me: Dictionary = load("res://ui/table_map.gd").my_token(self)
	for pl in players():
		var dev := str(pl.get("id", "")) if pl is Dictionary else ""
		var own := dev == my_id()
		if dev == "" or pl.get("away", false) or (my_charm() if own else int(U.num(pl.get("charm")))) != kind:
			continue
		if own and kind == 24 and (reaction_spent() or surprised()):
			continue
		if not own:
			if kind == 24 and in_fight() and (fight.list as Array).any(func(e): return str(e.get("dev", "")) == dev and (e.get("reacted", false) == true or Fight.cant_yet(e))):
				continue
			var it: Array = table_tokens().filter(func(tk): return tk is Dictionary and str(tk.get("owner", "")) == dev)
			if it.size() and not me.is_empty() and load("res://ui/target_pick.gd").gap(me, it[0]) * grid_feet() > 30:
				continue  # (no map, or one of them not on it: the table's eye)
		return {"dev": dev, "name": "Your" if own else str(pl.get("name", "A bard")).left(40)}
	return {}

# A friend rolled that save again: the bard's reaction, on the bard's own device.
func charm_used(dev: String, what: String) -> void:
	if dev == my_id():
		use_reaction(true)
	else:
		_route(dev, {"t": "charm", "who": char_name(ch), "what": what})

# What "Not used after all" gives back (ui/turn_ui.gd _bonus_undo): the bonus action's, or the action's (undo.turn "action").
# The action's gives back every action of the turn (Action Surge), so what the one before spent is kept under it.
func undo_keep(undo: Dictionary) -> void:
	var tu := my_turn()
	if tu.is_empty():
		return
	var act: bool = str(undo.get("turn", "")) == "action"
	var had = tu.get("act_undo")
	if act and had is Dictionary and not is_same(had, undo) and not undo.has("before"):
		undo["before"] = had
	tu["act_undo" if act else "bonus_undo"] = undo

# A step of the turn: "attack", "action" (what: Dash, Dodge…), "bonus", "reaction", "surge".
func turn_use(kind: String, what := "") -> void:
	if kind == "reaction":
		use_reaction(true)
		return
	var tu := my_turn()
	if tu.is_empty():
		if kind == "attack" and readied():  # off your turn, with what you readied: your reaction (a review, 2026-12-25: a 2024 flask was free)
			ready_use()
		return
	match kind:
		"attack":
			tu.attacks = int(tu.attacks) + 1
			# Any attack this turn keeps a Rage going, marked only too ("Just mark one (rolled at the
			# table)": real dice).
			if ch is Dictionary and not ch.is_empty():
				Eff.rage_kept(ch, "attack", true)
		"action":
			tu.acts = other_acts(tu) + 1  # with Action Surge, a second one (attack_acts); before the flag, which other_acts reads
			tu.action = true
			if what == "Dash":
				tu.dash = int(tu.dash) + 1
		"bonus":
			tu.bonus = true
			# A new bonus action: "Not used after all" is about this one, not an earlier one's uses or
			# healing (an undoable one keeps its own after this, ui/turn_ui.gd _bonus_undo_keep).
			tu.erase("bonus_undo")
			if what == "Dash":
				tu.dash = int(tu.dash) + 1
		"surge":
			tu.surge = true
	if what != "":
		tu.did.append(what)
	turn_changed.emit()

# A swing of the Attack action whose weapon the app saw (the sheet's attack roll, a Grapple or Shove,
# a thrown flask), for the off-hand attack's reminder (ui/turn_ui.gd _bonus_opts). Duet's SRD night
# list, 2026-12-21, #1: a Longsword swing, then the off-hand attack with a Dagger, went without a word.
# SRD 5.1 Two-Weapon Fighting: "When you take the Attack action and attack with a light melee weapon";
# SRD 5.2's Light property: "When you take the Attack action on your turn and attack with a Light
# weapon". The turn keeps known_swings (those seen), light_swung (one was with such a weapon) and light_with (which
# one, by its item; "" once two were: the extra attack is with "a different" one, both years); a
# swing only marked (rolled at the table) isn't seen, so it says nothing either way.
func swung(a: Dictionary) -> void:
	var tu := my_turn()
	if tu.is_empty():
		return
	tu.known_swings = int(tu.get("known_swings", 0)) + 1
	if light_weapon(a, Edition.of(ch) if ch is Dictionary and not ch.is_empty() else "2014"):
		var it := str(a.get("item", ""))
		tu.light_with = it if not tu.get("light_swung", false) or str(tu.get("light_with", "")) == it else ""
		tu.light_swung = true
	# Martial Arts' bonus strike, SRD 5.1: "when you use the Attack action with an unarmed strike or a
	# monk weapon" (Duet's morning look, 2026-12-22, #5: a longbow opened it). 2014's Grapple and Shove
	# are special melee attacks, not unarmed strikes.
	if str(a.get("kind", "")) == "unarmed" or a.get("monk", false) == true:
		tu.monk_swung = true

# A weapon that starts the off-hand attack: 2014 a light melee one (core/engine.gd "offhand": a
# thrown Dagger too), 2024 any Light one (core/engine.gd "light").
static func light_weapon(a: Dictionary, ed: String) -> bool:
	if str(a.get("kind", "")) != "weapon":
		return false
	return a.get("light", false) == true if ed == "2024" else a.has("offhand")

# A spell cast on my turn, for the one-spell rules (core/fight.gd spell_info; slot: a slot was spent). Its id, for
# spell_uncast ("" off your turn).
func spell_cast(info: Dictionary) -> String:
	var tu := my_turn()
	if tu.is_empty():
		return ""
	if not (tu.get("spells") is Array):
		tu["spells"] = []
	var id: String = new_id()
	tu.spells.append(info.merged({"id": id}, true))
	return id

# Not cast after all (its to-hit closed, the DM's Undo of its heal): the turn's other spells don't count it (Duet's night
# list, 2026-12-29: "A spell slot is spent this turn already" after a Cancel).
func spell_uncast(id: String) -> void:
	if id != "" and turn.get("spells") is Array:
		turn["spells"] = (turn.spells as Array).filter(func(x): return not (x is Dictionary and str(x.get("id", "")) == id))

# What a square costs this player: crawling while Prone, climbing or swimming, and whoever they drag along
# (core/reminders.gd step_cost). at: the square they go to. rough: onto rough ground.
func step_cost(at := Vector2i(-1, -1), rough := false) -> int:
	return Reminders.step_cost(self, my_entry(), not ch.is_empty() and (load("res://core/play.gd").has_condition(ch, "Prone") or climbs()), at, rough)

# "While climbing or swimming, each foot of movement costs 1 extra foot, unless a creature has a climbing or swimming
# speed" (both years): Climb or Swim picked this turn (ui/turn_ui.gd _move_tile; a move readied in it too), without that speed.
# m: that one instead.
func climbs(m := "") -> bool:
	m = m if m != "" else str((my_turn() if is_my_turn() else turn if ready_walk_ft() > 0 else {}).get("mode", "walk"))
	if m == "climb" and Edition.of(ch) == "2014" and Eff.has_feature(ch, "Second-Story Work"):
		return false  # 2014's Thief: "climbing no longer costs you extra movement" (2024's is a speed: core/maker.gd)
	return m in ["climb", "swim"] and int(Fight.turn_kit(ch, load("res://core/engine.gd").compute(ch)).get(m, 0)) <= 0

# Flying now, over the ground and whoever's on it: Fly picked this turn (a move readied in it too), or outside a fight the
# faster of the two (free_speed). kit: core/fight.gd turn_kit's speeds.
func flying(kit: Dictionary) -> bool:
	if ch.is_empty() or load("res://core/play.gd").has_condition(ch, "Prone"):
		return false
	if is_my_turn():
		return str(my_turn().get("mode", "walk")) == "fly"
	if ready_walk_ft() > 0:
		return str(turn.get("mode", "walk")) == "fly"
	return int(kit.get("fly", 0)) > 0 and int(kit.fly) >= int(kit.get("walk", 30))

# rough: how many of the squares are rough ground (core/walls.gd walk).
func turn_moved(squares: int, feet: int, at := Vector2i(-1, -1), rough := 0) -> void:
	var tu := my_turn()
	if tu.is_empty():
		return
	var went: int = ((squares - rough) * step_cost(at) + (rough * step_cost(at, true) if rough > 0 else 0)) * feet
	var Steed = load("res://core/steed.gd")
	if Steed.riding(ch):  # its feet, not yours
		Steed.part(tu).moved = Steed.moved(tu) + went
	else:
		tu.moved = int(tu.moved) + went
	turn_changed.emit()

# My token's square on the shared map now, [c, r], or [] (no map: a sheet-only player).
func _my_square() -> Array:
	for r in ch.get("maps", []):
		if r is Dictionary and (shared_file == "" or MP.map_file(r) == shared_file):
			for tk in r.get("tokens", []):
				if tk is Dictionary and tk.get("me", false):
					return [int(tk.c), int(tk.r)]
	return []

# End turn: what the player did goes in the history, and the next one's turn starts.
func end_my_turn(summary: String) -> void:
	if is_my_turn():
		fight_op({"op": "next", "said": summary}.merged({"fly": true} if TurnDue.up(my_turn()) else {}))

# The DM (or a condition wearing off) changed this player's condition: on their sheet too.
# secs: how long, for one with a clock of its own (2014's lamia).
func _fight_cond_in(n: String, on: bool, undo := false, why := "", secs := 0) -> void:
	if ch.is_empty() or is_dm_profile(ch) or n == "":
		return
	var Play = load("res://core/play.gd")
	if Play.has_condition(ch, n) == on:
		return
	var imm: String = Play.immune_to(ch, n) if on else ""
	if imm != "":
		_conds_sent = ""  # tell the fight again: the DM's token drops it
		say("cond", "The DM put %s on you: you're immune (%s)." % [n, imm], 6)
		return
	var raged: bool = Eff.is_on(ch, "Rage")
	Play.set_condition(ch, n, on, undo)
	if on and secs > 0:
		load("res://core/item_play.gd").cond_for(ch, n, secs, why if why != "" else "the DM", str(my_fight().get("id", "")), int(my_fight().get("round", 0)))
	_conds_at = 0  # the next tick says it in its own format (not an echo a second later)
	_saved()
	_tell_sheets(0)
	var rage_off := " Your Rage ends." if raged and not Eff.is_on(ch, "Rage") else ""
	# (Put on by hand, so the app can't tell whether it was magic.)
	var frees: String = load("res://core/item_play.gd").free_of(ch) if on and why == "" and n in load("res://core/item_play.gd").FREES else ""
	if frees != "":
		rage_off += " If it was magic, tell the DM: your %s stops that." % frees
	say("cond", ((("%s: you're %s." % [why, n]) if why != "" else "The DM put %s on you." % n) if on else ("%s is off now." % n)) + rage_off, 4 if rage_off == "" else 8)

# A token's id on a table, so the DM's changes find the same token on the host.
static func new_id() -> String:
	return Crypto.new().generate_random_bytes(4).hex_encode()

func dm_device() -> String:
	if role == "guest":
		return _dm
	return dm if dm != "" else my_id()

# Whether this device is the DM: off a table everyone runs their own map.
func is_dm() -> bool:
	return role == "" or dm_device() == my_id()

# Host: make a player at the table the DM (their device id; the host's own = back to the host).
func make_dm(device: String) -> void:
	if role != "host":
		return
	house_rule("use")  # read, before the DM changes
	var was_dm := dm_device()
	dm = "" if device == my_id() else device
	_save_last_dm(device)
	# Each DM's own house rules, set the last time they ran a table here.
	var theirs := _house_saved(device, true)
	var own_rules := not theirs.is_empty() and HOUSE_DEFAULT.keys().any(func(k): return str(theirs.get(k, HOUSE_DEFAULT[k])) != house_rule(k))
	if own_rules:
		house = theirs
		Monsters.dm_year = house_rule("rules")
		_sync_edition()
	var who := char_name(ch)
	for pl in players():
		if str(pl.get("id", "")) == device:
			who = str(pl.name)
	var own_sw := was_dm != device and _switches_on(true)  # Turns, Speed…: as they left them (back at the table, nothing's touched)
	_send_players()
	_all_sheets_to_dm()  # after the list that tells them they are the DM
	var own := (["house rules"] if own_rules else []) + (["switches"] if own_sw else [])
	say("back", "%s is the DM now%s." % [who, ", with their own " + " and ".join(own) if own.size() else ""], 4)
	_start_send()
	changed.emit()
	map_changed.emit()

# The play history, written as it happens while hosting or as the DM (core/play_history.gd).
var history: Node

func _ready() -> void:
	if as_dev != "":
		fight_changed.connect(_buzz_turn)  # a test player's turn starts and ends (Rage's clock, Shield); nothing is kept
		return
	history = load("res://core/play_history.gd").new()
	history.name = "History"
	add_child(history)
	var faces: Node = load("res://core/faces.gd").new()  # the players' pictures, kept here
	faces.name = "Faces"
	add_child(faces)
	fight_changed.connect(_buzz_turn)
	# The host's fight kept on its storage as it changes (_fight_save).
	fight_changed.connect(_fight_save_soon)
	combat_changed.connect(_fight_save_soon)
	walk_changed.connect(_fight_save_soon)

# The phone buzzes when its player's turn comes, and lightly when they're next (core/buzz.gd), once
# for each turn.
var _buzzed := ""

func _buzz_turn() -> void:
	_dm_turn_told()
	_init_turns()
	_rage_turns()
	_again_turns()
	_nimbus_turn()
	if str(opp_walk.get("key", "")) != _turn_key():
		load("res://core/opp.gd").over(self)
	var guard := str(ch.state.get("hunterTurn", "")) if ch.get("state") is Dictionary else ""
	if ch.get("state") is Dictionary and ch.state.has("hunterGuard") and guard != _turn_key() and (_turn_fight(guard) != "here" or _turn_past(guard)):
		ch.state.erase("hunterGuard")  # Superior Hunter's Defense: to the end of that turn (core/effects.gd resists)
		ch.state.erase("hunterTurn")
		_saved()
		if is_inside_tree():
			_tell_sheets(0)
	_leth_turns()
	_grow_turns()
	_spirit_turns()
	_clock_tick()  # this player's turn: a minute that's up ends as it starts
	var me := my_entry()
	if not in_fight() and _turn_saves.size():
		_turn_saves = []  # the fight ended before their turn came
	if not in_fight() and _zones.size():
		_zones = []
	if not in_fight() or is_dm() or me.is_empty() or int(fight.get("round", 0)) <= 0 or _turn_key() == _buzzed:
		return
	if is_my_turn():
		_buzzed = _turn_key()
		_turn_ms = Time.get_ticks_msec()
		# Heroism on you: temporary hit points at the start of your turn (core/item_play.gd).
		var tt: int = load("res://core/item_play.gd").turn_temp(ch)
		var tt_from: String = load("res://core/item_play.gd").turn_temp_from(ch)
		# Regenerate on you: 1 hit point back (core/item_play.gd turn_heal).
		var grew: int = load("res://core/item_play.gd").turn_heal(ch, _turn_key())
		if grew > 0:
			say("turn_heal", "Regenerate: %d hit point back." % grew, 5.0)
		# Shield's +5 AC ends as your turn starts (core/item_play.gd turn_start).
		var ended: Array = load("res://core/item_play.gd").turn_start(ch)
		# Innate Sorcery's minute is up (core/effects.gd prune).
		var over: Array = Eff.prune(ch, str(fight.get("id", "")), int(fight.get("round", 0)), true)
		if over.size():
			say("buff", "%s ends: its time is up." % " and ".join(over), 6.0)
		# A Champion's Survivor and Heroic Warrior (core/class_play.gd turn_start).
		var got: Array = load("res://core/class_play.gd").turn_start(ch, _turn_key()) if ch is Dictionary else []
		if got.size():
			say("turn_start", ". ".join(got) + ".", 6.0)
		var up := _lifted()
		if (tt > 0 and load("res://core/play.gd").give_temp(ch, tt, tt_from)) or ended.size() or over.size() or got.size() or grew > 0 or up:
			_saved()
			if is_inside_tree():
				_tell_sheets(0)
		_called_ms = _turn_ms
		_buzz("turn")
		_sound("turn")
		_on_screen(me, "%s, round %d" % [char_name(ch), int(fight.get("round", 1))])
		_turn_saves_go()
		return
	var after: Dictionary = fight.duplicate(true)
	Fight.next(after, _down_ids())
	if str(after.get("cur", "")) == str(me.id):
		_buzzed = _turn_key()
		_buzz("next")

# 2024's Aura of Life: "If an ally with 0 Hit Points starts its turn in the aura, that ally regains 1 Hit Point"
# (SRD 5.2): not one its caster's token is more than 30 ft from.
func _lifted() -> bool:
	var Play = load("res://core/play.gd")
	if int(load("res://core/engine.gd").compute(ch).hitPoints.current) > 0 or Play.heal_blocked(ch) != "":
		return false
	var toks := table_tokens().filter(func(x): return x is Dictionary and not x.has("of"))
	var mine: Array = toks.filter(func(x): return x.get("me", false) or str(x.get("owner", "")) == my_id())
	for r in load("res://core/item_play.gd").lifts(ch):
		var by: Array = toks.filter(func(x): return str(r.get("from", "")) != "" and str(x.get("owner", "")) == str(r.from))
		if mine.size() and by.size() and load("res://ui/target_pick.gd").gap(mine[0], by[0]) * grid_feet() > 30:
			continue
		Play.heal(ch, 1)
		say("turn_start", "%s's %s: you're up with 1 hit point." % [str(r.get("by", "")) if str(r.get("by", "")) != "" else "A friend", str(r.name)], 6.0)
		return true
	return false

# Rage's clock (core/effects.gd rage_turn_start, rage_turn_end; Duet's night list, 2026-12-20): told
# as this player's turns start and end. The DM going to another room's fight (the party split) isn't
# the end of the turn: it waits with that fight. A fight that's over ends Rage itself (end_of_fight).
var _rage_key := ""  # this player's turn under way ("" none)

# The fight of a turn's key (_turn_key), against the one running now: "here", "waits" (another fight runs
# now and that one is held, the turn with it) or "over" (no fight now, or a new one and that one's gone:
# the clocks below waited for it for good; the review of 2026-12-23).
func _turn_fight(key: String) -> String:
	var id := key.get_slice("/", 0)
	if not in_fight():
		return "over"
	if str(fight.get("id", "")) == id:
		return "here"
	return "waits" if _busy_fight_ids().has(id) else "over"

# That turn is behind the fight now: a later round, or further down the order as it is now (someone above
# taken out moves every place). Not when the DM's Undo of a Next went back before it.
func _turn_past(key: String) -> bool:
	var F = load("res://core/fight.gd")
	var rnd := int(fight.get("round", 0))
	var was := int(key.get_slice("/", 1))
	if rnd != was:
		return rnd > was
	return F.index_of(fight, str(fight.get("cur", ""))) > F.index_of(fight, key.get_slice("/", 2))

# What comes back as this player rolls initiative (core/play.gd at_initiative), once a fight.
func _init_turns() -> void:
	if not (ch is Dictionary) or ch.is_empty() or is_dm_profile(ch) or not in_fight() or my_entry().get("init") == null:
		return
	var Play = load("res://core/play.gd")
	var st: Dictionary = Play._state(ch)
	var id := str(fight.get("id", ""))
	if str(st.get("initFor", "")) == id:
		return
	st["initFor"] = id
	if not _cloak_by.any(func(k): return str(U.dg(_hits, k).get("f", "")) == id):
		st.erase("displacedOff")  # hurt before this fight (a trap), not in it: a Cloak of Displacement works again
	var said: Array = Play.at_initiative(ch)
	_saved()
	if not load("res://core/class_play.gd").metabolism(ch).is_empty():
		said.append("Uncanny Metabolism: all your Focus Points and some hit points, if you want them now (the turn's Action list, or its counter)")
	if said.size():
		if is_inside_tree():
			_tell_sheets(0)
		say("init_back", ". ".join(said), 12)

func _rage_turns() -> void:
	if not (ch is Dictionary) or ch.is_empty() or is_dm_profile(ch) or not Eff.has_feature(ch, "Rage"):
		return
	var mine := _turn_key() if is_my_turn() else ""
	if mine == _rage_key:
		return
	var said := ""
	if _rage_key != "":
		var wf := _turn_fight(_rage_key)
		if wf == "waits":
			return  # another fight runs now: yours waits, your turn with it
		if wf == "here" and not _turn_past(_rage_key):
			return  # the DM's ‹ Back, to before it: it hasn't ended, and goes on when the order comes to it again
		if wf == "here":
			said = Eff.rage_turn_end(ch, _rage_key)
	_rage_key = mine
	if mine != "":
		var s2: String = Eff.rage_turn_start(ch, mine, str(fight.get("id", "")), int(fight.get("round", 0)))
		said = s2 if s2 != "" else said
	_saved()
	if said != "":
		if is_inside_tree():
			_tell_sheets(0)
		var last = ch.state.get("rageLast") if ch.get("state") is Dictionary else null
		say("rage_over", said, 12, {"undo_rage": last is Dictionary and last.get("off", false) == true})

# Holy Nimbus (core/effects.gd nimbus): this paladin's device sends its damage to the DM as an enemy starts its turn in
# the light, once for each turn. One behind a wall is out of it; one this device can't see, the DM does.
var _nimbus_did := []

func _nimbus_turn() -> void:
	if not in_fight() or int(fight.get("round", 0)) <= 0 or ch.is_empty() or is_dm_profile(ch):
		_nimbus_did = []
		if not in_fight() and ch.get("state") is Dictionary:
			ch.state.erase("smiteAura")  # (the fight ended before their next turn)
		return
	var key := _turn_key()
	if key in _nimbus_did:
		return
	_nimbus_did.append(key)
	var em: Array = Eff.nimbus(ch) if not is_my_turn() else []
	if em.is_empty():
		return
	var TP = load("res://ui/target_pick.gd")
	var mine := {}
	var foe := {}
	for tk in table_tokens():
		if tk is Dictionary and (tk.get("me", false) or (str(tk.get("owner", "")) != "" and str(tk.owner) == my_id())):
			mine = tk
		elif tk is Dictionary and str(tk.get("id", "")) == str(fight.get("cur", "")) and TP._monster(tk):
			foe = tk
	if mine.is_empty() or foe.is_empty() or int(foe.get("hp", 1)) <= 0 or TP.gap(mine, foe) * grid_feet() > int(em[1]) or TP.walled(TP.walls_of({"map": null, "net": self}), mine, foe):
		return
	send_attack({"who": char_name(ch), "attack": "Holy Nimbus", "to": str(foe.get("name", "")), "to_id": str(foe.id), "dmg": int(em[0]), "type": "radiant", "crit": false, "save": false, "nofx": true})

# Haste's lethargy (core/item_play.gd lethargy_turn_start, lethargy_turn_end; Duet's SRD gaps,
# 2026-12-20, #21), told as this player's turns start and end, as Rage's clock is: it's over when the
# first turn of theirs that began after it ends. ItemPlay.my_turn: the turn under way, for one that
# begins in it.
var _leth_key := ""

# Delayed Blast Fireball grows as each of the caster's turns ends (core/srd_spells.gd grow_turn).
var _grow_key := ""

func _grow_turns() -> void:
	if not (ch is Dictionary) or ch.is_empty() or is_dm_profile(ch):
		return
	var mine := _turn_key() if is_my_turn() else ""
	if mine == _grow_key:
		return
	var wf := _turn_fight(_grow_key) if _grow_key != "" else ""
	if wf == "waits":
		return  # another fight runs now: yours waits, your turn with it
	var Sp = load("res://core/srd_spells.gd")
	# (Back to an earlier turn, the DM's Undo of a Next: this one hasn't ended.)
	var over: bool = wf == "here" and _turn_past(_grow_key)
	var changed: bool = over and Sp.grow_turn(ch, _grow_key, true)
	if over or mine != "":
		_blink_turn(over)
	# 2014's True Strike: for your first attack "on your next turn", which is over.
	var Play = load("res://core/play.gd")
	var strike := U.dg(ch.get("state"), "strikeAt")
	if over and Play.concentration(ch) == "True Strike" and str(strike.get("fight", "")) == _grow_key.get_slice("/", 0) and int(strike.get("round", 0)) < int(_grow_key.get_slice("/", 1)):
		Play.end_concentration(ch)
		changed = true
	_grow_key = mine
	if mine != "" and Sp.grow_turn(ch, mine, false):
		changed = true  # the DM's Undo of a Next: the same turn again
	if changed:
		_saved()
		if is_inside_tree():
			_tell_sheets(0)

# Blink: a roll as each of the caster's turns ends (ui/sheet.gd blink_roll), and back as the next one starts.
func _blink_turn(over: bool) -> void:
	var on: Array = load("res://core/item_play.gd").records(ch).filter(func(r): return str(r.get("name", "")) == "Blink")
	if on.is_empty() or not is_inside_tree():
		return
	if over:
		for sh in get_tree().get_nodes_in_group("cc_sheets"):
			if is_same(sh.ch, ch) and not sh.area:
				sh.blink_roll()
				break
	elif on[0].get("gone", false) == true:
		on[0].erase("gone")
		_saved()
		log_put({"k": "fight", "text": "%s is back from the Ethereal Plane, within 10 ft of where they were." % char_name(ch), "at": Time.get_unix_time_from_system()})
		say("buff", "Blink: you're back, in a free space you pick within 10 ft of where you were.", 6.0)

# Spirit Guardians, on its caster's device: a creature starts its turn in it (2014), or ends it there (2024): a word to
# roll its damage. One that walks in is the player's to see.
var _spirit_key := ""

func _spirit_turns() -> void:
	var now := _turn_key()
	var was := _spirit_key
	if now == was:
		return
	_spirit_key = now
	if now == "" or not (ch is Dictionary) or ch.is_empty() or is_dm_profile(ch) or not is_inside_tree():
		return
	var y24 := Edition.is_2024(ch)
	if y24 and (was == "" or _turn_fight(was) != "here" or not _turn_past(was)):
		return
	var tk := table_token((was if y24 else now).get_slice("/", 2))
	var Pick = load("res://ui/target_pick.gd")
	if tk.is_empty() or not Pick._monster(tk) or (tk.has("hp") and int(tk.hp) <= 0) or not my_id() in spirits_on(tk):
		return
	var hides: Callable = Pick.hides_of({"map": null, "net": self})
	if hides.is_valid() and hides.call(str(tk.id)):
		return
	say("buff", "%s %s its turn in your Spirit Guardians: roll its damage." % [str(tk.get("name", "It")), "ends" if y24 else "starts"], 8.0)

# The players whose Spirit Guardians a creature stands in (their devices): its speed is halved there. And a monster's on the
# other side ("m:" and its token's id).
func spirits_on(tk: Dictionary) -> Array:
	var Pick = load("res://ui/target_pick.gd")
	var out := []
	for x in table_tokens():
		if not (x is Dictionary):
			continue
		if str(x.get("owner", "")) == "" and not x.get("me", false):
			for a in mon_auras(x) if x.has("c") and tk.has("c") else []:
				if a is Dictionary and str(a.get("name", "")) == "Spirit Guardians" and (str(a.get("side", "")) == "party") != Zones.party(self, tk) \
						and Pick.gap(x, tk) * grid_feet() <= int(a.get("feet", 15)) and not Pick.walled(Walls.sight_walls(host_rec(), "aim"), x, tk, true):
					out.append("m:" + str(x.id))
			continue
		var dev := my_id() if x.get("me", false) else str(x.owner)
		for a in auras_of(dev):
			if a is Dictionary and str(a.get("name", "")) == "Spirit Guardians" and Pick.gap(x, tk) * grid_feet() <= int(a.get("feet", 15)) \
					and not Pick.walled(Walls.sight_walls(host_rec(), "aim"), x, tk, true):
				out.append(dev)
	return out

func _leth_turns() -> void:
	if not (ch is Dictionary) or ch.is_empty() or is_dm_profile(ch):
		return
	var IP = load("res://core/item_play.gd")
	var mine := _turn_key() if is_my_turn() else ""
	if mine == _leth_key:
		if mine != "":
			IP.my_turn = mine  # (in it again after the DM's ‹ Back)
		return
	var wf := _turn_fight(_leth_key) if _leth_key != "" else ""
	if wf == "waits":
		return  # another fight runs now: yours waits, your turn with it
	IP.my_turn = mine
	if wf == "here" and not _turn_past(_leth_key):
		return  # the DM's ‹ Back, as in _rage_turns
	var over: Array = IP.lethargy_turn_end(ch, _leth_key) if wf == "here" else []
	_leth_key = mine
	if mine != "":
		over.append_array(IP.lethargy_turn_start(ch, mine))
	if IP.records(ch).any(func(r): return r.has("armed")):
		_saved()  # the turn it ends with, kept (armed) for after a restart
	if over.size():
		_saved()
		if is_inside_tree():
			_tell_sheets(0)
		say("buff", " ".join(over.map(func(o): return ("%s is over: you can move and act again." if str(o).begins_with("Lethargy") else "%s ends: its time is up.") % str(o).get_slice(" (", 0))), 6.0)

# The banner's Undo: the Rage the end of the turn took is back (the app didn't see the hit or the
# attack that kept it going: the DM's word goes).
func rage_undo() -> void:
	if Eff.rage_back(ch):
		_saved()
		if is_inside_tree():
			_tell_sheets(0)
		turn_changed.emit()
	dismiss()

# Turn reminders (the game, 2026-12-11, the user): "if some one has not taken their turn after 30
# seconds, no input at all, then show a reminder notification": on their device, once a turn, the
# banner says so again, with the buzz and the turn's sound. And "DM needs a notification at their
# turn, but only after a players turn, not after every consecutive": the DM's device, when the turn
# goes from a player to a monster (not from one monster to the next).
const IDLE_REMIND_MS := 30000
var _input_ms := 0  # the last touch, click or key on this device
var _turn_ms := 0  # when my turn came
var _reminded := ""
var _dm_told := ""
var _last_key := ""
var _last_dev := ""  # whose device the turn before was ("" a monster's)
var _last_name := ""  # and whose turn it was

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton or ev is InputEventScreenTouch or ev is InputEventScreenDrag or ev is InputEventKey or ev is InputEventMouseMotion:
		_input_ms = Time.get_ticks_msec()

func _remind_tick(now: int) -> void:
	_walk_watch()
	_back_tick(now)
	var key := waits_key()
	if key == "" or frozen or _back_ms > 0:
		return
	if _reminded == key or now - maxi(_input_ms, _turn_ms) < IDLE_REMIND_MS:
		return
	if my_walk() and _walk_alone():
		return  # nobody's waiting
	_reminded = key
	_call_again("The table is waiting for %s" % char_name(ch), true)

# Your turn, or your move, said once more. nudge: the line at the top too.
func _call_again(line: String, nudge := false) -> void:
	var walks := my_walk()
	_turn_ms = Time.get_ticks_msec()
	_called_ms = _turn_ms
	if nudge:
		say("walk" if walks else "turn", ("Your move! " if walks else "Your turn! ") + line + ".", 10.0)
	_buzz("turn")
	_sound("move" if walks else "turn")
	_on_screen({"name": char_name(ch), "dev": my_id()} if walks else my_entry(), line, "Your move" if walks else "Your turn")

# Back from another app, and it's still your turn or your move: said again, in case it came and went behind the
# other app. Once the table has answered (a phone that slept joins again first), and not when it came just now.
const AWAY_CALL_MS := 3000
var _back_ms := 0  # since when it's back at the table after waking, until it's been looked at
var _woke_ms := 0
var _called_ms := -1  # when the last call was made

func _back_tick(now: int) -> void:
	if _back_ms <= 0 or frozen:
		return
	if role == "guest" and (_tcp == null or not _retry.is_empty() or not status.begins_with("At ")):
		_back_ms = now  # still on its way back in
		return
	if now - _back_ms < 1200:
		return  # what the table says first may be that it's someone else's turn now
	_back_ms = 0
	if waits_key() != "" and _called_ms < _woke_ms and not (my_walk() and _walk_alone()):
		_call_again("%s: the table is waiting" % char_name(ch))

func _dm_turn_told() -> void:
	if not is_dm() or not in_fight() or int(fight.get("round", 0)) <= 0:
		return
	var key := _turn_key()
	if key == _last_key:
		return
	var cur := Fight.entry(fight, str(fight.get("cur", "")))
	var dev := str(cur.get("dev", ""))
	var pt = play_test(get_tree()) if is_inside_tree() else null  # its monsters on Auto: nobody waits for the DM
	if dev == "" and _last_dev != "" and _last_key != "" and key != _dm_told and not (pt != null and pt.foes_auto):
		_dm_told = key
		say("turn", "Your turn, DM: %s." % str(cur.get("name", "a monster")), 6.0)
		_buzz("turn")
		_sound("turn")
		_on_screen(cur, str(cur.get("name", "A monster")) + (", after %s" % _last_name if _last_name != "" else ""))
	_last_key = key
	_last_dev = dev
	_last_name = str(cur.get("name", ""))
	if dev == "":
		_zones_turn(str(cur.get("id", "")))

static func get_net(tree: SceneTree) -> Node:
	var n = tree.root.get_node_or_null("TableNet")
	if n == null:
		n = load("res://core/table_net.gd").new()
		n.name = "TableNet"
		tree.root.add_child(n)
	return n

static func running(tree: SceneTree) -> Node:
	return tree.root.get_node_or_null("TableNet")

# The table a sheet (its character: c), or what a sheet opens (who it attacks, whom it heals), plays at: this
# device's, or a test girl's own seat (core/play_test.gd) while the DM has her sheet open (ui/girls_sheet.gd).
static var acting = null

# The play test under way (core/play_test.gd), or null. Asked here, not of that script: loading it takes half
# a second and more the first time, and a map asks on every tap (tests/trail_check.gd caught it, 2026-12-22).
static func play_test(tree: SceneTree):
	var n = tree.root.get_node_or_null("TableNet") if tree != null else null
	var p = n.get_node_or_null("PlayTest") if n != null else null
	return p if p != null and not p.is_queued_for_deletion() else null

static func at(tree: SceneTree, c := {}):
	var n = tree.root.get_node_or_null("TableNet") if tree != null else null
	if n == null:
		return null
	if c.get("tester", false) == true or (c.is_empty() and acting != null):
		if acting != null and is_instance_valid(acting) and not acting.is_queued_for_deletion() and (c.is_empty() or is_same(acting.ch, c)):
			return acting
		for x in n.get_children() if c.size() else []:
			if x.get("as_dev") is String and str(x.as_dev) != "" and is_same(x.ch, c):
				return x
	return n

# ---------- the test party (core/play_test.gd; the user's pick A, 2026-12-22) ----------
# A test player is a table_net of its own on the host's device (as_dev, "test:dorothy"), a guest whose
# connection is core/loop_pipe.gd: hits, saves, conditions and turns go through what a real phone runs.
# It has no screen: no cards, no pads (the app rolls its saves), no buzz or sounds, no files.
const TEST_DEV := "test:"
var as_dev := ""  # "" on every real device

# The open sheets of this table's character hear of what came from outside (a hit, a heal, an Undo): only
# hers for a test player (the review, 2026-12-23: a hit on Blanche asked Rose's open sheet for the save). A
# test player hit with no sheet of hers open owes her concentration save all the same: play_test.gd rolls it.
func _tell_sheets(dmg: int) -> void:
	var heard := false
	for sh in get_tree().get_nodes_in_group("cc_sheets"):
		if is_same(sh.ch, ch) if as_dev != "" else sh.ch.get("tester", false) != true:
			sh.outside_hit(dmg)
			heard = true
	if as_dev != "" and not heard and dmg != 0:
		var Play = load("res://core/play.gd")
		Play.conc_due_set(ch, Play.conc_due(ch) + [dmg])

# Who this node is at the table: this device, or its test player.
func my_id() -> String:
	return as_dev if as_dev != "" else device_id()

static func is_tester(dev: String) -> bool:
	return dev.begins_with(TEST_DEV)

# The host: a test player sits down (its node, with its character and as_dev set, under this one).
func seat_tester(seat: Node) -> void:
	var ends: Array = load("res://core/loop_pipe.gd").pair()
	var id := _next_peer
	_next_peer += 1
	peers[id] = {"tcp": ends[0], "buf": PackedByteArray(), "out": [], "device": "", "name": "", "char": "", "state": "new", "at": Time.get_ticks_msec(), "test": true}
	add_child(seat)
	seat._tcp = ends[1]
	seat._join_at = {"at": Time.get_ticks_msec()}
	seat.role = "guest"

# The test party leaves: its nodes, its places and its tokens go. closing: the table is ending, so
# there's nobody to tell.
func unseat_testers(closing := false) -> void:
	if role != "host" or not testing():
		return
	for x in get_children():
		if x.get("as_dev") is String and str(x.as_dev) != "":
			x._tcp = null
			x.role = ""
			x.queue_free()
	for id in peers.keys():
		if peers[id].get("test", false):
			sheets.erase(str(peers[id].device))
			_note_wait.erase(str(peers[id].device))
			peers.erase(id)
	var swept := false
	for rec in ch.get("maps", []):
		if rec is Dictionary and sweep_testers(rec):
			swept = true
	if swept:
		_saved()
	if closing:
		return
	_send_players()
	_send_tokens()
	map_changed.emit()
	sheets_changed.emit()
	changed.emit()

# Whether a test party sits at this host's table.
func testing() -> bool:
	return peers.values().any(func(p): return p.get("test", false))

# Test players' tokens on a map (the test ended, or the app was closed during one): nobody's now, and the
# monsters, doors and explored squares go back to how they were before it (core/play_test.gd keep).
static func sweep_testers(rec: Dictionary) -> bool:
	var back: bool = load("res://core/play_test.gd").put_back(rec) if rec.has("test_was") else false
	if not (rec.get("tokens") is Array):
		return back
	var n: int = rec.tokens.size()
	rec.tokens = rec.tokens.filter(func(tk): return not (tk is Dictionary and is_tester(str(tk.get("owner", "")))))
	return back or rec.tokens.size() != n

func _buzz(kind: String) -> void:
	if as_dev == "":
		Buzz.buzz(get_tree(), kind)

func _sound(kind: String) -> void:
	if as_dev == "":
		load("res://core/sfx.gd").play(get_tree(), kind)

# Your turn, for a muted device: the edges glow and big words cross the screen (ui/turn_call.gd), while it's still that turn.
# says: the big words ("Your move" outside a fight). Whether they show (they can be switched off).
func _on_screen(e: Dictionary, line: String, says := "Your turn") -> bool:
	if as_dev != "" or not is_inside_tree():
		return false
	var key := waits_key()
	var dm_key := _turn_key()
	var still := func(): return waits_key() == key if key != "" else (in_fight() and _turn_key() == dm_key)
	var tex: Texture2D = null
	if str(e.get("art", "")) != "":
		tex = load("res://ui/map_view.gd").monster_pic(str(e.art))
	elif str(e.get("dev", "")) != "":
		tex = Portraits.texture(str(ch.get("id", "")))
	return load("res://ui/turn_call.gd").call_out(get_tree(), _my_theme(), str(e.get("name", "?")), line, tex, still, says) != null

# This device's id on a table (random, kept), and a name people recognise.
static func device_id() -> String:
	if OS.get_environment("CC_TABLE_ID") != "":  # tests: two devices on one computer
		return OS.get_environment("CC_TABLE_ID")
	var cf := ConfigFile.new()
	cf.load(CFG)
	var id := str(cf.get_value("table", "id", ""))
	if id == "":
		var c := Crypto.new()
		id = c.generate_random_bytes(6).hex_encode()
		cf.set_value("table", "id", id)
		cf.save(CFG)
	return id

static func device_name() -> String:
	var m := OS.get_model_name()
	if OS.get_name() == "Android":
		# The layout's own rule (core/util.gd is_tablet), so the name matches what the app treats it as.
		return "Tablet" if load("res://core/util.gd").is_tablet() else "Phone"
	return "Computer" if m in ["", "GenericDevice"] else m

# This character's portrait, small enough for a token (a few KB), as base64 JPEG; "" for none.
static func my_pic(c: Dictionary) -> String:
	var tex: Texture2D = load("res://core/portraits.gd").texture(str(c.get("id", "")))
	if tex == null:
		return ""
	var img := tex.get_image()
	if img == null or img.is_empty():
		return ""
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var k := float(PIC_SIDE) / maxi(img.get_width(), img.get_height())
	if k < 1.0:
		img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	return Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.85))

# The frame this character's player chose for their portrait ("" = a circle).
static func my_frame(c: Dictionary) -> String:
	return str(c.get("display", {}).get("frame", "")) if c.get("display") is Dictionary else ""

func say(kind: String, text: String, seconds := 0.0, extra := {}) -> void:
	_alert_n += 1
	alert = {"kind": kind, "text": text, "n": _alert_n, "until": Time.get_ticks_msec() + int(seconds * 1000) if seconds > 0 else 0}
	alert.merge(extra)
	changed.emit()

# How long a turn lock's reason stays up: 3 s, and about 1 s more for each 25 letters past 60, to 8 s
# at most. The lock's words can be two sentences now (_still_yours), and 3 s was too short to read
# them on a phone (2026-12-20).
static func read_secs(text: String) -> float:
	return minf(8.0, 3.0 + maxf(0.0, text.length() - 60.0) / 25.0)

func dismiss() -> void:
	alert = {}
	changed.emit()

# The devices this host let in before (they come straight back in), device → character.
static func _cfg() -> String:
	return OS.get_environment("CC_TABLE_CFG") if OS.get_environment("CC_TABLE_CFG") != "" else CFG  # tests: their own

static func _known() -> Dictionary:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var k = cf.get_value("table", "known", {})
	var out := {}
	if k is Dictionary:
		var now := Time.get_unix_time_from_system()
		for d in k:
			if k[d] is Dictionary and now - float(k[d].get("at", 0)) < KNOWN_DAYS * 86400:
				out[d] = k[d]
	return out

# The host's "Forget players": everyone asks again next time.
static func forget_known() -> void:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	cf.set_value("table", "known", {})
	cf.save(_cfg())

# Who was DM last time this device hosted (the user, 2026-12-06: they take turns every few months;
# the host sees it marked, and makes them DM again with one tap).
static func last_dm() -> String:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	return str(cf.get_value("table", "last_dm", ""))

static func _save_last_dm(device: String) -> void:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	cf.set_value("table", "last_dm", device)
	cf.save(_cfg())

# Where this device sat as a guest, kept so an app that restarts mid-game goes back in by itself
# (rejoin; the gauntlet, 2026-12-15: a player's app restarting mid-fight needed Join tapped again).
# Kept while at the table (each minute, and going to the background); forgotten on leaving.
func _save_seat() -> void:
	if as_dev != "":
		return
	_seat_at = Time.get_ticks_msec()
	var cf := ConfigFile.new()
	cf.load(_cfg())
	cf.set_value("table", "seat", {"ip": str(_join_at.get("ip", "")), "port": int(_join_at.get("port", GAME_PORT)), "id": _table_id,
		"table": table_name, "char": str(ch.get("id", "")), "at": Time.get_unix_time_from_system()})
	cf.save(_cfg())

static func _forget_seat() -> void:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	if cf.has_section_key("table", "seat"):
		cf.erase_section_key("table", "seat")
		cf.save(_cfg())

# The seat `c` had, if this device was at a table as `c` in the last SEAT_MIN minutes; else {}.
static func seat_for(c: Dictionary) -> Dictionary:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var s = cf.get_value("table", "seat", {})
	if not (s is Dictionary) or str(s.get("ip", "")) == "" or str(s.get("char", "")) == "" or str(s.get("char", "")) != str(c.get("id", "")):
		return {}
	if Time.get_unix_time_from_system() - float(s.get("at", 0)) > SEAT_MIN * 60:
		return {}
	return s

# Back to `c`'s seat after the app restarted (main.gd open_sheet, ui/dm_home.gd): tried as a lost
# table is (its address found again on the Wi-Fi if it changed; Leave stops it), for REJOIN_MS at
# most. False when there's no seat to go back to.
func rejoin(c: Dictionary, save: Callable) -> bool:
	var st := seat_for(c)
	if st.is_empty() or role != "":
		return false
	look(c, save)
	_list_open = false
	map_in = false
	map_there = null
	greet = false
	alert = {}
	house = {}
	_clock_gone()
	_table_id = str(st.get("id", ""))
	table_name = str(st.get("table", "the table"))
	_retry = {"ip": str(st.ip), "port": int(st.get("port", GAME_PORT)), "at": Time.get_ticks_msec(), "since": Time.get_ticks_msec()}
	status = "Getting back to %s…" % table_name
	_connect(str(st.ip), int(st.get("port", GAME_PORT)))
	if role == "":
		# Couldn't even start (the Wi-Fi still coming up; Antigravity's review, 2026-12-16): still
		# trying, as after a lost connection, so the retries and the minute's limit run.
		role = "guest"
		status = "Getting back to %s…" % table_name
		changed.emit()
	return true

static func _remember(device: String, who: String) -> void:
	var cf := ConfigFile.new()
	cf.load(_cfg())
	var k = _known()
	k[device] = {"who": who, "at": Time.get_unix_time_from_system()}
	cf.set_value("table", "known", k)
	cf.save(_cfg())

# The class with the most levels (the first of equals), "" for none: which 3D figure stands for a
# character with no figure of their own name (ui/map_view_3d.gd). Told to everyone at the table.
static func main_class(c: Dictionary) -> String:
	var best := ""
	var most := 0
	for k in U.ag(c, "classes"):
		if k is Dictionary and int(U.num(k.get("level"))) > most:
			most = int(U.num(k.get("level")))
			best = clean_class(k.get("name"))
	return best

static func clean_class(v) -> String:
	return v.strip_edges().substr(0, 30) if v is String else ""

# The main class of a player at this table, by their device; "" when it isn't known (an older app).
func class_of(dev: String) -> String:
	if dev == "":
		return ""
	if dev == my_id():
		return "" if is_dm_profile(ch) else main_class(ch)
	for pl in players():
		if pl is Dictionary and str(pl.get("id", "")) == dev:
			return clean_class(pl.get("cls"))
	return ""

# This device's frame and portrait as last told: the portrait file's time stands for the picture.
# ds: down, stable or dead at 0 HP (core/play.gd death_state), for every map between fights too.
func _me_now() -> Dictionary:
	var pp: String = load("res://core/portraits.gd").path_for(str(ch.get("id", "")))
	return {"frame": my_frame(ch), "pic_at": FileAccess.get_modified_time(pp) if FileAccess.file_exists(pp) else 0, "ds": my_down(), "de": _died_e() if not ch.is_empty() and not is_dm_profile(ch) else -1,
		"aura": [] if ch.is_empty() or is_dm_profile(ch) else Eff.aura_of(ch), "worn": worn_of(ch),
		"song": 0 if ch.is_empty() or is_dm_profile(ch) else load("res://core/class_play.gd").song(ch), "charm": my_charm(), "cls": "" if is_dm_profile(ch) else main_class(ch),
		"hurt": [] if ch.is_empty() or is_dm_profile(ch) else load("res://core/channel.gd").hurt_of(ch)}  # for a cleric's Preserve Life

# What a character wears and holds, by name, for the night's record (core/play_history.gd; the user,
# 2026-12-24: "we may need to know if a player changes equipment"): the comic draws them with it.
const WORN_MOST := 16

static func worn_of(c: Dictionary) -> Array:
	if c.is_empty() or is_dm_profile(c):
		return []
	return clean_worn((c.get("items", []) as Array).filter(func(it): return it is Dictionary and U.truthy(it.get("equipped")) and U.num(it.get("quantity", 1)) > 0).map(func(it): return it.get("name", "")) if c.get("items") is Array else [])

static func clean_worn(a) -> Array:
	return (a as Array).map(func(x): return str(x).strip_edges().left(48)).filter(func(x): return x != "").slice(0, WORN_MOST) if a is Array else []

# ---------- Aura of Protection (Duet's night list, 2026-12-19) ----------
# A paladin's device puts its aura ([bonus, feet], core/effects.gd aura_of) on its token with the
# frame and the down state (_check_me); every device, every look, finds the best one its own token is
# in and keeps it on its character (state.aura {n, by}), where the engine adds it to every save
# (core/engine.gd active_modifiers): the DM's calls, a spell's save, the sheet's own. One aura at a
# time, never two (both years); a paladin in another's gets only what's more than their own.
static func aura_from(toks: Array, mine: Dictionary, grid_ft: int, own := 0) -> Dictionary:
	var best := {}
	if mine.is_empty():
		return best
	var no := []  # what no aura you're in lets take hold (Aura of Courage, Aura of Devotion): every paladin's counts
	var no_by := ""
	for tk in toks:
		if not (tk is Dictionary) or tk == mine or not (tk.get("aura") is Array) or (tk.aura as Array).size() < 2:
			continue
		if load("res://ui/target_pick.gd").gap(mine, tk) * grid_ft > int(U.num(tk.aura[1])):
			continue
		for c in tk.aura[2] if tk.aura.size() > 2 and tk.aura[2] is Array else []:
			if not c in no:
				no.append(c)
				no_by = str(tk.get("name", "a paladin"))
		var n := int(U.num(tk.aura[0]))
		if n > own and n - own > int(best.get("n", 0)):
			best = {"n": n - own, "by": str(tk.get("name", "a paladin"))}
	if no.size():
		best.merge({"no": no, "no_by": no_by})
	return best

func _aura_check() -> void:
	if ch.is_empty() or is_dm_profile(ch):
		return
	var mine := {}
	var toks: Array = table_tokens()
	for tk in toks:
		if tk is Dictionary and (tk.get("me", false) or (str(tk.get("owner", "")) != "" and str(tk.owner) == my_id())):
			mine = tk
	var own: Array = Eff.aura_of(ch) if Eff.has_feature(ch, "Aura of Protection") else []
	var best := aura_from(toks, mine, grid_feet(), int(own[0]) if own.size() else 0)
	_aura_put(best)

# Puts it on (or takes it off) this device's character, saved and shown when it changes.
func _aura_put(best: Dictionary) -> void:
	if ch.is_empty():
		return
	var st: Dictionary = ch.get("state") if ch.get("state") is Dictionary else {}
	var was = st.get("aura")
	if (best.is_empty() and was == null) or (was is Dictionary and was == best):
		return
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	if best.is_empty():
		ch.state.erase("aura")
	else:
		ch.state["aura"] = best
	_saved()
	if is_inside_tree():
		_tell_sheets(0)

# This device's character: "" (up), "down", "stable" or "dead"; "" for the DM's profile.
func my_down() -> String:
	return "" if ch.is_empty() or is_dm_profile(ch) else str(load("res://core/play.gd").death_state(ch))

const DOWN_STATES := ["down", "stable", "dead"]

# A player's token on the host's map: down, stable or dead as their device last told (_check_me).
# de: the game clock's second they died (_died_e), for Revivify's minute.
static func _set_down(tk: Dictionary, ds: String, de := -1) -> void:
	if ds in DOWN_STATES:
		tk["ds"] = ds
	else:
		tk.erase("ds")
	if ds == "dead" and de >= 0:
		tk["de"] = de
	else:
		tk.erase("de")

# Another player's state for the maps (their device id): from the fight they're in (the one on, or
# one waiting while the party's split), else as their device last told the table (the token's ds),
# so a player who fell stays down between fights and a healer can go to them (the user,
# 2026-12-16). "" (up), "down", "stable" or "dead".
func down_of(dev: String, tk := {}) -> String:
	if dev == "":
		return ""
	for f in [fight] + held:
		if not (f is Dictionary):
			continue
		for e in f.get("list", []):
			if e is Dictionary and str(e.get("dev", "")) == dev:
				return str(e.ds.get("state", "")) if e.get("ds") is Dictionary else ""
	var ds := str(tk.get("ds", ""))
	return ds if ds in DOWN_STATES else ""

# 2024's Turn Undead ends for all of them "if you have the Incapacitated condition, or if you die". state.turning:
# the fight this cleric turned some in (ui/turn_ui.gd channel).
func _turning_watch() -> void:
	var st = ch.get("state")
	if not (st is Dictionary) or not st.has("turning"):
		return
	if not in_fight() and fight.is_empty() and (role == "guest" or (role == "host" and not is_dm())):
		return  # just back at the table (Android closed the app): its fight comes in a moment, or when the DM picks it up
	var Play = load("res://core/play.gd")
	var now: bool = in_fight() and str(st.turning) == str(fight.get("id", ""))
	if not now and held.any(func(f): return f is Dictionary and str(f.get("id", "")) == str(st.turning)):
		return  # the party's split and the DM is with the others: it goes on when they're back
	if now and Play.cant_act(ch) == "" and my_down() == "":
		return
	st.erase("turning")
	_saved()
	if now:
		fight_op({"op": "spell_end", "spell": Channel.TURN})

# The player changed their frame or portrait: the table sees it (the user, 2026-12-06).
func _check_me() -> void:
	var now := Time.get_ticks_msec()
	if now - _me_check_at < 2000 or ch.is_empty():
		return
	_me_check_at = now
	_died_watch(my_down())
	_turning_watch()
	blade_light(ch)
	load("res://core/shine.gd").tick(self)
	var me := _me_now()
	_aura_check()
	if me == _sent_me or (role == "guest" and not status.begins_with("At ")):
		return  # (not let in yet, or getting back in: told once there)
	var pic_changed: bool = me.get("pic_at") != _sent_me.get("pic_at")
	var worn_was = _sent_me.get("worn", [])
	var song_was := int(_sent_me.get("song", 0))
	var charm_was := int(_sent_me.get("charm", 0))
	var hurt_was = _sent_me.get("hurt")
	var cls_was := str(_sent_me.get("cls", ""))
	_sent_me = me
	if role == "guest" and _tcp != null and status.begins_with("At "):
		var m := {"t": "me", "frame": me.frame, "ds": me.ds, "de": me.de, "aura": me.aura, "worn": me.worn, "song": me.song, "hurt": me.hurt, "charm": me.charm, "cls": me.cls}
		if pic_changed:
			m["pic"] = my_pic(ch)
		_queue(_out, m)
	elif role == "host":
		if pic_changed:
			var mine := my_pic(ch)
			if mine != "":
				pics[my_id()] = mine
			else:
				pics.erase(my_id())
			_send_pics()
		var rec := host_rec()
		for tk in rec.get("tokens", []):
			if tk.get("me", false):
				tk["frame"] = me.frame
				_set_down(tk, str(me.ds), int(me.de))
				_set_aura(tk, me.aura)
		_send_tokens()
		if me.worn != worn_was or int(me.song) != song_was:
			_send_players()
			changed.emit()
		elif me.hurt != hurt_was or int(me.charm) != charm_was or me.cls != cls_was:
			_send_players()
		map_changed.emit()

# A paladin's aura on their token ([bonus, feet]: a bonus of 1 to 10, 10 or 30 ft), or none.
static func _set_aura(tk: Dictionary, a) -> void:
	if a is Array and a.size() >= 2 and int(U.num(a[0])) > 0:
		tk["aura"] = [clampi(int(U.num(a[0])), 1, 10), 30 if int(U.num(a[1])) >= 30 else 10]
		var no: Array = Eff.AURA_NO.values().filter(func(c): return a.size() > 2 and a[2] is Array and c in a[2])
		if no.size():
			tk.aura.append(no)
		if a.size() > 3 and a[3] is bool and a[3]:  # Smite of Protection's Half Cover
			tk.aura = [tk.aura[0], tk.aura[1], no, true]
	else:
		tk.erase("aura")

# The Song of Rest (core/class_play.gd song) this character hears on a short rest: the largest die among the
# bards at the table now, their own too: {die, from}, {} with none. One die: "an extra 1d6" (SRD 5.1).
func song_here() -> Dictionary:
	var best := {}
	for pl in players() if role != "" else []:
		var d: int = 0 if not (pl is Dictionary) or pl.get("away", false) or str(pl.get("id", "")) == my_id() else load("res://core/class_play.gd").song_die(pl.get("song"))
		if d > int(best.get("die", 0)):
			best = {"die": d, "from": str(pl.get("name", "A bard")).left(40)}
	return best

# A player's portrait for their token (device id), or null.
func pic_texture(device: String) -> Texture2D:
	var b64 := str(pics.get(device, ""))
	if b64 == "":
		return null
	var hit: Array = _pic_tex.get(device, [])
	if hit.size() and hit[0] == b64:
		return hit[1]
	var img := Portraits.image_from_bytes(Marshalls.base64_to_raw(b64))
	var tex: Texture2D = ImageTexture.create_from_image(img) if img != null else null
	_pic_tex[device] = [b64, tex]
	return tex

# The DM's profile (ui/dm_home.gd, the user's pick A, 2026-12-07): a name and maps, no sheet and
# no token. It hosts or joins a table as the DM.
static func is_dm_profile(c: Dictionary) -> bool:
	return str(c.get("kind", "")) == "dm"

static func char_name(c: Dictionary) -> String:
	var n := str(c.get("identity", {}).get("name", "")) if c.get("identity") is Dictionary else ""
	return n if n != "" else "A player"

# The table's name from the host's: the whole name, not its first word (Gabe, the DM, 2026-12-16:
# "naming Dungeon Master only shows Dungeon to the players"); a very long one cut at 28.
static func table_name_of(who: String) -> String:
	var n := " ".join(Array(who.strip_edges().split(" ", false)))
	if n.length() > 28:
		n = n.substr(0, 27).strip_edges() + "…"
	return "%s's table" % (n if n != "" else "The host")

# ---------- host ----------

func host(c: Dictionary, save: Callable) -> String:
	stop()
	_forget_seat()  # hosting now: not back to a table sat at before, later (Antigravity's review, 2026-12-16)
	house = {}  # this device's own saved rules (house_rule loads them), not a table joined before
	_clock_gone()
	ch = c
	save_cb = save
	_server = TCPServer.new()
	if _server.listen(GAME_PORT) != OK:
		_server = null
		return "Couldn't open the table (port %d is busy?)" % GAME_PORT
	_udp = PacketPeerUDP.new()
	if _udp.bind(DISCOVER_PORT) != OK:
		_server.stop()
		_server = null
		_udp = null
		return "Couldn't listen on the Wi-Fi (port %d is busy?)" % DISCOVER_PORT
	role = "host"
	alert = {}
	_sync_edition()
	_sent_me = _me_now()
	pics = {}
	var mine := my_pic(ch)
	if mine != "":
		pics[my_id()] = mine
	table_name = table_name_of(char_name(ch))
	status = ""
	_fight_offers = fights_saved() if is_dm_profile(ch) else {}  # a fight saved on a map: asked when that map is shared (the DM's device only)
	_fought = false
	_fight_not_now = {}
	if _switches_on() and is_dm_profile(ch):
		var how := (["one at a time"] if walk_on() else []) + (["up to their speed"] if pace_on() else [])
		if how.size():
			say("switches", "As you left it: the players move %s." % " and ".join(how), 5)
	changed.emit()
	return ""

func let_in(id: int, yes: bool, as_dm := false) -> void:
	var p = peers.get(id)
	if p == null or p.state != "waiting":
		return
	if not yes:
		_send_to(p, {"t": "no"})
		p.closing = true
		changed.emit()
		return
	p.state = "in"
	if not p.get("test", false):
		_remember(str(p.device), str(p.char))
	_send_to(p, {"t": "welcome", "table": table_name, "host": my_id(), "map": not host_rec().is_empty()})
	_add_guest_token(id, p)
	_send_map_to(p)
	if str(p.get("pic", "")) != "":
		pics[str(p.device)] = str(p.pic)
	_send_pics()
	_send_tokens()  # their token comes onto the others' maps
	# With nothing shown too: a phone that dropped off while All targets was on still had it (the review, 2026-12-31).
	_send_to(p, {"t": "show_aim", "who": aims_now(), "ms": maxi(0, aim_show_until - Time.get_ticks_msec()) if aim_show_until > 0 else 0})
	if combat_log.size():
		_send_to(p, {"t": "log_all", "list": combat_log})
	if in_fight():
		_fight_follow()
		_send_to(p, {"t": "fight", "f": fight, "held": held})  # the waiting fights too (a phone back from away)
	elif not _fight_offers.has(shared_file):
		# No fight: a phone that slept through its end, or kept one from before the host closed,
		# lets it go (Antigravity's review, 2026-12-14: it stayed, blocking moves and rests). While
		# the host is asked whether to pick it up, it waits for the answer.
		_send_to(p, {"t": "fight", "f": {}, "held": []})
	if claim.get("on", false):
		_send_to(p, {"t": "claim", "c": claim})
	if not as_dm:
		_send_players()  # (make_dm sends it: before that they'd be a player on it, with the move and told so)
	if as_dm:
		make_dm(str(p.device))
	elif str(p.device) == dm_device() and str(p.device) != my_id():
		_all_sheets_to_dm()  # the DM (made so on their character's sheet) back after a restart: every sheet again (Antigravity's review)
		_start_send()
	for nm in _note_wait.get(str(p.device), []):
		_send_to(p, nm)  # notes that came while they were away
	_note_wait.erase(str(p.device))
	map_changed.emit()
	changed.emit()

# The map the host shows is the one shared (ui/map_view.gd calls this as it changes).
func share(rec: Dictionary) -> void:
	if role != "host" or rec.is_empty():
		return
	var f := MP.map_file(rec)
	if f == shared_file:
		return
	if not testing():
		sweep_testers(rec)
	else:
		load("res://core/play_test.gd").keep(rec)  # another map shown during a play test: as it was, for its end
	shared_file = f
	if str(alert.get("kind", "")) == "fight_saved":
		dismiss()  # another map's saved fight: asked again when it's back
	_fight_ask()
	var old := _start_old(rec)
	_add_host_token(rec)
	for id in peers:
		if peers[id].state == "in":
			_add_guest_token(id, peers[id])
	for id in peers:
		if peers[id].state == "in":
			_send_map_to(peers[id])
	_start_open = f if old.size() and not in_fight() and not testing() else ""
	_start_send()
	map_changed.emit()

func host_rec() -> Dictionary:
	for r in ch.get("maps", []):
		if r is Dictionary and MP.map_file(r) == shared_file:
			return r
	return {}

# The map's walls, doors and rooms changed (core/walls.gd; the DM drew one, opened a door, revealed a
# room or switched the fog on): the host sends them to everyone; a DM at someone else's table sends
# them to the host, who passes them on.
func walls_changed(rec: Dictionary) -> void:
	var file := MP.map_file(rec)
	var walls: Array = Walls.of(rec)
	var rooms: Array = Walls.rooms_of(rec)
	if role == "host" and file == shared_file:
		_lift_seen(rec)  # a door opened, a light put down, Explore switched on: what the players see now
		var msg := {"t": "walls", "file": file, "walls": walls, "rooms": rooms, "fog": Walls.fog_on(rec), "light": Walls.place(rec), "lights": Walls.lights_of(rec), "things": Things.of(rec), "dv": Walls.dv_mode(rec), "nogo": Walls.clean_nogo(rec.get("nogo", [])), "rough": Walls.clean_nogo(rec.get("rough", [])), "start": Walls.clean_nogo(rec.get("start", [])),
			"explore": rec.get("explore", false) == true, "ways": rec.get("ways", false) == true, "seen": Walls.clean_seen(rec.get("seen")), "fog_areas": Walls.clean_fog_areas(Walls.fog_areas_of(rec)), "fog_see": Walls.fog_see(rec),
			"wall_tex": Walls.wall_tex(rec), "door_tex": Walls.door_tex(rec), "veils": Veils.clean(Veils.of(rec))}  # (a DM's dm_walls never has them: the host's own)
		_to_all(msg)
	elif role == "guest" and is_dm() and file == shared_file:
		var msg := {"t": "dm_walls", "file": file, "walls": walls, "rooms": rooms, "fog": Walls.fog_on(rec), "light": Walls.place(rec), "lights": Walls.lights_of(rec), "things": Things.of(rec), "dv": Walls.dv_mode(rec), "nogo": Walls.clean_nogo(rec.get("nogo", [])), "rough": Walls.clean_nogo(rec.get("rough", [])), "start": Walls.clean_nogo(rec.get("start", [])),
			"explore": rec.get("explore", false) == true, "ways": rec.get("ways", false) == true, "fog_areas": Walls.clean_fog_areas(Walls.fog_areas_of(rec)), "fog_see": Walls.fog_see(rec),
			"wall_tex": Walls.wall_tex(rec), "door_tex": Walls.door_tex(rec)}
		# What's lifted only when the DM changed it (Cover it all again, Undo): else the host keeps
		# its own, which may be newer (a player moved meanwhile).
		var sn := Walls.clean_seen(rec.get("seen"))
		if sn != _seen_in:
			msg["seen"] = sn
			_seen_in = sn
		_queue(_out, msg)

# ---------- Explore's fog (core/walls.gd lift; Gabe, the DM, 2026-12-14) ----------

var _dv_of := {}  # a character's id → its darkvision in feet (the host's own player)
var _seen_in := {}  # a DM at someone else's table: what's lifted, as the host last sent it (clean_seen)

# The host lifts Explore's fog where the players' tokens see now: after they move, a light changes,
# a door opens. Each player's darkvision came with their hello ("dv"); the host's own from its
# sheet. True when more was lifted.
func _lift_seen(rec: Dictionary) -> bool:
	if role != "host" or not Walls.explore_on(rec) or MP.map_file(rec) != shared_file:
		return false
	var Shade = load("res://ui/fx/map_shade.gd")
	var feet := maxf(1.0, float(MP.feet(rec)))
	var toks: Array = rec.get("tokens", []) if rec.get("tokens") is Array else []
	var seers := []
	var one_way: bool = Look.on(self)
	for tk in toks:
		if not (tk is Dictionary) or not tk.has("c") or not present(tk):
			continue
		var dv := 0
		if tk.get("me", false):
			if is_dm_profile(ch):
				continue
			var cid := str(ch.get("id", ""))
			if not _dv_of.has(cid):
				_dv_of[cid] = Shade.darkvision(ch)
			dv = int(_dv_of[cid])
		elif str(tk.get("owner", "")) != "":
			dv = _peer_dv(str(tk.owner))
		else:
			continue  # a monster
		seers.append({"at": Shade.mid(tk), "eyes": dv / feet if dv > 0 else Shade._half(tk) + Walls.NIGHT_FT / feet, "look": Look.facing(tk) if one_way else -1})
	return Walls.lift(rec, seers, Shade.light_list(rec, toks, feet))

# The house rule "look": a player's token looks the way it walked, whoever moved it (the DM's own turn as they're moved:
# ui/guard_look.gd walked). In a fight too, so it's right when that's over.
var _stood := {}  # a player's token's id → [the map, its middle], as last sent

func _turn_walkers(rec: Dictionary) -> void:
	for tk in rec.get("tokens", []):
		if not (tk is Dictionary) or not tk.has("c") or not (tk.get("me", false) or str(tk.get("owner", "")) != ""):
			continue
		var at := Look.mid(tk)
		var was: Array = _stood.get(str(tk.id), [])
		_stood[str(tk.id)] = [shared_file, at]
		if was.size() and was[0] == shared_file and was[1] != at and Look.ruled(self):
			tk["facing"] = Look.walked(rec, was[1], at, load("res://core/monsters.gd").squares(load("res://core/monsters.gd").token_size(tk)), Look.facing(tk))

# This device's player turns to look that way (core/look.gd): a guest asks the host, and shows it at once.
func face_me(deg: int) -> void:
	for tk in table_tokens():
		if tk is Dictionary and _mine_tk(tk):
			tk["facing"] = posmod(deg, 360)
	if role == "guest" and _tcp != null:
		_queue(_out, {"t": "face", "file": shared_file, "deg": posmod(deg, 360)})
	elif role == "host":
		MP.touch(host_rec())
		_saved()
		_send_tokens()
	map_changed.emit()

# A fight began: everyone looks all round in one, so Explore lifts what was behind them too.
func _lift_round() -> void:
	if in_fight() and _lift_seen(host_rec()):
		_send_seen(host_rec())

func _put_veils(r: Dictionary, vs) -> void:
	var c := Veils.clean(vs)
	if c.is_empty():
		r.erase("veils")
	else:
		r["veils"] = c

func _put_seen(r: Dictionary, sn) -> void:
	var c := Walls.clean_seen(sn)
	if c.is_empty():
		r.erase("seen")
	else:
		r["seen"] = c

func _peer_dv(device: String) -> int:
	for id in peers:
		if str(peers[id].get("device", "")) == device:
			return int(peers[id].get("dv", 0))
	return 0

# What's lifted, to every screen (and the host's own).
func _send_seen(rec: Dictionary) -> void:
	var msg := {"t": "seen", "file": shared_file, "seen": Walls.clean_seen(rec.get("seen"))}
	_to_all(msg)
	_saved()
	map_changed.emit()

# A player did something to a door (ui/door_card.gd: opened it, locked it, picked its lock; core/
# checks.gd): their own map changed already; on a guest it goes to the host, whose map changes and
# goes to every screen (on the host, walls_changed does that).
func door_do(a: Array, b: Array, does: String, side := 0) -> void:
	if role == "guest":
		_queue(_out, {"t": "door_do", "file": shared_file, "a": a, "b": b, "does": does, "side": side})

func _door_in(m: Dictionary) -> void:
	var rec := host_rec()
	if rec.is_empty() or str(m.get("file", "")) != shared_file or not (str(m.get("does", "")) in ["open", "shut", "lock", "unlock", "burst"]):
		return
	var walls: Array = Walls.of(rec)
	var k: int = load("res://core/checks.gd").find_door(walls, m.get("a"), m.get("b"))
	if k < 0:
		return
	load("res://core/checks.gd").apply(walls[k], str(m.does), int(m.get("side", 0)), true)
	MP.touch(rec)
	_saved()
	walls_changed(rec)
	map_changed.emit()

# The host's own tokens changed (moved, added, renamed, removed): everyone gets the list.
func tokens_changed(rec: Dictionary) -> void:
	if role == "host" and MP.map_file(rec) == shared_file:
		_send_tokens()

# The host's own token, as a guest gets one (the user, 2026-12-06: Sela had none on her table).
func _add_host_token(rec: Dictionary) -> void:
	if is_dm_profile(ch):
		return  # the DM has no token
	if not (rec.get("tokens") is Array):
		rec["tokens"] = []
	if rec.tokens.any(func(x): return x is Dictionary and x.get("me", false)):
		return
	var sq := _new_square(rec)
	rec.tokens.append({"name": char_name(ch), "color": load("res://ui/map_view.gd").COLORS[0], "c": sq.x, "r": sq.y, "me": true, "frame": my_frame(ch), "id": new_id()})
	MP.touch(rec)
	_saved()

# Where a new player's token goes: the free square nearest the other players' tokens, or the map's
# middle (found 2026-12-09: at square 0,0 it hid under the DM's "Not here" panel and the dock).
static func _free_square(rec: Dictionary) -> Vector2i:
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var across := maxi(1, int(g.get("across", 20)))
	var down := maxi(1, int(g.get("down", 20)))
	var taken := {}
	var sum := Vector2.ZERO
	var n := 0
	for tk in rec.get("tokens", []):
		if not (tk is Dictionary):
			continue
		var at := Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
		taken[at] = true
		if tk.get("me", false) or str(tk.get("owner", "")) != "":
			sum += Vector2(at)
			n += 1
	var near := Vector2i((sum / n).round()) if n > 0 else Vector2i(across / 2, down / 2)
	for ring in maxi(across, down):
		for dr in range(-ring, ring + 1):
			for dc in range(-ring, ring + 1):
				if maxi(absi(dr), absi(dc)) != ring:
					continue
				var sq := near + Vector2i(dc, dr)
				if sq.x >= 0 and sq.y >= 0 and sq.x < across and sq.y < down and not taken.has(sq):
					return sq
	return Vector2i.ZERO

# …in the start area, when the DM painted one on this map (one to a square, else beside it). me: a token already on it.
func _new_square(rec: Dictionary, me := {}) -> Vector2i:
	var q = StartArea.spot(rec, StartArea.taken(rec.get("tokens", []).filter(func(x): return x is Dictionary and not is_same(x, me) and present(x))))
	return q if q != null else (_free_square(rec) if me.is_empty() else StartArea.at(me))

# ---------- the start area: tokens from another night (core/start_area.gd) ----------
# A map with one is put up and players' tokens are still on it from before: the DM is asked, Start area or Leave them
# (the user's pick, 2026-12-29). Those not back yet go there as they join. Not in a fight, nor in a play test.
var start_due := {}  # the DM's device: the question waiting ({file}); ui/table_banner.gd shows it
var _start_open := ""  # the host: the map it's about, till it's answered
var _start_late := {}  # the host: map file → {device: true}, to go there as they join
var _start_said := {}  # the host: map file → {device: true}, not back yet when the DM answered: not asked about again at this table
var _start_was := {}  # the host: {file, was: {token id: [c, r]}}, for the Undo

func _start_party(rec: Dictionary) -> Array:
	var dmd := dm_device()
	return (rec.get("tokens", []) if rec.get("tokens") is Array else []).filter(func(tk): return StartArea.is_player(tk) and str(tk.get("owner", "")) != dmd \
		and not is_tester(str(tk.get("owner", ""))) and not (tk.get("me", false) and is_dm_profile(ch)))

func _start_old(rec: Dictionary) -> Array:
	if StartArea.of(rec).is_empty():
		return []
	var said: Dictionary = _start_said.get(MP.map_file(rec), {})
	return StartArea.outside(rec, _start_party(rec)).filter(func(tk): return not said.has(str(tk.get("owner", ""))) or present(tk))

# The names of those it's about who aren't back yet (a DM at another's table has no tokens of theirs).
func _start_away(rec: Dictionary) -> Array:
	return _start_old(rec).filter(func(tk): return not present(tk)).map(func(tk): return str(tk.get("name", "?")))

func _start_comes(rec: Dictionary, tk: Dictionary) -> bool:
	var late: Dictionary = _start_late.get(shared_file, {})
	return late.erase(str(tk.get("owner", ""))) and not in_fight() and StartArea.outside(rec, [tk]).size() > 0

# The host: the question to whoever is the DM now.
func _start_send() -> void:
	if role == "host" and _start_open != "" and _start_open == shared_file:
		_start_tell({"k": "ask", "file": shared_file, "away": _start_away(host_rec()).slice(0, 20)})

func _start_tell(m: Dictionary) -> void:
	if dm_device() == my_id():
		_start_in(m)
		return
	for id in peers:
		if peers[id].state == "in" and str(peers[id].device) == dm_device():
			_send_to(peers[id], m.merged({"t": "start_area"}))

# The DM's device: the question, or what came of it.
func _start_in(m: Dictionary) -> void:
	if str(m.get("k", "")) == "ask":
		start_due = {"file": str(m.get("file", "")), "away": m.away.slice(0, 20).map(func(x): return str(x).left(60)) if m.get("away") is Array else []}
		return
	var n := int(m.get("n", 0))
	var b := int(m.get("b", 0))
	var late := int(m.get("late", 0))
	var text := "%d player%s moved to the start area." % [n, "" if n == 1 else "s"] if n > 0 else ("" if late > 0 else "They're all in the start area already.")
	if b > 0:
		text += " It has no room for %d of them: %s beside it." % [b, "that one is" if b == 1 else "they're"]
	if late > 0:
		text = (text + " Those not here yet go there as they join.") if text != "" else "They go to the start area as they join."
	say("start_done", text, 12.0, {"undo_start": n > 0 or late > 0})

# Its words, once nothing else is up (and a fight saved on this map has been asked about first).
func _start_tick() -> void:
	if in_fight() or not is_dm() or role == "" or str(start_due.get("file", "")) != shared_file:
		_start_drop()
		return
	if not alert.is_empty() or (not saved_here().is_empty() and not _fight_not_now.has(shared_file)):
		return
	var rec := {}
	for r in ch.get("maps", []):
		if r is Dictionary and MP.map_file(r) == shared_file:
			rec = r
	var here := _start_old(rec).filter(func(tk): return role == "guest" or present(tk))
	var away: Array = _start_away(rec) if role == "host" else start_due.get("away", [])
	if here.is_empty() and away.size() in [1, 2]:  # everyone here stands in it: only who isn't back yet
		say("start_ask", "%s %s back yet, and stood somewhere else last time. Send %s to the start area when they join?" % [" and ".join(away), "isn't" if away.size() == 1 else "aren't", away[0] if away.size() == 1 else "them"])
		return
	var who := "%s is" % str(here[0].get("name", "?")) if here.size() == 1 else ("%d players are" % here.size() if here.size() else "Your players' tokens are")
	say("start_ask", "%s still where they stood last time. Move them to the start area?" % who)

func _start_drop() -> void:
	start_due = {}
	if str(alert.get("kind", "")) == "start_ask":
		dismiss()

# The DM's answer: "yes" (the brush's Move players here too), "no", or "undo".
func start_answer(what: String) -> void:
	_start_drop()
	if role == "guest":
		_queue(_out, {"t": "start_go", "what": what, "file": shared_file})
	elif role == "host":
		_start_go(what, shared_file)

func _start_go(what: String, file: String) -> void:
	var rec := host_rec()
	if rec.is_empty() or file != shared_file:
		return
	_start_open = ""
	if what in ["yes", "no"]:
		var said: Dictionary = _start_said.get(file, {})
		for tk in _start_party(rec).filter(func(x): return not present(x)):
			said[str(tk.get("owner", ""))] = true
		_start_said[file] = said
	if what == "no":
		_start_late.erase(file)
	if what == "no" or in_fight() or testing():
		return
	if what == "undo":
		_start_late.erase(file)
		if str(_start_was.get("file", "")) != file:
			return
		for tk in rec.get("tokens", []):
			var at = _start_was.was.get(str(tk.get("id", ""))) if tk is Dictionary else null
			if at is Array:
				tk["c"] = at[0]
				tk["r"] = at[1]
		_start_was = {}
	else:
		for tk in rec.get("tokens", []):
			if tk is Dictionary and str(tk.get("id", "")) == "":
				tk["id"] = new_id()
		var party := _start_party(rec)
		var got := StartArea.gather(rec, party.filter(present), rec.get("tokens", []).filter(func(tk): return tk is Dictionary and present(tk)), my_id())
		var late := {}
		for tk in StartArea.outside(rec, party.filter(func(x): return not present(x))):
			late[str(tk.owner)] = true
		_start_late[file] = late
		_start_was = {"file": file, "was": got.was}
		_start_tell({"k": "done", "n": got.moved.size(), "b": got.beside, "late": late.size()})
	MP.touch(rec)
	_saved()
	_send_tokens()
	map_changed.emit()

# Where a token may stop: at, or the free square nearest to it when someone stands there
# (core/fight.gd in_the_way), or where it is with none near.
func _clear_square(rec: Dictionary, tk: Dictionary, at: Vector2i) -> Vector2i:
	var here: Array = rec.get("tokens", []).filter(func(x): return x is Dictionary and present(x))
	if Fight.in_the_way(here, tk, at).is_empty():
		return at
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var was := Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
	var q = Fight.free_near(here, tk, at, was, int(g.get("across", 0)), int(g.get("down", 0)), Walls.of(rec))
	return q if q != null else was

func _add_guest_token(id: int, p: Dictionary) -> void:
	var rec := host_rec()
	if rec.is_empty() or p.get("as_dm", false):
		return
	if not (rec.get("tokens") is Array):
		rec["tokens"] = []
	for tk in rec.tokens:
		if str(tk.get("owner", "")) == str(p.device):
			# The same device back: its token, named for the character it plays now, in its frame.
			if (str(p.char) != "" and str(tk.get("name", "")) != str(p.char)) or str(tk.get("frame", "")) != str(p.get("frame", "")) or str(tk.get("ds", "")) != str(p.get("ds", "")):
				if str(p.char) != "":
					tk.name = str(p.char)
				tk["frame"] = str(p.get("frame", ""))
				_set_down(tk, str(p.get("ds", "")), int(p.get("de", -1)))
				_saved()
			# Someone stopped on its square while it was off the map ("Not here"): beside them, or in the start area
			# still when it stood there. (The DM's Start area, said while they were off the map: there too.)
			var back := _clear_square(rec, tk, Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0))))
			if _start_comes(rec, tk) or (back != StartArea.at(tk) and StartArea.of(rec).has(StartArea.at(tk))):
				back = _new_square(rec, tk)
			if back != Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0))):
				tk.c = back.x
				tk.r = back.y
				MP.touch(rec)
				_saved()
			return
	var cols: Array = load("res://ui/map_view.gd").COLORS
	var sq := _new_square(rec)
	rec.tokens.append({"name": str(p.char), "color": cols[(rec.tokens.size() + 1) % cols.size()], "c": sq.x, "r": sq.y, "owner": str(p.device), "frame": str(p.get("frame", "")), "id": new_id()})
	_set_down(rec.tokens[-1], str(p.get("ds", "")), int(p.get("de", -1)))
	_saved()

# Whether a token's player is at the table now (the user, 2026-12-06: a player's token stays
# hidden until they join). Tokens of no player (monsters, the host's own) always are.
func present(tk: Dictionary) -> bool:
	var o := str(tk.get("owner", ""))
	if o == "" or tk.get("me", false) or o == my_id():
		return true
	if away.has(o):
		return true
	for id in peers:
		if peers[id].state == "in" and str(peers[id].device) == o:
			return not peers[id].get("as_dm", false)  # back as the DM: their old token stays hidden
	return false

# Host: whether a player is away (their token stays, marked).
func is_away(device: String) -> bool:
	if away.has(device):
		return true
	for id in peers:
		if peers[id].state == "in" and str(peers[id].device) == device and peers[id].get("away", false):
			return true
	return false

func _tokens_for_guests(rec: Dictionary) -> Array:
	var out := []
	for tk in rec.get("tokens", []):
		if tk is Dictionary and str(tk.get("id", "")) == "":
			tk["id"] = new_id()
	for tk in rec.get("tokens", []):
		if not present(tk):
			continue
		var x: Dictionary = tk.duplicate()
		if x.get("me", false):
			x.erase("me")
			x["owner"] = my_id()
			_set_down(x, str(_sent_me.get("ds", "")), int(_sent_me.get("de", -1)))  # the host's own: down or dead as last looked (_check_me)
		if role == "host" and str(x.get("owner", "")) != "" and is_away(str(x.owner)):
			x["away"] = true
		elif role == "host" and str(x.get("owner", "")) == my_id() and _host_away:
			x["away"] = true
		out.append(x)
	return out

# A map picture to send. Only a very big one is made smaller: its longest side down to 4096 px,
# in its own format, JPEG at 92% (the user, 2026-12-07: "we don't want to compress a large map too
# much"). Made once per file and kept while the file is the same.
const MAP_SEND_SIDE := 4096
static var _send_cache := {}  # path → [modified time, bytes]

static func map_bytes(path: String) -> PackedByteArray:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return bytes
	var at := FileAccess.get_modified_time(path)
	var hit: Array = _send_cache.get(path, [])
	if hit.size() and hit[0] == at:
		return hit[1]
	var out := bytes
	var img := Image.load_from_file(path)
	if img != null and not img.is_empty() and maxi(img.get_width(), img.get_height()) > MAP_SEND_SIDE:
		var k := float(MAP_SEND_SIDE) / maxi(img.get_width(), img.get_height())
		img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		match path.get_extension().to_lower():
			"png":
				out = img.save_png_to_buffer()
			"webp":
				out = img.save_webp_to_buffer(true, 0.92)
			_:
				out = img.save_jpg_to_buffer(0.92)
		if out.is_empty() or out.size() > bytes.size():
			out = bytes
	_send_cache[path] = [at, out]
	return out

func _send_map_to(p: Dictionary) -> void:
	var rec := host_rec()
	if rec.is_empty():
		return
	var bytes := map_bytes(str(rec.get("map", ""))) if not p.get("test", false) else PackedByteArray()
	if bytes.is_empty() and not p.get("test", false):
		return  # (a test player looks at no picture: the squares and the walls are enough)
	var shared: Dictionary = MP.table_record(rec)
	shared["tokens"] = _tokens_for_guests(rec)
	_send_to(p, {"t": "map", "rec": shared, "data": Marshalls.raw_to_base64(bytes) if bytes.size() else ""})

func _send_tokens() -> void:
	var rec := host_rec()
	if rec.is_empty():
		return
	var ids := {}
	for tk in rec.get("tokens", []):
		if tk is Dictionary and str(tk.get("id", "")) == "":
			tk["id"] = new_id()  # every token has one, so others can aim at it
		if tk is Dictionary:
			ids[str(tk.id)] = true
	for tk in rec.get("tokens", []):
		if tk is Dictionary and str(tk.get("target", "")) != "" and not ids.has(str(tk.target)):
			tk["target"] = ""  # its target was removed (a goblin down): nobody to attack
	_turn_walkers(rec)
	var lifted := _lift_seen(rec)
	var msg := {"t": "tokens", "file": shared_file, "tokens": _tokens_for_guests(rec), "feet": MP.feet(rec)}
	_to_all(msg)
	if lifted:
		_send_seen(rec)
	_fight_follow()

# The portraits of everyone at the table, to everyone (a few KB each; sent when someone joins).
func _send_pics() -> void:
	var out := {}
	for d in pics:
		if d == my_id() or peers.values().any(func(q): return q.state == "in" and str(q.device) == d):
			out[d] = pics[d]
	_to_all({"t": "pics", "pics": out})

func _send_players() -> void:
	var first := _walk_check()
	if _pace_check() or first:
		_walk_here()
	var list := players()
	house_rule("potion")  # the host's table rules, read from its settings the first time
	# (Not _to_all: the clock and the party's order are read from the settings as they're first asked for.)
	for id in peers:
		if peers[id].state == "in":
			_send_to(peers[id], {"t": "players", "list": list, "dm": dm_device(), "house": house, "frozen": frozen, "walk": walk, "pace": pace, "porder": party_order(), "clock": the_clock()})

func players() -> Array:
	if role == "guest":
		return _guest_players
	var list := [{"name": char_name(ch), "device": device_name(), "host": true, "id": my_id(), "b": load("res://core/update.gd").mine(), "worn": _sent_me.get("worn", []), "song": int(_sent_me.get("song", 0)), "hurt": _sent_me.get("hurt", []), "charm": int(_sent_me.get("charm", 0)), "cls": str(_sent_me.get("cls", ""))}]
	for id in peers:
		if peers[id].state == "in":
			list.append({"name": str(peers[id].char), "device": str(peers[id].name), "away": peers[id].get("away", false), "id": str(peers[id].device), "b": str(peers[id].get("b", ""))})
			if peers[id].has("worn"):
				list[-1]["worn"] = peers[id].worn
			if int(peers[id].get("song", 0)) > 0:
				list[-1]["song"] = int(peers[id].song)
			if peers[id].has("hurt"):
				list[-1]["hurt"] = Channel.clean_hurt(peers[id].hurt)
			if int(peers[id].get("charm", 0)) > 0:
				list[-1]["charm"] = int(peers[id].charm)
			if str(peers[id].get("cls", "")) != "":
				list[-1]["cls"] = str(peers[id].cls)
	for d in away:
		list.append({"name": str(away[d].char), "device": str(away[d].name), "away": true, "id": d})
		if str(away[d].get("cls", "")) != "":
			list[-1]["cls"] = str(away[d].cls)  # their figure stays who it was
		if str(away[d].get("b", "")) != "":
			list[-1]["b"] = str(away[d].b)  # their app's build, or a phone asleep was called an old app (old_apps)
	var who := dm_device()
	for pl in list:
		if str(pl.id) == who:
			pl["dm"] = true
	return list

func waiting() -> Array:
	var out := []
	for id in peers:
		if peers[id].state == "waiting" and not peers[id].get("closing", false):
			out.append({"id": id, "char": str(peers[id].char), "device": str(peers[id].name), "dm": peers[id].get("as_dm", false)})
	return out

func _host_message(id: int, m: Dictionary) -> void:
	var p: Dictionary = peers[id]
	match str(m.get("t", "")):
		"hello":
			if int(m.get("v", 0)) != VERSION:
				var old: bool = int(m.get("v", 0)) < VERSION
				_send_to(p, {"t": "no", "old": old, "why": OLD_APP if old else "This table's own app is older than yours: %s needs to update Character Companion first." % device_name()})
				p.closing = true
				if old:
					_turned_away(str(m.get("device", "")).left(40), str(m.get("char", "A player")).left(60))
				return
			p.device = str(m.get("device", "")).substr(0, 40)
			p.name = str(m.get("name", "A device")).substr(0, 40)
			p.char = str(m.get("char", "A player")).substr(0, 60)
			var fr := str(m.get("frame", ""))
			p.frame = fr if fr in load("res://ui/kit.gd").FRAMES else ""
			p.ds = str(m.get("ds", "")).substr(0, 10)  # down, stable or dead as they come (_check_me after)
			var pic := str(m.get("pic", ""))
			p.pic = pic if pic.length() < 200000 else ""  # a token's picture, not a photo
			p.as_dm = m.get("dm", false) == true  # a DM's profile: no token; the host says DM or not
			p.b = str(m.get("b", "")).left(12)  # their app's build; none from one older than 2027-01-02 (old_apps)
			p.dv = clampi(int(m.get("dv", 0)), 0, 1000)  # their darkvision in feet: Explore's fog lifts that far round them in the dark
			if p.state == "new":
				# The same device on a new connection (back from sleep): the old one goes quietly.
				for other in peers.keys():
					if other != id and str(peers[other].device) == p.device:
						peers[other].tcp.disconnect_from_host()
						peers.erase(other)
				p.state = "waiting"
				_send_to(p, {"t": "wait", "table": table_name})
				var was_away := away.has(p.device)
				if was_away:
					TrailLog.add("away: %s is back" % p.char)
				away.erase(p.device)
				if p.get("test", false):
					let_in(id, true)
				elif p.as_dm and str(p.device) == last_dm():
					let_in(id, true, true)  # the DM last time, back as the DM
				elif p.as_dm and not was_away:
					changed.emit()  # the host picks: Let in as DM, as a player, or No
				elif _known().has(p.device) or was_away:
					let_in(id, true)  # let in before: straight back in
					if not was_away:
						say("back", "%s is back at the table." % p.char, 4)
				else:
					changed.emit()
		"update_ask":
			if p.state == "in" and str(p.device) == dm_device() and m.get("ids") is Array:
				_update_ask((m.ids as Array).slice(0, 20).map(func(x): return str(x)))
		"freeze":
			if p.state == "in" and str(p.device) == dm_device():
				_set_frozen(m.get("on", false) == true)
		"switches":
			if p.state == "in" and str(p.device) == dm_device():
				_switches_in(m.get("s"))
		"walk":
			if p.state == "in":
				var wop := str(m.get("op", ""))
				if str(p.device) == dm_device() and SWITCH_OPS.has(wop):
					_switch_keep(SWITCH_OPS[wop][0], SWITCH_OPS[wop][1])
				_walk_apply(str(p.device), wop, str(m.get("dev", "")).left(40))
		"move":
			if p.state != "in" or str(m.get("file", "")) != shared_file:
				return
			if not _may_walk(str(p.device)) and not (m.get("jump", false) == true and _may_jump(str(p.device))):
				_send_tokens()  # it goes back where it was on their screen
				return
			var rec := host_rec()
			for tk in rec.get("tokens", []):
				if str(tk.get("owner", "")) == str(p.device):
					# Two who moved there at the same moment: the second one beside it.
					var at := _clear_square(rec, tk, Vector2i(clampi(int(m.get("c", 0)), -2, 500), clampi(int(m.get("r", 0)), -2, 500)))
					tk.c = at.x
					tk.r = at.y
			MP.touch(rec)
			_saved()
			_send_tokens()
			map_changed.emit()
		"summon":
			if p.state == "in":
				_summon_in(str(p.device), m)
		"point":
			if p.state != "in" or str(m.get("file", "")) != shared_file:
				return
			point_at(shared_file, Vector2i(int(m.get("c", 0)), int(m.get("r", 0))), str(m.get("who", "")).substr(0, 40), str(p.device))
		"dice":
			if p.state == "in":
				_dice_on(clean_dice(m), str(p.device))
		"show_aim":
			if p.state != "in":
				return
			var who := str(m.get("who", "")).substr(0, 16)
			# "all" only from the DM; a player shows their own token's arrow.
			if who == "all" and str(p.device) != dm_device():
				return
			if str(p.device) == dm_device():
				_aims_keep(who)
			_aims_out(who if who != "" else _aims_rest())
		"light":
			# A player lights a torch (or puts it out) on their own token (the user, 2026-12-10:
			# "players should have a carry torch option").
			if p.state != "in" or str(m.get("file", "")) != shared_file:
				return
			var rec := host_rec()
			for tk in rec.get("tokens", []):
				if str(tk.get("owner", "")) == str(p.device):
					tk["light"] = Walls.token_light(m)
			MP.touch(rec)
			_saved()
			_send_tokens()
			map_changed.emit()
		"face":
			# A player turned to look another way (the house rule "look").
			if p.state != "in" or str(m.get("file", "")) != shared_file:
				return
			var rec := host_rec()
			for tk in rec.get("tokens", []):
				if str(tk.get("owner", "")) == str(p.device):
					tk["facing"] = posmod(int(U.num(m.get("deg", 0))), 360)
			MP.touch(rec)
			_saved()
			_send_tokens()
			map_changed.emit()
		"hid":
			# A player hid, or isn't hidden any more (_hid_tick): on their token.
			if p.state != "in" or str(m.get("file", "")) != shared_file:
				return
			var rec := host_rec()
			for tk in rec.get("tokens", []):
				if str(tk.get("owner", "")) == str(p.device):
					tk["hid"] = clampi(int(U.num(m.get("n", 0))), 0, 99)
			MP.touch(rec)
			_saved()
			_send_tokens()
			map_changed.emit()
		"aim":
			# A player's target (the user, 2026-12-07: "this pink ring player is targeting this
			# monster"): the id of the token they're attacking, "" for nobody.
			if p.state != "in" or str(m.get("file", "")) != shared_file:
				return
			var rec := host_rec()
			for tk in rec.get("tokens", []):
				if str(tk.get("owner", "")) == str(p.device):
					tk["target"] = str(m.get("target", "")).substr(0, 16)
			MP.touch(rec)
			_saved()
			_send_tokens()
			map_changed.emit()
		"sheet":
			if p.state == "in" and not p.get("as_dm", false):
				_take_sheet(str(p.device), m)
				_sheet_to_dm(str(p.device), m)
				sheets_changed.emit()
		"note":
			# A player's (or the DM's) note by familiar: on to whoever it's for (send_note).
			if p.state == "in" and m.get("n") is Dictionary:
				_note_host(str(p.device), m.n)
		"handout":
			# The DM shows a letter or a picture (show_handout): on to the players it's for.
			if p.state == "in" and str(p.device) == dm_device():
				_handout_host(m.get("h"), m.get("devs"), str(p.char), str(p.device))
		"handout_seen":
			if p.state == "in":
				_handout_seen(str(p.device), str(m.get("id", "")).left(40), str(m.get("sid", "")).left(40))
		"reward":
			# The DM gives out a player's XP and loot (give_reward); it waits for a player who's away.
			if p.state == "in" and str(p.device) == dm_device() and m.get("r") is Dictionary:
				_reward_to(str(m.get("to", "")), m.r)
		"reward_back":
			# The DM takes it back (take_back_reward).
			if p.state == "in" and str(p.device) == dm_device():
				_reward_back_to(str(m.get("to", "")), str(m.get("id", "")))
		"relay":
			if p.state != "in" or not (m.get("m") is Dictionary):
				return
			var to := str(m.get("to", ""))
			if to == my_id():
				_combat_in(str(p.device), m.m)
			else:
				_relay_or_wait(to, str(p.device), m.m)
		"log":
			if p.state != "in" or not (m.get("e") is Dictionary) or str(m.e.get("id", "")) == "":
				return
			if load("res://core/check_call.gd").late(log_entry(str(m.e.id)), m.e):
				return  # (nor passed on: an older app would take it)
			_log_merge(m.e)
			_to_all({"t": "log", "e": m.e}, str(p.device))
		"porder":
			# The DM at someone else's table set the party's order (set_party_order).
			if p.state == "in" and str(p.device) == dm_device() and m.get("list") is Array:
				_porder_set((m.list as Array).slice(0, 30).map(func(x): return str(x).left(40)))
		"house":
			# The DM at someone else's table changed one of the table's rules (set_house).
			var hk := str(m.get("k", ""))
			if p.state == "in" and str(p.device) == dm_device() and str(m.get("v", "")) in HOUSE_CHOICES.get(hk, []):
				if not _house_put(hk, str(m.v)):
					_send_players()  # refused: their screen shows what holds
					return
				_save_house()
				_send_players()
				_sync_edition()
				changed.emit()
		"clock_op":
			if p.state == "in" and m.get("op") is Dictionary:
				_clock_apply(str(p.device), m.op)
		"log_clear":
			if p.state == "in" and str(p.device) == dm_device():
				combat_log = []
				combat_changed.emit()
				_to_all({"t": "log_all", "list": []}, str(p.device))
		"fight_op":
			if p.state == "in" and m.get("op") is Dictionary:
				_fight_apply(str(p.device), m.op)
		"fight_back":
			# The DM at this table picks up a fight their device kept (a player's host keeps none).
			if p.state == "in" and str(p.device) == dm_device() and m.get("s") is Dictionary:
				_fight_back_in(_whole(m.s), m.get("join", false) == true)
		"claim_op":
			if p.state == "in" and m.get("op") is Dictionary:
				_claim_apply(str(p.device), m.op)
		"dm_map":
			if p.state == "in" and str(p.device) == dm_device():
				_dm_map(m)
		"start_go":
			if p.state == "in" and str(p.device) == dm_device():
				_start_go(str(m.get("what", "")), str(m.get("file", "")))
		"door_do":
			if p.state == "in":
				_door_in(m)
		"glow":
			if p.state == "in":
				load("res://core/shine.gd").take(self, str(p.device), m)
		"veil_off":
			if p.state == "in":
				_veil_gone(str(p.device), str(p.device) == dm_device(), str(m.get("id", "")), str(m.get("k", "")))
		"dm_walls":
			if p.state == "in" and str(p.device) == dm_device() and str(m.get("file", "")) == shared_file and not host_rec().is_empty():
				host_rec()["walls"] = Walls.clean(m.get("walls", []))
				host_rec()["rooms"] = Walls.clean_rooms(m.get("rooms", []))
				host_rec()["fog"] = m.get("fog", false) == true
				host_rec()["light"] = Walls.place(m)
				host_rec()["lights"] = Walls.clean_lights(m.get("lights", []))
				host_rec()["dv"] = Walls.dv_mode(m)
				host_rec()["nogo"] = Walls.clean_nogo(m.get("nogo", []))
				if m.has("things"):  # (an older DM app sends none: kept)
					host_rec()["things"] = Things.clean(m.get("things"))
				if m.has("rough"):  # (the same)
					host_rec()["rough"] = Walls.clean_nogo(m.get("rough"))
				if m.has("start"):
					host_rec()["start"] = Walls.clean_nogo(m.get("start"))
				host_rec()["wall_tex"] = Walls.wall_tex(m)
				host_rec()["door_tex"] = Walls.door_tex(m)
				if m.has("ways"):  # the DM's "Water or climbing here" (core/fits.gd ways)
					host_rec()["ways"] = m.get("ways") == true
				if m.has("explore"):  # the DM's Explore
					host_rec()["explore"] = m.get("explore", false) == true
				if m.has("fog_areas"):  # the DM's fog areas (an older DM app sends none: kept)
					host_rec()["fog_areas"] = Walls.clean_fog_areas(m.get("fog_areas"))
					host_rec()["fog_see"] = Walls.fog_see(m)
				if m.has("seen"):  # the DM's Cover it all again, Undo (else the host's own is kept)
					var sn := Walls.clean_seen(m.get("seen"))
					if sn.is_empty():
						host_rec().erase("seen")
					else:
						host_rec()["seen"] = sn
				MP.touch(host_rec())
				_saved()
				walls_changed(host_rec())
				map_changed.emit()
		"dm_tokens":
			if p.state == "in" and str(p.device) == dm_device() and str(m.get("file", "")) == shared_file:
				_dm_tokens(m.get("set", []) if m.get("set") is Array else [], m.get("gone", []) if m.get("gone") is Array else [], m.get("order", []) if m.get("order") is Array else [])
		"away":
			p.away = true
			TrailLog.add("away: %s (another app, or the screen off)" % p.get("char", "?"))
			_send_players()
			_send_tokens()
			map_changed.emit()
			changed.emit()
		"here":
			p.away = false
			TrailLog.add("away: %s is back" % p.get("char", "?"))
			for nm in _note_wait.get(str(p.device), []):
				_send_to(p, nm)  # what waited while the phone slept (a spell on them, a save to roll)
			_note_wait.erase(str(p.device))
			_send_players()
			_send_tokens()
			map_changed.emit()
			changed.emit()
		"me":
			if p.state != "in":
				return
			var fr2 := str(m.get("frame", ""))
			p.frame = fr2 if fr2 in load("res://ui/kit.gd").FRAMES else ""
			p.ds = str(m.get("ds", "")).substr(0, 10)
			p.de = int(U.num(m.get("de", -1)))
			var wears := clean_worn(m.get("worn"))
			var sings: int = load("res://core/class_play.gd").song_die(m.get("song"))
			var charms := int(U.num(m.get("charm")))
			var charmed: bool = charms != int(p.get("charm", 0)) or clean_class(m.get("cls")) != str(p.get("cls", ""))
			p["charm"] = charms
			p["cls"] = clean_class(m.get("cls"))
			if wears != p.get("worn", []) or sings != int(p.get("song", 0)):
				p["worn"] = wears
				p["song"] = sings
				p["hurt"] = m.get("hurt")
				_send_players()
				changed.emit()
			elif charmed or Channel.clean_hurt(m.get("hurt")) != Channel.clean_hurt(p.get("hurt")):
				p["hurt"] = m.get("hurt")
				_send_players()
			for tk in host_rec().get("tokens", []):
				if str(tk.get("owner", "")) == str(p.device):
					tk["frame"] = p.frame
					_set_down(tk, str(p.ds), int(p.de))
					_set_aura(tk, m.get("aura"))
			if m.has("pic"):
				var pic2 := str(m.get("pic", ""))
				if pic2 != "" and pic2.length() < 200000:
					pics[str(p.device)] = pic2
				else:
					pics.erase(str(p.device))
				_send_pics()
			_saved()
			_send_tokens()
			map_changed.emit()
		"report":
			if p.state != "in" or str(m.get("text", "")) == "":
				return
			var Report = load("res://core/report.gd")
			var who := str(m.get("who", p.char))
			var at: String = Report.save(str(m.text).substr(0, 8 * 1024 * 1024), who, Report.host_folder())
			say("report", "%s sent a problem report%s" % [who, (": saved in " + at.get_base_dir().get_file()) if at != "" else ", but it couldn't be saved"], 10)
			_send_to(p, {"t": "report_ok", "ok": at != ""})
		"bye":
			p.said_bye = true
			_drop(id)

# The DM (a guest) moved, added or renamed tokens (set) and removed some (gone): the host's list
# follows, by id. A player's token is never added or removed this way (it comes and goes with them).
func _dm_tokens(list: Array, gone: Array, order: Array = []) -> void:
	var rec := host_rec()
	if rec.is_empty():
		return
	if not (rec.get("tokens") is Array):
		rec["tokens"] = []
	var by := {}
	for tk in rec.tokens:
		if tk is Dictionary and str(tk.get("id", "")) != "":
			by[str(tk.id)] = tk
	for x in list:
		if not (x is Dictionary):
			continue
		var id := str(x.get("id", "")).substr(0, 16)
		var tk: Dictionary
		if by.has(id):
			tk = by[id]
		elif str(x.get("owner", "")) == "":
			tk = {"id": id if id != "" else new_id()}
			rec.tokens.append(tk)
			by[str(tk.id)] = tk
		else:
			continue
		tk.c = clampi(int(x.get("c", tk.get("c", 0))), -2, 500)
		tk.r = clampi(int(x.get("r", tk.get("r", 0))), -2, 500)
		# "npc": the DM's NPC it is (ui/npc_page.gd), else its card loses them when this comes back
		# (the review, 2026-12-15: the DM at someone else's table).
		for k in ["name", "color", "frame", "art", "ed", "size", "target", "npc"]:
			if x.has(k):
				tk[k] = str(x[k]).substr(0, 60)
		if x.has("light"):
			tk["light"] = Walls.token_light(x)  # the DM's Light tool: a token carries one
		if x.has("round"):
			tk["round"] = x.round == true  # the DM's word that it sees all round
		if x.has("facing"):
			tk["facing"] = posmod(int(x.facing), 360)  # which way a guard looks (core/look.gd)
		for k in ["hp", "hp_max"]:
			if x.has(k):
				tk[k] = clampi(int(x[k]), 0, 100000)
		# Legendary Resistance used today, and in its lair (ui/dm_card.gd): 0 and false clear them.
		if x.has("lr"):
			if int(x.lr) > 0:
				tk["lr"] = clampi(int(x.lr), 0, 9)
			else:
				tk.erase("lr")
		# What it did today of what it can do so many times (core/monsters.gd day_uses); {} clears it.
		if x.has("day"):
			var day := {}
			for nm in (x.day as Dictionary).keys().slice(0, 40) if x.day is Dictionary else []:
				if int(x.day[nm]) > 0:
					day[str(nm).left(60)] = clampi(int(x.day[nm]), 1, 20)
			tk["day"] = day
			if day.is_empty():
				tk.erase("day")
		# Its Spiritual Weapon or Heat Metal still going (ui/dm_cast.gd _keep_put); {} clears it.
		if x.has("keeps"):
			var keeps := {}
			for nm in (x.keeps as Dictionary).keys().slice(0, 4) if x.keeps is Dictionary else []:
				var kp = x.keeps[nm]
				if kp is Dictionary:
					keeps[str(nm).left(60)] = {"g": str(kp.get("g", "")).left(60), "round": clampi(int(U.num(kp.get("round"))), 0, 100000), "turn": str(kp.get("turn", "")).left(80), "fight": str(kp.get("fight", "")).left(40)}
					if kp.get("zone") is Dictionary:
						keeps[str(nm).left(60)]["zone"] = Zones.clean(kp.zone)
			tk["keeps"] = keeps
			if keeps.is_empty():
				tk.erase("keeps")
		if x.has("hide"):  # the DM hides it from the players by hand (ui/map_eye.gd)
			if x.hide == true:
				tk["hide"] = true
			else:
				tk.erase("hide")
		if x.has("lair"):
			if x.lair == true:
				tk["lair"] = true
			else:
				tk.erase("lair")
		if x.has("body"):  # a dead enemy: a loot bag, gone, or its skull again
			if str(x.body) in Bodies.WORDS:
				tk["body"] = str(x.body)
			else:
				tk.erase("body")
	var out := gone.map(func(x): return str(x))
	for i in range(rec.tokens.size() - 1, -1, -1):
		var tk = rec.tokens[i]
		if tk is Dictionary and str(tk.get("id", "")) in out and str(tk.get("owner", "")) == "" and not tk.get("me", false):
			rec.tokens.remove_at(i)
	if order.size():
		# The DM's layers: the tokens in the DM's order; any the DM didn't list stay in front.
		var pos := {}
		for k in order.size():
			pos[str(order[k])] = k
		var known: Array = rec.tokens.filter(func(x): return x is Dictionary and pos.has(str(x.get("id", ""))))
		var rest: Array = rec.tokens.filter(func(x): return not (x is Dictionary and pos.has(str(x.get("id", "")))))
		known.sort_custom(func(a, b): return pos[str(a.id)] < pos[str(b.id)])
		rec.tokens.assign(known + rest)
	MP.touch(rec)
	_saved()
	_send_tokens()
	map_changed.emit()

# The DM (a guest) put up one of their maps: it becomes the table's, kept here as "table-<file>"
# so it never writes over a map of the host's own (the user, 2026-12-07: "if I'm the DM, I have
# the maps, they just have to be shared with the host").
func _dm_map(m: Dictionary) -> void:
	var rec = m.get("rec")
	if not (rec is Dictionary):
		return
	var file := str(rec.get("file", "")).get_file()
	if file == "" or not (file.get_extension().to_lower() in MP.PHOTO_EXT):
		return
	if not file.begins_with("table-"):
		file = "table-" + file
	var bytes := Marshalls.base64_to_raw(str(m.get("data", "")))
	if Portraits.image_from_bytes(bytes) == null:  # by its first bytes: trying each kind in turn logged an error for every PNG map
		return
	var path := MP.write_received(maps_dir if maps_dir != "" else MP.maps_dir(), file, bytes)
	if path == "":
		return
	var mine: Dictionary = rec.duplicate(true)
	mine.erase("file")
	mine.erase("table")
	mine["map"] = path
	mine["photo"] = ""
	mine.erase("veils")  # the host's own (below)
	var toks := []
	for tk in rec.get("tokens", []):
		if tk is Dictionary and str(tk.get("owner", "")) == "" and not tk.get("me", false):
			var x: Dictionary = tk.duplicate()
			if str(x.get("id", "")) == "":
				x["id"] = new_id()
			toks.append(x)
	mine["tokens"] = toks
	if not (ch.get("maps") is Array):
		ch["maps"] = []
	var maps: Array = ch.maps
	for i in maps.size():
		if maps[i] is Dictionary and MP.map_file(maps[i]) == file:
			# The same map put up again: the players' tokens stay where they were, as they were (the
			# DM's copy has none of them). New ones lost the fight saved on it: Pick it up found
			# none of its players (Antigravity's review, 2026-12-14).
			for tk in maps[i].get("tokens", []):
				if tk is Dictionary and (str(tk.get("owner", "")) != "" or tk.get("me", false)) and str(tk.get("id", "")) != "":
					toks.append(tk)
			_put_veils(mine, maps[i].get("veils"))
			maps.remove_at(i)
			break
	maps.push_front(mine)
	MP.touch(mine)
	shared_file = ""
	share(mine)  # everyone's tokens on it, and to every device
	_saved()
	say("dmmap", "%s put up a map." % _dm_name(), 4)

func _dm_name() -> String:
	for id in peers:
		if str(peers[id].device) == dm_device():
			return str(peers[id].char)
	return "The DM"

func _drop(id: int) -> void:
	var p = peers.get(id)
	if p == null:
		return
	p.tcp.disconnect_from_host()
	var was_in: bool = p.state == "in"
	peers.erase(id)
	if was_in and not p.get("said_bye", false):
		# Asleep, another app, or gone quiet: their spot is kept a while (token stays, marked).
		var said: bool = p.get("away", false)
		var now := Time.get_ticks_msec()
		away[str(p.device)] = {"char": str(p.char), "name": str(p.name), "cls": str(p.get("cls", "")), "b": str(p.get("b", "")), "until": now + (AWAY_SAID_MS if said else AWAY_QUIET_MS), "most": now + AWAY_SAID_MS, "said": said}
		TrailLog.add("away: %s %s" % [p.char, "asleep, the connection closed" if said else "went quiet"])
		if not said:
			say("left", "%s (%s) went quiet. Keeping their spot for a few minutes." % [p.char, p.name], 6)
		_send_players()
		_send_tokens()
		map_changed.emit()
		changed.emit()
		return
	_send_players()
	if was_in:
		say("left", "%s (%s) left the table." % [p.char, p.name], 6)
		_send_tokens()  # their token goes from the others' maps
		map_changed.emit()
	changed.emit()

# The host: the spots kept long enough. One who only went quiet (a PC, a Wi-Fi that drops) has 3 minutes, but in a
# fight, or with Turns on, as long as a phone asleep: their token going took them out of the fight, and their turn
# with it (game night, 2027-01-01).
func _away_tick(now: int) -> void:
	for d in away.keys():
		if now <= int(away[d].until):
			continue
		var most := int(away[d].get("most", 0))
		if now < most and _spot_kept(str(d)):
			away[d].until = mini(now + 10000, most)
			continue
		var nm := str(away[d].name)  # "" for one the saved fight kept a spot for
		say("left", "%s%s didn't come back. Their token is in \"Not here\"." % [away[d].char, (" (%s)" % nm) if nm != "" else ""], 6)
		TrailLog.add("away: %s didn't come back" % away[d].char)
		away.erase(d)
		_send_players()
		_send_tokens()
		map_changed.emit()

func _spot_kept(dev: String) -> bool:
	return walk_on() or (in_fight() and ([fight] + held).any(func(f): return _dev_in(f, dev)))

func _answer_finders() -> void:
	while _udp != null and _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet().get_string_from_utf8()
		var ip := _udp.get_packet_ip()
		var port := _udp.get_packet_port()
		var q = JSON.parse_string(pkt)
		if not (q is Dictionary) or q.get("app") != APP or q.get("ask") != true:
			continue
		var ans := {"app": APP, "v": VERSION, "id": my_id(), "name": table_name, "device": device_name(), "players": players().size(), "port": GAME_PORT, "who": _who_is_here()}
		if testing():
			ans["test"] = true  # the DM trying a map out with the test party: in the list, but no card comes up for it
		_udp.set_dest_address(ip, port)
		_udp.put_packet(JSON.stringify(ans).to_utf8_buffer())

# Who's at the table, for the card on the players' phones: up to six names, the DM's marked.
func _who_is_here() -> Array:
	return players().filter(func(p): return not is_tester(str(p.get("id", "")))).slice(0, 6).map(func(p): return str(p.get("name", "")).substr(0, 24) + (" (DM)" if p.get("dm", false) else ""))

# ---------- guest ----------

# A table nearby, found by itself (the user's pick A, 2026-12-23: mockups/shots/app/join-options-phone.jpg;
# game night, 2026-12-18: "everyone completely forgot how to join a table"). While a character's sheet is
# open (ui/table_call.gd) and it's at no table, the app asks the Wi-Fi for one: every second for the first
# minute and after waking, then every five.
const WATCH_FAST_MS := 60000
const WATCH_MS := 5000
var _watcher := 0  # whose looking it is (ui/table_call.gd's own number; a phone turned sideways: the new screen's before the old one's gone), 0: nobody's
var _watch_since := 0
var _list_open := false  # a list of tables is on screen: every second, as long as it is
var passed := {}  # tables told Not now, left, or that said No: their id → when. No card for them that night
const PASS_S := 8 * 3600.0  # …but next week's game asks again, on a tablet whose app stayed open
# The table's own map has come since joining (the user, 2026-12-18: "a map needs to be blanked out or hidden
# from before a player joins a table, the map may change after the table sync and join"): until then the map's
# place is covered. A short loss of the Wi-Fi keeps it.
var map_in := false

# Whether this device may show the table's map now.
func map_here() -> bool:
	return role != "guest" or map_in or is_dm()

var map_there = null  # the host said it has a map up (true, false; null: an older app, which doesn't say)
var greet := false  # joined by a tap, not back by itself: let in, the dice question and the map come up
const AWAY_COVER_S := 60.0  # away longer than this: the map may be another one by now
var _paused_wall := 0.0  # by the clock on the wall: the engine's own stops while a phone sleeps

func watch(c: Dictionary, save: Callable, by: Object) -> void:
	if OS.get_environment("CC_NO_WATCH") != "":
		return  # the other checks: they'd find each other's tables
	_watcher = by.get_instance_id()
	_watch_since = Time.get_ticks_msec()
	if role == "":
		ch = c
		save_cb = save
		_aura_put({})  # (the app closed at the table, in one)
		_open_finder()

func unwatch(by: Object) -> void:
	if _watcher == by.get_instance_id():
		_watcher = 0
		if not _list_open:
			stop_looking()

# The tables to tell the player about, those passed over left out.
func calls() -> Array:
	return found.values().filter(func(tb): return not tb.get("test", false) and not _is_passed(tb))

func passed_calls() -> Array:
	return found.values().filter(func(tb): return not tb.get("test", false) and _is_passed(tb))

func _is_passed(tb: Dictionary) -> bool:
	return Time.get_unix_time_from_system() - float(passed.get(_pass_key(tb), 0.0)) < PASS_S

static func _pass_key(tb: Dictionary) -> String:
	return str(tb.id) if str(tb.get("id", "")) != "" else "%s:%d" % [tb.ip, tb.port]

func pass_over(tb: Dictionary) -> void:
	passed[_pass_key(tb)] = Time.get_unix_time_from_system()
	changed.emit()

func _ask_every() -> int:
	return WATCH_MS if role == "" and not _list_open and Time.get_ticks_msec() - _watch_since > WATCH_FAST_MS else 1000

func _open_finder() -> void:
	if _udp == null:
		_udp = PacketPeerUDP.new()
		_udp.set_broadcast_enabled(true)
		_bind_answers()
	_ask_at = 0

# A fixed port for the answers, so a computer's firewall can let them in (ANSWER_PORT). The table display's search
# (core/table_display.gd) uses it too, and makes way.
func _bind_answers() -> void:
	var td := get_node_or_null("TableDisplay")
	if td != null:
		td.let_go()
	if _udp.bind(ANSWER_PORT) != OK:
		_udp.bind(0)

var _guest_players: Array = []
var _join_at := {}
var _table_id := ""  # the host's device id, to find its table again if its address changes

func look(c: Dictionary, save: Callable) -> void:
	if role == "host":
		stop()
	ch = c
	save_cb = save
	_list_open = true
	_open_finder()

func join(ip: String, port := GAME_PORT) -> void:
	_retry = {}
	map_in = false
	map_there = null
	shared_file = ""  # the last table's: not this one's map, nor its distances
	_dm = ""  # nor its DM: this one says who it is with its players
	greet = true
	alert = {}
	_table_id = ""
	house = {}  # this table's rules come with its players list, not those of one hosted here before
	_clock_gone()
	for k in found:
		if str(found[k].ip) == ip:
			_table_id = str(found[k].get("id", ""))
			passed.erase(_pass_key(found[k]))
			table_name = str(found[k].name)  # "Joining Gabe's table…" before it answers
	_connect(ip, port)

func _connect(ip: String, port: int) -> void:
	_tcp = StreamPeerTCP.new()
	if _tcp.connect_to_host(ip, port) != OK:
		_tcp = null
		status = "Couldn't reach %s" % ip
		changed.emit()
		return
	_buf = PackedByteArray()
	_out = []
	_join_at = {"ip": ip, "port": port, "at": Time.get_ticks_msec(), "sent": false}
	_heard = Time.get_ticks_msec()
	role = "guest"
	if _retry.is_empty():
		status = "Asking to join…"
	changed.emit()

# Point here (the user's pick A, 2026-12-09: mockups/shots/app/token-menu-options.png): a ring on a
# square of the shared map on every screen for a few seconds, with who pointed. A guest asks the
# host; the host tells every other device and shows it itself (from: the guest it came from, who
# already shows its own).
func point_at(file: String, sq: Vector2i, who: String, from := "") -> void:
	var m := {"t": "point", "file": file, "c": sq.x, "r": sq.y, "who": who}
	if role == "guest" and _tcp != null:
		_queue(_out, m)
	elif role == "host":
		_to_all(m, from)
		if from != "":
			pointed.emit(file, sq, who)

# A player's 3D dice on every other screen (ui/dice_hand.gd came; the user's pick D, 2026-12-21:
# mockups/shots/app/dice-3d-options.jpg): by their token on each map, a line on an upright phone. Only
# for the eye: the roll itself goes to the DM and in History as before. As point_at: a guest tells the
# host, the host everyone but who rolled. Never the DM's monsters (ui/dm_card.gd doesn't call it).
# said: {n, what}, "17" and " to hit the Thug".
func show_dice(who: String, dice: Array, look: String, said: Dictionary) -> void:
	if role == "" or dice.is_empty():
		return
	var tid := ""
	for tk in table_tokens():
		if tk is Dictionary and (tk.get("me", false) or (my_id() != "" and str(tk.get("owner", "")) == my_id())):
			tid = str(tk.get("id", ""))
	var m := {"t": "dice", "who": who, "tid": tid, "look": look, "n": int(said.get("n", 0)), "what": str(said.get("what", "")), "dice": dice}
	if role == "guest" and _tcp != null:
		_queue(_out, m)
	elif role == "host":
		_dice_on(clean_dice(m), "")

func _dice_on(m: Dictionary, from: String) -> void:
	_to_all(m, from)
	if from != "" and is_inside_tree():
		load("res://ui/dice_hand.gd").came(get_tree(), m)

# As it may be shown: known dice only, twelve at most, short words.
static func clean_dice(m: Dictionary) -> Dictionary:
	var Hand = load("res://ui/dice_hand.gd")
	var out := {"t": "dice", "who": str(m.get("who", "")).substr(0, 40), "tid": str(m.get("tid", "")).substr(0, 16), "look": str(m.get("look", "")).substr(0, 40),
		"n": clampi(int(m.get("n", 0)), -99, 9999), "what": str(m.get("what", "")).substr(0, 80), "dice": []}
	for d in (m.get("dice") as Array).slice(0, 12) if m.get("dice") is Array else []:
		if not (d is Dictionary):
			continue
		var pct := str(d.get("pct", ""))
		var got: Array = Hand.dice_of(int(str(d.get("kind", "")).trim_prefix("d")), int(d.get("n", 0)), d.get("drop", false) == true)
		if got.size() != 1:
			continue
		var x: Dictionary = got[0]
		x["throw"] = clampi(int(d.get("throw", 0)), 0, 99)
		x["yaw"] = clampf(float(d.get("yaw", 0.0)), -1.0, 1.0)
		x["nat"] = int(x.n) if x.kind == "d20" and int(x.n) in [1, 20] and int(d.get("nat", 0)) != 0 else 0
		x["tell"] = clampf(float(d.get("tell", 0.0)), 0.0, 1.0) if Hand.tells() else 0.0
		if pct in ["tens", "ones"] and x.kind == "d10":
			x["face"] = Hand.dice_of(100, 100)[0 if pct == "tens" else 1].face
			x["pct"] = pct
		out.dice.append(x)
	return out

# Shows arrows for everyone: a guest asks the host, the host tells every device (itself too).
func show_aims(who: String) -> void:
	if is_dm():
		_aims_keep(who)
	_aims_out(who if who != "" else _aims_rest())

func _aims_out(who: String) -> void:
	if role == "guest" and _tcp != null:
		_queue(_out, {"t": "show_aim", "who": who})
	elif role == "host":
		_to_all({"t": "show_aim", "who": who})
		_set_aim_show(who)

func _set_aim_show(who: String, ms := AIM_SHOW_MS) -> void:
	aim_show = who
	if who == "all" or who == "":
		aims_all = who == "all"
	aim_show_until = 0 if who == "all" or who == "" else Time.get_ticks_msec() + ms
	aims_shown.emit()
	if role == "host" and aim_show_until > 0:
		# The host says when the 5 seconds are up, so every screen hides it together (each
		# device's own timer is only the fallback, a little later).
		var until := aim_show_until
		get_tree().create_timer(ms / 1000.0).timeout.connect(func():
			# (Not whose it was: aims_now() may have let it go first, after a stall. A later one has its own time.)
			if role == "host" and aim_show_until == until:
				_aims_out(_aims_rest()))

# What's shown now ("" once a player's 5 seconds are up).
func aims_now() -> String:
	if aim_show != "" and aim_show_until > 0 and Time.get_ticks_msec() > aim_show_until:
		aim_show = ""
	return aim_show

func aim_mine(file: String, target: String) -> void:
	if role == "guest" and _tcp != null:
		_queue(_out, {"t": "aim", "file": file, "target": target})

# This device's player carries a light ("" puts it out): a guest asks the host (and shows it at
# once); the host changes its own map and tells everyone. from: the gear it's lit from, by its name on the sheet: it
# burns down (core/gear_use.gd light_on).
func light_my_token(kind: String, from := "") -> void:
	var k := Walls.token_light({"light": kind})
	var burns: Dictionary = GearUse.light_of(ch)
	if k == "":
		GearUse.light_off(ch)
		GearUse.cover(ch)
	elif from != "":
		GearUse.light_on(ch, k, from)
	if burns != GearUse.light_of(ch):
		_clock_told()
	for tk in table_tokens():
		if tk is Dictionary and _mine_tk(tk):
			tk["light"] = k
	if role == "guest" and _tcp != null:
		_queue(_out, {"t": "light", "file": shared_file, "light": k})
		map_changed.emit()
	elif role == "host":
		var rec := host_rec()
		MP.touch(rec)
		_saved()
		_send_tokens()
		map_changed.emit()
	if k == "light" and from != "":
		load("res://core/shine.gd").tick(self)  # the one before it, elsewhere: off the map now

# Your Flame Tongue ablaze or your Sun Blade out: its light is your token's by itself, unless you carry one that
# reaches further; put out, what shone before it shines again. The sheet asks after each change (ui/sheet.gd _changed),
# and _check_me now and then: a new map's token has no light yet.
var _glow := ""  # the blade's, as last looked
var _under := ""  # what your token carried when the blade was lit, if it doesn't burn down (a Light spell, the DM's lantern)
var _lit_on := ""  # the map and the token last looked at
var _light_miss := 0  # looks in a row that found your spell's light gone from your token (core/shine.gd)

func blade_light(of: Dictionary) -> void:
	if role == "" or is_dm() or not is_same(of, ch):
		return
	var tk := {}
	for x in table_tokens():
		if x is Dictionary and _mine_tk(x):
			tk = x
			break
	if tk.is_empty():
		return
	var mine: String = Walls.token_light(tk)
	var now: String = Walls.glow_of(of)
	var on := "%s|%s" % [shared_file, tk.get("id", "")]
	if on != _lit_on:  # another map, or the app was closed meanwhile
		_lit_on = on
		_under = ""
		if mine == "":
			_glow = now
			var has := _own_light(of)
			if has != "":
				light_my_token(has)
			return
		_glow = mine if mine in Walls.GLOWS.values() else ""
	if now == _glow:
		return
	var was := _glow
	_glow = now
	var burns := _burns(of)
	if now != "" and (mine == "" or mine == was or int(Walls.LIGHTS[mine][1]) < int(Walls.LIGHTS[now][1])):
		if mine != was:
			_under = "" if mine == burns else mine
		light_my_token(now)
	elif now == "" and mine == was:
		light_my_token(burns if burns != "" else _under)
		_under = ""

# The light your own things give now: what burns, or a glowing blade when that reaches as far ("" none).
func _own_light(of: Dictionary) -> String:
	var burns := _burns(of)
	var glow: String = Walls.glow_of(of)
	return glow if glow != "" and (burns == "" or int(Walls.LIGHTS[glow][1]) >= int(Walls.LIGHTS[burns][1])) else burns

func _burns(of: Dictionary) -> String:
	var k := str(GearUse.light_of(of).get("k", ""))
	return k if k != "" else GearUse.flame_of(of)

# A Light or a Flame I cast on the map: put there or taken off (core/shine.gd).
func shine_do(m: Dictionary) -> void:
	var msg := m.merged({"t": "glow", "file": shared_file, "char": str(ch.get("id", ""))})
	if role == "guest" and _tcp != null:
		_queue(_out, msg)
	elif role == "host":
		load("res://core/shine.gd").take(self, my_id(), msg)

func _mine_tk(tk: Dictionary) -> bool:
	return tk.get("me", false) or (role == "guest" and str(tk.get("owner", "")) == my_id())

# The shared map's tokens as this device has them (host or guest), [] off a table.
func table_tokens() -> Array:
	var rec := host_rec()
	return rec.get("tokens", []) if rec.get("tokens") is Array else []

# This device's player aims their token at another (ui/target_pick.gd with no map on screen):
# a guest asks the host; the host changes its own map and tells everyone.
func aim_my_token(target: String) -> void:
	if role == "guest":
		# Set here too, at once: the attack rolled right after (in the same frame) is sent to the
		# DM with it, before the host's echo comes back (review, 2026-12-07).
		for tk in table_tokens():
			if tk is Dictionary and (tk.get("me", false) or str(tk.get("owner", "")) == my_id()):
				tk["target"] = target.substr(0, 16)
		aim_mine(shared_file, target)
		return
	if role != "host":
		return
	var rec := host_rec()
	for tk in rec.get("tokens", []):
		if tk is Dictionary and tk.get("me", false):
			tk["target"] = target.substr(0, 16)
	MP.touch(rec)
	_saved()
	_send_tokens()
	map_changed.emit()

# ---------- a player's summoned weapon on the map (core/srd_spells.gd SUMMONS) ----------
# The user's pick B, 2026-12-09: Spiritual Weapon's token, put beside its target at the cast, then
# walked to whoever it goes for each turn. The player's device asks; the host keeps it on the map
# (a guest asks the host, the host does it itself): {id, name, of: the caster's device, who, color}.
# "of", not "owner": an owner's tokens move with their own "move", and are theirs to drag.
func summon_put(id: String, name: String, c: int, r: int, target := "", more := {}) -> void:
	var m := {"op": "put", "id": id, "name": name, "c": c, "r": r, "target": target}
	m.merge(more)  # a steed's picture, hit points and AC (core/steed.gd)
	if id == str(load("res://core/steed.gd").of(ch).get("id", "-")):
		m["reacts"] = true  # this app can answer for its opportunity attack (core/opp.gd loose); an older one can't
	_summon_send(m)

# Along these squares (Vector2i, each a step), a square at a time so everyone sees it go; target:
# the token it's going for (its mark on every map, as a player's aim is), even with no step to take.
func summon_walk(id: String, path: Array, target := "") -> void:
	_summon_send({"op": "walk", "id": id, "path": path.map(func(q): return [q.x, q.y]), "target": target})

func summon_gone(id: String) -> void:
	_summon_send({"op": "gone", "id": id})

func _summon_send(m: Dictionary) -> void:
	m["t"] = "summon"
	m["file"] = shared_file
	if role == "guest" and _tcp != null:
		_queue(_out, m)
	elif role == "host":
		_summon_in(my_id(), m)

const SUMMON_STEP := 0.14  # seconds a square, as a monster walks (ui/map_view.gd walk_into_reach)

func _summon_in(from: String, m: Dictionary) -> void:
	if str(m.get("file", "")) != shared_file or from == "":
		return
	var rec := host_rec()
	if not (rec.get("tokens") is Array):
		return
	var id := str(m.get("id", "")).substr(0, 24)
	var tk := {}
	for x in rec.tokens:
		if x is Dictionary and str(x.get("id", "")) == id:
			tk = x
	if not tk.is_empty() and str(tk.get("of", "")) != from:
		return  # someone else's token
	match str(m.get("op", "")):
		"put":
			if id == "":
				return
			if tk.is_empty():
				var caster := {}
				for x in rec.tokens:
					if x is Dictionary and (str(x.get("owner", "")) == from or (x.get("me", false) and from == my_id())):
						caster = x
				tk = {"id": id, "name": str(m.get("name", "")).substr(0, 40), "of": from, "who": str(caster.get("name", "")),
					"color": str(caster.get("color", "#d9a84f")), "frame": "hex"}
				if m.get("steed", false) == true:
					# A steed (core/steed.gd): a creature, its picture, hit points and AC; monsters can attack it.
					var art := str(m.get("art", ""))
					tk["steed"] = true
					tk["frame"] = "circle"
					if RegEx.create_from_string("^[a-z0-9-]{1,40}$").search(art) != null:
						tk["art"] = art
					tk["hp_max"] = clampi(int(m.get("hp_max", 10)), 1, 300)
					tk["hp"] = clampi(int(m.get("hp", tk.hp_max)), 0, int(tk.hp_max))
					tk["ac"] = clampi(int(m.get("ac", 10)), 1, 30)
				rec.tokens.append(tk)
			tk["c"] = clampi(int(m.get("c", 0)), -2, 500)
			tk["r"] = clampi(int(m.get("r", 0)), -2, 500)
			if m.get("reacts", false) == true and tk.get("steed", false) == true:
				tk["reacts"] = true
			if m.has("dodge") and tk.get("steed", false) == true:
				if m.dodge == true and in_fight():
					tk["dodge"] = str(fight.get("id", ""))  # till its rider's next turn (steed_dodge)
				else:
					tk.erase("dodge")
			_summon_aim(rec, tk, m)
		"walk":
			if tk.is_empty() or not (m.get("path") is Array):
				return
			_summon_aim(rec, tk, m)
			var path: Array = (m.path as Array).slice(0, 30)
			if path.is_empty():  # already beside it: only its mark moves
				MP.touch(rec)
				_send_tokens()
				map_changed.emit()
			for q in path:
				if not (q is Array) or q.size() < 2 or not is_inside_tree():
					break
				tk["c"] = clampi(int(q[0]), -2, 500)
				tk["r"] = clampi(int(q[1]), -2, 500)
				MP.touch(rec)
				_send_tokens()
				map_changed.emit()
				await get_tree().create_timer(SUMMON_STEP).timeout
			_saved()
			return
		"gone":
			if tk.is_empty():
				return
			rec.tokens.erase(tk)
		_:
			return
	MP.touch(rec)
	_saved()
	_send_tokens()
	map_changed.emit()

# Who a summoned weapon is going for: a token on the map that isn't itself or another weapon, else
# nobody. It shows as a player's aim does (ui/map_view.gd _draw_targets: a little hex in its colour).
func _summon_aim(rec: Dictionary, tk: Dictionary, m: Dictionary) -> void:
	if not m.has("target"):
		return
	var to := str(m.get("target", "")).substr(0, 16)
	var ok := false
	for x in rec.tokens:
		if x is Dictionary and to != "" and str(x.get("id", "")) == to and x != tk and not x.has("of"):
			ok = true
	tk["target"] = to if ok else ""

# A square's feet on the table's map (5 unless its grid says).
func grid_feet() -> int:
	var g = host_rec().get("grid")
	return maxi(1, int(g.get("feet", 5))) if g is Dictionary else 5

func _tok_rect(x: Dictionary) -> Rect2i:
	var M = load("res://core/monsters.gd")
	var n: int = M.squares(M.token_size(x))
	return Rect2i(int(x.get("c", 0)), int(x.get("r", 0)), n, n)

# Where a summoned weapon appears: beside its target (the free square nearest you), else beside
# you. null with no token of yours on the map, or no room.
func summon_square(target: Dictionary):
	var toks := table_tokens()
	var mine := {}
	var goal := {}
	var others := []
	for x in toks:
		if not (x is Dictionary):
			continue
		others.append(_tok_rect(x))
		if x.get("me", false) or str(x.get("owner", "")) == my_id():
			mine = x
		if not target.is_empty() and str(x.get("id", "")) == str(target.get("id", "-")):
			goal = x
	if mine.is_empty():
		return null
	if goal.is_empty():
		goal = mine
	var g: Dictionary = host_rec().get("grid", {}) if host_rec().get("grid") is Dictionary else {}
	return load("res://core/fight.gd").beside(_tok_rect(goal), Vector2i(int(mine.get("c", 0)), int(mine.get("r", 0))), others,
		int(g.get("across", 0)), int(g.get("down", 0)))

# The squares a summoned weapon walks to get within 5 ft of a token (core/fight.gd approach: past
# anyone, stopping on no one), as far as move_ft lets it. {path: [Vector2i…], reached}.
func summon_path(id: String, target_id: String, move_ft: int) -> Dictionary:
	var me := {}
	var goal := {}
	var others := []
	for x in table_tokens():
		if not (x is Dictionary):
			continue
		if str(x.get("id", "")) == id:
			me = x
			continue
		others.append(_tok_rect(x))
		if str(x.get("id", "")) == target_id:
			goal = x
	if me.is_empty() or goal.is_empty():
		return {"path": [], "reached": false}
	var g: Dictionary = host_rec().get("grid", {}) if host_rec().get("grid") is Dictionary else {}
	return load("res://core/fight.gd").approach(Vector2i(int(me.get("c", 0)), int(me.get("r", 0))), 1, _tok_rect(goal), 1, [], others,
		int(g.get("across", 0)), int(g.get("down", 0)), move_ft / grid_feet())

# This device's summoned weapons that have ended (It's over, a long rest, its concentration
# dropped, cast again): their tokens go (every half second, with the shape and the rings).
var _summon_at := 0

func _summon_tick() -> void:
	if ch.is_empty() or is_dm_profile(ch) or role == "":
		return
	var now := Time.get_ticks_msec()
	if now - _summon_at < 500:
		return
	_summon_at = now
	var on := {}
	for x in load("res://core/srd_spells.gd").summons_on(ch):
		on[str(x.id)] = true
	var Steed = load("res://core/steed.gd")
	var sd: Dictionary = Steed.of(ch)
	if not sd.is_empty() and str(sd.get("id", "")) != "":
		var stk := table_token(str(sd.id))
		# 2024: "The steed disappears if it drops to 0 Hit Points or if you die."
		var Play = load("res://core/play.gd")
		var died: bool = Steed.year_of(ch) == "2024" and (int(Play.death_saves(ch).fail) >= 3 or Play.exhaustion(ch) >= 6) and Play.death_state(ch) == "dead"
		if died or (not stk.is_empty() and stk.has("hp") and int(stk.hp) <= 0):
			Steed.end(ch)  # at 0 hit points it disappears (both years)
			_saved()
			say("steed", "You died: your steed disappears." if died else "Your steed drops to 0 hit points and disappears. Find Steed again brings it back.", 8.0)
			if is_inside_tree():
				_tell_sheets(0)
		else:
			on[str(sd.id)] = true
			_steed_tick(sd)
	for tk in table_tokens():
		if tk is Dictionary and str(tk.get("of", "")) == my_id() and not on.has(str(tk.get("id", ""))) and not _summon_going.has(str(tk.get("id", ""))):
			_summon_going[str(tk.id)] = now
			summon_gone(str(tk.id))
	for k in _summon_going.keys():
		if now - int(_summon_going[k]) > 5000:
			_summon_going.erase(k)  # asked again after 5 s if it's still there (a lost message)

var _summon_going := {}  # token id → when its removal was asked

# Ridden, the steed's token follows yours (core/steed.gd): put on your square when you've moved.
func _steed_tick(sd: Dictionary) -> void:
	_steed_dodge_tick()
	if not load("res://core/steed.gd").riding(ch):
		return
	var stk := table_token(str(sd.get("id", "")))
	var me := {}
	for x in table_tokens():
		if x is Dictionary and not x.has("of") and (x.get("me", false) or str(x.get("owner", "")) == my_id()):
			me = x
	if stk.is_empty() or me.is_empty():
		return
	if int(stk.get("c", 0)) != int(me.get("c", 0)) or int(stk.get("r", 0)) != int(me.get("r", 0)):
		summon_put(str(sd.id), str(sd.get("name", "Steed")), int(me.get("c", 0)), int(me.get("r", 0)))

# My steed's own Dodge (core/steed.gd ACTS), kept on its token for the DM's card (ui/dm_card.gd _fight_conds): attacks on it
# have disadvantage and its DEX saves advantage, until my next turn starts (my_turn takes it off).
func steed_dodge(on: bool) -> void:
	var sd: Dictionary = load("res://core/steed.gd").of(ch)
	var stk := table_token(str(sd.get("id", "")))
	if stk.is_empty():
		return
	var k := "%s %s" % [str(turn.get("key", "")), on]
	_dodge_said = {"for": k, "ms": Time.get_ticks_msec(), "n": (int(_dodge_said.n) if _dodge_said.get("for") == k else 0) + 1}
	summon_put(str(sd.id), str(sd.get("name", "Steed")), int(stk.get("c", 0)), int(stk.get("r", 0)), "", {"dodge": on})

# Its token put right by what my turn says: a tap while the connection was down, or two before the host's first answer was
# back (the review, 2026-12-29). Said again every 3 s, and not for ever: an older host doesn't know the Dodge.
var _dodge_said := {}  # {for: the turn, and what was said; ms; n: how often}
func _steed_dodge_tick() -> void:
	var fid := str(fight.get("id", "")) if fight is Dictionary else ""
	if not in_fight() or (role == "guest" and _tcp == null) or not str(turn.get("key", "")).begins_with(fid + ":"):
		return  # (no turn of this fight here: the app was started again, and the token has it right)
	var stk := table_token(str(load("res://core/steed.gd").of(ch).get("id", "")))
	var on: bool = load("res://core/steed.gd").act(turn) == "Dodge"
	if stk.is_empty() or on == (stk.has("dodge") and str(stk.dodge) == fid):
		return
	if _dodge_said.get("for") == "%s %s" % [str(turn.key), on] and (Time.get_ticks_msec() - int(_dodge_said.ms) < 3000 or int(_dodge_said.n) >= 20):
		return
	steed_dodge(on)

func move_mine(file: String, c: int, r: int) -> void:
	if role == "guest" and _tcp != null:
		var m := {"t": "move", "file": file, "c": c, "r": r}
		if not is_my_turn() and (not jump_now().is_empty() or Time.get_ticks_msec() < _jumped_until):
			m["jump"] = true  # a teleport off your turn (one you readied): the host lets it through (_may_jump)
		_queue(_out, m)

# The DM at someone else's table: what changed since the host's last list goes to the host (the
# user, 2026-12-06: "the DM's device says what happened"), so two moves at once both count.
var _seen_order := []  # the ids in the host's order as last heard or sent
var _seen_toks := {}  # id → the token as the host last said, or as this DM last sent it

# What the DM's device sends for a token it changed: only what changed since the host last said
# (or it last sent), and where it stands, so a player's torch or hit points that reached the host
# meanwhile aren't put back by this older copy (Antigravity's review, 2026-12-11). A new one, whole.
static func dm_send(before, x: Dictionary) -> Dictionary:
	if not (before is Dictionary):
		return x
	var send := {"id": x.get("id", ""), "c": x.get("c", 0), "r": x.get("r", 0)}
	for k in x:
		if before.get(k) != x[k]:
			send[k] = x[k]
	if before.has("light") and not x.has("light"):
		send["light"] = ""  # the DM's Light tool took it away
	return send

func dm_tokens(file: String, toks: Array) -> void:
	if role != "guest" or _tcp == null or not is_dm():
		return
	var set_ := []
	var ids := {}
	for tk in toks:
		if not (tk is Dictionary):
			continue
		var x: Dictionary = tk.duplicate()
		x.erase("me")
		x.erase("away")
		if str(x.get("id", "")) == "":
			x["id"] = new_id()
			tk["id"] = x.id
		ids[str(x.id)] = true
		var before = _seen_toks.get(str(x.id))
		if before != x:
			set_.append(dm_send(before, x))
			_seen_toks[str(x.id)] = x
	var gone := []
	for id in _seen_toks.keys():
		if not ids.has(id):
			gone.append(id)
			_seen_toks.erase(id)
	# The order is the layers (Raise / Lower): sent when it changed.
	var order := []
	for tk in toks:
		if tk is Dictionary:
			order.append(str(tk.get("id", "")))
	var m := {"t": "dm_tokens", "file": file, "set": set_, "gone": gone}
	if order != _seen_order:
		m["order"] = order
		_seen_order = order
	if set_.size() or gone.size() or m.has("order"):
		_queue(_out, m)

# The DM's own lists of a map put up with dm_share (core/map_photo.gd DM_ONLY), by the host's name
# for it ("table-<file>"): the players never get them, so the DM's copy takes them from here.
var _dm_lists := {}

# The DM at someone else's table puts up one of their own maps, with their monsters on it.
func dm_share(rec: Dictionary) -> bool:
	if role != "guest" or _tcp == null or not is_dm() or rec.is_empty():
		return false
	var bytes := map_bytes(str(rec.get("map", "")))
	if bytes.is_empty():
		return false
	var shared: Dictionary = MP.table_record(rec)
	shared.erase("table")
	# Its roster and encounters stay on this device: they go on the host's copy when it comes back.
	var lists := {}
	for k in MP.DM_ONLY:
		if rec.has(k):
			lists[k] = rec[k]
	_dm_lists["table-" + MP.map_file(rec).trim_prefix("table-")] = lists.duplicate(true)
	var toks := []
	for tk in rec.get("tokens", []):
		if tk is Dictionary and str(tk.get("owner", "")) == "" and not tk.get("me", false):
			var x: Dictionary = tk.duplicate()
			if str(x.get("id", "")) == "":
				x["id"] = new_id()
			toks.append(x)
	shared["tokens"] = toks
	_queue(_out, {"t": "dm_map", "rec": shared, "data": Marshalls.raw_to_base64(bytes)})
	say("dmmap", "Putting the map up for the table…", 6)
	changed.emit()
	return true

func _guest_message(m: Dictionary) -> void:
	if as_dev != "" and str(m.get("t", "")) in ["reward_in", "reward_back_in", "claim", "note_in", "handout_in", "dice", "pics"]:
		return  # a test player: no loot, no notes, nothing to show
	match str(m.get("t", "")):
		"wait":
			table_name = str(m.get("table", "the table"))
			status = "Waiting for %s to let you in…" % table_name
			if _retry.has("since"):
				_retry.erase("since")  # back after a restart, the host asks first: as long as it takes
				_retry["rejoin"] = true
		"report_ok":
			_report_waiting = false
			if m.get("ok", false):
				load("res://core/report.gd").logs_reported()  # it arrived: the old logs can go
			say("report", "Your report reached %s. Thank you!" % table_name if m.get("ok", false) else "%s couldn't save your report: try Save as a file." % table_name, 6)
		"welcome":
			_sheet_sent = {}  # the whole sheet again
			_sheet_check_at = 0
			table_name = str(m.get("table", "the table"))
			host_device = str(m.get("host", ""))
			if host_device != "":
				_table_id = host_device  # joined by a typed address: found again on the Wi-Fi if it moves (Antigravity's review, 2026-12-16)
			status = "At %s" % table_name
			map_there = m.get("map") if m.get("map") is bool else null
			if is_dm_profile(ch) and not in_fight():
				_fight_offers = fights_saved()  # the DM at a player's table: their own saved fights
			if _retry.is_empty():
				_fight_not_now = {}
			if not _retry.is_empty():
				say("back", "Back at %s." % table_name, 4)
			elif alert.get("kind", "") in ["lost", "ended"]:
				alert = {}
			_retry = {}
			_save_seat()
			_tell_opened_again()
		"no":
			status = str(m.get("why", "The host said no."))
			if m.get("old", false) == true:
				update_asked += 1  # too old for this table: the update's card (ui/update_bar.gd)
			if _table_id != "":
				passed[_table_id] = Time.get_unix_time_from_system()
			_leave_quietly()
		"update_ask":
			update_asked += 1
		"players":
			var cls_were := _guest_players.map(func(x): return [x.get("id"), x.get("cls", "")] if x is Dictionary else [])
			_guest_players = m.get("list", []) if m.get("list") is Array else []
			if _guest_players.map(func(x): return [x.get("id"), x.get("cls", "")] if x is Dictionary else []) != cls_were:
				map_changed.emit.call_deferred()  # whose 3D figure stands for whom (class_of)
			if m.get("house") is Dictionary:
				house = m.house.duplicate(true)  # the table's rules, the DM's (set_house)
				_sync_edition()
			var was := _dm
			_dm = str(m.get("dm", ""))
			if _dm == my_id() and m.get("house") is Dictionary:
				_rules_to_table()
			var my_clock := _clock_saved(my_id()) if _dm == my_id() and (was != _dm or clock.is_empty()) else {}
			_clock_in(m.get("clock"))
			_clock_to_table(my_clock)
			if (m.get("frozen", false) == true) != frozen:
				frozen = m.get("frozen", false) == true
				_frozen_here()
			# Compared as kept here: the wire's numbers come as floats, so the message itself never
			# matched, and every players message redrew the map (the review, 2026-12-14).
			var wk: Dictionary = m.get("walk", {}) if m.get("walk") is Dictionary else {}
			var nw: Dictionary = {"on": true, "cur": str(wk.get("cur", "")).left(40), "n": int(wk.get("n", 0)), "seen": (wk.get("seen", []) as Array).slice(0, 20).map(func(x): return str(x).left(40)) if wk.get("seen") is Array else []} if wk.get("on", false) == true else {}
			if not nw.is_empty():
				# Between the fight's rounds (walk_by_rounds): the moves outside, Stay, the question asked.
				var bw: Dictionary = wk.get("btw", {}) if wk.get("btw") is Dictionary else {}
				if not bw.is_empty():
					nw["btw"] = {"f": str(bw.get("f", "")).left(40), "cur": str(bw.get("cur", "")).left(40), "r": int(bw.get("r", 0)), "ask": bw.get("ask", false) == true,
						"left": (bw.get("left", []) as Array).slice(0, 20).map(func(x): return str(x).left(40)) if bw.get("left") is Array else []}
				for k in ["stay", "asked"]:
					if wk.get(k, false) == true:
						nw[k] = true
			var po: Array = (m.porder as Array).slice(0, 30).map(func(x): return str(x).left(40)) if m.get("porder") is Array else []
			if po != porder:
				porder = po  # the party's order (party_list): the walking order's names and Turns follow
				changed.emit()
				walk_changed.emit()
				map_changed.emit()
			var pc: Dictionary = m.get("pace", {}) if m.get("pace") is Dictionary else {}
			var np: Dictionary = {"on": true, "n": int(pc.get("n", 0)), "done": (pc.get("done", []) as Array).slice(0, 20).map(func(x): return str(x).left(40)) if pc.get("done") is Array else []} if pc.get("on", false) == true else {}
			if JSON.stringify(nw) != JSON.stringify(walk) or JSON.stringify(np) != JSON.stringify(pace):
				walk = nw
				pace = np
				_walk_here()
			if was != _dm and is_dm():
				_switches_to_table()
			if was != _dm and not is_dm():
				sheets = {}  # not the DM any more: the players' sheets go
				sheets_changed.emit()  # at once, from an open card too
			if was != _dm:
				map_changed.emit()  # the DM's bar comes or goes
		"map":
			_got_map(m)
		"sheet":
			if is_dm():
				_take_sheet(str(m.get("device", "")), m)
				sheets_changed.emit()
		"start_area":
			if is_dm():
				_start_in(m)
		"tokens":
			_got_tokens(str(m.get("file", "")), m.get("tokens", []), int(m.get("feet", 0)))
		"walls":
			for r in ch.get("maps", []):
				if r is Dictionary and MP.map_file(r) == str(m.get("file", "")):
					r["walls"] = Walls.clean(m.get("walls", []))
					r["rooms"] = Walls.clean_rooms(m.get("rooms", []))
					r["fog"] = m.get("fog", false) == true
					r["light"] = Walls.place(m)
					r["lights"] = Walls.clean_lights(m.get("lights", []))
					if m.has("things"):  # (a host older than the furniture sends none: kept, as dm_walls)
						r["things"] = Things.clean(m.get("things"))
					r["dv"] = Walls.dv_mode(m)
					r["nogo"] = Walls.clean_nogo(m.get("nogo", []))
					if m.has("rough"):  # (the same)
						r["rough"] = Walls.clean_nogo(m.get("rough"))
					if m.has("start"):
						r["start"] = Walls.clean_nogo(m.get("start"))
					r["wall_tex"] = Walls.wall_tex(m)
					r["door_tex"] = Walls.door_tex(m)
					r["explore"] = m.get("explore", false) == true
					r["ways"] = m.get("ways", false) == true
					r["fog_areas"] = Walls.clean_fog_areas(m.get("fog_areas", []))
					r["fog_see"] = Walls.fog_see(m)
					_put_veils(r, m.get("veils"))
					_put_seen(r, m.get("seen"))
					if MP.map_file(r) == shared_file:
						_seen_in = Walls.clean_seen(m.get("seen"))
					_saved()
					map_changed.emit()
					break
		"seen":
			for r in ch.get("maps", []):
				if r is Dictionary and MP.map_file(r) == str(m.get("file", "")):
					_put_seen(r, m.get("seen"))
					if MP.map_file(r) == shared_file:
						_seen_in = Walls.clean_seen(m.get("seen"))
					_saved()
					map_changed.emit()
					break
		"point":
			pointed.emit(str(m.get("file", "")), Vector2i(int(m.get("c", 0)), int(m.get("r", 0))), str(m.get("who", "")))
		"dice":
			if is_inside_tree():
				load("res://ui/dice_hand.gd").came(get_tree(), clean_dice(m))
		"show_aim":
			# Its own timer a second behind the host's "", in case that never comes.
			var ms := int(m.get("ms", AIM_SHOW_MS))
			_set_aim_show(str(m.get("who", "")), (ms if ms > 0 else AIM_SHOW_MS) + 1000)
		"relayed":
			if m.get("m") is Dictionary:
				_combat_in(str(m.get("from", "")), m.m)
		"note_in":
			if m.get("n") is Dictionary:
				_note_in(m.n, m.get("copy", false) == true)
		"handout_in":
			_handout_in(m)
		"handout_seen_in":
			_handout_opened_by(str(m.get("dev", "")), str(m.get("id", "")), str(m.get("sid", "")))
		"reward_in":
			if m.get("r") is Dictionary:
				_reward_in(m.r)
		"reward_back_in":
			_reward_back_in(str(m.get("id", "")))
		"claim":
			claim = m.get("c", {}) if m.get("c") is Dictionary else {}
			_claim_here()
		"clock":
			_clock_in(m.get("c"))
		"log":
			if m.get("e") is Dictionary and str(m.e.get("id", "")) != "":
				_log_merge(m.e)
		"log_all":
			combat_log = m.get("list", []) if m.get("list") is Array else []
			_came = {}
			for x in combat_log:
				if x is Dictionary:
					_came[str(x.get("id", ""))] = 0.0  # came long ago: their effects and sounds don't play
			if is_dm() and as_dev == "":  # a check they make together whose last roll came while this device was away: its result is still to write
				for g in combat_log.map(func(x): return str(x.get("group", "")) if x is Dictionary and str(x.get("k", "")) == "check" else ""):
					if g != "":
						_check_end.call_deferred(g)
			for id in U.dg(U.dg(ch, "state"), "drained").keys():
				drained(str(id))  # (the DM's change to that hit came while this phone was away)
			combat_changed.emit()
		"fight":
			var was := fight
			var was_held := held
			var off_was: bool = my_entry().get("off", false)
			fight = m.get("f", {}) if m.get("f") is Dictionary else {}
			held = (m.get("held", []) as Array).filter(func(x): return x is Dictionary).slice(0, 500) if m.get("held") is Array and in_fight() else []
			_free_fight_check()
			_help_fight()
			_conds_sent = ""
			fight_changed.emit()
			_wait_note()
			# Fights that are over (not only waiting while the DM is with another).
			var now := _busy_fight_ids()
			for w in [was] + was_held:
				if w.get("on", false) == true and not now.has(str(w.get("id", ""))):
					if m.get("dropped", false) != true:  # the host's No to a saved fight: no rewards
						_fight_over(w)  # a DM who isn't the host: its rewards
					_my_fight_over(w)  # a player: what ends with the fight
			_don_late()  # (one that ended while this app was closed)
			if in_fight() and str(was.get("id", "")) == str(fight.get("id", "")) and my_entry().is_empty() and _mine_in(was.get("list")) \
					and _mine_in(fight.get("went")):
				_walked_out_note()  # out of the room: out of the fight
			elif m.get("over") is Array and my_id() in m.over:
				_walked_out_note(true)
			elif my_entry().get("off", false) and not off_was:
				_edge_note()
		"pics":
			pics = m.get("pics", {}) if m.get("pics") is Dictionary else {}
			map_changed.emit()
		"bye":
			status = "%s has ended." % table_name
			_retry = {}
			say("ended", "%s has ended. Your map and tokens stay on this device." % table_name)
			_leave_quietly()
		"ping":
			return
		"away":
			_host_away = true
			say("hostaway", "%s is paused: the host's screen is off or in another app. Waiting for it…" % table_name)
		"here":
			_host_away = false
			_heard = Time.get_ticks_msec()
			if alert.get("kind", "") == "hostaway":
				alert = {}
	changed.emit()

func _got_map(m: Dictionary) -> void:
	var rec = m.get("rec")
	if not (rec is Dictionary):
		return
	var file := str(rec.get("file", "")).get_file()
	if file == "" or not (file.get_extension().to_lower() in MP.PHOTO_EXT):
		return
	var dir := maps_dir if maps_dir != "" else MP.maps_dir()
	var path := MP.received_path(dir, file)
	var bytes := Marshalls.base64_to_raw(str(m.get("data", "")))
	if bytes.size() > 0:
		if Portraits.image_from_bytes(bytes) == null:
			return
		path = MP.write_received(dir, file, bytes)  # the app's own folder when Documents won't take it
		if path == "":
			return
	var mine: Dictionary = rec.duplicate(true)
	mine.erase("file")
	mine["map"] = path
	mine["table"] = table_name
	_put_veils(mine, rec.get("veils"))
	mine["tokens"] = _mark_mine(rec.get("tokens", []))
	if not (ch.get("maps") is Array):
		ch["maps"] = []
	var maps: Array = ch.maps
	for r in maps:
		if r is Dictionary and MP.map_file(r) == file:
			_keep_enc(r.get("tokens", []), mine.tokens, is_dm())  # sent again (a reconnect): the encounters stay
			break
	_remember_seen(mine.tokens)
	for i in maps.size():
		if maps[i] is Dictionary and MP.map_file(maps[i]) == file:
			for k in MP.DM_ONLY:  # sent again (someone joined): what the DM did with them stays
				if maps[i].has(k) and not mine.has(k):
					mine[k] = maps[i][k]
			maps.remove_at(i)
			break
	# The DM's own map, just put up (dm_share): its roster and encounters, as the DM prepared them.
	if _dm_lists.has(file):
		mine.merge(_dm_lists[file], true)
		_dm_lists.erase(file)
	maps.push_front(mine)
	shared_file = file
	map_in = true
	map_there = true
	_saved()
	map_changed.emit()

func _got_tokens(file: String, toks, feet := 0) -> void:
	if not (toks is Array):
		return
	for r in ch.get("maps", []):
		if r is Dictionary and MP.map_file(r) == file:
			# The DM at someone else's table: which encounter each creature came in with stays here
			# (it never goes to the host, which sends the tokens back without it), so the encounter's
			# loot table is rolled when they're beaten (Antigravity, 2026-12-14).
			var was = r.get("tokens", [])
			r["tokens"] = _mark_mine(toks)
			_keep_enc(was, r.tokens, is_dm())
			_remember_seen(r.tokens)
			if feet > 0 and r.get("grid") is Dictionary:
				r.grid["feet"] = feet  # the host changed the square size
			MP.touch(r)
			_saved()
			map_changed.emit()
			return

# Which encounter each creature came in with: the DM's own device keeps it (at someone else's table the
# host sends the tokens back without it), whole map or tokens, so the encounter's loot table is rolled
# when they're beaten (Antigravity, 2026-12-14 and batch 7). Only this device ever set it; one the
# host sends wins. The same for hit points set by hand (hp_set), and, on the DM's, who aimed at whom before one fell
# (drop_aims): there only this device's word counts, so what restore_aims took off doesn't come back either.
static func _keep_enc(was, toks: Array, dm := false) -> void:
	var encs := {}
	var mine := {}
	for tk in was if was is Array else []:
		if tk is Dictionary:
			mine[str(tk.get("id", ""))] = tk
		if tk is Dictionary and str(tk.get("enc", "")) != "":
			encs[str(tk.get("id", ""))] = str(tk.enc)
	for tk in toks:
		var had: Dictionary = mine.get(str(tk.get("id", "")), {}) if tk is Dictionary else {}
		if had.has("hp_set"):
			tk["hp_set"] = had.hp_set
		if dm and not had.is_empty():
			tk.erase("aims_was")
			if had.has("aims_was"):
				tk["aims_was"] = had.aims_was
		if tk is Dictionary and encs.has(str(tk.get("id", ""))) and str(tk.get("enc", "")) == "":
			tk["enc"] = encs[str(tk.id)]

func _remember_seen(toks: Array) -> void:
	_seen_toks = {}
	_seen_order = toks.map(func(tk): return str(tk.get("id", "")) if tk is Dictionary else "")
	for tk in toks:
		var x: Dictionary = tk.duplicate()
		x.erase("me")
		x.erase("away")
		if str(x.get("id", "")) != "":
			_seen_toks[str(x.id)] = x

func _mark_mine(toks: Array) -> Array:
	var out := []
	var me := my_id()
	for tk in toks:
		if not (tk is Dictionary):
			continue
		var x: Dictionary = tk.duplicate()
		x.erase("me")
		if str(x.get("owner", "")) == me:
			x["me"] = true
		out.append(x)
	return out

# At a table, a token this device may move: the DM any, a player their own.
func may_move(tk: Dictionary, rec: Dictionary) -> bool:
	if role == "" or MP.map_file(rec) != shared_file or (role == "guest" and not rec.has("table")):
		return true
	if is_dm():
		return true
	return tk.get("me", false) or str(tk.get("owner", "")) == my_id()

# The host went quiet or the connection broke (not "bye"): keep trying to get back in, with
# the map and tokens as they were; the banner says so and offers Leave.
func _lost() -> void:
	_host_away = false
	if _tcp != null:
		_tcp.disconnect_from_host()
	_tcp = null
	if _udp == null:
		_udp = PacketPeerUDP.new()
		_udp.set_broadcast_enabled(true)
		_bind_answers()
	if _retry.is_empty():
		_retry = {"ip": str(_join_at.get("ip", "")), "port": int(_join_at.get("port", GAME_PORT))}
		say("lost", "Lost %s. Trying to get back in…" % (table_name if table_name != "" else "the table"))
	_retry["at"] = Time.get_ticks_msec()
	if _retry.get("rejoin", false) and not _retry.has("since"):
		_retry["since"] = Time.get_ticks_msec()  # lost while waiting to be let back in: a minute again, not for ever (Antigravity's review)
	status = "Lost %s, trying again…" % (table_name if table_name != "" else "the table")
	changed.emit()

func _leave_quietly() -> void:
	if _tcp != null:
		_tcp.disconnect_from_host()
	_tcp = null
	_aura_put({})  # no paladin near you away from the table (as stop has it: the host ending it left the bonus on every save)
	role = ""
	map_in = false
	greet = false
	found.clear()  # as it was before joining: a table that has just ended came up again, "Join as…" (the review, 2026-12-23)
	_watch_since = Time.get_ticks_msec()
	_ask_at = 0
	# Off the table: stop asking the Wi-Fi every second (Antigravity's review, 2026-12-16: after a
	# rejoin or a lost table gave up it went on for ever). A Join panel still open asks again as it
	# fills (ui/table_panel.gd join_list: net.look).
	stop_looking()
	_forget_seat()
	_sync_edition()
	held = []
	# The table ended: its Turns and Speed too (the review, 2026-12-14: the bar stayed, as the DM's).
	walk = {}
	pace = {}
	free_turn = {}
	_was_waiting = false
	walk_changed.emit()
	if not fight.is_empty():
		fight = {}  # the table ended: its fight too (the tracker and turn strip go)
		fight_changed.emit()

# The panel closed without joining: stop asking the Wi-Fi, unless a sheet is open that watches for a table.
func stop_looking() -> void:
	_list_open = false
	if role == "" and _udp != null and _watcher == 0:
		_udp.close()
		_udp = null
		found.clear()

# ---------- both ----------

func stop() -> void:
	# A play test on it ends first, as by End test: it stayed on with its cards, and no other could be
	# started till the app was (the review, 2026-12-23).
	if role == "host" and is_inside_tree():
		var pt = play_test(get_tree())
		if pt != null and pt.net == self:
			pt.stop(true)
	# What this table's spells were tracking (core/item_play.gd buffs, the DM's Undo), and what
	# waited for away phones (not for the next table).
	_note_wait = {}
	_buff_sent = {}
	_buff_ended = {}
	_conc_was = ""
	_fight_undo = []
	if role == "host":
		unseat_testers(true)
		for id in peers.keys():
			_send_to(peers[id], {"t": "bye"})
			_flush(peers[id].tcp, peers[id].out, 1 << 30)
			peers[id].tcp.disconnect_from_host()
		peers.clear()
		if _server != null:
			_server.stop()
		_server = null
	elif role == "guest" and _tcp != null:
		_queue(_out, {"t": "bye"})
		_flush(_tcp, _out, 1 << 30)
		_tcp.disconnect_from_host()
		_tcp = null
	if _udp != null:
		_udp.close()
	_udp = null
	if role == "guest":
		_forget_seat()  # left by choice: not back in by itself next time
		if _table_id != "":
			passed[_table_id] = Time.get_unix_time_from_system()  # nor asked again: the bar on the sheet has it
	map_in = false
	map_there = null
	greet = false
	_list_open = false
	if not ch.is_empty():
		_aura_put({})  # no paladin near you away from the table
	role = ""
	house = {}  # that table's: this device's own are read again (the DM's screen at home shows and sets them)
	_clock_gone()
	_sync_edition()
	status = ""
	_retry = {}
	away = {}
	_host_away = false
	_start_open = ""
	_start_late = {}  # this table's answers: not next week's
	_start_said = {}
	_start_was = {}
	start_due = {}
	if alert.get("kind", "") in ["lost", "back", "left", "hostaway", "fight_saved", "start_ask", "start_done"]:
		alert = {}  # the saved fight's question too: it can't be answered off the table (it stayed up)
	pics = {}
	shared_file = ""
	found.clear()
	_guest_players = []
	walk = {}
	pace = {}
	free_turn = {}
	_was_waiting = false
	dm = ""
	_dm = ""
	aim_show = ""
	aim_show_until = 0
	aims_all = false
	sheets = {}
	_sheet_sent = {}
	held = []
	_fight_offers = {}
	_fight_map = ""
	if in_fight():
		fight = {}
		fight_changed.emit()
	if not claim.is_empty():
		claim = {}
		claim_changed.emit()
	# A pause ends with the table (Duet, 2026-12-17: the next table opened paused).
	if frozen:
		frozen = false
		frozen_changed.emit()
	changed.emit()

# Saves ch after a remote change (a hit, a token moved, a condition). The callback is the screen's
# that opened the table (the map); when that screen has gone since (the sheet was opened again),
# ch is saved straight to the device instead (the tablet, 2026-12-07: "Trying to call a lambda with
# an invalid instance" on every hit and move, so Report a problem came up at every launch, and the
# hits weren't saved).
func _saved() -> void:
	if as_dev != "":
		return  # a play test's character is never kept (core/play_test.gd)
	var oid := save_cb.get_object_id() if save_cb.is_valid() else 0
	if save_cb.is_valid() and (oid == 0 or is_instance_id_valid(oid)):
		save_cb.call()
	else:
		keep_char(ch)

# A character, or the DM's profile, written straight to the device: for a window whose screen has gone.
static func keep_char(ch: Dictionary) -> void:
	if is_dm_profile(ch):
		var path: String = load("res://ui/dm_home.gd").PATH
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(ch, "\t"))
			f.close()
			# The copy for after an uninstall too, as DM Home's own save (Codex's review, 2026-12-15:
			# back at DM Home with the table running, the moves reached dm.json only).
			if path == "user://dm.json":
				load("res://core/backup.gd").keep(ch)
	elif str(ch.get("id", "")) != "":
		load("res://core/storage.gd").new().save(ch)

func _send_to(p: Dictionary, m: Dictionary) -> void:
	_queue(p.out, m)

# The host's word to everyone who's in (but: a device left out, the one it came from).
func _to_all(m: Dictionary, but := "") -> void:
	for id in peers:
		if peers[id].state == "in" and (but == "" or str(peers[id].device) != but):
			_send_to(peers[id], m)

static func _queue(out: Array, m: Dictionary) -> void:
	var b := (JSON.stringify(m) + "\n").to_utf8_buffer()
	var i := 0
	while i < b.size():
		out.append(b.slice(i, i + 65536))
		i += 65536

static func _flush(tcp, out: Array, budget: int) -> void:
	tcp.poll()
	if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	while out.size() and budget > 0:
		var part: PackedByteArray = out[0]
		var r: Array = tcp.put_partial_data(part)
		if r[0] != OK:
			return
		var n: int = r[1]
		budget -= n
		if n < part.size():
			out[0] = part.slice(n)
			return
		out.pop_front()

# Reads what came in; returns the whole lines (parsed), keeps the rest in buf.
static func _read(tcp, holder: Dictionary) -> Array:
	var msgs := []
	var n: int = tcp.get_available_bytes()
	if n > 0:
		var r: Array = tcp.get_partial_data(n)
		if r[0] == OK:
			holder.buf.append_array(r[1])
	while true:
		var nl: int = holder.buf.find(10)
		if nl < 0:
			if holder.buf.size() > LINE_MAX:
				holder.buf = PackedByteArray()
			break
		var line: String = holder.buf.slice(0, nl).get_string_from_utf8()
		holder.buf = holder.buf.slice(nl + 1)
		var m = JSON.parse_string(line)
		if m is Dictionary:
			msgs.append(m)
	return msgs

func _process(_d: float) -> void:
	var now0 := Time.get_ticks_msec()
	if as_dev == "":
		_slept()
	if not alert.is_empty() and int(alert.until) > 0 and now0 > int(alert.until):
		dismiss()
	if frozen and alert.is_empty() and role != "" and not is_dm():
		_frozen_here()  # another message took its place and has gone: the Freeze's strip comes back
	if alert.is_empty() and not _fight_offers.is_empty():
		_fight_ask()  # the same for the saved fight's question
	if not start_due.is_empty():
		_start_tick()
	_hush_tick()
	_spirited_tick()
	_mon_aura_tick()
	_spell_walls_tick(now0)
	_broke_watch()
	if role != "":
		_check_me()
		_check_sheet()
		_hid_tick()
		_fight_tick()
		_remind_tick(now0)
		_turn_tick(now0)
		_body_tick(now0)
		_conc_watch()
		_veil_tick(now0)
		_shape_tick()
		_aura_tick()
		_summon_tick()
		if now0 - _clock_at > 2000:
			_clock_tick()
		_grapple_tick(now0)
		_mconc_tick(now0)
	var ping := now0 - _ping_at > PING_MS
	if ping:
		_ping_at = now0
		if role == "guest" and status.begins_with("At ") and now0 - _seat_at > 60000:
			_save_seat()
	if role == "host":
		_answer_finders()
		if ping:
			_claim_tick()
		_away_tick(now0)
		while _server != null and _server.is_connection_available():
			var tcp := _server.take_connection()
			var id := _next_peer
			_next_peer += 1
			peers[id] = {"tcp": tcp, "buf": PackedByteArray(), "out": [], "device": "", "name": "", "char": "", "state": "new", "at": Time.get_ticks_msec()}
		for id in peers.keys():
			var p: Dictionary = peers[id]
			p.tcp.poll()
			var st: int = p.tcp.get_status()
			if st == StreamPeerTCP.STATUS_ERROR or st == StreamPeerTCP.STATUS_NONE:
				_drop(id)
				continue
			if st != StreamPeerTCP.STATUS_CONNECTED:
				continue
			var got := _read(p.tcp, p)
			if got.size() or not p.has("heard"):
				p.heard = now0
			for m in got:
				_host_message(id, m)
			if not peers.has(id):
				continue
			if ping and p.state == "in":
				_send_to(p, {"t": "ping"})
			if p.state == "in" and now0 - int(p.heard) > GUEST_QUIET_MS:
				_drop(id)  # asleep or gone: their token goes to "Not here"
				continue
			if not peers.has(id):
				continue
			_flush(p.tcp, p.out, SEND_PER_FRAME)
			if p.get("closing", false) and p.out.is_empty():
				_drop(id)
			elif p.state == "new" and Time.get_ticks_msec() - int(p.at) > 10000:
				_drop(id)  # connected but never said hello
	elif _udp == null and role == "" and _watcher != 0:
		_watch_since = Time.get_ticks_msec()  # left a table, or stopped hosting: looking again
		_open_finder()
	elif _udp != null and (role == "" or (role == "guest" and not _retry.is_empty())):
		# Looking: ask every second (or every five, _ask_every), keep the answers seen in the last few asks.
		var now := Time.get_ticks_msec()
		var every := _ask_every()
		if now - _ask_at > every:
			_ask_at = now
			# Tests ask one address (CC_TABLE_ASK), as a firewall may keep broadcasts out.
			_udp.set_dest_address(OS.get_environment("CC_TABLE_ASK") if OS.get_environment("CC_TABLE_ASK") != "" else "255.255.255.255", DISCOVER_PORT)
			_udp.put_packet(JSON.stringify({"app": APP, "ask": true}).to_utf8_buffer())
			var stale := false
			for k in found.keys():
				if now - int(found[k].at) > maxi(5000, every * 3):
					found.erase(k)
					stale = true
			if stale:
				changed.emit()
		while _udp.get_available_packet_count() > 0:
			var pkt := _udp.get_packet().get_string_from_utf8()
			var ip := _udp.get_packet_ip()
			var a = JSON.parse_string(pkt)
			if not (a is Dictionary) or a.get("app") != APP or a.has("ask"):
				continue
			var key := "%s:%d" % [ip, int(a.get("port", GAME_PORT))]
			var isnew: bool = not found.has(key) or str(found[key].id) != str(a.get("id", ""))
			found[key] = {"name": str(a.get("name", "A table")).substr(0, 60), "device": str(a.get("device", "")).substr(0, 40),
				"players": int(a.get("players", 1)), "ip": ip, "port": int(a.get("port", GAME_PORT)), "at": now, "v": int(a.get("v", 0)), "id": str(a.get("id", "")), "test": a.get("test", false) == true,
				"who": (a.who as Array).slice(0, 6).map(func(x): return str(x).substr(0, 30)) if a.get("who") is Array else []}
			# Trying to get back to a table whose address changed (the laptop restarted): follow it.
			if not _retry.is_empty() and _table_id != "" and str(a.get("id", "")) == _table_id and ip != str(_retry.ip):
				_retry.ip = ip
				_retry.port = int(a.get("port", GAME_PORT))
			if isnew:
				changed.emit()
	if role == "guest" and _tcp != null:
		_tcp.poll()
		var st: int = _tcp.get_status()
		if st == StreamPeerTCP.STATUS_CONNECTED:
			if not _join_at.get("sent", false):
				_join_at.sent = true
				_sent_me = _me_now()
				_sent_me.erase("de")  # not in the hello (nor the aura, nor the gear): told once let in (_check_me)
				_queue(_out, {"t": "hello", "v": VERSION, "device": my_id(), "name": device_name(), "char": char_name(ch), "frame": my_frame(ch), "pic": my_pic(ch), "dm": is_dm_profile(ch), "ds": _sent_me.get("ds", ""),
					"dv": 0 if is_dm_profile(ch) else load("res://ui/fx/map_shade.gd").darkvision(ch), "b": load("res://core/update.gd").mine()})
			var holder := {"buf": _buf}
			var got := _read(_tcp, holder)
			if got.size():
				_heard = now0
			for m in got:
				_guest_message(m)
			_buf = holder.buf
			if _tcp != null:
				if ping:
					_queue(_out, {"t": "ping"})
				_flush(_tcp, _out, SEND_PER_FRAME)
				# Waiting to be let in, the host says nothing: only a table we're at goes quiet.
				if status.begins_with("At ") and not _host_away and now0 - _heard > HOST_QUIET_MS:
					_lost()
		elif st == StreamPeerTCP.STATUS_ERROR or (st == StreamPeerTCP.STATUS_NONE and _join_at.get("sent", false)):
			if status.begins_with("At ") or not _retry.is_empty():
				_lost()
			else:
				status = "Lost the connection to %s" % (table_name if table_name != "" else "the table")
				_leave_quietly()
				changed.emit()
		elif st == StreamPeerTCP.STATUS_CONNECTING and now0 - int(_join_at.get("at", 0)) > 8000:
			if not _retry.is_empty():
				_lost()
			else:
				status = "Couldn't reach %s" % str(_join_at.get("ip", "the table"))
				_leave_quietly()
				changed.emit()
	if role == "guest" and _retry.has("since") and now0 - int(_retry.since) > REJOIN_MS:
		# Back after a restart, but the table didn't answer (it ended, or moved Wi-Fi): stop trying.
		var was := table_name
		_retry = {}
		_leave_quietly()
		status = "Couldn't get back to %s. Join it again if it's still going." % was
		changed.emit()
	if role == "guest" and _tcp == null and not _retry.is_empty() and now0 - int(_retry.get("at", 0)) > RETRY_MS:
		_retry["at"] = now0
		_connect(str(_retry.ip), int(_retry.port))

# Away long enough for the table to be on another map by now: covered until it's here again.
func _map_out() -> void:
	if role != "guest" or not map_in:
		return
	map_in = false
	map_changed.emit()  # an upright phone's open Map screen too (the review, 2026-12-23: it kept the old one)

# A laptop that slept: Windows and Linux don't say so (no PAUSED), but the clock on the wall jumped.
var _wall_at := 0.0

func _slept() -> void:
	var wall := Time.get_unix_time_from_system()
	if _wall_at > 0.0 and wall - _wall_at > AWAY_COVER_S and role == "guest" and status.begins_with("At "):
		_map_out()
		if _tcp != null:
			_tcp.disconnect_from_host()  # the host has let go of it by now: a fresh one, and the map with it
			_tcp = null
		_retry = {"ip": str(_join_at.get("ip", "")), "port": int(_join_at.get("port", GAME_PORT)), "at": 0}
	_wall_at = wall

# Android pauses the app with the screen off or another app in front, and its code stops: say
# so first, so the table keeps this spot; on waking, get back in at once.
func _notification(what: int) -> void:
	if as_dev != "":
		return  # a test player sleeps and wakes with the host's own device
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if role == "" and _udp != null:
			_udp.close()  # nobody looks for a table with the screen off: the phone's Wi-Fi can rest (_process asks again)
			_udp = null
		_paused_at = Time.get_ticks_msec()
		_paused_wall = Time.get_unix_time_from_system()
		_turn_keep()
		if role == "guest" and status.begins_with("At "):
			_save_seat()  # the system may end the app while it's away
		if role == "guest" and _tcp != null and status.begins_with("At "):
			_queue(_out, {"t": "away"})
			_flush(_tcp, _out, 1 << 30)
		elif role == "host":
			_host_away = true
			for id in peers:
				if peers[id].state == "in":
					_send_to(peers[id], {"t": "away"})
					_flush(peers[id].tcp, peers[id].out, 1 << 30)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		var now := Time.get_ticks_msec()
		var gone := Time.get_unix_time_from_system() - _paused_wall if _paused_wall > 0.0 else 0.0
		var long := _paused_at > 0 and (now - _paused_at > 5000 or gone > 5.0)
		if gone > AWAY_COVER_S:
			_map_out()
		if _paused_at > 0 and (now - _paused_at > AWAY_CALL_MS or gone * 1000.0 > AWAY_CALL_MS):
			_back_ms = now  # your turn, or your move: said again (_back_tick)
			_woke_ms = now
		_paused_at = 0
		_paused_wall = 0.0
		_wall_at = Time.get_unix_time_from_system()
		_watch_since = now
		if role == "guest":
			_heard = now
			if _tcp != null and status.begins_with("At "):
				if long or _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
					# The connection may have died while asleep: a fresh one, straight back in.
					_tcp.disconnect_from_host()
					_tcp = null
					_retry = {"ip": str(_join_at.get("ip", "")), "port": int(_join_at.get("port", GAME_PORT)), "at": 0}
				else:
					_queue(_out, {"t": "here"})
		elif role == "host":
			_host_away = false
			for id in peers:
				peers[id].heard = now  # nobody went quiet: this device was asleep
				if peers[id].state == "in":
					_send_to(peers[id], {"t": "here"})
			_send_tokens()

# This device's address on the Wi-Fi, for typing in by hand when a router hides the list.
static func my_address() -> String:
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.split(".")[1]) >= 16 and int(a.split(".")[1]) <= 31):
			return a
	return ""
