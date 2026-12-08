extends Resource
class_name WeaponData

enum Kind {RANGED , MELEE}

@export var kind : Kind = Kind.RANGED
@export var weapon_sprite : Texture2D
@export var weapon_name : String = ""
@export var weapon_desc : String = ""
@export var weapon_area_of_effect :int = 5
@export var bullets_sprite : Texture2D
@export var bullets_speed : float = 700
@export var fire_rate : float = 1
@export var max_ammo : int = 12
@export var ammo_per_firing : int = 1
@export var bullet_life_time : float = 3.0

@export var pellets : int = 1               # ข้อ 3: จำนวนเม็ดต่อนัด
@export var spread_degrees : float = 0.0    # ข้อ 3: มุมกระจายรวม (องศา)
@export var reserve_ammo : int = 48         # ข้อ 5: กระสุนสำรอง
@export var reload_time : float = 1.5       # ข้อ 5: เวลารีโหลด (วินาที)

@export var anim_prefix : String = "fire_"   # melee might use "hit_"

@export var melee_range : float = 48.0
@export var melee_width : float = 20.0
@export var melee_fx : Texture2D
@export var melee_fx_frames : int = 3

@export var is_penetrative : bool = false
