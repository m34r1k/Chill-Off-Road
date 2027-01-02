class_name SettingsMenu
extends CanvasLayer
## The Esc / Start menu: a side panel with a tab for the world and its sky, which car to drive, tuning it, general
## settings, what's on screen, the controls, and debug numbers. Works with mouse, keyboard
## or controller (Q / E or LB / RB switch tabs). The world pauses behind it, but
## the sky and the on-screen pieces keep updating so every change shows at once.
##
## The main menu (StartMenu) uses the same panel with fewer tabs, for the settings and
## for picking a car before driving off.

signal leave_requested           ## Back to the main menu.
signal finished(go: bool)        ## Done here, when opened from the main menu. `go`: drive off.

enum Use { DRIVING, OPTIONS, GARAGE }

@export var atmosphere_path: NodePath
@export var hud_path: NodePath
@export var camera_path: NodePath

const TABS := ["World", "Cars", "Tuning", "General", "Interface", "Controls", "Debug"]
const TUNING_PAGES := ["Engine", "Gearbox", "Wheels", "Body", "Paint", "Interior"]
## The tabs there are for each use.
const TABS_FOR := [[0, 1, 2, 3, 4, 5, 6], [0, 3, 4, 5], [1, 2]]
const PANEL_WIDTH := 600.0
const CONTROL_WIDTH := 290.0
const ACCENT := MapView.ACCENT
const TEXT := Color(0.95, 0.94, 0.9)
const MARGIN := 28.0        ## Between the panel and the edges of the screen.

const STEERING_NOTES := [
	"Steers as far as makes sense for the speed.",
	"Two and a half turns from one end to the other, at any speed. Hold to keep turning, let go and it straightens out while the car rolls.",
]
const BINDINGS := [
	["Drive, brake and reverse", "W / S", "RT / LT"],
	["Steer", "A / D", "Left stick"],
	["Handbrake", "Space", "A"],
	["Shift up and down (manual)", "E / Q", "RB / LB"],
	["Low range (when nearly stopped)", "F", "X"],
	["Front locker, rear locker", "1, 2", "D-pad left, right"],
	["Engine: press for off, hold to start", "V", "Hold left stick"],
	["Winch: hook on (hold to choose), unhook", "T", "B"],
	["Winch: reel in, let out", "G, H", "D-pad up, down"],
	["Repair car, set it upright", "R", "Y"],
	["Look around", "Mouse", "Right stick"],
	["Zoom", "Mouse wheel", "D-pad up, down"],
	["Sit inside, or get out", "C", "Press right stick"],
	["Turn the car (Tuning tab)", "Drag it", "Right stick"],
	["Map and fast travel", "M", "Back"],
	["Menu", "Esc", "Start"],
	["Switch tab", "Q / E", "LB / RB"],
]

var _atmosphere: Atmosphere
var _hud: Hud
var _camera: OrbitCamera
var _panel: PanelContainer
var _scroll: ScrollContainer
var _tab_buttons: Array[Button] = []
var _pages: Array[VBoxContainer] = []
var _tab := 0
var _use := Use.DRIVING
var _this_world: VBoxContainer       # The part of the World tab about the land.
var _name: LineEdit
var _said := ""                      # How saving the world went.
var _files: FileDialog
var _close: Button
var _leave: Button
var _time_label: Label
var _time_slider: HSlider
var _debug_grid: GridContainer
var _quit: Button
var _car_cards := {}                 # Car -> its button on the Cars tab.
var _presets: VBoxContainer          # Unfolds under a car once it has been clicked.
var _preset_grid: GridContainer
var _save_setup: Button
var _forget_setup: Button
var _tuning_page := 0
var _bench := Drivetrain.new()       # A copy of the engine and gearbox to take figures from.
var _graph: Control
var _notes: Array[Callable] = []     # Each puts one line of explanation in step.
var _refresh: Array[Callable] = []   # Each puts one control in step with its setting.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_atmosphere = get_node(atmosphere_path)
	_hud = get_node(hud_path)
	_camera = get_node(camera_path)
	_hud.arranging_finished.connect(_on_arranged)
	_build()
	_panel.visible = false
	add_to_group("settings")


func is_open() -> bool:
	return _panel.visible or _hud.arranging


func _unhandled_input(event: InputEvent) -> void:
	if StartMenu.stage != StartMenu.Stage.DRIVING and not _panel.visible:
		return
	if event.is_action_pressed("menu") or (_panel.visible and event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		# In the garage, Start on a controller means what it says. B goes back.
		if _use == Use.GARAGE and event is InputEventJoypadButton and event.is_action_pressed("menu"):
			_finish(true)
		else:
			_back()
	elif _panel.visible and event.is_action_pressed("tab_next"):
		get_viewport().set_input_as_handled()
		_step_tab(1)
	elif _panel.visible and event.is_action_pressed("tab_previous"):
		get_viewport().set_input_as_handled()
		_step_tab(-1)


func _process(delta: float) -> void:
	if not _panel.visible:
		return
	# The right stick scrolls long tabs.
	var scroll := Input.get_axis("cam_up", "cam_down")
	if scroll != 0.0:
		_scroll.scroll_vertical += roundi(scroll * 900.0 * delta)
	if _atmosphere.flow:
		_time_slider.set_value_no_signal(_atmosphere.time_of_day)
	_time_label.text = Settings.clock_text(_atmosphere.time_of_day)
	if TABS[_tab] == "Debug":
		_update_debug()


func _step_tab(by: int) -> void:
	var tabs: Array = TABS_FOR[_use]
	_show_tab(tabs[posmod(tabs.find(_tab) + by, tabs.size())])


## Opens the panel from the main menu, which has the game paused already.
func open_for(use: Use) -> void:
	_use = use
	layer = StartMenu.LAYER
	_panel.visible = true
	_sync()
	_show_tab(TABS.find("General" if use == Use.OPTIONS else "Cars"))


func _back() -> void:
	if _use == Use.DRIVING:
		toggle()
	else:
		_finish(false)


func _finish(go: bool) -> void:
	_panel.visible = false
	if _use == Use.GARAGE:
		_show_car(false)
	_hud.visible = go
	_save()
	_use = Use.DRIVING
	layer = 10
	finished.emit(go)


func toggle() -> void:
	var opening := not _panel.visible
	_panel.visible = opening
	get_tree().paused = opening
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if opening else Input.MOUSE_MODE_CAPTURED
	if opening:
		_sync()
		_show_tab(_tab)
	else:
		_show_car(false)
		_save()


func _save() -> void:
	_atmosphere.save_settings()
	Settings.save()
	_drive().remember()


## The scene this is all in.
func _drive() -> Node:
	return get_parent()


func _plan() -> WorldPlan:
	return WorldPlan.current


func _sync() -> void:
	for refresh in _refresh:
		refresh.call()
	apply_settings()
	_quit.text = "Quit game"
	_said = ""
	for i in _tab_buttons.size():
		_tab_buttons[i].visible = i in TABS_FOR[_use]
	_tab_buttons[0].text = TABS[0] if _use == Use.DRIVING else "Sky"
	_this_world.visible = _use == Use.DRIVING
	_close.text = ["Back to driving", "Back", "Drive"][_use]
	_leave.text = "Main menu" if _use == Use.DRIVING else "Back"
	_leave.visible = _use != Use.OPTIONS
	_quit.visible = _use == Use.DRIVING
	_name.text = _plan().name if _plan().name else _plan().describe()
	_note_world()


func _show_tab(index: int) -> void:
	_tab = index
	for i in _pages.size():
		_pages[i].visible = i == index
		_tab_buttons[i].set_pressed_no_signal(i == index)
	_scroll.scroll_vertical = 0
	if TABS[index] == "Debug":
		_update_debug()
	apply_settings() # the notes may be about something changed on another tab
	_show_car(TABS[index] in ["Cars", "Tuning"])
	var first := _first_control(_pages[index])
	if first:
		first.grab_focus()
	# Focusing can scroll a tab that hasn't been laid out yet, so go back to the top.
	await get_tree().process_frame
	_scroll.scroll_vertical = 0


## While the car is being picked or tuned, the camera shows it in the space beside the
## panel and the rest of the screen is cleared. For the engine, the hood opens; for
## the interior, the driver's door, unless the player is already sitting inside.
func _show_car(on: bool) -> void:
	if _use == Use.OPTIONS:
		# The main menu looks after the camera. This only shows what's being arranged.
		_hud.visible = TABS[_tab] == "Interface"
		return
	var page: String = TUNING_PAGES[_tuning_page] if on and TABS[_tab] == "Tuning" else ""
	var engine := page == "Engine"
	(_damage().get_car().get_node("EngineBay") as EngineBay).show_engine(engine)
	_damage().clear_view(engine)
	_hud.visible = not on
	var taken := (MARGIN + PANEL_WIDTH) / get_viewport().get_visible_rect().size.x
	var cabin := page == "Interior"
	(_damage().get_car().get_node("Interior") as CarInterior).show_cabin(cabin and not _camera.inside)
	_camera.show_car(on, clampf(taken, 0.0, 0.75), _atmosphere.darkness(), "engine" if engine else ("cabin" if cabin else ""))


func _damage() -> CarDamage:
	return get_tree().get_first_node_in_group("car_damage")


func _first_control(node: Node) -> Control:
	for child in node.get_children():
		if child is Control and child.focus_mode == Control.FOCUS_ALL:
			return child
		var inside := _first_control(child)
		if inside:
			return inside
	return null


## Hides the panel so the on-screen pieces can be dragged around.
func _arrange() -> void:
	_panel.visible = false
	_hud.start_arranging()


func _on_arranged() -> void:
	_panel.visible = true
	_sync()
	_show_tab(TABS.find("Interface"))
	Settings.save()


func _quit_pressed() -> void:
	if _quit.text != "Quit game":
		_save()
		get_tree().quit()
	_quit.text = "Really quit?"


func _update_debug() -> void:
	var rows := _hud.debug_rows()
	while _debug_grid.get_child_count() < rows.size() * 2:
		var is_label := _debug_grid.get_child_count() % 2 == 0
		var cell := Label.new()
		cell.add_theme_font_size_override("font_size", 15)
		cell.add_theme_color_override("font_color", Color(TEXT, 0.55) if is_label else TEXT)
		if is_label:
			cell.custom_minimum_size.x = 84.0
			cell.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		else:
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_debug_grid.add_child(cell)
	for i in rows.size():
		for column in 2:
			(_debug_grid.get_child(i * 2 + column) as Label).text = rows[i][column]


# --- Tabs ------------------------------------------------------------------------

func _build() -> void:
	_panel = PanelContainer.new()
	_panel.theme = make_theme()
	add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_panel.offset_left = MARGIN
	_panel.offset_top = MARGIN
	_panel.offset_bottom = -MARGIN
	_panel.offset_right = MARGIN + PANEL_WIDTH

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_panel.add_child(box)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	box.add_child(tab_row)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	box.add_child(_scroll)
	# Room on the right so the scroll bar never covers a control.
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override("margin_right", 18)
	inset.add_theme_constant_override("margin_left", 10)
	inset.add_theme_constant_override("margin_top", 3)
	_scroll.add_child(inset)

	var group := ButtonGroup.new()
	for i in TABS.size():
		var button := Button.new()
		button.text = TABS[i]
		button.toggle_mode = true
		button.button_group = group
		button.theme_type_variation = "TabButton"
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_show_tab.bind(i))
		tab_row.add_child(button)
		_tab_buttons.append(button)
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 10)
		inset.add_child(page)
		_pages.append(page)
	_build_world(_pages[0])
	_build_sky(_pages[0])
	_build_cars(_pages[1])
	_build_tuning(_pages[2])
	_build_general(_pages[3])
	_build_interface(_pages[4])
	_build_controls(_pages[5])
	_build_debug(_pages[6])

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	box.add_child(footer)
	_close = Button.new()
	_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close.theme_type_variation = "AccentButton"
	_close.pressed.connect(func() -> void:
		if _use == Use.GARAGE:
			_finish(true)
		else:
			_back())
	_leave = Button.new()
	_leave.custom_minimum_size.x = 130.0
	_leave.pressed.connect(func() -> void:
		if _use == Use.GARAGE:
			_finish(false)
		else:
			_save()
			leave_requested.emit())
	footer.add_child(_leave)
	footer.add_child(_close)
	_quit = Button.new()
	_quit.text = "Quit game"
	_quit.custom_minimum_size.x = 130.0
	_quit.pressed.connect(_quit_pressed)
	_quit.focus_exited.connect(func() -> void: _quit.text = "Quit game")
	footer.add_child(_quit)


## The land being driven through, and ways to keep it.
func _build_world(page: VBoxContainer) -> void:
	_this_world = VBoxContainer.new()
	_this_world.add_theme_constant_override("separation", 10)
	page.add_child(_this_world)
	_section(_this_world, "This world")
	_name = LineEdit.new()
	_name.max_length = 40
	_name.custom_minimum_size.x = CONTROL_WIDTH
	_row(_this_world, "Name").add_child(_name)
	var row := _row(_this_world, "Seed")
	var code := Label.new()
	code.add_theme_color_override("font_color", ACCENT)
	row.add_child(code)
	_refresh.append(func() -> void: code.text = str(_plan().number))
	var copy := Button.new()
	copy.text = "Copy"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_plan().code())
		_say("Copied %s. Anyone can paste it into the seed box under Go Drive to get this same land." % _plan().code()))
	row.add_child(copy)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	_this_world.add_child(buttons)
	for choice: Array in [["Save world", _save_world], ["Save as a file…", _save_world_file]]:
		var button := Button.new()
		button.text = choice[0]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(choice[1])
		buttons.add_child(button)
	_note(_this_world, 3, func() -> String:
		if _said:
			return _said
		if _plan().file:
			return "Saved. Save it again to keep where you are now."
		return "Saving keeps the land, where you are and every tree you've knocked down. Find it again under Go Drive.")
	_files = FileDialog.new()
	_files.use_native_dialog = true
	_files.access = FileDialog.ACCESS_FILESYSTEM
	_files.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_files.filters = PackedStringArray(["*.%s;Chill Off-Road world" % WorldPlan.EXTENSION])
	_files.file_selected.connect(_write_world)
	add_child(_files)


func _say(words: String) -> void:
	_said = words
	_note_world()


func _note_world() -> void:
	for note in _notes:
		note.call()


func _save_world() -> void:
	_drive().note_spot()
	var worked := _plan().keep(_name.text)
	_name.text = _plan().name
	_say("Saved as \"%s\"." % _plan().name if worked else "That didn't work. There may be no room on the disk.")


func _save_world_file() -> void:
	_files.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	_files.current_file = (_name.text if _name.text.strip_edges() else _plan().describe()).validate_filename() + "." + WorldPlan.EXTENSION
	_files.popup_centered_ratio(0.6)


func _write_world(path: String) -> void:
	if path.get_extension() != WorldPlan.EXTENSION:
		path += "." + WorldPlan.EXTENSION
	_drive().note_spot()
	_plan().name = _name.text.strip_edges()
	_say("Saved to %s." % path if _plan().write(path) else "Couldn't write there. Try another folder.")


func _build_sky(page: VBoxContainer) -> void:
	_section(page, "Time of day")
	_time_slider = _add_slider(page, "Time", 0.0, 24.0, 0.05, Settings.clock_text, func() -> float: return _atmosphere.time_of_day,
			func(hour: float) -> void: _atmosphere.time_of_day = hour)
	_time_label = _time_slider.get_parent().get_child(1)

	var presets := GridContainer.new()
	presets.columns = 3
	presets.add_theme_constant_override("h_separation", 8)
	presets.add_theme_constant_override("v_separation", 8)
	for preset_name in Atmosphere.PRESETS:
		var button := Button.new()
		button.text = preset_name
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: _time_slider.value = Atmosphere.PRESETS[preset_name])
		presets.add_child(button)
	page.add_child(presets)
	_add_toggle(page, "Let time flow", func() -> bool: return _atmosphere.flow, func(on: bool) -> void: _atmosphere.flow = on)

	_section(page, "Weather")
	_add_choices(page, "Kind", Atmosphere.WEATHER_NAMES, func() -> int: return _atmosphere.weather,
			func(i: int) -> void: _atmosphere.weather = i as Atmosphere.Weather)
	_add_slider(page, "Clouds", 0.0, 1.0, 0.05, _percent, func() -> float: return _atmosphere.cloud_coverage,
			func(amount: float) -> void: _atmosphere.cloud_coverage = amount)


## The cars by brand. Clicking one gets into it and unfolds its presets under it.
func _build_cars(page: VBoxContainer) -> void:
	var brands := {}
	for car in Garage.cars:
		if not brands.has(car.brand):
			_section(page, car.brand)
			brands[car.brand] = VBoxContainer.new()
			page.add_child(brands[car.brand])
		var card := _card(brands[car.brand], 142.0)
		_car_cards[car.id] = card
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var picture := TextureRect.new()
		picture.texture = Garage.thumbnail(car)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size.x = 195.0
		row.add_child(picture)
		var words := VBoxContainer.new()
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_line(words, car.name, 24, TEXT)
		add_line(words, car.kind, 15, ACCENT)
		add_line(words, car.about, 15, Color(TEXT, 0.62))
		row.add_child(words)
		fill_card(card, row)
		card.pressed.connect(func() -> void:
			Garage.drive(car.id)
			_sync()
			_show_presets(true)
			# Bring the car to the top, so there's room for its presets.
			await get_tree().process_frame
			_scroll.scroll_vertical = roundi(card.global_position.y - _scroll.global_position.y) + _scroll.scroll_vertical)
	_presets = VBoxContainer.new()
	_presets.add_theme_constant_override("separation", 10)
	_presets.visible = false
	page.add_child(_presets)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	heading.custom_minimum_size.y = 40.0
	_presets.add_child(heading)
	_section(heading, "Presets")
	heading.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_grid = GridContainer.new()
	_preset_grid.columns = 2
	_preset_grid.add_theme_constant_override("h_separation", 8)
	_preset_grid.add_theme_constant_override("v_separation", 8)
	_presets.add_child(_preset_grid)
	_save_setup = Button.new()
	_save_setup.text = "Save my setup"
	_save_setup.pressed.connect(func() -> void:
		Garage.save_setup()
		_show_presets(true))
	heading.add_child(_save_setup)
	_forget_setup = Button.new()
	_forget_setup.text = "Delete this setup"
	_forget_setup.pressed.connect(func() -> void:
		Garage.forget(Garage.fitted())
		_show_presets(true))
	heading.add_child(_forget_setup)
	_note(_presets, 2, func() -> String:
		return "Change anything you like in the Tuning tab. If you pick a preset without saving, what you had stays here as \"%s\"." % Garage.LAST_SETUP)
	_refresh.append(_show_presets.bind(false))


## Lists the presets again. `open` also unfolds them, and keeps the focus on the one
## the car is wearing.
func _show_presets(open: bool) -> void:
	for id: String in _car_cards:
		_car_cards[id].set_pressed_no_signal(id == Settings.read("car"))
	if open:
		_presets.visible = true
		var card: Button = _car_cards[Settings.read("car")]
		_presets.reparent(card.get_parent())
		card.get_parent().move_child(_presets, -1)
		card.get_parent().move_child(_presets, card.get_index() + 1)
	for old in _preset_grid.get_children():
		_preset_grid.remove_child(old)
		old.queue_free()
	var fitted := Garage.fitted()
	for choice: Array in Garage.choices():
		var card := _card(_preset_grid, 82.0)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 0)
		add_line(words, choice[0], 17, TEXT)
		add_line(words, choice[1], 14, Color(TEXT, 0.62))
		fill_card(card, words)
		var mine := card.get_index() == fitted
		card.set_pressed_no_signal(mine)
		card.pressed.connect(func() -> void:
			Garage.fit(choice[2])
			_sync()
			_show_presets(true))
		if open and mine:
			card.grab_focus()
	_save_setup.visible = Garage.can_save()
	_forget_setup.visible = fitted >= Garage.current().presets.size()
	if open and fitted < 0 and _save_setup.visible:
		_save_setup.grab_focus()


## A button with room for more than a line of text.
func _card(parent: Control, height: float) -> Button:
	var card := Button.new()
	card.toggle_mode = true
	card.custom_minimum_size.y = height
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	return card


static func fill_card(card: Button, content: Control) -> void:
	var inset := MarginContainer.new()
	inset.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 10)
	card.add_child(inset)
	inset.add_child(content)
	for part in [inset, content] + content.find_children("*", "Control", true, false):
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func add_line(parent: Control, text: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)


## Short pages of their own, so nothing needs much scrolling.
func _build_tuning(page: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	page.add_child(row)
	var parts: Array[VBoxContainer] = []
	for i in TUNING_PAGES.size():
		var part := VBoxContainer.new()
		part.add_theme_constant_override("separation", 10)
		page.add_child(part)
		parts.append(part)
	var buttons := _option_buttons(row, TUNING_PAGES.size(), func() -> int: return _tuning_page, func(i: int) -> void:
		_tuning_page = i
		for k in parts.size():
			parts[k].visible = k == i
		_scroll.scroll_vertical = 0
		if _panel.visible and TABS[_tab] == "Tuning":
			_show_car(true))
	for i in buttons.size():
		buttons[i].text = TUNING_PAGES[i]
		parts[i].visible = i == _tuning_page
	_build_engine(parts[0])
	_build_gearbox(parts[1])
	_build_wheels(parts[2])
	_build_body(parts[3])
	_build_paint(parts[4])
	_build_interior(parts[5])
	_reset_button(page, "tuning", "Reset all tuning")


func _build_engine(page: VBoxContainer) -> void:
	_stepper(page, "Engine", "engine", Drivetrain.ENGINES.map(func(e: Dictionary) -> String: return e.name))
	_note(page, 1, func() -> String: return _bench.engine.about)
	_graph = Control.new()
	_graph.custom_minimum_size.y = 168.0
	_graph.draw.connect(_draw_graph)
	page.add_child(_graph)
	_note(page, 2, _performance_text)
	_stepper(page, "Boost", "boost", Drivetrain.BOOSTS)
	_choices(page, "Exhaust", "exhaust", Drivetrain.EXHAUSTS)
	_stepper(page, "Tuned for", "engine_tune", ["All-round", "Low revs", "High revs"])
	var extras := _toggle_grid(page)
	_toggle(extras, "Free-flow intake", "intake")
	_toggle(extras, "Light flywheel", "flywheel")


func _build_gearbox(page: VBoxContainer) -> void:
	_stepper(page, "Gearbox", "gearbox", Drivetrain.GEARBOXES.map(func(box: Dictionary) -> String: return box.name))
	_note(page, 1, func() -> String:
		return "Shifts by itself." if _bench.automatic else "You shift: E / RB goes up, Q / LB goes down. The clutch is automatic.")
	_slider(page, "Gearing", "gearing", Drivetrain.MIN_GEARING, Drivetrain.MAX_GEARING, 0.05, func(amount: float) -> String:
		return "Standard" if absf(amount - 1.0) < 0.02 else ("Short" if amount > 1.0 else "Long") + " %d%%" % roundi(absf(amount - 1.0) * 100.0))
	_note(page, 2, func() -> String: return "Short gears pull harder, long gears go faster and rev lower.\n" + _performance_text().get_slice("\n", 1))
	_choices(page, "Shifts", "shift_style", Drivetrain.SHIFT_STYLES)
	_note(page, 1, func() -> String: return "How far an automatic revs before it shifts up." if _bench.automatic else "Only matters with an automatic.")
	_choices(page, "Low range", "low_range", Drivetrain.LOW_RANGES.map(func(option: Array) -> String: return option[0]))
	_note(page, 2, func() -> String: return "%.1f times the pull, at walking pace. Put it in or out with F / X when you've nearly stopped." % _bench.low_ratio)
	var diffs := Drivetrain.DIFFS.map(func(diff: Dictionary) -> String: return diff.name)
	_choices(page, "Front differential", "diff_front", diffs)
	_choices(page, "Rear differential", "diff_rear", diffs)
	_note(page, 3, _diff_text)


## What the differentials chosen do, in a few words.
func _diff_text() -> String:
	var front: int = Settings.read("diff_front")
	var rear: int = Settings.read("diff_rear")
	if front == Drivetrain.LOCKER or rear == Drivetrain.LOCKER:
		var keys := "1 / D-pad left locks the front" if rear != Drivetrain.LOCKER else ("2 / D-pad right locks the rear" if front != Drivetrain.LOCKER else "Lock the front with 1 / D-pad left, the rear with 2 / D-pad right")
		return keys + ". Both wheels then turn together, so one in the air doesn't stop you. Unlock it on firm ground, where it fights the steering."
	if front + rear > 0:
		return "Passes some of the pull to the wheel with more grip, all by itself. A wheel in the air still costs you most of it."
	return "An open differential gives both wheels the same, so with one of them in the air the other hardly pulls."


func _build_wheels(page: VBoxContainer) -> void:
	_slider(page, "Tire pressure", "tire_pressure", Wheel.PRESSURE_LOW, Wheel.PRESSURE_HIGH, 1.0, Settings.pressure_text)
	_note(page, 2, func() -> String: return _pressure_effect(Settings.read("tire_pressure")))
	_stepper(page, "Tires", "tire", CarStyle.names(CarStyle.TIRES))
	_choices(page, "Sidewall", "tire_marks", CarStyle.TIRE_MARKS)
	_stepper(page, "Rims", "rim", CarStyle.names(CarStyle.RIMS))
	_swatches(page, "Rim color", "rim_color", CarStyle.RIM_COLORS)


func _build_body(page: VBoxContainer) -> void:
	_slider(page, "Ride height", "ride_height", CarStyle.MIN_RIDE, CarStyle.MAX_RIDE, 0.01, func(rise: float) -> String:
		return "Standard" if absf(rise) < 0.005 else ("+" if rise > 0.0 else "-") + Settings.depth_text(absf(rise)))
	_stepper(page, "Skid plates", "skid_plates", CarStyle.names(CarStyle.SKID_PLATES))
	_note(page, 2, func() -> String:
		var plates: int = Settings.read("skid_plates")
		if Settings.chill():
			return "Only for looks in Chill mode, where nothing breaks."
		if plates == 0:
			return "Nothing between the rocks and the engine and gearbox."
		return "Takes most of the blow when a rock hits the %s from below. Adds %s." % ["engine" if plates == 1 else "engine or gearbox", Settings.weight_text(CarStyle.skid_plate_mass())])
	# What goes on top depends on the car.
	var tops: Array = CarSpecs.now().roofs.duplicate()
	_refresh.append(func() -> void: tops.assign(CarSpecs.now().roofs))
	var top := _stepper(page, CarSpecs.now().roof_label, "roof", tops)
	_refresh.append(func() -> void: top.text = CarSpecs.now().roof_label)
	_stepper(page, "Front", "front", CarStyle.names(CarStyle.FRONTS))
	_choices(page, "Headlights", "lamp_color", CarStyle.names(CarStyle.LAMP_COLORS))
	var extras := _toggle_grid(page)
	for extra in [["Spare wheel", "spare_wheel"], ["Rear ladder", "ladder"], ["Snorkel", "snorkel"], ["Mud flaps", "mud_flaps"]]:
		_toggle(extras, extra[0], extra[1])
	var ladder: Control = extras.get_child(1)
	_refresh.append(func() -> void: ladder.visible = CarSpecs.now().has_ladder)
	_note(page, 1, func() -> String: return "Wades %s deep before water gets into the engine." % Settings.depth_text(Wading.deepest()))
	var mend := Button.new()
	mend.text = "Repair the car"
	mend.pressed.connect(func() -> void:
		_damage().repair(false)
		apply_settings())
	page.add_child(mend)
	var clean := Button.new()
	clean.text = "Wash the car"
	clean.pressed.connect(func() -> void:
		get_tree().call_group("car_dirt", "wash"))
	page.add_child(clean)
	_note(page, 1, func() -> String:
		var damage := _damage()
		if damage == null or not damage.is_damaged():
			return "Nothing to repair."
		var wrong := PackedStringArray(["Engine %d%%, gearbox %d%%. Takes out every dent." % [ceili(damage.engine * 100.0), ceili(damage.gearbox * 100.0)]])
		for fault in damage.faults():
			wrong.append(fault[2])
		return "\n".join(wrong))


func _build_paint(page: VBoxContainer) -> void:
	_swatches(page, "Body color", "paint", CarStyle.PAINTS)
	_stepper(page, "Finish", "finish", CarStyle.names(CarStyle.FINISHES))
	_swatches(page, "Roof color", "roof_color", CarStyle.ROOF_COLORS)
	_stepper(page, "Decal", "decal", CarStyle.names(CarStyle.DECALS))
	_swatches(page, "Decal color", "decal_color", CarStyle.DECAL_COLORS)
	_stepper(page, "Window tint", "tint", CarStyle.names(CarStyle.TINTS))


## Each change turns the camera to what was changed (see OrbitCamera).
func _build_interior(page: VBoxContainer) -> void:
	_stepper(page, "Steering wheel", "cabin_wheel", CarStyle.names(CarInterior.WHEELS))
	_stepper(page, "Seats", "cabin_seats", CarStyle.names(CarInterior.SEATS))
	_swatches(page, "Upholstery", "seat_color", CarInterior.SEAT_COLORS)
	_swatches(page, "Trim", "cabin_trim", CarInterior.TRIMS)
	_stepper(page, "Shift knob", "shift_knob", CarStyle.names(CarInterior.KNOBS))
	_swatches(page, "Dials", "dial_light", CarInterior.DIAL_LIGHTS)
	_swatches(page, "Cabin light", "cabin_glow", CarInterior.GLOWS)
	_stepper(page, "On the dash", "dash_item", CarStyle.names(CarInterior.DASH_ITEMS))
	_stepper(page, "On the mirror", "charm", CarStyle.names(CarInterior.CHARMS))
	var extras := _toggle_grid(page)
	for extra in [["CB radio", "radio"], ["Coffee", "cup"], ["Camping gear", "cargo"]]:
		_toggle(extras, extra[0], extra[1])


## Called whenever the player changes a setting.
func apply_settings() -> void:
	_bench.fit()
	for note in _notes:
		note.call()
	if _graph:
		_graph.queue_redraw()


## A smaller line or two under a control, kept in step with the settings. It
## always takes up the same room, so nothing below it moves.
func _note(page: Control, lines: int, words: Callable) -> void:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(TEXT, 0.62))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.y = 23.0 * lines
	page.add_child(label)
	_notes.append(func() -> void: label.text = words.call())


func _performance_text() -> String:
	var car := get_tree().get_first_node_in_group("car") as Car
	if car == null or car.wheels.is_empty():
		return ""
	var power := _bench.best_power()
	var mph: bool = Settings.SPEED_UNITS[Settings.read("speed_unit")] == "mph"
	var run := _bench.performance(car, 60.0 / 2.236936 if mph else 100.0 / 3.6)
	return "%s at %.0f rpm,  %s at %.0f rpm\nTop speed about %s,  0 to %s" % [Settings.power_text(power[0]), power[1],
			Settings.torque_text(_bench.peak_torque), _bench.best_torque_rpm(), Settings.speed_text(run[0]),
			("60 mph" if mph else "100 km/h") + (" in %.1f s" % run[1] if run[1] < INF else " never")]


## The engine on the test bench: torque and power against engine speed.
func _draw_graph() -> void:
	var c := _graph
	var font := ThemeDB.fallback_font
	var area := Rect2(0.0, 20.0, c.size.x, c.size.y - 42.0)
	var from := 800.0
	var to := 7000.0
	c.draw_rect(area, Color(1, 1, 1, 0.045))
	for rpm in range(1000, 7001, 1000):
		var x := area.position.x + area.size.x * inverse_lerp(from, to, rpm)
		c.draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Color(1, 1, 1, 0.07), 1.0)
		c.draw_string(font, Vector2(x - 20.0, area.end.y + 17.0), str(rpm / 1000), HORIZONTAL_ALIGNMENT_CENTER, 40, 13, Color(TEXT, 0.5))
	# One scale for every engine and upgrade, so they can be compared.
	var torque := PackedVector2Array()
	var power := PackedVector2Array()
	for rpm in range(int(from), int(_bench.redline) + 1, 50):
		var x := area.position.x + area.size.x * inverse_lerp(from, to, rpm)
		var pull := _bench.full_torque(rpm)
		torque.append(Vector2(x, area.end.y - area.size.y * pull / 760.0))
		power.append(Vector2(x, area.end.y - area.size.y * pull * rpm / Drivetrain.RPM / 460000.0))
	c.draw_polyline(power, Color(TEXT, 0.8), 2.0, true)
	c.draw_polyline(torque, ACCENT, 2.5, true)
	c.draw_string(font, Vector2(2.0, 13.0), "Torque", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ACCENT)
	c.draw_string(font, Vector2(62.0, 13.0), "Power", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(TEXT, 0.8))
	c.draw_string(font, Vector2(0.0, 13.0), "1000 rpm", HORIZONTAL_ALIGNMENT_RIGHT, c.size.x, 13, Color(TEXT, 0.5))


## What a tire pressure does, in a line or two.
func _pressure_effect(psi: float) -> String:
	if Settings.chill(): # tires can't pop
		if psi < 25.0:
			return "Soft: more grip and less sinking, but slower on firm ground, and the car sits lower."
		if psi > 31.0:
			return "Hard: rolls easily on firm ground, but sinks deeper and slips sooner."
	if psi <= 17.0:
		return "Very soft: grips well and sinks in less, but rolls heavily on firm ground. Shrugs off sharp rocks, but a hard landing can burst it."
	if psi < 25.0:
		return "Soft: a little more grip and less sinking, but slower on firm ground. Better over sharp rocks, worse in hard landings."
	if psi <= 31.0:
		return "Standard: a bit of everything."
	return "Hard: rolls easily and takes hard landings, but sinks deeper, slips sooner, and sharp rocks cut it more easily."


func _build_general(page: VBoxContainer) -> void:
	_section(page, "Mode")
	_choices(page, "Difficulty", "mode", Settings.MODES)
	_note(page, 2, func() -> String:
		if Settings.chill():
			return "Nothing breaks. Crash, jump and bounce off rocks as you like: no damage, no flat tires, and a flipped car rights itself."
		return "Crashes dent the car and wear it out, rocks and hard landings pop tires, and a flipped car stays flipped. R / Y puts everything right.")
	_section(page, "Units")
	_choices(page, "Speed", "speed_unit", Settings.SPEED_UNITS)
	_choices(page, "Distance", "distance_unit", Settings.DISTANCE_UNITS)
	_choices(page, "Clock", "clock", Settings.CLOCKS)
	_section(page, "View")
	_slider(page, "Field of view", "fov", 50.0, 90.0, 1.0, func(v: float) -> String: return "%d°" % v)
	_toggle(page, "The car gets dirty", "dirt")
	_slider(page, "Crash shake", "camera_shake", 0.0, 1.5, 0.1, _percent)
	_section(page, "Sound")
	_slider(page, "Volume", "volume", 0.0, 1.0, 0.05, _percent)
	_slider(page, "Engine", "engine_volume", 0.0, 1.5, 0.05, _percent)
	_section(page, "Display")
	_toggle(page, "Full screen", "fullscreen")
	_toggle(page, "VSync (no screen tearing)", "vsync")
	var limits := Settings.FRAME_LIMITS.map(func(fps: int) -> String: return "Off" if fps == 0 else str(fps))
	_choices(page, "Frame limit", "frame_limit", limits)
	_reset_button(page, "general")


func _build_interface(page: VBoxContainer) -> void:
	var arrange := Button.new()
	arrange.text = "Arrange on screen"
	arrange.theme_type_variation = "AccentButton"
	arrange.pressed.connect(_arrange)
	page.add_child(arrange)

	_section(page, "Dial")
	_toggle(page, "Map", "minimap_on")
	_toggle(page, "Speed and RPM ticks", "speedo_on")
	_toggle(page, "Speed number and gear", "speedo_number")
	_place_and_size(page, "minimap")
	_choices(page, "Map zoom", "minimap_zoom", ["Close", "Normal", "Far"])
	_toggle(page, "Map turns with the car", "minimap_turns")
	_section(page, "Info card")
	_toggle(page, "Show", "info_on")
	_place_and_size(page, "info")
	var lines := _toggle_grid(page)
	for line in [["Time", "info_time"], ["Heading", "info_heading"], ["Height", "info_height"],
			["Biome", "info_biome"], ["Ground", "info_ground"], ["Distance driven", "info_driven"]]:
		_toggle(lines, line[0], line[1])
	_section(page, "Look")
	var accents := []
	for i in Settings.ACCENTS.size():
		accents.append([Settings.ACCENT_NAMES[i], Settings.ACCENTS[i]])
	_swatches(page, "Color", "accent", accents)
	_slider(page, "Opacity", "hud_opacity", 0.3, 1.0, 0.05, _percent)
	_stepper(page, "Text and menu size", "ui_scale", Settings.UI_SCALES.map(_percent))
	_reset_button(page, "interface")


func _build_controls(page: VBoxContainer) -> void:
	_section(page, "Steering")
	_choices(page, "Steering wheel", "steering", ["Simple", "Full 900°"])
	_note(page, 2, func() -> String: return STEERING_NOTES[clampi(Settings.read("steering"), 0, 1)])
	_section(page, "Keys and buttons")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 9)
	page.add_child(grid)
	for binding in [["", "Keyboard", "Controller"]] + BINDINGS:
		for column in 3:
			var cell := Label.new()
			cell.text = binding[column]
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if column > 0:
				cell.add_theme_color_override("font_color", Color(TEXT, 0.55) if binding[0] == "" else ACCENT)
			grid.add_child(cell)
	_section(page, "Looking around")
	_slider(page, "Mouse speed", "mouse_speed", 0.25, 3.0, 0.05, _percent)
	_slider(page, "Stick speed", "stick_speed", 0.25, 3.0, 0.05, _percent)
	_toggle(page, "Swap up and down", "invert_look")
	_toggle(page, "Camera drifts back behind the car", "recenter")
	_reset_button(page, "controls")


func _build_debug(page: VBoxContainer) -> void:
	_toggle(page, "Also show while driving", "debug_overlay")
	_debug_grid = GridContainer.new()
	_debug_grid.columns = 2
	_debug_grid.add_theme_constant_override("h_separation", 12)
	_debug_grid.add_theme_constant_override("v_separation", 3)
	page.add_child(_debug_grid)


## The same for every on-screen piece.
func _place_and_size(page: Control, piece: String) -> void:
	_slider(page, "Size", piece + "_size", Hud.MIN_SIZE, Hud.MAX_SIZE, 0.05, _percent)
	# "Free" comes from dragging a piece with Arrange on screen.
	_stepper(page, "Place", piece + "_place", Hud.PLACES, Hud.FREE)


# --- Rows -------------------------------------------------------------------------

static func _percent(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


func _section(page: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "SectionLabel"
	page.add_child(label)


func _row(page: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	page.add_child(row)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


## Two columns for short switches.
func _toggle_grid(page: Control) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 36)
	grid.add_theme_constant_override("v_separation", 8)
	page.add_child(grid)
	return grid


func _toggle(page: Control, text: String, key: String) -> void:
	_add_toggle(page, text, Settings.read.bind(key), func(on: bool) -> void: Settings.put(key, on))


func _add_toggle(page: Control, text: String, getter: Callable, setter: Callable) -> void:
	var button := CheckButton.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggled.connect(setter)
	page.add_child(button)
	_refresh.append(func() -> void: button.set_pressed_no_signal(getter.call()))


func _slider(page: Control, text: String, key: String, low: float, high: float, step: float, format: Callable) -> void:
	_add_slider(page, text, low, high, step, format, Settings.read.bind(key), func(v: float) -> void: Settings.put(key, v))


func _add_slider(page: Control, text: String, low: float, high: float, step: float, format: Callable, getter: Callable, setter: Callable) -> HSlider:
	var row := _row(page, text)
	var value := Label.new()
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.custom_minimum_size.x = 76.0
	value.add_theme_color_override("font_color", ACCENT)
	row.add_child(value)
	var slider := make_slider(low, high, step)
	slider.custom_minimum_size.x = CONTROL_WIDTH - 20.0
	slider.size_flags_horizontal = Control.SIZE_FILL
	slider.value_changed.connect(func(v: float) -> void:
		value.text = format.call(v)
		setter.call(v))
	row.add_child(slider)
	_refresh.append(func() -> void:
		slider.set_value_no_signal(getter.call())
		value.text = format.call(slider.value))
	return slider


func _choices(page: Control, text: String, key: String, names: Array) -> void:
	_add_choices(page, text, names, Settings.read.bind(key), func(i: int) -> void: Settings.put(key, i))


func _add_choices(page: Control, text: String, names: Array, getter: Callable, setter: Callable) -> void:
	var options := HBoxContainer.new()
	options.custom_minimum_size.x = CONTROL_WIDTH
	options.add_theme_constant_override("separation", 6)
	_row(page, text).add_child(options)
	for button in _option_buttons(options, names.size(), getter, setter):
		button.text = names[button.get_index()]


## Colors to pick from, each option as [name, color, ...], with the name of the
## chosen one under the label. A null color means "the same as the body".
func _swatches(page: Control, text: String, key: String, options: Array) -> void:
	var row := _row(page, text)
	var label := row.get_child(0) as Label
	var chosen := Label.new()
	chosen.add_theme_font_size_override("font_size", 14)
	chosen.add_theme_color_override("font_color", Color(TEXT, 0.62))
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", -2)
	row.add_child(texts)
	label.reparent(texts)
	texts.add_child(chosen)
	var grid := GridContainer.new()
	grid.columns = mini(options.size(), 6)
	grid.custom_minimum_size.x = CONTROL_WIDTH
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	row.add_child(grid)
	var show_name := func() -> void: chosen.text = options[clampi(Settings.read(key), 0, options.size() - 1)][0]
	var buttons := _option_buttons(grid, options.size(), Settings.read.bind(key), func(i: int) -> void:
		Settings.put(key, i)
		show_name.call())
	for i in buttons.size():
		buttons[i].tooltip_text = options[i][0]
		buttons[i].icon = _swatch(options[i][1])
		buttons[i].icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_refresh.append(show_name)


## Buttons of which one is always down.
func _option_buttons(parent: Control, count: int, getter: Callable, setter: Callable) -> Array[Button]:
	var group := ButtonGroup.new()
	var buttons: Array[Button] = []
	for i in count:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: setter.call(i))
		parent.add_child(button)
		buttons.append(button)
	_refresh.append(func() -> void:
		var chosen := clampi(getter.call(), 0, count - 1)
		for i in count:
			buttons[i].set_pressed_no_signal(i == chosen))
	return buttons


## A dot of color with a thin light rim, so dark ones still show on the panel.
static func _swatch(color: Variant) -> Texture2D:
	if color == null:
		return _svg(22, 22, '<circle cx="11" cy="11" r="8.5" fill="none" stroke="#f2f0e6" stroke-opacity="0.7" stroke-width="1.5"/><path d="M5 17 L17 5" stroke="#f2f0e6" stroke-opacity="0.7" stroke-width="1.5"/>')
	return _svg(22, 22, '<circle cx="11" cy="11" r="9" fill="#%s" stroke="#f2f0e6" stroke-opacity="0.3"/>' % (color as Color).to_html(false))


## For longer lists: one button that steps through them. Left and right (or a
## click on either half) go back and forward. Names from `steps` on can be
## shown but not picked here.
## Returns its label.
func _stepper(page: Control, text: String, key: String, names: Array, steps := names.size()) -> Label:
	var row := _row(page, text)
	var button := Button.new()
	button.custom_minimum_size.x = CONTROL_WIDTH
	row.add_child(button)
	var show := func() -> void: button.text = "‹     %s     ›" % names[clampi(Settings.read(key), 0, names.size() - 1)]
	var last := [0]
	var step := func(by: int) -> void:
		# A tilted stick sends many events; take one step at a time.
		if Time.get_ticks_msec() - last[0] < 160:
			return
		last[0] = Time.get_ticks_msec()
		var now: int = Settings.read(key)
		if now >= steps:
			now = -1 if by > 0 else 0
		Settings.put(key, posmod(now + by, steps))
		show.call()
	button.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
			step.call(1 if event.is_action_pressed("ui_right") else -1)
			button.accept_event()
		elif event.is_action_pressed("ui_accept"):
			step.call(1)
			button.accept_event()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			step.call(-1 if event.position.x < button.size.x * 0.5 else 1))
	_refresh.append(show)
	return row.get_child(0)


func _reset_button(page: Control, tab: String, text := "Reset this tab") -> void:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(func() -> void:
		Settings.reset(tab)
		_sync())
	var space := Control.new()
	space.custom_minimum_size.y = 4.0
	page.add_child(space)
	page.add_child(button)


static func make_slider(min_value: float, max_value: float, step: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.scrollable = false # the wheel scrolls the page instead
	slider.custom_minimum_size = Vector2(CONTROL_WIDTH, 28.0)
	return slider


# --- Look -------------------------------------------------------------------------

static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 17
	theme.set_color("font_color", "Label", TEXT)
	theme.set_stylebox("panel", "PanelContainer", make_box(Color(0.07, 0.09, 0.11, 0.84), 20, 24))

	theme.set_type_variation("SectionLabel", "Label")
	theme.set_color("font_color", "SectionLabel", ACCENT)
	theme.set_font_size("font_size", "SectionLabel", 20)
	var above := StyleBoxEmpty.new()
	above.content_margin_top = 10.0
	theme.set_stylebox("normal", "SectionLabel", above)

	var focus := make_box(Color(0, 0, 0, 0), 10, 0)
	focus.draw_center = false
	focus.set_border_width_all(2)
	focus.border_color = ACCENT
	theme.set_type_variation("TabButton", "Button")
	theme.set_type_variation("AccentButton", "Button")
	for type in ["Button", "CheckButton", "HSlider"]:
		theme.set_stylebox("focus", type, focus)
	for type in ["Button", "CheckButton", "AccentButton"]:
		var rest := Color(1, 1, 1, 0.08) if type != "AccentButton" else Color(ACCENT, 0.28)
		theme.set_stylebox("normal", type, make_box(rest, 10, 11))
		theme.set_stylebox("hover", type, make_box(Color(rest, rest.a + 0.08), 10, 11))
		theme.set_stylebox("pressed", type, make_box(Color(ACCENT, 0.35), 10, 11))
		theme.set_stylebox("hover_pressed", type, make_box(Color(ACCENT, 0.45), 10, 11))
		theme.set_color("font_color", type, TEXT)
		for state in ["font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
			theme.set_color(state, type, Color.WHITE)
	# A switch shows its own state, so its row stays plain.
	var plain := StyleBoxEmpty.new()
	plain.content_margin_top = 5.0
	plain.content_margin_bottom = 5.0
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		theme.set_stylebox(state, "CheckButton", plain)
	var wide_focus: StyleBoxFlat = focus.duplicate()
	wide_focus.expand_margin_left = 8.0
	wide_focus.expand_margin_right = 8.0
	theme.set_stylebox("focus", "CheckButton", wide_focus)
	theme.set_stylebox("focus", "HSlider", wide_focus)
	for state in ["checked", "checked_disabled"]:
		theme.set_icon(state, "CheckButton", _switch_icon(true))
	for state in ["unchecked", "unchecked_disabled"]:
		theme.set_icon(state, "CheckButton", _switch_icon(false))

	theme.set_stylebox("normal", "LineEdit", make_box(Color(0, 0, 0, 0.28), 10, 11))
	theme.set_stylebox("focus", "LineEdit", focus)
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("caret_color", "LineEdit", ACCENT)
	theme.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))

	# Tabs: plain text, with the open one underlined.
	theme.set_stylebox("normal", "TabButton", make_box(Color(0, 0, 0, 0), 10, 11))
	theme.set_stylebox("hover", "TabButton", make_box(Color(1, 1, 1, 0.08), 10, 11))
	var open := make_box(Color(ACCENT, 0.16), 4, 11)
	open.border_width_bottom = 3
	open.border_color = ACCENT
	theme.set_stylebox("pressed", "TabButton", open)
	theme.set_stylebox("hover_pressed", "TabButton", open)
	theme.set_color("font_color", "TabButton", Color(TEXT, 0.7))

	var track := make_box(Color(1, 1, 1, 0.15), 4, 0)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", make_box(Color(ACCENT, 0.8), 4, 0))
	theme.set_stylebox("grabber_area_highlight", "HSlider", make_box(ACCENT, 4, 0))
	var knob := _svg(18, 18, '<circle cx="9" cy="9" r="8" fill="#f2f0e6"/>')
	theme.set_icon("grabber", "HSlider", knob)
	theme.set_icon("grabber_highlight", "HSlider", knob)

	theme.set_stylebox("scroll", "VScrollBar", make_box(Color(1, 1, 1, 0.05), 4, 3))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		theme.set_stylebox(state, "VScrollBar", make_box(Color(1, 1, 1, 0.22 if state == "grabber" else 0.35), 4, 3))
	return theme


static func _switch_icon(on: bool) -> Texture2D:
	var body := "#" + (ACCENT if on else Color(0.34, 0.36, 0.38)).to_html(false)
	return _svg(42, 24, '<rect x="1" y="2" width="40" height="20" rx="10" fill="%s"/><circle cx="%d" cy="12" r="7.5" fill="#f7f5ee"/>' % [body, 31 if on else 11])


## Small drawn icon that stays sharp at any interface size.
static func _svg(width: int, height: int, shapes: String) -> Texture2D:
	return DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">%s</svg>' % [width, height, shapes])


static func make_box(color: Color, radius: int, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	if margin > 5.0 and margin < 20.0:
		box.content_margin_top = margin * 0.6
		box.content_margin_bottom = margin * 0.6
	return box
