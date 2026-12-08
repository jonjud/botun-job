class_name Fx
extends RefCounted
# ตัวช่วยเอฟเฟกต์กลาง ใช้ได้ทั้ง player และ enemy: Fx.shake(self, 5.0, 0.15)


static func _cam(ctx: Node) -> Camera2D:
	return ctx.get_viewport().get_camera_2d()


# กันไม่ให้ tween ของกล้องหลายอันตีกัน (สมมติว่า Camera2D.offset ปกติเป็น 0)
static func _reset_cam_tween(cam: Camera2D) -> void:
	if cam.has_meta("fx_tween"):
		var old = cam.get_meta("fx_tween")
		if old is Tween and old.is_valid():
			old.kill()
	cam.offset = Vector2.ZERO


static func shake(ctx: Node, strength: float, duration: float) -> void:
	var cam := _cam(ctx)
	#Checking if camera was there t ouse 
	if cam == null:
		return
	#clear first
	_reset_cam_tween(cam)
	#THen play the cams
	var steps : int = 6
	var t := cam.create_tween()
	for i in steps:
		var f : float = 1.0 - float(i) / steps
		t.tween_property(cam, "offset", Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * f, duration / steps)
	t.tween_property(cam, "offset", Vector2.ZERO, duration / steps)
	cam.set_meta("fx_tween", t)


# กล้องกระตุกไปทางใดทางหนึ่งแล้วดีดกลับ (ใช้กับแรงถีบปืน)
static func kick(ctx: Node, v: Vector2, duration: float = 0.12) -> void:
	var cam := _cam(ctx)
	if cam == null:
		return
	_reset_cam_tween(cam)
	var t := cam.create_tween()
	t.tween_property(cam, "offset", v, duration * 0.3).set_ease(Tween.EASE_OUT)
	t.tween_property(cam, "offset", Vector2.ZERO, duration * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	cam.set_meta("fx_tween", t)


# หยุดเฟรมสั้นๆ ใช้ node ช่วยเพื่อให้คืน time_scale ได้แม้ตัวที่เรียกถูก free
static func hit_stop(ctx: Node, seconds: float) -> void:
	var h := HitStop.new()
	h.end_ms = Time.get_ticks_msec() + int(seconds * 1000.0)
	Engine.time_scale = 0.05
	ctx.get_tree().current_scene.add_child(h)


static func blood(ctx: Node, pos: Vector2, dir: Vector2, color: Color, z: int) -> void:
	var scene : Node = ctx.get_tree().current_scene
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 26
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.direction = dir
	p.spread = 40.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 300.0
	p.damping_min = 250.0
	p.damping_max = 400.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.5
	p.color = color
	p.z_index = 5
	scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	var splat := BloodSplat.new()
	splat.setup(dir, color)
	splat.z_index = z
	scene.add_child(splat)
	splat.global_position = pos


static func muzzle_flash(ctx: Node, pos: Vector2, dir: Vector2) -> void:
	var f := Polygon2D.new()
	f.polygon = PackedVector2Array([Vector2(-2, 0), Vector2(5, -5), Vector2(20, 0), Vector2(5, 5)])
	f.color = Color(1.0, 0.9, 0.5)
	f.rotation = dir.angle()
	f.scale = Vector2.ONE * randf_range(0.8, 1.3)
	f.z_index = 10
	ctx.get_tree().current_scene.add_child(f)
	f.global_position = pos
	var t := f.create_tween()
	t.tween_interval(0.04)
	t.tween_callback(f.queue_free)


# ปลอกกระสุนเด้งออกด้านข้าง แล้วนอนอยู่บนพื้น 10 วินาที
static func shell(ctx: Node, pos: Vector2, dir: Vector2, z: int) -> void:
	var s := Polygon2D.new()
	s.polygon = PackedVector2Array([Vector2(-2, -1), Vector2(2, -1), Vector2(2, 1), Vector2(-2, 1)])
	s.color = Color(0.9, 0.72, 0.2)
	s.z_index = z
	s.rotation = randf() * TAU
	ctx.get_tree().current_scene.add_child(s)
	s.global_position = pos
	var side : Vector2 = dir.rotated(PI * 0.5 * (1.0 if randf() > 0.3 else -1.0))
	var end : Vector2 = pos + side * randf_range(12.0, 24.0) - dir * randf_range(0.0, 6.0)
	var t := s.create_tween().set_parallel(true)
	t.tween_property(s, "global_position", end, 0.18).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(s, "rotation", s.rotation + randf_range(-6.0, 6.0), 0.18)
	var t2 := s.create_tween()
	t2.tween_interval(10.0)
	t2.tween_callback(s.queue_free)


static func sfx(ctx: Node, stream: AudioStream, pos: Vector2, pitch_var: float = 0.1) -> void:
	if stream == null:
		return
	var a := AudioStreamPlayer2D.new()
	a.stream = stream
	a.pitch_scale = randf_range(1.0 - pitch_var, 1.0 + pitch_var)
	ctx.get_tree().current_scene.add_child(a)
	a.global_position = pos
	a.finished.connect(a.queue_free)
	a.play()


class HitStop extends Node:
	var end_ms : int = 0
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _process(_d: float) -> void:
		if Time.get_ticks_msec() >= end_ms:
			queue_free()
	func _exit_tree() -> void:
		Engine.time_scale = 1.0


class BloodSplat extends Node2D:
	var blobs : Array[Vector3] = []   # x,y = ตำแหน่ง, z = รัศมี
	var color : Color
	func setup(dir: Vector2, col: Color) -> void:
		color = col
		blobs.append(Vector3(0, 0, randf_range(7, 10)))
		for i in randi_range(8, 14):
			var a : float = dir.angle() + randf_range(-0.8, 0.8)
			var d : float = randf_range(4.0, 38.0)
			blobs.append(Vector3(cos(a) * d, sin(a) * d, randf_range(1.5, 5.0)))
	func _draw() -> void:
		for b in blobs:
			draw_circle(Vector2(b.x, b.y), b.z, color)
