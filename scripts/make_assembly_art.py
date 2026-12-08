#!/usr/bin/env python3
"""Draws the pictures of docs/guide/assembly.md into docs/images/assembly/.

    python3 scripts/make_assembly_art.py

Plain SVG, written by hand below: one function a picture, built from a few
shared parts (the Pi, the cartridge's shells, the case's back). Lengths
are millimetres times a scale, so the parts keep their proportions: the Pi
is 65 x 30 mm, the case 134.6 x 81.3 mm. The pictures follow the order of
the case's own manual, but they are drawings of our own.
"""

from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "docs" / "images" / "assembly"

PAPER = "#f6f1e7"
INK = "#2b2622"
SOFT = "#8a8378"
SHELL = "#dcd8cf"
SHELL_IN = "#c9c4b9"
SHELL_DARK = "#a9a498"
PCB = "#2f8f5b"
PCB_DARK = "#1f6b42"
BOARD = "#2a2a30"
GOLD = "#d9a441"
METAL = "#c5c8cc"
GO = "#f26b1d"  # arrows: what moves
OK = "#1a8f8a"
NO = "#c9314a"
FONT = "font-family='Helvetica Neue, Helvetica, Arial, sans-serif'"


def svg(w, h, body, title):
    title = title.replace("'", "&#39;")
    return (
        f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 {w} {h}' width='{w}' height='{h}' role='img' aria-label='{title}'>"
        f"<title>{title}</title>"
        f"<rect width='{w}' height='{h}' rx='18' fill='{PAPER}'/>"
        f"{body}</svg>\n"
    )


def text(x, y, s, size=17, fill=INK, anchor="start", weight=500):
    return f"<text x='{x}' y='{y}' {FONT} font-size='{size}' font-weight='{weight}' fill='{fill}' text-anchor='{anchor}'>{s}</text>"


def tag(x, y, letter, fill=GO):
    """A part's letter as the manual prints it: [A]."""
    return (
        f"<rect x='{x - 19}' y='{y - 17}' width='38' height='28' rx='7' fill='{fill}'/>"
        + text(x, y + 4, f"[{letter}]", 17, "#fff", "middle", 700)
    )


def arrow(x1, y1, x2, y2, color=GO, width=9):
    """A fat arrow from (x1, y1) to (x2, y2)."""
    import math

    a = math.atan2(y2 - y1, x2 - x1)
    head = width * 2.4
    bx, by = x2 - head * math.cos(a), y2 - head * math.sin(a)
    px, py = math.sin(a) * head * 0.62, -math.cos(a) * head * 0.62
    return (
        f"<line x1='{x1}' y1='{y1}' x2='{bx:.1f}' y2='{by:.1f}' stroke='{color}' stroke-width='{width}' stroke-linecap='round'/>"
        f"<polygon points='{x2},{y2} {bx + px:.1f},{by + py:.1f} {bx - px:.1f},{by - py:.1f}' fill='{color}'/>"
    )


def leader(x1, y1, x2, y2):
    """A thin line from a word to the thing it names, with a dot on it."""
    return (
        f"<line x1='{x1}' y1='{y1}' x2='{x2}' y2='{y2}' stroke='{INK}' stroke-width='1.6'/>"
        f"<circle cx='{x2}' cy='{y2}' r='3.4' fill='{INK}'/>"
    )


def mark(x, y, ok, r=17):
    if ok:
        return (
            f"<circle cx='{x}' cy='{y}' r='{r}' fill='{OK}'/>"
            f"<path d='M{x - r * 0.45},{y} l{r * 0.3},{r * 0.32} l{r * 0.55},-{r * 0.62}' fill='none' stroke='#fff' stroke-width='4' stroke-linecap='round' stroke-linejoin='round'/>"
        )
    d = r * 0.4
    return (
        f"<circle cx='{x}' cy='{y}' r='{r}' fill='{NO}'/>"
        f"<path d='M{x - d},{y - d} L{x + d},{y + d} M{x + d},{y - d} L{x - d},{y + d}' stroke='#fff' stroke-width='4' stroke-linecap='round'/>"
    )


def step_no(n):
    return f"<circle cx='44' cy='44' r='24' fill='{INK}'/>" + text(44, 52, str(n), 24, "#fff", "middle", 700)


# --- parts -----------------------------------------------------------------


def pi(x, y, s, header=False, ghost=False):
    """The Pi Zero 2 W seen from its component side, the 40 holes along the
    bottom: power, USB and HDMI then sit on the top edge (left to right),
    the camera connector on the left and the card slot on the right."""
    w, h = 65 * s, 30 * s
    op = " opacity='0.45'" if ghost else ""
    o = [f"<g{op}>"]
    o.append(f"<rect x='{x}' y='{y}' width='{w}' height='{h}' rx='{3 * s}' fill='{PCB}' stroke='{PCB_DARK}' stroke-width='2'/>")
    for cx, cy in ((3.5, 3.5), (61.5, 3.5), (3.5, 26.5), (61.5, 26.5)):
        o.append(f"<circle cx='{x + cx * s}' cy='{y + cy * s}' r='{1.5 * s}' fill='{PAPER}' stroke='{GOLD}' stroke-width='{0.5 * s}'/>")
    # The 40 holes (or pins).
    if header:
        o.append(f"<rect x='{x + 7.2 * s}' y='{y + 23.7 * s}' width='{50.6 * s}' height='{5.2 * s}' fill='#17171a'/>")
    for i in range(20):
        for j in range(2):
            cx, cy = x + (8.4 + i * 2.54) * s, y + (25 + j * 2.54) * s
            if header:
                o.append(f"<rect x='{cx - 0.5 * s}' y='{cy - 0.5 * s}' width='{s}' height='{s}' fill='{GOLD}'/>")
            else:
                o.append(f"<circle cx='{cx}' cy='{cy}' r='{0.85 * s}' fill='{PAPER}' stroke='{GOLD}' stroke-width='{0.45 * s}'/>")
    # Ports on the top edge.
    for px, pw in ((7.5, 8), (20.1, 8)):
        o.append(f"<rect x='{x + px * s}' y='{y - 1 * s}' width='{pw * s}' height='{5.5 * s}' rx='{0.8 * s}' fill='{METAL}' stroke='{INK}' stroke-width='1.4'/>")
    o.append(f"<rect x='{x + 46.5 * s}' y='{y - 0.6 * s}' width='{11.5 * s}' height='{7.2 * s}' rx='{0.8 * s}' fill='{METAL}' stroke='{INK}' stroke-width='1.4'/>")
    # Processor, radio can, card slot, camera connector.
    o.append(f"<rect x='{x + 32 * s}' y='{y + 8 * s}' width='{12 * s}' height='{12 * s}' fill='#1d1d21'/>")
    o.append(f"<rect x='{x + 13 * s}' y='{y + 13.5 * s}' width='{9 * s}' height='{7.5 * s}' rx='{0.6 * s}' fill='{METAL}' stroke='{INK}' stroke-width='1'/>")
    o.append(f"<rect x='{x + 51.5 * s}' y='{y + 9.5 * s}' width='{12.5 * s}' height='{12 * s}' rx='{0.6 * s}' fill='{METAL}' stroke='{INK}' stroke-width='1.4'/>")
    o.append(f"<rect x='{x - 0.5 * s}' y='{y + 6.5 * s}' width='{3.6 * s}' height='{17 * s}' fill='#e8e2d2' stroke='{INK}' stroke-width='1'/>")
    o.append("</g>")
    return "".join(o)


# Where things are on the Pi, in millimetres from its top left corner.
PI_PWR = (11.5, 1.5)
PI_USB = (24.1, 1.5)
PI_HDMI = (52.2, 2.5)
PI_SD = (64, 15.5)
PI_HOLES = (32.5, 26.3)

# The cartridge's half shells: the body, and the narrow tab that goes into
# the case first. The Pi lies 7.5 mm in from the left and 3.5 mm down.
SHELL_W, SHELL_H, TAB_W, TAB_H = 80, 37, 56, 10
PI_AT = (7.5, 3.5)


def shell_path(x, y, s):
    w, h, tw, th = SHELL_W * s, SHELL_H * s, TAB_W * s, TAB_H * s
    tx = x + (w - tw) / 2
    r = 2.4 * s
    return (
        f"M{x + r},{y} H{x + w - r} Q{x + w},{y} {x + w},{y + r} V{y + h - r} Q{x + w},{y + h} {x + w - r},{y + h} "
        f"H{tx + tw} V{y + h + th - r} Q{tx + tw},{y + h + th} {tx + tw - r},{y + h + th} H{tx + r} "
        f"Q{tx},{y + h + th} {tx},{y + h + th - r} V{y + h} H{x + r} Q{x},{y + h} {x},{y + h - r} V{y + r} Q{x},{y} {x + r},{y} Z"
    )


def shell1(x, y, s, posts=True):
    """The half the Pi lies in, open side up: a tray with four posts and an
    opening for the card in its right wall."""
    o = [f"<path d='{shell_path(x, y, s)}' fill='{SHELL}' stroke='{INK}' stroke-width='2.4' stroke-linejoin='round'/>"]
    o.append(f"<rect x='{x + 3 * s}' y='{y + 2 * s}' width='{74 * s}' height='{33.5 * s}' rx='{1.5 * s}' fill='{SHELL_IN}' stroke='{SHELL_DARK}' stroke-width='1.4'/>")
    o.append(f"<rect x='{x + 14 * s}' y='{y + 35.5 * s}' width='{52 * s}' height='{9.5 * s}' fill='{SHELL_IN}' stroke='{SHELL_DARK}' stroke-width='1.4'/>")
    # The card's opening in the right wall.
    o.append(f"<rect x='{x + 77 * s}' y='{y + 12 * s}' width='{3.4 * s}' height='{14 * s}' fill='{PAPER}' stroke='{INK}' stroke-width='1.6'/>")
    if posts:
        for cx, cy in ((3.5, 3.5), (61.5, 3.5), (3.5, 26.5), (61.5, 26.5)):
            px, py = x + (PI_AT[0] + cx) * s, y + (PI_AT[1] + cy) * s
            o.append(f"<circle cx='{px}' cy='{py}' r='{2.3 * s}' fill='{SHELL}' stroke='{INK}' stroke-width='1.6'/>")
            o.append(f"<circle cx='{px}' cy='{py}' r='{0.9 * s}' fill='{GOLD}' stroke='{INK}' stroke-width='1'/>")
    return "".join(o)


def shell2(x, y, s, screws=False, ghost=False):
    """The cover: plain, with a hole for a screw in each corner."""
    op = " opacity='0.55'" if ghost else ""
    o = [f"<g{op}><path d='{shell_path(x, y, s)}' fill='{SHELL}' stroke='{INK}' stroke-width='2.4' stroke-linejoin='round'/>"]
    for cx, cy in ((3.5, 3.5), (61.5, 3.5), (3.5, 26.5), (61.5, 26.5)):
        px, py = x + (PI_AT[0] + cx) * s, y + (PI_AT[1] + cy) * s
        o.append(f"<circle cx='{px}' cy='{py}' r='{2.1 * s}' fill='{SHELL_IN}' stroke='{INK}' stroke-width='1.6'/>")
        if screws:
            o.append(f"<circle cx='{px}' cy='{py}' r='{1.5 * s}' fill='{METAL}' stroke='{INK}' stroke-width='1.2'/>")
            o.append(f"<path d='M{px - s},{py} h{2 * s} M{px},{py - s} v{2 * s}' stroke='{INK}' stroke-width='1.4'/>")
    o.append("</g>")
    return "".join(o)


def board_a(x, y, s, ghost=False):
    """[A], the case's own board, seen from above once it lies on the Pi:
    black, with the socket for the flat cable. Its spring pins are on the
    other side, along the bottom, and its contacts fill the tab."""
    op = " opacity='0.5'" if ghost else ""
    w, h = 65 * s, 30 * s
    tw, tx = 50 * s, x + 7.5 * s
    o = [f"<g{op}>"]
    o.append(
        f"<path d='M{x + 2 * s},{y} H{x + w - 2 * s} Q{x + w},{y} {x + w},{y + 2 * s} V{y + h} H{tx + tw} V{y + h + 11 * s} H{tx} V{y + h} H{x} V{y + 2 * s} Q{x},{y} {x + 2 * s},{y} Z' "
        f"fill='{BOARD}' stroke='#000' stroke-width='2'/>"
    )
    for cx, cy in ((3.5, 3.5), (61.5, 3.5), (3.5, 26.5), (61.5, 26.5)):
        o.append(f"<circle cx='{x + cx * s}' cy='{y + cy * s}' r='{1.5 * s}' fill='{PAPER}' stroke='{GOLD}' stroke-width='{0.5 * s}'/>")
    # Where the spring pins are soldered: two rows of dots.
    for i in range(20):
        for j in range(2):
            o.append(f"<circle cx='{x + (8.4 + i * 2.54) * s}' cy='{y + (25 + j * 2.54) * s}' r='{0.55 * s}' fill='{GOLD}'/>")
    # The cable's socket.
    o.append(f"<rect x='{x + 20.6 * s}' y='{y + 11.6 * s}' width='{7 * s}' height='{3.4 * s}' fill='#e8e2d2' stroke='{INK}' stroke-width='1.2'/>")
    o.append(f"<rect x='{x + 20.2 * s}' y='{y + 10 * s}' width='{7.8 * s}' height='{1.6 * s}' fill='#111' stroke='{INK}' stroke-width='1'/>")
    o.append("</g>")
    return "".join(o)


A_SOCKET = (24.1, 12)


def cable_over(px, py, s, locked=True):
    """[C] plugged into the Pi under [A], folded over [A]'s far edge and
    down to the socket."""
    cx = px + PI_USB[0] * s
    run = 9 if locked else 5.6
    return (
        f"<path d='M{cx - 2 * s},{py - 1.6 * s} h{4 * s} v{run * s} h{1.2 * s} v{2.6 * s} h-{6.4 * s} v-{2.6 * s} h{1.2 * s} Z' fill='#d08a3c' stroke='{INK}' stroke-width='1.4' stroke-linejoin='round'/>"
        f"<rect x='{cx - 4.2 * s}' y='{py - 4.2 * s}' width='{8.4 * s}' height='{3 * s}' rx='{0.8 * s}' fill='#3a3a40' stroke='{INK}' stroke-width='1.4'/>"
    )


def cable_c(x, y, s, length):
    """[C], the flat cable, hanging down from its plug at (x, y)."""
    return (
        f"<rect x='{x - 4.2 * s}' y='{y - 4.5 * s}' width='{8.4 * s}' height='{5.2 * s}' rx='{0.8 * s}' fill='#3a3a40' stroke='{INK}' stroke-width='1.4'/>"
        f"<path d='M{x - 2 * s},{y + 0.7 * s} h{4 * s} v{length * s} h{1.2 * s} v{2.6 * s} h-{6.4 * s} v-{2.6 * s} h{1.2 * s} Z' fill='#d08a3c' stroke='{INK}' stroke-width='1.4' stroke-linejoin='round'/>"
    )


MID = 54  # the cartridge's raised middle, the part seen in the case's back


def cartridge(x, y, s, arrow_color=None):
    """The closed cartridge from its label side, the narrow end down: thin
    wings left and right of a raised middle."""
    w = SHELL_W * s
    mx = x + (SHELL_W - MID) / 2 * s
    o = [f"<path d='{shell_path(x, y, s)}' fill='{SHELL_IN}' stroke='{INK}' stroke-width='2.2' stroke-linejoin='round'/>"]
    o.append(f"<rect x='{mx}' y='{y}' width='{MID * s}' height='{47 * s}' rx='{2 * s}' fill='{SHELL_DARK}' stroke='{INK}' stroke-width='2'/>")
    o.append(f"<rect x='{mx + 7 * s}' y='{y + 5 * s}' width='{(MID - 14) * s}' height='{9 * s}' rx='{4.5 * s}' fill='{SHELL}' stroke='{INK}' stroke-width='1.4'/>")
    o.append(text(x + w / 2, y + 11.2 * s, "GPi CASE", 4.2 * s, SOFT, "middle", 700))
    o.append(f"<rect x='{mx + 7 * s}' y='{y + 17 * s}' width='{(MID - 14) * s}' height='{12 * s}' rx='{1.5 * s}' fill='#e9a23b' stroke='{INK}' stroke-width='1.2'/>")
    fill = arrow_color or SHELL
    o.append(f"<path d='M{x + w / 2 - 4 * s},{y + 33 * s} h{8 * s} l-{4 * s},{4.5 * s} Z' fill='{fill}' stroke='{INK}' stroke-width='1.2'/>")
    return "".join(o)


def case_back(x, y, s, cartridge_up=0.0):
    """The case from behind: the bay the cartridge goes into at the top,
    the shoulder buttons, the battery's door. [cartridge_up]: how far (mm)
    the cartridge sticks out of the top; None: no cartridge."""
    w, h = 81.3 * s, 134.6 * s
    cx = x + 0.65 * s
    mx = cx + (SHELL_W - MID) / 2 * s
    o = [f"<rect x='{x}' y='{y}' width='{w}' height='{h}' rx='{6 * s}' fill='{SHELL}' stroke='{INK}' stroke-width='2.4'/>"]
    o.append(f"<rect x='{mx - s}' y='{y}' width='{(MID + 2) * s}' height='{49 * s}' fill='{SHELL_IN}' stroke='{INK}' stroke-width='1.6'/>")
    if cartridge_up is not None:
        o.append(cartridge(cx, y + 1.2 * s - cartridge_up * s, s))
        # The case's shoulders hide the cartridge's wings.
        for sx, sw in ((x, mx - s - x), (mx + (MID + 1) * s, x + w - mx - (MID + 1) * s)):
            o.append(f"<path d='M{sx},{y + 50 * s} V{y + 6 * s} Q{sx},{y} {sx + 6 * s},{y} H{sx + sw} V{y + 50 * s} Z' fill='{SHELL}' stroke='{INK}' stroke-width='2.4' stroke-linejoin='round'/>" if sx == x else
                     f"<path d='M{sx},{y + 50 * s} V{y} H{sx + sw - 6 * s} Q{sx + sw},{y} {sx + sw},{y + 6 * s} V{y + 50 * s} Z' fill='{SHELL}' stroke='{INK}' stroke-width='2.4' stroke-linejoin='round'/>")
        o.append(f"<rect x='{x + 1.4}' y='{y + 46 * s}' width='{w - 2.8}' height='{6 * s}' fill='{SHELL}'/>")
    # The power switch's knob on the top edge.
    o.append(f"<rect x='{x + 70.5 * s}' y='{y - 1.8 * s}' width='{6 * s}' height='{2.2 * s}' rx='{0.8 * s}' fill='#2f2f35' stroke='{INK}' stroke-width='1.2'/>")
    for sx in (x + 5 * s, x + w - 23 * s):
        o.append(f"<rect x='{sx}' y='{y + 56 * s}' width='{18 * s}' height='{7 * s}' rx='{2 * s}' fill='{SHELL_IN}' stroke='{INK}' stroke-width='1.4'/>")
    o.append(f"<rect x='{x + 12 * s}' y='{y + 72 * s}' width='{w - 24 * s}' height='{50 * s}' rx='{3 * s}' fill='{SHELL_IN}' stroke='{INK}' stroke-width='1.6'/>")
    o.append(text(x + w / 2, y + 99 * s, "Battery", 4 * s, SOFT, "middle"))
    return "".join(o)


def cover_b(x, y, hgt=62, wid=22):
    """[B], the rubber cover, upright, its peg at the top."""
    return (
        f"<rect x='{x}' y='{y}' width='{wid}' height='{hgt}' rx='7' fill='#2f2f35' stroke='{INK}' stroke-width='1.6'/>"
        f"<path d='M{x + wid / 2},{y} v-14 h-16' fill='none' stroke='#2f2f35' stroke-width='6' stroke-linecap='round' stroke-linejoin='round'/>"
        f"<g transform='rotate(-90 {x + wid / 2 + 4} {y + hgt / 2})'>" + text(x + wid / 2 + 4, y + hgt / 2 + 4, "Micro SD", 10, "#fff", "middle", 700) + "</g>"
    )


# --- pictures ----------------------------------------------------------------


def parts():
    w, h = 760, 430
    s = 2.6
    o = [text(32, 44, "The parts", 22, INK, weight=700)]
    # The two shells, closed, as they come.
    o.append(shell2(40, 84, s))
    o.append(text(40 + 40 * s, 84 + 62 * s, "The cartridge: two half shells", 16, INK, "middle"))
    o.append(text(40 + 40 * s, 84 + 62 * s + 20, "pressed together, no screws yet", 15, SOFT, "middle"))
    # [A]
    ax, ay = 300, 80
    o.append(board_a(ax, ay, s))
    o.append(tag(ax + 65 * s - 8, ay - 4, "A"))
    o.append(text(ax + 32.5 * s, ay + 50 * s, "The case's board", 16, INK, "middle"))
    # [B]: the rubber cover of the card's opening.
    bx, by = 536, 96
    o.append(cover_b(bx, by))
    o.append(tag(bx + 52, by + 6, "B"))
    o.append(text(bx + 11, by + 92, "Rubber cover", 16, INK, "middle"))
    o.append(text(bx + 11, by + 112, "for the card's opening", 15, SOFT, "middle"))
    # [C]
    cx, cy = 690, 104
    o.append(cable_c(cx, cy, 3, 16))
    o.append(tag(cx + 44, cy + 2, "C"))
    o.append(text(cx, cy + 92, "Flat cable", 16, INK, "middle"))
    # [D] and the screwdriver.
    dx, dy = 330, 318
    for i in range(4):
        sx = dx + i * 34
        o.append(f"<rect x='{sx - 8}' y='{dy}' width='16' height='7' rx='2' fill='{METAL}' stroke='{INK}' stroke-width='1.4'/>")
        o.append(f"<rect x='{sx - 3}' y='{dy + 7}' width='6' height='22' fill='{METAL}' stroke='{INK}' stroke-width='1.4'/>")
        o.append(f"<path d='M{sx - 3},{dy + 13} h6 M{sx - 3},{dy + 18} h6 M{sx - 3},{dy + 23} h6' stroke='{INK}' stroke-width='1'/>")
    o.append(tag(dx + 148, dy + 14, "D"))
    o.append(text(dx + 51, dy + 58, "4 screws", 16, INK, "middle"))
    px, py = 540, 318
    o.append(f"<rect x='{px}' y='{py}' width='74' height='22' rx='10' fill='#5aa0d6' stroke='{INK}' stroke-width='1.6'/>")
    o.append(f"<rect x='{px + 74}' y='{py + 8}' width='82' height='6' fill='{METAL}' stroke='{INK}' stroke-width='1.4'/>")
    o.append(text(px + 78, py + 58, "Screwdriver", 16, INK, "middle"))
    # What you bring.
    o.append(pi(40, 300, 2.6))
    o.append(text(40 + 32.5 * 2.6, 300 + 30 * 2.6 + 26, "Your Raspberry Pi Zero 2 W", 16, INK, "middle"))
    return svg(w, h, "".join(o), "The parts: the cartridge's two shells, board A, rubber cover B, flat cable C, four screws D, a screwdriver, and the Raspberry Pi")


def check_pi():
    w, h = 760, 300
    s = 4.4
    o = [text(32, 44, "Check the Pi before you start", 22, INK, weight=700)]
    o.append(pi(40, 96, s))
    o.append(mark(40 + 65 * s - 6, 92, True))
    o.append(text(40 + 32.5 * s, 96 + 30 * s + 30, "40 empty holes: Zero 2 W", 17, INK, "middle", 700))
    o.append(pi(430, 96, s, header=True))
    o.append(mark(430 + 65 * s - 6, 92, False))
    o.append(text(430 + 32.5 * s, 96 + 30 * s + 30, "Pins soldered in: Zero 2 WH. Doesn't fit", 17, INK, "middle", 700))
    return svg(w, h, "".join(o), "A Pi Zero 2 W with 40 empty holes fits; a Zero 2 WH with soldered pins does not")


def cartridge_out():
    w, h = 760, 600
    s = 2.9
    x, y = 250, 190
    o = [step_no(1), text(84, 52, "Switch off, pull the cartridge out", 22, INK, weight=700)]
    o.append(case_back(x, y, s, cartridge_up=30))
    o.append(arrow(x - 34, y + 20 * s, x - 34, y - 26 * s))
    o.append(leader(x + 81.3 * s + 60, y - 40, x + 73.5 * s, y - 0.7 * s))
    o.append(text(x + 81.3 * s + 68, y - 36, "Power switch, on the", 16, INK, weight=700))
    o.append(text(x + 81.3 * s + 68, y - 15, "top edge: OFF", 16, INK, weight=700))
    o.append(text(x + 81.3 * s + 30, y + 30 * s, "The cartridge slides", 16, INK))
    o.append(text(x + 81.3 * s + 30, y + 30 * s + 21, "out through the top", 16, INK))
    o.append(text(x + 81.3 * s + 30, y + 30 * s + 42, "edge, like a game", 16, INK))
    o.append(text(x + 81.3 * s + 30, y + 30 * s + 63, "cartridge. It can sit tight.", 16, INK))
    o.append(text(x - 24, y + 100 * s, "The back of the case", 16, SOFT, "end"))
    return svg(w, h, "".join(o), "Step 1: with the power switch off, the cartridge slides up out of the back of the case")


def open_cartridge():
    w, h = 760, 520
    s = 3.1
    o = [step_no(2), text(84, 52, "Open the cartridge, take out [A] and [B]", 22, INK, weight=700)]
    x, y = 50, 300
    o.append(shell2(x, y - 200, s, ghost=True))
    o.append(text(x + 40 * s, y - 200 + 20 * s, "Shell 2: the cover", 16, INK, "middle"))
    o.append(shell1(x, y, s))
    o.append(text(x + 40 * s, y + 47 * s + 26, "Shell 1: the tray with four posts", 16, INK, "middle"))
    o.append(arrow(x + 80 * s + 26, y - 20, x + 80 * s + 26, y - 90))
    o.append(text(x + 80 * s + 46, y - 50, "Lift off", 16, INK))
    ax, ay = 470, 240
    o.append(board_a(ax, ay, 3.0))
    o.append(tag(ax + 65 * 3.0 + 30, ay + 20, "A"))
    bx, by = 520, 410
    o.append(cover_b(bx, by))
    o.append(tag(bx + 58, by + 30, "B"))
    o.append(arrow(x + 62 * s, y + 18 * s, ax - 22, ay + 70))
    o.append(text(ax + 32.5 * 3, ay - 22, "Lift both out and put them aside", 16, SOFT, "middle"))
    return svg(w, h, "".join(o), "Step 2: the cartridge's two shells pull apart; board A and rubber cover B come out of shell 1")


def cable_in_pi():
    w, h = 760, 570
    s = 6.2
    x, y = 150, 270
    o = [step_no(3), text(84, 52, "Plug the cable [C] into the Pi's USB port", 22, INK, weight=700)]
    o.append(pi(x, y, s))
    ux, uy = x + PI_USB[0] * s, y + PI_USB[1] * s
    px = x + PI_PWR[0] * s
    hx = x + PI_HDMI[0] * s
    # The cable above its port, plug down.
    o.append(f"<g transform='rotate(180 {ux} {uy - 128})'>" + cable_c(ux, uy - 128, s * 0.52, 9) + "</g>")
    o.append(arrow(ux, uy - 78, ux, uy - 14))
    o.append(tag(ux + 60, uy - 150, "C"))
    o.append(text(ux, uy + 8, "USB", 13, INK, "middle", 700))
    o.append(mark(ux, uy + 5.6 * s + 16, True, 14))
    o.append(text(px, uy + 8, "PWR IN", 13, INK, "middle", 700))
    o.append(mark(px, uy + 5.6 * s + 16, False, 14))
    o.append(text(hx, y - 20, "HDMI", 15, SOFT, "middle"))
    o.append(text(380, y + 30 * s + 40, "Hold the Pi like this: chips up, the 40 holes toward you.", 17, INK, "middle"))
    o.append(text(380, y + 30 * s + 66, "Two ports look the same. The cable goes into the one nearer the middle", 17, INK, "middle"))
    o.append(text(380, y + 30 * s + 90, "(printed USB on the board), not the one at the corner (PWR IN).", 17, INK, "middle"))
    o.append(leader(x + 65 * s + 50, y + 15.5 * s, x + 64 * s, y + 15.5 * s))
    o.append(text(x + 65 * s + 58, y + 15.5 * s + 6, "Card slot", 15, SOFT))
    return svg(w, h, "".join(o), "Step 3: flat cable C plugs into the Pi's USB port, the micro-USB port nearer the middle of the board, not the PWR port at the corner")


def pi_in_shell():
    w, h = 760, 530
    s = 5.4
    x, y = 60, 190
    o = [step_no(4), text(84, 52, "Lay the Pi into shell 1", 22, INK, weight=700)]
    o.append(shell1(x, y, s))
    px, py = x + PI_AT[0] * s, y + PI_AT[1] * s
    o.append(pi(px, py, s))
    o.append(cable_c(px + PI_USB[0] * s, py - 0.2 * s, s * 0.6, 14))
    for cx, cy in ((3.5, 3.5), (61.5, 3.5), (3.5, 26.5), (61.5, 26.5)):
        ax, ay = px + cx * s, py + cy * s
        o.append(arrow(ax, ay - 46, ax, ay - 12, width=6))
    o.append(leader(x + 80 * s + 44, y + 6 * s, x + 78.6 * s, y + 19 * s))
    o.append(text(x + 80 * s + 50, y + 6 * s - 6, "Card slot at the", 15, INK))
    o.append(text(x + 80 * s + 50, y + 6 * s + 13, "opening in the wall", 15, INK))
    o.append(text(x + 40 * s, y + 47 * s + 30, "The four holes of the Pi sit on the four posts.", 17, INK, "middle"))
    o.append(text(x + 40 * s, y + 47 * s + 54, "The 40 holes point to the narrow end of the shell.", 17, INK, "middle"))
    o.append(text(x + 40 * s, y - 34, "The cable just lies loose on the Pi for now", 15, SOFT, "middle"))
    return svg(w, h, "".join(o), "Step 4: the Pi lies in shell 1 on the four posts, its 40 holes toward the narrow end and its card slot at the opening in the side wall")


def board_on_pi():
    w, h = 760, 540
    s = 5.4
    x, y = 60, 210
    o = [step_no(5), text(84, 52, "Lay the board [A] on top of the Pi", 22, INK, weight=700)]
    o.append(shell1(x, y, s))
    px, py = x + PI_AT[0] * s, y + PI_AT[1] * s
    o.append(pi(px, py, s))
    o.append(board_a(px, py, s))
    o.append(cable_over(px, py, s, locked=False))
    o.append(tag(px + 58 * s, py + 9 * s, "A"))
    o.append(arrow(px + 44 * s, py - 70, px + 44 * s, py + 5 * s))
    o.append(leader(x + 80 * s + 44, y + 44 * s, px + 46.5 * s, py + 26.3 * s))
    o.append(text(x + 80 * s + 50, y + 44 * s - 6, "Spring pins on the underside:", 15, INK))
    o.append(text(x + 80 * s + 50, y + 44 * s + 13, "these dots meet the 40 holes", 15, INK))
    o.append(text(x + 40 * s, y + 47 * s + 30, "Same four posts. Its wide tab fills the narrow end.", 17, INK, "middle"))
    o.append(text(x + 40 * s, y + 47 * s + 54, "Lift the cable first: it must end up on top of [A], not under it.", 17, INK, "middle"))
    return svg(w, h, "".join(o), "Step 5: board A lies on top of the Pi on the same four posts; its spring pins on the underside meet the Pi's 40 holes, and the flat cable comes up over its edge")


def latch():
    w, h = 760, 400
    o = [step_no(6), text(84, 52, "Lock the cable into the socket on [A]", 22, INK, weight=700)]
    # Three close-ups from the side: latch out, cable in, latch in.
    names = ("1. Pull the dark bar out", "2. Push the cable in, all the way", "3. Push the bar back in")
    for i, name in enumerate(names):
        x, y = 50 + i * 236, 150
        o.append(f"<rect x='{x}' y='{y}' width='200' height='150' rx='14' fill='#fff' stroke='{SHELL_DARK}' stroke-width='1.6'/>")
        # The socket's body and its bar.
        o.append(f"<rect x='{x + 100}' y='{y + 50}' width='74' height='50' fill='#e8e2d2' stroke='{INK}' stroke-width='1.8'/>")
        out = i < 2
        bx = x + (72 if out else 88)
        o.append(f"<rect x='{bx}' y='{y + 58}' width='30' height='34' fill='#111' stroke='{INK}' stroke-width='1.6'/>")
        if i > 0:
            o.append(f"<rect x='{x + 14}' y='{y + 70}' width='{100 if i else 60}' height='10' fill='#d08a3c' stroke='{INK}' stroke-width='1.4'/>")
        if i == 0:
            o.append(arrow(x + 96, y + 34, x + 58, y + 34, width=6))
        if i == 1:
            o.append(arrow(x + 20, y + 110, x + 70, y + 110, width=6))
        if i == 2:
            o.append(arrow(x + 58, y + 34, x + 96, y + 34, width=6))
            o.append(mark(x + 176, y + 24, True, 14))
        o.append(text(x + 100, y + 180, name, 16, INK, "middle", 700))
    o.append(text(380, 104, "Close up, turned so the cable comes from the left. The bar moves only about a millimetre.", 16, SOFT, "middle"))
    o.append(text(380, 372, "Tug the cable gently afterwards: it must not slide out.", 17, INK, "middle"))
    return svg(w, h, "".join(o), "Step 6: pull the socket's dark bar out, push the flat cable in all the way, push the bar back in")


def close_up():
    w, h = 760, 500
    s = 3.6
    x, y = 36, 200
    o = [step_no(7), text(84, 52, "Fit the cover [B], close, four screws", 22, INK, weight=700)]
    o.append(shell1(x, y, s, posts=False))
    px, py = x + PI_AT[0] * s, y + PI_AT[1] * s
    o.append(board_a(px, py, s))
    o.append(cable_over(px, py, s))
    bx, by = x + 80 * s, y + 11.4 * s
    o.append(cover_b(bx + 50, by, hgt=15 * s, wid=20))
    o.append(arrow(bx + 44, by + 7.5 * s, bx + 6, by + 7.5 * s, width=6))
    o.append(tag(bx + 96, by + 20, "B"))
    o.append(text(x + 40 * s, y + 47 * s + 28, "a. Press [B] into the opening", 16, INK, "middle", 700))
    o.append(text(x + 40 * s, y + 47 * s + 49, "in the side wall", 16, INK, "middle", 700))
    x2, s2 = 450, 3.4
    o.append(shell2(x2, y, s2, screws=True))
    o.append(tag(x2 + 56 * s2, y + 7 * s2, "D"))
    o.append(text(x2 + 40 * s2, y + 18 * s2, "Shell 2", 16, SOFT, "middle"))
    o.append(text(x2 + 40 * s2, y + 47 * s2 + 28, "b. Shell 2 on top, then the", 16, INK, "middle", 700))
    o.append(text(x2 + 40 * s2, y + 47 * s2 + 49, "four screws [D]. Snug, not tight", 16, INK, "middle", 700))
    o.append(text(380, 104, "Screws only after shell 2 is on. Nothing should be pinched: the shells close flat.", 16, SOFT, "middle"))
    return svg(w, h, "".join(o), "Step 7: rubber cover B presses into the opening in shell 1's side wall, shell 2 goes on top, and four screws D hold it")


def into_case():
    w, h = 760, 660
    s = 2.7
    x, y = 90, 270
    o = [step_no(8), text(84, 52, "Set the switch in the bay, slide the cartridge in", 22, INK, weight=700)]
    o.append(case_back(x, y, s, cartridge_up=None))
    swx, swy = x + 29.6 * s, y + 16 * s
    o.append(f"<rect x='{swx}' y='{swy}' width='{22 * s}' height='{13 * s}' rx='4' fill='{SHELL}' stroke='{INK}' stroke-width='1.4'/>")
    o.append(text(swx + 11 * s, swy + 4.6 * s, "SAFE SHUTDOWN", 2.2 * s, INK, "middle", 700))
    o.append(f"<rect x='{swx + 6.5 * s}' y='{swy + 6.8 * s}' width='{9 * s}' height='{3.8 * s}' rx='3' fill='#fff' stroke='{INK}' stroke-width='1.2'/>")
    o.append(f"<rect x='{swx + 6.9 * s}' y='{swy + 7.2 * s}' width='{4 * s}' height='{3 * s}' rx='2' fill='{GO}' stroke='{INK}' stroke-width='1'/>")
    o.append(text(swx + 5.4 * s, swy + 10 * s, "ON", 2.3 * s, INK, "end", 700))
    o.append(text(swx + 16.6 * s, swy + 10 * s, "OFF", 2.3 * s, INK, "start", 700))
    tx = x + 81.3 * s + 60
    o.append(leader(tx - 8, y + 34 * s - 22, swx + 22 * s, swy + 3 * s))
    o.append(text(tx, y + 34 * s - 16, "First: slide SAFE SHUTDOWN to ON,", 17, INK, weight=700))
    o.append(text(tx, y + 34 * s + 6, "the knob to the left", 17, INK, weight=700))
    o.append(text(tx, y + 34 * s + 30, "It sits in the empty bay on the back, so it can", 15, SOFT))
    o.append(text(tx, y + 34 * s + 49, "only be reached while the cartridge is out.", 15, SOFT))
    # The cartridge above the bay, on its way down.
    cy = y - 52 * s - 30
    o.append(cartridge(x + 0.65 * s, cy, s, arrow_color=GO))
    o.append(arrow(x - 34, cy + 10 * s, x - 34, y + 16 * s))
    o.append(text(tx, cy + 20 * s, "Then: narrow end first, label facing you,", 17, INK, weight=700))
    o.append(text(tx, cy + 20 * s + 22, "down into the bay until it sits flush", 17, INK, weight=700))
    return svg(w, h, "".join(o), "Step 8: the SAFE SHUTDOWN switch in the empty cartridge bay goes to ON, then the cartridge slides down into the case, narrow end first")


def card():
    w, h = 760, 400
    s = 3.6
    x, y = 300, 90
    o = [text(32, 44, "Where the card goes, later", 22, INK, weight=700)]
    o.append(cartridge(x, y, s))
    # The opening in the left side, its cover folded up, the card going in.
    o.append(f"<rect x='{x - 3}' y='{y + 11 * s}' width='7' height='{15 * s}' fill='{PAPER}' stroke='{INK}' stroke-width='1.6'/>")
    o.append(f"<g transform='rotate(-50 {x} {y + 10 * s})'><rect x='{x - 10}' y='{y + 10 * s - 56}' width='14' height='54' rx='5' fill='#2f2f35' stroke='{INK}' stroke-width='1.6'/></g>")
    o.append(tag(x - 70, y + 2 * s, "B"))
    kx, ky = x - 150, y + 12.5 * s
    o.append(f"<path d='M{kx},{ky} h46 v{11 * s} h-38 l-8,-8 Z' fill='#2f2f35' stroke='{INK}' stroke-width='1.6'/>")
    for i in range(6):
        o.append(f"<rect x='{kx + 30}' y='{ky + 4 + i * (11 * s - 8) / 6}' width='13' height='{(11 * s - 8) / 6 - 2.5}' fill='{GOLD}'/>")
    o.append(arrow(kx + 58, ky + 5.5 * s, x - 10, ky + 5.5 * s, width=6))
    o.append(text(380, y + 47 * s + 44, "Seen from the back, the opening is in the left side. Shown with the cartridge out;", 17, INK, "middle"))
    o.append(text(380, y + 47 * s + 68, "it can stay in the case. Fold the cover [B] aside, push the card in, fold it back.", 17, INK, "middle"))
    o.append(text(380, y + 47 * s + 92, "The card's gold contacts face you, toward the back of the case. Don't force it.", 17, SOFT, "middle"))
    return svg(w, h, "".join(o), "The microSD card goes into the opening in the side of the cartridge, under rubber cover B, while the cartridge is out of the case")


PICTURES = {
    "parts": parts,
    "check-pi": check_pi,
    "step-1-cartridge-out": cartridge_out,
    "step-2-open": open_cartridge,
    "step-3-cable": cable_in_pi,
    "step-4-pi-in-shell": pi_in_shell,
    "step-5-board": board_on_pi,
    "step-6-latch": latch,
    "step-7-close": close_up,
    "step-8-into-case": into_case,
    "card": card,
}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, draw in PICTURES.items():
        (OUT / f"{name}.svg").write_text(draw())
        print(name)
