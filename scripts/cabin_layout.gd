class_name CabinLayout
## Where things are inside the car, in the car's space. Shared by what builds the
## models (tools/car_interior.gd) and what moves them (scripts/car_interior.gd).

const EYE := Vector3(-0.37, 0.70, 0.25)              ## The driver's.
const SEAT_X := 0.37

const WHEEL_AT := Vector3(-0.37, 0.385, -0.15)
const WHEEL_TILT := 0.42                             ## How far the top leans away (radians).
const DIALS_AT := Vector3(-0.37, 0.4, -0.294)      ## Between the two dials.
const DIALS_TILT := 0.42
const DIAL_APART := 0.064                            ## Each dial from the middle.
const SIGNS_UP := 0.0515                             ## The small signs between the tops of the dials...
const SIGN_APART := 0.0175                           ## ...and how far apart they are.
const DIAL_FROM := 2.2                               ## Needle at zero, and at the end (radians).
const DIAL_TO := -2.2
const SCREEN_AT := Vector3(0.0, 0.3, -0.2865)
const SCREEN_TILT := 0.2

const LOCK_SWITCHES_AT := Vector3(0.0, 0.16, -0.2625)  ## Between the two switches for the diff lockers, under the knobs.
const LOCK_SWITCH_APART := 0.031

const LEVER_AT := Vector3(-0.03, -0.035, -0.07)
const LEVER_LENGTH := 0.155
const LOW_LEVER_AT := Vector3(0.07, -0.03, -0.05)
const WINCH_LEVER_AT := Vector3(-0.066, 0.045, -0.198)  ## On the slope where the console rises to the dashboard.
const WINCH_LEVER_TILT := 0.5
const HANDBRAKE_AT := Vector3(-0.07, 0.035, 0.31)
const PEDALS_AT := [Vector3(-0.26, 0.0, -0.53), Vector3(-0.37, 0.0, -0.53), Vector3(-0.47, 0.0, -0.53)]  ## Gas, brake, clutch.

const DASH_SPOT := Vector3(0.0, 0.415, -0.43)        ## What's stuck on the dashboard.
const HOOK := Vector3(0.0, 0.835, -0.215)            ## Under the mirror.
const CUP_AT := Vector3(0.05, 0.03, 0.15)

## The door mirror on the right; the left one is its twin. Its glass faces back,
## turned a little towards the driver (radians).
const SIDE_MIRROR_AT := Vector3(0.965, 0.545, -0.47)
const SIDE_MIRROR_TURN := 0.14
const SIDE_MIRROR_SIZE := Vector2(0.15, 0.092)
const SIDE_MIRROR_FACE := 0.036                      ## How far the glass is behind the middle.

## The driver's door: its hinge, and where it's cut out of the body.
const DOOR_HINGE := Vector3(-0.87, 0.0, -0.6)
const DOOR_FRONT := -0.6
const DOOR_BACK := 0.5
const DOOR_BOTTOM := -0.24
const DOOR_TOP := 0.975
