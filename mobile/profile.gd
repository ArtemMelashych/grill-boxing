extends Resource
class_name BoxerProfile

const SIGNATURES=[
	{"title":"Горячая тройка","hands":[0,0,1]},
	{"title":"Хруст","hands":[0,1,0]},
	{"title":"Тяжёлый пресс","hands":[1,0,1]},
	{"title":"Вертел","hands":[0,1,2]},
	{"title":"Золотой початок","hands":[0,2,1]}]

# Shared by combat and the fighter card. A guarded hit uses its own reduced damage.
func super_hook_damage() -> float:
	var base=lerpf(10.0,20.0,clampf((power-.82)/.48,0.0,1.0))
	return base*1.1 if model_index==4 else base

func signature():
	return SIGNATURES[clampi(model_index,0,SIGNATURES.size()-1)]

@export var title := "Сосиска"
@export var model_index := 0
@export var voice := "sausage"
@export var voice_pitch := 1.64
@export var reach := 1.0
@export var power := 1.0
@export var mobility := 1.0
@export_range(0.7, 1.3, 0.01) var speed := 1.0
@export_range(0.7, 1.3, 0.01) var stamina := 1.0
@export var torso_height := 1.02
@export var torso_radius := .40
@export var stature := 1.0
@export var head_height := 1.97
@export var head_radius := .397
@export var glove_radius := .25
@export var body_radius := .7175
@export var model: PackedScene
@export var skeleton_path: NodePath
@export var player_path: NodePath
@export var bone_map: Dictionary = {}
@export var clips: Dictionary = {}
@export var accessories: Dictionary = {}
@export var model_scale := Vector3.ONE
@export var facing_offset := 0.0
@export var brawn := 0.0   # 0..1 trained: the arms fill out with muscle

static func original(index):
	var p = new()
	p.title = ["Сосиска","Огурец","Кабачок","Шаурма","Кукурузина"][index]
	p.model_index = index
	p.voice = ["sausage","pickle","squash","shawarma","sausage"][index]
	p.voice_pitch = [1.64,1.84,1.49,1.3,1.42][index]
	# Clear combat archetypes: balanced, fast, enduring, heavy hitter, elite.
	# The sausage starts out the weakest of all: he is the one you train up in the career.
	var speeds=[.92,1.25,.91,.83,1.05]
	var strengths=[.8,.82,.96,1.30,1.42]
	var stamina_values=[.9,.93,1.26,.88,1.14]
	var reaches=[1.0,.96,1.04,1.08,1.10]
	p.speed=speeds[index]
	p.mobility=p.speed
	p.power=strengths[index]
	p.stamina=stamina_values[index]
	p.reach=reaches[index]
	p.head_radius=[.397,.33,.36,.38,.38][index]
	p.torso_radius=[.40,.33,.42,.46,.39][index]
	p.torso_height=[1.02,1.06,1.04,1.12,1.03][index]
	p.stature=[1.0,.97,1.02,1.07,1.0][index]
	return p
