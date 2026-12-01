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
## Optional directional animations ("idle", "run_up", "run_down", "run_left",
## "run_right"). When unset, the zombie shows `texture` and mirrors it for left.
@export var sprite_frames: SpriteFrames
