class_name StartMenu
extends CanvasLayer
## The main menu: a title over the world, and the steps before driving off. First the
## world (how much of each biome, which seed, or one that was saved), then the car,
## which is picked and tuned in the same panel as the Esc menu (SettingsMenu).
##
## The game is paused behind it. Another world means another scene, which Main puts in
## place of this one; `stage` says where in the menu that one carries on.

signal world_picked(plan: WorldPlan, stage: Stage)
signal drive_off

enum Stage { TITLE, GARAGE, DRIVING }

@export var menu_path: NodePath
@export var camera_path: NodePath
@export var hud_path: NodePath
@export var atmosphere_path: NodePath
@export var world_path: NodePath

const LAYER := 25                      ## Over the cover that hides a world that's still loading.
const TEXT := SettingsMenu.TEXT
const ACCENT := SettingsMenu.ACCENT
const MARGIN := SettingsMenu.MARGIN
const PANEL_WIDTH := SettingsMenu.PANEL_WIDTH
const KEY_STEP := 5                    ## Percent per press with keys or a controller.
## How each biome is shown in the mix.
const COLORS := [Color(0.55, 0.69, 0.36), Color(0.27, 0.44, 0.29), Color(0.82, 0.5, 0.24), Color(0.87, 0.71, 0.48), Color(0.8, 0.85, 0.91)]
## Mixes to start from, in the order of WorldGen.Biome.
const MIXES := {
	"Even": [20, 20, 20, 20, 20],
	"Woods": [15, 45, 40, 0, 0],
	"Dunes": [10, 0, 5, 80, 5],
	"Winter": [0, 30, 0, 0, 70],
}

static var stage := Stage.TITLE

var _menu: SettingsMenu
var _camera: OrbitCamera
var _root: Control
var _title: Control
var _go: Button
var _options: Button
var _worlds: Control                   # The world page.
var _next: Button
var _preview: WorldPreview
var _caption: Label
var _bar: Control
var _sliders: Array[HSlider] = []
var _percents: Array[Label] = []
var _mix_buttons: Array[Button] = []
var _seed: LineEdit
var _list: VBoxContainer
var _delete: Button
var _trouble: Label
var _files: FileDialog
var _plan: WorldPlan                   # The world picked so far.
var _before: Array[float] = []         # The mix when the slider that's moving was first touched...
var _moving := -1                      # ...and which one that is.
var _standing := false                 # The car is down and the game paused.
var _wait := 0.0                       # Until the preview is painted again.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = LAYER
	visible = is_active()
	set_process(is_active())
	if not is_active():
		return
	_menu = get_node(menu_path)
	_camera = get_node(camera_path)
	_menu.finished.connect(_on_menu_finished)
	(get_node(hud_path) as Hud).visible = false
	_build()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_plan = WorldPlan.current
	if stage == Stage.GARAGE:
		_open_garage()
	else:
		_show_title()
		_camera.open_scenic(0.0, (get_node(atmosphere_path) as Atmosphere).darkness())


func is_active() -> bool:
	return stage != Stage.DRIVING


## The car is standing on its wheels: nothing needs to move any more.
func freeze() -> void:
	if is_active():
		get_tree().paused = true
	_standing = true


func _unhandled_input(event: InputEvent) -> void:
	if is_active() and _worlds.is_visible_in_tree() and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("menu")):
		get_viewport().set_input_as_handled()
		if event is InputEventJoypadButton and event.is_action_pressed("menu"): # Start goes on, B goes back
			if not _next.disabled:
				_pick_world()
		else:
			_show_title()


func _process(delta: float) -> void:
	if not _worlds.is_visible_in_tree():
		return
	_place_preview()
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_preview.show_plan(_plan)


# --- Steps --------------------------------------------------------------------------

func _show_title(focus: Button = _go) -> void:
	_root.visible = true
	_title.visible = true
	_worlds.visible = false
	_aim(0.3)
	focus.grab_focus()


func _show_worlds() -> void:
	_root.visible = true
	_title.visible = false
	_worlds.visible = true
	_aim(0.35)
	_trouble.visible = false
	_list_worlds()
	_sync()
	_place_preview()
	_preview.show_plan(_plan)
	_next.grab_focus()


## Turns the camera to the land, with the car this far right of the middle.
func _aim(aside: float) -> void:
	_camera.scenic = true
	_camera.show_car(true, aside, (get_node(atmosphere_path) as Atmosphere).darkness())


func _open_settings() -> void:
	_root.visible = false
	_menu.open_for(SettingsMenu.Use.OPTIONS)


func _pick_world() -> void:
	if _plan == WorldPlan.current:
		_open_garage() # it's right behind the menu
		return
	_next.disabled = true
	world_picked.emit(_plan, Stage.GARAGE)


func _open_garage() -> void:
	_root.visible = false
	_camera.scenic = false
	_menu.open_for(SettingsMenu.Use.GARAGE)


func _on_menu_finished(go: bool) -> void:
	if go:
		while not _standing:
			await get_tree().process_frame
		stage = Stage.DRIVING
		visible = false
		set_process(false)
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		drive_off.emit()
	elif _camera.scenic:
		_show_title(_options)
	else:
		_show_worlds()


# --- The world ------------------------------------------------------------------------

## Another world than any that's listed: these biomes, this seed.
func _plan_new(mix: Array[int], number: int) -> void:
	_plan = WorldPlan.make(mix, number)
	_trouble.visible = false
	_sync()
	_wait = 0.15


func _sync() -> void:
	for i in _sliders.size():
		_sliders[i].set_value_no_signal(_plan.shares[i])
		_percents[i].text = "%d%%" % _plan.shares[i]
	_bar.queue_redraw()
	if not _seed.has_focus():
		_seed.text = str(_plan.number)
	for i in _mix_buttons.size():
		_mix_buttons[i].set_pressed_no_signal(MIXES.values()[i] == _plan.shares)
	for card in _list.get_children():
		if card.has_meta("plan"):
			(card as Button).set_pressed_no_signal(card.get_meta("plan") == _plan)
	_delete.visible = _plan.file != "" and _plan != WorldPlan.current
	_caption.text = "%s across. The dot is where you %s." % [Settings.distance_text(WorldPreview.ACROSS), "left off" if _plan.has_spot else "start"]


## One biome gets `share` percent, and the others make room for it, or share out what's
## left, keeping to how they compared with each other.
func _set_share(biome: int, share: int) -> void:
	if _moving != biome:
		_moving = biome
		_before.assign(_plan.shares)
	_plan_new(spread(_before, biome, share), _plan.number)


static func spread(before: Array[float], biome: int, share: int) -> Array[int]:
	var others := 0.0
	for i in before.size():
		if i != biome:
			others += before[i]
	var mix: Array[int] = []
	var exact: Array[float] = []
	var left := 100
	for i in before.size():
		var part := float(share)
		if i != biome:
			part = (100 - share) * (before[i] / others if others > 0.0 else 1.0 / (before.size() - 1))
		exact.append(part)
		mix.append(floori(part))
		left -= mix[i]
	# Rounding down leaves a few percent over: they go to whoever lost the most.
	while left > 0:
		var most := -1
		for i in mix.size():
			if i != biome and (most < 0 or exact[i] - mix[i] > exact[most] - mix[most]):
				most = i
		mix[most] += 1
		left -= 1
	return mix


func _read_seed(text: String) -> void:
	if text.strip_edges() == "" or text == str(_plan.number):
		_seed.text = str(_plan.number)
		return
	var read := WorldPlan.read_code(text)
	var mix: Array[int] = _plan.shares.duplicate()
	if not read[1].is_empty():
		mix.assign(read[1])
	_moving = -1
	_plan_new(mix, read[0])
	_seed.text = str(_plan.number)


func _list_worlds() -> void:
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	if WorldPlan.current.has_spot:
		_add_world(WorldPlan.current, "Where you left off")
	for plan in WorldPlan.saved():
		_add_world(plan, plan.name if plan.name else plan.describe())
	if _list.get_child_count() == 0:
		SettingsMenu.add_line(_list, "None yet. While you drive, press Esc / Start and save the world from there.", 15, Color(TEXT, 0.62))


func _add_world(plan: WorldPlan, title: String) -> void:
	var card := Button.new()
	card.toggle_mode = true
	card.custom_minimum_size.y = 52.0
	card.set_meta("plan", plan)
	_list.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	SettingsMenu.add_line(row, title, 17, TEXT)
	(row.get_child(0) as Label).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(170.0, 10.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.draw.connect(func() -> void: _draw_mix(bar, plan.shares))
	row.add_child(bar)
	SettingsMenu.fill_card(card, row)
	card.pressed.connect(func() -> void:
		_moving = -1
		_plan = plan
		_sync()
		_preview.show_plan(plan))


func _delete_world() -> void:
	_plan.forget()
	_plan = WorldPlan.current
	_list_worlds()
	_sync()
	_preview.show_plan(_plan)
	_next.grab_focus()


func _open_file(path: String) -> void:
	var plan := WorldPlan.open(path)
	_trouble.visible = plan == null
	if plan == null:
		_trouble.text = "%s isn't a world from this game, or it's damaged." % path.get_file()
		return
	_moving = -1
	_plan = plan
	_add_world(plan, plan.name if plan.name else plan.describe())
	_sync()
	_preview.show_plan(plan)


func _draw_mix(bar: Control, mix: Array[int]) -> void:
	var x := 0.0
	var round := StyleBoxFlat.new()
	round.set_corner_radius_all(int(bar.size.y * 0.5))
	round.bg_color = Color(1, 1, 1, 0.1)
	bar.draw_style_box(round, Rect2(Vector2.ZERO, bar.size))
	var last := 0
	for i in mix.size():
		if mix[i] > 0:
			last = i
	for i in mix.size():
		if mix[i] == 0:
			continue
		var width := bar.size.x * mix[i] * 0.01
		var piece := StyleBoxFlat.new()
		piece.bg_color = COLORS[i]
		if x == 0.0:
			piece.corner_radius_top_left = int(bar.size.y * 0.5)
			piece.corner_radius_bottom_left = int(bar.size.y * 0.5)
		if i == last:
			piece.corner_radius_top_right = int(bar.size.y * 0.5)
			piece.corner_radius_bottom_right = int(bar.size.y * 0.5)
		bar.draw_style_box(piece, Rect2(x, 0.0, width, bar.size.y))
		x += width


# --- Look ---------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = SettingsMenu.make_theme()
	add_child(_root)
	_build_title()
	_build_worlds()


func _build_title() -> void:
	_title = Control.new()
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_title)
	# Darker on the left, so the words stand out from any sky.
	var shade := TextureRect.new()
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.set_color(0, Color(0.05, 0.07, 0.09, 0.78))
	fade.gradient.set_color(1, Color(0.05, 0.07, 0.09, 0.0))
	shade.texture = fade
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.anchor_right = 0.62
	_title.add_child(shade)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.offset_left = 96.0
	_title.add_child(box)
	SettingsMenu.add_line(box, "Chill Off-Road", 68, TEXT)
	SettingsMenu.add_line(box, "No timers, no scores. Just drive.", 19, Color(TEXT, 0.72))
	for label in box.get_children():
		(label as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	var gap := Control.new()
	gap.custom_minimum_size.y = 26.0
	box.add_child(gap)
	_go = _title_button(box, "Go Drive", _show_worlds)
	_go.theme_type_variation = "AccentButton"
	_options = _title_button(box, "Settings", _open_settings)
	_title_button(box, "Quit", func() -> void: get_tree().quit())

	var version := Label.new()
	version.text = "Version %s" % ProjectSettings.get_setting("application/config/version")
	version.add_theme_font_size_override("font_size", 14)
	version.add_theme_color_override("font_color", Color(TEXT, 0.45))
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 28)
	version.offset_left = 96.0
	_title.add_child(version)


func _title_button(box: Control, text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(300.0, 54.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_size_override("font_size", 21)
	button.pressed.connect(pressed)
	box.add_child(button)
	return button


func _build_worlds() -> void:
	_worlds = Control.new()
	_worlds.set_anchors_preset(Control.PRESET_FULL_RECT)
	_worlds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_worlds.visible = false
	_root.add_child(_worlds)
	_preview = WorldPreview.new()
	_worlds.add_child(_preview)
	_caption = Label.new()
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_caption.add_theme_constant_override("shadow_offset_y", 1)
	_worlds.add_child(_caption)

	var panel := PanelContainer.new()
	_worlds.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = MARGIN
	panel.offset_top = MARGIN
	panel.offset_bottom = -MARGIN
	panel.offset_right = MARGIN + PANEL_WIDTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	# Room on the right so the scroll bar never covers a control.
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override("margin_right", 18)
	inset.add_theme_constant_override("margin_left", 10)
	inset.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(inset)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	inset.add_child(page)

	_section(page, "Biomes")
	_bar = Control.new()
	_bar.custom_minimum_size.y = 16.0
	_bar.draw.connect(func() -> void: _draw_mix(_bar, _plan.shares))
	page.add_child(_bar)
	for i in WorldGen.BIOME_COUNT:
		_add_biome(page, i)
	var mixes := HBoxContainer.new()
	mixes.add_theme_constant_override("separation", 6)
	page.add_child(mixes)
	for mix_name: String in MIXES:
		var button := Button.new()
		button.text = mix_name
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void:
			var mix: Array[int] = []
			mix.assign(MIXES[mix_name])
			_moving = -1
			_plan_new(mix, _plan.number))
		mixes.add_child(button)
		_mix_buttons.append(button)

	_section(page, "Seed")
	var seeds := HBoxContainer.new()
	seeds.add_theme_constant_override("separation", 8)
	page.add_child(seeds)
	_seed = LineEdit.new()
	_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed.placeholder_text = "A number, any words, or a code from a friend"
	_seed.max_length = 60
	_seed.select_all_on_focus = true
	_seed.text_submitted.connect(_read_seed)
	_seed.focus_exited.connect(func() -> void: _read_seed(_seed.text))
	seeds.add_child(_seed)
	var another := Button.new()
	another.text = "New seed"
	another.pressed.connect(func() -> void: _plan_new(_plan.shares, WorldPlan.make(_plan.shares).number))
	seeds.add_child(another)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	heading.custom_minimum_size.y = 44.0
	page.add_child(heading)
	_section(heading, "Your worlds")
	heading.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_delete = Button.new()
	_delete.text = "Delete"
	_delete.pressed.connect(_delete_world)
	heading.add_child(_delete)
	var browse := Button.new()
	browse.text = "Open a file…"
	browse.pressed.connect(func() -> void:
		_files.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
		_files.popup_centered_ratio(0.6))
	heading.add_child(browse)
	_trouble = Label.new()
	_trouble.add_theme_color_override("font_color", Hud.HOT.lightened(0.25))
	_trouble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trouble.visible = false
	page.add_child(_trouble)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	page.add_child(_list)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	box.add_child(footer)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size.x = 130.0
	back.pressed.connect(_show_title)
	footer.add_child(back)
	_next = Button.new()
	_next.text = "Next: your car"
	_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next.theme_type_variation = "AccentButton"
	_next.pressed.connect(_pick_world)
	footer.add_child(_next)

	_files = FileDialog.new()
	_files.use_native_dialog = true
	_files.access = FileDialog.ACCESS_FILESYSTEM
	_files.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_files.filters = PackedStringArray(["*.%s;Chill Off-Road world" % WorldPlan.EXTENSION])
	_files.file_selected.connect(_open_file)
	add_child(_files)


func _section(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "SectionLabel"
	parent.add_child(label)


func _add_biome(box: Control, biome: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var dot := Control.new()
	dot.custom_minimum_size.x = 16.0
	dot.draw.connect(func() -> void: dot.draw_circle(dot.size * 0.5, 7.0, COLORS[biome], true, -1.0, true))
	row.add_child(dot)
	var label := Label.new()
	label.text = WorldGen.BIOME_NAMES[biome]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var percent := Label.new()
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	percent.custom_minimum_size.x = 56.0
	percent.add_theme_color_override("font_color", ACCENT)
	row.add_child(percent)
	_percents.append(percent)
	var slider := SettingsMenu.make_slider(0.0, 100.0, 1.0)
	slider.value_changed.connect(func(value: float) -> void: _set_share(biome, roundi(value)))
	slider.gui_input.connect(func(event: InputEvent) -> void:
		var by := int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true))
		if by != 0:
			slider.accept_event()
			_set_share(biome, clampi(snappedi(_plan.shares[biome] + by * KEY_STEP, KEY_STEP), 0, 100)))
	row.add_child(slider)
	_sliders.append(slider)


## In the middle of what the panel leaves free, if there's room for it.
func _place_preview() -> void:
	var left := MARGIN * 2.0 + PANEL_WIDTH
	var room := Vector2(_worlds.size.x - left - MARGIN, _worlds.size.y - MARGIN * 2.0 - 40.0)
	var across := minf(minf(room.x, room.y) * 0.9, 760.0)
	_preview.visible = across > 160.0
	_caption.visible = across > 300.0
	_preview.size = Vector2.ONE * across
	_preview.position = Vector2(left + (room.x - across) * 0.5, MARGIN + (room.y - across) * 0.5)
	_caption.size.x = room.x
	_caption.position = Vector2(left, _preview.position.y + across + 12.0)
