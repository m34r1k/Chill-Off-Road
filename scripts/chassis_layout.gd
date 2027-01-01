extends RefCounted
## Where the parts under the car meet, in the car's space (nose at -z, left at -x).
## Shared by the tool that builds them (tools/car_chassis.gd) and the script that
## keeps them together as the suspension moves (scripts/chassis.gd). Pairs are
## front, rear. Points on an axle are measured from its middle. The rear ones are for an
## axle at 1.35 m; on a longer car what's round that axle moves back with it (see moved()).

const AXLE_Z := 1.35
const WHEEL_X := 0.95
const RAIL_X := 0.52
const RAIL_BOTTOM := -0.365

const DIFF_X := [0.19, 0.0]                ## The front one is beside the engine, not under it.
const PINION_Z := [0.27, -0.27]            ## Where the shaft joins the axle.
const SHAFT_FROM := [Vector3(0.19, -0.345, -0.03), Vector3(0.0, -0.352, 0.41)]

## The arms that hold the axles in place, right side.
const ARM_ON_FRAME := [Vector3(0.52, -0.405, -0.56), Vector3(0.52, -0.405, 0.56)]
const ARM_ON_AXLE := Vector3(0.52, -0.078, 0.0)
## The bar that keeps each axle from moving sideways.
const TRACK_ON_FRAME := [Vector3(-0.5, -0.405, -1.55), Vector3(0.5, -0.405, 1.55)]
const TRACK_ON_AXLE := [Vector3(0.44, 0.05, -0.2), Vector3(-0.44, 0.05, 0.2)]

const SPRING_ON_AXLE := Vector3(0.665, 0.05, 0.0)
const SPRING_TOP := 0.04

## Steering. The arm's end is measured from the middle of the right wheel.
const STEER_ARM := Vector3(-0.235, -0.055, -0.205)
const DRAG_ON_ARM := Vector3(-0.3, -0.02, -0.205)
const STEERING_BOX := Vector3(-0.47, -0.35, -1.66)
const PITMAN_END := Vector3(-0.44, -0.455, -1.6)


## Where something at the front (0) or rear (1) axle is on a car with its rear axle there.
static func moved(at: Vector3, axle: int, rear_axle: float) -> Vector3:
	return at + Vector3(0.0, 0.0, rear_axle - AXLE_Z) if axle == 1 else at
