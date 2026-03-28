class_name DebugUI
extends CanvasLayer

var params: CombatParams
var player: Player
var enemy: Enemy
var default_params: CombatParams

@onready var posture_bar: ProgressBar = %PostureBar
@onready var last_mechanic_label: Label = %LastMechanic
@onready var window_label: Label = %WindowStatus
@onready var penalty_label: Label = %PenaltyLabel
@onready var counter_label: Label = %CounterLabel
@onready var sliders_container: VBoxContainer = %SlidersContainer
@onready var panel: PanelContainer = %Panel
@onready var toggle_btn: Button = %ToggleBtn

var _slider_map: Dictionary = {}
var _value_labels: Dictionary = {}
var _window_flash_timer: float = 0.0

func setup(p: CombatParams, pl: Player, en: Enemy, def: CombatParams) -> void:
	params = p
	player = pl
	enemy = en
	default_params = def
	pl.mechanic_triggered.connect(_on_mechanic_triggered)
	en.posture_changed.connect(_on_posture_changed)
	_build_sliders()
	_build_mode_buttons()
	_build_preset_buttons()

func _ready() -> void:
	toggle_btn.pressed.connect(_on_toggle)

func _process(delta: float) -> void:
	if not params or not player or not enemy:
		return
	_update_window_label(delta)
	_update_penalty_label()
	_update_counter_label()

func _update_window_label(delta: float) -> void:
	if player.is_window_open():
		_window_flash_timer += delta
		var flash: bool = fmod(_window_flash_timer, 0.3) < 0.15
		window_label.text = "WINDOW: " + player.get_window_type() if flash else ""
		window_label.modulate = Color(1.0, 1.0, 0.2)
	else:
		_window_flash_timer = 0.0
		window_label.text = ""

func _update_penalty_label() -> void:
	var pen: int = player.get_kaiten_penalty_frames()
	penalty_label.text = "Kaiten penalty: -%d frames" % pen if pen > 0 else "Kaiten penalty: none"

func _update_counter_label() -> void:
	if player.get_counter_window_active():
		counter_label.text = "COUNTER OPEN [%s] %.2fs — press F" % [
			player.get_counter_window_type().to_upper(),
			player.get_counter_window_timer()
		]
		counter_label.modulate = Color(0.2, 1.0, 0.4)
	else:
		counter_label.text = ""

func _on_mechanic_triggered(mechanic_name: String, success: bool, offset_frames: int) -> void:
	var result: String = "SUCCESS" if success else "FAIL"
	last_mechanic_label.text = "%s — %s  (+%d frames)" % [mechanic_name.to_upper(), result, offset_frames]
	last_mechanic_label.modulate = Color(0.3, 1.0, 0.3) if success else Color(1.0, 0.3, 0.3)

func _on_posture_changed(new_value: float) -> void:
	posture_bar.value = new_value

func _on_toggle() -> void:
	panel.visible = not panel.visible
	toggle_btn.text = "▼ Debug" if not panel.visible else "▲ Debug"

func _build_sliders() -> void:
	var groups: Array[Dictionary] = [
		{
			"label": "── PLAYER ──",
			"fields": [["player_walk_speed", 1.0, 15.0, 0.1]]
		},
		{
			"label": "── IRIMI ──",
			"fields": [
				["irimi_window", 0.033, 0.5, 0.001],
				["irimi_step_distance", 0.3, 3.0, 0.05],
				["irimi_step_duration", 0.04, 0.4, 0.01],
				["irimi_posture_damage", 5.0, 100.0, 1.0],
				["irimi_stun_duration", 0.1, 3.0, 0.05],
			]
		},
		{
			"label": "── TENSHIN ──",
			"fields": [
				["tenshin_window", 0.05, 0.6, 0.001],
				["tenshin_step_distance", 0.3, 4.0, 0.05],
				["tenshin_step_duration", 0.05, 0.5, 0.01],
				["tenshin_followup_window", 0.1, 2.0, 0.05],
				["tenshin_bonus_mult", 1.0, 4.0, 0.1],
			]
		},
		{
			"label": "── TENKAN ──",
			"fields": [
				["tenkan_turn_angle", 90.0, 270.0, 5.0],
				["tenkan_turn_speed", 0.03, 0.5, 0.01],
				["tenkan_cooldown", 0.0, 1.5, 0.05],
			]
		},
		{
			"label": "── KAITEN ──",
			"fields": [
				["kaiten_window", 0.033, 0.5, 0.001],
				["kaiten_posture_damage", 2.0, 50.0, 1.0],
				["kaiten_counter_window", 0.1, 1.5, 0.05],
				["kaiten_penalty_frames", 0.0, 20.0, 1.0],
				["kaiten_reset_delay", 0.1, 2.0, 0.05],
			]
		},
		{
			"label": "── ENEMY ──",
			"fields": [
				["attack_interval", 0.5, 8.0, 0.1],
				["telegraph_duration", 0.1, 1.5, 0.05],
				["enemy_turn_speed", 30.0, 360.0, 5.0],
				["stagger_duration", 0.3, 5.0, 0.1],
				["posture_regen_delay", 0.5, 8.0, 0.1],
			]
		},
	]

	for group: Dictionary in groups:
		var section_label := Label.new()
		section_label.text = group["label"] as String
		section_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.2))
		sliders_container.add_child(section_label)

		for field_def: Array in group["fields"]:
			var field: String = field_def[0]
			var min_val: float = field_def[1]
			var max_val: float = field_def[2]
			var step: float = field_def[3]
			var current_val: float = params.get(field)

			var row := HBoxContainer.new()
			sliders_container.add_child(row)

			var name_lbl := Label.new()
			name_lbl.text = field.replace("_", " ")
			name_lbl.custom_minimum_size.x = 180
			name_lbl.add_theme_font_size_override("font_size", 10)
			row.add_child(name_lbl)

			var slider := HSlider.new()
			slider.min_value = min_val
			slider.max_value = max_val
			slider.step = step
			slider.value = current_val
			slider.custom_minimum_size.x = 120
			row.add_child(slider)

			var val_lbl := Label.new()
			val_lbl.text = "%.3f" % current_val
			val_lbl.custom_minimum_size.x = 50
			val_lbl.add_theme_font_size_override("font_size", 10)
			row.add_child(val_lbl)

			var reset_btn := Button.new()
			reset_btn.text = "R"
			reset_btn.custom_minimum_size.x = 24
			row.add_child(reset_btn)

			_slider_map[field] = slider
			_value_labels[field] = val_lbl

			var f: String = field  # capture for lambdas
			slider.value_changed.connect(func(v: float) -> void:
				params.set(f, v)
				(_value_labels[f] as Label).text = "%.3f" % v
			)
			reset_btn.pressed.connect(func() -> void:
				var def_val: float = default_params.get(f)
				params.set(f, def_val)
				(_slider_map[f] as HSlider).value = def_val
				(_value_labels[f] as Label).text = "%.3f" % def_val
			)

func _build_mode_buttons() -> void:
	var header := Label.new()
	header.text = "── ATTACK MODE ──"
	header.add_theme_color_override("font_color", Color(0.8, 0.8, 0.2))
	sliders_container.add_child(header)

	var row := HBoxContainer.new()
	sliders_container.add_child(row)
	var modes: Array[String] = ["CYCLE", "THRUST", "SWEEP", "HEAVY"]
	for i: int in range(modes.size()):
		var btn := Button.new()
		btn.text = modes[i]
		var mode_idx: int = i
		btn.pressed.connect(func() -> void:
			enemy.attack_mode = mode_idx as Enemy.AttackMode
		)
		row.add_child(btn)

func _build_preset_buttons() -> void:
	var header := Label.new()
	header.text = "── FEEL PRESETS ──"
	header.add_theme_color_override("font_color", Color(0.8, 0.8, 0.2))
	sliders_container.add_child(header)

	var row := HBoxContainer.new()
	sliders_container.add_child(row)

	var tight_btn := Button.new()
	tight_btn.text = "Tight (×0.7)"
	tight_btn.pressed.connect(func() -> void: _apply_window_multiplier(0.7))
	row.add_child(tight_btn)

	var default_btn := Button.new()
	default_btn.text = "Default"
	default_btn.pressed.connect(_apply_defaults)
	row.add_child(default_btn)

	var lenient_btn := Button.new()
	lenient_btn.text = "Lenient (×1.5)"
	lenient_btn.pressed.connect(func() -> void: _apply_window_multiplier(1.5))
	row.add_child(lenient_btn)

func _apply_window_multiplier(mult: float) -> void:
	var window_fields: Array[String] = [
		"irimi_window", "tenshin_window", "kaiten_window",
		"irimi_step_duration", "tenshin_step_duration",
		"tenkan_turn_speed", "telegraph_duration"
	]
	for field: String in window_fields:
		var new_val: float = (params.get(field) as float) * mult
		params.set(field, new_val)
		if _slider_map.has(field):
			(_slider_map[field] as HSlider).value = new_val
		if _value_labels.has(field):
			(_value_labels[field] as Label).text = "%.3f" % new_val

func _apply_defaults() -> void:
	for field: String in _slider_map.keys():
		var def_val: float = default_params.get(field)
		params.set(field, def_val)
		(_slider_map[field] as HSlider).value = def_val
		(_value_labels[field] as Label).text = "%.3f" % def_val
