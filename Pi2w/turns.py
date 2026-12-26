from machine import Pin, SPI, RTC
import framebuf, time, network, ntptime
import secrets

W, H = 320, 480              # portrait

# Grab the big block of memory first, while it is still in one piece
buf = bytearray(W * H * 2)   # 2 bytes per pixel
fb = framebuf.FrameBuffer(buf, W, H, framebuf.RGB565)

# How the Waveshare board is wired to the Pico
dc, cs = Pin(8, Pin.OUT), Pin(9, Pin.OUT, value=1)
backlight, rst = Pin(13, Pin.OUT), Pin(15, Pin.OUT)
touch_cs, touch_irq = Pin(16, Pin.OUT, value=1), Pin(17, Pin.IN, Pin.PULL_UP)
LCD_SPEED, TOUCH_SPEED = 40_000_000, 2_000_000
spi = SPI(1, LCD_SPEED, sck=Pin(10), mosi=Pin(11), miso=Pin(12))

def rgb(r, g, b):
    """Squeeze a colour into 16 bits, then swap its two bytes for the screen."""
    c = (r >> 3) << 11 | (g >> 2) << 5 | (b >> 3)
    return (c & 0xFF) << 8 | c >> 8

BG, WHITE, GREY = rgb(18, 18, 28), rgb(255, 255, 255), rgb(150, 150, 165)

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

def show():
    """Send the finished picture to the screen."""
    command(0x2A, 0, 0, (W - 1) >> 8, (W - 1) & 0xFF)
    command(0x2B, 0, 0, (H - 1) >> 8, (H - 1) & 0xFF)
    command(0x2C)            # "here come the pixels"
    dc(1)
    cs(0)
    spi.write(buf)
    cs(1)

def big_text(s, y, size, color):
    """The built-in font is 8x8, so draw each dot as a bigger square."""
    w = len(s) * 8
    small = framebuf.FrameBuffer(bytearray(w), w, 8, framebuf.MONO_HLSB)
    small.text(s, 0, 0, 1)
    left = (W - w * size) // 2
    for py in range(8):
        for px in range(w):
            if small.pixel(px, py):
                fb.fill_rect(left + px * size, y + py * size, size, size, color)

# ---------- touch ----------
# Raw readings at the screen's edges, from the four corner taps (the Pico at the bottom;
# for the other way up, swap LEFT with RIGHT and TOP with BOTTOM)
LEFT, RIGHT, TOP, BOTTOM = 319, 3589, 281, 3771

def scale(raw, start, end, size):
    """Turn a raw reading into a pixel: start becomes 0, end becomes size - 1."""
    pixel = (raw - start) * (size - 1) // (end - start)
    return max(0, min(size - 1, pixel))      # never off the screen

def read_touch():
    """The (x, y) pixel being touched, or None if nobody is touching."""
    if touch_irq():          # this pin goes low during a touch
        return None
    spi.init(baudrate=TOUCH_SPEED)   # touch shares the wires, but is slower
    touch_cs(0)
    raw = []
    for ask in (0xD0, 0x90):         # "give me X", "give me Y"
        spi.write(bytes([ask]))
        d = spi.read(2)
        raw.append((d[0] << 8 | d[1]) >> 3 & 0xFFF)   # keep only the 12 real bits
    touch_cs(1)
    spi.init(baudrate=LCD_SPEED)
    return scale(raw[0], LEFT, RIGHT, W), scale(raw[1], TOP, BOTTOM, H)


# ---------- a pretend fight ----------
fight = [("Tamsin", 19, rgb(150, 90, 220)), ("Goblin", 15, rgb(70, 150, 70)),
         ("Brom", 12, rgb(210, 110, 40)), ("Wolf", 8, rgb(110, 120, 140))]
turn, round_no = 0, 1

def draw():
    name, init, color = fight[turn]
    now = time.localtime()
    fb.fill(BG)
    big_text("%02d:%02d" % (now[3], now[4]), 14, 4, WHITE)
    big_text("Round %d" % round_no, 58, 2, GREY)
    fb.ellipse(160, 180, 84, 84, WHITE, True)      # the token's ring
    fb.ellipse(160, 180, 78, 78, color, True)
    big_text(name[0], 148, 8, WHITE)               # its picture goes here later
    big_text(name, 284, min(5, 300 // (len(name) * 8)), WHITE)
    big_text("'s turn", 328, 2, GREY)
    for i in range(1, 4):
        n = fight[(turn + i) % len(fight)]
        y = 336 + i * 34
        fb.fill_rect(20, y, 280, 28, n[2])
        fb.text(n[0], 32, y + 10, WHITE)
        fb.text(str(n[1]), 270, y + 10, WHITE)
    show()

# ---------- Wi-Fi and the clock ----------
def join(wlan, name, password):
    """Try one network. True if it worked."""
    print("Wi-Fi: trying", name)
    wlan.connect(name, password)
    for _ in range(30):                     # wait up to 15 seconds
        if wlan.isconnected():
            print("Wi-Fi: connected as", wlan.ifconfig()[0])
            return True
        time.sleep_ms(500)
    print("Wi-Fi: no luck, status", wlan.status())
    wlan.disconnect()                       # give up, ready for the next one
    return False

def connect():
    """Join the strongest network we know. True if it worked."""
    wlan = network.WLAN(network.STA_IF)     # STA: join a network, like a phone does
    wlan.active(True)
    nearby = wlan.scan()                    # every network it can hear
    nearby.sort(key=lambda net: net[3], reverse=True)   # net[3] is the signal strength
    tried = []
    for net in nearby:
        for name, password in secrets.WIFI.items():
            if net[0] == name.encode() and name not in tried:
                tried.append(name)
                if join(wlan, name, password):
                    return True
    print("Wi-Fi: couldn't join any network we know")
    return False

def set_clock():
    """Ask the internet for the time, then store it as local time."""
    try:
        ntptime.settime()                   # sets the Pico's clock to UTC
    except OSError as e:
        print("Clock: couldn't get the time:", e)
        return                              # keep the time we had
    t = time.localtime(time.time() + int(secrets.UTC_OFFSET * 3600))
    RTC().datetime((t[0], t[1], t[2], t[6], t[3], t[4], t[5], 0))
    print("Clock: set to %02d:%02d" % (t[3], t[4]))


def next_turn():
    global turn, round_no
    turn += 1
    if turn == len(fight):   # past the last one: a new round
        turn = 0
        round_no += 1

def last_turn():
    global turn, round_no
    if turn > 0:
        turn -= 1
    elif round_no > 1:       # back into the round before
        turn = len(fight) - 1
        round_no -= 1

start_screen()
draw()
if connect():        # new
    set_clock()      # new
draw()               # new: show the corrected time
minute = time.localtime()[4]
while True:
    spot = read_touch()
    if spot:
        x, y = spot
        print("touched pixel:", x, y)
        if x < W // 2:
            last_turn()
        else:
            next_turn()
        draw()
        fb.ellipse(x, y, 6, 6, WHITE, True)   # a dot where you touched
        show()
        while not touch_irq():   # wait for the finger to lift
            time.sleep_ms(20)
        time.sleep_ms(150)
    if time.localtime()[4] != minute:
        minute = time.localtime()[4]
        draw()
    time.sleep_ms(20)
