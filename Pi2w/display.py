# The table display: the DM's app sends it words and token pictures over the Wi-Fi, and this draws them.
# In the app: the DM's map, Display. What the app sends is written down in core/table_display.gd.
# Copy fonts.bin to the Pico beside it: the letters (the app's own, made by tools/pico_fonts.py).
# The Wi-Fi names and passwords: copy secrets.example.py to the Pico as secrets.py and put yours in there.
# To have it start by itself when the Pico gets power (a power bank will do), copy main.py there too.
from machine import Pin, SPI, RTC, freq, mem32
import framebuf, time, network, socket, json, binascii, math, os, rp2
from array import array
import secrets

W, H = 320, 480              # portrait

# Grab the big block of memory first, while it is still in one piece
buf = bytearray(W * H * 2)   # 2 bytes per pixel
fb = framebuf.FrameBuffer(buf, W, H, framebuf.RGB565)

NAME = "Table display"       # what the DM reads in the app
PORT = getattr(secrets, "PORT", 47240)      # the app looks for it here
APP = "charcompanion-display"

# How big the tokens' pictures are, in pixels: the app makes them this size
PICS = {"now": 156, "next": 26, "who": 64}
SEE_THROUGH = 0x1FF8         # this colour isn't drawn: a round picture's corners

# How the Waveshare board is wired to the Pico
dc, cs = Pin(8, Pin.OUT), Pin(9, Pin.OUT, value=1)
backlight, rst = Pin(13, Pin.OUT), Pin(15, Pin.OUT)
touch_cs, touch_irq = Pin(16, Pin.OUT, value=1), Pin(17, Pin.IN, Pin.PULL_UP)
freq(150_000_000, 150_000_000)   # the chip's own speed, for its links too: they start at 48, and then the screen gets 24 of its 40
spi = SPI(1, 40_000_000, sck=Pin(10), mosi=Pin(11), miso=Pin(12))

def rgb(r, g, b):
    """Squeeze a colour into 16 bits, then swap its two bytes for the screen."""
    c = (r >> 3) << 11 | (g >> 2) << 5 | (b >> 3)
    return (c & 0xFF) << 8 | c >> 8

def parts(s):
    """The app's colours look like "#c83c3c": red, green and blue, 0 to 255."""
    return int(s[1:3], 16), int(s[3:5], 16), int(s[5:7], 16)

def mix(a, b, k):
    """A colour between two: k = 0 is a, k = 1 is b."""
    a, b = parts(a), parts(b)
    return "#%02x%02x%02x" % tuple(int(a[i] + (b[i] - a[i]) * k) for i in range(3))

def ink(s):
    return rgb(*parts(s))

# The colours, until the app sends its own: the DM's theme
look = {"bg": "#10151d", "card": "#1c2430", "accent": "#d8ab57", "text": "#f2efe6", "dim": "#9aa3b2", "bad": "#e65046"}

# ---------- the screen ----------
def send(is_data, value):
    cs(1)
    dc(is_data)              # only change dc while cs is high
    cs(0)
    spi.write(bytes([value]))
    cs(1)                    # cs going high: the screen takes the byte

def command(cmd, *data):
    send(0, cmd)             # 0: this byte is a command
    for d in data:
        send(1, d)           # 1: these bytes are its data

def start_screen():
    for level in (1, 0, 1):  # reset
        rst(level)
        time.sleep_ms(20)
    command(0x21)            # this panel needs inverted colours
    command(0x3A, 0x55)      # 16 bits per pixel
    command(0x36, 0x88)      # portrait, the Pico at the bottom (0x48 = the other way up)
    command(0x11)            # wake up
    time.sleep_ms(120)
    command(0x29)            # display on
    backlight(1)

def window(x, y, w, h):
    """Say which part of the screen the next pixels are for."""
    command(0x2A, x >> 8, x & 0xFF, (x + w - 1) >> 8, (x + w - 1) & 0xFF)
    command(0x2B, y >> 8, y & 0xFF, (y + h - 1) >> 8, (y + h - 1) & 0xFF)
    command(0x2C)            # "here come the pixels"
    dc(1)
    cs(0)

def show():
    """Send the finished picture to the screen."""
    window(0, 0, W, H)
    spi.write(buf)
    cs(1)

# Something that moves: only its part of the screen, and the chip sends one picture by itself (DMA)
# while the next is being drawn.
SPI1 = 0x40088000            # where the chip keeps the screen's link: at 8 the pixels go in, at 12 is how it's doing
sender = rp2.DMA()
a_byte_each = sender.pack_ctrl(size=0, inc_write=False, treq_sel=26)    # 26: whenever that link has room for one

def send_part(pixels, x, y, w, h):
    """Start sending a part, and go on. Don't draw in these pixels until sent() is done."""
    sent()
    window(x, y, w, h)
    sender.config(read=pixels, write=SPI1 + 8, count=len(pixels), ctrl=a_byte_each, trigger=True)

def sent():
    """Wait until the part is on the screen."""
    while sender.active() or mem32[SPI1 + 12] & 16:     # 16: the last bytes are still on their way
        pass
    while mem32[SPI1 + 12] & 4:                         # 4: it heard something back, which nobody needs
        mem32[SPI1 + 8]
    cs(1)

# ---------- letters ----------
# fonts.bin: one line that says where each font is, then the letters, 16 greys a dot.
# They stay in the file (there are more than fit in memory) and are read as they're drawn.
font_file = open("fonts.bin", "rb")
FONTS = json.loads(font_file.readline())
font_start = font_file.tell()
for f in FONTS.values():
    f["starts"], at = [], font_start + f["at"]
    for w in f["w"]:             # where in the file each letter begins
        f["starts"].append(at)
        at += (w + 3) // 2 * f["h"]

def width(s, font):
    f = FONTS[font]
    return sum(f["w"][ord(c) - f["from"]] for c in s if 0 <= ord(c) - f["from"] < len(f["w"]))

def words(s, x, y, font, color, on):
    """Draw words in a colour, on a colour: the greys between make the edges smooth."""
    f = FONTS[font]
    greys = framebuf.FrameBuffer(bytearray(32), 16, 1, framebuf.RGB565)
    for i in range(1, 16):
        greys.pixel(i, 0, ink(mix(on, color, i / 15)))
    greys.pixel(0, 0, SEE_THROUGH)
    for c in s:
        n = ord(c) - f["from"]
        if not 0 <= n < len(f["w"]):
            continue
        w = f["w"][n]
        wide = (w + 3) // 2 * 2
        if c != " ":
            font_file.seek(f["starts"][n])
            letter = bytearray(font_file.read(wide // 2 * f["h"]))
            fb.blit(framebuf.FrameBuffer(letter, wide, f["h"], framebuf.GS4_HMSB), x - 1, y, SEE_THROUGH, greys)
        x += w

def middle(s, y, font, color, on, x=W // 2):
    words(s, x - width(s, font) // 2, y, font, color, on)

def short(s, font, wide):
    """Words that must fit: cut, with dots."""
    if width(s, font) <= wide:
        return s
    while s and width(s + "...", font) > wide:
        s = s[:-1]
    return s + "..."

def wrap(s, font, wide):
    """Cut words into lines that fit."""
    lines = []
    for part in s.split("\n"):
        line = ""
        for word in part.split():
            if line and width(line + " " + word, font) > wide:
                lines.append(line)
                line = word
            else:
                line = line + " " + word if line else word
        lines.append(line)
    return lines

def block(s, y, high, fonts, color, on, wide=296):
    """Words in the middle of a space, as big as they fit: the fonts to try, biggest first."""
    for font in fonts:
        lines = wrap(s, font, wide)
        step = FONTS[font]["h"]
        if len(lines) * step <= high and max(width(n, font) for n in lines) <= wide:
            break
    lines = lines[:max(1, high // step)]
    top = y + (high - len(lines) * step) // 2
    for i in range(len(lines)):
        middle(short(lines[i], font, wide), top + i * step, font, color, on)

# ---------- shapes ----------
def card(x, y, w, h, r, fill, edge):
    """A box with round corners and a thin edge."""
    for color, d in ((edge, 0), (fill, 1)):
        c, a, b, p, q, k = ink(color), x + d, y + d, w - 2 * d, h - 2 * d, r - d
        fb.fill_rect(a + k, b, p - 2 * k, q, c)
        fb.fill_rect(a, b + k, p, q - 2 * k, c)
        for cx in (a + k, a + p - k - 1):
            for cy in (b + k, b + q - k - 1):
                fb.ellipse(cx, cy, k, k, c, True)

def divider(y, color, half=70):
    """A line with a small diamond in the middle."""
    c = ink(color)
    fb.hline(W // 2 - half, y, half - 10, c)
    fb.hline(W // 2 + 10, y, half - 10, c)
    for i in range(-5, 6):
        fb.hline(W // 2 - 5 + abs(i), y + i, 11 - 2 * abs(i), c)

def glow(x, y, r, color, on, far=60):
    """Light around a token: rings, each a little closer to its colour."""
    for i in range(12):
        fb.ellipse(x, y, r + far - i * far // 12, r + far - i * far // 12, ink(mix(on, color, 0.03 * (i + 1))), True)

def d20(x, y, r, color, on, words_in=""):
    """A twenty-sided die, seen from the front."""
    c = ink(color)
    out = [(x + r * math.sin(math.pi * i / 3), y - r * math.cos(math.pi * i / 3)) for i in range(6)]
    face = [(x + r * 0.62 * math.sin(math.pi * 2 * i / 3), y - r * 0.62 * math.cos(math.pi * 2 * i / 3)) for i in range(3)]
    lines = [(out[i], out[(i + 1) % 6]) for i in range(6)] + [(face[i], face[(i + 1) % 3]) for i in range(3)]
    for i in range(3):
        lines += [(face[i], out[i * 2]), (face[i], out[i * 2 - 1]), (face[i], out[(i * 2 + 1) % 6])]
    for (a, b), (p, q) in lines:
        for dx, dy in ((0, 0), (1, 0), (0, 1)):
            fb.line(round(a) + dx, round(b) + dy, round(p) + dx, round(q) + dy, c)
    if words_in:
        middle(words_in, y - FONTS["small"]["h"] // 2 + r // 12, "small" if r < 60 else "name", color, on, x)

def shade():
    """What the die's sides darken to: the page's colour, or on a light page its letters' (the number is white)."""
    return look["bg"] if sum(parts(look["bg"])) < 384 else look["text"]

def die_inks(color):
    """The die's colours: its front, its other nine sides, its edges. The light comes from the top left."""
    return [ink(mix(shade(), color, k)) for k in (0.62, 0.36, 0.46, 0.56, 0.22, 0.17, 0.26, 0.44, 0.40, 0.30, 0.95)]

def die(x, y, r, inks, turn=0, to=fb):
    """A big twenty-sided die, its sides coloured in."""
    def at(far, i, of):
        a = math.pi * 2 * i / of + turn
        return round(far * math.sin(a)), round(-far * math.cos(a))
    out, face = [at(r, i, 6) for i in range(6)], [at(r * 0.7, i, 3) for i in range(3)]
    sides, edges = [face[0] + face[1] + face[2]], [(out[i - 1], out[i]) for i in range(6)]
    for i in range(3):
        a, b, one, two, other = face[i], face[(i + 1) % 3], out[i * 2], out[i * 2 + 1], out[i * 2 - 1]
        sides += [a + b + two, a + one + two, a + one + other]
        edges += [(a, b), (a, one), (a, two), (a, other)]
    for i in range(10):
        to.poly(x, y, array("h", sides[i]), inks[i], True)
    for (a, b), (p, q) in edges:                # (each once: the sides share them)
        to.line(x + a, y + b, x + p, y + q, inks[10])
        to.line(x + a + 1, y + b, x + p + 1, y + q, inks[10])

def clock_words():
    now = time.localtime()
    return "%02d:%02d" % (now[3], now[4])

# ---------- the pages ----------
page = {"show": "waiting"}   # what the app sent last
last_words = ""              # the last message: a tap shows it again
rolled = {"id": "", "n": 0}  # the last roll made here: the app may ask for it once more

def spot(at):
    """Where a token's picture goes: the middle of it."""
    n = int(at[-1]) if at[-1] in "0123456789" else 0
    if at.startswith("next"):
        return 38, 363 + n * 44
    if at.startswith("who"):
        in_row = min(3, len(page["who"]) - n // 3 * 3)
        return 160 + (n % 3) * 96 - (in_row - 1) * 48, 312 + n // 3 * 100
    return 160, 146 if page["show"] == "moment" else 138

def token(at, who, ring, font):
    """A round token with its letter; its picture lands on top when it comes."""
    x, y = spot(at)
    r = PICS[at.rstrip("0123456789")] // 2
    edge = 5 if r > 40 else 2
    fb.ellipse(x, y, r + edge, r + edge, ink(ring), True)
    fb.ellipse(x, y, r, r, ink(who["color"]), True)
    middle(who["letter"], y - FONTS[font]["h"] // 2, font, "#ffffff", who["color"], x)

def draw():
    kind = page["show"]
    bg, box, gold, text, dim = look["bg"], look["card"], look["accent"], look["text"], look["dim"]
    line = mix(bg, gold, 0.4)                   # the thin edges
    fb.fill(ink(bg))
    if kind == "turns":
        now = page["now"]
        glow(160, 138, 83, now["color"], bg, 50)
        draw_clock()
        s = "Round %d" % page["round"]
        words(s, W - 14 - width(s, "small"), 8, "small", gold, bg)
        token("now", now, now["color"], "huge")
        block(now["name"], 230, 78, ("big", "name", "title"), text, bg)
        middle("is up", 308, "small", dim, bg)
        for i in range(len(page["next"])):
            y = 344 + i * 44
            card(12, y, 296, 39, 10, box, gold if i == 0 else mix(box, gold, 0.25))
            token("next%d" % i, page["next"][i], mix(box, text, 0.8), "small")
            words(short(page["next"][i]["name"], "mid", 175 if i == 0 else 235), 62, y + 4, "mid", text, box)
        if page["next"]:
            words("next", 300 - width("next", "small"), 350, "small", gold, box)
    elif kind == "message":
        card(8, 8, 304, 464, 18, box, gold)
        card(14, 14, 292, 452, 13, box, mix(box, gold, 0.35))
        middle(page["title"], 30, "title", gold, box)
        divider(76, gold)
        block(page["text"], 92, 320, ("huge", "big", "name", "title"), text, box, 264)
        draw_clock()
    elif kind == "moment":
        down = page["what"] == "down"
        color = look["bad"] if down else gold
        back = mix(bg, color, 0.12)
        fb.fill(ink(back))
        glow(160, 146, 83, color, back, 120)
        card_edge = mix(back, color, 0.8)
        for i in range(3):
            fb.rect(8 + i, 8 + i, 304 - 2 * i, 464 - 2 * i, ink(card_edge))
        token("now", page["who"], color, "huge")
        block(page["who"]["name"], 262, 50, ("big", "name", "title"), text, back, 280)
        if down:
            divider(326, color)
            middle("is down!", 346, "huge", color, back)
        else:
            middle("Natural", 312, "title", color, back)
            d20(160, 402, 56, color, back)
            middle("20", 402 - FONTS["title"]["h"] // 2, "title", color, back)
    elif kind == "roll":
        n = page["n"]                           # 0: nobody has tapped it yet
        color = look["bad"] if n == 1 else gold
        back = mix(bg, color, 0.12) if n in (1, 20) else bg
        if back != bg:
            fb.fill(ink(back))
            glow(160, 232, 120, color, back, 60)
        middle("You rolled" if n else "The DM asks for a roll", 26, "title", gold, back)
        die(160, 232, 148, die_inks(color))
        on = mix(shade(), color, 0.62)             # the die's front side
        if n:
            middle(str(n), 242 - FONTS["clock"]["h"] // 2, "clock", "#ffffff", on)
        else:
            middle("20", 236 - FONTS["huge"]["h"] // 2, "huge", "#ffffff", on)
        under = {0: "Tap to roll", 1: "Natural 1", 20: "Natural 20!"}.get(n, "")
        middle(under, 404, "name", color if n else text, back)
    elif kind == "clock":
        draw_clock()
        divider(186, gold, 110)
        middle(short(page["title"], "title", 296), 200, "title", gold, bg)
        middle(short(page["under"], "small", 296), 236, "small", dim, bg)
        for i in range(len(page["who"])):
            token("who%d" % i, page["who"][i], mix(bg, text, 0.8), "name")
            x, y = spot("who%d" % i)
            middle(short(page["who"][i]["name"], "small", 92), y + 36, "small", text, bg, x)
        if last_words and len(page["who"]) < 4:
            middle("Tap: the last message", 446, "small", dim, bg)
    else:
        d20(160, 130, 78, gold, bg)
        middle("20", 130 - FONTS["name"]["h"] // 2, "name", gold, bg)
        middle("Table display", 232, "name", text, bg)
        divider(290, gold)
        block(page.get("words", "Starting"), 304, 60, ("small",), dim, bg)
        middle(page.get("address", ""), 372, "mid", gold, bg)
        if page.get("address"):
            middle("On the DM's map: Display", 440, "small", dim, bg)
    show()

def draw_clock():
    """Only the clock's own corner, so a new minute doesn't wipe the pictures."""
    now, kind, bg = clock_words(), page["show"], look["bg"]
    if kind == "turns":
        fb.fill_rect(12, 8, 60, 24, ink(bg))
        words(now, 14, 8, "small", look["dim"], bg)
    elif kind == "message":
        fb.fill_rect(120, 428, 80, 26, ink(look["card"]))
        middle(now, 428, "small", look["dim"], look["card"])
    elif kind == "clock":
        fb.fill_rect(10, 70, 300, FONTS["clock"]["h"], ink(bg))
        middle(now, 70, "clock", look["text"], bg)

def draw_picture(p):
    """A few rows of a token's picture. The last ones: show it all."""
    x, y = spot(p["at"])
    px = bytearray(binascii.a2b_base64(p["px"]))
    rows = len(px) // (2 * p["w"])
    part = framebuf.FrameBuffer(px, p["w"], rows, framebuf.RGB565)
    fb.blit(part, x - p["w"] // 2, y - p["h"] // 2 + p["y"], SEE_THROUGH)
    if p.get("last"):
        show()

def waiting(words, address=""):
    global page
    page = {"show": "waiting", "words": words, "address": address}
    draw()

# ---------- Wi-Fi ----------
wlan = network.WLAN(network.STA_IF)         # STA: join a network, like a phone does

def join(name, password):
    """Try one network. True if it worked."""
    print("Wi-Fi: trying", name)
    wlan.connect(name, password)
    for _ in range(30):                     # wait up to 15 seconds
        if wlan.isconnected():
            return True
        time.sleep_ms(500)
    print("Wi-Fi: no luck, status", wlan.status())
    wlan.disconnect()                       # give up, ready for the next one
    return False

def connect():
    """Join the strongest network we know, and keep trying until one works."""
    waiting("Looking for the Wi-Fi")
    wlan.active(True)
    while True:
        nearby = wlan.scan()                # every network it can hear
        nearby.sort(key=lambda net: net[3], reverse=True)   # net[3] is the signal strength
        tried = []
        for net in nearby:
            for name, password in secrets.WIFI.items():
                if net[0] == name.encode() and name not in tried:
                    tried.append(name)
                    if join(name, password):
                        return
        waiting("No Wi-Fi I know is near. Trying again")
        time.sleep_ms(5000)

# ---------- talking with the app ----------
app = None                   # the connection to the DM's app
inbox = b""                  # what came in, until a whole line is there
heard = 0                    # when the app last said something

def listen():
    """Two ears: one for "is there a display?", one for the app itself."""
    ask = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    ask.bind(("0.0.0.0", PORT))
    door = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    door.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    door.bind(("0.0.0.0", PORT))
    door.listen(1)
    for s in (ask, door):
        s.setblocking(False)                # never wait: go on when nobody is there
    return ask, door

def tell(what):
    try:
        app.send((json.dumps(what) + "\n").encode())
    except OSError:
        pass                                # gone: hang_up() notices soon

def answer(ask):
    """An app asks if there is a display here: yes, unless the DM's app has it already."""
    try:
        words, who = ask.recvfrom(200)
        if json.loads(words).get("app") == APP and not app:
            ask.sendto(json.dumps({"app": APP, "name": NAME}).encode(), who)
    except (OSError, ValueError, AttributeError):
        pass                                # nobody asked, or it wasn't for us

def open_door(door):
    """An app connects. While the DM's app is here, nobody else gets in."""
    global app, inbox, heard
    try:
        new, who = door.accept()
    except OSError:
        return
    if app:
        new.close()
        return
    app, inbox, heard = new, b"", time.ticks_ms()
    app.setblocking(False)
    print("The app is here")
    tell({"hello": "display", "name": NAME, "pics": PICS, "d20": 1})

def hang_up():
    global app, back_at
    app.close()
    app, back_at = None, 0                  # nobody to go back to
    print("The app is gone")
    waiting("Waiting for the DM's app", wlan.ifconfig()[0])

def read_app():
    """Take in what the app sent, and do each whole line."""
    global inbox, heard
    try:
        data = app.recv(2048)
    except OSError:                         # nothing new
        if time.ticks_diff(time.ticks_ms(), heard) > 15000:
            hang_up()                       # it says something every 4 seconds
        return
    if not data:                            # it closed the connection
        hang_up()
        return
    heard = time.ticks_ms()
    inbox += data
    while b"\n" in inbox:
        line, inbox = inbox.split(b"\n", 1)
        try:
            came(json.loads(line))
        except Exception as e:              # one bad line doesn't stop the display
            print("I didn't understand that:", e)

def came(what):
    global page, last_words, back_at
    if "look" in what:
        for c in what["look"].values():
            ink(c)                          # (one that isn't a colour stops here, not at the next page)
        look.update(what["look"])           # the DM's theme: the page comes after it
        page["old"] = 1                     # (what's on the screen has the colours of before)
    elif "show" in what:
        if what["show"] == "roll":
            what["id"], what["n"] = str(what["id"]), int(what["n"])   # (without them there's nothing to tap)
        before, page = page, what
        back_at = 0
        if page["show"] == "roll":
            if page["id"] == rolled["id"] and not page["n"]:
                page["n"] = rolled["n"]     # it was rolled, and the app didn't hear it
                tell({"rolled": rolled["n"], "id": rolled["id"]})
            if page == before:
                return                      # it's on the screen already
        if page["show"] == "message":
            last_words = str(page["text"])
        draw()
    elif "pic" in what:
        if not back_at:                     # (not over a message tapped back)
            draw_picture(what["pic"])
    elif "time" in what:
        t = what["time"]
        RTC().datetime((t[0], t[1], t[2], 0, t[3], t[4], t[5], 0))
    elif "ping" in what:
        tell({"pong": 1})

# ---------- the die: the DM puts it here, a tap rolls it, once ----------
def any_of(sides):
    """A number from 1 to sides, each as likely: from the chip's own noise."""
    while True:
        n = os.urandom(1)[0]
        if n < 256 - 256 % sides:           # (the few left over would make low numbers likelier)
            return n % sides + 1

# While it tumbles: two pictures of its part of the screen, one being sent and one being drawn.
# They fit in the page's own memory: the page is drawn again after.
ROLL_R, HOP = 120, 20
ROLL_W, ROLL_H = 2 * ROLL_R + 2, 2 * ROLL_R + 2 + HOP
two = [memoryview(buf)[i * ROLL_W * ROLL_H * 2:(i + 1) * ROLL_W * ROLL_H * 2] for i in range(2)]
two_fb = [framebuf.FrameBuffer(p, ROLL_W, ROLL_H, framebuf.RGB565) for p in two]

def roll_it():
    """It tumbles for a second, slower and slower, stops on a number, and the app hears which."""
    n, inks, bg = any_of(20), die_inks(look["accent"]), ink(look["bg"])
    fb.fill(bg)
    die(160, 232, ROLL_R, inks)
    show()                                  # the words are gone
    began, left, i = time.ticks_ms(), 1, 0
    while left > 0:
        left = max(0, 1 - time.ticks_diff(time.ticks_ms(), began) / 1000)
        hop = round(HOP * left * abs(math.sin(math.pi * 3 * left)))
        two_fb[i].fill(bg)
        die(ROLL_R, ROLL_R + HOP - hop, ROLL_R, inks, -2 * math.pi * left * left, two_fb[i])
        send_part(two[i], 160 - ROLL_R, 232 - ROLL_R - HOP, ROLL_W, ROLL_H)
        i = 1 - i
    sent()
    rolled["id"], rolled["n"], page["n"] = page["id"], n, n
    draw()
    tell({"rolled": n, "id": page["id"]})

# ---------- a tap: the last message again, for 10 seconds ----------
back_at = 0                  # when to go back to the page (0: we're on it)

def tapped():
    global page, back_at
    if page["show"] == "roll":
        if not page["n"]:
            roll_it()
        else:
            tell({"rolled": page["n"], "id": page["id"]})   # once is enough: the DM's app may have missed it
    elif back_at:
        go_back()
    elif last_words and app and page["show"] != "message":
        page = {"show": "message", "title": "The DM said", "text": last_words}
        back_at = time.ticks_ms() + 10000
        draw()

def go_back():
    global back_at
    back_at = 0
    tell({"again": 1})                      # the app sends its page once more, pictures and all

start_screen()
connect()
ask, door = listen()
print("Ready at", wlan.ifconfig()[0])
waiting("Waiting for the DM's app", wlan.ifconfig()[0])
minute, touched = clock_words(), False
while True:
    if app:
        read_app()           # first: it may have just left, and then the door is open
    answer(ask)
    open_door(door)
    if back_at and time.ticks_diff(time.ticks_ms(), back_at) > 0:
        go_back()
    if not touch_irq():      # this pin goes low during a touch
        if not touched:
            tapped()
        touched = True
    else:
        touched = False
    if clock_words() != minute:
        minute = clock_words()
        draw_clock()
        show()
        if not wlan.isconnected() and not app:
            connect()
            waiting("Waiting for the DM's app", wlan.ifconfig()[0])
    time.sleep_ms(5)
