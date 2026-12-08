extends RefCounted
class_name Weapon

#ammo
signal ammo_changed

var data : WeaponData
var cooldown : float = 0.0
var ammo : int
var reserve : int
var reload_left : float = 0.0

func _init(p_data : WeaponData) -> void:
	data = p_data
	ammo = data.max_ammo
	reserve = data.reserve_ammo

#Quick Check So other scripts don't have to compare everywhere
func is_melee() -> bool:
	return data.kind == WeaponData.Kind.MELEE

func tick(delta : float) -> void:
	cooldown = max(cooldown - delta, 0.0)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			_finish_reload()

func is_reloading() -> bool:
	return reload_left > 0.0

func can_fire() -> bool:
	if cooldown > 0.0 or is_reloading():
		return false
	if is_melee():
		return true
	return ammo >= data.ammo_per_firing

func on_fired() -> void:
	cooldown = 1.0 / data.fire_rate
	if not is_melee():
		ammo -= data.ammo_per_firing
	ammo_changed.emit()

func start_reload() -> void:
	if is_melee() or is_reloading() or ammo >= data.max_ammo or reserve <= 0:
		return
	reload_left = data.reload_time
	ammo_changed.emit()

func _finish_reload() -> void:
	reload_left = 0.0
	var take : int = min(data.max_ammo - ammo, reserve)
	ammo += take
	reserve -= take
	ammo_changed.emit()

func can_hit(dir : Vector2, to_target : Vector2, target_radius : float) -> bool:
	var along : float = to_target.dot(dir)                   # how far in FRONT of us
	var side : float = absf(to_target.cross(dir))            # how far off to the SIDE
	if along < -target_radius or along > data.melee_range + target_radius:
		return false
	if side > data.melee_width * 0.5 + target_radius:
		return false
	return true
