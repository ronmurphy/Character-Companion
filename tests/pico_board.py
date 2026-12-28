# A pretend Pico for tests/display_check.gd: runs Pi2w/display.py as it is, on this computer, with stand-ins for
# MicroPython's own modules. Each time it fills its screen: OUT/screen.png, and a line in OUT/pages.txt with
# the page it drew (JSON). A file OUT/tap is a finger on the screen (taken away again).
#   python3 -I tests/pico_board.py Pi2w/display.py OUT PORT SECONDS
import sys, os, time, json, types, zlib, struct, gzip
src, out, port, secs = sys.argv[1], sys.argv[2], int(sys.argv[3]), float(sys.argv[4])
began, ns = time.time(), {"__name__": "__main__"}
try:  # any 8x8 font does; without one, letters are blocks
    raw = gzip.open("/usr/share/kbd/consolefonts/cp850-8x8.psfu.gz").read()
    FONT = raw[4:2052] if raw[:2] == b"\x36\x04" else raw[32:]
except OSError:
    FONT = None

class Pin:
    OUT, IN, PULL_UP, down = 0, 1, 2, False
    data = 1
    def __init__(self, n, *a, **k): self.n = n
    def __call__(self, *v):
        if self.n == 8 and v: Pin.data = v[0]
        if self.n == 17:
            tap = os.path.join(out, "tap")
            was, Pin.down = Pin.down, False
            if not was and os.path.exists(tap):  # (lifted between two taps)
                os.remove(tap)
                Pin.down = True
                return 0
            return 1

class FrameBuffer:
    def __init__(self, buf, w, h, fmt):
        self.b, self.w, self.h, self.f = buf, w, h, fmt
        if len(buf) < {1: w * h * 2, 2: (w + 1) // 2 * h, 3: (w + 7) // 8 * h}[fmt]: raise ValueError("buffer too small")
    def pixel(self, x, y, c=None):
        if not (0 <= x < self.w and 0 <= y < self.h): return 0
        if self.f == 1:
            i = (y * self.w + x) * 2
            if c is None: return self.b[i] | self.b[i + 1] << 8
            self.b[i], self.b[i + 1] = c & 255, c >> 8
        elif self.f == 2:
            return self.b[y * ((self.w + 1) // 2) + x // 2] >> (0 if x % 2 else 4) & 15
        else:
            i, m = y * ((self.w + 7) // 8) + x // 8, 128 >> x % 8
            if c is None: return 1 if self.b[i] & m else 0
            self.b[i] = self.b[i] | m if c else self.b[i] & ~m
    def fill(self, c): self.b[:] = bytes((c & 255, c >> 8)) * (self.w * self.h)
    def fill_rect(self, x, y, w, h, c):
        x0, x1 = max(0, x), min(self.w, x + w)
        for r in range(max(0, y), min(self.h, y + h)):
            if x1 > x0: self.b[(r * self.w + x0) * 2:(r * self.w + x1) * 2] = bytes((c & 255, c >> 8)) * (x1 - x0)
    def rect(self, x, y, w, h, c):
        for a in ((x, y, w, 1), (x, y + h - 1, w, 1), (x, y, 1, h), (x + w - 1, y, 1, h)): self.fill_rect(*a, c)
    def ellipse(self, x, y, rx, ry, c, f=False):
        for d in range(-ry, ry + 1):
            half = int(rx * max(0, 1 - (d / ry) ** 2) ** .5)
            self.fill_rect(x - half, y + d, 2 * half + 1, 1, c)
    def text(self, s, x, y, c=1):
        for n, ch in enumerate(s):
            for r in range(8):
                bits = FONT[ord(ch) * 8 + r] if FONT and ord(ch) < 256 else (0 if ch == " " or r > 6 else 0x7E)
                for q in range(8):
                    if bits >> (7 - q) & 1: self.pixel(x + n * 8 + q, y + r, c)
    def hline(self, x, y, w, c): self.fill_rect(x, y, w, 1, c)
    def line(self, x, y, p, q, c):
        n = max(abs(p - x), abs(q - y), 1)
        for i in range(n + 1): self.pixel(x + round((p - x) * i / n), y + round((q - y) * i / n), c)
    def poly(self, x, y, co, c, f=False):
        p = [(x + co[i], y + co[i + 1]) for i in range(0, len(co), 2)]
        if not f:
            for i in range(len(p)): self.line(*p[i - 1], *p[i], c)
            return
        for r in range(min(q[1] for q in p), max(q[1] for q in p) + 1):
            xs = sorted(a[0] + (r - a[1]) * (b[0] - a[0]) / (b[1] - a[1]) for a, b in zip(p, p[1:] + p[:1]) if min(a[1], b[1]) <= r < max(a[1], b[1]))
            for a, b in zip(xs[::2], xs[1::2]): self.fill_rect(round(a), r, round(b) - round(a) + 1, 1, c)
    def blit(self, o, x, y, key=-1, pal=None):
        for r in range(o.h):
            for q in range(o.w):
                c = o.pixel(q, r)
                if pal: c = pal.pixel(c, 0)
                if c != key: self.pixel(x + q, y + r, c)

class SPI:
    said = []  # the last command and its data; the part of the screen the next pixels are for
    across = down = 0
    def __init__(self, *a, **k): pass
    def pixels(n):
        if n != SPI.across * SPI.down * 2: raise ValueError("%d bytes for a part of %d x %d" % (n, SPI.across, SPI.down))
    def init(self, **k): pass
    def read(self, n): return bytes(n)
    def write(self, b):
        if time.time() - began > secs: sys.exit(0)
        if len(b) == 1:
            SPI.said = SPI.said + [b[0]] if Pin.data else [b[0]]
            if len(SPI.said) == 5 and SPI.said[0] in (0x2A, 0x2B):
                _, a, z, p, q = SPI.said
                if not 0 <= a << 8 | z <= p << 8 | q < (320 if SPI.said[0] == 0x2A else 480): raise ValueError("off the screen: %s" % SPI.said)
                n = (p << 8 | q) - (a << 8 | z) + 1
                if SPI.said[0] == 0x2A: SPI.across = n
                else: SPI.down = n
            return
        SPI.pixels(len(b))
        if len(b) != 307200: return
        rows = bytearray()
        for y in range(480):
            rows.append(0)
            for i in range(y * 640, y * 640 + 640, 2):
                c = b[i] << 8 | b[i + 1]
                rows += bytes(((c >> 11) * 255 // 31, (c >> 5 & 63) * 255 // 63, (c & 31) * 255 // 31))
        def part(k, d): return struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
        png = b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", 320, 480, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(bytes(rows), 1)) + part(b"IEND", b"")
        open(out + "/screen.new", "wb").write(png)
        os.rename(out + "/screen.new", out + "/screen.png")
        with open(out + "/pages.txt", "a") as f: f.write(json.dumps(ns.get("page", {})) + "\n")

class DMA:  # sends a part of the screen by itself: here at once, and counted (OUT/parts.txt)
    def pack_ctrl(self, **k): return 0
    def active(self): return False
    def config(self, read, write, count, ctrl, trigger):
        if count != len(read): raise ValueError("%d of %d bytes" % (count, len(read)))
        SPI.pixels(count)
        with open(out + "/parts.txt", "a") as f: f.write("%d x %d\n" % (SPI.across, SPI.down))

class Memory:
    def __getitem__(self, at): return 0

class WLAN:
    def __init__(self, *a): pass
    def active(self, on): pass
    def scan(self): return [(b"home", b"", 1, -40, 3, 0)]
    def connect(self, *a): pass
    def isconnected(self): return True
    def ifconfig(self): return ("127.0.0.1",) * 4

class RTC:
    def datetime(self, t):
        with open(out + "/clock.txt", "w") as f: f.write(json.dumps(list(t)))

def module(name, **k):
    m = types.ModuleType(name)
    m.__dict__.update(k)
    sys.modules[name] = m
module("machine", Pin=Pin, SPI=SPI, RTC=RTC, freq=lambda *hz: None, mem32=Memory())
module("rp2", DMA=DMA)
module("framebuf", FrameBuffer=FrameBuffer, RGB565=1, GS4_HMSB=2, MONO_HLSB=3)
module("network", WLAN=WLAN, STA_IF=0)
module("secrets", WIFI={"home": "x"}, PORT=port)
def nap(ms):
    if time.time() - began > secs or os.path.exists(out + "/stop"): sys.exit(0)
    time.sleep(ms / 1000)
time.sleep_ms, time.ticks_ms, time.ticks_diff = nap, lambda: int(time.monotonic() * 1000), lambda a, b: a - b
os.makedirs(out, exist_ok=True)
out = os.path.abspath(out)
src = os.path.abspath(src)
os.chdir(os.path.dirname(src))  # (its fonts.bin is beside it)
exec(compile(open(src).read(), src, "exec"), ns)
