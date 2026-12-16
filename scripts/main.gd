extends Node3D
## 主场景：竞技场搭建、HUD、演示序列（用于自动录制第一人称动画展示）

var player: Player
var targets: Array[Target] = []
var hud: CanvasLayer
var labels := {}
var hit_marker: ColorRect
var hit_marker_t := 0.0
var crosshair: Control
var crosshair_gap := 6.0

var demo_mode := false
var demo_name := ""
var demo_t := 0.0
var demo_step := 0
var demo_fired_at := -1.0
var demo_record := false
var demo_started := false
var demo_weapon := "rifle"

var muzzle_light_flicker := 0.0
var trail_nodes: Array = []
var hit_sparks: Array = []
var targets_root: Node3D
var arena_root: Node3D
var environment: WorldEnvironment

const SPAWN_POS := Vector3(0.0, 0.0, 2.0)
const REEL_STEPS := [
	{"name": "IDLE — 待机呼吸", "t": 1.6},
	{"name": "FIRE — 三连发后坐", "t": 0.9},
	{"name": "ADS — 机瞄收束", "t": 1.4},
	{"name": "RELOAD — 换弹匣", "t": 2.9},
	{"name": "SPRINT — 冲刺持枪", "t": 1.3},
	{"name": "JUMP / LAND — 腾空与落地", "t": 1.4},
	{"name": "STRAFE — 横移晃动", "t": 1.4},
	{"name": "COMBAT — 移动中射击", "t": 2.2},
]

func _ready() -> void:
	randomize()
	_parse_args()
	_build_environment()
	_build_arena()
	_build_targets()
	_build_player()
	_build_hud()
	Game.target_reset.connect(_on_reset)
	Game.hit_confirmed.connect(_on_hit)
	player.fired.connect(_on_player_fired)
	player.landed.connect(_on_player_landed)
	player.viewmodel.shot_fired.connect(_on_vm_shot)
	Game.reset_stats()

	if demo_mode:
		_start_demo()

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--demo="):
			demo_mode = true
			demo_name = arg.substr(7)
		if arg == "--reel":
			demo_mode = true
			demo_name = "reel"
		if arg == "--demo":
			demo_mode = true
			if demo_name == "":
				demo_name = "reel"
		if arg == "--record":
			demo_record = true
		if arg.begins_with("--weapon="):
			demo_weapon = arg.substr(9)

# =========================================================
#  场景搭建
# =========================================================

func _shader_mat(base: Color, color2: Color, scale: float, strength: float, roughness: float, tile: float, plane: int, grime: float = 0.0, metallic: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/surface.gdshader")
	m.set_shader_parameter("base_color", base)
	m.set_shader_parameter("color2", color2)
	m.set_shader_parameter("noise_scale", scale)
	m.set_shader_parameter("noise_strength", strength)
	m.set_shader_parameter("roughness", roughness)
	m.set_shader_parameter("tile_size", tile)
	m.set_shader_parameter("tile_plane", plane)
	m.set_shader_parameter("grime_height", grime)
	m.set_shader_parameter("metallic", metallic)
	return m

func _build_environment() -> void:
	environment = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	# 沙漠正午：高亮苍白的天空，地平线泛沙色尘霾
	sky_mat.sky_top_color = Color(0.22, 0.40, 0.70)
	sky_mat.sky_horizon_color = Color(0.76, 0.74, 0.68)
	sky_mat.ground_bottom_color = Color(0.32, 0.27, 0.20)
	sky_mat.ground_horizon_color = Color(0.72, 0.66, 0.56)
	sky_mat.sky_curve = 0.12
	sky_mat.sun_angle_max = 12.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.25
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.66, 0.55)
	env.fog_density = 0.0045
	env.fog_sky_affect = 0.15
	env.fog_aerial_perspective = 0.4
	env.ssao_enabled = true
	env.ssao_intensity = 2.4
	env.ssao_radius = 1.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.92
	env.adjustment_brightness = 1.0
	environment.environment = env
	add_child(environment)

	# 主光：高角度暖白日光
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 2.8
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.5
	sun.shadow_blur = 1.4
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)

	# 天光补光：偏冷，模拟天空漫射
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-30.0, 150.0, 0.0)
	fill.light_color = Color(0.62, 0.74, 0.95)
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	add_child(fill)

func _mat(albedo: Color, metallic: float, roughness: float, emission: Color = Color(0, 0, 0), energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	return m

func _static_box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null, n: String = "Block", rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = n
	sb.position = pos
	sb.rotation = rot
	(parent if parent else self).add_child(sb)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	sb.add_child(shape)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	sb.add_child(mi)
	return sb

func _deco_box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D, n: String = "Deco", rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _build_arena() -> void:
	arena_root = Node3D.new()
	arena_root.name = "Arena"
	add_child(arena_root)

	# ---- 材质：沙石、混凝土、木材、金属（全部程序化噪声着色）----
	var sand := _shader_mat(Color(0.62, 0.54, 0.40), Color(0.48, 0.41, 0.30), 0.7, 0.6, 0.95, 0.0, 1, 0.0)
	var ground := _shader_mat(Color(0.58, 0.50, 0.36), Color(0.40, 0.34, 0.25), 1.1, 0.7, 0.93, 2.4, 1, 0.0)
	var plaster := _shader_mat(Color(0.82, 0.76, 0.64), Color(0.68, 0.62, 0.50), 0.7, 0.55, 0.9, 2.6, 0, 1.4)
	var brick := _shader_mat(Color(0.55, 0.30, 0.20), Color(0.42, 0.23, 0.16), 1.6, 0.5, 0.9, 1.1, 0, 1.0)
	var wood := _shader_mat(Color(0.46, 0.31, 0.17), Color(0.32, 0.21, 0.11), 2.2, 0.6, 0.82, 0.0, 1, 0.0)
	var wood_dark := _shader_mat(Color(0.26, 0.18, 0.11), Color(0.18, 0.12, 0.07), 2.6, 0.5, 0.85, 0.0, 1, 0.0)
	var metal := _shader_mat(Color(0.42, 0.44, 0.46), Color(0.30, 0.32, 0.34), 2.0, 0.35, 0.5, 0.0, 1, 0.0, 0.75)
	var rust := _shader_mat(Color(0.42, 0.24, 0.14), Color(0.28, 0.16, 0.10), 2.4, 0.5, 0.7, 0.0, 1, 0.0, 0.4)
	var concrete := _shader_mat(Color(0.52, 0.50, 0.46), Color(0.40, 0.39, 0.36), 0.8, 0.5, 0.92, 2.0, 0, 1.0)
	var tarp := _shader_mat(Color(0.34, 0.36, 0.25), Color(0.26, 0.28, 0.19), 1.0, 0.4, 0.95, 0.0, 1, 0.0)

	# ---- 地面 ----
	_static_box(Vector3(30.0, 0.4, 46.0), Vector3(0.0, -0.2, -9.0), ground, arena_root, "Floor")

	# ---- 围墙 ----
	_static_box(Vector3(30.0, 7.0, 0.6), Vector3(0.0, 3.5, -26.0), plaster, arena_root, "BackWall")
	_static_box(Vector3(30.0, 7.0, 0.6), Vector3(0.0, 3.5, 12.0), plaster, arena_root, "FrontWall")
	_static_box(Vector3(0.6, 7.0, 46.0), Vector3(-15.0, 3.5, -9.0), plaster, arena_root, "LeftWall")
	_static_box(Vector3(0.6, 7.0, 46.0), Vector3(15.0, 3.5, -9.0), plaster, arena_root, "RightWall")

	# 左墙砖砌墙裙 + 木梁
	_deco_box(Vector3(0.10, 2.4, 40.0), Vector3(-14.66, 1.2, -9.0), brick, arena_root, "BrickSkirt")
	for z in [-24.0, -16.0, -8.0, 0.0, 8.0]:
		_deco_box(Vector3(0.34, 7.0, 0.34), Vector3(-14.62, 3.5, z), wood_dark, arena_root, "Pillar")
		_deco_box(Vector3(0.30, 7.0, 0.30), Vector3(14.62, 3.5, z), wood_dark, arena_root, "Pillar")

	# 右墙：木板围挡 + 窗洞（深色窗框）
	_deco_box(Vector3(0.10, 1.8, 40.0), Vector3(14.66, 0.9, -9.0), wood, arena_root, "WoodSkirt")
	for z in [-21.0, -14.0, -7.0, 0.0, 7.0]:
		_deco_box(Vector3(0.12, 1.4, 2.2), Vector3(14.66, 3.6, z), _mat(Color(0.10, 0.11, 0.13), 0.2, 0.4), arena_root, "Window")
		_deco_box(Vector3(0.16, 0.12, 2.5), Vector3(14.64, 4.36, z), wood_dark, arena_root, "WindowLintel")
		_deco_box(Vector3(0.16, 0.12, 2.5), Vector3(14.64, 2.86, z), wood_dark, arena_root, "WindowSill")
		_deco_box(Vector3(0.16, 1.6, 0.10), Vector3(14.64, 3.6, z), wood_dark, arena_root, "WindowMullion")

	# 后墙：木门 + 招牌板 + 砖墙裙
	_deco_box(Vector3(24.0, 2.2, 0.10), Vector3(0.0, 1.1, -25.66), brick, arena_root, "BackBrick")
	_deco_box(Vector3(3.0, 4.2, 0.14), Vector3(-6.5, 2.1, -25.62), wood_dark, arena_root, "DoorFrame")
	_deco_box(Vector3(2.4, 3.8, 0.10), Vector3(-6.5, 1.9, -25.56), wood, arena_root, "Door")
	_deco_box(Vector3(0.10, 0.14, 0.16), Vector3(-5.55, 2.0, -25.46), metal, arena_root, "DoorHandle")
	_deco_box(Vector3(7.0, 1.5, 0.10), Vector3(5.0, 4.4, -25.60), _mat(Color(0.62, 0.58, 0.50), 0.1, 0.85), arena_root, "SignBoard")
	_deco_box(Vector3(6.4, 0.9, 0.06), Vector3(5.0, 4.4, -25.52), _mat(Color(0.30, 0.33, 0.26), 0.1, 0.8), arena_root, "SignPanel")
	_deco_box(Vector3(0.3, 5.2, 0.3), Vector3(-10.0, 2.6, -25.5), wood_dark, arena_root, "BackPostA")
	_deco_box(Vector3(0.3, 5.2, 0.3), Vector3(10.5, 2.6, -25.5), wood_dark, arena_root, "BackPostB")

	# 屋顶横梁（露天的木梁，只做视觉）
	for z in [-24.0, -16.0, -8.0, 0.0, 8.0]:
		_deco_box(Vector3(30.0, 0.34, 0.30), Vector3(0.0, 6.6, z), wood_dark, arena_root, "RoofBeam")
	# 屋顶篷布（半遮，制造明暗光影）
	_deco_box(Vector3(8.0, 0.06, 10.0), Vector3(-9.0, 6.85, -4.0), tarp, arena_root, "CanopyA", Vector3(0.0, 0.0, 0.06))
	_deco_box(Vector3(7.0, 0.06, 8.0), Vector3(9.5, 6.85, -19.0), tarp, arena_root, "CanopyB", Vector3(0.0, 0.0, -0.05))

	# ---- 掩体：木箱堆、水泥墩、铁桶、沙袋 ----
	var crates := [
		[Vector3(1.5, 1.5, 1.5), Vector3(-5.2, 0.75, -4.6), wood],
		[Vector3(1.5, 1.5, 1.5), Vector3(-5.2, 2.25, -4.7), wood_dark],
		[Vector3(1.2, 1.2, 1.2), Vector3(4.8, 0.6, -5.2), wood],
		[Vector3(1.2, 1.2, 1.2), Vector3(6.2, 0.6, -5.6), wood_dark],
		[Vector3(1.2, 1.2, 1.2), Vector3(5.4, 1.8, -5.4), wood],
		[Vector3(2.6, 0.85, 1.1), Vector3(-0.4, 0.42, -5.8), concrete],
		[Vector3(1.1, 1.9, 1.1), Vector3(-8.2, 0.95, -11.0), concrete],
		[Vector3(1.1, 1.9, 1.1), Vector3(8.4, 0.95, -11.5), concrete],
		[Vector3(1.6, 1.3, 1.6), Vector3(-3.6, 0.65, -16.4), wood],
		[Vector3(1.6, 1.3, 1.6), Vector3(4.2, 0.65, -17.6), wood_dark],
		[Vector3(3.2, 0.7, 1.2), Vector3(0.2, 0.35, -20.4), concrete],
		[Vector3(2.0, 1.0, 1.0), Vector3(-10.6, 0.5, -19.0), wood],
		[Vector3(2.0, 1.0, 1.0), Vector3(11.0, 0.5, -20.0), wood_dark],
	]
	for i in crates.size():
		var c: Array = crates[i]
		var sb := _static_box(c[0], c[1], c[2], arena_root, "Crate%d" % i)
		# 木箱/水泥墩的加固边框
		if i < 5 or i == 8 or i == 9:
			var s: Vector3 = c[0]
			for e in [-1.0, 1.0]:
				_deco_box(Vector3(s.x + 0.06, 0.10, s.z + 0.06), Vector3(0.0, e * (s.y * 0.5 - 0.06), 0.0), wood_dark, sb, "EdgeBand")
				_deco_box(Vector3(0.10, s.y + 0.04, 0.10), Vector3(e * (s.x * 0.5 - 0.04), 0.0, s.z * 0.5 - 0.04), wood_dark, sb, "CornerPost")
		else:
			_deco_box(Vector3(c[0].x * 0.4, 0.05, c[0].z + 0.02), Vector3(0.0, c[0].y * 0.5 + 0.005, 0.0), _mat(Color(0.35, 0.34, 0.31), 0.0, 0.9), sb, "TopStain")

	# 铁桶
	var barrel_pos := [Vector3(-7.6, 0.5, -7.4), Vector3(-6.5, 0.5, -8.0), Vector3(7.6, 0.5, -9.0), Vector3(9.2, 0.5, -16.0), Vector3(-9.0, 0.5, -16.2)]
	for i in barrel_pos.size():
		var bp: Vector3 = barrel_pos[i]
		var body := StaticBody3D.new()
		body.name = "Barrel%d" % i
		body.position = bp
		arena_root.add_child(body)
		var cs := CollisionShape3D.new()
		var cyl_shape := CylinderShape3D.new()
		cyl_shape.radius = 0.32
		cyl_shape.height = 1.0
		cs.shape = cyl_shape
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.32
		cm.bottom_radius = 0.32
		cm.height = 1.0
		cm.radial_segments = 20
		mi.mesh = cm
		mi.material_override = rust if i % 2 == 0 else metal
		body.add_child(mi)
		for r in [-0.34, 0.0, 0.34]:
			var ring := MeshInstance3D.new()
			var rm := CylinderMesh.new()
			rm.top_radius = 0.335
			rm.bottom_radius = 0.335
			rm.height = 0.05
			ring.mesh = rm
			ring.material_override = metal
			ring.position = Vector3(0.0, r, 0.0)
			body.add_child(ring)

	# 沙袋矮墙（后侧）
	for i in range(7):
		_deco_box(Vector3(0.7, 0.28, 0.42), Vector3(-2.4 + i * 0.72, 0.14, -23.4 + (i % 2) * 0.04), sand, arena_root, "Sandbag")
		_deco_box(Vector3(0.7, 0.28, 0.42), Vector3(-2.2 + i * 0.72, 0.42, -23.4 + (i % 2) * 0.04), sand, arena_root, "Sandbag")
	var sandbag_body := _static_box(Vector3(5.4, 0.6, 0.7), Vector3(-0.2, 0.3, -23.4), _mat(Color(0, 0, 0, 0), 0.0, 1.0), arena_root, "SandbagWall")
	sandbag_body.get_child(1).visible = false

	# 场地中央高台（木栈台）
	_static_box(Vector3(4.2, 0.35, 3.2), Vector3(0.0, 0.175, -12.6), wood, arena_root, "Deck")
	for e in [-1.0, 1.0]:
		_deco_box(Vector3(4.3, 0.10, 0.14), Vector3(0.0, 0.32, -12.6 + e * 1.55), wood_dark, arena_root, "DeckEdge")

	# 几块散落的木板/碎石
	_deco_box(Vector3(1.6, 0.06, 0.28), Vector3(6.6, 0.03, -2.6), wood, arena_root, "Plank", Vector3(0.0, 0.5, 0.0))
	_deco_box(Vector3(1.2, 0.06, 0.24), Vector3(-8.4, 0.03, -3.2), wood_dark, arena_root, "Plank", Vector3(0.0, -0.7, 0.0))
	_deco_box(Vector3(0.5, 0.24, 0.4), Vector3(-2.0, 0.12, -1.0), concrete, arena_root, "Rubble", Vector3(0.0, 0.4, 0.1))
	_deco_box(Vector3(0.4, 0.2, 0.35), Vector3(2.4, 0.1, -2.4), concrete, arena_root, "Rubble", Vector3(0.0, -0.3, 0.0))

	# ---- 环境：靠墙的灯杆（白炽灯，白天关着只做造型）----
	for z in [-18.0, -6.0, 4.0]:
		var pole := _static_box(Vector3(0.12, 4.0, 0.12), Vector3(-13.8, 2.0, z), metal, arena_root, "LampPole")
		_deco_box(Vector3(0.9, 0.08, 0.08), Vector3(-13.4, 3.95, z), metal, arena_root, "LampArm")
		_deco_box(Vector3(0.30, 0.12, 0.20), Vector3(-13.0, 3.88, z), _mat(Color(0.9, 0.88, 0.8), 0.0, 0.5), arena_root, "LampHead")

func _build_targets() -> void:
	targets_root = Node3D.new()
	targets_root.name = "Targets"
	add_child(targets_root)
	var positions := [
		[Vector3(-3.4, 0.0, -8.6), 0.0, 1.5, 0.55, 0.0],
		[Vector3(0.0, 0.35, -12.6), 0.0, 2.2, 0.6, 1.4],
		[Vector3(3.6, 0.0, -8.9), 0.0, 1.7, 0.5, 2.6],
		[Vector3(-6.6, 0.0, -14.4), 0.3, 2.6, 0.55, 3.4],
		[Vector3(6.4, 0.0, -14.8), -0.3, 2.1, 0.6, 4.1],
		[Vector3(0.0, 0.0, -18.6), 0.0, 3.0, 0.55, 5.0],
	]
	for p in positions:
		var t := Target.new()
		targets_root.add_child(t)
		t.setup(p[0], p[1], p[2], p[3], p[4])
		targets.append(t)

func _build_player() -> void:
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.teleport(SPAWN_POS, 0.0, 0.0)

func _on_reset() -> void:
	for t in targets:
		t.force_respawn_now()
	for wid in player.weapons:
		player.weapons[wid].reset()
	player.teleport(SPAWN_POS, 0.0, 0.0)

# =========================================================
#  HUD
# =========================================================

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "HUD"
	add_child(hud)

	crosshair = Control.new()
	crosshair.name = "Crosshair"
	crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.draw.connect(_draw_crosshair)
	hud.add_child(crosshair)

	hit_marker = ColorRect.new()
	hit_marker.color = Color(1.0, 0.55, 0.15, 0.0)
	hit_marker.size = Vector2(16, 16)
	hit_marker.position = Vector2(800 - 8, 450 - 8)
	hit_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hit_marker)

	# 左上：标题与状态
	labels["title"] = _mk_label(Vector2(28, 22), "FIRST PERSON MOTION", 20, Color(0.94, 0.92, 0.86))
	labels["subtitle"] = _mk_label(Vector2(28, 50), "VIEWMODEL ANIMATION STUDY", 13, Color(0.78, 0.76, 0.70))
	labels["action"] = _mk_label(Vector2(28, 92), "IDLE", 34, Color(0.95, 0.96, 1.0))
	labels["action"].add_theme_constant_override("outline_size", 8)
	labels["action"].add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))

	# 右上：分数
	labels["score"] = _mk_label(Vector2(1380, 24), "SCORE  0", 26, Color(0.95, 0.96, 1.0))
	labels["score"].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	labels["score"].size = Vector2(192, 34)
	labels["combo"] = _mk_label(Vector2(1380, 58), "", 16, Color(0.95, 0.88, 0.72))
	labels["combo"].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	labels["combo"].size = Vector2(192, 22)

	# 底部中央：弹药
	labels["ammo"] = _mk_label(Vector2(760, 818), "30", 56, Color(0.96, 0.97, 1.0))
	labels["ammo"].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	labels["ammo"].size = Vector2(80, 62)
	labels["ammo_max"] = _mk_label(Vector2(846, 842), "/ 30", 22, Color(0.55, 0.60, 0.70))
	labels["weapon"] = _mk_label(Vector2(760, 786), "VX-9  CARBINE", 13, Color(0.55, 0.60, 0.70))
	labels["weapon"].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	labels["weapon"].size = Vector2(130, 18)

	# 左下：操作提示
	labels["help"] = _mk_label(Vector2(28, 800), "WASD 移动  鼠标 视角  LMB 射击  RMB 机瞄\nR 换弹  Shift 冲刺  Space 跳跃  C 下蹲\nQ 切换武器  1 步枪  2 手枪  F1 重置  F2 自动演示", 14, Color(0.70, 0.74, 0.84))
	labels["help"].add_theme_constant_override("line_spacing", 4)

	# 演示字幕
	labels["demo"] = _mk_label(Vector2(0, 662), "", 30, Color(0.96, 0.94, 0.88))
	labels["demo"].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	labels["demo"].size = Vector2(1600, 40)
	labels["demo"].add_theme_constant_override("outline_size", 10)
	labels["demo"].add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.65))
	labels["demo"].visible = false

	# 中央：开始提示
	labels["start"] = _mk_label(Vector2(0, 420), "点击画面锁定鼠标开始", 22, Color(0.95, 0.96, 1.0))
	labels["start"].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	labels["start"].size = Vector2(1600, 30)
	if demo_mode:
		labels["start"].visible = false

func _mk_label(pos: Vector2, text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(l)
	return l

func _draw_crosshair() -> void:
	if demo_mode:
		return
	var c := crosshair.size * 0.5
	var col := Color(0.95, 0.97, 1.0, 0.92)
	var col_shadow := Color(0, 0, 0, 0.45)
	var gap := crosshair_gap
	var length := 8.0
	# 阴影 + 本体
	for pass_i in 2:
		var color := col_shadow if pass_i == 0 else col
		var w := 3.0 if pass_i == 0 else 1.6
		var o := 1.0 if pass_i == 0 else 0.0
		crosshair.draw_line(c + Vector2(-gap - length, 0) + Vector2(o, o), c + Vector2(-gap, 0) + Vector2(o, o), color, w)
		crosshair.draw_line(c + Vector2(gap, 0) + Vector2(o, o), c + Vector2(gap + length, 0) + Vector2(o, o), color, w)
		crosshair.draw_line(c + Vector2(0, -gap - length) + Vector2(o, o), c + Vector2(0, -gap) + Vector2(o, o), color, w)
		crosshair.draw_line(c + Vector2(0, gap) + Vector2(o, o), c + Vector2(0, gap + length) + Vector2(o, o), color, w)
	# 中心点
	crosshair.draw_circle(c, 1.5, col)

# =========================================================
#  每帧
# =========================================================

func _process(delta: float) -> void:
	if player == null:
		return
	if demo_mode:
		_update_demo(delta)
	else:
		_update_freeplay(delta)
	_update_hud(delta)
	_update_fx(delta)

func _update_freeplay(_delta: float) -> void:
	if Input.is_key_pressed(KEY_ESCAPE):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Input.is_key_pressed(KEY_ENTER) and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# F1 重置
	if Input.is_key_pressed(KEY_F1):
		_on_reset()
	# F2 自动演示
	if Input.is_key_pressed(KEY_F2):
		demo_mode = true
		demo_name = "reel"
		_start_demo()

func _update_hud(delta: float) -> void:
	if player == null or player.viewmodel == null:
		return
	var vm := player.viewmodel
	labels["action"].text = vm.action_label()
	labels["ammo"].text = "%02d" % vm.ammo
	labels["weapon"].text = vm.weapon_name()
	if vm.ammo <= 8:
		labels["ammo"].add_theme_color_override("font_color", Color(1.0, 0.40, 0.22))
	else:
		labels["ammo"].add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	labels["score"].text = "SCORE  %d" % Game.score
	labels["combo"].text = ("COMBO x%d" % Game.combo) if Game.combo > 1 else ""
	if demo_mode:
		labels["help"].visible = false
		labels["title"].text = "第一人称动画演示"
		labels["subtitle"].text = "FIRST-PERSON VIEWMODEL REEL"
		labels["start"].visible = false
	else:
		labels["start"].visible = Input.mouse_mode != Input.MOUSE_MODE_CAPTURED

	# 准星扩散随移动/后坐
	var target_gap: float = 5.0 + vm.move_speed * 1.1 + vm.recoil_pos.z * 55.0
	if vm.sprinting:
		target_gap = 16.0
	if vm.ads_amount > 0.5:
		target_gap = 0.0
	crosshair_gap = lerpf(crosshair_gap, target_gap, 1.0 - exp(-14.0 * delta))
	if demo_mode:
		crosshair.modulate.a = 0.0
	else:
		crosshair.modulate.a = lerpf(1.0, 0.15, vm.ads_amount)
	crosshair.queue_redraw()

	# 命中标记淡出
	hit_marker_t = maxf(hit_marker_t - delta * 3.0, 0.0)
	hit_marker.color.a = hit_marker_t
	hit_marker.rotation = hit_marker_t * 0.8

func _on_vm_shot() -> void:
	# 演示模式下 Player 的命中射线不跑，这里补记射击数
	if player.demo_controlled:
		Game.register_shot()

func _on_hit(headshot: bool) -> void:
	hit_marker_t = 1.0
	hit_marker.color = Color(0.95, 0.30, 0.22) if headshot else Color(0.95, 0.92, 0.84)

func _on_player_fired(origin: Vector3, dir: Vector3) -> void:
	_spawn_tracer(origin + dir * 0.9, origin + dir * 30.0)
	_spawn_impact_at_ray(origin, dir)

func _on_player_landed(strength: float) -> void:
	pass

# =========================================================
#  弹道与火花特效
# =========================================================

func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.006
	mesh.bottom_radius = 0.006
	mesh.height = from.distance_to(to)
	mesh.radial_segments = 6
	mi.mesh = mesh
	var m := _mat(Color(1, 0.9, 0.75), 0.0, 0.3, Color(1.0, 0.82, 0.55), 5.0)
	mi.material_override = m
	add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at_from_position(mi.global_position, to, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	mi.scale = Vector3(1.0, 1.0, 1.0)
	trail_nodes.append({"node": mi, "life": 0.06})

func _spawn_impact_at_ray(origin: Vector3, dir: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 120.0)
	q.exclude = [player.get_rid()]
	var res := space.intersect_ray(q)
	if res.is_empty():
		return
	var pos: Vector3 = res["position"]
	var normal: Vector3 = res["normal"]
	_spawn_impact(pos, normal, Color(1.0, 0.82, 0.55))

func _spawn_impact(pos: Vector3, normal: Vector3, color: Color) -> void:
	# 发光点
	var spark := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.035
	mesh.height = 0.07
	mesh.radial_segments = 8
	mesh.rings = 4
	spark.mesh = mesh
	spark.material_override = _mat(color, 0.0, 0.4, color, 8.0)
	add_child(spark)
	spark.global_position = pos + normal * 0.02
	hit_sparks.append({"node": spark, "life": 0.16, "max": 0.16})

func _update_fx(delta: float) -> void:
	for item in trail_nodes:
		item["life"] -= delta
		var n: MeshInstance3D = item["node"]
		n.scale.x = maxf(item["life"] / 0.06, 0.01)
		n.scale.z = maxf(item["life"] / 0.06, 0.01)
	for item in trail_nodes:
		if item["life"] <= 0.0:
			item["node"].queue_free()
	trail_nodes = trail_nodes.filter(func(i): return i["life"] > 0.0)
	for item in hit_sparks:
		item["life"] -= delta
		var n: MeshInstance3D = item["node"]
		var k: float = maxf(item["life"] / item["max"], 0.0)
		n.scale = Vector3.ONE * (0.3 + k * 1.2)
	for item in hit_sparks:
		if item["life"] <= 0.0:
			item["node"].queue_free()
	hit_sparks = hit_sparks.filter(func(i): return i["life"] > 0.0)

# =========================================================
#  自动演示序列（--demo / F2）
# =========================================================

func _start_demo() -> void:
	demo_mode = true
	demo_t = 0.0
	demo_step = 0
	if demo_name == "reload":
		demo_step = 3
	demo_started = true
	demo_fired_at = -1.0
	player.demo_controlled = true
	player.enabled = false
	player.teleport(SPAWN_POS, 0.0, 0.0)
	player.set_weapon(demo_weapon)
	for wid in player.weapons:
		player.weapons[wid].reset()
	player.viewmodel.ads_input = false
	player.viewmodel.sprint_input = false
	labels["demo"].visible = true
	if demo_name == "reel":
		# 镜头稍微抬高一点，展示枪身
		player.pitch = -0.02
	else:
		labels["demo"].visible = false

func _demo_aim_nearest() -> void:
	# 瞄准最近的活靶（身体中心略偏上）
	var best: Target = null
	var best_d := 1e9
	for t in targets:
		if t.alive:
			var d := player.global_position.distance_to(t.global_position)
			if d < best_d:
				best_d = d
				best = t
	if best:
		player.aim_at(best.global_position + Vector3(0.0, 1.15, 0.0))

func _update_demo(delta: float) -> void:
	demo_t += delta
	var step: Dictionary = REEL_STEPS[mini(demo_step, REEL_STEPS.size() - 1)]
	var t: float = demo_t
	var vm := player.viewmodel
	labels["demo"].text = "0%d / 0%d   %s" % [demo_step + 1, REEL_STEPS.size(), step["name"]]

	if not player.is_on_floor():
		player.velocity.y -= 18.0 * delta
	player.move_and_slide()

	match demo_step:
		0: # IDLE
			player.pitch = lerpf(player.pitch, -0.02, 1.0 - exp(-5.0 * delta))
		1: # FIRE 三连发
			_demo_aim_nearest()
			if demo_fired_at < 0.0 and t > 0.08:
				player.fire_once()
				demo_fired_at = 0.0
			if demo_fired_at >= 0.0:
				demo_fired_at += delta
				if demo_fired_at > 0.17 and vm.fire_cooldown <= 0.0 and vm.ammo > 0 and vm.ammo < 29:
					player.fire_once()
		2: # ADS
			player.pitch = lerpf(player.pitch, -0.02, 1.0 - exp(-5.0 * delta))
			vm.ads_input = t > 0.25
			if t > 0.55 and demo_fired_at >= 0.0 and t - demo_fired_at > 0.7:
				player.fire_once()
				demo_fired_at = t
			if t < 0.55:
				_demo_aim_nearest()
				demo_fired_at = -1.0
		3: # RELOAD
			vm.ads_input = false
			if not vm.reloading and vm.ammo > 0 and t > 0.05 and demo_fired_at < 0.0:
				# 强制打空弹匣以便换弹演示
				vm.ammo = 0
				vm.start_reload()
				demo_fired_at = 0.0
		4: # SPRINT
			vm.sprint_input = true
			player.pitch = lerpf(player.pitch, -0.04, 1.0 - exp(-5.0 * delta))
			# 自动向前移动（朝场地中央）
			player.velocity = -player.global_basis.z * 6.5
			player.move_and_slide()
		5: # JUMP / LAND
			vm.sprint_input = false
			if t < 0.02 and player.is_on_floor():
				player.velocity.y = Player.JUMP_VELOCITY
			player.velocity.x = 0.0
			player.velocity.z = 0.0
			if not player.is_on_floor():
				player.velocity.y -= 18.0 * delta
			player.move_and_slide()
		6: # STRAFE
			vm.sprint_input = false
			var strafe := sin(t * 5.0) * 4.2
			player.velocity = player.global_basis.x * strafe
			player.velocity.y -= 18.0 * delta if not player.is_on_floor() else 0.0
			player.move_and_slide()
		7: # COMBAT 移动中射击
			_demo_aim_nearest()
			var strafe2 := sin(t * 3.2) * 2.6
			player.velocity = player.global_basis.x * strafe2
			player.velocity.y -= 18.0 * delta if not player.is_on_floor() else 0.0
			player.move_and_slide()
			if vm.fire_cooldown <= 0.0 and vm.ammo > 0 and int(t / 0.12) > int((t - delta) / 0.12):
				player.fire_once()
			if vm.ammo <= 0 and not vm.reloading:
				vm.start_reload()

	if demo_t >= step["t"]:
		# 切换下一步
		vm.ads_input = false
		vm.sprint_input = false
		demo_t = 0.0
		demo_fired_at = -1.0
		demo_step += 1
		if demo_step >= REEL_STEPS.size():
			if demo_record:
				# 录制模式：播完就退出
				get_tree().quit()
			else:
				# 循环播放
				_start_demo()
				player.teleport(SPAWN_POS, 0.0, 0.0)
