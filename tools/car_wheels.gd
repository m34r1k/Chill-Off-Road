extends "res://tools/car_shape.gd"
## Tires and rims, each its own mesh so any tire goes with any rim. They all
## share one size (0.42 m radius, 0.34 m wide), so they only change the look.
## The axle is the X axis and the outside of the wheel faces +X; wheels on the
## car's left turn round.

const RADIUS := 0.42
## The side of a tire, from the rim outwards, as (across, from the axle).
const BEAD := Vector2(0.155, 0.272)
const WALL := Vector2(0.176, 0.325)
const SHOULDER := Vector2(0.166, 0.378)
const TREAD := 0.135            ## Half-width of the tread.
const WELL := 0.055             ## How far in the back of the wheel sits, behind the spokes.
const RIM_FACETS := 24

## Raised lettering on the sidewall: strokes as [x0, y0, x1, y1] in a unit box.
const LETTERS := {
	"C": [[0.0, 0.0, 0.26, 1.0], [0.26, 0.78, 1.0, 1.0], [0.26, 0.0, 1.0, 0.22]],
	"H": [[0.0, 0.0, 0.26, 1.0], [0.74, 0.0, 1.0, 1.0], [0.26, 0.39, 0.74, 0.61]],
	"I": [[0.37, 0.0, 0.63, 1.0]],
	"L": [[0.0, 0.0, 0.26, 1.0], [0.26, 0.0, 0.95, 0.22]],
	"O": [[0.0, 0.0, 0.26, 1.0], [0.74, 0.0, 1.0, 1.0], [0.26, 0.78, 0.74, 1.0], [0.26, 0.0, 0.74, 0.22]],
	"F": [[0.0, 0.0, 0.26, 1.0], [0.26, 0.78, 1.0, 1.0], [0.26, 0.4, 0.85, 0.61]],
	"R": [[0.0, 0.0, 0.26, 1.0], [0.26, 0.78, 1.0, 1.0], [0.74, 0.58, 1.0, 0.78], [0.26, 0.37, 1.0, 0.58], [0.66, 0.0, 0.94, 0.37]],
	"A": [[0.0, 0.0, 0.26, 0.9], [0.74, 0.0, 1.0, 0.9], [0.1, 0.8, 0.9, 1.0], [0.26, 0.32, 0.74, 0.52]],
	"D": [[0.0, 0.0, 0.26, 1.0], [0.26, 0.78, 0.82, 1.0], [0.26, 0.0, 0.82, 0.22], [0.74, 0.14, 1.0, 0.86]],
	"-": [[0.15, 0.39, 0.85, 0.61]],
}


# --- Tires -------------------------------------------------------------------------

func build_tire(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	match kind:
		"all_terrain":
			_all_terrain(b)
		"mud":
			_mud(b)
		"road":
			_road(b)
		"bar":
			_bar(b)
		"sand":
			_sand(b)
	_write(b, "CHILL", 0.0)
	_write(b, "OFF-ROAD", PI)
	_revolve(b, "tire_line", [_wall_point(0.343, 0.002), _wall_point(0.331, 0.002)], {"road": 32, "sand": 28}.get(kind, 24))
	return b.commit(materials)


## Interlocking blocks, good on most ground: the standard tire.
func _all_terrain(b: MeshBuilder) -> void:
	_carcass(b, 0.4, 24)
	const P := 20
	var p := TAU / P
	for k in P:
		var a := k * p
		_block(b, -0.056, -0.005, a, p * 0.64, p * 0.16, 0.4)
		_block(b, 0.005, 0.056, a + p * 0.5, p * 0.64, p * 0.16, 0.4)
		_block(b, -0.109, -0.066, a + p * 0.3, p * 0.7, p * 0.1, 0.4)
		_block(b, 0.066, 0.109, a + p * 0.85, p * 0.7, p * 0.1, 0.4)
		var drop := 0.35 if k % 2 == 0 else 0.363
		_shoulder_lug(b, -1.0, a + p * 0.02, p * 0.6, drop)
		_shoulder_lug(b, 1.0, a + p * 0.62, p * 0.6, drop)


## Big open chevrons that run down over the shoulders.
func _mud(b: MeshBuilder) -> void:
	_carcass(b, 0.384, 24)
	const P := 12
	var p := TAU / P
	for k in P:
		var a := k * p
		_block(b, -0.112, 0.014, a, p * 0.4, p * 0.34, 0.384, 0.009)
		_block(b, -0.014, 0.112, a + p * 0.84, p * 0.4, -p * 0.34, 0.384, 0.009)
		_shoulder_lug(b, -1.0, a - p * 0.04, p * 0.42, 0.336)
		_shoulder_lug(b, 1.0, a + p * 0.46, p * 0.42, 0.336)
		# A short lug on the shoulder between the big ones.
		_shoulder_lug(b, -1.0, a + p * 0.54, p * 0.24, 0.358)
		_shoulder_lug(b, 1.0, a + p * 1.04, p * 0.24, 0.358)


## Smooth ribs with fine notched edges: quiet and tidy.
func _road(b: MeshBuilder) -> void:
	const P := 32
	_carcass(b, 0.407, P)
	for x in [-0.056, 0.0, 0.056]:
		_revolve(b, "rubber", [Vector2(x - 0.024, 0.405), Vector2(x - 0.021, RADIUS), Vector2(x + 0.021, RADIUS), Vector2(x + 0.024, 0.405)], P)
	var p := TAU / P
	for k in P:
		_block(b, -0.135, -0.088, k * p, p * 0.84, 0.0, 0.405, 0.003)
		_block(b, 0.088, 0.135, k * p, p * 0.84, 0.0, 0.405, 0.003)


## Straight bars set left and right by turns, like an old army truck's.
func _bar(b: MeshBuilder) -> void:
	_carcass(b, 0.39, 24)
	const P := 16
	var p := TAU / P
	for k in P:
		var a := k * p
		_block(b, -0.12, -0.007, a, p * 0.54, 0.0, 0.39, 0.007)
		_block(b, 0.007, 0.12, a + p * 0.5, p * 0.54, 0.0, 0.39, 0.007)
		_shoulder_lug(b, -1.0, a, p * 0.54, 0.346)
		_shoulder_lug(b, 1.0, a + p * 0.5, p * 0.54, 0.346)


## A smooth, round balloon with shallow scoops, made for dunes.
func _sand(b: MeshBuilder) -> void:
	_carcass(b, 0.403, 28)
	const P := 14
	var p := TAU / P
	for k in P:
		var a := k * p
		_block(b, -0.13, 0.002, a, p * 0.17, p * 0.42, 0.403, 0.004)
		_block(b, -0.002, 0.13, a + p * 0.42, p * 0.17, -p * 0.42, 0.403, 0.004)
	for x in [-0.142, 0.142]:
		_revolve(b, "rubber", [Vector2(x - 0.01, 0.38), Vector2(x - 0.005, 0.409), Vector2(x + 0.005, 0.409), Vector2(x + 0.01, 0.38)], 28)


## The tire under its tread: both sidewalls and the floor of the grooves.
func _carcass(b: MeshBuilder, groove: float, facets: int) -> void:
	_revolve(b, "rubber", [Vector2(-BEAD.x, BEAD.y), Vector2(-WALL.x, WALL.y), Vector2(-SHOULDER.x, SHOULDER.y),
			Vector2(-TREAD, groove), Vector2(TREAD, groove), SHOULDER, WALL, BEAD], facets)


## A tread block from x0 to x1, standing on the groove floor. `skew` shifts its
## x1 end round the tire; the top is drawn in so the edges catch the light.
func _block(b: MeshBuilder, x0: float, x1: float, a: float, span: float, skew: float, groove: float, draw_in := 0.005) -> void:
	var foot := []
	var top := []
	var da := draw_in / RADIUS
	for corner in [[x0, a, 1, 1], [x1, a + skew, -1, 1], [x1, a + skew + span, -1, -1], [x0, a + span, 1, -1]]:
		foot.append(_wp(corner[0], groove - 0.006, corner[1]))
		top.append(_wp(corner[0] + draw_in * corner[2], RADIUS, corner[1] + da * corner[3]))
	_loft(b, "rubber", [foot, top], false)


## A lug wrapped over the edge of the tread and down the side as far as `drop`.
func _shoulder_lug(b: MeshBuilder, side: float, a: float, span: float, drop: float) -> void:
	var end := _wall_point(drop, 0.0)
	var outline := [Vector2(0.118, 0.382), Vector2(0.118, RADIUS), Vector2(0.144, RADIUS - 0.003),
			Vector2(0.177, 0.383), end + Vector2(0.005, 0.004), end + Vector2(-0.006, 0.0)]
	var rings := []
	for at in [a, a + span]:
		var ring := []
		for p in outline:
			ring.append(_wp(p.x * side, p.y, at))
		rings.append(ring)
	_loft(b, "rubber", rings)


## Letters round the outer sidewall, centred on angle `middle`.
func _write(b: MeshBuilder, text: String, middle: float) -> void:
	const LOW := 0.285
	const HEIGHT := 0.032
	const WIDTH := 0.082        # of one letter, in radians
	const STEP := 0.108
	for i in text.length():
		# Seen from outside, letters run towards smaller angles.
		var left := middle + STEP * (text.length() - 1) * 0.5 - STEP * i + WIDTH * 0.5
		for stroke in LETTERS[text[i]]:
			var corners := []
			for c in [[0, 1], [2, 1], [2, 3], [0, 3]]:
				var p := _wall_point(LOW + HEIGHT * stroke[c[1]], 0.0035)
				corners.append(_wp(p.x, p.y, left - WIDTH * stroke[c[0]]))
			b.quad("tire_letters", corners[0], corners[1], corners[2], corners[3], Vector3.RIGHT)


## A point on the outer sidewall at a distance from the axle, lifted off it.
func _wall_point(r: float, lift: float) -> Vector2:
	var x := lerpf(BEAD.x, WALL.x, inverse_lerp(BEAD.y, WALL.y, r)) if r < WALL.y else lerpf(WALL.x, SHOULDER.x, inverse_lerp(WALL.y, SHOULDER.y, r))
	return Vector2(x + lift, r)


# --- Rims --------------------------------------------------------------------------

func build_rim(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new()
	match kind:
		"trail":
			_barrel(b, Vector2(0.118, 0.214))
			for k in 6:
				var a := TAU * k / 6.0
				_spoke(b, a, a, 0.05, 0.218, 0.033, 0.027, 0.134, 0.126, 0.009)
			_hub(b, 6, 0.136, 0.076, 6, 0.054)
		"steel":
			_barrel(b, Vector2(0.126, 0.216))
			_steel_disc(b)
			_hub(b, 8, 0.12, 0.07, 0, 0.0)
			_nuts(b, 6, 0.093, 0.112)
		"beadlock":
			_barrel(b, Vector2(0.132, 0.222))
			# The clamp ring that bolts down over the edge of the tire.
			_revolve(b, "metal", [Vector2(0.15, 0.297), Vector2(0.178, 0.289), Vector2(0.184, 0.278),
					Vector2(0.184, 0.24), Vector2(0.176, 0.229), Vector2(0.14, 0.226)], RIM_FACETS)
			_nuts(b, 16, 0.259, 0.184, 0.0095)
			for k in 5:
				var a := TAU * k / 5.0
				_spoke(b, a, a, 0.05, 0.226, 0.038, 0.058, 0.124, 0.136, 0.011)
			_hub(b, 10, 0.132, 0.08, 5, 0.056)
		"twin":
			_barrel(b, Vector2(0.126, 0.221))
			for k in 5:
				var a := TAU * k / 5.0
				for s in [-1.0, 1.0]:
					_spoke(b, a + 0.2 * s, a + 0.17 * s, 0.05, 0.225, 0.013, 0.0105, 0.142, 0.128, 0.006)
			_hub(b, 10, 0.143, 0.072, 5, 0.05)
		"turbine":
			_barrel(b, Vector2(0.124, 0.22))
			for k in 15:
				var a := TAU * k / 15.0
				_spoke(b, a, a + 0.3, 0.06, 0.224, 0.0085, 0.021, 0.134, 0.128, 0.0, 0.022)
			_hub(b, 15, 0.137, 0.08, 5, 0.054)
		"classic":
			# A deep polished lip with eight stubby spokes set well back.
			_barrel(b, Vector2(0.092, 0.226))
			for k in 8:
				var a := TAU * k / 8.0
				_spoke(b, a, a, 0.05, 0.23, 0.024, 0.017, 0.118, 0.1, 0.007)
			_hub(b, 8, 0.122, 0.074, 4, 0.052)
	return b.commit(materials)


## The lip, the dish and the dark well behind the spokes, with a brake disc.
func _barrel(b: MeshBuilder, dish: Vector2) -> void:
	_revolve(b, "rim", [Vector2(0.15, 0.287), Vector2(0.167, 0.28), Vector2(0.171, 0.27), Vector2(0.165, 0.259),
			dish, Vector2(WELL, dish.y - 0.004)], RIM_FACETS)
	_revolve(b, "trim", [Vector2(WELL, dish.y), Vector2(WELL, 0.0)], RIM_FACETS)
	_revolve(b, "metal", [Vector2(WELL, 0.17), Vector2(WELL + 0.012, 0.166), Vector2(WELL + 0.012, 0.09)], RIM_FACETS)
	# Open at the back, where the hub and brake go in (see tools/car_chassis.gd).
	_revolve(b, "trim", [Vector2(WELL - 0.005, 0.0), Vector2(WELL - 0.005, 0.234)], RIM_FACETS)
	_revolve(b, "rim", [Vector2(WELL - 0.005, 0.234), Vector2(-0.15, 0.246), Vector2(-0.164, 0.25), Vector2(-BEAD.x - 0.006, 0.285)], RIM_FACETS)


## A spoke from the hub to the dish with a soft ridge down its middle.
## Widths are half-widths; `twist` sets one edge further back, like a fan blade.
func _spoke(b: MeshBuilder, a0: float, a1: float, r0: float, r1: float, w0: float, w1: float,
		x0: float, x1: float, ridge: float, twist := 0.0) -> void:
	var front := []   # [edge, ridge, edge] at the hub, then at the dish
	var back := []
	for end in [[a0, r0, w0, x0], [a1, r1, w1, x1]]:
		var middle := _wp(0.0, end[1], end[0])
		var across := Vector3(0.0, -sin(end[0]), cos(end[0]))
		var x: float = end[3]
		front.append([middle - across * end[2] + Vector3(x - ridge, 0.0, 0.0), middle + Vector3(x - twist * 0.5, 0.0, 0.0),
				middle + across * end[2] + Vector3(x - ridge - twist, 0.0, 0.0)])
		back.append([middle - across * end[2] + Vector3(WELL, 0.0, 0.0), middle + across * end[2] + Vector3(WELL, 0.0, 0.0)])
	var out := Vector3(0.0, -sin(a0), cos(a0))
	b.quad("rim", front[0][0], front[0][1], front[1][1], front[1][0], Vector3.RIGHT)
	b.quad("rim", front[0][1], front[0][2], front[1][2], front[1][1], Vector3.RIGHT)
	b.quad("rim", front[0][0], back[0][0], back[1][0], front[1][0], -out)
	b.quad("rim", front[0][2], back[0][1], back[1][1], front[1][2], out)


## A pressed steel disc with eight slots round its edge.
func _steel_disc(b: MeshBuilder) -> void:
	var profile := [Vector2(0.116, 0.218), Vector2(0.13, 0.2), Vector2(0.134, 0.152), Vector2(0.112, 0.118), Vector2(0.112, 0.066)]
	for k in RIM_FACETS:
		var a0 := TAU * k / RIM_FACETS
		var a1 := TAU * (k + 1) / RIM_FACETS
		var mid := (a0 + a1) * 0.5
		for i in profile.size() - 1:
			var p: Vector2 = profile[i]
			var q: Vector2 = profile[i + 1]
			if i == 1 and k % 3 == 1:
				# A slot: its four walls, folded back into the wheel.
				var rim := [_wp(p.x, p.y, a0), _wp(p.x, p.y, a1), _wp(q.x, q.y, a1), _wp(q.x, q.y, a0)]
				var hole := _wp(p.x, (p.y + q.y) * 0.5, mid)
				for j in 4:
					var u: Vector3 = rim[j]
					var v: Vector3 = rim[(j + 1) % 4]
					var inward := hole - (u + v) * 0.5
					b.quad("rim", u, v, v - Vector3(0.028, 0.0, 0.0), u - Vector3(0.028, 0.0, 0.0), Vector3(0.0, inward.y, inward.z))
				continue
			var n := Vector2(p.y - q.y, q.x - p.x)
			b.quad("rim", _wp(p.x, p.y, a0), _wp(q.x, q.y, a0), _wp(q.x, q.y, a1), _wp(p.x, p.y, a1), Vector3(n.x, n.y * cos(mid), n.y * sin(mid)))


## The hub: a plate with its nuts and a raised centre cap.
func _hub(b: MeshBuilder, sides: int, x: float, r: float, nuts: int, nut_r: float) -> void:
	_revolve(b, "rim", [Vector2(WELL, r), Vector2(x - 0.004, r), Vector2(x, r - 0.005), Vector2(x, 0.034)], sides)
	_revolve(b, "metal", [Vector2(x - 0.002, 0.036), Vector2(x + 0.014, 0.032), Vector2(x + 0.02, 0.022), Vector2(x + 0.022, 0.0)], 8)
	if nuts > 0:
		_nuts(b, nuts, nut_r, x)


func _nuts(b: MeshBuilder, count: int, r: float, x: float, size := 0.0085) -> void:
	for k in count:
		var a := TAU * (k + 0.5) / count
		var centre := _wp(0.0, r, a)
		var rings := []
		for end in [[x - 0.003, size], [x + 0.008, size], [x + 0.011, size * 0.65]]:
			var ring := []
			for j in 6:
				ring.append(centre + _wp(end[0], end[1], a + TAU * j / 6.0))
			rings.append(ring)
		_loft(b, "metal", rings, false)


# --- Turning shapes ------------------------------------------------------------------

## A point on a wheel: `x` across it, `r` from the axle, at angle `a`.
func _wp(x: float, r: float, a: float) -> Vector3:
	return Vector3(x, r * cos(a), r * sin(a))


## Spins an outline of (across, from the axle) points round the axle. Its faces
## point to the left of the way the outline runs, seen with the axle level and
## +X to the right.
func _revolve(b: MeshBuilder, material: String, outline: Array, facets: int) -> void:
	for k in facets:
		var a0 := TAU * k / facets
		var a1 := TAU * (k + 1) / facets
		var mid := (a0 + a1) * 0.5
		for i in outline.size() - 1:
			var p: Vector2 = outline[i]
			var q: Vector2 = outline[i + 1]
			var n := Vector2(p.y - q.y, q.x - p.x)
			b.quad(material, _wp(p.x, p.y, a0), _wp(q.x, q.y, a0), _wp(q.x, q.y, a1), _wp(p.x, p.y, a1), Vector3(n.x, n.y * cos(mid), n.y * sin(mid)))
