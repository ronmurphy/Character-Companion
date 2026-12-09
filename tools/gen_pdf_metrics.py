# Writes core/pdf_metrics.gd: what the in-app PDF reader (core/pdf_text.gd) needs to know about
# PDF's standard fonts, which a PDF may use without carrying their widths: Helvetica's and
# Helvetica-Bold's widths, StandardEncoding, ZapfDingbats' widths, and glyph names -> Unicode.
# From Adobe's Core 14 AFM metrics (free to use and distribute; matplotlib ships them) and the
# Adobe Glyph List (fontTools). Run on the laptop: python3 tools/gen_pdf_metrics.py
import os, re, sys
import matplotlib, fontTools.agl as agl
AFM = os.path.join(os.path.dirname(matplotlib.__file__), "mpl-data/fonts/pdfcorefonts")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "core", "pdf_metrics.gd")

def afm(name):
    rows = []
    for line in open(os.path.join(AFM, name + ".afm"), encoding="latin-1"):
        m = re.match(r"C (-?\d+) ; WX (\d+) ; N (\S+)", line)
        if m:
            rows.append((int(m.group(1)), int(m.group(2)), m.group(3)))
    return rows

def uni(name):
    return agl.AGL2UV.get(name)

def by_uni(rows):
    out = {}
    for code, w, name in rows:
        u = uni(name)
        if u is not None:
            out[u] = w
    return out

def gd_dict(d, per=12):
    items = ["%d: %d" % (k, v) for k, v in sorted(d.items())]
    lines = [", ".join(items[i:i + per]) for i in range(0, len(items), per)]
    return "{\n\t" + ",\n\t".join(lines) + "}"

helv, helvb, zapf = afm("Helvetica"), afm("Helvetica-Bold"), afm("ZapfDingbats")
std = {code: uni(name) for code, w, name in helv if code >= 0 and uni(name) is not None}
names = {}
for rows in (helv, helvb):
    for code, w, name in rows:
        if uni(name) is not None:
            names[name] = uni(name)
win_hi = {}
for c in range(128, 160):
    try:
        win_hi[c] = ord(bytes([c]).decode("cp1252"))
    except UnicodeDecodeError:
        pass
zw = {code: w for code, w, name in zapf if code >= 0}
s = ["# Made by tools/gen_pdf_metrics.py (don't edit by hand): PDF's standard fonts for core/pdf_text.gd.",
     "# Widths are in 1/1000 of the font size, from Adobe's Core 14 AFM metrics; names from the Adobe Glyph List.",
     "extends RefCounted", "",
     "# Helvetica's widths, by Unicode code point (Helvetica-Oblique has the same).",
     "const HELVETICA := " + gd_dict(by_uni(helv)), "",
     "# Helvetica-Bold's (and Helvetica-BoldOblique's).",
     "const HELVETICA_BOLD := " + gd_dict(by_uni(helvb)), "",
     "# StandardEncoding: code -> Unicode (a Type 1 font's encoding when it names none).",
     "const STANDARD := " + gd_dict(std), "",
     "# WinAnsiEncoding's codes 128-159 (the rest are Latin-1).",
     "const WIN_ANSI_HIGH := " + gd_dict(win_hi), "",
     "# ZapfDingbats' widths by code (its own encoding).",
     "const ZAPF := " + gd_dict(zw), ""]
glyphs = ['"%s": %d' % (k, v) for k, v in sorted(names.items())]
s.append("# Glyph names -> Unicode, for an encoding's /Differences.")
s.append("const GLYPH := {\n\t" + ",\n\t".join(", ".join(glyphs[i:i + 8]) for i in range(0, len(glyphs), 8)) + "}")
open(OUT, "w").write("\n".join(s) + "\n")
print("wrote", os.path.normpath(OUT), len(by_uni(helv)), len(by_uni(helvb)), len(std), len(names), len(zw))
