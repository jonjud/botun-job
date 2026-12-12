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

var carried_index : int = 0   # which slot was selected when the level ended
var current_stage : int = 1
var weapon_index : int = 0

const FIRST_LEVEL : String = "res://scenes/levels/level_01.tscn"
var carried : Array[WeaponData] = []# loadout carried into the next level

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
	carried.clear()
	carried_index = 0
	current_stage = 1

func switch_weapon(index : int) -> void:
	if index < 0 or index >= weapons.size() or index == weapon_index:
		return
	weapon_index = index
	weapons_changed.emit()

func save_loadout() -> void:
	carried.clear()
	for w in weapons:
		carried.append(w.data)
	carried_index = weapon_index
