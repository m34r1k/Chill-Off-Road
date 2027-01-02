class_name Steering
## Turns what the player does into how far the steering wheel, and with it the front
## wheels, are turned. There are two ways, chosen in the Controls tab:
##   - Simple: the input says how far to steer, and the faster the car goes the less
##     that is, so a key or a stick is always enough to hold a line.
##   - Full 900°: the steering wheel is a real one, two and a half turns from one end
##     to the other. A key turns it for as long as it's held, a stick says where it
##     should be, and hands can only turn it so fast. Nothing holds it back at speed.
##     Let go and the rolling front wheels pull it straight, sooner the faster the
##     car goes; standing still it stays where it is.
## A steering wheel on the desk would set `wheel` itself, in _turn().

enum { SIMPLE, FULL }

const TURN := 450.0            ## From straight ahead to either end (degrees).
const LOCK := 34.0             ## How far the front wheels are turned then (degrees).
const HANDS := 620.0           ## How fast a key turns it, standing still (degrees/s)...
const HANDS_AT_SPEED := 190.0  ## ...and far above FAST, where it takes more care.
const FAST := 14.0             ## m/s.
const STICK_HANDS := 950.0     ## A stick already says how far, so that can be quicker.
const STICK_CURVE := 1.7       ## Finer around the middle.
const PULLS_BACK := 780.0      ## How fast the front wheels can turn it back (degrees/s)...
const PULLS_FROM := 7.0        ## ...half of it at this speed (m/s).
## Simple: how far the front wheels turn (degrees) at a given speed (m/s).
const SIMPLE_LOCK := [[0.0, LOCK], [12.0, 20.0], [20.0, 11.0], [30.0, 6.0], [45.0, 3.4], [65.0, 2.2]]
const SIMPLE_QUICKNESS := 3.5  ## How fast it follows the input (per second).
const SIMPLE_RATIO := 6.0      ## How much further the steering wheel turns than the front wheels.

var wheel := 0.0               ## The steering wheel, to the right (degrees).
var front := 0.0               ## The front wheels, to the right (radians).

var _mode := SIMPLE
var _eased := 0.0              # Simple: the input, -1..1, as far as it has got.


## `input`: -1 (left) to 1 (right). `speed`: along the nose (m/s). `bent`: 0..1, how
## bad the front wheels are: that makes it heavy, and it won't turn all the way.
func step(input: float, speed: float, bent: float, delta: float) -> void:
	speed = absf(speed)
	var give := 1.0 - 0.35 * bent
	var mode: int = Settings.read("steering")
	if mode != _mode:
		# Carry on from wherever the front wheels are.
		_mode = mode
		_eased = clampf(rad_to_deg(front) / _simple_lock(speed), -1.0, 1.0)
		wheel = rad_to_deg(front) / LOCK * TURN
	if mode == SIMPLE:
		_eased = move_toward(_eased, input, SIMPLE_QUICKNESS * (1.0 - 0.6 * bent) * delta)
		front = deg_to_rad(_simple_lock(speed)) * _eased * give
		wheel = rad_to_deg(front) * SIMPLE_RATIO
		return
	_turn(input, speed, 1.0 - 0.6 * bent, delta)
	front = deg_to_rad(wheel / TURN * LOCK) * give


## Straight ahead, for when the car is set down somewhere.
func center() -> void:
	wheel = 0.0
	front = 0.0
	_eased = 0.0


func _turn(input: float, speed: float, ease: float, delta: float) -> void:
	var back := PULLS_BACK * speed / (speed + PULLS_FROM)
	if input == 0.0:
		wheel = move_toward(wheel, 0.0, back * ease * delta)
	elif _by_key():
		var hands := lerpf(HANDS, HANDS_AT_SPEED, speed / (speed + FAST))
		if wheel * input < 0.0:
			hands += back # it's going that way by itself
		wheel = clampf(wheel + input * hands * ease * delta, -TURN, TURN)
	else:
		wheel = move_toward(wheel, signf(input) * pow(absf(input), STICK_CURVE) * TURN, STICK_HANDS * ease * delta)


static func _by_key() -> bool:
	for action in ["steer_left", "steer_right"]:
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and Input.is_physical_key_pressed(event.physical_keycode):
				return true
	return false


static func _simple_lock(speed: float) -> float:
	for i in SIMPLE_LOCK.size() - 1:
		if speed < SIMPLE_LOCK[i + 1][0]:
			return lerpf(SIMPLE_LOCK[i][1], SIMPLE_LOCK[i + 1][1], inverse_lerp(SIMPLE_LOCK[i][0], SIMPLE_LOCK[i + 1][0], speed))
	return SIMPLE_LOCK[-1][1]
