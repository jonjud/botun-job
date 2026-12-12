extends CharacterBody2D

enum State { IDLE, ALERT, ATTACK, SEARCH }

@export var bullet_scene : PackedScene
@export var bullet_texture : Texture2D
@export var sight_range : float = 400.0   # เห็นผู้เล่นในรัศมีนี้ (ถ้าไม่มีกำแพงบัง)
@export var attack_range : float = 400.0 #px
@export var reaction_time : float = 0.4   # เวลาก่อนเปลี่ยน ALERT -> ATTACK
@export var can_attack : bool = true      # false = หุ่นซ้อม (dummy)
@export var armory : Array[WeaponData]    # สุ่มอาวุธจากที่นี่
@export var search_speed : float = 60.0
@export var hunting_speed : float = 110.0
@export var windup_needed : float = 0.4   # เวลาง้างอาวุธก่อนฟัน (telegraph)


@export_group("Chase feel")
@export var turn_speed : float = 6.0      # เลี้ยวได้กี่เรเดียน/วินาที (ยิ่งน้อยยิ่งเฉื่อย)
@export var lead_time : float = 0.25      # ดักหน้าผู้เล่นกี่วินาที
@export var use_navigation : bool = false # ต้องมี NavigationAgent2D ใน scene + bake navmesh แล้ว

@export_group("Lunge")
@export var lunge_speed : float = 350.0
@export var lunge_duration : float = 0.15

@export_group("Juice")
@export var leave_corpse : bool = true
@export var blood_color : Color = Color(0.65, 0.02, 0.05)
# z ของเลือด/ศพ: ต้องอยู่ใต้ตัวละคร แต่เหนือพื้น (ตั้ง TileMap พื้นให้ z_index = -10)
@export var floor_fx_z : int = -1
@export var gun_recoil : float = 70.0   # แรงถีบตัวถอยหลังตอนยิง
#IDK if i gonna have the sound for ts
@export var shoot_sfx : AudioStream
@export var alert_sfx : AudioStream
@export var swing_sfx : AudioStream
@export var hit_sfx : AudioStream

const MELEE_STOP_RATIO : float = 0.7   # หยุดเดินที่ 70% ของระยะอาวุธ
const PLAYER_RADIUS : float = 12.0     # ขนาดผู้เล่นคร่าวๆ ให้เท่ากับ ENEMY_RADIUS ฝั่ง player
const WALL_MASK : int = 1

var player : Node2D
var seen_time : float = 0.0
var aim_dir : Vector2
var state : State = State.IDLE
var facing_idx : int = 0                # ทิศล่าสุดที่หัน (index ของ GameManager.DIRS)
var last_known_pos : Vector2
var move_accel : float = 800.0
var search_wait : float = 0.0
var weapon : Weapon = null
var dead : bool = false

# chase
var move_dir : Vector2 = Vector2.RIGHT
var repath_left : float = 0.0

# melee
var windup_time : float = 0.0
var lunge_left : float = 0.0
var lunge_dir : Vector2 = Vector2.ZERO
var lunge_hit_done : bool = false
var ghost_timer : float = 0.0
var attack_anim_left : float = 0.0

# juice
var sprite_base_scale : Vector2
var sprite_base_pos : Vector2
var icon : Label = null
var punch : Vector2 = Vector2.ONE       # ตัวคูณ scale ชั่วคราว (_update_juice เอาไปใช้)
var punch_tween : Tween
var held : Sprite2D = null              # รูปอาวุธในมือ

@onready var sprite : AnimatedSprite2D = $AnimatedSprite2D
@onready var nav : NavigationAgent2D = get_node_or_null("NavigationAgent2D") as NavigationAgent2D


func _ready() -> void:
	add_to_group("enemy")
	if not armory.is_empty():
		weapon = Weapon.new(armory.pick_random())
	var shada : ShaderMaterial = ShaderMaterial.new()
	shada.shader = preload("res://assets/anims/materials/outliner.gdshader")
	player = get_tree().get_first_node_in_group("player")
	shada.set_shader_parameter("outline_color", Color.RED)
	shada.set_shader_parameter("outline_width", 2.0)
	sprite.material = shada
	sprite_base_scale = sprite.scale
	sprite_base_pos = sprite.position
	_create_held_weapon()

func set_target(p : Node2D) -> void:
	player = p

func _physics_process(delta: float) -> void:
	if dead:
		return
	if weapon:
		weapon.tick(delta)
	if attack_anim_left > 0.0:
		attack_anim_left -= delta
	if not is_instance_valid(player):
		return

	var sees : bool = _can_see_player()
	var target_vel := Vector2.ZERO   # ยืนนิ่งเป็นค่าเริ่มต้น state ไหนอยากเดินค่อยเขียนทับ
	if sees:
		aim_dir = (player.global_position - global_position).normalized()
		facing_idx = _dir_index(aim_dir)
		last_known_pos = player.global_position
	_update_lunge(delta)
	match state:
		State.IDLE:
			if sees and can_attack:
				seen_time = 0.0
				state = State.ALERT
				_pop_icon("!", Color.RED)
				Fx.sfx(self, alert_sfx, global_position)
		State.ALERT:
			if not sees:
				state = State.IDLE
			else:
				seen_time += delta
				if seen_time >= reaction_time:
					state = State.ATTACK
		State.ATTACK:
			if not sees:
				windup_time = 0.0
				search_wait = 0.0
				state = State.SEARCH
				_pop_icon("?", Color.YELLOW)
			elif weapon == null:
				pass   # ไม่มีอาวุธ (Dummy): ยืนมองเฉยๆ
			elif not weapon.is_melee():
				var distance : float = global_position.distance_to(player.global_position)
				var on_screen := _is_on_screen()
				if can_attack and on_screen and distance <= attack_range and weapon.can_fire():
					_shoot()
				elif can_attack and not weapon.is_reloading() and weapon.ammo < weapon.data.ammo_per_firing and weapon.reserve > 0:
					weapon.start_reload()
			else:
				target_vel = _melee_logic(delta)
		State.SEARCH:
			if sees and can_attack:
				seen_time = 0.0
				state = State.ALERT
				_pop_icon("!", Color.RED)
				Fx.sfx(self, alert_sfx, global_position)
			elif global_position.distance_to(last_known_pos) > 8.0:
				var dir : Vector2 = (last_known_pos - global_position).normalized()
				target_vel = _steer_toward(dir, delta) * search_speed
				facing_idx = _dir_index(dir)
			else:
				search_wait += delta
				if search_wait >= 2.0:
					state = State.IDLE
	
	# จุดเดียวที่ใช้ความเร็ว: ระหว่าง lunge ตั้งตรงๆ ไม่ผ่านความหน่วง
	if lunge_left > 0.0:
		velocity = lunge_dir * lunge_speed
	else:
		velocity = velocity.move_toward(target_vel, move_accel * delta)
	
	if attack_anim_left <= 0.0:
		var anim : String = "walk_" if velocity.length() > 10.0 and lunge_left <= 0.0 else "idle_"
		sprite.play(anim + GameManager.DIRS[facing_idx])
	
	_update_juice()
	_update_held_weapon()
	move_and_slide()


# MELEE

# คืนค่า target_vel ของเฟรมนี้
func _melee_logic(delta: float) -> Vector2:
	var to_p : Vector2 = player.global_position - global_position
	var dist : float = to_p.length()
	var in_reach : bool = weapon.can_hit(aim_dir, to_p, PLAYER_RADIUS)
	
	if lunge_left > 0.0:
		return Vector2.ZERO   # กำลังพุ่งอยู่ ให้ _update_lunge จัดการ
	
	if in_reach and can_attack and weapon.can_fire():
		# ยืนง้างอาวุธ ผู้เล่นมีเวลาหลบ (telegraph)
		windup_time += delta
		if windup_time >= windup_needed:
			_start_swing()
		return Vector2.ZERO
	
	# ไม่พร้อมฟัน: รีเซ็ต windup แล้วไล่ต่อจนถึงระยะที่ต้องการ
	windup_time = 0.0
	if dist > weapon.data.melee_range * MELEE_STOP_RATIO:
		return _chase_dir(delta) * _chase_speed(dist)
	return Vector2.ZERO


func _start_swing() -> void:
	weapon.on_fired()   # เริ่ม cooldown ของอาวุธ
	windup_time = 0.0
	lunge_dir = aim_dir
	lunge_left = lunge_duration
	lunge_hit_done = false
	facing_idx = _dir_index(lunge_dir)
	_play_attack_anim()
	Fx.sfx(self, swing_sfx, global_position)
	_spawn_melee_fx(lunge_dir)


func _update_lunge(delta: float) -> void:
	if lunge_left <= 0.0:
		return
	lunge_left -= delta
	ghost_timer -= delta
	if ghost_timer <= 0.0:
		ghost_timer = 0.03
		_spawn_afterimage()
	if not lunge_hit_done and _try_hit_player():
		lunge_hit_done = true
	if lunge_left <= 0.0:
		velocity = lunge_dir * lunge_speed * 0.2   # เบรกท้าย lunge ไม่ให้ไถล


# ใช้ can_hit ตัวเดียวกับที่ player ใช้ + เช็กกำแพงขวาง
func _try_hit_player() -> bool:
	if weapon == null or not is_instance_valid(player):
		return false
	var to_p : Vector2 = player.global_position - global_position
	if not weapon.can_hit(lunge_dir, to_p, PLAYER_RADIUS):
		return false
	var query := PhysicsRayQueryParameters2D.create(
		global_position, player.global_position, WALL_MASK, [get_rid()]
	)
	var wall_hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not wall_hit.is_empty():
		return false   # มีกำแพงคั่น
	if player.has_method("take_damage"):
		player.take_damage(1)
		Fx.shake(self, 7.0, 0.2)
		Fx.hit_stop(self, 0.08)
	return true


func _play_attack_anim() -> void:
	if weapon == null:
		return
	var anim_name : String = weapon.data.anim_prefix + GameManager.DIRS[facing_idx]
	if sprite.sprite_frames.has_animation(anim_name):
		sprite.play(anim_name)
		attack_anim_left = 0.35   # ล็อกอนิเมชั่นฟันไว้ชั่วครู่ ไม่ให้ walk/idle มาทับ


# เหมือน _spawn_melee_fx ของ player (ถ้า melee_fx ว่างจะไม่ทำอะไร)
func _spawn_melee_fx(dir: Vector2) -> void:
	if weapon == null or weapon.data.melee_fx == null:
		return
	var d : WeaponData = weapon.data
	var fx := Sprite2D.new()
	var frame_w : float = d.melee_fx.get_width() / float(d.melee_fx_frames)
	var frame_h : float = d.melee_fx.get_height()
	fx.texture = d.melee_fx
	fx.hframes = d.melee_fx_frames
	fx.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fx.centered = false
	fx.offset = Vector2(0.0, -frame_h / 2.0)
	fx.rotation = dir.angle()
	fx.scale.x = d.melee_range / frame_w
	get_tree().current_scene.add_child(fx)
	fx.global_position = global_position
	var t := fx.create_tween()
	t.tween_property(fx, "frame", d.melee_fx_frames - 1, 0.12).from(0)
	t.tween_callback(fx.queue_free)


# HELD WEAPON

func _create_held_weapon() -> void:
	if weapon == null or weapon.data.weapon_sprite == null:
		return
	held = Sprite2D.new()
	held.texture = weapon.data.weapon_sprite
	held.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(held)
	_update_held_weapon()


# หมุนอาวุธตามทิศที่หัน (รูปอาวุธทุกอันวาดหันขวา)
func _update_held_weapon() -> void:
	if held == null:
		return
	var dir : Vector2 = Vector2.RIGHT.rotated(facing_idx * TAU / 8.0)
	if lunge_left > 0.0:
		dir = lunge_dir
	elif state == State.ALERT or state == State.ATTACK:
		dir = aim_dir
	held.position = dir * 14.0
	held.rotation = dir.angle()
	held.flip_v = dir.x < 0.0                 # หันซ้ายแล้วปืนไม่กลับหัว
	held.show_behind_parent = dir.y < -0.3    # หันขึ้น = อาวุธอยู่หลังตัว


# CHASE

# ดักหน้าผู้เล่นถ้าเขากำลังเคลื่อนที่
func _chase_target() -> Vector2:
	if "velocity" in player:
		return player.global_position + player.velocity * lead_time
	return player.global_position


func _chase_dir(delta: float) -> Vector2:
	var desired : Vector2 = (_chase_target() - global_position).normalized()
	if use_navigation and nav:
		repath_left -= delta
		if repath_left <= 0.0:
			nav.target_position = player.global_position
			repath_left = 0.15
		if not nav.is_navigation_finished():
			desired = (nav.get_next_path_position() - global_position).normalized()
	return _steer_toward(desired, delta)


# ไกลวิ่งเร็ว ใกล้ชะลอ
func _chase_speed(dist: float) -> float:
	return lerpf(hunting_speed * 0.7, hunting_speed * 1.3, clampf(dist / sight_range, 0.0, 1.0))


# เลี้ยวแบบมีน้ำหนัก: จำกัดมุมที่หมุนได้ต่อเฟรม
func _steer_toward(desired: Vector2, delta: float) -> Vector2:
	if desired == Vector2.ZERO:
		return move_dir
	if velocity.length() < 15.0:
		move_dir = desired   # เริ่มออกตัวจากหยุดนิ่ง ไม่ต้องค่อยๆ หัน
	else:
		var diff : float = angle_difference(move_dir.angle(), desired.angle())
		var step : float = turn_speed * delta
		move_dir = move_dir.rotated(clampf(diff, -step, step))
	return move_dir


# SIGHT / RANGED

func _can_see_player() -> bool:
	if global_position.distance_to(player.global_position) > sight_range:
		return false
	var query := PhysicsRayQueryParameters2D.create(
		global_position, player.global_position, 3, [get_rid()]   # 1+2 = กำแพง + ผู้เล่น
	)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.collider == player


func _shoot() -> void:
	if not can_attack or not is_instance_valid(player):
		return

	var dir : Vector2 = (player.global_position - global_position).normalized()
	if not WeaponFiring.fire_ranged(self, weapon, bullet_scene, dir, "enemy", "player"):
		return

	_play_attack_anim()
	_gun_juice(dir)

func _is_on_screen() -> bool:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return true

	var screen_rect := get_viewport().get_visible_rect()
	var camera_pos := camera.get_screen_center_position()
	var viewport_size := screen_rect.size * camera.zoom

	var world_rect := Rect2(
		camera_pos - viewport_size / 2.0,
		viewport_size
	)

	return world_rect.has_point(global_position)

# เหมือน _gun_juice ของ player แต่ไม่กระตุกกล้อง (กล้องเป็นของผู้เล่น)
func _gun_juice(dir: Vector2) -> void:
	Fx.muzzle_flash(self, global_position + dir * 20.0, dir)
	Fx.shell(self, global_position + dir * 6.0, dir, floor_fx_z)
	velocity -= dir * gun_recoil
	_punch_sprite(Vector2(1.12, 0.9), 0.08)
	Fx.sfx(self, shoot_sfx, global_position)


func _dir_index(v: Vector2) -> int:
	return posmod(roundi(v.angle() / (TAU / 8.0)), 8)


#DAMAGE / DEATH

func take_damage(_amount: int) -> void:
	die()


func die() -> void:
	if dead:
		return
	dead = true
	# ทิศที่ร่างกระเด็นออกจากผู้เล่น
	var from_dir : Vector2 = Vector2.RIGHT.rotated(randf() * TAU)
	if is_instance_valid(player):
		from_dir = (global_position - player.global_position).normalized()
	remove_from_group("enemy")   # เอาออกก่อน emit เผื่อฝั่งรับนับจำนวนศัตรูที่เหลือจาก group
	SignalBus.enemy_died.emit()
	Fx.sfx(self, hit_sfx, global_position)
	Fx.blood(self, global_position, from_dir, blood_color, floor_fx_z)
	Fx.shake(self, 5.0, 0.15)
	Fx.hit_stop(self, 0.06)
	_drop_weapon(from_dir)
	if leave_corpse:
		_become_corpse(from_dir)
	else:
		queue_free()


func _drop_weapon(from_dir: Vector2) -> void:
	if weapon == null:
		return
	var d : WeaponPickup = preload("res://scenes/weapon_pickup.tscn").instantiate()
	d.setup(weapon)
	d.global_position = global_position + from_dir * 14.0
	# deferred: die() อาจถูกเรียกจาก body_entered ของกระสุน ซึ่งห้ามเพิ่ม Area2D ทันที
	get_tree().current_scene.add_child.call_deferred(d)
	weapon = null
	if held:
		held.hide()


func _become_corpse(from_dir: Vector2) -> void:
	set_physics_process(false)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	velocity = Vector2.ZERO
	sprite.material = null   # เอาเส้นขอบแดงออก
	sprite.scale = sprite_base_scale
	sprite.position = sprite_base_pos
	sprite.modulate = Color(0.6, 0.4, 0.4)
	var death_anim : String = "death_" + GameManager.DIRS[facing_idx]
	if sprite.sprite_frames.has_animation(death_anim):
		sprite.play(death_anim)
	else:
		sprite.stop()
	z_index = floor_fx_z
	var t := create_tween().set_parallel(true)
	t.tween_property(self, "global_position", global_position + from_dir * 14.0, 0.2) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(sprite, "rotation", randf_range(-0.6, 0.6), 0.2)


#JUICE

# สั่นสะท้านตอนง้าง + ยืดตัวตอน lunge
func _update_juice() -> void:
	if lunge_left > 0.0:
		sprite.scale = sprite_base_scale * Vector2(1.2, 0.85)
		sprite.position = sprite_base_pos
		sprite.modulate = Color.WHITE
		return
	var p : float = clampf(windup_time / windup_needed, 0.0, 1.0)
	sprite.scale = sprite_base_scale * Vector2(1.0 + 0.12 * p, 1.0 - 0.1 * p) * punch
	sprite.position = sprite_base_pos + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 1.5 * p
	sprite.modulate = Color.WHITE.lerp(Color(1.0, 0.35, 0.35), p)


# ยืด/หดชั่วขณะแล้วเด้งกลับ (ใช้ตอนยิง)
func _punch_sprite(s: Vector2, t: float) -> void:
	if punch_tween and punch_tween.is_valid():
		punch_tween.kill()
	punch = s
	punch_tween = create_tween()
	punch_tween.tween_property(self, "punch", Vector2.ONE, t) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# เครื่องหมาย ! / ? เด้งเหนือหัว
func _pop_icon(text: String, color: Color) -> void:
	if is_instance_valid(icon):
		icon.queue_free()
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.z_index = 100
	l.position = Vector2(-5, -46)
	l.pivot_offset = Vector2(6, 14)
	l.scale = Vector2.ZERO
	add_child(l)
	icon = l
	var t := l.create_tween()
	t.tween_property(l, "scale", Vector2(1.4, 1.4), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "scale", Vector2.ONE, 0.06)
	t.tween_interval(0.5)
	t.tween_property(l, "modulate:a", 0.0, 0.15)
	t.tween_callback(l.queue_free)


# เงาตามหลังตอน lunge (วางไว้ "ข้างหลัง" ตัวศัตรูใน tree)
func _spawn_afterimage() -> void:
	var tex : Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return
	var g := Sprite2D.new()
	g.texture = tex
	g.centered = sprite.centered
	g.offset = sprite.offset
	g.flip_h = sprite.flip_h
	g.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	g.modulate = Color(1.0, 0.2, 0.2, 0.55)
	var parent : Node = get_parent()
	parent.add_child(g)
	parent.move_child(g, get_index())
	g.global_position = sprite.global_position
	g.global_scale = sprite.global_scale
	var t := g.create_tween()
	t.tween_property(g, "modulate:a", 0.0, 0.2)
	t.tween_callback(g.queue_free)
