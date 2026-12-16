extends Node3D
class_name PistolViewModel
## 手枪 viewmodel：双手握持（右手握把/左手托握）+ 半自动套筒后坐/空仓挂机 + 换弹（退匣/送匣/拍底/拉滑套）
## 对外接口与 ViewModel（步枪）一致，Player.equip("pistol") 可无缝切换

signal shot_fired
signal reload_started
signal reload_finished
signal mag_dropped

# ---------------- 可调参数 ----------------
const MAG_SIZE := 15
const FIRE_INTERVAL := 0.17
const RELOAD_TIME := 2.0
const ADS_TIME := 0.16
const SPRINT_TIME := 0.22
const ADS_FOV := 52.0
const SLIDE_TRAVEL := 0.036
const GUN_SCALE := 1.16

const POS_HIP := Vector3(0.150, -0.100, -0.360)
const POS_ADS := Vector3(0.0, -0.052, -0.300)
const ROT_HIP := Vector3(0.12, 0.24, -0.14)

const SPRING_K := 560.0
const SPRING_C := 28.0
const LAND_K := 300.0
const LAND_C := 18.0

const SHELL_COUNT := 8
const DROPPED_MAG_COUNT := 3
const DROPPED_MAG_LIFE := 2.0

# 换弹阶段（秒）
const T_TILT := 0.16
const T_MAG_OUT := 0.44
const T_MAG_GRAB := 0.60
const T_MAG_SEAT := 0.92
const T_SLAP := 1.00
const T_RACK := 1.40
const T_RELEASE := 1.54

# 握把 / 弹匣基准位姿（gun 局部）
const MAG_BASE_POS := Vector3(0.0, -0.008, 0.010)
const MAG_BASE_ROT := Vector3(-0.30, 0.0, 0.0)

# ---------------- 运行时状态 ----------------
var ammo := MAG_SIZE
var reloading := false
var reload_t := 0.0
var fire_cooldown := 0.0
var ads_input := false
var ads_amount := 0.0
var sprint_input := false
var sprint_amount := 0.0
var strafe_input := 0.0
var sprinting := false
var move_speed := 0.0
var grounded := true
var vertical_vel := 0.0

var bob_phase := 0.0
var bob_amount := 0.0

var look_delta := Vector2.ZERO
var sway_target := Vector2.ZERO
var sway := Vector2.ZERO

var recoil_pos := Vector3.ZERO
var recoil_vel_pos := Vector3.ZERO
var recoil_rot := Vector3.ZERO
var recoil_vel_rot := Vector3.ZERO
var kick_streak := 0.0

var land_pos := Vector3.ZERO
var land_vel := Vector3.ZERO

var muzzle_timer := 0.0
var muzzle_time := 0.045
var breath_t := 0.0

var reload_pos := Vector3.ZERO
var reload_rot := Vector3.ZERO
var mag_offset := Vector3.ZERO
var slide_offset := Vector3.ZERO
var lhand_offset := Vector3.ZERO

var slide_kick := 0.0
var slide_lock := false
var trigger_pull := 0.0
var mag_drop_spawned := false

var dropped_mags: Array = []

# ---------------- 节点 ----------------
var gun: Node3D
var slide: Node3D
var mag: Node3D
var left_hand: Node3D
var trigger_finger: Node3D
var muzzle_flash: MeshInstance3D
var muzzle_light: OmniLight3D
var shell_spawn: Node3D
var shells: Array = []

# ---------------- 关键帧轨道 [时间, 值, 缓动类型] ----------------
# 缓动: 0线性 1平滑 2缓出 3缓入 4过冲
var track_pos := [
	[0.00, Vector3(0.0, 0.0, 0.0), 1],
	[0.16, Vector3(-0.030, 0.012, -0.012), 1],
	[0.92, Vector3(-0.030, 0.012, -0.012), 1],
	[1.40, Vector3(-0.022, 0.006, -0.008), 1],
	[1.80, Vector3(0.0, 0.0, 0.0), 1],
	[2.00, Vector3(0.0, 0.0, 0.0), 0],
]

# 负 X = 枪口上抬；换弹时枪身稍向左倾露出握把与弹匣
var track_rot := [
	[0.00, Vector3(0.0, 0.0, 0.0), 1],
	[0.16, Vector3(-0.30, -0.10, -0.22), 1],
	[0.92, Vector3(-0.30, -0.10, -0.22), 1],
	[1.40, Vector3(-0.22, -0.06, -0.16), 1],
	[1.78, Vector3(-0.03, 0.0, 0.0), 1],
	[1.92, Vector3(0.0, 0.0, 0.0), 1],
	[2.00, Vector3(0.0, 0.0, 0.0), 0],
]

# 旧弹匣：沿握把轴向下方滑出（脱手后由独立掉落物接管）
var track_mag := [
	[0.00, Vector3(0.0, 0.0, 0.0), 1],
	[0.20, Vector3(0.0, 0.0, 0.0), 1],
	[0.26, Vector3(0.0, -0.030, 0.009), 3],
	[0.44, Vector3(0.0, -0.200, 0.062), 2],
	[2.00, Vector3(0.0, -0.200, 0.062), 0],
]

# 新弹匣：左手从画面左下拿起，沿握把轴线送入
var track_newmag := [
	[0.60, Vector3(-0.130, -0.185, 0.035), 1],
	[0.74, Vector3(-0.088, -0.128, 0.052), 1],
	[0.92, Vector3(0.0, 0.0, 0.0), 2],
	[1.00, Vector3(0.0, 0.008, 0.0), 1],
	[1.08, Vector3(0.0, 0.0, 0.0), 1],
	[2.00, Vector3(0.0, 0.0, 0.0), 0],
]

# 套筒：拉滑套上膛（空仓挂机时松脱回位）
var track_slide := [
	[0.00, Vector3(0.0, 0.0, 0.0), 1],
	[1.28, Vector3(0.0, 0.0, 0.0), 1],
	[1.40, Vector3(0.0, 0.0, SLIDE_TRAVEL), 2],
	[1.54, Vector3(0.0, 0.0, 0.0), 3],
	[2.00, Vector3(0.0, 0.0, 0.0), 0],
]

# 左手：托握 -> 按弹匣释放钮 -> 下探取新弹匣 -> 送入握把 -> 拍底 -> 拉滑套 -> 回托握
var track_lhand := [
	[0.00, Vector3(0.0, 0.0, 0.0), 1],
	[0.10, Vector3(-0.036, -0.050, 0.016), 1],
	[0.22, Vector3(-0.042, -0.062, 0.020), 1],
	[0.46, Vector3(-0.130, -0.185, 0.035), 1],
	[0.60, Vector3(-0.130, -0.185, 0.035), 1],
	[0.74, Vector3(-0.088, -0.128, 0.052), 1],
	[0.92, Vector3(0.0, 0.0, 0.0), 2],
	[1.00, Vector3(0.0, 0.022, -0.008), 2],
	[1.10, Vector3(0.0, 0.0, 0.0), 1],
	[1.28, Vector3(0.004, 0.076, 0.036), 1],
	[1.40, Vector3(0.004, 0.076, 0.080), 1],
	[1.54, Vector3(0.004, 0.076, 0.036), 2],
	[1.80, Vector3(0.0, 0.0, 0.0), 1],
	[2.00, Vector3(0.0, 0.0, 0.0), 0],
]

func _ready() -> void:
	_build_gun()
	_build_muzzle()
	_build_shells()
	_build_dropped_mags()
	_build_fill_light()
	gun.position = POS_HIP
	gun.rotation = ROT_HIP
	gun.scale = Vector3.ONE * GUN_SCALE
	slide.position = Vector3.ZERO
	mag.position = MAG_BASE_POS
	mag.rotation = MAG_BASE_ROT
	left_hand.position = Vector3.ZERO

func _build_fill_light() -> void:
	var l := OmniLight3D.new()
	l.name = "ViewModelFill"
	l.light_color = Color(0.85, 0.90, 1.0)
	l.light_energy = 0.22
	l.omni_range = 2.2
	l.omni_attenuation = 1.2
	l.position = Vector3(-0.25, 0.20, 0.15)
	add_child(l)

# =========================================================
#  对外接口（与 ViewModel 一致）
# =========================================================

func weapon_name() -> String:
	return "P-9  SIDEARM"

func ads_fov() -> float:
	return ADS_FOV

func mag_size() -> int:
	return MAG_SIZE

func add_look_delta(rel: Vector2) -> void:
	look_delta += rel

func try_fire() -> bool:
	if reloading or fire_cooldown > 0.0 or ammo <= 0:
		return false
	ammo -= 1
	fire_cooldown = FIRE_INTERVAL
	kick_streak = minf(kick_streak + 1.0, 5.0)
	slide_kick = 1.0
	trigger_pull = 1.0

	var ads_scale := lerpf(1.0, 0.62, ads_amount)
	var streak_scale := 1.0 + kick_streak * 0.06

	# 后坐冲量：枪身上跳 + 枪口上抬 + 随机偏航/横滚（手枪后坐上跳更明显）
	recoil_vel_pos += Vector3(randf_range(-0.10, 0.10), randf_range(0.02, 0.10), 1.05) * ads_scale * streak_scale
	recoil_vel_rot += Vector3(randf_range(2.4, 3.2), randf_range(-0.40, 0.40), randf_range(-0.70, 0.70)) * ads_scale * streak_scale

	muzzle_timer = muzzle_time
	_spawn_shell()
	shot_fired.emit()

	if ammo <= 0:
		slide_lock = true
		start_reload()
	return true

func start_reload() -> void:
	if reloading or ammo >= MAG_SIZE:
		return
	reloading = true
	reload_t = 0.0
	mag_drop_spawned = false
	mag.visible = true
	mag_offset = Vector3.ZERO
	reload_started.emit()

func on_land(impact: float) -> void:
	land_vel += Vector3(randf_range(-0.08, 0.08), -0.85, 0.18) * clampf(impact, 0.15, 1.0)

func reset() -> void:
	ammo = MAG_SIZE
	reloading = false
	reload_t = 0.0
	fire_cooldown = 0.0
	ads_input = false
	sprint_input = false
	recoil_pos = Vector3.ZERO
	recoil_vel_pos = Vector3.ZERO
	recoil_rot = Vector3.ZERO
	recoil_vel_rot = Vector3.ZERO
	kick_streak = 0.0
	land_pos = Vector3.ZERO
	land_vel = Vector3.ZERO
	sway = Vector2.ZERO
	sway_target = Vector2.ZERO
	slide_kick = 0.0
	slide_lock = false
	trigger_pull = 0.0
	mag_drop_spawned = false
	mag.visible = true
	mag_offset = Vector3.ZERO
	mag.position = MAG_BASE_POS
	mag.rotation = MAG_BASE_ROT
	reload_pos = Vector3.ZERO
	reload_rot = Vector3.ZERO
	slide_offset = Vector3.ZERO
	lhand_offset = Vector3.ZERO
	for dm in dropped_mags:
		dm["life"] = 0.0
		dm["node"].visible = false

func action_label() -> String:
	if reloading:
		return "RELOAD"
	if sprinting:
		return "SPRINT"
	if muzzle_timer > 0.0:
		return "FIRE"
	if ads_amount > 0.5:
		return "ADS"
	if not grounded:
		return "AIR"
	if move_speed > 0.1:
		return "MOVE"
	return "IDLE"

# =========================================================
#  每帧更新
# =========================================================

func _process(delta: float) -> void:
	fire_cooldown = maxf(fire_cooldown - delta, 0.0)
	kick_streak = maxf(kick_streak - delta * 5.0, 0.0)
	breath_t += delta
	slide_kick = maxf(slide_kick - delta / 0.07, 0.0)
	trigger_pull = maxf(trigger_pull - delta / 0.12, 0.0)
	_update_ads(delta)
	_update_sprint(delta)
	_update_bob(delta)
	_update_sway(delta)
	_update_reload(delta)
	_update_springs(delta)
	_apply_pose()
	_update_muzzle(delta)
	_update_shells(delta)
	_update_dropped_mags(delta)

func _update_ads(delta: float) -> void:
	var target := 1.0 if (ads_input and not reloading and not sprinting) else 0.0
	ads_amount = move_toward(ads_amount, target, delta / ADS_TIME)

func _update_sprint(delta: float) -> void:
	var target := 1.0 if (sprint_input and move_speed > 0.35 and not reloading and not ads_input) else 0.0
	sprint_amount = move_toward(sprint_amount, target, delta / SPRINT_TIME)
	sprinting = sprint_amount > 0.5

func _update_bob(delta: float) -> void:
	var target := 0.0
	if grounded and move_speed > 0.05 and not reloading:
		target = clampf(move_speed * 1.2, 0.0, 1.0)
	bob_amount = lerpf(bob_amount, target, 1.0 - exp(-9.0 * delta))
	bob_phase += delta * lerpf(8.5, 12.5, sprint_amount)

func _update_sway(delta: float) -> void:
	sway_target += look_delta * 0.0009
	look_delta = Vector2.ZERO
	sway_target.x = clampf(sway_target.x, -0.05, 0.05)
	sway_target.y = clampf(sway_target.y, -0.05, 0.05)
	sway_target = sway_target.lerp(Vector2.ZERO, 1.0 - exp(-5.0 * delta))
	sway = sway.lerp(sway_target, 1.0 - exp(-18.0 * delta))

func _update_reload(delta: float) -> void:
	if reloading:
		reload_t += delta
		# 旧弹匣脱手：生成向左下方甩出的掉落弹匣
		if reload_t >= T_MAG_OUT and not mag_drop_spawned:
			mag_drop_spawned = true
			_launch_dropped_mag()
			mag.visible = false
			mag_dropped.emit()
		# 新弹匣从左手拿起时开始显示
		if reload_t >= T_MAG_GRAB and reload_t < RELOAD_TIME:
			mag.visible = true
		# 拉滑套到底时松开空仓挂机
		if reload_t >= T_RELEASE:
			slide_lock = false
		if reload_t >= RELOAD_TIME:
			reloading = false
			reload_t = 0.0
			ammo = MAG_SIZE
			slide_lock = false
			mag.visible = true
			mag_offset = Vector3.ZERO
			reload_finished.emit()
	if reloading:
		reload_pos = _sample(track_pos, reload_t)
		reload_rot = _sample(track_rot, reload_t)
		slide_offset = _sample(track_slide, reload_t)
		lhand_offset = _sample(track_lhand, reload_t)
		if reload_t < T_MAG_OUT:
			mag_offset = _sample(track_mag, reload_t)
		elif reload_t < T_MAG_GRAB:
			mag_offset = Vector3.ZERO
		else:
			mag_offset = _sample(track_newmag, reload_t)
	else:
		reload_pos = Vector3.ZERO
		reload_rot = Vector3.ZERO
		mag_offset = Vector3.ZERO
		slide_offset = Vector3.ZERO
		lhand_offset = Vector3.ZERO

func _update_springs(delta: float) -> void:
	recoil_vel_pos += -recoil_pos * SPRING_K * delta
	recoil_vel_pos *= exp(-SPRING_C * delta)
	recoil_pos += recoil_vel_pos * delta

	recoil_vel_rot += -recoil_rot * SPRING_K * delta
	recoil_vel_rot *= exp(-SPRING_C * delta)
	recoil_rot += recoil_vel_rot * delta

	land_vel += -land_pos * LAND_K * delta
	land_vel *= exp(-LAND_C * delta)
	land_pos += land_vel * delta

func _apply_pose() -> void:
	var ads := ads_amount
	var spr := sprint_amount
	var pos := POS_HIP.lerp(POS_ADS, ads)
	var rot := ROT_HIP.lerp(Vector3.ZERO, ads)

	# 待机呼吸：极轻微的上下浮动
	var breathe := sin(breath_t * 1.7) * (1.0 - ads * 0.6)
	pos.y += breathe * 0.0022
	rot.x += breathe * 0.004

	# 冲刺姿态：压低枪口、枪身斜置
	pos += Vector3(0.015, -0.040, 0.028) * spr
	rot += Vector3(-0.26, 0.42, 0.20) * spr

	# 横移：枪身朝移动方向轻微倾斜
	rot.z += strafe_input * 0.085 * (1.0 - ads * 0.6)
	pos.x += strafe_input * 0.012 * (1.0 - ads * 0.5)

	# 换弹关键帧
	pos += reload_pos
	rot += reload_rot

	# 移动晃动（8 字）
	var bob_amp := (0.011 + 0.006 * spr) * bob_amount * lerpf(1.0, 0.25, ads)
	pos.x += sin(bob_phase) * bob_amp
	pos.y += (absf(cos(bob_phase)) - 0.5) * bob_amp * 1.2
	rot.z += sin(bob_phase) * 0.022 * bob_amount * (1.0 - ads * 0.8)
	rot.x += sin(bob_phase * 2.0) * 0.008 * bob_amount * (1.0 - ads * 0.8)

	# 鼠标摇摆（武器滞后）
	var sw := 1.0 - ads * 0.75
	pos += Vector3(-sway.x * 0.45, sway.y * 0.30, 0.0) * sw
	rot.y += sway.x * 0.9 * sw
	rot.x += sway.y * 0.7 * sw
	rot.z += -sway.x * 0.5 * sw

	# 后坐
	pos += recoil_pos
	rot += recoil_rot

	# 落地冲击
	pos += land_pos
	rot.x += -land_pos.y * 0.25

	# 垂直速度惯性
	var vscale := clampf(vertical_vel / 8.0, -1.0, 1.0)
	pos.y += vscale * 0.016
	rot.x += vscale * 0.055

	gun.position = pos
	gun.rotation = rot

	# 弹匣（握把基准位姿 + 偏移）
	mag.position = MAG_BASE_POS + mag_offset
	mag.rotation = MAG_BASE_ROT
	# 拍底瞬间弹匣轻微上顶
	if reloading and reload_t > T_SLAP - 0.02 and reload_t < T_SLAP + 0.08:
		var slap := sin(clampf((reload_t - (T_SLAP - 0.02)) / 0.10, 0.0, 1.0) * PI)
		mag.position.y += slap * 0.006

	# 套筒：空仓挂机 + 开火后坐循环 + 换弹拉滑套
	var slide_z := 0.0
	if slide_lock:
		slide_z = SLIDE_TRAVEL
	slide_z = maxf(slide_z, slide_kick * SLIDE_TRAVEL)
	if reloading:
		slide_z = maxf(slide_z, slide_offset.z)
	slide.position = Vector3(0.0, 0.0, slide_z)

	# 左手（托握 / 换弹）
	left_hand.position = lhand_offset

	# 扣扳机：食指轻微后拉
	trigger_finger.rotation.x = 0.05 + trigger_pull * 0.22

func _update_muzzle(delta: float) -> void:
	if muzzle_timer > 0.0:
		muzzle_timer -= delta
		var k := clampf(muzzle_timer / muzzle_time, 0.0, 1.0)
		muzzle_flash.visible = true
		muzzle_flash.rotation.z = randf() * TAU
		var s := randf_range(0.75, 1.25) * (0.6 + k * 0.6)
		muzzle_flash.scale = Vector3(s, s, s * 2.2)
		muzzle_light.light_energy = 4.5 * k
	else:
		muzzle_flash.visible = false
		muzzle_light.light_energy = 0.0

func _update_shells(delta: float) -> void:
	for s in shells:
		if s["life"] > 0.0:
			s["life"] -= delta
			var vel: Vector3 = s["vel"]
			vel.y -= 8.0 * delta
			s["vel"] = vel
			var node: MeshInstance3D = s["node"]
			node.position += vel * delta
			node.rotation += s["ang"] * delta
			if s["life"] <= 0.0:
				node.visible = false

func _spawn_shell() -> void:
	var spawn_pos := to_local(gun.to_global(shell_spawn.position))
	for s in shells:
		if s["life"] <= 0.0:
			var node: MeshInstance3D = s["node"]
			node.visible = true
			node.position = spawn_pos
			node.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
			s["vel"] = Vector3(randf_range(1.5, 2.1), randf_range(0.9, 1.4), randf_range(-0.2, 0.15))
			s["ang"] = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))
			s["life"] = 0.75
			return

func _update_dropped_mags(delta: float) -> void:
	for dm in dropped_mags:
		if dm["life"] > 0.0:
			dm["life"] -= delta
			var vel: Vector3 = dm["vel"]
			vel.y -= 7.5 * delta
			dm["vel"] = vel
			var node: Node3D = dm["node"]
			node.position += vel * delta
			node.rotation += dm["ang"] * delta
			if dm["life"] <= 0.0:
				node.visible = false

func _launch_dropped_mag() -> void:
	for dm in dropped_mags:
		if dm["life"] <= 0.0:
			var node: Node3D = dm["node"]
			node.global_transform = mag.global_transform
			node.visible = true
			dm["vel"] = Vector3(randf_range(-1.25, -0.85), randf_range(-0.15, 0.20), randf_range(0.30, 0.60))
			dm["ang"] = Vector3(randf_range(3.0, 6.0), randf_range(-2.0, 2.0), randf_range(5.0, 9.0))
			dm["life"] = DROPPED_MAG_LIFE
			return

# =========================================================
#  缓动与轨道采样
# =========================================================

func _ease(k: float, kind: int) -> float:
	k = clampf(k, 0.0, 1.0)
	match kind:
		1:
			return k * k * (3.0 - 2.0 * k)
		2:
			return 1.0 - pow(1.0 - k, 3.0)
		3:
			return k * k * k
		4:
			var c1 := 1.70158
			var c3 := c1 + 1.0
			return 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)
	return k

func _sample(track: Array, t: float) -> Vector3:
	if t <= track[0][0]:
		return track[0][1]
	for i in range(1, track.size()):
		if t <= track[i][0]:
			var a: Array = track[i - 1]
			var b: Array = track[i]
			var span: float = b[0] - a[0]
			var k := 0.0
			if span > 0.0:
				k = (t - a[0]) / span
			k = _ease(k, b[2])
			var va: Vector3 = a[1]
			var vb: Vector3 = b[1]
			return va.lerp(vb, k)
	return track[track.size() - 1][1]

# =========================================================
#  程序化建模
# =========================================================

func _make_mat(albedo: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	return m

func _make_glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	return m

func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 4
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _sphere(parent: Node3D, node_name: String, radius: float, pos: Vector3, mat: Material, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 20
	mesh.rings = 10
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _limb(parent: Node3D, node_name: String, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = a.distance_to(b) + radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 4
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = (a + b) * 0.5
	mi.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
	return mi

func _build_gun() -> void:
	gun = Node3D.new()
	gun.name = "Gun"
	add_child(gun)

	var metal := _make_mat(Color(0.105, 0.11, 0.12), 0.75, 0.48)
	var poly := _make_mat(Color(0.050, 0.054, 0.060), 0.10, 0.72)
	var steel := _make_mat(Color(0.26, 0.27, 0.29), 0.95, 0.32)
	var steel_dark := _make_mat(Color(0.17, 0.18, 0.20), 0.9, 0.30)
	var wood := _make_mat(Color(0.30, 0.20, 0.11), 0.05, 0.78)
	var glove := _make_mat(Color(0.085, 0.085, 0.08), 0.0, 0.88)
	var sleeve := _make_mat(Color(0.17, 0.18, 0.14), 0.0, 0.93)
	var cuff := _make_mat(Color(0.10, 0.11, 0.09), 0.0, 0.9)
	var mag_metal := _make_mat(Color(0.42, 0.46, 0.52), 0.85, 0.32)
	var mag_base := _make_mat(Color(0.82, 0.64, 0.24), 0.9, 0.34)
	var brass := _make_mat(Color(0.92, 0.70, 0.30), 1.0, 0.24)
	var glow := _make_glow(Color(0.55, 1.0, 0.55), 2.2)

	# ---- 套筒（可动节点） ----
	slide = Node3D.new()
	slide.name = "Slide"
	gun.add_child(slide)
	_box(slide, "SlideBody", Vector3(0.030, 0.032, 0.180), Vector3(0.0, 0.031, -0.080), metal)
	_box(slide, "SlideTop", Vector3(0.024, 0.006, 0.180), Vector3(0.0, 0.049, -0.080), steel_dark)
	_box(slide, "EjectionPort", Vector3(0.006, 0.014, 0.044), Vector3(0.0155, 0.038, -0.060), steel)
	for i in 4:
		_box(slide, "Serr%d" % i, Vector3(0.032, 0.024, 0.004), Vector3(0.0, 0.031, -0.020 + i * 0.008), steel_dark)
	# 前准星 + 绿点
	_box(slide, "FrontSight", Vector3(0.005, 0.014, 0.014), Vector3(0.0, 0.053, -0.156), steel_dark)
	_box(slide, "FrontDot", Vector3(0.004, 0.004, 0.003), Vector3(0.0, 0.060, -0.1625), glow)
	# 后照门（缺口）+ 两点
	_box(slide, "RearSightBase", Vector3(0.026, 0.006, 0.014), Vector3(0.0, 0.050, 0.000), steel_dark)
	_box(slide, "RearSightL", Vector3(0.006, 0.012, 0.010), Vector3(-0.010, 0.058, 0.000), steel_dark)
	_box(slide, "RearSightR", Vector3(0.006, 0.012, 0.010), Vector3(0.010, 0.058, 0.000), steel_dark)
	_box(slide, "RearDotL", Vector3(0.0035, 0.0035, 0.003), Vector3(-0.010, 0.060, -0.0055), glow)
	_box(slide, "RearDotR", Vector3(0.0035, 0.0035, 0.003), Vector3(0.010, 0.060, -0.0055), glow)
	# 套筒释放杆（左侧）
	_box(slide, "SlideStop", Vector3(0.004, 0.008, 0.030), Vector3(-0.016, 0.010, -0.045), steel_dark)

	# ---- 套筒座 / 导轨 / 扳机护圈 ----
	_box(gun, "Frame", Vector3(0.028, 0.020, 0.160), Vector3(0.0, 0.004, -0.070), poly)
	_box(gun, "FrameRail", Vector3(0.022, 0.006, 0.050), Vector3(0.0, -0.009, -0.125), metal)
	_box(gun, "TriggerGuardBottom", Vector3(0.016, 0.005, 0.060), Vector3(0.0, -0.050, -0.046), metal)
	_box(gun, "TriggerGuardFront", Vector3(0.016, 0.042, 0.006), Vector3(0.0, -0.030, -0.076), metal)
	_box(gun, "Trigger", Vector3(0.007, 0.024, 0.008), Vector3(0.0, -0.032, -0.046), steel, Vector3(0.25, 0.0, 0.0))
	_box(gun, "Hammer", Vector3(0.010, 0.020, 0.010), Vector3(0.0, 0.044, 0.020), steel_dark, Vector3(-0.4, 0.0, 0.0))
	_box(gun, "MagRelease", Vector3(0.004, 0.010, 0.010), Vector3(-0.016, -0.030, -0.010), steel)

	# ---- 握把（倾斜） ----
	var grip := Node3D.new()
	grip.name = "Grip"
	grip.position = MAG_BASE_POS
	grip.rotation = MAG_BASE_ROT
	gun.add_child(grip)
	_box(grip, "GripCore", Vector3(0.030, 0.104, 0.046), Vector3(0.0, -0.050, 0.0), poly)
	_box(grip, "GripPanelL", Vector3(0.004, 0.082, 0.038), Vector3(-0.0155, -0.050, 0.0), wood)
	_box(grip, "GripPanelR", Vector3(0.004, 0.082, 0.038), Vector3(0.0155, -0.050, 0.0), wood)

	# ---- 弹匣（可动节点） ----
	mag = Node3D.new()
	mag.name = "Mag"
	gun.add_child(mag)
	_build_mag_mesh(mag)

	# ---- 右手（握把 / 扣扳机） ----
	var right := Node3D.new()
	right.name = "RightHand"
	gun.add_child(right)
	_sphere(right, "Palm", 0.026, Vector3(0.012, -0.056, 0.040), glove, Vector3(0.95, 1.20, 1.00))
	for i in 3:
		_box(right, "Finger%d" % i, Vector3(0.036, 0.014, 0.022), Vector3(0.002, -0.044 - i * 0.019, -0.016 + i * 0.007), glove, Vector3(-0.30, 0.0, 0.0))
	# 食指（可动，扣扳机）
	trigger_finger = Node3D.new()
	trigger_finger.name = "TriggerFinger"
	trigger_finger.position = Vector3(0.016, -0.026, 0.000)
	trigger_finger.rotation = Vector3(0.05, 0.22, 0.0)
	gun.add_child(trigger_finger)
	_box(trigger_finger, "IndexFinger", Vector3(0.012, 0.013, 0.052), Vector3(0.0, -0.002, -0.026), glove)
	# 拇指（左侧）
	_box(right, "Thumb", Vector3(0.016, 0.048, 0.020), Vector3(-0.019, -0.036, 0.012), glove, Vector3(0.25, 0.0, -0.20))
	_limb(right, "Cuff", Vector3(0.022, -0.086, 0.034), Vector3(0.048, -0.118, 0.018), 0.036, cuff)
	_limb(right, "Forearm", Vector3(0.048, -0.118, 0.018), Vector3(0.190, -0.330, 0.060), 0.037, sleeve)

	# ---- 左手（托握，可动节点） ----
	left_hand = Node3D.new()
	left_hand.name = "LeftHand"
	gun.add_child(left_hand)
	_sphere(left_hand, "Palm", 0.024, Vector3(-0.022, -0.060, 0.006), glove, Vector3(0.90, 1.10, 1.15))
	for i in 3:
		_box(left_hand, "Finger%d" % i, Vector3(0.034, 0.013, 0.020), Vector3(-0.008, -0.042 - i * 0.019, -0.026 + i * 0.005), glove, Vector3(-0.30, 0.0, 0.0))
	_box(left_hand, "Thumb", Vector3(0.013, 0.014, 0.062), Vector3(-0.022, -0.014, -0.034), glove, Vector3(0.04, 0.0, 0.10))
	_limb(left_hand, "Cuff", Vector3(-0.050, -0.100, 0.048), Vector3(-0.060, -0.145, 0.040), 0.039, cuff)
	_limb(left_hand, "Forearm", Vector3(-0.052, -0.145, 0.040), Vector3(-0.130, -0.420, 0.020), 0.038, sleeve)

	# ---- 抛壳点 ----
	shell_spawn = Node3D.new()
	shell_spawn.name = "ShellSpawn"
	shell_spawn.position = Vector3(0.018, 0.042, -0.060)
	gun.add_child(shell_spawn)

func _build_mag_mesh(parent: Node3D) -> void:
	var mag_metal := _make_mat(Color(0.42, 0.46, 0.52), 0.85, 0.32)
	var mag_base := _make_mat(Color(0.82, 0.64, 0.24), 0.9, 0.34)
	var brass := _make_mat(Color(0.92, 0.70, 0.30), 1.0, 0.24)
	var stripe := _make_mat(Color(0.78, 0.30, 0.12), 0.2, 0.6)
	_box(parent, "MagBody", Vector3(0.024, 0.112, 0.034), Vector3(0.0, -0.050, 0.0), mag_metal)
	_box(parent, "MagStripe", Vector3(0.026, 0.012, 0.036), Vector3(0.0, -0.096, 0.0), stripe)
	_box(parent, "MagBase", Vector3(0.028, 0.012, 0.040), Vector3(0.0, -0.112, 0.0), mag_base)
	_box(parent, "MagRound", Vector3(0.018, 0.010, 0.028), Vector3(0.0, 0.008, -0.004), brass)

func _build_dropped_mags() -> void:
	for i in DROPPED_MAG_COUNT:
		var node := Node3D.new()
		node.name = "DroppedMag%d" % i
		node.visible = false
		add_child(node)
		_build_mag_mesh(node)
		dropped_mags.append({"node": node, "vel": Vector3.ZERO, "ang": Vector3.ZERO, "life": 0.0})

func _build_muzzle() -> void:
	muzzle_flash = MeshInstance3D.new()
	muzzle_flash.name = "MuzzleFlash"
	var mesh := SphereMesh.new()
	mesh.radius = 0.032
	mesh.height = 0.064
	mesh.radial_segments = 8
	mesh.rings = 4
	muzzle_flash.mesh = mesh
	var mat := _make_glow(Color(1.0, 0.78, 0.42), 8.0)
	muzzle_flash.material_override = mat
	muzzle_flash.position = Vector3(0.0, 0.031, -0.180)
	muzzle_flash.scale = Vector3(1.0, 1.0, 2.2)
	muzzle_flash.visible = false
	gun.add_child(muzzle_flash)

	muzzle_light = OmniLight3D.new()
	muzzle_light.name = "MuzzleLight"
	muzzle_light.position = Vector3(0.0, 0.031, -0.195)
	muzzle_light.light_color = Color(1.0, 0.8, 0.55)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 2.2
	muzzle_light.omni_attenuation = 1.6
	gun.add_child(muzzle_light)

func _build_shells() -> void:
	var mat := _make_mat(Color(0.75, 0.56, 0.25), 1.0, 0.3)
	for i in SHELL_COUNT:
		var mi := MeshInstance3D.new()
		mi.name = "Shell%d" % i
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0050
		mesh.bottom_radius = 0.0050
		mesh.height = 0.022
		mesh.radial_segments = 8
		mi.mesh = mesh
		mi.material_override = mat
		mi.visible = false
		add_child(mi)
		shells.append({"node": mi, "vel": Vector3.ZERO, "ang": Vector3.ZERO, "life": 0.0})
