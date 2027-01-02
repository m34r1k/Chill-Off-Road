class_name WorldPreview
extends Control
## A round map of a world that hasn't been built yet, for the main menu: what the land
## round the starting point would look like with this seed and these biomes. It's
## painted on background threads, roughly first and then properly.

const ACROSS := 8000.0             ## How much land it shows (m).
const PASSES := [72, 300]          ## Pixels across, for each time it's painted.

var _plan: WorldPlan
var _job: Job
var _task := -1
var _rows := -1                    # The same for a group of rows.
var _pass := 0
var _texture: ImageTexture
var _mask: Control
var _land: Control
var _frame: Control


## One painting of one world. Shared with the worker threads.
class Job:
	var plan: WorldPlan
	var gen: WorldGen
	var middle := Vector2.ZERO
	var dropped := false           ## Nobody's waiting for it any more.
	var size := 0
	var bytes := PackedByteArray()
	var _mutex := Mutex.new()

	func prepare() -> void:
		gen = WorldGen.new(plan.number, plan.shares)
		middle = plan.spot
		if not plan.has_spot and not dropped:
			var start := gen.find_spawn()
			middle = Vector2(start.x, start.z)

	func begin(pixels: int) -> void:
		size = pixels
		bytes = PackedByteArray()
		bytes.resize(size * size * 3)

	func paint_row(j: int) -> void:
		if dropped:
			return
		var step := WorldPreview.ACROSS / size
		var weights := []
		var heights: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
		for down in 2:
			for i in size + 1:
				var x := middle.x + (i + 0.5 - size * 0.5) * step
				var z := middle.y + (j + down + 0.5 - size * 0.5) * step
				var w := gen.biome_weights(x, z)
				if down == 0:
					weights.append(w)
				heights[down].append(gen.land_with(x, z, w))
		var row := PackedByteArray()
		for i in size:
			var h := heights[0][i]
			var slope := Vector2(heights[0][i + 1] - h, heights[1][i] - h) / step
			var flatness := 1.0 / sqrt(1.0 + slope.length_squared())
			# From this far up single ridges are only noise, so steepness and the snow line count for less.
			var color := gen.ground_color(weights[i], lerpf(1.0, flatness, 0.4), h)
			var snow := minf(weights[i][WorldGen.Biome.ALPINE] * 1.25, 1.0) * clampf(0.6 + (h - WorldGen.SNOW_LINE) / 50.0, 0.45, 1.0)
			color = color.lerp(WorldGen.SNOW, snow)
			# Lit from the north-west, like the map.
			color *= clampf(1.0 + (slope.x + slope.y) * 0.5, 0.78, 1.14)
			for channel: float in [color.r, color.g, color.b]:
				row.append(clampi(int(channel * 255.0), 0, 255))
		_mutex.lock()
		for i in row.size():
			bytes[j * size * 3 + i] = row[i]
		_mutex.unlock()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask = _layer(self)
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_mask.draw.connect(func() -> void: _mask.draw_circle(size * 0.5, size.x * 0.5, Color.WHITE, true, -1.0, true))
	_land = _layer(_mask)
	_land.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_land.draw.connect(func() -> void:
		_land.draw_rect(Rect2(Vector2.ZERO, size), MapView.BACKGROUND)
		if _texture:
			_land.draw_texture_rect(_texture, Rect2(Vector2.ZERO, size), false))
	_frame = _layer(self)
	_frame.draw.connect(_draw_frame)


func _layer(parent: Control) -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(layer)
	return layer


## Paints this world. Whatever was being painted before is dropped.
func show_plan(plan: WorldPlan) -> void:
	_plan = plan
	if _job:
		_job.dropped = true


func _exit_tree() -> void:
	if _job:
		_job.dropped = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	if _rows >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_rows)
	_task = -1
	_rows = -1


func _process(_delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_pass = 0
		_paint()
	elif _rows >= 0:
		if not WorkerThreadPool.is_group_task_completed(_rows):
			return
		WorkerThreadPool.wait_for_group_task_completion(_rows)
		_rows = -1
		if not _job.dropped:
			_texture = ImageTexture.create_from_image(Image.create_from_data(_job.size, _job.size, false, Image.FORMAT_RGB8, _job.bytes))
			_land.queue_redraw()
			_pass += 1
			_paint()
	if _task < 0 and _rows < 0 and _plan:
		_job = Job.new()
		_job.plan = _plan
		_plan = null
		_task = WorkerThreadPool.add_task(_job.prepare, false, "world preview")


func _paint() -> void:
	if _job.dropped or _pass >= PASSES.size():
		return
	_job.begin(PASSES[_pass])
	_rows = WorkerThreadPool.add_group_task(_job.paint_row, _job.size, -1, false, "world preview")


## True once it shows the world it was last asked for.
func is_done() -> bool:
	return _plan == null and _task < 0 and _rows < 0


func _draw_frame() -> void:
	var middle := size * 0.5
	var radius := size.x * 0.5
	_frame.draw_arc(middle, radius - 2.0, 0.0, TAU, 128, Color(MapView.BACKGROUND, 0.9), 6.0, true)
	_frame.draw_arc(middle, radius - 6.0, 0.0, TAU, 128, Color(MapView.INK, 0.35), 1.5, true)
	# Where you start.
	_frame.draw_circle(middle, 9.0, Color(MapView.BACKGROUND, 0.85), true, -1.0, true)
	_frame.draw_circle(middle, 6.0, Settings.accent(), true, -1.0, true)
