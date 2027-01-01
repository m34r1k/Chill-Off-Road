"""Models the Hollis Dingo's shell in Blender and saves it as art/dingo.blend:

    blender --background --factory-startup --python art/model_dingo.py

This starts from nothing, so it throws away changes made by hand in dingo.blend.
To keep those, leave this alone and only run art/export_car.py.

The Dingo is the Marmot's pickup sister: the same nose and front doors (and with
them the same engine bay and dashboard), then a short cab, a bed and a longer
wheelbase. Sizes here are the same as in scripts/car_specs.gd. The crew cab
(art/model_dingo_crew.py) is this one with a longer cab and a shorter bed.
"""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from mathutils import Vector as V

import model_suv as car

# --- What's different in the shell ----------------------------------------------------
car.AXLES = (-1.35, 1.75)
car.TAIL = 2.60
car.REAR_GLASS, car.ROOF_REAR = .84, .76
car.SEAMS = [-.60, .50, .88]                # The last one is between the cab and the bed.
car.HANDLES, car.HINGES = (.345,), (-.55,)
car.STRIPS = ((-.58, .485), (.515, .865), (.895, 1.0, 1.08, 1.15, 1.2))
car.FUEL_FLAP = 1.06
car.STEP, car.STEP_LENGTH = .18, 1.78
car.side_windows = lambda: [
    [(car.a_pillar(car.Y0) + .085, car.Y0), (.435, car.Y0), (.435, car.Y1), (car.a_pillar(car.Y1) + .085, car.Y1)],
]

front, tail, both_ways = car.front, car.tail, (1, -1)

# The inside of the bed.
FLOOR, RAIL = -.06, .39
WALL = .735
from_to = lambda: (car.REAR_GLASS + .065, car.TAIL - .11)
PRESSED = ((1.17, .44), (1.72, .5), (2.27, .36))         # Panels in its walls: their middle and length.
CAP = (1.3, 1.75, 2.15)                                  # Where the caps on the walls may bend, between the ends.
HOOKS = (1.1, 1.75, 2.38)
SPARE = 1.37
LOUVRES = .66
BOX, BOX_TOP = .545, .115                     # The boxes over the wheels.


def grille(b, lo, hi, deep):
    """A body-colored bar with the name on it, between two dark slotted halves."""
    mid = (lo + hi) / 2
    for y, h in ((lo + .006, .016), (hi - .006, .016)):
        b.box("trim", front(0, y, -.012), (.92, h, .03), .004)
    for side in both_ways:
        b.box("trim", front(.46 * side, mid, -.016), (.018, hi - lo + .006, .036), .003)
    for half in both_ways:
        for k in range(3):
            y = mid + half * (.046 + .019 * k)
            b.box("plate", front(0, y, -.016), (.9, .007, .018), .002)
        for k in range(7):
            b.box("trim", front((k - 3) * .128, mid + half * .066, -.018), (.012, .062, .016))
    b.box("paint", front(0, mid, -.006), (.926, .056, .03), .007)
    car.letters(b, "label", "HOLLIS", (0, mid, lambda x, y, out: front(x, y, .0085 + out)), .034, -1, .006)


def back(b, lights, ring):
    """The tailgate, with the maker's name across it."""
    cols = [0, .2, .4, .61, .72]
    car.end_face(b, ring, tail, (0, 0, 1), cols)
    strip = lambda x0, x1, y0, y1, out=.003: b.both("trim_on", [tail(x0, y0, out), tail(x1, y0, out), tail(x1, y1, out), tail(x0, y1, out)], (0, 0, 1))
    strip(.602, .612, -.06, .397)
    strip(0, .602, -.06, -.052)
    for y0, y1 in ((.248, .256), (.012, .02)):
        strip(0, .56, y0, y1, .0035)
    strip(.552, .56, .02, .248, .0035)
    car.tail_lights(b, lights)
    # The handle in the middle, a lock beside it, and the name.
    b.box("trim", tail(0, .318, .003), (.25, .07, .01), .004)
    b.box("trim", tail(0, .329, .02), (.2, .024, .016), .005)
    b.turned("metal", tail(.155, .318, .0), (0, 0, 1), [(.012, 0), (.012, .005), (.006, .006)], 10, close=True)
    car.letters(b, "metal", "HOLLIS", (0, .134, tail), .118, 1, .009)
    car.letters(b, "label", "DINGO", (-.47, .318, tail), .026, 1)
    car.bumper(b, None, False)


def bed(b, lights):
    FROM, TO = from_to()
    # Floor, pressed into ribs that run along it.
    b.both("trim", [(0, FLOOR, FROM), (WALL, FLOOR, FROM), (WALL, FLOOR, TO + .04), (0, FLOOR, TO + .04)], (0, 1, 0))
    for k in range(7):
        b.box("trim", ((k - 3) * .15, FLOOR + .005, (FROM + TO) / 2), (.085, .014, TO - FROM - .06), .005)
    # Walls with a pressed panel in them, and the boxes over the wheels.
    length, mid = TO - FROM, (FROM + TO) / 2
    parts = 8
    for k in range(parts):
        z0, z1 = FROM + length * k / parts, FROM + length * (k + 1) / parts
        for y0, y1 in ((FLOOR, BOX_TOP), (BOX_TOP, .3), (.3, RAIL + .01)):
            b.both("paint", [(WALL, y0, z0), (WALL, y0, z1), (WALL, y1, z1), (WALL, y1, z0)], (-1, 0, 0))
    for z, size in PRESSED:
        b.box("paint", (WALL - .001, .225, z), (.016, .15, size), .006, both=True)
    axle = car.AXLES[1]
    x = (BOX + WALL) / 2
    ring = lambda by, y: [(x0, y, z) for x0, z in ((BOX + by, axle - .53 + by), (BOX + by, axle + .53 - by), (WALL, axle + .53 - by), (WALL, axle - .53 + by))]
    rings = [ring(0, FLOOR), ring(0, BOX_TOP - .03), ring(.03, BOX_TOP)]
    for low, high in zip(rings, rings[1:]):
        for k, out in ((0, (-1, .3, 0)), (1, (0, .3, 1)), (3, (0, .3, -1))):      # Not the side in the wheel well.
            n = (k + 1) % 4
            b.both("paint", [low[k], low[n], high[n], high[k]], out)
    b.both("paint", rings[-1], (0, 1, 0))
    for dz in (-.3, 0, .3):
        b.box("trim", (x + .01, BOX_TOP, axle + dz), (.1, .008, .2), .002, both=True)
    # The wall behind the cab, and the strip that closes the gap to it.
    cols = (0, .25, .5, WALL)
    for x0, x1 in zip(cols, cols[1:]):
        b.both("paint", [(x0, FLOOR, FROM), (x1, FLOOR, FROM), (x1, RAIL, FROM), (x0, RAIL, FROM)], (0, 0, 1))
    for x0 in (-.44, 0, .44):
        b.box("paint", (x0, .2, FROM), (.34, .24, .016), .006)
    b.both("trim", [(0, .37, car.REAR_GLASS - .005), (.8, .37, car.REAR_GLASS - .005), (.8, .37, FROM), (0, .37, FROM)], (0, 1, 0))
    b.both("paint", [(x, y, car.REAR_GLASS - .0015) for x, y in ((0, .36), (.8, .36), (.8, car.BASE), (0, car.BASE))], (0, 0, 1))
    # The inside of the tailgate: a plate with two ribs across it.
    lean = .045
    inner = lambda x, y, by=0.0: V((x, y, TO + lean * (1 - (y - FLOOR) / (RAIL - FLOOR)) - by))
    for x0, x1 in zip(cols, cols[1:]):
        b.both("paint", [inner(x0, FLOOR), inner(x1, FLOOR), inner(x1, RAIL + .01), inner(x0, RAIL + .01)], (0, 0, -1))
    for y in (.08, .25):
        b.box("paint", inner(0, y), (1.08, .1, .02), .007)
    b.both("trim_on", [inner(.6, FLOOR, .002), inner(.61, FLOOR, .002), inner(.61, RAIL, .002), inner(.6, RAIL, .002)], (0, 0, -1))
    # Black caps along the top of it all.
    def cap(points, across, both):
        b.loft("trim", [[V(p) + V(across) * d + V((0, h, 0)) for d, h in ((-.5, -.012), (-.5, .006), (-.34, .016), (.34, .016), (.5, .006), (.5, -.012))] for p in points], both=both)
    cap([(.767, .4, z) for z in (FROM - .017, *CAP, TO + .01, TO + .045)], (.084, 0, 0), True)
    cap([(x0, .4, FROM - .005) for x0 in (-.726, -.25, .25, .726)], (0, 0, .038), False)
    cap([(x0, .397, TO + .024 + car.bow(x0) * .5) for x0 in (-.598, -.3, 0, .3, .598)], (0, 0, .066), False)
    # Rings to tie things down to, and the plate the spare wheel bolts to.
    for z in (FROM + .115, TO - .09):
        b.box("trim", (WALL - .006, -.0, z), (.014, .05, .05), .003, both=True)
        path = [(WALL - .012, -.008, z - .022), (WALL - .04, -.02, z - .018), (WALL - .046, -.024, z), (WALL - .04, -.02, z + .018), (WALL - .012, -.008, z + .022)]
        b.tube("metal", path, .005, 6, both=True)
    b.turned("trim", (0, FLOOR, SPARE), (0, 1, 0), [(.12, .0), (.12, .018), (.1, .024)], 14, close=True)
    # Hooks outside, under the rail.
    for z in HOOKS:
        b.box("trim", (car.side_x(z, .33) + .002, .335, z), (.014, .018, .07), .004, both=True)
    # Louvres behind the doors, and a brake light over the rear window.
    for k in range(4):
        b.box("trim", car.on_side(LOUVRES, .5 + .026 * k, .002), (.012, .011, .15), .003, both=True)
    b.box("trim", car.on_rear(0, .951, .004), (.3, .026, .016), .004)
    lights.box("tail", car.on_rear(0, .951, .012), (.27, .014, .01), .002)


car.grille, car.back = grille, back

if __name__ == "__main__":
    car.main("dingo.blend", bed)
