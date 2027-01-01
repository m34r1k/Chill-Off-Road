"""Models the shell of the Hollis Dingo Crew Cab in Blender and saves it as
art/dingo_crew.blend:

    blender --background --factory-startup --python art/model_dingo_crew.py

This starts from nothing, so it throws away changes made by hand in dingo_crew.blend.
To keep those, leave this alone and only run art/export_car.py.

It's the Dingo (art/model_dingo.py) with a second row: the Marmot's rear doors, but
whole, as the wheel is further back, and a shorter bed. Sizes here are the same as in
scripts/car_specs.gd.
"""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import model_dingo as dingo

car = dingo.car

car.AXLES = (-1.35, 2.26)
car.TAIL = 3.12
car.REAR_GLASS, car.ROOF_REAR = 1.60, 1.52
car.SEAMS = [-.60, .50, 1.33, 1.64]         # The last one is between the cab and the bed.
car.HANDLES, car.HINGES = (.345, 1.175), (-.55, .55)
car.STRIPS = ((-.58, .485), (.515, .8, 1.05, 1.315), (1.345, 1.49, 1.625))
car.FUEL_FLAP = 1.485
car.STEP, car.STEP_LENGTH = .435, 2.29
car.PADS, car.BRACKETS = (-.84, -.42, 0, .42, .84), (-.9, 0, .9)
car.side_windows = lambda: [
    [(car.a_pillar(car.Y0) + .085, car.Y0), (.435, car.Y0), (.435, car.Y1), (car.a_pillar(car.Y1) + .085, car.Y1)],
    [(.565, car.Y0), (1.285, car.Y0), (1.285, car.Y1), (.565, car.Y1)],
]

dingo.PRESSED = ((1.9, .36), (2.335, .4), (2.77, .36))
dingo.CAP = (1.95, 2.33, 2.7)
dingo.HOOKS = (1.86, 2.34, 2.9)
dingo.SPARE = 2.13
dingo.LOUVRES = 1.45

if __name__ == "__main__":
    car.main("dingo_crew.blend", dingo.bed)
