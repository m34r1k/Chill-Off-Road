"""Models the SUV's shell in Blender and saves it as art/suv.blend:

    blender --background --factory-startup --python art/model_suv.py

This starts from nothing, so it throws away changes made by hand in suv.blend.
To keep those, leave this alone and only run art/export_car.py.

The pickups (art/model_dingo.py and art/model_dingo_crew.py) are made from the same
pieces, with other sizes.

Everything here is in the game's own axes (x to the right, y up, z to the back,
meters) and turned into Blender's at the very end. The parts of the car that
already fit inside (cabin, engine, chassis) set the shell's main sizes, which
are the same as in tools/car_shape.gd.
"""
import math
import os

import bpy
from mathutils import Vector as V
from mathutils.geometry import tessellate_polygon

HERE = os.path.dirname(os.path.abspath(__file__))

# --- Sizes shared with tools/car_shape.gd -------------------------------------------
AXLE, ARCH_R, ARCH_Y, SILL, BELT = 1.35, 0.52, -0.46, -0.30, 0.40
HOOD_FRONT, HOOD_BACK, NOSE, TAIL, RAKE = 0.33, -0.72, -1.955, 1.935, 0.06
SCREEN, REAR_GLASS, DECK, ROOF_W, BASE = -0.62, 1.86, 0.80, 0.69, 0.39
ROOF_FRONT, ROOF_REAR = -0.16, 1.68
SEAMS = [-0.60, 0.50, 1.33]        # Where the doors meet the body and each other.
AXLES = (-AXLE, AXLE)
HANDLES, HINGES = (.345, 1.175), (-.55, .55)                        # At the back and the front edge of each door.
STRIPS = ((-.58, .485), (.515, .6, .67, .74, .8))                 # Each rubbing strip, by the points it follows.
FUEL_FLAP = 1.62
STEP, STEP_LENGTH = 0.0, 1.44                                        # Its middle, and how long it is.
PADS, BRACKETS = (-.42, 0, .42), (-.5, .5)                           # What's on the step and under it, from its middle.

# What each material looks like in Blender. The game uses its own by the same names.
COLORS = {
    "paint": ((.27, .084, .021), .5, 0), "roof": ((.27, .084, .021), .5, 0), "trim": ((.012, .012, .013), .8, 0),
    "trim_on": ((.012, .012, .013), .8, 0), "metal": ((.26, .27, .28), .35, .65), "plate": ((.21, .22, .24), .45, .55),
    "glass": ((.008, .01, .013), .08, .3), "lamp": ((1, .93, .78), .2, 0), "tail": ((.25, .006, .005), .25, 0),
    "orange": ((.45, .06, .006), .4, 0), "red": ((.22, .012, .008), .5, 0), "label": ((.57, .54, .45), .7, 0),
}


class Part:
    """Faces by material, each turned to face `out`. Mirrored ones come in pairs."""

    def __init__(self, name):
        self.name, self.points, self.known, self.faces = name, [], {}, []

    def _at(self, p):
        key = (round(p[0], 5), round(p[1], 5), round(p[2], 5))
        if key not in self.known:
            self.known[key] = len(self.points)
            self.points.append(key)
        return self.known[key]

    def face(self, mat, pts, out):
        pts = [V(p) for p in pts]
        normal = V()
        for i in range(len(pts)):
            normal += pts[i].cross(pts[(i + 1) % len(pts)])
        if normal.length < 1e-9:
            return
        if normal.dot(V(out)) < 0:
            pts.reverse()
        ids = []
        for p in pts:
            i = self._at(p)
            if i not in ids:
                ids.append(i)
        if len(ids) > 2:
            self.faces.append((mat, ids))

    def both(self, mat, pts, out):
        self.face(mat, pts, out)
        self.face(mat, [(-p[0], p[1], p[2]) for p in pts], (-out[0], out[1], out[2]))

    def holed(self, mat, outer, holes, out, both=True):
        """A flat face with holes in it."""
        loops = [outer] + holes
        flat = [V(p) for loop in loops for p in loop]
        for t in tessellate_polygon([[V(p) for p in loop] for loop in loops]):
            (self.both if both else self.face)(mat, [flat[i] for i in t], out)

    def loft(self, mat, rings, caps=(True, True), both=False):
        """Joins closed outlines into a solid."""
        add = self.both if both else self.face
        mids = [sum((V(p) for p in r), V()) / len(r) for r in rings]
        for a, b, ma, mb in zip(rings, rings[1:], mids, mids[1:]):
            for k in range(len(a)):
                n = (k + 1) % len(a)
                quad = [a[k], a[n], b[n], b[k]]
                add(mat, quad, sum((V(p) for p in quad), V()) / 4 - (ma + mb) / 2)
        if caps[0]:
            add(mat, rings[0], mids[0] - mids[1])
        if caps[1]:
            add(mat, rings[-1], mids[-1] - mids[-2])

    def box(self, mat, at, size, cut=0.0, both=False, turn=None):
        """A box, its edges cut off by `cut`. `turn` maps its own axes to the car's."""
        hx, hy, hz = (s / 2 for s in size)
        turn = turn or (lambda p: V(p))
        rings = []
        ends = [(-hz, cut), (-hz + cut, 0), (hz - cut, 0), (hz, cut)] if cut else [(-hz, 0), (hz, 0)]
        for z, by in ends:
            x, y = hx - by, hy - by
            c = cut * (0.5 if by else 1)
            o = [(x, y - c), (x - c, y), (-x + c, y), (-x, y - c), (-x, -y + c), (-x + c, -y), (x - c, -y), (x, -y + c)] if cut else [(x, y), (-x, y), (-x, -y), (x, -y)]
            rings.append([V(at) + turn((p[0], p[1], z)) for p in o])
        self.loft(mat, rings, both=both)

    def tube(self, mat, path, r, sides=8, both=False):
        path, rings, across = [V(p) for p in path], [], None
        for i, p in enumerate(path):
            along = ((p - path[max(i - 1, 0)]).normalized() + (path[min(i + 1, len(path) - 1)] - p).normalized()).normalized()
            across = along.cross(V((0, 1, 0)) if abs(along.y) < .9 else V((1, 0, 0))) if across is None else across - along * across.dot(along)
            across.normalize()
            up = along.cross(across)
            rings.append([p + (across * math.cos(a) + up * math.sin(a)) * r for a in (math.tau * (k + .5) / sides for k in range(sides))])
        self.loft(mat, rings, both=both)

    def turned(self, mat, at, axis, profile, sides=14, both=False, close=False):
        """A round thing: [(radius, how far along the axis)]."""
        axis = V(axis).normalized()
        u = axis.cross(V((0, 1, 0)) if abs(axis.y) < .9 else V((1, 0, 0))).normalized()
        w = axis.cross(u)
        rings = [[V(at) + axis * d + (u * math.cos(a) + w * math.sin(a)) * r for a in (math.tau * (k + .5) / sides for k in range(sides))] for r, d in profile]
        add = self.both if both else self.face
        for (r0, d0), (r1, d1), a, b in zip(profile, profile[1:], rings, rings[1:]):
            for k in range(sides):
                n = (k + 1) % sides
                radial = (a[k] + a[n] + b[k] + b[n]) / 4 - V(at) - axis * (d0 + d1) / 2
                # Outward is to the left of the way the profile runs.
                add(mat, [a[k], a[n], b[n], b[k]], radial.normalized() * (d1 - d0) - axis * (r1 - r0))
        if close:
            add(mat, rings[-1], axis)

    def build(self):
        mesh = bpy.data.meshes.new(self.name)
        # The game's axes to Blender's.
        mesh.from_pydata([(p[0], -p[2], p[1]) for p in self.points], [], [f[1] for f in self.faces])
        names = []
        for mat, _ in self.faces:
            if mat not in names:
                names.append(mat)
                mesh.materials.append(material(mat))
        for poly, (mat, _) in zip(mesh.polygons, self.faces):
            poly.material_index = names.index(mat)
        mesh.validate()
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def material(name):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    color, rough, metal = COLORS[name]
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if name in ("lamp", "tail"):
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = .5
    return m


def lerp(a, b, t):
    return a + (b - a) * t


def unlerp(a, b, x):
    return (x - a) / (b - a)


def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def smooth(x):
    x = clamp(x)
    return x * x * (3 - 2 * x)


# --- The body side --------------------------------------------------------------------

def deck(z):
    return lerp(HOOD_FRONT, BELT, clamp(unlerp(NOSE + RAKE, SCREEN, z)))


def crease(z):
    """Height of the shoulder line, rising from the headlights to the doors."""
    return lerp(.238, .287, clamp(unlerp(NOSE, SCREEN, z)))


def arch_r(a):
    """The wheel openings are rounded squares rather than circles."""
    n = 2.8
    return ARCH_R * (abs(math.cos(a)) ** n + abs(math.sin(a)) ** n) ** (-1 / n)


ARCH_START = math.asin(.16 / .535)     # Where the opening meets the sill.


def arch_point(axle, a, more=0.0):
    r = arch_r(a) + more
    return axle - r * math.cos(a), ARCH_Y + r * math.sin(a)


def side_bottom(z):
    y = SILL
    for axle in AXLES:
        last = None
        for k in range(81):
            p = arch_point(axle, lerp(ARCH_START, math.pi - ARCH_START, k / 80))
            if last and last[0] <= z <= p[0]:
                y = max(y, lerp(last[1], p[1], unlerp(last[0], p[0], z)))
            last = p
    return y


def slim(z):
    """How much of its full width the body still has towards the nose and tail."""
    if z < -1.5:
        return lerp(.3, 1, smooth(unlerp(NOSE - .02, -1.6, z) ** .7)) if z > NOSE else .3
    return lerp(1, .35, clamp(unlerp(TAIL - .075, TAIL, z)))


def swell(z, y):
    """The wings bulge out over the wheels."""
    most = 0
    for axle in AXLES:
        dz, dy = axle - z, y - ARCH_Y
        r = math.hypot(dz, dy)
        a = math.atan2(max(dy, 0), dz)
        most = max(most, 1 - smooth((r / arch_r(clamp(a, ARCH_START, math.pi - ARCH_START)) - 1.0) / .36))
    return .045 * most


def side_ring(z, rake=0.0):
    """One side of the body at z, from the window line down to the sill."""
    top, c = deck(z + rake), crease(z)
    low = c - .036
    rows = [(DECK, top), (.836, top - .008), (.866, top - .032), (.884, c + .014), (.893, c), (.879, low),
            (.877, .12), (.882, .01), (.879, -.11), (.871, -.222), (.861, -.232), (.858, -.27), (.842, SILL)]
    bottom = side_bottom(z)
    ring = []
    for i, (x, y) in enumerate(rows):
        if i > 5:
            y = lerp(low, bottom, unlerp(low, SILL, y))
        x = DECK + (x - DECK) * slim(z)
        if i > 4:
            x += swell(z, y) * clamp(unlerp(low, low - .09, y))     # Not into the shoulder line.
        for seam in SEAMS:
            if i > 0 and abs(z - seam) < .005:
                x -= .012     # A real gap round each door.
        ring.append(V((x, y, z + rake * clamp(unlerp(SILL, top, y)))))
    return ring


def stations():
    zs = [(NOSE, RAKE), (NOSE + .035, RAKE * .5)]
    for axle in AXLES:
        for k in range(13):
            z = arch_point(axle, lerp(ARCH_START, math.pi - ARCH_START, k / 12))[0]
            if all(abs(z - s) > .03 for s in SEAMS):
                zs.append((z, 0))
    zs += [(HOOD_BACK, 0), (SCREEN - .004, 0), (round(TAIL - .075, 4), 0), (TAIL, -RAKE)]
    for s in SEAMS:
        zs += [(s + d, 0) for d in (-.01, -.004, .004, .01)]
    return sorted(zs)


def body_sides(b):
    zs = stations()
    rings = [side_ring(*s) for s in zs]
    for (z0, _), (z1, _), r0, r1 in zip(zs, zs[1:], rings, rings[1:]):
        gap = any(z0 > s - .005 and z1 < s + .005 for s in SEAMS)
        for i in range(len(r0) - 1):
            out = (.3, 1, 0) if i == 0 else ((1, -.2, 0) if i < 11 else (.4, -1, 0))
            b.both("trim" if i >= 9 or gap else "paint", [r0[i], r0[i + 1], r1[i + 1], r1[i]], out)
        # The wheel wells and the floor.
        y0, y1 = r0[-1].y, r1[-1].y
        e0, e1 = r0[-1], r1[-1]
        b.both("trim", [e0, e1, (.56, y1, e1.z), (.56, y0, e0.z)], (0, -1, 0))
        b.both("trim", [(.56, y0, e0.z), (.56, y1, e1.z), (.56, SILL, e1.z), (.56, SILL, e0.z)], (1, 0, 0))
        b.both("trim", [(.56, SILL, e0.z), (.56, SILL, e1.z), (0, SILL, e1.z), (0, SILL, e0.z)], (0, -1, 0))
    return rings[0], rings[-1]


# --- Front ------------------------------------------------------------------------------

def bow(x):
    return .014 * (1 - min(abs(x) / DECK, 1) ** 2)


def front(x, y, out=0.0):
    return V((x, y, NOSE + RAKE * clamp(unlerp(SILL, HOOD_FRONT, y)) - bow(x) - out))


def tail(x, y, out=0.0):
    return V((x, y, TAIL - RAKE * clamp(unlerp(SILL, BELT, y)) + bow(x) + out))


def end_face(b, ring, point, out, cols, hole=None):
    """The nose or the tailgate: rows as on the sides, so that they meet."""
    for i in range(len(ring) - 1):
        ys = ring[i].y, ring[i + 1].y
        xs = cols + [None]
        for k in range(len(cols)):
            if hole and hole[0] <= i < hole[1] and cols[k] < hole[2] - 1e-6:
                continue
            a0, a1 = point(cols[k], ys[0]), point(cols[k], ys[1])
            b0, b1 = (ring[i], ring[i + 1]) if xs[k + 1] is None else (point(xs[k + 1], ys[0]), point(xs[k + 1], ys[1]))
            b.both("trim" if i >= 9 else "paint", [a0, b0, b1, a1], out)


PANEL_X = .785       # Half the width of the dark panel that holds the grille and lights.


def nose(b, lamps, ring):
    top, bottom = ring[2].y + .004, ring[6].y
    ring = [V(p) for p in ring]
    cols = [0, .16, .32, .465, .63, PANEL_X]
    end_face(b, ring, front, (0, 0, -1), cols, (2, 6, PANEL_X))
    # The opening: a step in all round, then the panel at the back of it.
    top = ring[2].y
    deep, step = .027, .012
    ys = [ring[i].y for i in range(2, 7)]
    for x0, x1 in zip(cols, cols[1:]):
        b.both("paint", [front(x0, top), front(x1, top), front(x1, top - step, -deep), front(x0, top - step, -deep)], (0, -1, 0))
        b.both("paint", [front(x0, bottom), front(x1, bottom), front(x1, bottom + step, -deep), front(x0, bottom + step, -deep)], (0, 1, 0))
        b.both("trim", [front(x0, top - step, -deep), front(x1, top - step, -deep), front(x1, bottom + step, -deep), front(x0, bottom + step, -deep)], (0, 0, -1))
    wall = [front(PANEL_X, y) for y in ys]
    back = [front(PANEL_X, clamp(y, bottom + step, top - step), -deep) for y in ys]
    for i in range(len(ys) - 1):
        b.both("paint", [wall[i], wall[i + 1], back[i + 1], back[i]], (-1, 0, 0))
    lo, hi = bottom + .02, top - .02
    grille(b, lo, hi, deep)
    headlights(b, lamps, (top + bottom) / 2)
    bumper(b, lamps, True)


def grille(b, lo, hi, deep):
    for y, h in ((lo + .006, .016), (hi - .006, .016)):
        b.both("trim", [front(0, y - h / 2, .002), front(.452, y - h / 2, .002), front(.452, y + h / 2, .002), front(0, y + h / 2, .002)], (0, 0, -1))
        for e, o in ((-h / 2, (0, -1, 0)), (h / 2, (0, 1, 0))):
            b.both("trim", [front(0, y + e, .002), front(.452, y + e, .002), front(.452, y + e, -deep), front(0, y + e, -deep)], o)
    b.box("trim", front(.46, (lo + hi) / 2, -.016), (.018, hi - lo + .006, .036), .003, both=True)
    for k in range(5):
        y = lerp(lo + .03, hi - .03, k / 4)
        for x0, x1 in ((0, .225), (.225, .45)):
            f = [front(x, y + dy, d) for x in (x0, x1) for dy, d in ((-.007, -.004), (.005, -.009), (.005, -.026), (-.007, -.026))]
            b.both("plate", [f[0], f[1], f[5], f[4]], (0, .3, -1))
            b.both("trim", [f[1], f[2], f[6], f[5]], (0, 1, 0))
            b.both("trim", [f[0], f[3], f[7], f[4]], (0, -1, 0))
    letters(b, "label", "HOLLIS", (0, .022, front), .034, -1)


def headlights(b, lamps, mid):
    """Round and deep in their bowls, with a slim amber turn signal beside each."""
    for side in (1, -1):
        at = front(.632 * side, mid, -.03)
        b.turned("trim", at, (0, 0, -1), [(.101, 0), (.101, .022), (.094, .032), (.086, .032), (.08, .012)], 18)
        b.turned("metal", at, (0, 0, -1), [(.0865, .028), (.0865, .037), (.079, .037), (.074, .014)], 18)
        lamps[side].turned("lamp", at, (0, 0, -1), [(.078, .014), (.066, .026), (.036, .032)], 18, close=True)
        b.box("trim", front(.505 * side, mid, -.02), (.05, .15, .03), .005)
        b.box("orange", front(.505 * side, mid, -.004), (.03, .124, .014), .004)


def bumper(b, lamps, is_front):
    """Folded steel: a flat face with a slot in it, its ends swept back and up."""
    out = -1 if is_front else 1
    face = NOSE if is_front else TAIL
    top = -.045 if is_front else -.06
    def section(x):
        end = smooth(unlerp(.66, .93, abs(x)))
        back = .085 * end
        low = lerp(-.315, -.235, end)
        prof = [(-.06, top), (.045, top), (.078, top - .03), (.092, top - .075), (.092, lerp(-.235, -.2, end)), (.06, low), (-.06, low)]
        return [V((x, y, face + out * (d - back if d > 0 else d))) for d, y in prof]
    xs = [0, .44, .56, .68, .80, .875, .93]
    rings = [section(x) for x in xs]
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(len(r0) - 1):
            hint = [(0, 1, 0), (0, 1, out), (0, .4, out), (0, 0, out), (0, -1, out), (0, -1, 0)][k]
            b.both("trim", [r0[k], r0[k + 1], r1[k + 1], r1[k]], hint)
        b.both("trim", [r0[0], r0[-1], r1[-1], r1[0]], (0, 0, -out))
    b.both("trim", rings[-1], (1, 0, 0))
    z = face + out * .092
    flat = lambda p: V((p[0], p[1], p[2] * -out))
    if is_front:
        for side in (1, -1):
            # Fog lights, and a tow hook bolted on beside each.
            at = V((.665 * side, -.165, face - .0915))
            b.turned("trim", at, (0, -.05, -1), [(.056, -.02), (.056, .016), (.05, .024), (.042, .024), (.039, .008)], 12)
            lamps[side].turned("lamp", at, (0, -.05, -1), [(.039, .009), (.026, .016)], 12, close=True)
            hook(b, .52 * side, z, -1)
        # A skid plate under the nose, with pressed ribs.
        b.face("metal", [(-.5, -.312, NOSE - .04), (.5, -.312, NOSE - .04), (.5, -.372, NOSE + .5), (-.5, -.372, NOSE + .5)], (0, -1, -.3))
        b.face("metal", [(-.5, -.312, NOSE - .04), (.5, -.312, NOSE - .04), (.47, -.25, NOSE - .085), (-.47, -.25, NOSE - .085)], (0, -.3, -1))
        # An air intake across the middle, with bars in it.
        for y in (-.118, -.212):
            b.box("trim", (0, y, z - .006), (.84, .014, .022), .005)
        for x in (-.41, .41):
            b.box("trim", (x, -.165, z - .006), (.014, .1, .022), .005)
        for k in range(3):
            b.box("plate", (0, -.142 - k * .023, z - .001), (.79, .008, .01))
        # A raised lip along the middle, under the grille.
        b.box("trim", (0, top + .008, NOSE - .035), (1.02, .02, .06), .006)
    else:
        # Number plate in the middle, lit from above, and the tow hitch under it.
        b.box("trim", (0, -.165, z + .002), (.36, .115, .012), .004)
        b.box("label", (0, -.165, z + .009), (.325, .085, .006), .002)
        for k, x in enumerate((-.115, -.075, -.035, .03, .07, .11)):
            b.box("trim", (x, -.166, z + .0125), (.024 if k != 2 else .012, .05, .003))
        b.box("trim", (0, -.095, z + .012), (.14, .018, .03), .005)
        b.box("metal", (0, -.335, TAIL + .01), (.075, .06, .16), .008)
        b.box("trim", (0, -.335, TAIL + .0905), (.05, .036, .004))
        for side in (1, -1):
            b.box("red", (.66 * side, -.16, z + .001), (.13, .03, .01), .003)
            hook(b, .36 * side, z, 1)
        # Where you'd step up to load the roof.
        b.box("plate", (0, top + .003, TAIL + .012), (1.1, .008, .06), .002)


def hook(b, x, z, out):
    """A closed tow eye, cut from thick plate."""
    b.box("trim", (x, -.175, z + out * .004), (.05, .085, .012), .003)
    outer = [(-.0, .032), (.034, .03), (.058, .012), (.058, -.014), (.034, -.032), (0, -.034)]
    inner = [(0, .012), (.026, .012), (.038, .004), (.038, -.006), (.026, -.013), (0, -.013)]
    rings = [[(x + w, -.175 + p[1], z + out * (p[0] + .004)) for p in loop] for w in (-.009, .009) for loop in (outer, inner)]
    o0, i0, o1, i1 = rings
    for k in range(len(outer) - 1):
        b.face("red", [o0[k], o0[k + 1], i0[k + 1], i0[k]], (-1, 0, 0))
        b.face("red", [o1[k], o1[k + 1], i1[k + 1], i1[k]], (1, 0, 0))
        mid = (V(o0[k]) + V(o0[k + 1])) / 2 - V((x, -.175, z + out * .03))
        b.face("red", [o0[k], o0[k + 1], o1[k + 1], o1[k]], (0, mid.y, mid.z))
        b.face("red", [i0[k], i0[k + 1], i1[k + 1], i1[k]], (0, -mid.y, -mid.z))


# --- Back ---------------------------------------------------------------------------------

def back(b, lights, ring):
    cols = [0, .2, .4, .61, .72]
    end_face(b, ring, tail, (0, 0, 1), cols)
    strip = lambda x0, x1, y0, y1, out=.003: b.both("trim_on", [tail(x0, y0, out), tail(x1, y0, out), tail(x1, y1, out), tail(x0, y1, out)], (0, 0, 1))
    # The gap round the tailgate.
    strip(.602, .612, -.06, .39)
    # A shallow pressing across it, above and below the spare wheel.
    for y0, y1 in ((.325, .333), (-.03, -.022)):
        strip(0, .57, y0, y1, .0035)
    tail_lights(b, lights)
    # Hinges on the left, the handle on the right.
    for y in (.3, .02):
        b.box("trim", tail(-.6, y, .01), (.1, .05, .02), .005)
        b.box("trim", tail(-.607, y, .018), (.022, .06, .026), .006)
    b.box("trim", tail(.525, .15, .002), (.1, .06, .008), .003)
    b.box("trim", tail(.525, .155, .018), (.085, .02, .014), .004)
    letters(b, "label", "HOLLIS", (-.47, .245, tail), .026, 1)
    letters(b, "label", "MARMOT", (.47, .245, tail), .026, 1)
    # Bracket the spare wheel hangs from.
    b.box("trim", tail(0, .13, .012), (.24, .24, .03), .008)
    b.box("trim", tail(0, .13, .035), (.14, .14, .05), .01)
    bumper(b, None, False)
    # Between the rear window and the tailgate.
    y = BELT
    for x0, x1 in zip(cols, cols[1:] + [None]):
        p = ring[0] if x1 is None else tail(x1, y)
        e = DECK if x1 is None else x1
        b.both("paint", [tail(x0, y), p, (e, BASE, REAR_GLASS - .002), (x0, BASE, REAR_GLASS - .002)], (0, 1, 0))


def tail_lights(b, lights):
    for side in (1, -1):
        # Tall lights in a housing that stands proud: red, white to reverse, red, amber.
        x = .7 * side
        b.loft("trim", [[tail(x + dx * s, .19 + dy * s2, o) for dx, dy in ((-.072, -.165), (.072, -.165), (.086, -.15), (.086, .15), (.072, .165), (-.072, .165), (-.08, .15), (-.08, -.15))]
                        for s, s2, o in ((1, 1, -.01), (1, 1, .012), (.93, .965, .02))])
        def lens(part, mat, y0, y1, out):
            part.loft(mat, [[tail(x + dx * .06 * s, y, o) for dx, y in ((-1, y0 + c), (1, y0 + c), (1, y1 - c), (-1, y1 - c))] for s, c, o in ((1, 0, .012), (1, 0, .026), (.9, .006, .032))])
        lens(lights, "tail", .215, .335, .03)
        lens(lights, "tail", .045, .115, .03)
        lens(b, "label", .168, .206, .03)
        lens(b, "orange", .122, .16, .03)


def letters(b, mat, text, at, size, side, deep=.008):
    """Raised lettering on the nose (side -1) or the tailgate (1): its middle at `at`,
    `size` tall. `at` gives a point for (x, y, out), like front() and tail()."""
    curve = bpy.data.curves.new("letters", "FONT")
    curve.body, curve.size, curve.align_x, curve.align_y = text, size * 1.42, "CENTER", "CENTER"
    curve.resolution_u, curve.extrude, curve.space_character, curve.offset = 2, .5, 1.25, .0012
    obj = bpy.data.objects.new("letters", curve)
    mesh = obj.to_mesh()
    x0, y0, place = at
    for f in mesh.polygons:
        pts = [mesh.vertices[i].co for i in f.vertices]
        if f.normal.z < -.5:
            continue       # Nobody sees the backs.
        b.face(mat, [place(x0 + p.x * side, y0 + p.y, deep if p.z > 0 else 0) for p in pts], (f.normal.x * side, f.normal.y, f.normal.z * side))
    bpy.data.objects.remove(obj)
    bpy.data.curves.remove(curve)


# --- Cabin ----------------------------------------------------------------------------------

def half_width(y):
    return lerp(DECK, ROOF_W, unlerp(BASE, 1.0, y))


def a_pillar(y):
    return lerp(SCREEN, ROOF_FRONT, unlerp(BASE, 1.0, y))


def d_pillar(y):
    return lerp(REAR_GLASS, ROOF_REAR, unlerp(BASE, 1.0, y))


SIDE_N = V((1 - BASE, DECK - ROOF_W, 0)).normalized()
SCREEN_N = V((0, ROOF_FRONT - SCREEN, -(1 - BASE))).normalized()
REAR_N = V((0, REAR_GLASS - ROOF_REAR, 1 - BASE)).normalized()


def on_side(z, y, out=0.0):
    return V((half_width(y), y, z)) + SIDE_N * out


def on_screen(x, y, out=0.0):
    return V((x, y, a_pillar(y))) + SCREEN_N * out


def on_rear(x, y, out=0.0):
    return V((x, y, d_pillar(y))) + REAR_N * out


def rounded(corners, cut):
    """Cuts the corners off an outline given as (u, v)."""
    pts = []
    for i, p in enumerate(corners):
        p, a, c = V(p), V(corners[i - 1]), V(corners[(i + 1) % len(corners)])
        for q in (a, c):
            pts.append(p + (q - p).normalized() * cut)
    return [(p[0], p[1]) for p in pts]


def shrunk(outline, by):
    """The same outline, moved in by `by` all round."""
    pts, n = [V(p).to_2d() for p in outline], len(outline)
    area = sum(pts[i].x * pts[(i + 1) % n].y - pts[(i + 1) % n].x * pts[i].y for i in range(n))
    s = 1 if area > 0 else -1
    out = []
    for i in range(n):
        a, p, c = pts[i - 1], pts[i], pts[(i + 1) % n]
        n0 = V((-(p - a).y, (p - a).x)).normalized() * s
        n1 = V((-(c - p).y, (c - p).x)).normalized() * s
        out.append(tuple(p + (n0 + n1) / (1 + n0.dot(n1)) * by))
    return out


Y0, Y1 = BELT + .05, .945          # Bottom and top of the side windows.
FX = [0, .1, .125, .21, .235, .35, .375, .46, .485, .6, .625, .71, .735, .85, 1.0]   # Across the roof...
RIBS = [(1, 4), (5, 8), (9, 12)]                                                       # ...and where its ribs are.
FZ = [0, .05, .075, .5, .925, .95, 1.0]


def side_windows():
    return [
        [(a_pillar(Y0) + .085, Y0), (.435, Y0), (.435, Y1), (a_pillar(Y1) + .085, Y1)],
        [(.565, Y0), (1.285, Y0), (1.285, Y1), (.565, Y1)],
        [(1.405, Y0), (d_pillar(Y0) - .1, Y0), (d_pillar(Y1) - .1, Y1), (1.405, Y1)],
    ]


def cabin(b, glass, door_glass):
    windows = [rounded(w, .028) for w in side_windows()]
    EDGE = .965
    # Each level of the cabin as an outline: across the front, along the side, across the back.
    def outline(y, inset):
        yy = min(y, EDGE)
        w, f, r = half_width(yy) - inset, a_pillar(yy) + inset * 1.3, d_pillar(yy) - inset * 1.3
        cf, cr = .034, .055
        front_ = [V((fx * (w - cf), y, f)) for fx in FX]
        side = [V((w, y, lerp(f + cf * 1.15, r - cr, t))) for t in FZ]
        rear = [V((fx * (w - cr), y, r)) for fx in reversed(FX)]
        return front_, side, rear
    crown = lambda x: .013 * (1 - (x / .62) ** 2)
    levels = [outline(y, i) for y, i in ((BASE, 0), (EDGE, 0), (.986, .009), (1.001, .027), (1.009, .062))]
    (f0, s0, r0), (f1, s1, r1) = levels[:2]
    # The screen, the sides and the back: flat, with holes for the glass.
    screen = rounded([(-.708, .434), (.708, .434), (.612, .93), (-.612, .93)], .035)
    rear = rounded([(-.715, .437), (.715, .437), (.625, .93), (-.625, .93)], .035)
    mirror = lambda pts: [V((-p.x, p.y, p.z)) for p in reversed(pts)]
    b.holed("roof", [V((-f0[-1].x, BASE, f0[-1].z)), f0[-1]] + list(reversed(f1)) + mirror(list(reversed(f1)))[1:], [[on_screen(*p) for p in screen]], SCREEN_N, False)
    b.holed("roof", [r0[0], V((-r0[0].x, BASE, r0[0].z))] + [V((-p.x, p.y, p.z)) for p in r1] + list(reversed(r1))[1:], [[on_rear(*p) for p in rear]], REAR_N, False)
    b.holed("roof", [s0[0], s0[-1]] + list(reversed(s1)), [[on_side(*p) for p in w] for w in windows], SIDE_N)
    for (fa, sa, ra), (fb, sb, rb) in zip(levels, levels[1:]):
        first = fa is f0
        b.both("roof", [fa[-1], sa[0], sb[0], fb[-1]], (1, .2, -1))
        b.both("roof", [sa[-1], ra[0], rb[0], sb[-1]], (1, .2, 1))
        if first:
            continue
        for a, c, out in ((fa, fb, (0, .5, -1)), (sa, sb, (1, .5, 0)), (ra, rb, (0, .5, 1))):
            for k in range(len(a) - 1):
                b.both("roof", [a[k], a[k + 1], c[k + 1], c[k]], out)
    # The roof itself, a little crowned, with pressed ribs.
    f, s, r = levels[-1]
    def top(i, j):
        if i == len(FX) - 1 + 1:
            return s[j]
        x = f[i].x
        rib = .008 if 2 <= j <= len(FZ) - 3 and any(a < i < e for a, e in RIBS) else 0
        edge = 0 if i == len(FX) - 1 else 1
        return V((x, 1.009 + (crown(x) * (1 if 0 < j < len(FZ) - 1 else .6) + rib) * edge, s[j].z))
    for j in range(len(FZ) - 1):
        for i in range(len(FX)):
            b.both("roof", [top(i, j), top(i + 1, j), top(i + 1, j + 1), top(i, j + 1)], (0, 1, 0))
    for i in range(len(FX) - 1):
        b.both("roof", [f[i], f[i + 1], top(i + 1, 0), top(i, 0)], (0, 1, 0))
        rr = list(reversed(r))
        b.both("roof", [rr[i], rr[i + 1], top(i + 1, len(FZ) - 1), top(i, len(FZ) - 1)], (0, 1, 0))
    b.both("roof", [f[-1], s[0], top(len(FX) - 1, 0)], (0, 1, 0))
    b.both("roof", [r[0], s[-1], top(len(FX) - 1, len(FZ) - 1)], (0, 1, 0))
    # Rain gutters.
    g = [V((.711, .985, lerp(s1[0].z, s1[-1].z, t))) for t in (.005, .02, .98, .995)]
    b.loft("roof", [[p + V(d) * k for d in ((-.03, .009, 0), (.0, .009, 0), (.008, .002, 0), (.004, -.008, 0), (-.03, -.008, 0))] for p, k in zip(g, (.6, 1, 1, .6))], both=True)
    # Where the cabin's cut corners meet the body.
    b.both("paint", [(DECK, BELT - .002, SCREEN - .01), (.755, BELT - .002, SCREEN - .01), (DECK, BELT - .002, SCREEN + .05)], (0, 1, 0))
    b.both("paint", [(DECK, BELT - .002, REAR_GLASS + .005), (.735, BELT - .002, REAR_GLASS + .005), (DECK, BELT - .002, REAR_GLASS - .07)], (0, 1, 0))
    b.both("paint", [(DECK, BELT, SCREEN), (DECK, BELT, REAR_GLASS), (DECK, BASE - .01, REAR_GLASS), (DECK, BASE - .01, SCREEN)], (-1, .5, 0))

    # Frames of the doors, standing proud of the pillars, so there's a gap between them.
    lift = .011
    frames = [[(a_pillar(.407) + .046, .407), (.489, .407), (.489, .957), (a_pillar(.957) + .046, .957)], [(.511, .407), (1.338, .407), (1.338, .957), (.511, .957)]]
    for frame, window in zip(frames, windows):
        inner = shrunk(frame, .005)
        b.holed("roof", [on_side(*p, lift) for p in inner], [[on_side(*p, lift) for p in window]], SIDE_N)
        for k in range(4):
            n = (k + 1) % 4
            edge = V((0, (frame[k][1] + frame[n][1]) / 2 - .69, (frame[k][0] + frame[n][0]) / 2 - sum(p[0] for p in frame) / 4))
            b.both("roof", [on_side(*frame[k]), on_side(*frame[n]), on_side(*inner[n], lift), on_side(*inner[k], lift)], edge.normalized() + SIDE_N)
    b.both("trim_on", [on_side(.489, .407, .002), on_side(.511, .407, .002), on_side(.511, .957, .002), on_side(.489, .957, .002)], SIDE_N)
    # Rubber seals, and the glass just inside them.
    def seal(window, at, n, lifted, both):
        add = b.both if both else b.face
        rings = [(window, lifted), (shrunk(window, .004), lifted + .005), (shrunk(window, .011), lifted + .004), (shrunk(window, .015), .0)]
        mid = at(sum(p[0] for p in window) / len(window), sum(p[1] for p in window) / len(window))
        for (a, la), (c, lc), way in zip(rings, rings[1:], (-.6, 0, .9)):
            for k in range(len(a)):
                j = (k + 1) % len(a)
                q = [at(*a[k], la), at(*a[j], la), at(*c[j], lc), at(*c[k], lc)]
                add("trim", q, n + (mid - sum(q, V()) / 4).normalized() * way)
        # The back of it, as seen from the seats, as far as the cabin's lining.
        wide = shrunk(window, -.045)
        for k in range(len(wide)):
            j = (k + 1) % len(wide)
            add("trim", [at(*wide[k], -.001), at(*wide[j], -.001), at(*rings[-1][0][j], 0), at(*rings[-1][0][k], 0)], -n)
    for i, w in enumerate(windows):
        seal(w, on_side, SIDE_N, lift if i < 2 else 0, True)
        pane = [on_side(*p, .002) for p in shrunk(w, .008)]
        glass.face("glass", pane, SIDE_N)
        (door_glass if i == 0 else glass).face("glass", [(-p.x, p.y, p.z) for p in pane], (-1, 0, 0))
    seal(screen, on_screen, SCREEN_N, 0, False)
    seal(rear, on_rear, REAR_N, 0, False)
    glass.face("glass", [on_screen(*p, .002) for p in shrunk(screen, .008)], SCREEN_N)
    glass.face("glass", [on_rear(*p, .002) for p in shrunk(rear, .008)], REAR_N)
    # Wipers, resting along the bottom of the glass.
    for x0, x1, pivot in ((-.63, -.07, -.1), (.0, .56, .47)):
        b.tube("trim", [on_screen(x0, .462, .016), on_screen((x0 + x1) / 2, .47, .016), on_screen(x1, .466, .016)], .006, 5)
        b.tube("trim", [(pivot, .412, -.655), on_screen(pivot - .03, .43, .028), on_screen((x0 + x1) / 2, .472, .024)], .007, 5)
        b.turned("trim", (pivot, .405, -.655), (0, 1, 0), [(.018, 0), (.018, .012), (.01, .018)], 8, close=True)


def rear_wiper(b, lights):
    b.tube("trim", [on_rear(.02, .46, .016), on_rear(.34, .475, .016)], .006, 5)
    b.turned("trim", on_rear(.02, .452, 0), REAR_N, [(.022, 0), (.022, .014), (.012, .022)], 8, close=True)


def cowl(b):
    """The slatted panel between the hood and the windscreen."""
    z0, z1 = HOOD_BACK, SCREEN - .004
    y = lambda x, z: deck(z) + .006 * (1 - (x / DECK) ** 2)
    xs = [0, .2, .4, .6, DECK]
    for x0, x1 in zip(xs, xs[1:]):
        b.both("trim", [(x0, y(x0, z0), z0), (x1, y(x1, z0), z0), (x1, y(x1, z1), z1), (x0, y(x0, z1), z1)], (0, 1, 0))
        b.both("trim", [(x0, y(x0, z1), z1), (x1, y(x1, z1), z1), (x1, BASE - .01, SCREEN + .002), (x0, BASE - .01, SCREEN + .002)], (0, 1, -1))
    for k in range(9):
        b.box("trim", (.16 + k * .055, .404 - k * .0006, -.685), (.03, .012, .034), both=True)


# --- Things on the sides ------------------------------------------------------------------------

def flares(b):
    """Tough plastic over the wheels, growing out of the swollen wings."""
    steps = 14
    for axle in AXLES:
        rings = []
        for k in range(steps + 1):
            a = lerp(ARCH_START - .01, math.pi - ARCH_START + .01, k / steps)
            full = .5 + .5 * smooth((math.sin(a) - math.sin(ARCH_START)) / .55)
            x = lerp(.935, 1.055, full)
            sec = [(.86, .062), (.921, .058), (lerp(.921, x, .55), .05), (x - .008, .026), (x, .004), (x - .004, -.034), (x - .03, -.04), (.84, -.03)]
            rings.append([V((px, *reversed(arch_point(axle, a, m)))) for px, m in sec])
        b.loft("trim", rings, both=True)
        # Bolts along the edge.
        for k in range(1, steps, 2):
            a = lerp(ARCH_START, math.pi - ARCH_START, k / steps)
            full = .5 + .5 * smooth((math.sin(a) - math.sin(ARCH_START)) / .55)
            z, y = arch_point(axle, a, .047)
            b.turned("plate", (lerp(.921, lerp(.935, 1.055, full), .55) + .001, y, z), (1, .5 * math.sin(a), 0), [(.009, 0), (.007, .005)], 6, both=True, close=True)


def side_x(z, y):
    """How far out the door skin is at a height."""
    ring = side_ring(z)
    for p, q in zip(ring, ring[1:]):
        if q.y <= y <= p.y:
            return lerp(p.x, q.x, unlerp(p.y, q.y, y))
    return ring[-1].x


def sides(b):
    for z in HANDLES:
        # A pull handle over a dark hollow.
        x = side_x(z, .215)
        b.box("trim", (x, .212, z), (.006, .05, .15), .002, both=True)
        b.box("trim", (x + .018, .22, z), (.012, .02, .14), .004, both=True)
        for e in (-.058, .058):
            b.box("trim", (x + .008, .22, z + e), (.018, .018, .016), both=True)
        b.turned("plate", (x + .003, .212, z + .098), (1, 0, 0), [(.009, 0), (.008, .004)], 8, both=True, close=True)
    # Strap hinges on the front edge of each door.
    for z in HINGES:
        for y in (.17, -.06):
            x = side_x(z, y)
            b.box("trim", (x + .004, y, z), (.012, .034, .07), .004, both=True)
            b.box("trim", (x + .008, y, z - .03), (.02, .04, .016), .005, both=True)
    # A rubbing strip low on the doors.
    for zs in STRIPS:
        b.loft("trim", [[V((side_x(z, -.14) + out, -.14 + y, z)) for out, y in ((-.01, .027), (.006, .027), (.013, .019), (.013, -.019), (.006, -.027), (-.01, -.027))] for z in zs], both=True)
    # Vents behind the front wheels, and a marker light ahead of the door.
    for y in (.19, .165, .14):
        b.box("trim", (side_x(-.715, y) + .002, y, -.715), (.01, .013, .1), .003, both=True)
    b.box("orange", (side_x(-1.8, .17) + .002, .17, -1.795), (.014, .026, .06), .004, both=True)
    # The fuel flap, on the right.
    for s, out, mat in ((1.1, .0015, "trim_on"), (1, .005, "paint")):
        ring = [V((side_x(FUEL_FLAP + .07 * s * math.cos(a), .165 + .06 * s * math.sin(a)) + out, .165 + .06 * s * math.sin(a), FUEL_FLAP + .07 * s * math.cos(a))) for a in (math.tau * (k + .5) / 8 for k in range(8))]
        b.face(mat, ring, (1, 0, 0))
    # Steps between the wheels: a plate on two brackets, with grip pads.
    b.box("trim", (.9, -.321, STEP), (.17, .042, STEP_LENGTH), .01, both=True)
    for z in PADS:
        b.box("plate", (.91, -.2985, STEP + z), (.11, .006, .3), .002, both=True)
    for z in BRACKETS:
        b.box("trim", (.8, -.335, STEP + z), (.18, .04, .05), .006, both=True)
    # Radio aerial on the left wing.
    b.turned("trim", (-.825, .375, -.84), (-.1, 1, 0), [(.014, 0), (.01, .03)], 7, close=True)
    b.tube("trim", [(-.828, .4, -.84), (-.84, .58, -.825), (-.855, .84, -.79)], .0035, 4)


# --- Hood -------------------------------------------------------------------------------------------

def hood(b):
    """The outside of the hood: crowned, with a raised middle and a folded edge. Its
    underside, with the frame and the mat, is added when the game's models are built."""
    w = DECK - .007
    z0, z1 = NOSE + RAKE + .003, HOOD_BACK - .005
    xs = [0, .12, .24, .30, .335, .46, .60, .70, .765, w]
    zs = [z0, z0 + .03, z0 + .1, z0 + .17, -1.45, -1.2, -.95, -.80, z1]
    def top(x, z):
        up = .018 * (1 - (x / DECK) ** 2)
        dome = smooth(unlerp(z0 + .06, z0 + .2, z)) * smooth(unlerp(.345, .29, x))
        return V((x, deck(z) + up + .02 * dome - (.006 if z == z0 or x == w else 0), z - bow(x) * (1 - clamp(unlerp(z0, -1.5, z)))))
    for za, zb in zip(zs, zs[1:]):
        for xa, xb in zip(xs, xs[1:]):
            b.both("paint", [top(xa, za), top(xb, za), top(xb, zb), top(xa, zb)], (0, 1, 0))
        b.both("paint", [top(w, za), top(w, zb), top(w, zb) - V((0, .03, 0)), top(w, za) - V((0, .03, 0))], (1, 0, 0))
    for xa, xb in zip(xs, xs[1:]):
        b.both("paint", [top(xa, z0), top(xb, z0), top(xb, z0) - V((0, .034, 0)), top(xa, z0) - V((0, .034, 0))], (0, 0, -1))
        b.both("paint", [top(xa, z1), top(xb, z1), top(xb, z1) - V((0, .03, 0)), top(xa, z1) - V((0, .03, 0))], (0, 0, 1))
    # Louvres either side of the raised part, and the rubber catches at the front.
    for k in range(4):
        z = -1.12 + k * .05
        p = top(.5, z)
        b.box("trim", p + V((0, .003, 0)), (.19, .012, .022), .004, both=True)
    for dz, size in ((.045, (.034, .016, .05)), (.02, (.024, .024, .02))):
        b.box("trim", top(.68, z0 + dz) + V((0, .006, 0)), size, .005, both=True)
    for x in (.2,):
        b.box("trim", top(x, -.79) + V((0, .004, 0)), (.022, .01, .016), .003, both=True)


def forget_folders():
    """Blender remembers which folder its file browser was in. That's nobody else's business."""
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                if space.type == "FILE_BROWSER" and space.params:
                    # The old path stays behind a shorter one, so write over all of it first.
                    space.params.directory = b"/" * 1000
                    space.params.directory = b"//"


def main(file="suv.blend", finish=rear_wiper):
    """`finish` adds to the body whatever only this car has."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0     # No .blend1 next to it.
    body, bonnet, glass, door_glass = Part("Body"), Part("Hood"), Part("Glass"), Part("DoorGlass")
    lamps, lights = {1: Part("HeadlightR"), -1: Part("HeadlightL")}, Part("TailLights")
    first, last = body_sides(body)
    nose(body, lamps, first)
    back(body, lights, last)
    cabin(body, glass, door_glass)
    cowl(body)
    flares(body)
    sides(body)
    hood(bonnet)
    finish(body, lights)
    for part in (body, bonnet, glass, door_glass, lamps[1], lamps[-1], lights):
        obj = part.build()
        print("%-12s %5d faces" % (obj.name, len(obj.data.polygons)))
    forget_folders()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, file), compress=True)


if __name__ == "__main__":
    main()
