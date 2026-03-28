class_name CombatParams
extends Resource

# Player
@export var player_walk_speed: float = 5.0

# Irimi — step aggressively INTO a thrust attack
@export var irimi_window: float = 0.133
@export var irimi_step_distance: float = 1.2
@export var irimi_step_duration: float = 0.12
@export var irimi_posture_damage: float = 45.0
@export var irimi_stun_duration: float = 1.2

# Tenshin — step back / diagonally off the attack line
@export var tenshin_window: float = 0.25
@export var tenshin_step_distance: float = 1.5
@export var tenshin_step_duration: float = 0.18
@export var tenshin_followup_window: float = 0.5
@export var tenshin_bonus_mult: float = 1.5

# Tenkan — rapid 180 turn, available anytime
@export var tenkan_turn_angle: float = 180.0
@export var tenkan_turn_speed: float = 0.12
@export var tenkan_cooldown: float = 0.4

# Kaiten — standing parry / deflect in place
@export var kaiten_window: float = 0.2
@export var kaiten_posture_damage: float = 15.0
@export var kaiten_counter_window: float = 0.4
@export var kaiten_penalty_frames: int = 4
@export var kaiten_reset_delay: float = 0.5

# Enemy
@export var attack_interval: float = 2.5
@export var telegraph_duration: float = 0.5
@export var enemy_turn_speed: float = 120.0
@export var stagger_duration: float = 2.0
@export var posture_regen_delay: float = 3.0
