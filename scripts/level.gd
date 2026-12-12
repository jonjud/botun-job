extends Node2D
class_name Level

signal cleared

@export var is_first_level : bool = false
@export var starting_weapons : Array[WeaponData] = []
@export_file("*.tscn") var next_level : String = ""   # empty = last level

@onready var enemies_node : Node2D = $Enemies
@onready var spawn : Marker2D = $PlayerSpawn
@onready var exit : Area2D = $Exit

var is_cleared : bool = false


func _ready() -> void:
	_setup_weapons()

	var player_node := get_tree().get_first_node_in_group("player") as Node2D
	if player_node != null:
		player_node.global_position = spawn.global_position
		$Camera2D.global_position = player_node.global_position

	# Hand the player to this level's enemies (bug 4 fix)
	for e in enemies_node.get_children():
		if e.has_method("set_target"):
			e.set_target(player_node)

	exit.hide()
	exit.monitoring = false
	exit.body_entered.connect(_on_exit_entered)

	SignalBus.player_died.connect(_on_player_died)
	SignalBus.enemy_died.connect(_on_enemy_died)
	if _count_alive() == 0:
		_open_exit()


func _setup_weapons() -> void:
	if is_first_level:
		GameManager.carried.clear()
		GameManager.carried_index = 0
	var loadout : Array[WeaponData] = GameManager.carried if not GameManager.carried.is_empty() else starting_weapons
	GameManager.weapons.clear()
	for d in loadout:
		GameManager.weapons.append(Weapon.new(d))
	GameManager.weapon_index = clampi(GameManager.carried_index, 0, maxi(GameManager.weapons.size() - 1, 0)) 
	GameManager.weapons_changed.emit()


# Count only enemies that live in THIS level (a Dummy elsewhere is ignored)
func _count_alive() -> int:
	var n : int = 0
	for e in enemies_node.get_children():
		if e.is_in_group("enemy"):   # a dead enemy removes itself from the group
			n += 1
	return n


func _on_enemy_died() -> void:
	if not is_cleared and _count_alive() == 0:
		_open_exit()


func _open_exit() -> void:
	is_cleared = true
	SignalBus.room_cleared.emit()
	cleared.emit()
	exit.show()
	# deferred: this can run inside a bullet's physics callback
	exit.set_deferred("monitoring", true)


func _on_exit_entered(body : Node2D) -> void:
	if not is_cleared or not body.is_in_group("player"):
		return
	exit.set_deferred("monitoring", false)
	if next_level != "":
		GameManager.save_loadout()
		get_tree().change_scene_to_file.call_deferred(next_level)
	else:
		_show_win()


func _show_win() -> void:
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.text = "YOU WIN"
	label.add_theme_font_size_override("font_size", 48)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	layer.add_child(label)
	add_child(layer)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().create_timer(3.0).timeout
	GameManager.carried.clear()
	get_tree().change_scene_to_file(GameManager.FIRST_LEVEL)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()


func _on_player_died() -> void:
	await get_tree().create_timer(0.6).timeout
	get_tree().reload_current_scene()
