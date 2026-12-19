extends Resource
class_name BoxerProfile

@export var title := "Сосиска"
@export var model_index := 0
@export var voice := "sausage"
@export var voice_pitch := 1.64
@export var reach := 1.0
@export var power := 1.0
@export var mobility := 1.0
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

static func original(index):
	var p = new()
	p.title = ["Сосиска","Огурец","Кабачок","Шаурма"][index]
	p.model_index = index
	p.voice = ["sausage","pickle","squash","shawarma"][index]
	p.voice_pitch = [1.64,1.84,1.49,1.3][index]
	# Shawarma: a heavy-handed champ, a little slower on his feet.
	if index==3:
		p.power=1.08
		p.mobility=.95
	return p