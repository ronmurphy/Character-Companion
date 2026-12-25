# A monster the DM hides by hand (the user's picks A, B and D, 2026-12-25: mockups/shots/app/hide-monster-options.jpg):
# "Hide from players" in the map's hold menu (ui/map_menu.gd), a dimmed token with a crossed eye on the DM's map (one
# tap on the eye shows it: the ambush), and an encounter that waits hidden (ui/enc_place.gd).
# The token's own "hide": true, so it travels and is saved with the map. What the players don't get is decided where
# the fog's is: ui/fx/map_shade.gd hides() and veiled(), ui/map_view.gd _fog_hides. In a fight it's their "?".
extends RefCounted

const K := preload("res://ui/kit.gd")
const TokenCopy := preload("res://core/token_copy.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const MonsterNames := preload("res://core/monster_names.gd")

# Can the DM hide it: a monster, an NPC or a plain token, never a player's (nor what they summoned).
static func can_hide(tk: Dictionary) -> bool:
	return TokenCopy.can_copy(tk) and not tk.has("of")

# The hidden ones that came with it: its encounter's, else those hidden one by one.
static func group(toks: Array, tk: Dictionary) -> Array:
	return toks.filter(func(x): return MapShade.veiled(x) and str(x.get("enc", "")) == str(tk.get("enc", "")))

# Hide or show these tokens on every player's map.
static func put(mv, list: Array, on: bool) -> void:
	for tk in list:
		# (As it is on the map now: at someone else's table each change brings the DM new copies, and an Undo held the old one.)
		mv._fresh(tk)["hide"] = on  # false is kept: a DM who isn't the host sends the change (core/table_net.gd _dm_tokens)
	mv._changed()
	mv._canvas.queue_redraw()

static func hide(mv, tk: Dictionary) -> void:
	put(mv, [tk], true)
	mv.map_note("%s is hidden. Tap the eye to show it. Until then the players' maps don't have it." % _name(tk), func(): put(mv, [tk], false))

# Shown: the note offers the others that waited with it, else Undo.
static func show(mv, tk: Dictionary) -> void:
	put(mv, [tk], false)
	var rest := group(mv._tokens(), tk)
	if rest.is_empty():
		mv.map_note("The players see %s now." % _name(tk), func(): put(mv, [tk], true))
	else:
		mv.map_note("The players see %s now. %s." % [_name(tk), "1 more is hidden" if rest.size() == 1 else "%d more are hidden" % rest.size()], show_all.bind(mv, tk), 10.0,
			"Show it" if rest.size() == 1 else "Show all")

static func show_all(mv, tk: Dictionary) -> void:
	var list := group(mv._tokens(), tk)
	if list.is_empty():
		return
	put(mv, list, false)
	mv.map_note("The players see %s now." % (_name(list[0]) if list.size() == 1 else "all %d of them" % list.size()), func(): put(mv, list, true))

static func _name(tk: Dictionary) -> String:
	var n := MonsterNames.short(str(tk.get("name", "")))
	return n if n != "" else "It"

# ---------- the eye ----------

# Where a token's eye sits, {at, r}: on its upper right edge, and past it when the token is small, so
# there's room left to tap the token.
static func spot(mid: Vector2, tok_r: float) -> Dictionary:
	var r := clampf(tok_r * 0.4, 9 * K.S, 16 * K.S)
	return {"at": mid + Vector2(1, -1).normalized() * maxf(tok_r, 16 * K.S), "r": r}

# The hidden token whose eye is under p (screen), -1 for none. mids: [[index, middle, radius]]; others: every token's
# middle, since on small squares an eye lies over the neighbour, and a tap nearer the neighbour's middle is for it.
static func under(p: Vector2, mids: Array, others := []) -> int:
	var best := -1
	var best_d := INF
	for m in mids:
		var s := spot(m[1], m[2])
		var d := p.distance_to(s.at)
		if d <= float(s.r) + 7 * K.S and d < best_d and d < p.distance_to(m[1]) and not others.any(func(o): return p.distance_to(o) < d):
			best = int(m[0])
			best_d = d
	return best

# A player who's hidden (core/hide.gd; the user's pick 2, 2026-12-10: mockups/shots/app/stealth-options.jpg), on every
# screen: a pale dashed ring, and a crossed eye with their Stealth total, what a creature's Perception must reach.
const HID := Color(0.86, 0.88, 0.96)

static func draw_hid(c: Control, t: Dictionary, mid: Vector2, tok_r: float, n: int) -> void:
	for k in 14:
		for w in [[Color(0, 0, 0, 0.6), 4.0], [HID, 2.2]]:
			c.draw_arc(mid, tok_r + 1.5 * K.S, k * TAU / 14.0, (k + 0.6) * TAU / 14.0, 6, w[0], w[1] * K.S, true)
	var r := clampf(tok_r * 0.4, 9 * K.S, 14 * K.S)
	var fs := int(r * 1.15)
	var f: Font = t.fb
	var tw := f.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := mid + Vector2(1, -1).normalized() * maxf(tok_r, 16 * K.S) + Vector2(0, -r * 0.3)
	var box := Rect2(at - Vector2(r, r), Vector2(r * 2.35 + tw + r * 0.6, r * 2.0))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.1, 0.16, 0.95)
	sb.set_corner_radius_all(int(r))
	sb.border_color = HID
	sb.set_border_width_all(maxi(1, int(1.4 * K.S)))
	c.draw_style_box(sb, box)
	var eye := at + Vector2(r * 0.25, 0)
	K.draw_glyph(c, "eye", HID, r * 1.5 / K.S, 0.78, eye)
	c.draw_line(eye + Vector2(-r, r) * 0.55, eye + Vector2(r, -r) * 0.55, HID, r * 0.15, true)
	c.draw_string(f, Vector2(at.x + r * 1.3, box.get_center().y + fs * 0.36), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, HID)

# mark: only a mark, where a tap doesn't show it (the phone held upright): the eye's colours the other way round.
static func draw(c: Control, t: Dictionary, mid: Vector2, tok_r: float, ring := true, mark := false) -> void:
	for k in 14 if ring else 0:  # a dashed ring: here for you, not for them
		c.draw_arc(mid, tok_r + 1.5 * K.S, k * TAU / 14.0, (k + 0.6) * TAU / 14.0, 6, t.accent, 2.2 * K.S, true)
	var s := spot(mid, tok_r)
	var r: float = s.r
	c.draw_circle(s.at, r + 1.5 * K.S, Color(0, 0, 0, 0.7), true, -1, true)
	var ink: Color = t.accent if mark else t.bg.fill2
	c.draw_circle(s.at, r, t.bg.fill2 if mark else t.accent, true, -1, true)
	K.draw_glyph(c, "eye", ink, r * 1.7 / K.S, 0.78, s.at)
	c.draw_line(s.at + Vector2(-r, r) * 0.52, s.at + Vector2(r, -r) * 0.52, ink, r * 0.14, true)
