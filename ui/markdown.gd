# The agent's replies are short Markdown: **bold**, *italics*, `code`, lists, [links](https://…),
# and the odd heading. This turns that into a RichTextLabel (BBCode) in the sheet's fonts, so the
# chat shows it tidily. Links open in the browser (http/https only); anything else stays text.
extends RefCounted

const K := preload("res://ui/kit.gd")

# Markdown → BBCode. Square brackets in the text are escaped, so the agent can't add BBCode of its own.
static func to_bbcode(md: String, link_col: Color) -> String:
	var out := []
	var in_code := false
	for raw in md.replace("\r", "").split("\n"):
		var line: String = raw
		if line.strip_edges().begins_with("```"):
			in_code = not in_code
			continue
		if in_code:
			out.append("[code]" + _esc(line) + "[/code]")
			continue
		var s := line.strip_edges()
		var head := RegEx.create_from_string("^#{1,6}\\s+(.*)$").search(s)
		if head:
			out.append("[b]" + _inline(head.get_string(1), link_col) + "[/b]")
			continue
		var item := RegEx.create_from_string("^(\\s*)[-*+]\\s+(.*)$").search(line)
		if item:
			var depth := mini(item.get_string(1).length() / 2, 3)
			out.append("  ".repeat(depth) + "•  " + _inline(item.get_string(2), link_col))
			continue
		var num := RegEx.create_from_string("^(\\s*)(\\d+)[.)]\\s+(.*)$").search(line)
		if num:
			out.append(num.get_string(2) + ".  " + _inline(num.get_string(3), link_col))
			continue
		if RegEx.create_from_string("^(-{3,}|\\*{3,}|_{3,})$").search(s):
			out.append("")
			continue
		if s.begins_with("> "):
			out.append("[i]" + _inline(s.substr(2), link_col) + "[/i]")
			continue
		if s.begins_with("|") and s.ends_with("|"):
			if RegEx.create_from_string("^\\|[\\s:|-]+\\|$").search(s):
				continue
			out.append(_inline(" · ".join(Array(s.trim_prefix("|").trim_suffix("|").split("|")).map(func(c): return str(c).strip_edges())), link_col))
			continue
		out.append(_inline(line, link_col))
	# Blank lines go: each line is a paragraph, with a small gap between (label's paragraph_separation).
	var bb := "\n".join(out.filter(func(x): return str(x).strip_edges() != ""))
	return bb.strip_edges()

static func _esc(t: String) -> String:
	return t.replace("[", "\u0002").replace("]", "\u0003").replace("\u0002", "[lb]").replace("\u0003", "[rb]")

# One line: escape it, then links, code, bold and italics.
static func _inline(t: String, link_col: Color) -> String:
	var codes := []
	var code_re := RegEx.create_from_string("`([^`]+)`")
	while true:
		var m := code_re.search(t)
		if m == null:
			break
		codes.append(m.get_string(1))
		t = t.substr(0, m.get_start()) + "\u0004%d\u0004" % (codes.size() - 1) + t.substr(m.get_end())
	# Links: [text](http…) and bare http… addresses.
	var links := []
	var link_re := RegEx.create_from_string("\\[([^\\]]+)\\]\\((https?://[^\\s)]+)\\)|(https?://[^\\s<>()\\[\\]]+[^\\s<>()\\[\\].,;:!?'\"])")
	var at := 0
	var t2 := ""
	for m in link_re.search_all(t):
		t2 += t.substr(at, m.get_start() - at)
		var label := m.get_string(1) if m.get_string(1) != "" else m.get_string(3)
		var url := m.get_string(2) if m.get_string(2) != "" else m.get_string(3)
		links.append([label, url])
		t2 += "\u0005%d\u0005" % (links.size() - 1)
		at = m.get_end()
	t = _esc(t2 + t.substr(at))
	t = RegEx.create_from_string("\\*\\*(.+?)\\*\\*|__(.+?)__").sub(t, "[b]$1$2[/b]", true)
	t = RegEx.create_from_string("(?<![\\w*])\\*(?!\\s)(.+?)(?<!\\s)\\*(?![\\w*])|(?<!\\w)_(?!\\s)(.+?)(?<!\\s)_(?!\\w)").sub(t, "[i]$1$2[/i]", true)
	for i in links.size():
		var url: String = links[i][1]
		var label := _esc(links[i][0])
		t = t.replace("\u0005%d\u0005" % i, "[url=%s][color=#%s][u]%s[/u][/color][/url]" % [url.replace("]", "%5D").replace("[", "%5B"), link_col.to_html(false), label])
	for i in codes.size():
		t = t.replace("\u0004%d\u0004" % i, "[code]" + _esc(codes[i]) + "[/code]")
	return t

# A wrapping label for one reply.
static func label(md: String, f: Font, size: float, col: Color, link_col: Color) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	r.selection_enabled = false
	r.add_theme_font_override("normal_font", f)
	r.add_theme_font_override("bold_font", _weighted(f, 200))
	# The sheet's fonts have no italic, and a slanted copy renders unevenly, so *emphasis* is a
	# touch heavier instead.
	r.add_theme_font_override("italics_font", _weighted(f, 100))
	r.add_theme_font_override("bold_italics_font", _weighted(f, 250))
	r.add_theme_font_override("mono_font", f)
	for k in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]:
		r.add_theme_font_size_override(k, int(size * K.S))
	r.add_theme_color_override("default_color", col)
	r.add_theme_constant_override("line_separation", int(3 * K.S))
	r.add_theme_constant_override("paragraph_separation", int(7 * K.S))
	r.text = to_bbcode(md, link_col)
	r.meta_clicked.connect(func(meta):
		var u := str(meta)
		if u.begins_with("https://") or u.begins_with("http://"):
			OS.shell_open(u))
	return r

static func _weighted(f: Font, more: int) -> Font:
	if not (f is FontVariation):
		return f
	var fv: FontVariation = f.duplicate()
	var w := 0
	for k in fv.variation_opentype:
		if k == K.tag("wght"):
			w = int(fv.variation_opentype[k])
	var vo: Dictionary = fv.variation_opentype.duplicate()
	vo[K.tag("wght")] = mini((w if w > 0 else 400) + more, 900)
	fv.variation_opentype = vo
	return fv
