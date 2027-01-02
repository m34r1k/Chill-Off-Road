class_name WorldPlan
extends RefCounted
## What makes one world different from every other: its seed, and how much of it each
## biome covers. Also what the player has done to it: where the car stands and which
## trees are down. Written to a small text file (.world) that can be kept or passed on.
##
## Files can come from anywhere, so they're plain JSON and everything in them is
## checked before it's used.

const EXTENSION := "world"
const EVEN: Array[int] = [20, 20, 20, 20, 20]
const MOST_SEED := 2000000000
const MOST_BYTES := 8 * 1024 * 1024
const MOST_FAR := 1.0e7                ## Nobody drives further out than this (m).

## The world being driven in, or about to be.
static var current: WorldPlan

var name := ""
var number := 1337                     ## The seed.
var shares: Array[int] = EVEN.duplicate()   ## Percent per biome, as in WorldGen.Biome. Adds up to 100.
var has_spot := false                  ## The car has been somewhere in it already.
var spot := Vector2.ZERO               ## Where (true world x and z)...
var yaw := 0.0                         ## ...and which way it was facing.
var fallen := {}                       ## See World.
var leaning := {}
var file := ""                         ## Where the player has saved it, if anywhere.


## A new world with these biomes, somewhere nobody has been.
static func make(mix: Array[int], seed_number := randi_range(1, 99999999)) -> WorldPlan:
	var plan := WorldPlan.new()
	plan.shares = mix.duplicate()
	plan.number = seed_number
	return plan


## The seed and the biomes as one short code, like 1337-20-20-20-20-20.
func code() -> String:
	return "%d-%s" % [number, "-".join(PackedStringArray(shares.map(func(share: int) -> String: return str(share))))]


## Makes sense of what the player typed or pasted: a whole code, a number, or any words
## (which always give the same number). Returns [seed, shares], with no shares unless
## they were in it.
static func read_code(text: String) -> Array:
	text = text.strip_edges()
	var parts := text.split("-")
	if parts.size() == WorldGen.BIOME_COUNT + 1 and Array(parts).all(func(part: String) -> bool: return part.is_valid_int()):
		var mix: Array[int] = []
		for part in parts.slice(1):
			mix.append(part.to_int())
		if _is_mix(mix):
			return [_seed_in(parts[0]), mix]
	return [_seed_in(text), []]


static func _seed_in(text: String) -> int:
	if text.is_valid_int() and text.length() < 16:
		return absi(text.to_int()) % MOST_SEED
	return hash(text) % 100000000


static func _is_mix(mix: Array) -> bool:
	return mix.size() == WorldGen.BIOME_COUNT and mix.all(func(share: int) -> bool: return share >= 0) \
			and mix.reduce(func(sum: int, share: int) -> int: return sum + share, 0) == 100


## The same land, whatever has been done to it?
func is_same_land(other: WorldPlan) -> bool:
	return other != null and number == other.number and shares == other.shares


## What to call it until the player thinks of something better.
func describe() -> String:
	var biggest := shares.find(shares.max())
	if shares[biggest] < 35:
		return "Mixed world"
	return WorldGen.BIOME_NAMES[biggest] + " world"


# --- Files ------------------------------------------------------------------------

## Next to the other settings, which tests keep somewhere else.
static func folder() -> String:
	return Settings.path.get_base_dir().path_join("worlds")


static func _last_path() -> String:
	return Settings.path.get_base_dir().path_join("last." + EXTENSION)


## Remembers where the player left off.
func remember() -> void:
	write(_last_path())


## The world to begin with: where the player left off last time, or else a new one.
## Without the main menu (for tests) it's always the same one.
static func first() -> WorldPlan:
	if StartMenu.stage == StartMenu.Stage.DRIVING:
		return WorldPlan.new()
	var plan := open(_last_path())
	if plan == null:
		return make(EVEN)
	for other in saved():
		if other.is_same_land(plan) and other.name == plan.name:
			plan.file = other.file
	return plan


## Every world the player has saved, by name.
static func saved() -> Array[WorldPlan]:
	var list: Array[WorldPlan] = []
	for entry in DirAccess.get_files_at(folder()) if DirAccess.dir_exists_absolute(folder()) else PackedStringArray():
		if entry.get_extension() == EXTENSION:
			var plan := open(folder().path_join(entry))
			if plan:
				plan.file = folder().path_join(entry)
				list.append(plan)
	list.sort_custom(func(a: WorldPlan, b: WorldPlan) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return list


## Saves it with the player's other worlds, under `title`. Saving it again replaces
## what was saved before.
func keep(title: String) -> bool:
	DirAccess.make_dir_recursive_absolute(folder())
	title = title.strip_edges().left(40)
	if title == "":
		title = describe()
	var base := title.validate_filename()
	var path := folder().path_join(base + "." + EXTENSION)
	var extra := 2
	while path != file and FileAccess.file_exists(path):
		path = folder().path_join("%s %d.%s" % [base, extra, EXTENSION])
		name = "%s %d" % [title, extra]
		extra += 1
	if extra == 2:
		name = title
	if not write(path):
		return false
	if file != "" and file != path:
		DirAccess.remove_absolute(file)
	file = path
	return true


func forget() -> void:
	if file != "":
		DirAccess.remove_absolute(file)
		file = ""


func write(path: String) -> bool:
	var biomes := {}
	for i in WorldGen.BIOME_COUNT:
		biomes[WorldGen.BIOME_NAMES[i]] = shares[i]
	var trees := []
	for key: Vector3i in fallen:
		trees.append([key.x, key.y, key.z, fallen[key][0], fallen[key][2]] + _numbers(fallen[key][1]))
	var leans := []
	for key: Vector3i in leaning:
		leans.append([key.x, key.y, key.z] + _numbers(leaning[key]))
	var data := {"game": "Chill Off-Road", "version": 1, "name": name, "seed": number, "biomes": biomes, "fallen": trees, "leaning": leans}
	if has_spot:
		data["car"] = [spot.x, spot.y, yaw]
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return false
	out.store_string(JSON.stringify(data, "", false, true))
	return out.get_error() == OK


## The world in a file, or null if that's not what it is.
static func open(path: String) -> WorldPlan:
	var file_in := FileAccess.open(path, FileAccess.READ)
	if file_in == null or file_in.get_length() > MOST_BYTES:
		return null
	var json := JSON.new()
	if json.parse(file_in.get_as_text()) != OK or not json.data is Dictionary:
		return null
	var data: Dictionary = json.data
	if not data.get("biomes") is Dictionary or not _are_numbers([data.get("seed")]):
		return null
	var mix: Array[int] = []
	for biome: String in WorldGen.BIOME_NAMES:
		var share: Variant = data.biomes.get(biome)
		if not _are_numbers([share]):
			return null
		mix.append(roundi(share))
	if not _is_mix(mix):
		return null
	var plan := make(mix, posmod(int(data.seed), MOST_SEED))
	plan.name = str(data.get("name", "")).left(40)
	var car: Variant = data.get("car")
	if car is Array and car.size() == 3 and _are_numbers(car) and absf(car[0]) < MOST_FAR and absf(car[1]) < MOST_FAR:
		plan.has_spot = true
		plan.spot = Vector2(car[0], car[1])
		plan.yaw = car[2]
	for row: Variant in _rows(data.get("fallen"), 17):
		var prop := int(row[3])
		if prop in WorldGen.TREES and row[4] >= 0 and row[4] < PropLibrary.variants(prop):
			plan.fallen[Vector3i(row[0], row[1], row[2])] = [prop, _transform(row.slice(5)), int(row[4])]
	for row: Variant in _rows(data.get("leaning"), 15):
		plan.leaning[Vector3i(row[0], row[1], row[2])] = _transform(row.slice(3))
	return plan


static func _rows(list: Variant, size: int) -> Array:
	if not list is Array:
		return []
	return list.filter(func(row: Variant) -> bool: return row is Array and row.size() == size and _are_numbers(row))


static func _are_numbers(list: Array) -> bool:
	return list.all(func(value: Variant) -> bool: return (value is float or value is int) and is_finite(value))


static func _numbers(t: Transform3D) -> Array:
	return [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z]


static func _transform(n: Array) -> Transform3D:
	return Transform3D(Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5]), Vector3(n[6], n[7], n[8]), Vector3(n[9], n[10], n[11]))
