extends Node2D

var enemies_left : int = 0	

func _ready() -> void:
	GameManager.weapons.clear()
	#use weapon refcounted to make the weapon as the script that have calculated and implemented required value what we do is just use them here
	GameManager.weapons.append(Weapon.new(preload("res://resource/weapon/banana_blasters.tres")))
	GameManager.weapons.append(Weapon.new(preload("res://resource/melee/vine_whip.tres")))
	GameManager.weapons_changed.emit()

	# Initialize the scene-owned camera at the player's spawn position.
	var player_node := get_tree().get_first_node_in_group("player") as Node2D
	if player_node != null:
		$Camera2D.global_position = player_node.global_position

	var p : WeaponPickup = preload("res://scenes/weapon_pickup.tscn").instantiate()
	p.setup(Weapon.new(preload("res://resource/weapon/cactus_shotgun.tres")))
	p.global_position = Vector2(300, 300)
	add_child(p)
	SignalBus.player_died.connect(_on_player_died)
	enemies_left = get_tree().get_nodes_in_group("enemy").size()
	SignalBus.enemy_died.connect(_on_enemy_died)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEvent:
		if event.is_action_pressed("restart"):
			get_tree().reload_current_scene()

func _on_player_died() -> void:
	await get_tree().create_timer(0.6).timeout
	get_tree().reload_current_scene()

func _on_enemy_died() -> void:
	enemies_left -= 1
	if enemies_left <= 0:
		SignalBus.room_cleared.emit()
		print("ROOM CLEAR")
