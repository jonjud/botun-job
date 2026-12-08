extends Area2D
class_name Bullet

var speed : float = 700.0
var damage : int = 5
var direction : Vector2 = Vector2.ZERO
var target_group : String = "enemy"
var ignore_group : String = "player"
var lifetime : float = 3.0
var pierce : bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

func _on_body_entered(body : Node2D) -> void:
	if body.is_in_group(ignore_group):
		return
	if body.is_in_group(target_group) and body.has_method("take_damage"):
		body.take_damage(damage)
		if pierce:
			return          # penetrate and not free itself
	queue_free()            # free itself if not penetrate
