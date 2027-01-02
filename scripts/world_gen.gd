class_name WorldGen
extends RefCounted
## The rules of the infinite world: which biome is where, how high the ground
## is, what colour it is and what grows on it. Everything is a pure function of
## world (x, z) and the seed, so it is the same every visit and safe to call
## from background threads.
##
## Biomes blend smoothly: every point has a temperature and moisture value from
## slow noise, each biome lives at a spot in that climate space, and a point's
## biome weights fall off with distance from those spots. Height, colour and
## plants are all mixed by those weights.
##
## The player chooses how much of the world each biome covers. To get there, each one
## gets a head start (or the opposite), worked out from the climate round the middle
## of the world (see _weigh_biomes).

enum Biome { MEADOW, PINE_FOREST, AUTUMN_WOODS, DESERT, ALPINE }
enum Prop { PINE, ROUND_TREE, AUTUMN_ORANGE, AUTUMN_RED, AUTUMN_YELLOW, BUSH, CACTUS, DRY_SHRUB, ROCK, RED_ROCK, FLOWERS, REEDS }

const BIOME_COUNT := 5
const BIOME_NAMES := ["Meadow", "Pine forest", "Autumn woods", "Desert", "Alpine"]

## Where each biome sits in (temperature, moisture) climate space.
const CLIMATE := [
	Vector2(0.0, 0.0),     # Meadow: the mild middle
	Vector2(-0.45, 0.45),  # Pine forest: cool and wet
	Vector2(0.45, 0.45),   # Autumn woods: warm and wet
	Vector2(0.5, -0.5),    # Desert: hot and dry
	Vector2(-0.5, -0.45),  # Alpine: cold and dry
]
const CLIMATE_SCALE := 2.5     ## Stretches the noise so all five biomes show up often.
const BLEND_SHARPNESS := 14.0  ## Higher = narrower transitions between biomes.

## Ground colours per biome: [flat, slope, steep]. Restrained earth tones:
## natural greens and ochres on the flat, earthier and greyer as ground steepens.
const GROUND := [
	[Color(0.41, 0.52, 0.28), Color(0.39, 0.46, 0.27), Color(0.49, 0.45, 0.37)],
	[Color(0.27, 0.4, 0.25), Color(0.31, 0.36, 0.25), Color(0.42, 0.4, 0.36)],
	[Color(0.53, 0.5, 0.28), Color(0.51, 0.41, 0.26), Color(0.47, 0.4, 0.34)],
	[Color(0.8, 0.64, 0.44), Color(0.76, 0.56, 0.39), Color(0.66, 0.41, 0.3)],
	[Color(0.43, 0.49, 0.37), Color(0.47, 0.47, 0.44), Color(0.41, 0.41, 0.43)],
]
## Patches of drier ground drift toward these (per biome), lusher ones darken.
const DRY := [
	Color(0.55, 0.55, 0.33), Color(0.37, 0.39, 0.28), Color(0.6, 0.51, 0.31), Color(0.85, 0.7, 0.5), Color(0.5, 0.5, 0.43),
]
## Layered rock on steep desert faces, and on mountain cliffs.
const STRATA := [Color(0.69, 0.43, 0.3), Color(0.6, 0.35, 0.26), Color(0.76, 0.56, 0.41)]
const GRANITE := [Color(0.42, 0.42, 0.44), Color(0.36, 0.37, 0.4)]
const SNOW := Color(0.92, 0.94, 0.97)
const SNOW_LINE := 36.0
## Wet ground along a shore, per biome, and how far it reaches from the water (m).
const SHORE := [
	Color(0.47, 0.42, 0.31), Color(0.36, 0.32, 0.25), Color(0.45, 0.38, 0.27), Color(0.68, 0.54, 0.38), Color(0.47, 0.45, 0.42),
]
const SHORE_WIDTH := 2.6
## Around frozen water there's snow on the ground, however low it lies.
const FROST_WIDTH := 30.0
## Water and ice as seen from high up (on the map).
const WATER := Color(0.25, 0.39, 0.43)
const ICE := Color(0.73, 0.82, 0.86)

## What grows where: per biome, [prop, chance per scatter point].
const FLORA := [
	[[Prop.ROUND_TREE, 0.03], [Prop.BUSH, 0.05], [Prop.ROCK, 0.012], [Prop.FLOWERS, 0.18]],
	[[Prop.PINE, 0.34], [Prop.BUSH, 0.03], [Prop.ROCK, 0.02]],
	[[Prop.AUTUMN_ORANGE, 0.11], [Prop.AUTUMN_RED, 0.08], [Prop.AUTUMN_YELLOW, 0.08], [Prop.BUSH, 0.02], [Prop.ROCK, 0.01]],
	[[Prop.CACTUS, 0.02], [Prop.DRY_SHRUB, 0.05], [Prop.RED_ROCK, 0.025]],
	[[Prop.PINE, 0.07], [Prop.ROCK, 0.06]],
]
## [min scale, max scale, how far it sinks into the ground per unit of scale].
const PROP_SIZE := {
	Prop.PINE: [0.9, 2.2, 0.1],
	Prop.ROUND_TREE: [0.9, 1.6, 0.1],
	Prop.AUTUMN_ORANGE: [0.9, 1.5, 0.1],
	Prop.AUTUMN_RED: [0.9, 1.5, 0.1],
	Prop.AUTUMN_YELLOW: [0.9, 1.5, 0.1],
	Prop.BUSH: [0.7, 1.4, 0.15],
	Prop.CACTUS: [0.8, 1.4, 0.1],
	Prop.DRY_SHRUB: [0.6, 1.3, 0.1],
	Prop.ROCK: [0.6, 2.6, 0.3],
	Prop.RED_ROCK: [0.8, 3.0, 0.3],
	Prop.FLOWERS: [0.8, 1.3, 0.0],
	Prop.REEDS: [0.8, 1.35, 0.05],
}
const TREES := [Prop.PINE, Prop.ROUND_TREE, Prop.AUTUMN_ORANGE, Prop.AUTUMN_RED, Prop.AUTUMN_YELLOW, Prop.CACTUS]
const ROCKS := [Prop.ROCK, Prop.RED_ROCK]
const SCATTER_SPACING := 5.0
## The climate is looked at in this many spots a side, out to this far (m).
const SAMPLES := 32
const SAMPLED := 9000.0

var world_seed: int
var shares: Array[int]           ## Percent of the land per biome.
var lakes: Lakes

var _head_start := PackedFloat64Array()   # Per biome. -INF where there's none of it.

var _temperature: FastNoiseLite
var _moisture: FastNoiseLite
var _warp: FastNoiseLite
var _continent: FastNoiseLite
var _hills: FastNoiseLite
var _detail: FastNoiseLite
var _roughness: FastNoiseLite
var _ridges: FastNoiseLite
var _dunes: FastNoiseLite
var _mesas: FastNoiseLite
var _clearings: FastNoiseLite
var _crags: FastNoiseLite
var _patches: FastNoiseLite


func _init(seed_value: int, biome_shares := WorldPlan.EVEN) -> void:
	world_seed = seed_value
	shares = biome_shares
	lakes = Lakes.new(seed_value)
	_temperature = _noise(1, 0.0005, 3)
	_moisture = _noise(2, 0.0005, 3)
	_warp = _noise(3, 0.002, 2)
	_continent = _noise(4, 0.0012, 2)
	_hills = _noise(5, 0.005, 3)
	_detail = _noise(6, 0.05, 2)
	_roughness = _noise(7, 0.01, 1)
	_ridges = _noise(8, 0.0035, 4)
	_ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_dunes = _noise(9, 0.012, 2)
	_dunes.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_mesas = _noise(10, 0.006, 1)
	_clearings = _noise(11, 0.008, 2)
	_crags = _noise(12, 0.011, 2)
	_crags.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_patches = _noise(13, 0.013, 2)
	_weigh_biomes()


## Temperature and moisture at a point, mostly within -1..1 each.
func climate(x: float, z: float) -> Vector2:
	# Warping the lookup makes biome borders wander instead of following blobs.
	var wx := x + _warp.get_noise_2d(x, z) * 250.0
	var wz := z + _warp.get_noise_2d(x + 5000.0, z - 5000.0) * 250.0
	return Vector2(_temperature.get_noise_2d(wx, wz), _moisture.get_noise_2d(wx, wz)) * CLIMATE_SCALE


## How much each biome applies at a point. The weights always add up to 1.
func biome_weights(x: float, z: float) -> PackedFloat32Array:
	return _weights_in(climate(x, z), _head_start)


static func _weights_in(c: Vector2, head_start: PackedFloat64Array) -> PackedFloat32Array:
	var weights := PackedFloat32Array()
	weights.resize(BIOME_COUNT)
	var most := -INF
	for i in BIOME_COUNT:
		most = maxf(most, head_start[i] - c.distance_squared_to(CLIMATE[i]) * BLEND_SHARPNESS)
	var total := 0.0
	for i in BIOME_COUNT:
		var w := exp(head_start[i] - c.distance_squared_to(CLIMATE[i]) * BLEND_SHARPNESS - most)
		weights[i] = w
		total += w
	for i in BIOME_COUNT:
		weights[i] /= total
	return weights


## Finds the head start each biome needs to cover its share of the land: try, see how
## much it covers, and give it more or less. Always works from the same start, so the
## same seed and shares always give the same world.
func _weigh_biomes() -> void:
	_head_start.resize(BIOME_COUNT)
	for i in BIOME_COUNT:
		_head_start[i] = 0.0 if shares[i] > 0 else -INF
	if shares.count(0) == BIOME_COUNT - 1:
		return
	var climates := PackedVector2Array()
	for j in SAMPLES:
		for i in SAMPLES:
			climates.append(climate((i + 0.5) / SAMPLES * 2.0 * SAMPLED - SAMPLED, (j + 0.5) / SAMPLES * 2.0 * SAMPLED - SAMPLED))
	for round in 60:
		var covers := PackedFloat64Array()
		covers.resize(BIOME_COUNT)
		for c in climates:
			var weights := _weights_in(c, _head_start)
			for i in BIOME_COUNT:
				covers[i] += weights[i] / climates.size()
		var worst := 0.0
		for i in BIOME_COUNT:
			if shares[i] > 0:
				var wanted := shares[i] * 0.01
				worst = maxf(worst, absf(covers[i] - wanted))
				_head_start[i] += 1.6 * log(wanted / maxf(covers[i], 1.0e-6))
		if worst < 0.004:
			break


## Where to start from: gentle ground in the biome there's most of, near the middle
## of the world.
func find_spawn() -> Vector3:
	var home := main_biome()
	var best := Vector3.ZERO
	var best_score := INF
	for ring in range(0, 80):
		for i in maxi(1, ring * 8):
			var angle := TAU * i / maxf(1.0, ring * 8.0)
			var x := cos(angle) * ring * 120.0
			var z := sin(angle) * ring * 120.0
			var weights := biome_weights(x, z)
			if weights[home] < 0.85 or lakes.near(self, x, z):
				continue
			var h := height_with(x, z, weights)
			var slope := absf(height_at(x + 4.0, z) - h) + absf(height_at(x, z + 4.0) - h)
			if slope < 0.6:
				return Vector3(x, h, z)
			# Steep country: the gentlest spot will have to do.
			if slope + ring * 0.1 < best_score:
				best_score = slope + ring * 0.1
				best = Vector3(x, h, z)
		if best_score < ring * 0.1:
			break
	return best


func main_biome() -> int:
	return shares.find(shares.max())


func dominant_biome(weights: PackedFloat32Array) -> int:
	var best := 0
	for i in BIOME_COUNT:
		if weights[i] > weights[best]:
			best = i
	return best


func height_at(x: float, z: float) -> float:
	return height_with(x, z, biome_weights(x, z))


## Height when the biome weights are already known (saves recomputing them).
func height_with(x: float, z: float, weights: PackedFloat32Array) -> float:
	var h := land_with(x, z, weights)
	var lake := lakes.near(self, x, z)
	return h if lake == null else lakes.shaped(lake, x, z, h)


## Height as it would be if nowhere held any water.
func land_at(x: float, z: float) -> float:
	return land_with(x, z, biome_weights(x, z))


func land_with(x: float, z: float, weights: PackedFloat32Array) -> float:
	var h := _continent.get_noise_2d(x, z) * 10.0
	for i in BIOME_COUNT:
		if weights[i] > 0.002:
			h += weights[i] * _biome_height(i, x, z)
	return h


func ground_color(weights: PackedFloat32Array, flatness: float, height: float) -> Color:
	var color := Color(0.0, 0.0, 0.0)
	for i in BIOME_COUNT:
		if weights[i] > 0.002:
			color += _biome_ground(i, flatness, height) * weights[i]
	color.a = 1.0
	return color


## How much snow lies at a point, 0..1: on high ground in the mountains, and round
## frozen water.
func snow_at(x: float, z: float, weights: PackedFloat32Array, flatness: float, height: float) -> float:
	var alpine := weights[Biome.ALPINE]
	if alpine < 0.01:
		return 0.0
	var snow := clampf((height - SNOW_LINE) / 6.0, 0.0, 1.0)
	var lake := lakes.near(self, x, z)
	if lake and lake.frozen:
		var out := lake.edge(x, z) + _patches.get_noise_2d(x * 3.0, z * 3.0) * 9.0
		snow = maxf(snow, 1.0 - smoothstep(FROST_WIDTH * 0.35, FROST_WIDTH, out))
	return minf(alpine * 1.25, 1.0) * snow * smoothstep(0.6, 0.8, flatness)


## Ground colour at a world position, with the layered rock on steep desert faces
## (strata) and mountain cliffs. The land itself draws those layers in its shader.
func ground_color_at(x: float, z: float, weights: PackedFloat32Array, flatness: float, height: float) -> Color:
	var color := soil_color_at(x, z, weights, flatness, height)
	var steep := 1.0 - smoothstep(0.58, 0.8, flatness)
	if steep > 0.0:
		# Wavy horizontal bands: the layer an altitude falls in picks its colour.
		var layer := rock_layer(x, z, height)
		color = color.lerp(STRATA[posmod(floori(layer / 2.3), 3)], weights[Biome.DESERT] * steep * 0.85)
		color = color.lerp(GRANITE[posmod(floori(layer / 3.5), 2)], weights[Biome.ALPINE] * steep * 0.6)
		color.a = 1.0
	return color


## The height of a point as its layer of rock sees it: layers aren't quite level.
func rock_layer(x: float, z: float, height: float) -> float:
	return height + _patches.get_noise_2d(x * 0.4, z * 0.4) * 2.5


## The biome's colour with natural variation on top: slow patches of drier and lusher
## ground, snow, and wet earth along the shores.
func soil_color_at(x: float, z: float, weights: PackedFloat32Array, flatness: float, height: float) -> Color:
	var snow := snow_at(x, z, weights, flatness, height)
	return bare_soil_at(x, z, weights, flatness, height).lerp(SNOW, snow)


## The same as if it had never snowed.
func bare_soil_at(x: float, z: float, weights: PackedFloat32Array, flatness: float, height: float) -> Color:
	var color := ground_color(weights, flatness, height)
	var patch := _patches.get_noise_2d(x, z)
	if patch > 0.0:
		var dry := Color(0.0, 0.0, 0.0)
		for i in BIOME_COUNT:
			dry += DRY[i] * weights[i]
		color = color.lerp(dry, smoothstep(0.0, 0.6, patch) * 0.45)
	else:
		color = color.darkened(smoothstep(0.0, 0.6, -patch) * 0.1)
	var lake := lakes.near(self, x, z)
	if lake and not lake.frozen:
		var out := lake.edge(x, z) + patch * 1.5
		if out < SHORE_WIDTH:
			var wet := Color(0.0, 0.0, 0.0)
			for i in BIOME_COUNT:
				wet += SHORE[i] * weights[i]
			color = color.lerp(wet, 1.0 - smoothstep(0.2, SHORE_WIDTH, out))
	color.a = 1.0
	return color


## Plants and rocks for one chunk, as [prop, Transform3D relative to the chunk,
## shape variant]. Each scatter point picks a biome by weight, so borders mix
## both biomes' plants.
func scatter(coord: Vector2i, chunk_size: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, coord.y, world_seed))
	var base := Vector2(coord) * chunk_size
	var steps := int(chunk_size / SCATTER_SPACING)
	var placed := []
	for iz in steps:
		for ix in steps:
			# Always draw the same random numbers so results never depend on skips.
			var lx := (ix + rng.randf()) * SCATTER_SPACING
			var lz := (iz + rng.randf()) * SCATTER_SPACING
			var biome_roll := rng.randf()
			var prop_roll := rng.randf()
			var yaw := rng.randf() * TAU
			var size_roll := rng.randf()
			var variant_roll := rng.randf()

			var x := base.x + lx
			var z := base.y + lz
			var weights := biome_weights(x, z)
			var prop := _pick_prop(_pick_biome(weights, biome_roll), prop_roll, x, z)
			var lake := lakes.near(self, x, z)
			if lake:
				var out := lake.edge(x, z)
				if out < 1.2:
					# Nothing grows in the water but reeds, in the shallows.
					var reedy := prop_roll < 0.75 and out > -2.6 and not lake.frozen and _clearings.get_noise_2d(x * 6.0, z * 6.0) > -0.12
					prop = Prop.REEDS if reedy else -1
			if prop < 0:
				continue
			var h := height_with(x, z, weights)
			if not prop in ROCKS and _flatness(x, z, h, weights) < 0.82:
				continue
			var size: Array = PROP_SIZE[prop]
			var s := lerpf(size[0], size[1], size_roll)
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s)
			var variant := mini(int(variant_roll * PropLibrary.variants(prop)), PropLibrary.variants(prop) - 1)
			placed.append([prop, Transform3D(basis, Vector3(lx, h - size[2] * s, lz)), variant])
	return placed


func _noise(offset: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = world_seed + offset
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	if octaves <= 1:
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	return noise


func _biome_height(biome: int, x: float, z: float) -> float:
	match biome:
		Biome.MEADOW:
			return 2.0 + _hills.get_noise_2d(x, z) * 9.0 + _bumps(x, z, 0.5)
		Biome.PINE_FOREST:
			return 4.0 + _hills.get_noise_2d(x, z) * 14.0 + _bumps(x, z, 0.9)
		Biome.AUTUMN_WOODS:
			return 3.0 + _hills.get_noise_2d(x * 1.3, z * 1.3) * 11.0 + _bumps(x, z, 0.7)
		Biome.DESERT:
			# Long dunes, and the odd butte: a broad bench with a narrower cap
			# stepped above it, both edged by steep cliffs.
			var dunes := (_dunes.get_noise_2d(x * 0.6, z) + 1.0) * 0.5
			var m := _mesas.get_noise_2d(x, z)
			var butte := smoothstep(0.36, 0.42, m) * 9.0 + smoothstep(0.47, 0.51, m) * 9.0
			var rim := smoothstep(0.36, 0.4, m) * _detail.get_noise_2d(x, z) * 0.7
			return -1.0 + dunes * 5.0 + _hills.get_noise_2d(x, z) * 4.0 + butte + rim
		Biome.ALPINE:
			# A steep power of the ridges keeps valleys drivable and makes peaks
			# sharp; on high ground, smaller ridged crags break up the crests.
			var ridge := (_ridges.get_noise_2d(x, z) + 1.0) * 0.5
			var crag := (_crags.get_noise_2d(x, z) + 1.0) * 0.5
			var peaks := pow(ridge, 2.2) * 60.0 + crag * crag * 9.0 * smoothstep(0.4, 0.85, ridge)
			return 10.0 + peaks + _hills.get_noise_2d(x, z) * 7.0 + _bumps(x, z, 1.2)
	return 0.0


## Small bumps to crawl over; some areas are smooth, others rough.
func _bumps(x: float, z: float, amount: float) -> float:
	var rough := clampf(_roughness.get_noise_2d(x, z) * 2.0 + 0.5, 0.0, 1.0)
	return _detail.get_noise_2d(x, z) * amount * (0.3 + 0.7 * rough)


func _biome_ground(biome: int, flatness: float, height: float) -> Color:
	var palette: Array = GROUND[biome]
	var color: Color
	if flatness > 0.9:
		color = palette[0]
	elif flatness > 0.75:
		color = palette[0].lerp(palette[1], inverse_lerp(0.9, 0.75, flatness))
	else:
		color = palette[1].lerp(palette[2], clampf(inverse_lerp(0.75, 0.55, flatness), 0.0, 1.0))
	return color


func _pick_biome(weights: PackedFloat32Array, roll: float) -> int:
	var total := 0.0
	for i in BIOME_COUNT:
		total += weights[i]
		if roll <= total:
			return i
	return BIOME_COUNT - 1


func _pick_prop(biome: int, roll: float, x: float, z: float) -> int:
	# Trees thin out in clearings, so forests have open spaces to drive through.
	var clearing := smoothstep(-0.25, 0.25, _clearings.get_noise_2d(x, z))
	var total := 0.0
	for entry in FLORA[biome]:
		var chance: float = entry[1]
		if entry[0] in TREES:
			chance *= clearing
		total += chance
		if roll < total:
			return entry[0]
	return -1


## Smooth noise (-1..1) for small natural variations, like how much grass
## grows down the middle of a track.
func variation(x: float, z: float) -> float:
	return _patches.get_noise_2d(x, z)


## 1 on flat ground, falling toward 0 as the ground steepens.
func flatness_at(x: float, z: float, h: float, weights: PackedFloat32Array) -> float:
	return _flatness(x, z, h, weights)


func _flatness(x: float, z: float, h: float, weights: PackedFloat32Array) -> float:
	var dx := height_with(x + 1.0, z, weights) - h
	var dz := height_with(x, z + 1.0, weights) - h
	return 1.0 / sqrt(1.0 + dx * dx + dz * dz)
