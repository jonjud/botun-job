extends RefCounted
class_name WeaponFiring

# Shared ranged-weapon firing implementation for both players and enemies.
# The caller decides when to fire and supplies its aim direction and faction groups.
static func fire_ranged(
	owner: Node2D,
	weapon: Weapon,
	bullet_scene: PackedScene,
	direction: Vector2,
	ignore_group: String,
	target_group: String,
	spawn_offset: float = 16.0
) -> bool:
	if owner == null or weapon == null or weapon.is_melee():
		return false
	if bullet_scene == null or not weapon.can_fire():
		return false

	var base_dir := direction.normalized()
	if base_dir == Vector2.ZERO:
		return false

	# Consume ammo and start the weapon's data-driven fire-rate cooldown once per shot.
	weapon.on_fired()

	# Spawn every pellet using the same spread, speed, lifetime, and penetration data.
	for _i in range(weapon.data.pellets):
		var spread := deg_to_rad(randf_range(
			-weapon.data.spread_degrees,
			weapon.data.spread_degrees
		) * 0.5)
		var bullet_dir := base_dir.rotated(spread)
		var bullet := bullet_scene.instantiate() as Bullet
		if bullet == null:
			continue

		bullet.direction = bullet_dir
		bullet.speed = weapon.data.bullets_speed
		bullet.lifetime = weapon.data.bullet_life_time
		bullet.pierce = weapon.data.is_penetrative
		bullet.ignore_group = ignore_group
		bullet.target_group = target_group

		var bullet_sprite := bullet.get_node_or_null("Sprite2D") as Sprite2D
		if bullet_sprite != null and weapon.data.bullets_sprite != null:
			bullet_sprite.texture = weapon.data.bullets_sprite

		owner.get_tree().current_scene.add_child(bullet)
		bullet.global_position = owner.global_position + bullet_dir * spawn_offset

	return true
