class_name Drivetrain
extends RefCounted
## The engine, the clutch or torque converter, and the gearbox.
##
## The engine makes torque along a real-looking curve, minus its own friction,
## and has a flywheel that takes time to speed up. The gearbox multiplies that
## torque on its way to the wheels and ties the engine's speed to theirs. An
## automatic pulls away through a torque converter and shifts by itself; a
## manual has a clutch (worked for the player) and waits to be shifted.
##
## Which engine, upgrades and gearbox are fitted comes from the Tuning tab.

signal shifted               ## A gear went in.
signal blew_off              ## The turbo let its pressure go.
signal popped                ## Unburnt fuel went off in the exhaust.
signal missed                ## A damaged engine skipped a beat.
signal started(worked: bool) ## The starter motor has let go of the engine, running or not.
signal stopped               ## The engine was turned off.
signal slipped               ## A worn gearbox let go of its gear for a moment.

const RPM := 60.0 / TAU      ## From radians per second.
const EFFICIENCY := 0.88     ## What's left of the torque after all those gears.
const TIRE_RADIUS := 0.42
const CRANKS := 0.75         ## How long a healthy engine takes to start (s).
const CRANK_RPM := 230.0

## Torque (Nm) at each engine speed (rpm). `inertia` is the flywheel (kg m²),
## `final` how short the axles are geared to suit it, `mass` how much heavier
## than the V6 it is (kg), `shift_at` where it's best shifted at full throttle.
const ENGINES := [
	{"name": "Inline four", "about": "2.4 liters. Light and eager, but it has to be revved.", "sound": "four",
		"idle": 800.0, "redline": 6200.0, "shift_at": 6000.0, "inertia": 0.15, "final": 4.6, "mass": -60.0,
		"curve": [[500, 110], [1000, 150], [2000, 195], [3000, 215], [4000, 225], [5000, 216], [5600, 200], [6200, 168], [7000, 90]]},
	{"name": "Straight six", "about": "4.0 liters. Old-school and smooth, pulls from nothing.", "sound": "six",
		"idle": 680.0, "redline": 5200.0, "shift_at": 4900.0, "inertia": 0.26, "final": 3.9, "mass": 40.0,
		"curve": [[500, 190], [1000, 245], [2000, 290], [3000, 305], [4000, 296], [4800, 275], [5200, 245], [6000, 130]]},
	{"name": "V6", "about": "3.5 liters. Strong everywhere, good at everything.", "sound": "v6",
		"idle": 700.0, "redline": 6500.0, "shift_at": 6200.0, "inertia": 0.2, "final": 4.1, "mass": 0.0,
		"curve": [[500, 170], [1000, 230], [2000, 300], [3000, 335], [4000, 352], [4800, 360], [6000, 330], [6500, 290], [7300, 150]]},
	{"name": "V8", "about": "5.0 liters. Huge pull and a deep rumble, but heavy.", "sound": "v8",
		"idle": 640.0, "redline": 6400.0, "shift_at": 6100.0, "inertia": 0.3, "final": 3.7, "mass": 75.0,
		"curve": [[500, 270], [1000, 340], [2000, 440], [3000, 495], [4250, 530], [5500, 500], [6000, 470], [6400, 420], [7200, 220]]},
	{"name": "Turbo diesel", "about": "2.8 liters. Enormous pull at low revs, runs out of breath early.", "sound": "diesel",
		"idle": 750.0, "redline": 4400.0, "shift_at": 3800.0, "inertia": 0.3, "final": 3.5, "mass": 80.0, "turbo": true,
		"curve": [[500, 170], [1000, 260], [1400, 410], [1700, 500], [2800, 500], [3400, 425], [4000, 320], [4400, 220], [5000, 80]]},
]
const EXHAUSTS := ["Standard", "Sport", "Straight"]
const BOOSTS := ["None", "Turbo", "Supercharger"]
const TUNES := ["Standard", "Low revs", "High revs"]
const GEARBOXES := [
	{"name": "4-speed automatic", "auto": true, "gears": [2.84, 1.57, 1.0, 0.7], "shift": 0.45, "mass": -10.0},
	{"name": "6-speed automatic", "auto": true, "gears": [4.06, 2.37, 1.55, 1.16, 0.85, 0.67], "shift": 0.3, "mass": 0.0},
	{"name": "8-speed automatic", "auto": true, "gears": [4.71, 3.14, 2.1, 1.67, 1.29, 1.0, 0.84, 0.67], "shift": 0.2, "mass": 10.0},
	{"name": "5-speed manual", "auto": false, "gears": [3.83, 2.2, 1.4, 1.0, 0.79], "shift": 0.32, "mass": -30.0},
	{"name": "6-speed manual", "auto": false, "gears": [4.17, 2.34, 1.52, 1.14, 0.87, 0.69], "shift": 0.32, "mass": -25.0},
]
const REVERSE := 3.6
const LOW_RANGES := [["Standard", 2.7], ["Crawler", 4.0]]
const SHIFT_STYLES := ["Calm", "Normal", "Sporty"]
## What sits between the two wheels of an axle. `holds` is how much harder than the
## wheel with the least grip the other one can push: an open differential gives both
## the same, so one wheel in the air leaves its partner with next to nothing.
const DIFFS := [
	{"name": "Open", "holds": 1.15, "preload": 50.0, "drag": 0.0, "mass": 0.0},
	{"name": "Limited slip", "holds": 2.5, "preload": 350.0, "drag": 700.0, "mass": 6.0},
	{"name": "Locker", "holds": 1.15, "preload": 50.0, "drag": 0.0, "mass": 12.0},
]
const LOCKER := 2
const LOCKED := {"name": "Locked", "holds": INF, "preload": 0.0, "drag": 9000.0}
const MIN_GEARING := 0.75
const MAX_GEARING := 1.3

# --- What's fitted ---
var engine: Dictionary
var gears: Array
var automatic := true
var redline := 6500.0
var idle := 700.0
var final := 4.1
var low_ratio := 2.7
var mass := 0.0                 ## Compared with the standard car (kg).
var peak_torque := 360.0        ## Strongest pull, upgrades included (Nm).
var diffs := [0, 0]             ## Which of DIFFS the front and the rear axle have.

# --- What it's doing ---
var rpm := 700.0
var gear := 1                   ## -1 reverse, 1 and up forward.
var low := false                ## Low range: slower and stronger.
var running := true             ## Whether the engine is on. See switch_engine().
var cranking := 0.0             ## Time left on the starter motor.
var throttle := 0.0             ## What the engine really gets: cut while shifting.
var effort := 0.0               ## How hard it's working, 0..1 (for the sound).
var boost := 0.0                ## Turbo pressure, 0..1.
var power := 1.0                ## 1 = healthy, 0 = dead.
var flooded := false            ## Its air intake is under water. See Wading.
var roughness := 0.0            ## 0 = runs smoothly, 1 = misses beats all the time.
var limp := false               ## Overheated: it protects itself until it has cooled down.
var wear := 0.0                 ## Of the gearbox: shifts slowly, slips, and loses its top gears.
var broken := false             ## The gearbox is in pieces: nothing reaches the wheels.
var locked := false             ## Engine and wheels turn together, without slipping.
var diff_locked := [false, false]  ## Front and rear, by the player.

var _inertia := 0.2
var _shift_time := 0.3
var _style := 1
var _intake := false
var _exhaust := 0
var _boost_kind := 0
var _tune := 0
var _flare := 0.0               # Time left of revving up as it catches.
var _stall := 0.0               # How much the converter takes in per (rad/s)² (Nm).
var _shifting := 0.0
var _shift_length := 0.3
var _since_shift := 0.0
var _limiter := 0.0
var _resisting := 0.0           # Torque at the wheels that the ground takes up, smoothed.
var _last_throttle := 0.0
var _missing := 0.0             # Time left without a spark.
var _slipping := 0.0            # Time left out of gear.


func _init() -> void:
	fit()
	rpm = idle


## Puts in the engine, upgrades and gearbox chosen in the Tuning tab.
func fit() -> void:
	engine = _chosen(ENGINES, "engine")
	var box: Dictionary = _chosen(GEARBOXES, "gearbox")
	gears = box.gears
	automatic = box.auto
	_shift_time = box.shift
	_style = clampi(Settings.read("shift_style"), 0, SHIFT_STYLES.size() - 1)
	_intake = Settings.read("intake")
	_exhaust = clampi(Settings.read("exhaust"), 0, EXHAUSTS.size() - 1)
	_boost_kind = clampi(Settings.read("boost"), 0, BOOSTS.size() - 1)
	_tune = clampi(Settings.read("engine_tune"), 0, TUNES.size() - 1)
	idle = engine.idle
	redline = engine.redline + (300.0 if _tune == 2 else 0.0)
	final = engine.final * clampf(Settings.read("gearing"), MIN_GEARING, MAX_GEARING)
	low_ratio = _chosen(LOW_RANGES, "low_range")[1]
	_inertia = engine.inertia * (0.55 if Settings.read("flywheel") else 1.0)
	diffs = [clampi(Settings.read("diff_front"), 0, DIFFS.size() - 1), clampi(Settings.read("diff_rear"), 0, DIFFS.size() - 1)]
	for axle in 2:
		diff_locked[axle] = diff_locked[axle] and diffs[axle] == LOCKER
	mass = DIFFS[diffs[0]].mass + DIFFS[diffs[1]].mass + engine.mass + box.mass + [0.0, 18.0, 30.0][_boost_kind] + [0.0, -6.0, -14.0][_exhaust]
	peak_torque = 0.0
	for r in range(1000, int(redline) + 1, 250):
		peak_torque = maxf(peak_torque, full_torque(r))
	# The converter holds a hard-worked engine at about this speed from a standstill.
	var stall: float = (idle + redline * 0.25) * 0.95
	_stall = full_torque(stall) / pow(stall / RPM, 2.0)
	gear = clampi(gear, -1, gears.size())
	locked = false


## Torque at full throttle with the boost built up (Nm).
func full_torque(at: float, pressure := 1.0) -> float:
	var curve: Array = engine.curve
	var torque: float = curve[-1][1]
	for i in curve.size() - 1:
		if at < curve[i + 1][0]:
			torque = lerpf(curve[i][1], curve[i + 1][1], clampf(inverse_lerp(curve[i][0], curve[i + 1][0], at), 0.0, 1.0))
			break
	if at > curve[-1][0]:
		torque = 0.0
	# Upgrades mostly help where the engine breathes hardest.
	var high := clampf(at / engine.redline, 0.0, 1.1)
	var gain := 1.0
	if _intake:
		gain += 0.05 * high
	match _exhaust:
		1: gain += 0.05 * high
		2: gain += 0.09 * high - 0.04 * (1.0 - high)
	match _tune:
		1: gain += lerpf(0.1, -0.1, high)
		2: gain += lerpf(-0.1, 0.1, high)
	match _boost_kind:
		1: gain += 0.32 * pressure * smoothstep(0.15, 0.45, high)
		2: gain += 0.14 + 0.12 * high
	if engine.has("turbo"):
		gain *= lerpf(0.62, 1.0, pressure)
	return torque * gain


func has_turbo() -> bool:
	return _boost_kind == 1 or engine.has("turbo")


func has_supercharger() -> bool:
	return _boost_kind == 2


func exhaust() -> int:
	return _exhaust


# --- Driving ----------------------------------------------------------------------

## Total gearing between the engine and the wheels; negative in reverse.
func ratio(in_gear := gear) -> float:
	var own: float = -REVERSE if in_gear < 0 else gears[clampi(in_gear, 1, gears.size()) - 1]
	return own * final * (low_ratio if low else 1.0)


## Turns the engine off, or has the starter turn it. A weak one takes longer to catch.
func switch_engine() -> void:
	if running:
		running = false
		stopped.emit()
	elif cranking <= 0.0:
		cranking = CRANKS * (1.0 + 1.6 * (1.0 - power))


## Lets go of the key before the engine has caught.
func stop_cranking() -> void:
	cranking = 0.0


func _crank(delta: float) -> void:
	cranking -= delta
	if cranking <= 0.0:
		cranking = 0.0
		running = power > 0.0 and not flooded
		_flare = 0.22 if running else 0.0
		started.emit(running)


func is_shifting() -> bool:
	return _shifting > 0.0


## The highest gear a worn gearbox still has.
func top_gear() -> int:
	return maxi(gears.size() - maxi(int((wear - 0.1) / 0.2 + 0.001), 0), mini(2, gears.size()))


## The differential of an axle (0 front, 1 rear) as it's working right now.
func diff(axle: int) -> Dictionary:
	return LOCKED if diff_locked[axle] else DIFFS[diffs[axle]]


## Locks or frees one. Only a locker can; returns whether anything happened.
func toggle_diff(axle: int) -> bool:
	if diffs[axle] != LOCKER:
		return false
	diff_locked[axle] = not diff_locked[axle]
	return true


## The flywheel as the wheels feel it while they turn with the engine (kg m²).
func felt_inertia() -> float:
	return _inertia * ratio() * ratio() if locked else 0.0


## What has to speed up with a spinning wheel: a slipping clutch or converter
## still drags most of the engine along.
func spin_inertia() -> float:
	return 0.0 if broken else _inertia * ratio() * ratio() * (1.0 if locked else 0.7)


## Shifts a manual. An automatic shifts itself. Won't over-rev the engine.
func shift(by: int) -> void:
	if automatic or broken or is_shifting() or gear < 1:
		return
	var to := clampi(gear + by, 1, top_gear())
	if to == gear or rpm * ratio(to) / ratio() > redline * 1.05 and locked:
		return
	_change(to)


## Low range only goes in or out when the car has nearly stopped.
func toggle_low(speed: float) -> bool:
	if absf(speed) > 4.0 or broken:
		return false
	low = not low
	_change(1 if gear > 0 else -1)
	return true


## Moves the engine and gearbox on one step and returns the torque at the
## wheels (Nm, all four together).
## pedal: 0..1. way: 1 to drive forward, -1 back, 0 for no pedal.
## wheel_rate / ground_rate: how fast the wheels turn, and would turn if none
## of them slipped (rad/s). gaining: the car's forward acceleration (m/s²).
func step(pedal: float, way: int, parked: bool, wheel_rate: float, ground_rate: float, gaining: float, car_mass: float, delta: float) -> float:
	_shifting = maxf(_shifting - delta, 0.0)
	_since_shift += delta
	if way < 0 and gear > 0:
		_change(-1)
	elif way > 0 and gear < 0:
		_change(1)
	elif automatic and gear > 0 and not parked:
		_choose_gear(pedal, ground_rate, gaining)

	if cranking > 0.0:
		_crank(delta)
	if not running:
		pedal = 0.0
	throttle = pedal
	if is_shifting():
		throttle = minf(pedal, 0.15)
	_suffer(pedal, delta)
	_breathe(delta)
	if _exhaust == 2 and _last_throttle > 0.6 and pedal < 0.2 and rpm > redline * 0.5:
		popped.emit()
	_last_throttle = throttle

	var omega := rpm / RPM
	var total := ratio()
	var turning := wheel_rate * total      # How fast the wheels would have the engine turn.
	var open := parked or broken or not running or power <= 0.0 or _slipping > 0.0 or (is_shifting() and _shifting > _shift_length * (0.75 if automatic else 0.45))
	var low_limit := idle / RPM * (1.02 if low or not automatic else 1.25)
	if locked and (open or turning < low_limit):
		locked = false

	var made := _engine_torque(throttle, delta)
	var out := 0.0
	if locked:
		out = made
		omega = turning
	else:
		var gap := omega - turning
		var passed := 0.0
		var multiplied := 1.0
		if open:
			pass
		elif automatic:
			if gap > 0.0:
				var together := clampf(turning / maxf(omega, 1.0), 0.0, 1.0)
				passed = _stall * omega * omega * clampf((1.0 - together) / 0.12, 0.0, 1.0)
				multiplied = lerpf(2.0, 1.0, clampf(together / 0.85, 0.0, 1.0))
			else:
				passed = -minf(_stall * (turning * turning - omega * omega), peak_torque * 0.3)
		else:
			# The clutch bites as the revs come up, later with more throttle.
			var bite := 1.0
			if turning < idle / RPM * 1.15:
				bite = smoothstep(idle * 0.95, idle * (1.6 + 2.0 * throttle), rpm) if pedal > 0.02 else 0.0
			passed = clampf(gap / 8.0, -1.0, 1.0) * peak_torque * 1.5 * bite
		omega += (made - passed) / _inertia * delta
		var new_gap := omega - turning
		var can_lock := not open and turning > low_limit * 1.1
		if can_lock and (signf(new_gap) != signf(gap) or (automatic and absf(new_gap) < 0.12 * turning)):
			locked = true
			omega = turning
		out = passed * multiplied
	rpm = clampf(omega * RPM, 0.0, redline * 1.25)
	effort = lerpf(effort, clampf(made / maxf(peak_torque, 1.0), 0.0, 1.0), 1.0 - exp(-14.0 * delta))

	# Worn clutches and gears let some of the pull slip away.
	var torque := out * total * EFFICIENCY * (1.0 - 0.3 * wear)
	_resisting = lerpf(_resisting, torque - gaining * car_mass * TIRE_RADIUS, 1.0 - exp(-3.0 * delta))
	return torque


## Damage makes itself felt: the engine misses beats, the gearbox lets go.
func _suffer(pedal: float, delta: float) -> void:
	_missing = maxf(_missing - delta, 0.0)
	_slipping = maxf(_slipping - delta, 0.0)
	if pedal < 0.1 or power <= 0.0:
		return
	if _missing <= 0.0 and randf() < (0.3 + 3.2 * roughness) * delta and roughness > 0.0:
		_missing = randf_range(0.06, 0.1 + 0.22 * roughness)
		missed.emit()
	if _slipping <= 0.0 and wear > 0.2 and not broken and not is_shifting() and randf() < 0.45 * wear * pedal * delta:
		_slipping = randf_range(0.25, 0.35 + 0.6 * wear)
		locked = false
		slipped.emit()


## What the engine gives right now: fuel burnt, less its own friction.
func _engine_torque(amount: float, delta: float) -> float:
	_limiter = maxf(_limiter - delta, 0.0)
	if rpm > (lerpf(idle, redline, 0.45) if limp else redline):
		_limiter = 0.07
	if _limiter > 0.0 or _missing > 0.0:
		amount = 0.0
	var friction := peak_torque * (0.05 + 0.022 * rpm / 1000.0)
	if cranking > 0.0:
		# Slower each time a cylinder squeezes its air.
		return (CRANK_RPM * (1.0 + 0.3 * sin(cranking * 44.0)) - rpm) / RPM * _inertia * 14.0
	if power <= 0.0 or not running:
		return -friction if rpm > 1.0 else 0.0
	if _flare > 0.0:
		_flare -= delta
		return peak_torque * 0.35 * power
	var torque := full_torque(rpm, boost) * amount * power - friction * (1.0 - amount)
	# The idle control feeds in just enough to keep it from stalling.
	if rpm < idle * 1.1:
		torque += friction * (1.0 - amount) * clampf((idle * 1.1 - rpm) / (idle * 0.1), 0.0, 1.0) * power
		if rpm < idle:
			torque += peak_torque * 0.6 * clampf((idle - rpm) / (idle * 0.25), 0.0, 1.0) * power
	return torque


## Turbo pressure builds with the exhaust flow, and takes a moment to.
func _breathe(delta: float) -> void:
	if not has_turbo():
		boost = 0.0
		return
	var big := _boost_kind == 1
	var flow := smoothstep(0.16, 0.42 if big else 0.36, rpm / engine.redline)
	var target := throttle * flow
	boost = lerpf(boost, target, 1.0 - exp(-(2.6 if big else 4.0) * delta if target > boost else -5.0 * delta))
	if _last_throttle > 0.6 and throttle < 0.3 and boost > 0.55:
		blew_off.emit()


func _choose_gear(pedal: float, ground_rate: float, gaining: float) -> void:
	if is_shifting() or _since_shift < 0.6:
		return
	var here := absf(ground_rate * ratio()) * RPM
	var up := _shift_point(pedal)
	# Rolling downhill off the throttle, it stays in gear so the engine holds the car back.
	var holding := pedal < 0.02 and gaining > 0.2
	if gear > top_gear():
		_change(top_gear())
	elif gear < top_gear() and here > (redline * 0.95 if holding else up):
		# Only if the next gear can still pull whatever the car is up against.
		var next := here * ratio(gear + 1) / ratio()
		var pull := full_torque(next) * maxf(pedal, 0.35) * ratio(gear + 1) * EFFICIENCY
		if pull > _resisting * 1.08 or here > redline * 0.97:
			_change(gear + 1)
	elif gear > 1:
		var back: float = ratio() / ratio(gear - 1)
		var too_slow := maxf(up * back * 0.8, idle * 1.45)
		if here < too_slow and here / back < redline * 0.9:
			_change(gear - 1)


## Engine speed an automatic shifts up at: early when driven gently.
func _shift_point(pedal: float) -> float:
	var gentle: float = idle * [2.3, 2.7, 3.6][_style]
	var hard: float = engine.shift_at * [0.68, 0.86, 1.0][_style]
	if limp:
		hard = minf(hard, lerpf(idle, redline, 0.4))
		gentle = minf(gentle, hard)
	return lerpf(gentle, hard, pow(pedal, [1.8, 1.3, 0.7][_style]))


func _change(to: int) -> void:
	gear = to
	locked = false
	_shift_length = _shift_time * (1.0 + 1.5 * wear)
	_shifting = _shift_length
	_since_shift = 0.0
	shifted.emit()


# --- For the Tuning tab -----------------------------------------------------------

## Peak power (W) and the engine speed it's at, as [power, rpm].
func best_power() -> Array:
	var best := [0.0, 0.0]
	for r in range(800, int(redline) + 1, 100):
		var made := full_torque(r) * r / RPM
		if made > best[0]:
			best = [made, float(r)]
	return best


## The engine speed it pulls hardest at.
func best_torque_rpm() -> float:
	var best := 0.0
	for r in range(800, int(redline) + 1, 100):
		if full_torque(r) > full_torque(best):
			best = r
	return best


## Strongest push at the wheels at a speed, in whichever gear is best (N).
func push_at(speed: float, limit := redline) -> float:
	var best := 0.0
	for g in range(1, gears.size() + 1):
		var at: float = speed / TIRE_RADIUS * absf(gears[g - 1] * final) * RPM
		if at <= limit or g == gears.size():
			best = maxf(best, full_torque(maxf(at, idle * 2.2)) * gears[g - 1] * final * EFFICIENCY / TIRE_RADIUS)
	return best


## What the whole car manages on firm, flat ground: [top speed (m/s), seconds to
## reach `target` (m/s), or INF if it never does].
func performance(car: Car, target: float) -> Array:
	var wheel := car.wheels[0]
	var resist := func(v: float) -> float: return car.wheels.size() * (wheel.rolling_resistance + wheel.rolling_speed * v) + car.air_drag * v * v
	var top := 5.0
	while top < 110.0 and push_at(top) > resist.call(top):
		top += 0.25
	if top <= target:
		return [top, INF]
	var v := 0.0
	var time := 0.45                # Before the throttle is open and the clutch home.
	var shift_up: float = _shift_point(1.0) if automatic else engine.shift_at
	while v < target:
		var push := minf(push_at(v, shift_up), car.mass * 9.8 * 0.95)
		v += (push - resist.call(v)) / (car.mass * 1.08) * 0.05
		time += 0.05
	for g in range(1, gears.size()):
		if shift_up / RPM / (gears[g - 1] * final) * TIRE_RADIUS < target:
			time += _shift_time * 1.1
	return [top, time]


static func _chosen(options: Array, key: String) -> Variant:
	return options[clampi(Settings.read(key), 0, options.size() - 1)]
