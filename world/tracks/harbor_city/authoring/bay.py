"""Blender 4.5: blender -b --factory-startup --python-exit-code 1 -P bay.py

Local coordinates in metres, front towards -Y (Godot +Z). Site centres are
Godot X,Z. UV >= 0 counts curtain wall bays/storeys, U < 0 is solid trim.
One mesh per building, shared geometry for the background; no texture atlas.
"""
import math
import sys
from math import cos, sin, tau
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[1]
WHITE, PEARL, SILVER = "f1f4f0", "d6e3e7", "a9c2cd"
BRASS, CEDAR, INK, MOSS = "e3ad68", "b87848", "254153", "428460"
SEA, JADE, SKY, BLUE = "367699", "24888c", "619eb6", "295979"


def color(hexcode):
    return tuple((c / 255.0) ** 2.2 for c in bytes.fromhex(hexcode)) + (1,)


def oval(a, b, n=24, power=1, phase=0):
    def signed(v):
        return math.copysign(abs(v) ** power, v)
    return [(a * signed(cos(t)), b * signed(sin(t)))
            for t in (phase + tau * i / n for i in range(n))]


def ring(outline, z, scale=1, x=0, y=0, turn=0):
    return [(x + scale * (u * cos(turn) - v * sin(turn)),
             y + scale * (v * cos(turn) + u * sin(turn)),
             z(u, v) if callable(z) else z) for u, v in outline]


class Building:
    def __init__(self):
        self.vertices = []
        self.faces = []
        self.uv = []
        self.colors = []

    def face(self, points, tint, uv=None):
        start = len(self.vertices)
        self.vertices.extend(points)
        self.faces.append(tuple(range(start, len(self.vertices))))
        self.uv.extend(uv or [(-1, 0)] * len(points))
        self.colors.extend([color(tint)] * len(points))

    def skin(self, lo, hi, tint, floors=0, bay=2.1, start=0, closed=True):
        """Wrap a continuous metric grid around a perimeter, including its seam."""
        lengths = [math.dist(lo[i - 1], lo[i]) for i in range(len(lo))]
        width = sum(lengths)
        bays = max(1, round(width / bay))
        u = 0
        for i in range(1, len(lo) + int(closed)):
            j = i % len(lo)
            end = u + bays * lengths[j] / width
            uv = [(u, start), (end, start), (end, start + floors), (u, start + floors)]
            self.face((lo[i - 1], lo[j], hi[j], hi[i - 1]), tint, uv if floors else None)
            u = end

    def body(self, lo, hi, tint, floors=0, bay=2.1, soffit=None):
        self.skin(lo, hi, tint, floors, bay)
        self.face(lo[::-1], soffit or (INK if floors else tint))
        self.face(hi, PEARL if floors else tint)

    def slab(self, outline, z, thick, tint, scale=1, x=0, y=0, soffit=None):
        top = [(u, v, h + thick) for u, v, h in ring(outline, z, scale, x, y)]
        base = [(u, v, h - thick) for u, v, h in top]
        self.body(base, top, tint, soffit=soffit)

    def beam(self, a, b, width, tint, depth=None):
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        right = Vector((0, 0, 1)).cross(axis)
        if right.length < 0.001:
            right = Vector((1, 0, 0))
        right.normalize()
        side = axis.cross(right) * ((depth or width) * 0.5)
        right *= width * 0.5
        corners = [-right - side, right - side, right + side, -right + side]
        self.body([tuple(a + p) for p in corners], [tuple(b + p) for p in corners], tint)

    def mesh(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        if mesh.validate():
            raise ValueError(name)
        layer = mesh.uv_layers.new(name="Bays")
        layer.data.foreach_set("uv", [v for u, floor in self.uv for v in (u, 1 - floor)])
        colors = mesh.color_attributes.new("Finish", "BYTE_COLOR", "CORNER")
        colors.data.foreach_set("color", [v for rgba in self.colors for v in rgba])
        mesh.update()
        return mesh


def forum(m, glass, floors, shift):
    """Offset garden plates and planted brows over a recessed double-height lobby."""
    plan = oval(17, 11, 20, 0.63)
    m.body(ring(plan, -0.1, 0.8), ring(plan, 4.6, 0.8), BLUE, 1, 1.8)
    for x in (-13, -7, 7, 13):
        m.beam((x, -8.6, 0), (x * 1.15, -9.1, 4.6), 0.53, SILVER)
    for i in range(floors):
        z = 4.6 + 4.1 * i
        s = 1 - i * 0.067
        x = sin(i * 1.35) * shift
        m.slab(plan, z, 0.56, WHITE, s + 0.085, x, soffit=CEDAR if not i else PEARL)
        m.slab(plan, z + 0.56, 0.4, MOSS, s + 0.04, x)
        m.body(ring(plan, z + 0.96, s, x), ring(plan, z + 4.1, s, x), glass, 1, 1.65)
    m.slab(plan, z + 4.1, 0.52, WHITE, s + 0.07, x)


def surf(m, glass, amplitude, crests):
    """Continuous folded tide roof, open at both ends, with splayed ribs."""
    plan = oval(18, 10, 28, 0.76)
    m.body(ring(plan, -0.1, 0.78), ring(plan, 5.1, 0.85), BLUE, 1, 1.55)
    m.slab(plan, 5.1, 0.48, PEARL, 1.04, soffit=BRASS)

    def wave(u, v):
        return 12.5 + amplitude * sin(u * crests / 18) - 0.19 * v

    edge = ring(plan, lambda u, v: wave(u, v) + 0.68)
    m.skin(ring(plan, 5.58, 0.89), edge, glass, 2, 1.65)
    # A ruled surface, with the same height function along both long edges.
    for i in range(22):
        x = -21 + i * 42 / 22
        p = [(u, v, wave(u, v) + 0.28)
             for u, v in [(x, -12), (x + 42 / 22, -12), (x + 42 / 22, 12), (x, 12)]]
        m.body(p, [(u, v, z + 0.83) for u, v, z in p], WHITE, soffit=BRASS)
    for x in range(-16, 17, 4):
        m.beam((x * 0.82, -9, 0), (x * 1.16, -11.5, wave(x * 1.16, -11.5) + 0.6),
               0.32, WHITE, 0.58)


def atrium(m, glass, levels):
    """Elliptical public gallery; an open oculus, not a painted skylight."""
    outline = oval(20, 12)
    for i in range(levels):
        z = i * 5.2
        lo, hi = 0.76 + 0.06 * i, 0.81 + 0.06 * i
        m.skin(ring(outline, z - 0.1, lo), ring(outline, z + 4.5, hi), glass, 1, 1.6)
        m.skin(ring(outline[::-1], z - 0.1, 0.46), ring(outline[::-1], z + 4.5, 0.46), BRASS)
        inner, outer = 0.41, hi + 0.12
        # Join outer and courtyard edges with a horizontal annulus.
        inside = ring(outline, z + 4.5, inner)
        outside = ring(outline, z + 4.5, outer)
        top = ring(outline, z + 5.2, outer)
        lip = ring(outline, z + 5.2, inner)
        m.skin(outside, top, WHITE)
        m.skin(inside, outside, CEDAR)
        m.skin(top, lip, PEARL)
        m.skin(lip, inside, WHITE)
    for i, (x, y) in enumerate(oval(18, 10.8, 14)):
        dx, dy = (-y * 0.21, x * 0.08)
        m.beam((x, y, 0), (x + dx, y + dy, 4.58), 0.46, WHITE)
        m.beam((x, y, 0), (x - dx, y - dy, 4.58), 0.46, WHITE)


def opera(m, glass, sails):
    """A fan of leaning porcelain shells around the performance hall."""
    base = oval(18, 11, 24)
    m.body(ring(base, -0.1, 0.86), ring(base, 6, 0.95), glass, 1, 1.65)
    m.slab(base, 6, 0.69, WHITE, 1.08, soffit=BRASS)
    for j in range(sails):
        t = j / (sails - 1)
        x = 23 * (t - 0.5)
        height = 14 + 6 * sin(t * 2.6)
        wing = oval(8.8, 10, 16)
        root = ring(wing, 6.69, 0.91, x * 0.9)
        ridge = ring(wing, lambda u, v: height + v * 0.55 - u * 0.25, 0.78, x + 2, 1)
        peak = [(u + 0.4, v, h + 1) for u, v, h in ridge]
        m.skin(root, ridge, PEARL if j % 2 else WHITE)
        m.skin(ridge, peak, BRASS)
        m.face(peak, WHITE)
    for x, y in oval(18, 11, 16):
        m.beam((x * 0.92, y * 0.92, 0), (x, y, 6.05), 0.43, WHITE)


def arcade(m, glass, mirror):
    """A crescent plan with a recessed arcade facing the plaza."""
    def arc(radius, z):
        return [(radius * sin(a), radius * cos(a) - 21, z)
                for a in (1.04 - 2.08 * i / 20 for i in range(21))]
    for i in range(3):
        h = i * 4.8
        r = 13.8 - 0.66 * i
        shell = arc(26, h - 0.08) + arc(r, h - 0.08)[::-1]
        m.body(shell, [(x, y, h + 4.22) for x, y, _ in shell], glass, 1, 1.7)
        deck = arc(27, h + 4.22) + arc(r - 2.6, h + 4.22)[::-1]
        m.body(deck, [(x, y, h + 4.8) for x, y, _ in deck], WHITE, soffit=BRASS)
    for x, y, z in arc(11.9, 0)[::2]:
        m.beam((x, y, z), (x + mirror * 0.7, y, 4.32), 0.35, WHITE)


def pinnacle(m):
    """Chamfered financial tower. Paired corner spines converge at the crown."""
    plan = [(22, 13), (13, 22), (-13, 22), (-22, 13),
            (-22, -13), (-13, -22), (13, -22), (22, -13)]
    profile = [(-0.1, 1.16), (23, 1), (115, 0.82), (167, 0.71), (188, 0.45), (209, 0.06)]
    for (z, r), (top, s) in zip(profile, profile[1:]):
        m.skin(ring(plan, z, r), ring(plan, top, s), BLUE if z < 167 else SKY,
               round((top - z) / 4), 2.25, start=round(z / 4))
        for p, q in zip(ring(plan, z, r * 1.01), ring(plan, top, s * 1.01)):
            m.beam(p, q, 1.28 if z < 167 else 0.89, WHITE)
        m.slab(plan, top - 1.2, 1.24, SILVER, s + 0.021)
    m.beam((0, 0, 206), (0, 0, 220), 0.85, PEARL)


def bamboo(m):
    """Two counter-wound ribbons follow the tower's changing radius."""
    levels = [(-0.1, 21), (16, 25), (48, 26), (84, 23), (113, 18), (137, 12), (158, 3.5)]
    unit = oval(1, 1, 32)
    for (z, r), (top, s) in zip(levels, levels[1:]):
        m.skin(ring(unit, z, r), ring(unit, top, s), JADE, (top - z) / 4, 2.3, z / 4)
        # A single chord across a full storey group dives behind the glass.
        # Limit each rib to 15 degrees of sweep (at most 23 cm of sag).
        spans = math.ceil((top - z) / 18)
        for sign in (-1, 1):
            for i in range(12):
                rib = []
                for j in range(spans + 1):
                    h = z + (top - z) * j / spans
                    radius = r + (s - r) * j / spans + 0.36
                    angle = (i + sign * h / 36) * tau / 12
                    rib.append((radius * cos(angle), radius * sin(angle), h))
                for a, b in zip(rib, rib[1:]):
                    m.beam(a, b, 0.70, PEARL)
    m.slab(unit, 158, 0.8, PEARL, 4)


def campus(m):
    plan = oval(16, 13, 16, 0.54)
    for side, height in [(-1, 116), (1, 86)]:
        x = side * 27
        top = ring(plan, height, 0.93, x + 4, 0, 0.13 * side)
        m.body(ring(plan, -0.1, 1, x), top, SEA if side < 0 else SKY, round(height / 4))
        m.slab(plan, height, 1.5, WHITE, 1, x + 4)
        for i in range(0, len(plan), 2):
            m.beam(ring(plan, 0, 1.01, x)[i], top[i], 0.76, PEARL)
    bridge = oval(29, 8, 16, 0.52)
    for i, z in enumerate([14, 42, 73]):
        y = -7 if i % 2 else 6
        m.body(ring(bridge, z, 1, 2, y), ring(bridge, z + 6.1, 1, 2, y), BLUE, 1)
        for h in (z, z + 6.1):
            m.slab(bridge, h, 1.22, BRASS, 1.04, 2, y)
        m.slab(bridge, z + 7.32, 0.8, MOSS, 0.95, 2, y)
        for j in range(6):
            a = 4 * j - 10
            m.beam((a, y - 8.1, z + 1), (a + 4, y - 8.1, z + 6.1), 0.45, BRASS)


def sail(m, glass, height, lean):
    """A lenticular office blade with a sloping, cantilevered crown."""
    plan = oval(15, 9.5, 16)
    lo = ring(plan, -0.1)
    hi = ring(plan, lambda u, v: height + u * lean * 0.052, 0.82, lean, 0, 0.29)
    m.body(lo, hi, glass, round(height / 4))
    m.body(hi, [(x, y, z + 1.3) for x, y, z in hi], WHITE)
    for i in range(0, 16, 2):
        m.beam(lo[i], hi[i], 0.57, PEARL)


def terminal(m, glass, slope):
    """Logistics pavilion: recessed sectional doors, folded roof and V-braces."""
    plan = oval(15, 7, 16, 0.43)
    m.body(ring(plan, -0.1, 0.93), ring(plan, 6.3), SILVER)
    def roof(x, y):
        t = (x + 16) * 6 / 32
        return 9.24 + (1 - abs(t % 2 - 1)) * slope - y * 0.09

    # Add the valley and ridge points to both elevations of the clerestory.
    clerestory = []
    for i, (x, y) in enumerate(plan):
        u, v = plan[i - 1]
        knots = [-16 + j * 32 / 6 for j in range(1, 6)]
        for p in (knots if x > u else reversed(knots)):
            if min(u, x) + 0.01 < p < max(u, x) - 0.01:
                clerestory.append((p, v + (p - u) * (y - v) / (x - u)))
        clerestory.append((x, y))
    m.skin(ring(clerestory, 6.3), ring(clerestory, roof), glass, 1, 1.6)
    for x in (-9, -3, 3, 9):
        m.face([(x - 2.5, -7.1, 0), (x + 2.5, -7.1, 0),
                (x + 2.5, -7.1, 5.1), (x - 2.5, -7.1, 5.1)], INK,
               [(0, -3), (1, -3), (1, -2), (0, -2)])
        m.beam((x - 2.5, -7.2, 5.2), (x + 2.5, -7.2, 5.2), 0.24, BRASS)
    for x in (-12, 0, 12):
        for sign in [-1, 1]:
            m.beam((x, -8.6, 0), (x + sign * 2.3, -9.6, 5.84), 0.24, WHITE)
    m.slab(oval(15.6, 2.1, 16, 0.54), 5.75, 0.42, BRASS, y=-8)
    for i in range(6):
        a = -16 + i * 32 / 6
        b = a + 32 / 6
        panel = [(x, y, 9 + ((i + k) % 2) * slope - y * 0.09)
                 for x, y, k in [(a, -9, 0), (b, -9, 1), (b, 8, 1), (a, 8, 0)]]
        m.body(panel, [(x, y, z + 0.56) for x, y, z in panel], WHITE, soffit=PEARL)


def grove(m, n):
    """An inhabited gap between buildings, with a stone seat around the garden."""
    bed = oval(9.5, 4.6, 16)
    m.slab(bed, -0.09, 0.75, PEARL)
    m.slab(bed, 0.66, 0.28, MOSS, 0.94)
    for i in range(n):
        x, y = 12 * (i / (n - 1) - 0.5), 1.4 * sin(i * 4)
        h = 4.4 + 1.6 * cos(i * 2.4)
        m.beam((x, y, 0.94), (x + 0.48, y, h), 0.26, "806456")
        for dx, dy, dz, tint in [(-1.2, 0.7, 0.1, "387e5b"), (1.5, -0.5, 0.6, "65a847"),
                                  (0.1, 0.2, 1.9, "87b950")]:
            crown = oval(2.56, 2.15, 7, phase=i + dx)
            a, b, z = x + dx, y + dy, h + dz
            waist = ring(crown, z, 1, a, b)
            m.skin(ring(crown, z - 1.15, 0.42, a, b), waist, tint)
            m.body(waist, ring(crown, z + 1.38, 0.52, a + 0.2, b), tint)


def skyline(m, glass, facet):
    plan = oval(14, 12, 10, 0.65 if facet else 1)
    mid = ring(plan, 39, 1.04, 2)
    cap = ring(plan, lambda u, v: 65 + u * 0.64, 0.76, -3, 0, 0.4)
    m.skin(ring(plan, -0.1), mid, glass, 10)
    m.skin(mid, cap, glass, 7)
    m.body(cap, [(x, y, z + 1.4) for x, y, z in cap], PEARL)


def sites():
    # X, Z in the race plane, yaw in Blender degrees. Link decks end at ±22.5 m.
    place("Meridian", 408, 12, 28, pinnacle)
    place("Spring", 264, -444, 0, bamboo)
    place("CloudLink", -438, -325, 93, campus)
    place("GardenLink", -62, -172, 12, campus, scale=0.82)

    # Civic promenade / start straight. Leave both sides of the timing gate open.
    place("WaveLibrary", -214, -39, -7, surf, SKY, 3.7, 2.9)
    place("Crescent", -151, -40, 0, arcade, JADE, 1)
    place("Gallery", -86, -34, 5, atrium, SEA, 3)
    place("ShellHall", -21, -37, 3, opera, SKY, 3)
    place("NorthGardens", 59, -30.2, 0, forum, JADE, 5, 1.6)
    place("EastGallery", 143, -31.5, 0, atrium, BLUE, 4)
    place("BayTheatre", 216, -43, 3, opera, SEA, 4)
    place("WestPier", -246, 32, 156, atrium, JADE, 2)
    place("ParkHouse", -182, 37, 182, forum, BLUE, 4, -2.4)
    place("MusicBox", -108, 36, 174, opera, JADE, 4)
    place("ArcWalk", -38, 39, 180, arcade, SEA, -1)
    place("SouthGallery", 59, 32.2, 180, atrium, SKY, 5)
    place("EastGardens", 143, 30.8, 180, forum, SEA, 4, -1.8)
    place("TideMuseum", 225, 36, 165, surf, JADE, -3.6, 3.3)

    # Innovation coast; keep the inner hairpin low and let the spire read above it.
    place("Marina", 310, -33, -114, forum, SEA, 6, 2.4)
    place("DesignLab", 311, -118, -84, surf, SKY, -3.1, 4.1)
    place("NorthPier", 298, -211, -68, arcade, BLUE, -1)
    place("Research", 229, -111, 90, atrium, JADE, 3)
    place("HealthClub", 189, -192, -166, forum, SKY, 3, 2.2)
    place("Exchange", 111, -201, 178, surf, SEA, 2.9, 4.3)
    place("HarborCenter", 162, -282, -7, opera, BLUE, 3)
    place("SailingClub", 28, -260, 123, atrium, SEA, 2)

    # Factory loading halls sit south of the independent stack and silo assemblies.
    place("Foundry", 91, -300, 0, terminal, JADE, 1.6, scale=0.86)
    place("Elevator", -65, -295, 180, terminal, BLUE, 1.1, scale=0.93)
    place("Customs", -5, -302, 168, terminal, SEA, 1.5)
    place("Depot", -143, -307, 180, terminal, SKY, 1.9)
    place("PortOffice", 28, -382, -11, surf, JADE, -3.4, 3.4, scale=0.86)
    place("Shipyard", -206, -383, 18, terminal, SEA, 0.9, scale=0.88)

    # Western park edge.
    place("Maritime", -194, -245, 102, forum, SEA, 3, -2)
    place("Boathouse", -295, -263, 91, surf, BLUE, 3.7, 3.1)
    place("Arcade", -321, -191, 57, arcade, JADE, 1)
    place("SculptureHall", -368, -108, 87, opera, SEA, 3)
    place("Innovation", -355, -28, 121, forum, JADE, 5, 2.5)
    place("Stage", -213, -164, -68, opera, BLUE, 4)
    place("ArtCollege", -267, -108, -98, atrium, SKY, 3)


    for i, (x, z, yaw, h) in enumerate([
        (-235, 99, 14, 62), (-176, 114, 59, 95), (-99, 87, 153, 46),
        (3, 101, 9, 81), (82, 118, -26, 58), (181, 91, 37, 106),
        (300, 65, 122, 62), (362, -102, 73, 84), (390, -172, -28, 125),
        (320, -301, 116, 63), (219, -348, 44, 89), (84, -406, 5, 45),
        (-257, -425, 67, 52), (-369, -394, 73, 69), (-419, -196, 45, 58),
        (-423, -48, 12, 94), (-374, 54, 64, 57), (-183, -94, 17, 52),
        (-121, -85, 77, 63), (5, -89, 25, 80), (118, -100, 128, 58),
        (158, -133, -45, 97), (28, -182, 72, 42)
    ]):
        place(f"Fin{i:02}", x, z, yaw, sail, (JADE, SKY, SEA, BLUE)[i % 4],
              h, (-7, 5, -4, 8, -6)[i % 5])
    # Distant groups only. No building field behind the open water.
    for i, (cx, cz, n) in enumerate([
        (-466, 156, 5), (-256, 219, 4), (-35, 205, 6), (233, 222, 5), (442, 180, 4),
        (519, -160, 4), (448, -416, 5), (110, -539, 4), (-346, -531, 6), (-517, -240, 4)
    ]):
        for j in range(n):
            k = i * 7 + j
            place(f"Horizon{i}_{j}", cx + (j - n / 2) * 40, cz + 26 * sin(k * 4.6),
                  17 * k, skyline, (SEA, SKY, BLUE, JADE)[k % 4], k % 2,
                  scale=0.88 + 0.18 * cos(k), height=1.0 + 0.52 * sin(k * 2.3))
    for i, (x, z, yaw) in enumerate([
        (-239, -63, 17), (-183, -23, 0), (-118, -23, 0), (-54, -24, 0), (15, -26, 0),
        (100, -25, 5), (180, -26, -7), (-214, 22, 0), (-145, 26, 12), (-75, 26, -9),
        (3, 25, -12), (102, 24, 0), (186, 22, 0), (264, 17, 32),
        (236, -76, 90), (235, -153, 104), (294, -77, 92), (290, -170, 110),
        (150, -211, 0), (215, -274, -15), (62, -221, -20), (-183, -311, -7),
        (-221, -284, 88), (-277, -215, 57), (-249, -164, 43), (-348, -146, 61),
        (-354, -71, 97), (-285, -71, 120), (-292, 3, -28)
    ]):
        place(f"Garden{i:02}", x, z, yaw, grove, 2 + i % 2, scale=0.9 + sin(i) * 0.17)


MESHES = {}


def place(name, x, z, yaw, design, *args, scale=1, height=None):
    key = (design, args)
    if key not in MESHES:
        building = Building()
        design(building, *args)
        MESHES[key] = building.mesh(name)
    obj = bpy.data.objects.new(name, MESHES[key])
    bpy.context.collection.objects.link(obj)
    obj.location = (x, -z, -0.08)
    obj.rotation_euler.z = math.radians(yaw)
    obj.scale = (scale, scale, height or scale)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sites()
    if "--" in sys.argv:
        source = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(source))
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "bay.glb"), export_format="GLB",
                              export_animations=False, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True,
                              export_yup=True)
    print("Bay:", len(bpy.context.scene.objects), "sites;", len(MESHES), "unique meshes")
