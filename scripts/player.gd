extends CharacterBody2D

var speed: float = 200.0
var accel: float = 800.0
var frict: float = 1200.0

var hp: int
var stamina: int

#gunrunner
var fire_rate : float
var firing_cooldown : float = 0.0
@export var bullet_scene : PackedScene
const MAX_WEAPONS : int = 2
var nearby_pickup : WeaponPickup = null
const ENEMY_RADIUS : float = 12.0   # ขนาดศัตรูคร่าวๆ ให้ขอบโดนแล้วรู้สึกแฟร์
const WALL_MASK : int = 1

@export_group("Juice")
@export var debug_melee : bool = false        # เปิดเพื่อดูกล่อง hitbox ฟัน
@export var blood_color : Color = Color(0.65, 0.02, 0.05)
@export var floor_fx_z : int = -1             # เลือด/ปลอกกระสุน/ศพ (ตั้ง TileMap พื้น z_index = -10)
@export var look_ahead : float = 0.18         # กล้องเลื่อนไปทางเมาส์กี่ส่วนของระยะ
@export var look_ahead_max : float = 90.0
@export var gun_recoil : float = 70.0         # แรงถีบตัวถอยหลังตอนยิง
@export var melee_lunge : float = 180.0       # ก้าวพุ่งไปข้างหน้าตอนฟัน
@export var shoot_sfx : AudioStream
@export var swing_sfx : AudioStream
@export var dry_sfx : AudioStream
@export var reload_sfx : AudioStream
@export var pickup_sfx : AudioStream
@export var death_sfx : AudioStream

#debugging melee
var dbg_dir : Vector2 = Vector2.RIGHT
var dbg_w : Weapon = null
var dbg_t : float = 0.0

#Animatoon
@onready var sprite : AnimatedSprite2D = $AnimatedSprite2D
var spare_idx_for_shooting : int
var is_shooting : bool = false

var dead : bool = false
var dry_left : float = 0.0
var sprite_base_scale : Vector2
var punch_tween : Tween


func _ready() -> void:
	add_to_group("player")
	var shada :ShaderMaterial = ShaderMaterial.new()
	shada.shader = preload("res://assets/anims/materials/outliner.gdshader")
	hp = GameManager.to_keep["max hp"]
	stamina = GameManager.to_keep["max stamina"]
	sprite.animation_finished.connect(_on_animation_finished)
	shada.set_shader_parameter("outline_color",Color.AQUAMARINE)
	shada.set_shader_parameter("outline_width" ,2.0)
	sprite.material = shada
	sprite_base_scale = sprite.scale


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reload"):
		var w : Weapon = GameManager.current_weapon()
		if w:
			_try_reload(w)
	if event.is_action_pressed("interact") and nearby_pickup:
		pick_up(nearby_pickup)
	if event.is_action_pressed("weapon_1"):
		GameManager.switch_weapon(0)
	elif event.is_action_pressed("weapon_2"):
		GameManager.switch_weapon(1)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP \
		or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			GameManager.switch_weapon(1 - GameManager.weapon_index)


func handle_movement(delta: float) -> void:
	var dir = Input.get_vector(
		"move_left","move_right",
		"move_up",  "move_down")
	var aim_dir : Vector2 = (get_global_mouse_position() - global_position).normalized()
	# idx = ทิศ 0-7 ใน GameManager.DIRS (เริ่มจากขวา หมุนตามเข็ม)
	var idx = posmod(roundi(aim_dir.angle() / (TAU / 8.0)),8)
	spare_idx_for_shooting = idx

	var state : String
	if dir != Vector2.ZERO :
		state = "walk"
		velocity = velocity.move_toward(
			speed * dir,
			accel * delta)
	else:
		state = "idle"
		velocity = velocity.move_toward(
			dir,
			frict * delta)
	if not is_shooting:
		sprite.play(state + "_" + GameManager.DIRS[idx])


func _on_animation_finished() -> void:
	is_shooting = false


func take_damage(_amount: int) -> void:
	die()

func remove_hp(_amount: int) -> void:
	die() # One-shot ded


func die() -> void:
	if dead:
		return
	dead = true
	var dir : Vector2 = _hit_dir()
	Fx.blood(self, global_position, dir, blood_color, floor_fx_z)
	_spawn_corpse(dir)
	Fx.sfx(self, death_sfx, global_position)
	Fx.hit_stop(self, 0.15)
	SignalBus.player_died.emit()
	queue_free()


# เลือดกระเด็นออกจากศัตรูที่อยู่ใกล้สุด (ไม่ต้องแก้ฝั่ง enemy)
func _hit_dir() -> Vector2:
	var best : Node2D = null
	var best_d : float = 120.0 * 120.0
	for e in get_tree().get_nodes_in_group("enemy"):
		var n := e as Node2D
		if n == null:
			continue
		var d : float = global_position.distance_squared_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	if best:
		return (global_position - best.global_position).normalized()
	return Vector2.RIGHT.rotated(randf() * TAU)


# ศพผู้เล่นนอนค้างพื้น
func _spawn_corpse(dir: Vector2) -> void:
	var tex : Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return
	var c := Sprite2D.new()
	c.texture = tex
	c.centered = sprite.centered
	c.offset = sprite.offset
	c.flip_h = sprite.flip_h
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	c.modulate = Color(0.6, 0.4, 0.4)
	c.z_index = floor_fx_z
	c.rotation = randf_range(-0.6, 0.6)
	get_tree().current_scene.add_child(c)
	c.global_position = global_position
	c.global_scale = sprite.global_scale
	var t := c.create_tween()
	t.tween_property(c, "global_position", global_position + dir * 14.0, 0.2) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)


func _physics_process(delta: float) -> void:
	if dbg_t > 0.0:
		dbg_t -= delta
		queue_redraw()
	if dry_left > 0.0:
		dry_left -= delta

	handle_movement(delta)
	move_and_slide()
	_update_camera(delta)

	var w : Weapon = GameManager.current_weapon()
	if w == null:
		return
	w.tick(delta)
	var holding := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if holding and w.can_fire():
		if w.is_melee():
			melee_attack(w)
		else:
			fire(w)
	elif holding and not w.is_melee() and w.ammo < w.data.ammo_per_firing:
		if w.reserve > 0:
			_try_reload(w)   # แมกว่าง + ยังถือปุ่มอยู่ = รีโหลดอัตโนมัติ
		elif dry_left <= 0.0:
			dry_left = 0.35
			Fx.sfx(self, dry_sfx, global_position)   # ไม่มีกระสุนเหลือเลย: เสียงแช๊ก


# Camera look-ahead follows the player while the camera itself remains scene-owned.
func _update_camera(delta: float) -> void:
	var cam : Camera2D = get_viewport().get_camera_2d()
	if cam == null:
		return

	# The camera belongs to the gameplay scene, not the player.
	# Follow in global coordinates so it survives when the player is freed.
	var look_offset : Vector2 = ((get_global_mouse_position() - global_position) * look_ahead).limit_length(look_ahead_max)
	var target : Vector2 = global_position + look_offset
	cam.global_position = cam.global_position.lerp(target, 1.0 - exp(-8.0 * delta))


func _try_reload(w : Weapon) -> void:
	var was : bool = w.is_reloading()
	w.start_reload()
	if not was and w.is_reloading():
		Fx.sfx(self, reload_sfx, global_position, 0.05)


# ---------------------------------------------------------------- RANGED

func fire(w : Weapon) -> void:
	var base : Vector2 = (get_global_mouse_position() - global_position).normalized()
	if not WeaponFiring.fire_ranged(self, w, bullet_scene, base, "player", "enemy"):
		return
	_play_attack_anim(w)
	_gun_juice(w, base)


# แฟลชปากกระบอก + ปลอกกระสุน + แรงถีบ + กล้องกระตุก (ลูกซองหลายเม็ดแรงขึ้น)
func _gun_juice(w : Weapon, dir : Vector2) -> void:
	var power : float = minf(1.0 + 0.4 * float(w.data.pellets - 1), 2.5)
	Fx.muzzle_flash(self, global_position + dir * 20.0, dir)
	Fx.shell(self, global_position + dir * 6.0, dir, floor_fx_z)
	velocity -= dir * gun_recoil * power
	Fx.kick(self, -dir * 5.0 * power, 0.12)
	_punch_sprite(Vector2(1.12, 0.9), 0.08)
	Fx.sfx(self, shoot_sfx, global_position)


# ---------------------------------------------------------------- PICKUP

func pick_up(p : WeaponPickup) -> void:
	var w : Weapon = p.weapon
	var pos : Vector2 = p.global_position
	p.queue_free()
	nearby_pickup = null
	if GameManager.weapons.size() < MAX_WEAPONS:
		GameManager.weapons.append(w)
		GameManager.weapon_index = GameManager.weapons.size() - 1
	else:
		var old : Weapon = GameManager.weapons[GameManager.weapon_index]
		GameManager.weapons[GameManager.weapon_index] = w
		drop_weapon(old, pos)
	GameManager.weapons_changed.emit()
	Fx.sfx(self, pickup_sfx, global_position, 0.05)
	_punch_sprite(Vector2(1.1, 0.92), 0.1)


func drop_weapon(w : Weapon, pos : Vector2) -> void:
	var d : WeaponPickup = preload("res://scenes/weapon_pickup.tscn").instantiate()
	d.setup(w)
	d.global_position = pos
	get_tree().current_scene.add_child(d)


# ---------------------------------------------------------------- MELEE

# Plays "<prefix><direction>", e.g. "fire_left" or "hit_up_right".
func _play_attack_anim(w : Weapon) -> void:
	var anim_name : String = w.data.anim_prefix + GameManager.DIRS[spare_idx_for_shooting]
	if sprite.sprite_frames.has_animation(anim_name):
		is_shooting = true
		sprite.play(anim_name)


func melee_attack(w : Weapon) -> void:
	w.on_fired()
	_play_attack_anim(w)
	var dir : Vector2 = (get_global_mouse_position() - global_position).normalized()
	if debug_melee:
		dbg_dir = dir
		dbg_w = w
		dbg_t = 0.2
	# สั่นเบาๆ ก่อน ถ้าฟันโดน shake ตอนศัตรูตายจะทับอันนี้
	Fx.shake(self, 1.5, 0.08)
	for e in get_tree().get_nodes_in_group("enemy"):
		var to_enemy : Vector2 = e.global_position - global_position
		if not w.can_hit(dir, to_enemy, ENEMY_RADIUS):
			continue
		if not _has_clear_line_to(e):
			continue
		# Hotline Miami style: โดนทีเดียวตาย
		if e.has_method("take_damage"):
			e.take_damage(1)
	_spawn_melee_fx(w, dir)
	# ก้าวตามแรงฟัน
	velocity += dir * melee_lunge
	_punch_sprite(Vector2(1.2, 0.85), 0.1)
	Fx.sfx(self, swing_sfx, global_position)


# Spawns a short-lived slash sprite (ถ้า melee_fx ว่างจะไม่ทำอะไร)
func _spawn_melee_fx(w : Weapon, dir : Vector2) -> void:
	if w.data.melee_fx == null:
		return
	var fx := Sprite2D.new()
	var frame_w : float = w.data.melee_fx.get_width() / float(w.data.melee_fx_frames)
	var frame_h : float = w.data.melee_fx.get_height()

	fx.texture = w.data.melee_fx
	fx.hframes = w.data.melee_fx_frames
	fx.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fx.centered = false
	fx.offset = Vector2(0.0, -frame_h / 2.0)
	fx.global_position = global_position
	fx.rotation = dir.angle()
	fx.scale.x = w.data.melee_range / frame_w
	get_tree().current_scene.add_child(fx)
	var t := fx.create_tween()
	t.tween_property(fx, "frame", w.data.melee_fx_frames - 1, 0.12).from(0)
	t.tween_callback(fx.queue_free)


# ตัวยืด/หดชั่วขณะแล้วเด้งกลับ (ใช้ตอนยิง ฟัน เก็บของ)
func _punch_sprite(s : Vector2, t : float) -> void:
	if punch_tween and punch_tween.is_valid():
		punch_tween.kill()
	sprite.scale = sprite_base_scale * s
	punch_tween = create_tween()
	punch_tween.tween_property(sprite, "scale", sprite_base_scale, t) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Draw function for debug (เปิดด้วย debug_melee)
func _draw() -> void:
	if dbg_t <= 0.0 or dbg_w == null:
		return
	draw_set_transform(Vector2.ZERO , dbg_dir.angle())
	var r : float = ENEMY_RADIUS
	var d : WeaponData = dbg_w.data
	draw_rect(Rect2(-r, -(d.melee_width * 0.5 + r), d.melee_range + r * 2.0, d.melee_width + r * 2.0), Color(1, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO)
	for e in get_tree().get_nodes_in_group("enemy"):
		draw_circle(to_local(e.global_position), 10.0, Color.YELLOW)


# Wall check for melee
func _has_clear_line_to(target : Node2D) -> bool:
	var query : PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		global_position,
		target.global_position,
		WALL_MASK,
		[get_rid()]
	)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider == target
