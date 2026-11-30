@tool
class_name ZombieData
extends Resource

@export var zombie_name: String = "Shambler"
@export var max_hp: int = 1
@export var move_speed: float = 75.0
@export var xp_reward: int = 25
@export var coin_reward: int = 15
@export var chases_player: bool = false
@export var explodes_on_death: bool = false
@export var texture: Texture2D
