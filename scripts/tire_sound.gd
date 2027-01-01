class_name TireSound
extends Node3D
## A tire popping, and the slap of a flat one against the ground, once every
## turn of the wheel. The sounds are made by tools/make_tire_sounds.py.

const POP := preload("res://sounds/tires/pop.wav")
const FLAP := preload("res://sounds/tires/flap.wav")
const LOUDEST_AT := 9.0                ## Speed where the slapping is at its loudest (m/s).

var inside := 0.0                      ## 1 = heard from the driver's seat. Set by the camera.

var _car: Car
var _flaps: Array[AudioStreamPlayer3D] = []
var _turns := [0, 0, 0, 0]


func _ready() -> void:
	_car = get_parent()
	if not _car.is_node_ready():
		await _car.ready # it doesn't know its wheels until then
	for wheel in _car.wheels:
		var pop := _player(POP, wheel.position)
		wheel.popped.connect(func() -> void:
			pop.volume_linear = lerpf(1.3, 0.8, inside)
			pop.pitch_scale = randf_range(0.94, 1.06)
			pop.play())
		_flaps.append(_player(FLAP, wheel.position))


func _process(_delta: float) -> void:
	for i in _flaps.size():
		var wheel := _car.wheels[i]
		var turns := floori(wheel.turned() / TAU)
		if turns == _turns[i]:
			continue
		_turns[i] = turns
		if wheel.is_flat() and wheel.grounded:
			_flaps[i].volume_linear = lerpf(0.25, 0.9, clampf(absf(wheel.ground_speed) / LOUDEST_AT, 0.0, 1.0)) * lerpf(1.0, 0.6, inside)
			_flaps[i].pitch_scale = randf_range(0.9, 1.1)
			_flaps[i].play()


func _player(stream: AudioStream, at: Vector3) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.position = at
	player.unit_size = 9.0             # About where the camera sits.
	player.panning_strength = 0.6
	player.max_polyphony = 3           # At speed one slap runs into the next.
	player.attenuation_filter_cutoff_hz = 20500.0
	add_child(player)
	return player
