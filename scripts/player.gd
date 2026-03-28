class_name Player
extends CharacterBody3D

signal mechanic_triggered(mechanic_name: String, success: bool, timing_offset_frames: int)
signal counter_window_opened(mechanic_name: String, duration: float)

var params: CombatParams
var enemy: Enemy

@onready var camera: Camera3D = $Camera3D
@onready var audio_success: AudioStreamPlayer = $AudioSuccess
@onready var audio_fail: AudioStreamPlayer = $AudioFail
@onready var audio_window: AudioStreamPlayer = $AudioWindow
@onready var audio_penalty: AudioStreamPlayer = $AudioPenalty

# State
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _mouse_sensitivity: float = 0.002
var _camera_pitch: float = 0.0

# Technique window tracking
var _window_open: bool = false
var _window_timer: float = 0.0
var _window_total: float = 0.0
var _was_window_open: bool = false

# Counter window tracking
var _counter_window_active: bool = false
var _counter_window_timer: float = 0.0
var _counter_window_type: String = ""
var _counter_bonus_mult: float = 1.0

# Tenkan state
var _tenkan_cooldown_timer: float = 0.0
var _tenkan_active: bool = false
var _tenkan_timer: float = 0.0
var _tenkan_start_y: float = 0.0
var _tenkan_target_y: float = 0.0

# Irimi / Tenshin displacement
var _stepping: bool = false
var _step_timer: float = 0.0
var _step_duration: float = 0.1
var _step_velocity: Vector3 = Vector3.ZERO

# Kaiten spam penalty
var _kaiten_penalty_frames: int = 0
var _kaiten_reset_timer: float = 0.0
var _kaiten_penalty_active: bool = false

# Last mechanic info for DebugUI
var last_mechanic_name: String = ""
var last_mechanic_success: bool = false
var last_mechanic_offset_frames: int = 0
var window_type_label: String = ""

func setup(p: CombatParams, e: Enemy) -> void:
	params = p
	enemy = e
	enemy.attack_telegraphed.connect(_on_enemy_telegraphed)
	enemy.attack_executed.connect(_on_enemy_attacked)

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_setup_audio()

func _setup_audio() -> void:
	for node in [$AudioSuccess, $AudioFail, $AudioWindow, $AudioPenalty]:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = 22050.0
		gen.buffer_length = 0.1
		node.stream = gen

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * _mouse_sensitivity)
		_camera_pitch = clampf(_camera_pitch - event.relative.y * _mouse_sensitivity, -PI / 2.2, PI / 2.2)
		camera.rotation.x = _camera_pitch
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _physics_process(delta: float) -> void:
	if not params or not enemy:
		return

	_update_timers(delta)
	_handle_movement(delta)
	_handle_tenkan(delta)
	_handle_technique_input()
	_handle_followup_input()
	_handle_kaiten_reset(delta)
	move_and_slide()

func _update_timers(delta: float) -> void:
	# Sync window state from enemy
	_was_window_open = _window_open
	_window_open = enemy.is_window_open()
	_window_timer = enemy.get_window_time_remaining()
	_window_total = enemy.get_window_total()
	window_type_label = enemy.get_current_attack_type() if _window_open else ""

	# If window just opened, play audio cue
	if _window_open and not _was_window_open:
		_play_tone(audio_window, 440.0, 0.08)

	# Counter window
	if _counter_window_active:
		_counter_window_timer -= delta
		if _counter_window_timer <= 0.0:
			_counter_window_active = false

	# Tenkan cooldown
	if _tenkan_cooldown_timer > 0.0:
		_tenkan_cooldown_timer -= delta

	# Step displacement
	if _stepping:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_stepping = false
			_step_velocity = Vector3.ZERO

func _handle_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	if _stepping:
		velocity.x = _step_velocity.x
		velocity.z = _step_velocity.z
		return

	if _tenkan_active:
		velocity.x = 0.0
		velocity.z = 0.0
		return

	var input_dir := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_forward", "move_back")
	)
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	if direction.length() > 0.0:
		velocity.x = direction.x * params.player_walk_speed
		velocity.z = direction.z * params.player_walk_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, params.player_walk_speed)
		velocity.z = move_toward(velocity.z, 0.0, params.player_walk_speed)

func _handle_tenkan(_delta: float) -> void:
	if not _tenkan_active:
		return
	var t: float = clampf(1.0 - (_tenkan_timer / params.tenkan_turn_speed), 0.0, 1.0)
	rotation.y = lerp_angle(_tenkan_start_y, _tenkan_target_y, t)
	_tenkan_timer -= get_physics_process_delta_time()
	if _tenkan_timer <= 0.0:
		rotation.y = _tenkan_target_y
		_tenkan_active = false

func _handle_technique_input() -> void:
	var rmb: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var fwd: bool = Input.is_action_pressed("move_forward")
	var back: bool = Input.is_action_pressed("move_back")
	var left_held: bool = Input.is_action_pressed("move_left")
	var right_held: bool = Input.is_action_pressed("move_right")

	# Tenkan — SPACE, no RMB needed
	if Input.is_action_just_pressed("tenkan") and _tenkan_cooldown_timer <= 0.0 and not _tenkan_active:
		_do_tenkan()
		return

	# RMB just pressed this frame — read directional and resolve technique
	if Input.is_action_just_pressed("technique"):
		if back:
			# Tenshin
			_attempt_tenshin(left_held, right_held)
		elif fwd:
			# Irimi
			_attempt_irimi()
		else:
			# Kaiten — no directional
			_attempt_kaiten()

func _attempt_irimi() -> void:
	if not _window_open:
		_emit_mechanic("irimi", false, 0)
		_play_tone(audio_fail, 110.0, 0.15)
		return
	if not enemy.is_irimi_valid():
		_emit_mechanic("irimi", false, 0)
		_play_tone(audio_fail, 110.0, 0.15)
		return
	var offset_frames: int = _timing_offset_frames()
	if offset_frames < 0:
		# Pressed too late (window already passed — shouldn't happen since we check is_window_open)
		_emit_mechanic("irimi", false, 0)
		_play_tone(audio_fail, 110.0, 0.15)
		return
	# Success — step forward
	var forward_dir: Vector3 = -transform.basis.z
	forward_dir.y = 0.0
	forward_dir = forward_dir.normalized()
	_begin_step(forward_dir * params.irimi_step_distance, params.irimi_step_duration)
	enemy.apply_posture_damage(params.irimi_posture_damage)
	enemy.apply_stun(params.irimi_stun_duration)
	_emit_mechanic("irimi", true, offset_frames)
	_play_tone(audio_success, 880.0, 0.12)

func _attempt_tenshin(left_held: bool, right_held: bool) -> void:
	if not _window_open:
		_emit_mechanic("tenshin", false, 0)
		_play_tone(audio_fail, 110.0, 0.15)
		return
	var offset_frames: int = _timing_offset_frames()
	# Determine lateral component
	var lateral: float = 0.0
	if left_held and not right_held:
		lateral = -1.0
	elif right_held and not left_held:
		lateral = 1.0
	var back_dir: Vector3 = transform.basis.z  # positive Z = backward in Godot
	back_dir.y = 0.0
	var right_dir: Vector3 = transform.basis.x
	right_dir.y = 0.0
	var step_dir: Vector3 = (back_dir + right_dir * lateral).normalized()
	_begin_step(step_dir * params.tenshin_step_distance, params.tenshin_step_duration)
	# Open followup window
	_open_counter_window("tenshin", params.tenshin_followup_window, params.tenshin_bonus_mult)
	_emit_mechanic("tenshin", true, offset_frames)
	_play_tone(audio_success, 660.0, 0.1)

func _attempt_kaiten() -> void:
	if not _window_open:
		# Spam penalty
		_kaiten_penalty_frames += params.kaiten_penalty_frames
		_kaiten_penalty_active = true
		_kaiten_reset_timer = 0.0
		_emit_mechanic("kaiten", false, 0)
		_play_tone(audio_penalty, 220.0, 0.08)
		return
	var effective_window: float = params.kaiten_window - (_kaiten_penalty_frames / 60.0)
	effective_window = maxf(effective_window, 2.0 / 60.0)
	var time_remaining: float = _window_timer
	var time_elapsed_in_window: float = _window_total - time_remaining
	if time_elapsed_in_window > effective_window:
		# Too late within the window (spam penalty ate into it)
		_kaiten_penalty_frames += params.kaiten_penalty_frames
		_kaiten_reset_timer = 0.0
		_emit_mechanic("kaiten", false, 0)
		_play_tone(audio_penalty, 220.0, 0.08)
		return
	var offset_frames: int = int(time_elapsed_in_window * 60.0)
	# Perfect timing bonus: freeze frame feel
	var is_perfect: bool = time_elapsed_in_window <= (effective_window * 0.25)
	enemy.apply_posture_damage(params.kaiten_posture_damage)
	_open_counter_window("kaiten", params.kaiten_counter_window, 1.0)
	# Reset spam penalty on success
	_kaiten_penalty_frames = 0
	_kaiten_penalty_active = false
	_kaiten_reset_timer = 0.0
	_emit_mechanic("kaiten", true, offset_frames)
	if is_perfect:
		_play_tone(audio_success, 1200.0, 0.06)
	else:
		_play_tone(audio_success, 880.0, 0.1)

func _do_tenkan() -> void:
	_tenkan_active = true
	_tenkan_start_y = rotation.y
	_tenkan_target_y = rotation.y + deg_to_rad(params.tenkan_turn_angle)
	_tenkan_timer = params.tenkan_turn_speed
	_tenkan_cooldown_timer = params.tenkan_cooldown
	_emit_mechanic("tenkan", true, 0)
	_play_tone(audio_success, 550.0, 0.08)

func _handle_followup_input() -> void:
	if not _counter_window_active:
		return
	if Input.is_action_just_pressed("followup"):
		var damage: float = 20.0 * _counter_bonus_mult
		enemy.apply_posture_damage(damage)
		_counter_window_active = false
		_play_tone(audio_success, 1000.0, 0.1)

func _handle_kaiten_reset(delta: float) -> void:
	if _kaiten_penalty_active and _kaiten_penalty_frames > 0:
		_kaiten_reset_timer += delta
		if _kaiten_reset_timer >= params.kaiten_reset_delay:
			_kaiten_penalty_frames = 0
			_kaiten_penalty_active = false
			_kaiten_reset_timer = 0.0

func _begin_step(direction: Vector3, duration: float) -> void:
	_stepping = true
	_step_duration = duration
	_step_timer = duration
	_step_velocity = direction / duration

func _open_counter_window(mechanic: String, duration: float, mult: float) -> void:
	_counter_window_active = true
	_counter_window_timer = duration
	_counter_window_type = mechanic
	_counter_bonus_mult = mult
	counter_window_opened.emit(mechanic, duration)

func _timing_offset_frames() -> int:
	# How many frames into the window we are (0 = just opened)
	var elapsed: float = _window_total - _window_timer
	return int(elapsed * 60.0)

func _emit_mechanic(name: String, success: bool, offset: int) -> void:
	last_mechanic_name = name
	last_mechanic_success = success
	last_mechanic_offset_frames = offset
	mechanic_triggered.emit(name, success, offset)

func take_hit() -> void:
	# Visual feedback only — no health in MVP
	_play_tone(audio_fail, 80.0, 0.2)

func get_counter_window_active() -> bool:
	return _counter_window_active

func get_counter_window_timer() -> float:
	return _counter_window_timer

func get_counter_window_type() -> String:
	return _counter_window_type

func get_kaiten_penalty_frames() -> int:
	return _kaiten_penalty_frames

func is_window_open() -> bool:
	return _window_open

func get_window_type() -> String:
	return window_type_label

# Procedural tone generation
func _play_tone(player: AudioStreamPlayer, freq: float, duration: float) -> void:
	var gen := player.stream as AudioStreamGenerator
	if gen == null:
		return
	player.play()
	var pb := player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames: int = int(gen.mix_rate * duration)
	var phase: float = 0.0
	var increment: float = freq / gen.mix_rate
	for i: int in range(frames):
		var envelope: float = 1.0 - float(i) / float(frames)
		var sample: float = sin(phase * TAU) * envelope * 0.4
		pb.push_frame(Vector2(sample, sample))
		phase = fmod(phase + increment, 1.0)
