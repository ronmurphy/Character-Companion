# A PDF's words with their places, read inside the app: a phone has no pdftotext. Made for D&D
# Beyond's character sheet PDF (the user, 2026-12-08: "all of the players use DND beyond, so either
# the public link trick or the PDF import is how they will bring their characters over"), which
# PDFsharp writes as the page's own text plus form widgets drawn by their appearance streams.
# `read` gives what core/import_pdf.gd reads from `pdftotext -bbox`: one array of words per page,
# each {x, y, r, b, t} in points from the page's top left corner, split and boxed the way pdftotext
# does it (a space, or a gap over a tenth of the font size, ends a word; a word's box runs from the
# font's ascent to its descent at its first letter).
# Reads: cross-reference tables and streams (or, when they're broken, every "n 0 obj" in the file),
# object streams, FlateDecode (with PNG predictors), ASCIIHex, ASCII85; fonts with ToUnicode maps,
# WinAnsi and Standard encodings with Differences, CID fonts' /W widths, PDF's standard fonts
# (core/pdf_metrics.gd); form XObjects and the widgets' appearances. Not: encrypted PDFs, rotated
# pages, vertical text, scanned pictures of text.
extends RefCounted

const Met := preload("res://core/pdf_metrics.gd")

# pdftotext's rules for words (poppler's TextOutputDev), as fractions of the font size.
const WORD_GAP := 0.1  # a gap wider than this ends a word
const OVERLAP := 0.2  # a letter this far back over the last one ends a word too
const JOIN_GAP := 0.03  # two pieces drawn one after the other, this close, are one word again

# The words of each page, or an error: {"pages": [[{x, y, r, b, t}, ...], ...], "error": ""}.
static func read(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 8 or Doc.find_in(bytes, "%PDF", 0) < 0 or Doc.find_in(bytes, "%PDF", 0) > 1024:
		return {"pages": [], "error": "That file isn't a PDF."}
	if Doc.find_in(bytes.slice(maxi(0, bytes.size() - 2048)), "%%EOF", 0) < 0:
		return {"pages": [], "error": "This PDF looks cut short: it didn't finish downloading. Download it again from D&D Beyond."}
	var doc := Doc.new(bytes)
	if not doc.open():
		return {"pages": [], "error": doc.error if doc.error != "" else "The PDF couldn't be read."}
	var pages := []
	for pg in doc.pages():
		pages.append(doc.page_words(pg))
	if pages.is_empty():
		return {"pages": [], "error": "The PDF has no pages."}
	return {"pages": pages, "error": ""}

# ---------- reading the file's objects ----------

# A bare word in the file (an operator in a content stream, "obj", "R", ">>"); "" is the end.
class Op:
	var w: String
	func _init(s: String) -> void:
		w = s

class Lex:
	var s: PackedByteArray
	var p := 0
	var n := 0

	func _init(b: PackedByteArray, at := 0) -> void:
		s = b
		p = at
		n = b.size()

	func ws() -> void:
		while p < n:
			var c := s[p]
			if c == 32 or c == 10 or c == 13 or c == 9 or c == 12 or c == 0:
				p += 1
			elif c == 37:  # a comment
				while p < n and s[p] != 10 and s[p] != 13:
					p += 1
			else:
				return

	static func delim(c: int) -> bool:
		return c == 32 or c == 10 or c == 13 or c == 9 or c == 12 or c == 0 or c == 40 or c == 41 or c == 60 \
			or c == 62 or c == 91 or c == 93 or c == 123 or c == 125 or c == 47 or c == 37

	func word() -> String:
		var a := p
		while p < n and not delim(s[p]):
			p += 1
		return s.slice(a, p).get_string_from_ascii()

	# The next object: numbers, names (StringName), strings (PackedByteArray), arrays, dictionaries
	# (String keys), references (Vector2i, only when `refs`), true/false/null; any other word an Op.
	func next(refs := true) -> Variant:
		ws()
		if p >= n:
			return Op.new("")
		var c := s[p]
		if c == 47:
			p += 1
			var w := word()
			return StringName(Doc.unhash(w) if w.contains("#") else w)
		if c == 40:
			return lit()
		if c == 60:
			if p + 1 < n and s[p + 1] == 60:
				p += 2
				return dict(refs)
			return hexs()
		if c == 91:
			p += 1
			var a := []
			while true:
				var v = next(refs)
				if v is Op:
					if v.w == "]" or v.w == "":
						break
					continue
				a.append(v)
			return a
		if c == 93:
			p += 1
			return Op.new("]")
		if c == 62:
			p += 2 if p + 1 < n and s[p + 1] == 62 else 1
			return Op.new(">>")
		if c == 123 or c == 125 or c == 41:
			p += 1
			return Op.new(char(c))
		var w := word()
		if w == "":
			p += 1
			return Op.new("?")
		var f := w.unicode_at(0)
		if (f >= 48 and f <= 57) or f == 43 or f == 45 or f == 46:
			if w.is_valid_int():
				var v := w.to_int()
				if refs and v >= 0:
					var save := p
					ws()
					var a := p
					while p < n and s[p] >= 48 and s[p] <= 57:
						p += 1
					if p > a:
						var g := s.slice(a, p).get_string_from_ascii().to_int()
						ws()
						if p < n and s[p] == 82 and (p + 1 >= n or delim(s[p + 1])):
							p += 1
							return Vector2i(v, g)
					p = save
				return v
			return w.to_float()
		if w == "true":
			return true
		if w == "false":
			return false
		if w == "null":
			return null
		return Op.new(w)

	func dict(refs: bool) -> Dictionary:
		var d := {}
		while true:
			var k = next(refs)
			if k is Op:
				break
			if typeof(k) != TYPE_STRING_NAME:
				continue
			var v = next(refs)
			if v is Op:
				if v.w == ">>" or v.w == "":
					break
				v = null
			d[String(k)] = v
		return d

	func lit() -> PackedByteArray:
		p += 1
		var out := PackedByteArray()
		var depth := 1
		while p < n:
			var c := s[p]
			p += 1
			if c == 92:
				if p >= n:
					break
				var e := s[p]
				p += 1
				if e == 110:
					out.append(10)
				elif e == 114:
					out.append(13)
				elif e == 116:
					out.append(9)
				elif e == 98:
					out.append(8)
				elif e == 102:
					out.append(12)
				elif e == 13:
					if p < n and s[p] == 10:
						p += 1
				elif e == 10:
					pass
				elif e >= 48 and e <= 55:
					var v := e - 48
					for k in 2:
						if p < n and s[p] >= 48 and s[p] <= 55:
							v = v * 8 + s[p] - 48
							p += 1
					out.append(v & 255)
				else:
					out.append(e)
			elif c == 40:
				depth += 1
				out.append(c)
			elif c == 41:
				depth -= 1
				if depth == 0:
					break
				out.append(c)
			else:
				out.append(c)
		return out

	func hexs() -> PackedByteArray:
		p += 1
		var out := PackedByteArray()
		var hi := -1
		while p < n:
			var c := s[p]
			p += 1
			if c == 62:
				break
			var v := Doc.hexval(c)
			if v < 0:
				continue
			if hi < 0:
				hi = v
			else:
				out.append(hi * 16 + v)
				hi = -1
		if hi >= 0:
			out.append(hi * 16)
		return out

class Doc:
	const LOCKED := "This PDF is locked (encrypted), so the app can't read it. Download it again from D&D Beyond."
	var buf: PackedByteArray
	var xref := {}  # object number -> byte offset
	var in_stm := {}  # object number -> Vector2i(its object stream, index)
	var cache := {}  # object number -> the object
	var root = null
	var error := ""
	var scanned := false
	var fonts := {}
	# One page being read: its words, the word growing, the letters' running count.
	var words := []
	var cur = null
	var cpos := 0
	var last_overlap := false
	var box := [0.0, 0.0, 612.0, 792.0]
	var depth := 0

	func _init(b: PackedByteArray) -> void:
		buf = b

	static func find_in(b: PackedByteArray, pat: String, from := 0) -> int:
		var pb := pat.to_ascii_buffer()
		var i := b.find(pb[0], from)
		while i >= 0 and i + pb.size() <= b.size():
			if b.slice(i, i + pb.size()) == pb:
				return i
			i = b.find(pb[0], i + 1)
		return -1

	static func rfind_in(b: PackedByteArray, pat: String) -> int:
		var pb := pat.to_ascii_buffer()
		var i := b.size() - pb.size()
		while i >= 0:
			if b[i] == pb[0] and b.slice(i, i + pb.size()) == pb:
				return i
			i -= 1
		return -1

	static func hexval(c: int) -> int:
		if c >= 48 and c <= 57:
			return c - 48
		if c >= 65 and c <= 70:
			return c - 55
		if c >= 97 and c <= 102:
			return c - 87
		return -1

	static func unhash(w: String) -> String:
		var out := PackedByteArray()
		var b := w.to_utf8_buffer()
		var i := 0
		while i < b.size():
			if b[i] == 35 and i + 2 < b.size() and hexval(b[i + 1]) >= 0 and hexval(b[i + 2]) >= 0:
				out.append(hexval(b[i + 1]) * 16 + hexval(b[i + 2]))
				i += 3
			else:
				out.append(b[i])
				i += 1
		return out.get_string_from_utf8()

	func open() -> bool:
		if find_in(buf, "/Encrypt", 0) >= 0 and _encrypted():
			error = LOCKED
			return false
		if not _read_xref() or not _root_ok():
			xref.clear()
			in_stm.clear()
			cache.clear()
			_scan()
		if error != "":
			return false
		return _root_ok()

	# "/Encrypt" in a trailer or cross-reference stream (not just anywhere: a character's notes could say it).
	func _encrypted() -> bool:
		var i := find_in(buf, "/Encrypt", 0)
		while i >= 0:
			var j := maxi(0, i - 600)
			var near := buf.slice(j, i)
			if find_in(near, "trailer", 0) >= 0 or find_in(near, "/XRef", 0) >= 0:
				return true
			i = find_in(buf, "/Encrypt", i + 8)
		return false

	func _root_ok() -> bool:
		var cat = r(root)
		return cat is Dictionary and r(cat.get("Pages")) is Dictionary

	func _read_xref() -> bool:
		var sx := rfind_in(buf, "startxref")
		if sx < 0:
			return false
		var off = Lex.new(buf, sx + 9).next(false)
		var seen := {}
		while typeof(off) == TYPE_INT and off > 0 and off < buf.size() and not seen.has(off):
			seen[off] = true
			var lx := Lex.new(buf, off)
			lx.ws()
			var trailer = null
			if find_in(buf.slice(lx.p, lx.p + 4), "xref") == 0:
				lx.p += 4
				while true:
					var first = lx.next(false)
					if typeof(first) != TYPE_INT:
						break
					var count = lx.next(false)
					if typeof(count) != TYPE_INT:
						break
					for i in count:
						var o = lx.next(false)
						lx.next(false)
						var t = lx.next(false)
						var num: int = first + i
						if xref.has(num) or in_stm.has(num) or not (t is Op):
							continue
						xref[num] = o if t.w == "n" and typeof(o) == TYPE_INT else -1
				trailer = lx.next(true)
				if trailer is Dictionary and typeof(trailer.get("XRefStm")) == TYPE_INT:
					var hy = _obj_at(trailer.XRefStm)
					if hy is Dictionary:
						_xref_stream(hy)
			else:
				trailer = _obj_at(lx.p)
				if not (trailer is Dictionary) or not trailer.has("_raw"):
					return false
				_xref_stream(trailer)
			if not (trailer is Dictionary):
				return false
			if trailer.has("Encrypt"):
				error = LOCKED
				return false
			if root == null:
				root = trailer.get("Root")
			off = trailer.get("Prev")
		return not xref.is_empty() and root != null

	func _xref_stream(d: Dictionary) -> void:
		var data := decode(d)
		var w: Array = r(d.get("W", [1, 2, 1]))
		if w.size() < 3:
			return
		var idx = r(d.get("Index", [0, r(d.get("Size", 0))]))
		var step: int = int(w[0]) + int(w[1]) + int(w[2])
		var at := 0
		for k in range(0, idx.size() - 1, 2):
			for i in int(idx[k + 1]):
				if at + step > data.size():
					return
				var f := [1 if int(w[0]) == 0 else 0, 0, 0]
				var q := at
				for j in 3:
					var v := 0
					for _b in int(w[j]):
						v = v * 256 + data[q]
						q += 1
					if int(w[j]) > 0:
						f[j] = v
				at += step
				var num: int = int(idx[k]) + i
				if xref.has(num) or in_stm.has(num):
					continue
				if f[0] == 1:
					xref[num] = f[1]
				elif f[0] == 2:
					in_stm[num] = Vector2i(f[1], f[2])
				else:
					xref[num] = -1

	# No usable cross-reference: every "n g obj" in the file, the later one winning.
	func _scan() -> void:
		scanned = true
		var i := find_in(buf, "obj", 0)
		while i >= 0:
			var j := i - 1
			while j >= 0 and Lex.delim(buf[j]) and buf[j] != 47:
				j -= 1
			var ge := j
			while j >= 0 and buf[j] >= 48 and buf[j] <= 57:
				j -= 1
			if j < ge and j >= 0 and (buf[j] == 32 or buf[j] == 10 or buf[j] == 13):
				var k := j
				while k >= 0 and (buf[k] == 32 or buf[k] == 10 or buf[k] == 13):
					k -= 1
				var ne := k
				while k >= 0 and buf[k] >= 48 and buf[k] <= 57:
					k -= 1
				if k < ne:
					xref[buf.slice(k + 1, ne + 1).get_string_from_ascii().to_int()] = k + 1
			i = find_in(buf, "obj", i + 3)
		# The catalog: the trailer's /Root, else the object that says /Type /Catalog.
		var tr := rfind_in(buf, "trailer")
		if tr >= 0:
			var t = Lex.new(buf, tr + 7).next(true)
			if t is Dictionary:
				if t.has("Encrypt"):
					error = LOCKED
					return
				root = t.get("Root")
		if not _root_ok():
			for num in xref:
				var o = r(Vector2i(num, 0))
				if o is Dictionary and str(o.get("Type", "")) == "Catalog":
					root = Vector2i(num, 0)
					break
			# Object streams found by the scan.
			for num in xref.keys():
				var o = r(Vector2i(num, 0))
				if o is Dictionary and str(o.get("Type", "")) == "ObjStm":
					_load_stm(num)

	func _obj_at(off: int) -> Variant:
		var lx := Lex.new(buf, off)
		var num = lx.next(false)
		lx.next(false)
		var kw = lx.next(false)
		if typeof(num) != TYPE_INT or not (kw is Op and kw.w == "obj"):
			return null
		var v = lx.next(true)
		if v is Dictionary:
			var save := lx.p
			var k = lx.next(false)
			if k is Op and k.w == "stream":
				var a := lx.p
				if a < buf.size() and buf[a] == 13:
					a += 1
				if a < buf.size() and buf[a] == 10:
					a += 1
				var ln = v.get("Length")
				if ln is Vector2i:
					ln = r(ln)
				var e := -1
				if typeof(ln) == TYPE_INT and ln >= 0 and a + ln <= buf.size():
					var chk := Lex.new(buf, a + ln)
					chk.ws()
					if find_in(buf.slice(chk.p, chk.p + 9), "endstream") == 0:
						e = a + ln
				if e < 0:
					e = find_in(buf, "endstream", a)
					if e < 0:
						e = buf.size()
					while e > a and (buf[e - 1] == 10 or buf[e - 1] == 13):
						e -= 1
				v["_raw"] = buf.slice(a, e)
			else:
				lx.p = save
		return v

	func _load_stm(num: int) -> void:
		var st = r(Vector2i(num, 0))
		if not (st is Dictionary) or not st.has("_raw"):
			return
		var data := decode(st)
		var lx := Lex.new(data)
		var nums := []
		for i in int(r(st.get("N", 0))):
			var a = lx.next(false)
			var b = lx.next(false)
			if typeof(a) != TYPE_INT or typeof(b) != TYPE_INT:
				break
			nums.append([a, b])
		var first := int(r(st.get("First", 0)))
		for e in nums:
			if cache.get(e[0]) == null:  # not read yet, or the one being read
				cache[e[0]] = Lex.new(data, first + e[1]).next(true)

	# An object, following a reference (once: a reference to a reference is rare).
	func r(v) -> Variant:
		if not (v is Vector2i):
			return v
		var num: int = v.x
		if cache.has(num):
			return cache[num]
		cache[num] = null  # a loop of references reads as null
		var o = null
		if in_stm.has(num):
			_load_stm(in_stm[num].x)
			o = cache.get(num)
		elif int(xref.get(num, -1)) >= 0:
			o = _obj_at(xref[num])
			if o == null and not scanned:
				scanned = true
				var keep := xref.duplicate()
				_scan()
				for k in keep:
					if not xref.has(k):
						xref[k] = keep[k]
				if int(xref.get(num, -1)) >= 0:
					o = _obj_at(xref[num])
		cache[num] = o
		return o

	func decode(d: Dictionary) -> PackedByteArray:
		var data: PackedByteArray = d.get("_raw", PackedByteArray())
		var f = r(d.get("Filter"))
		var parms = r(d.get("DecodeParms", d.get("DP")))
		var fl: Array = f if f is Array else ([f] if f != null else [])
		for i in fl.size():
			var pr = r(parms[i]) if parms is Array and i < parms.size() else parms
			var name := str(r(fl[i]))
			if name == "FlateDecode" or name == "Fl":
				if data.size() < 2 or data[0] & 15 != 8 or (data[0] * 256 + data[1]) % 31 != 0:
					return PackedByteArray()  # not zlib: damaged
				data = data.decompress_dynamic(-1, FileAccess.COMPRESSION_DEFLATE)
				if pr is Dictionary and int(r(pr.get("Predictor", 1))) >= 10:
					data = _png(data, pr)
			elif name == "ASCIIHexDecode" or name == "AHx":
				var lx := Lex.new(("<" + data.get_string_from_ascii().split(">")[0] + ">").to_ascii_buffer())
				data = lx.hexs()
			elif name == "ASCII85Decode" or name == "A85":
				data = _a85(data)
			else:
				return PackedByteArray()  # pictures (DCT, CCITT...) and the rest: no text in them
		return data

	func _png(data: PackedByteArray, pr: Dictionary) -> PackedByteArray:
		var cols := int(r(pr.get("Columns", 1))) * int(r(pr.get("Colors", 1))) * int(r(pr.get("BitsPerComponent", 8))) / 8
		var bpp := maxi(1, int(r(pr.get("Colors", 1))) * int(r(pr.get("BitsPerComponent", 8))) / 8)
		var out := PackedByteArray()
		var prev := PackedByteArray()
		prev.resize(cols)
		var i := 0
		while i + 1 + cols <= data.size():
			var t := data[i]
			var row := data.slice(i + 1, i + 1 + cols)
			for x in cols:
				var a := row[x - bpp] if x >= bpp else 0
				var b := prev[x]
				var c := prev[x - bpp] if x >= bpp else 0
				var v := row[x]
				if t == 1:
					v += a
				elif t == 2:
					v += b
				elif t == 3:
					v += (a + b) / 2
				elif t == 4:
					var pa := absi(b - c)
					var pb := absi(a - c)
					var pc := absi(a + b - 2 * c)
					v += a if pa <= pb and pa <= pc else (b if pb <= pc else c)
				row[x] = v & 255
			out.append_array(row)
			prev = row
			i += 1 + cols
		return out

	func _a85(data: PackedByteArray) -> PackedByteArray:
		var out := PackedByteArray()
		var group := []
		for c in data:
			if c == 126:
				break
			if c == 122 and group.is_empty():
				out.append_array(PackedByteArray([0, 0, 0, 0]))
				continue
			if c < 33 or c > 117:
				continue
			group.append(c - 33)
			if group.size() == 5:
				var v := 0
				for g in group:
					v = v * 85 + g
				out.append_array(PackedByteArray([(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255]))
				group.clear()
		if group.size() > 1:
			var k := group.size()
			while group.size() < 5:
				group.append(84)
			var v := 0
			for g in group:
				v = v * 85 + g
			var bs := PackedByteArray([(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255])
			out.append_array(bs.slice(0, k - 1))
		return out

	# ---------- pages ----------

	func pages() -> Array:
		var out := []
		_walk(r(r(root).get("Pages")), {}, out, 0)
		return out

	func _walk(node, inh: Dictionary, out: Array, d: int) -> void:
		if not (node is Dictionary) or d > 40:
			return
		var h := inh.duplicate()
		for k in ["Resources", "MediaBox", "CropBox"]:
			if node.has(k):
				h[k] = node[k]
		var kids = r(node.get("Kids"))
		if kids is Array and str(node.get("Type", "Pages")) != "Page":
			for k in kids:
				_walk(r(k), h, out, d + 1)
		else:
			var page: Dictionary = node.duplicate()
			page["_res"] = r(h.get("Resources", {}))
			var bx = r(h.get("CropBox", h.get("MediaBox", [0, 0, 612, 792])))
			page["_box"] = bx if bx is Array and bx.size() == 4 else [0, 0, 612, 792]
			out.append(page)

	func page_words(pg: Dictionary) -> Array:
		words = []
		cur = null
		cpos = 0
		last_overlap = false
		var bx: Array = pg._box.map(func(v): return float(r(v)))
		box = [minf(bx[0], bx[2]), minf(bx[1], bx[3]), maxf(bx[0], bx[2]), maxf(bx[1], bx[3])]
		var res = pg._res if pg._res is Dictionary else {}
		var cs = r(pg.get("Contents"))
		var data := PackedByteArray()
		for part in (cs if cs is Array else [cs]):
			var st = r(part)
			if st is Dictionary:
				data.append_array(decode(st))
				data.append(10)
		depth = 0
		_run(data, res, [1.0, 0.0, 0.0, 1.0, 0.0, 0.0])
		# The widgets and other annotations, drawn by their appearance streams (as pdftotext does).
		var annots = r(pg.get("Annots"))
		if annots is Array:
			for a in annots:
				var an = r(a)
				if not (an is Dictionary) or int(r(an.get("F", 0))) & 2:
					continue
				var ap = r(an.get("AP"))
				if not (ap is Dictionary):
					continue
				var form = r(ap.get("N"))
				if form is Dictionary and not form.has("_raw"):
					form = r(form.get(str(r(an.get("AS", "")))))  # a check box: the state it's in
				var rect = r(an.get("Rect"))
				if form is Dictionary and form.has("_raw") and rect is Array and rect.size() == 4:
					_form(form, res, _annot_matrix(form, rect.map(func(v): return float(r(v)))))
		_end_word()
		return _joined(words)

	static func mul(a: Array, b: Array) -> Array:
		return [a[0] * b[0] + a[1] * b[2], a[0] * b[1] + a[1] * b[3], a[2] * b[0] + a[3] * b[2], a[2] * b[1] + a[3] * b[3],
			a[4] * b[0] + a[5] * b[2] + b[4], a[4] * b[1] + a[5] * b[3] + b[5]]

	func _nums(a, n: int, dflt: Array) -> Array:
		a = r(a)
		if not (a is Array) or a.size() < n:
			return dflt
		return a.slice(0, n).map(func(v): return float(r(v)))

	# A widget's appearance placed in its rectangle: the form's box, through its matrix, stretched
	# onto /Rect (PDF 1.7, 12.5.5).
	func _annot_matrix(form: Dictionary, rect: Array) -> Array:
		var bb := _nums(form.get("BBox"), 4, [0.0, 0.0, 1.0, 1.0])
		var m := _nums(form.get("Matrix"), 6, [1.0, 0.0, 0.0, 1.0, 0.0, 0.0])
		var xs := []
		var ys := []
		for pt in [[bb[0], bb[1]], [bb[2], bb[1]], [bb[0], bb[3]], [bb[2], bb[3]]]:
			xs.append(pt[0] * m[0] + pt[1] * m[2] + m[4])
			ys.append(pt[0] * m[1] + pt[1] * m[3] + m[5])
		var fx0: float = xs.min()
		var fy0: float = ys.min()
		var rx0 := minf(rect[0], rect[2])
		var ry0 := minf(rect[1], rect[3])
		var sx: float = (maxf(rect[0], rect[2]) - rx0) / (xs.max() - fx0) if xs.max() - fx0 != 0 else 1.0
		var sy: float = (maxf(rect[1], rect[3]) - ry0) / (ys.max() - fy0) if ys.max() - fy0 != 0 else 1.0
		return [sx, 0.0, 0.0, sy, rx0 - sx * fx0, ry0 - sy * fy0]

	# A form XObject drawn with `place` (the widget's placing, or the current matrix): its own
	# matrix first, its own resources (else the caller's).
	func _form(form: Dictionary, res, place: Array) -> void:
		if depth > 8:
			return
		depth += 1
		var m := _nums(form.get("Matrix"), 6, [1.0, 0.0, 0.0, 1.0, 0.0, 0.0])
		var fres = r(form.get("Resources"))
		_run(decode(form), fres if fres is Dictionary else res, mul(m, place))
		depth -= 1

	# ---------- the content stream: where each letter goes ----------

	func _run(data: PackedByteArray, res, ctm: Array) -> void:
		if not (res is Dictionary):
			res = {}
		var lx := Lex.new(data)
		var args := []
		# The graphics state that q and Q keep: the matrix and the text settings.
		var g := {"ctm": ctm, "tc": 0.0, "tw": 0.0, "th": 1.0, "tl": 0.0, "ts": 0.0, "font": null, "fs": 0.0}
		var stack := []
		var tm := [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
		var tlm := tm
		var font_res = r(res.get("Font"))
		while true:
			var v = lx.next(false)
			if not (v is Op):
				args.append(v)
				continue
			var op: String = v.w
			if op == "":
				break
			match op:
				"q":
					stack.append(g.duplicate())
				"Q":
					if stack.size():
						g = stack.pop_back()
				"cm":
					if args.size() >= 6:
						g.ctm = mul(_f(args.slice(-6)), g.ctm)
				"BT":
					tm = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
					tlm = tm
				"Tf":
					if args.size() >= 2:
						g.fs = float(args[-1])
						var fr = font_res.get(str(args[-2])) if font_res is Dictionary else null
						g.font = _font(fr)
				"Tc":
					if args.size():
						g.tc = float(args[-1])
				"Tw":
					if args.size():
						g.tw = float(args[-1])
				"Tz":
					if args.size():
						g.th = float(args[-1]) / 100.0
				"TL":
					if args.size():
						g.tl = float(args[-1])
				"Ts":
					if args.size():
						g.ts = float(args[-1])
				"Td", "TD":
					if args.size() >= 2:
						if op == "TD":
							g.tl = -float(args[-1])
						tlm = mul([1.0, 0.0, 0.0, 1.0, float(args[-2]), float(args[-1])], tlm)
						tm = tlm
				"Tm":
					if args.size() >= 6:
						tlm = _f(args.slice(-6))
						tm = tlm
				"T*":
					tlm = mul([1.0, 0.0, 0.0, 1.0, 0.0, -g.tl], tlm)
					tm = tlm
				"Tj", "'", "\"":
					if op != "Tj":
						if op == "\"" and args.size() >= 3:
							g.tw = float(args[-3])
							g.tc = float(args[-2])
						tlm = mul([1.0, 0.0, 0.0, 1.0, 0.0, -g.tl], tlm)
						tm = tlm
					if args.size() and args[-1] is PackedByteArray:
						tm = _show(args[-1], g, tm)
				"TJ":
					if args.size() and args[-1] is Array:
						for e in args[-1]:
							if e is PackedByteArray:
								tm = _show(e, g, tm)
							elif typeof(e) == TYPE_INT or typeof(e) == TYPE_FLOAT:
								tm = mul([1.0, 0.0, 0.0, 1.0, -float(e) / 1000.0 * g.fs * g.th, 0.0], tm)
				"Do":
					if args.size():
						var xo = r(res.get("XObject"))
						var form = r(xo.get(str(args[-1]))) if xo is Dictionary else null
						if form is Dictionary and str(form.get("Subtype", "")) == "Form" and form.has("_raw"):
							_form(form, res, g.ctm)
				"BI":
					# An inline picture: skip its data, up to "EI".
					while true:
						var w = lx.next(false)
						if w is Op and (w.w == "ID" or w.w == ""):
							break
					var e := lx.p + 1
					while e + 2 < data.size() and not (data[e] == 69 and data[e + 1] == 73 and Lex.delim(data[e + 2]) and Lex.delim(data[e - 1])):
						e += 1
					lx.p = e + 2
			args.clear()

	static func _f(a: Array) -> Array:
		return a.map(func(v): return float(v) if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT else 0.0)

	# Each letter of a string: its place, width and Unicode, to the words; the text matrix after it.
	func _show(s: PackedByteArray, g: Dictionary, tm: Array) -> Array:
		var f = g.font
		if f == null:
			f = _font(null)
		var fs: float = g.fs
		var th: float = g.th
		var m := mul(tm, g.ctm)
		var fsize := Vector2(m[2] * fs, m[3] * fs).length()  # pdftotext's "transformed font size"
		var i := 0
		var two: bool = f.two
		while i < s.size():
			var code: int
			var nb := 1
			if two and i + 1 < s.size():
				code = s[i] * 256 + s[i + 1]
				nb = 2
			else:
				code = s[i]
			i += nb
			var w0: float = _width(f, code) * f.scale
			var tx: float = (w0 * fs + g.tc + (g.tw if nb == 1 and code == 32 else 0.0)) * th
			m = mul(tm, g.ctm)
			# The letter's origin (with the rise) and its width without the spacing, on the page.
			var ox: float = g.ts * m[2] + m[4]
			var oy: float = g.ts * m[3] + m[5]
			var wx: float = w0 * fs * th * m[0]
			_add_char(ox - box[0], box[3] - oy, wx, fsize, f, str(f.uni.get(code, "")), nb)
			tm = mul([1.0, 0.0, 0.0, 1.0, tx, 0.0], tm)
		return tm

	func _width(f: Dictionary, code: int) -> float:
		if f.w.has(code):
			return f.w[code]
		for rg in f.ranges:
			if code >= rg[0] and code <= rg[1]:
				return rg[2]
		return f.dw

	# ---------- words, the way pdftotext makes them ----------

	func _add_char(x: float, y: float, w: float, fsize: float, f: Dictionary, u: String, nb: int) -> void:
		if x + w < 0 or x > box[2] - box[0] or y < 0 or y > box[3] - box[1] or is_nan(x) or is_nan(y):
			cpos += nb
			return
		if u == "" or u == " " or u == "\t" or u == "\n" or u == "\r" or u == " ":
			cpos += nb
			if u != "":
				_end_word()
			return
		if cur != null:
			var sp: float = x - cur.r
			var delta: float = x - cur.last
			var overlap: bool = absf(delta) < 0.1 * cur.fs and absf(y - cur.base) < 0.2 * cur.fs
			if overlap or last_overlap or sp < -OVERLAP * cur.fs or sp > WORD_GAP * cur.fs or absf(y - cur.base) > 0.5 or fsize != cur.fs:
				_end_word()
			last_overlap = overlap
		else:
			last_overlap = false
		if cur == null:
			cur = {"x": x, "y": y - f.asc * fsize, "b": y - f.desc * fsize, "r": x, "t": "", "base": y, "fs": fsize, "f": f.id, "c0": cpos}
		cur.t += u
		cur.last = x
		cur.r = x + w
		cpos += nb
		cur.c1 = cpos

	func _end_word() -> void:
		if cur != null and cur.t != "":
			words.append(cur)
		cur = null

	# Pieces of one word that a letter drawn back over the last one split apart: together again when
	# they were drawn one right after the other (nothing between them), in the same font and size.
	static func _joined(ws: Array) -> Array:
		var out := []
		for w in ws:
			if out.size():
				var p: Dictionary = out[-1]
				if w.c0 == p.c1 and w.f == p.f and absf(w.fs - p.fs) < 0.05 * p.fs and absf(w.base - p.base) < 0.5 \
						and w.x >= p.x and w.x - p.r < JOIN_GAP * p.fs:
					p.t += w.t
					p.r = w.r
					p.c1 = w.c1
					continue
			out.append(w)
		return out.map(func(w): return {"x": w.x, "y": w.y, "r": w.r, "b": w.b, "t": w.t})

	# ---------- fonts ----------

	# What a word needs from a font: code -> Unicode, code -> width (1/1000 of the size), codes of one
	# or two bytes, its ascent and descent.
	func _font(ref) -> Dictionary:
		var key = ref if ref is Vector2i else (str(ref) if ref != null else "none")
		if fonts.has(key):
			return fonts[key]
		var d = r(ref)
		var f := {"id": fonts.size(), "two": false, "uni": {}, "w": {}, "ranges": [], "dw": 0.0, "asc": 0.95, "desc": -0.35, "scale": 0.001}
		fonts[key] = f
		if not (d is Dictionary):
			return f
		var sub := str(r(d.get("Subtype", "")))
		var base := str(r(d.get("BaseFont", "")))
		if base.length() > 7 and base[6] == "+":
			base = base.substr(7)  # a subset's tag, "NQNOTC+ScalaSansOffc"
		var fd = null
		if sub == "Type0":
			f.two = true
			var dfs = r(d.get("DescendantFonts"))
			var cid = r(dfs[0]) if dfs is Array and dfs.size() else {}
			if cid is Dictionary:
				f.dw = float(r(cid.get("DW", 1000)))
				_cid_widths(r(cid.get("W", [])), f)
				fd = r(cid.get("FontDescriptor"))
		else:
			fd = r(d.get("FontDescriptor"))
			if sub == "Type3":
				var fm := _nums(d.get("FontMatrix"), 6, [0.001, 0.0, 0.0, 0.001, 0.0, 0.0])
				f.scale = fm[0]
			_simple_encoding(d, sub, base, f)
			var widths = r(d.get("Widths"))
			if fd is Dictionary:
				f.dw = float(r(fd.get("MissingWidth", 0)))
			if widths is Array:
				var first := int(r(d.get("FirstChar", 0)))
				for i in widths.size():
					f.w[first + i] = float(r(widths[i]))
			else:
				_standard_widths(base, f)
		var tu = r(d.get("ToUnicode"))
		if tu is Dictionary and tu.has("_raw"):
			_to_unicode(decode(tu), f)
		# Ascent and descent as poppler takes them: the font descriptor's, unless they're absurd.
		var std := _standard_metrics(base)
		if std.size():
			f.asc = std[0]
			f.desc = std[1]
		if fd is Dictionary:
			var a = r(fd.get("Ascent"))
			if typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT:
				var t := absf(0.001 * float(a))
				if t != 0.0 and t < 3.0:
					f.asc = t
			var de = r(fd.get("Descent"))
			if typeof(de) == TYPE_INT or typeof(de) == TYPE_FLOAT:
				var t := 0.001 * float(de)
				if t > 0:
					t = -t
				if t != 0.0 and t > -3.0:
					f.desc = t
		return f

	func _cid_widths(w, f: Dictionary) -> void:
		if not (w is Array):
			return
		var i := 0
		while i + 1 < w.size():
			var a = r(w[i])
			var b = r(w[i + 1])
			if b is Array:
				for k in b.size():
					f.w[int(a) + k] = float(r(b[k]))
				i += 2
			else:
				if i + 2 >= w.size():
					break
				f.ranges.append([int(a), int(b), float(r(w[i + 2]))])
				i += 3

	func _simple_encoding(d: Dictionary, sub: String, base: String, f: Dictionary) -> void:
		var enc_name := "StandardEncoding" if sub == "Type1" or sub == "MMType1" else "WinAnsiEncoding"
		var symbolic := base.begins_with("ZapfDingbats") or base.begins_with("Symbol")
		var diffs = null
		var enc = r(d.get("Encoding"))
		if typeof(enc) == TYPE_STRING_NAME:
			enc_name = String(enc)
		elif enc is Dictionary:
			if enc.has("BaseEncoding"):
				enc_name = str(r(enc.BaseEncoding))
			diffs = r(enc.get("Differences"))
		if not symbolic:
			for c in range(32, 256):
				var u := _base_uni(enc_name, c)
				if u > 0:
					f.uni[c] = char(u)
		elif base.begins_with("ZapfDingbats"):
			for c in {52: 0x2714, 108: 0x25CF, 110: 0x25A0, 56: 0x2718, 117: 0x25C6, 72: 0x2605}:
				f.uni[c] = char({52: 0x2714, 108: 0x25CF, 110: 0x25A0, 56: 0x2718, 117: 0x25C6, 72: 0x2605}[c])
		if diffs is Array:
			var code := 0
			for x in diffs:
				x = r(x)
				if typeof(x) == TYPE_INT:
					code = x
				elif typeof(x) == TYPE_STRING_NAME:
					var u := glyph_uni(String(x))
					if u > 0:
						f.uni[code] = char(u)
					else:
						f.uni.erase(code)
					code += 1

	static func _base_uni(enc: String, c: int) -> int:
		if enc == "StandardEncoding":
			return Met.STANDARD.get(c, 0)
		if enc == "MacRomanEncoding":
			return c if c < 127 else 0
		if c >= 128 and c < 160:
			return Met.WIN_ANSI_HIGH.get(c, 0)
		return c if c != 127 else 0

	static func glyph_uni(name: String) -> int:
		if Met.GLYPH.has(name):
			return Met.GLYPH[name]
		if name.begins_with("uni") and name.length() >= 7:
			return ("0x" + name.substr(3, 4)).hex_to_int()
		if name.begins_with("u") and name.length() >= 5 and name.length() <= 7 and name.substr(1).is_valid_hex_number():
			return ("0x" + name.substr(1)).hex_to_int()
		if name.contains("."):
			return glyph_uni(name.get_slice(".", 0))
		return 0

	func _standard_widths(base: String, f: Dictionary) -> void:
		var b := base.replace(",", "-").replace("Arial", "Helvetica").replace("MT", "")
		if b.begins_with("ZapfDingbats"):
			for c in Met.ZAPF:
				f.w[c] = float(Met.ZAPF[c])
			return
		if b.begins_with("Courier"):
			f.dw = 600.0
			return
		var table: Dictionary = Met.HELVETICA_BOLD if b.contains("Bold") else Met.HELVETICA
		for c in f.uni:
			var u: String = f.uni[c]
			if u.length() == 1 and table.has(u.unicode_at(0)):
				f.w[c] = float(table[u.unicode_at(0)])

	static func _standard_metrics(base: String) -> Array:
		var b := base.replace("Arial", "Helvetica")
		if b.begins_with("Helvetica"):
			return [0.718, -0.207]
		if b.begins_with("Times"):
			return [0.683, -0.217]
		if b.begins_with("Courier"):
			return [0.629, -0.157]
		if b.begins_with("Symbol"):
			return [1.010, -0.293]
		if b.begins_with("ZapfDingbats"):
			return [0.820, -0.143]
		return []

	# A ToUnicode CMap: bfchar and bfrange entries, Unicode in UTF-16.
	func _to_unicode(data: PackedByteArray, f: Dictionary) -> void:
		var lx := Lex.new(data)
		var st := []
		while true:
			var v = lx.next(false)
			if not (v is Op):
				st.append(v)
				continue
			if v.w == "":
				break
			if v.w == "endbfchar":
				for k in range(0, st.size() - 1, 2):
					if st[k] is PackedByteArray and st[k + 1] is PackedByteArray:
						f.uni[_code(st[k])] = _utf16(st[k + 1], 0)
			elif v.w == "endbfrange":
				for k in range(0, st.size() - 2, 3):
					if not (st[k] is PackedByteArray and st[k + 1] is PackedByteArray):
						continue
					var lo := _code(st[k])
					var hi := mini(_code(st[k + 1]), lo + 65535)
					for c in range(lo, hi + 1):
						var dst = st[k + 2]
						if dst is Array:
							if c - lo < dst.size() and dst[c - lo] is PackedByteArray:
								f.uni[c] = _utf16(dst[c - lo], 0)
						elif dst is PackedByteArray:
							f.uni[c] = _utf16(dst, c - lo)
			st.clear()

	static func _code(b: PackedByteArray) -> int:
		var v := 0
		for x in b:
			v = v * 256 + x
		return v

	# UTF-16BE -> text, `add` added to its last unit (a bfrange's step).
	static func _utf16(b: PackedByteArray, add: int) -> String:
		var units := []
		for i in range(0, b.size() - 1, 2):
			units.append(b[i] * 256 + b[i + 1])
		if b.size() == 1:
			units.append(b[0])
		if units.is_empty():
			return ""
		units[-1] += add
		var out := ""
		var i := 0
		while i < units.size():
			var u: int = units[i]
			if u >= 0xD800 and u < 0xDC00 and i + 1 < units.size():
				u = 0x10000 + ((u - 0xD800) << 10) + (units[i + 1] - 0xDC00)
				i += 1
			out += char(u)
			i += 1
		return out
