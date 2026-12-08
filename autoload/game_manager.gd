extends Node
#GameManager Autoload

signal weapons_changed

var to_keep : Dictionary =  {
	"max hp" : 100,
	"max stamina" : 100,
	"money" : 0,
}

const DIRS = ["right", "down_right", "down", "down_left",
	"left", "up_left", "up", "up_right"]

var weapons : Array = []

var current_stage : int = 1
var weapon_index : int = 0

func current_weapon() -> Weapon:
	if weapons.is_empty():
		return null
	return weapons[weapon_index] #return what is usin and hussin

func reset_all() -> void:
	to_keep = {
		"max hp": 100,
		"max stamina": 100,
		"money": 0,
	}
	weapons.clear()
	current_stage = 1

func switch_weapon(index : int) -> void:
	if index < 0 or index >= weapons.size() or index == weapon_index:
		return
	weapon_index = index
	weapons_changed.emit()
