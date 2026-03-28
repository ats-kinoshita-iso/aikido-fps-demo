extends Node3D

@export var combat_params: CombatParams

@onready var player: Player = $Player
@onready var enemy: Enemy = $Enemy
@onready var debug_ui: DebugUI = $DebugUI

func _ready() -> void:
	# Duplicate so runtime edits don't mutate the .tres file on disk
	var live_params: CombatParams = combat_params.duplicate() as CombatParams
	var default_params: CombatParams = combat_params.duplicate() as CombatParams

	player.setup(live_params, enemy)
	enemy.setup(live_params, player)
	debug_ui.setup(live_params, player, enemy, default_params)

	# Connect enemy attack execution to player hit
	enemy.attack_executed.connect(_on_enemy_attack_executed)

func _on_enemy_attack_executed() -> void:
	# Only deal hit if player didn't successfully counter during the window
	# The enemy fires this after the attack state — player counters happen during TELEGRAPH
	# If player is still "inside" the window timing but didn't respond, it's a hit
	player.take_hit()
