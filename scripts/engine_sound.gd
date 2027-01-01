class_name EngineSound
extends Node3D
## What the engine and gearbox sound like. Each engine has loops recorded at
## several engine speeds, pulling and coasting (made by
## tools/make_engine_sounds.py). The two nearest to the engine's speed are
## played at the matching pitch and blended, so it revs smoothly all the way.
## On top: turbo or supercharger whine, gears, shifts, and the odd pop.
##
## The game is silent while paused, except that changing something under the
## hood in the Tuning tab revs the engine once, to hear what it does.

const FOLDER := "res://sounds/engine/"
const SPEEDS := {
	"four": [800, 1300, 2000, 3000, 4300, 6000],
	"six": [680, 1150, 1800, 2700, 3800, 5100],
	"v6": [700, 1200, 1900, 2900, 4300, 6200],
	"v8": [640, 1100, 1800, 2800, 4200, 6100],
	"diesel": [750, 1150, 1700, 2400, 3300, 4300],
}
const BUS := "Engine"
const HEARD := ["engine", "intake", "exhaust", "boost", "engine_tune"] ## Changing these revs the engine.
## How much of the top end each exhaust lets out (Hz), and how loud it is.
const MUFFLING := [2300.0, 4800.0, 12000.0]
const LOUDNESS := [1.6, 2.0, 2.6]
const REV_TIME := 2.8

var inside := 0.0                      ## 1 = heard from the driver's seat. Set by the camera.

var _car: Car
var _fitted := ""
var _loops: Array[Dictionary] = []     # {rpm, on, off}, slowest first.
var _whines := {}                      # name -> AudioStreamPlayer3D
var _shots := {}
var _filter: AudioEffectLowPassFilter
var _level := 0.0                      # Fades everything in and out.
var _rpm := 0.0
var _effort := 0.0
var _revving := 0.0                    # Time left of a rev in the Tuning tab.
var _heard := []
var _next_pop := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_car = get_parent()
	_make_bus()
	for whine in ["turbo", "supercharger", "gears", "grind", "starter"]:
		_whines[whine] = _player(_loop(whine))
	for shot in ["blowoff", "clunk", "pop_1", "pop_2", "pop_3"]:
		_shots[shot] = _player(load(FOLDER + shot + ".wav"))
	_car.drivetrain.shifted.connect(_on_shifted)
	_car.drivetrain.blew_off.connect(_shoot.bind("blowoff", 0.5))
	_car.drivetrain.missed.connect(func() -> void: _shoot("pop_%d" % randi_range(1, 3), randf_range(0.3, 0.6)))
	_car.drivetrain.stopped.connect(_shoot.bind("clunk", 0.3))
	_car.drivetrain.slipped.connect(_shoot.bind("clunk", 0.8))
	_car.drivetrain.popped.connect(func() -> void: _next_pop = 0.04)
	add_to_group("settings")
	apply_settings()


func apply_settings() -> void:
	AudioServer.set_bus_volume_linear(0, clampf(Settings.read("volume"), 0.0, 1.0))
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(BUS), clampf(Settings.read("engine_volume"), 0.0, 1.5))
	var now := HEARD.map(func(key: String) -> Variant: return Settings.read(key))
	if now != _heard and not _heard.is_empty() and get_tree().paused:
		_revving = REV_TIME
	_heard = now


## How fast the engine can be heard turning (rpm). 0 while it's silent.
func turning() -> float:
	return _rpm * _level


func _process(delta: float) -> void:
	var drive := _car.drivetrain
	if drive.engine.sound != _fitted:
		_fit(drive.engine.sound)
	var paused := get_tree().paused
	_revving = maxf(_revving - delta, 0.0) if paused else 0.0
	var audible := _revving > 0.0 if paused else not _car.freeze or _car.is_recovering()
	_level = move_toward(_level, 1.0 if audible else 0.0, delta * (5.0 if audible else 3.5))

	var boost := drive.boost
	if paused:
		# One blip of the throttle: up, and back down to idle.
		var t := 1.0 - _revving / REV_TIME
		var up := smoothstep(0.16, 0.5, t) * (1.0 - smoothstep(0.52, 0.95, t))
		_rpm = lerpf(drive.idle, drive.redline * 0.82, up)
		_effort = 1.0 if t > 0.16 and t < 0.5 else 0.05
		boost = up if drive.has_turbo() else 0.0
	else:
		# A damaged engine hunts up and down.
		var hunting := 1.0 + 0.05 * drive.roughness * sin(Time.get_ticks_msec() * 0.019) * sin(Time.get_ticks_msec() * 0.0071)
		_rpm = lerpf(_rpm, drive.rpm * hunting, 1.0 - exp(-40.0 * delta))
		_effort = lerpf(_effort, drive.effort, 1.0 - exp(-20.0 * delta))

	var high := clampf(_rpm / drive.redline, 0.0, 1.1)
	# A dying engine fades out as it winds down.
	var alive := smoothstep(0.25, 0.8, _rpm / drive.idle)
	var loud: float = _level * alive * lerpf(0.34, 1.0, high) * lerpf(0.55, 1.0, _effort) * LOUDNESS[drive.exhaust()] * lerpf(1.0, 0.5, inside)
	_blend(loud)
	_filter.cutoff_hz = MUFFLING[drive.exhaust()] * lerpf(0.7, 1.25, high) * lerpf(0.75, 1.0, _effort) * lerpf(1.0, 0.5, inside)

	_whine("turbo", 0.5 * boost * boost * _level if drive.has_turbo() else 0.0, 0.45 + 0.85 * boost)
	_whine("supercharger", (0.1 + 0.4 * _effort) * high * alive * _level if drive.has_supercharger() else 0.0, 0.25 + 1.9 * high)
	var turning := 0.0 if paused else absf(_car.forward_speed())
	var whirr := clampf(turning / 12.0, 0.0, 1.0)
	# Low range and reverse have straight-cut gears, which sing.
	var singing := 0.16 if drive.low or drive.gear < 0 else 0.035
	_whine("gears", singing * whirr * _level, 0.3 + turning * (0.16 if drive.low else 0.045))
	var grinding := clampf(drive.wear * 1.6 - 0.6, 0.0, 1.0) * whirr * 0.5
	if drive.broken:
		grinding = maxf(0.6 * drive.throttle, 0.3 * whirr)
	_whine("starter", (1.0 if drive.cranking > 0.0 and not paused else 0.0) * _level * lerpf(1.0, 0.7, inside), 0.96 + 0.04 * drive.power)
	_whine("grind", grinding * _level, 0.7 + 0.5 * high)

	if _next_pop > 0.0 and not paused:
		_next_pop -= delta
		if _next_pop <= 0.0:
			_shoot("pop_%d" % randi_range(1, 3), randf_range(0.35, 0.8))
			# They come in short bursts.
			_next_pop = randf_range(0.05, 0.16) if randf() < 0.62 and drive.throttle < 0.2 else 0.0


## Plays the two loops either side of the engine's speed, each at the pitch
## that brings it to that speed.
func _blend(loud: float) -> void:
	var above := 0
	while above < _loops.size() - 1 and _loops[above].rpm < _rpm:
		above += 1
	var below := maxi(above - 1, 0)
	var t := 0.0
	if above != below:
		t = clampf(inverse_lerp(log(_loops[below].rpm), log(_loops[above].rpm), log(maxf(_rpm, 1.0))), 0.0, 1.0)
	var pull := pow(clampf(_effort, 0.0, 1.0), 0.7)
	for i in _loops.size():
		var share := 0.0
		if i == above:
			share = 1.0 if above == below else sin(t * PI * 0.5)
		elif i == below:
			share = cos(t * PI * 0.5)
		var pitch := clampf(_rpm / _loops[i].rpm, 0.2, 3.0)
		_hear(_loops[i].on, loud * share * sin(pull * PI * 0.5), pitch)
		_hear(_loops[i].off, loud * share * cos(pull * PI * 0.5), pitch)


func _whine(whine: String, volume: float, pitch: float) -> void:
	_hear(_whines[whine], volume, pitch)


## Loops that can't be heard are stopped, so they cost nothing.
func _hear(player: AudioStreamPlayer3D, volume: float, pitch: float) -> void:
	if volume < 0.002:
		if player.playing:
			player.stop()
		return
	player.volume_linear = volume
	player.pitch_scale = clampf(pitch, 0.05, 4.0)
	if not player.playing:
		player.play(randf() * player.stream.get_length())


func _on_shifted() -> void:
	_shoot("clunk", 0.32 if _car.drivetrain.automatic else 0.6)


func _shoot(shot: String, volume: float) -> void:
	if get_tree().paused or _level < 0.5:
		return
	var player: AudioStreamPlayer3D = _shots[shot]
	player.volume_linear = volume
	player.pitch_scale = randf_range(0.93, 1.07)
	player.play()


func _fit(sound: String) -> void:
	_fitted = sound
	for l in _loops:
		l.on.queue_free()
		l.off.queue_free()
	_loops.clear()
	for rpm: int in SPEEDS[sound]:
		_loops.append({"rpm": float(rpm), "on": _player(_loop("%s_%d_on" % [sound, rpm])), "off": _player(_loop("%s_%d_off" % [sound, rpm]))})


func _loop(file: String) -> AudioStreamWAV:
	var stream: AudioStreamWAV = load(FOLDER + file + ".wav")
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	return stream


func _player(stream: AudioStream) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = BUS
	player.unit_size = 9.0             # About where the camera sits.
	player.panning_strength = 0.5
	player.attenuation_filter_cutoff_hz = 20500.0
	add_child(player)
	return player


## The engine has its own channel, with the muffler on it.
func _make_bus() -> void:
	var index := AudioServer.get_bus_index(BUS)
	if index < 0:
		index = AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, BUS)
		AudioServer.set_bus_send(index, "Master")
		AudioServer.add_bus_effect(index, AudioEffectLowPassFilter.new())
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(index, limiter)
	_filter = AudioServer.get_bus_effect(index, 0)
	_filter.resonance = 0.4
