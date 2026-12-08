extends Area2D
class_name WeaponPickup

var weapon : Weapon

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func setup(w : Weapon) -> void:
	weapon = w
	$Sprite2D.texture = weapon.data.weapon_sprite

func _on_body_entered(body : Node2D) -> void:
	if body.is_in_group("player"):
		body.nearby_pickup = self

func _on_body_exited(body : Node2D) -> void:
	if body.is_in_group("player") and body.nearby_pickup == self:
		body.nearby_pickup = null
