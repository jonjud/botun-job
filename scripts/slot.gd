extends Control
class_name HotbarSlot

const NEON_A := Color("ff2bd6")   # ชมพู
const NEON_B := Color("00f0ff")   # ฟ้า
const YELLOW := Color("fff200")

@onready var icon : TextureRect = $Icon
@onready var ammo_label : Label = $AmmoLabel

var weapon : Weapon = null
var selected : bool = false
var time : float = 0.0

var selected_t : float = 0.0:
	set(v):
		selected_t = v
		_apply_look()
var punch : float = 0.0:
	set(v):
		punch = v
		_apply_look()

func _ready() -> void:
	custom_minimum_size = Vector2(32, 32)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(func(): pivot_offset = size / 2.0)

	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, -10)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ammo_label.add_theme_font_size_override("font_size", 8)
	ammo_label.add_theme_constant_override("outline_size", 3)
	ammo_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_apply_look()

func _apply_look() -> void:
	scale = Vector2.ONE * (1.0 + 0.2 * selected_t + 0.25 * punch)
	modulate.a = lerpf(0.55, 1.0, selected_t)

func set_weapon(w : Weapon) -> void:
	if weapon and weapon.ammo_changed.is_connected(_on_ammo_changed):
		weapon.ammo_changed.disconnect(_on_ammo_changed)
	weapon = w
	if w == null:
		icon.texture = null
		ammo_label.text = ""
		return
	icon.texture = w.data.weapon_sprite
	w.ammo_changed.connect(_on_ammo_changed)
	_update_ammo()

func _on_ammo_changed() -> void:
	_update_ammo()
	_kick()

func _update_ammo() -> void:
	if weapon == null:
		return
	# Melee has no ammo, so show nothing
	if weapon.is_melee():
		ammo_label.text = ""
	else:
		if weapon.is_reloading():
			ammo_label.text = "Reloading"
		else:
			ammo_label.text = "%d/%d" % [weapon.ammo, weapon.reserve]

func _kick() -> void:
	punch = 1.0
	create_tween().tween_property(self, "punch", 0.0, 0.15)

func set_selected(on : bool) -> void:
	if on == selected:
		return
	selected = on
	var t := create_tween()
	t.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "selected_t", 1.0 if on else 0.0, 0.18)
	if on:
		_kick()

func _process(delta: float) -> void:
	time += delta
	if weapon:
		var low : bool = not weapon.is_melee() and weapon.ammo <= weapon.data.max_ammo / 4
		ammo_label.modulate = Color.RED if (low and sin(time * 16.0) > 0.0) else Color.WHITE
	queue_redraw()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var pulse : float = 0.5 + 0.5 * sin(time * 10.0)
	# เงาแข็ง ๆ (ชมพูถ้าเลือก ดำถ้าไม่เลือก)
	var sh : Color = NEON_A if selected_t > 0.5 else Color.BLACK
	draw_rect(Rect2(Vector2(3, 3), size), Color(sh, 0.8))
	# พื้นหลังม่วงเข้ม
	draw_rect(r, Color(0.06, 0.0, 0.12, 0.9))
	if weapon == null:
		draw_rect(r, Color(1, 1, 1, 0.15), false, 1.0)
		return
	# กรอบ: ฟ้า → (เหลือง/ชมพู กะพริบ) ตอนเลือก
	var edge : Color = NEON_B.lerp(YELLOW.lerp(NEON_A, pulse), selected_t)
	draw_rect(r, edge, false, 1.0 + selected_t)
	if selected_t > 0.0:
		draw_rect(r.grow(3.0 * selected_t), Color(NEON_A, selected_t), false, 1.0)

	# แถบรีโหลด
	if weapon.is_reloading():
		var f : float = 1.0 - weapon.reload_left / weapon.data.reload_time
		draw_rect(Rect2(0, size.y - 3, size.x * f, 3), YELLOW)
