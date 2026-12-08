extends HBoxContainer

@onready var slots : Array = [$Slot0, $Slot1]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 10)
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 30)
	GameManager.weapons_changed.connect(refresh)
	refresh()

func refresh() -> void:
	for i in slots.size():
		var w : Weapon = null
		if i < GameManager.weapons.size():
			w = GameManager.weapons[i]
		slots[i].set_weapon(w)
		slots[i].set_selected(w != null and i == GameManager.weapon_index)
