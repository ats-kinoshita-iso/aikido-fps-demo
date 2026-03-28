class_name Enemy
extends CharacterBody3D

signal posture_changed(new_value: float)
signal attack_telegraphed(attack_type: String, duration: float)
signal attack_executed()

enum AttackType { THRUST, SWEEP, HEAVY }
enum State { IDLE, TELEGRAPH, ATTACK, RECOVERY, STAGGER }
enum AttackMode { CYCLE, THRUST_ONLY, SWEEP_ONLY, HEAVY_ONLY }

var params: CombatParams
var attack_mode: AttackMode = AttackMode.CYCLE

var _state: State = State.IDLE
var _posture: float = 0.0
var _posture_regen_timer: float = 0.0
var _state_timer: float = 0.0
var _current_attack: AttackType = AttackType.THRUST
var _cycle_index: int = 0
var _mesh: MeshInstance3D
var _material: StandardMaterial3D
var _player: Node3D

const ATTACK_SEQUENCE: Array[AttackType] = [AttackType.THRUST, AttackType.SWEEP, AttackType.HEAVY]

func setup(p: CombatParams, player: Node3D) -> void:
	params = p
	_player = player

func _ready() -> void:
	_mesh = $Mesh
	_material = StandardMaterial3D.new()
	_material.albedo_color = Color(0.4, 0.4, 0.8)
	_mesh.material_override = _material
	_state_timer = params.attack_interval if params else 2.5

func _physics_process(delta: float) -> void:
	if not params or not _player:
		return

	_rotate_toward_player(delta)
	_update_posture_regen(delta)
	_update_state(delta)

func _rotate_toward_player(delta: float) -> void:
	if _state == State.STAGGER:
		return
	var dir: Vector3 = (_player.global_position - global_position)
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		return
	var target_angle: float = atan2(dir.x, dir.z)
	var current_angle: float = rotation.y
	var max_rot: float = deg_to_rad(params.enemy_turn_speed) * delta
	rotation.y = lerp_angle(current_angle, target_angle, clampf(max_rot / absf(angle_difference(current_angle, target_angle) + 0.0001), 0.0, 1.0))

func _update_posture_regen(delta: float) -> void:
	if _posture > 0.0:
		_posture_regen_timer += delta
		if _posture_regen_timer >= params.posture_regen_delay:
			_posture = 0.0
			posture_changed.emit(_posture)

func _update_state(delta: float) -> void:
	_state_timer -= delta
	match _state:
		State.IDLE:
			if _state_timer <= 0.0:
				_begin_telegraph()
		State.TELEGRAPH:
			if _state_timer <= 0.0:
				_begin_attack()
		State.ATTACK:
			if _state_timer <= 0.0:
				_set_state(State.RECOVERY, 0.4)
				_material.albedo_color = Color(0.4, 0.4, 0.8)
				attack_executed.emit()
		State.RECOVERY:
			if _state_timer <= 0.0:
				_set_state(State.IDLE, params.attack_interval)
		State.STAGGER:
			if _state_timer <= 0.0:
				_set_state(State.IDLE, params.attack_interval)
				_material.albedo_color = Color(0.4, 0.4, 0.8)

func _begin_telegraph() -> void:
	_current_attack = _pick_next_attack()
	_set_state(State.TELEGRAPH, params.telegraph_duration)
	match _current_attack:
		AttackType.THRUST:
			_material.albedo_color = Color(0.2, 0.4, 1.0)
		AttackType.SWEEP:
			_material.albedo_color = Color(1.0, 0.5, 0.1)
		AttackType.HEAVY:
			_material.albedo_color = Color(1.0, 0.15, 0.15)
	attack_telegraphed.emit(_attack_type_name(_current_attack), params.telegraph_duration)

func _begin_attack() -> void:
	_set_state(State.ATTACK, 0.3)
	_material.albedo_color = _material.albedo_color.lightened(0.3)

func _pick_next_attack() -> AttackType:
	match attack_mode:
		AttackMode.THRUST_ONLY:
			return AttackType.THRUST
		AttackMode.SWEEP_ONLY:
			return AttackType.SWEEP
		AttackMode.HEAVY_ONLY:
			return AttackType.HEAVY
		_:
			var t: AttackType = ATTACK_SEQUENCE[_cycle_index % ATTACK_SEQUENCE.size()]
			_cycle_index += 1
			return t

func _set_state(s: State, duration: float) -> void:
	_state = s
	_state_timer = duration

func _attack_type_name(t: AttackType) -> String:
	match t:
		AttackType.THRUST: return "THRUST"
		AttackType.SWEEP: return "SWEEP"
		AttackType.HEAVY: return "HEAVY"
	return "UNKNOWN"

func get_current_attack_type() -> String:
	return _attack_type_name(_current_attack)

func is_window_open() -> bool:
	return _state == State.TELEGRAPH

func is_irimi_valid() -> bool:
	return _state == State.TELEGRAPH and _current_attack == AttackType.THRUST

func get_window_time_remaining() -> float:
	if _state == State.TELEGRAPH:
		return _state_timer
	return 0.0

func get_window_total() -> float:
	return params.telegraph_duration

func apply_posture_damage(amount: float) -> void:
	if _state == State.STAGGER:
		return
	_posture = minf(_posture + amount, 100.0)
	_posture_regen_timer = 0.0
	posture_changed.emit(_posture)
	if _posture >= 100.0:
		apply_stun(params.stagger_duration)

func apply_stun(duration: float) -> void:
	_posture = 0.0
	posture_changed.emit(_posture)
	_set_state(State.STAGGER, duration)
	_material.albedo_color = Color(0.8, 0.8, 0.1)

func get_posture() -> float:
	return _posture

func get_state_name() -> String:
	match _state:
		State.IDLE: return "IDLE"
		State.TELEGRAPH: return "TELEGRAPH"
		State.ATTACK: return "ATTACK"
		State.RECOVERY: return "RECOVERY"
		State.STAGGER: return "STAGGER"
	return "UNKNOWN"
