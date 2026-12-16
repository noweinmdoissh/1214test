extends Node3D
class_name ViewModel
## 第一人称武器动画控制器（全部程序化驱动，零外部美术资源）
## 分层：基础姿态(腰射/ADS/冲刺) + 移动晃动 + 鼠标摇摆 + 后坐弹簧 + 换弹轨道 + 落地冲击

signal shot_fired
signal reload_started
signal reload_finished
signal mag_dropped

# ---------------- 可调参数 ----------------
const MAG_SIZE := 30
const FIRE_INTERVAL := 0.096
const RELOAD_TIME := 2.8
const ADS_TIME := 0.17
const SPRINT_TIME := 0.24
const ADS_FOV := 46.0

const POS_HIP := Vector3(0.192, -0.190, -0.352)
const POS_ADS := Vector3(0.0, -0.088, -0.272)
const ROT_HIP := Vector3(0.012, 0.055, -0.030)

const SPRING_K := 520.0
const SPRING_C := 26.0
const LAND_K := 300.0
const LAND_C := 18.0

const SHELL_COUNT := 8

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
var mag_rot := Vector3.ZERO
var bolt_offset := Vector3.ZERO
var lhand_offset := Vector3.ZERO

# 换弹阶段（秒）
const T_MAG_GRAB := 0.36      # 左手握住弹匣
const T_MAG_OUT := 0.62       # 弹匣拔出
const T_MAG_TOSS := 0.76      # 弹匣脱手向左丢出
const T_MAG_RETURN := 1.06    # 新弹匣从下方沿弹匣井送入
const T_MAG_SEAT := 1.50      # 新弹匣到位
const T_MAG_SLAP := 1.66      # 拍击到位
const T_BOLT_PULL := 1.90     # 拉机柄后拉
const T_BOLT_RELEASE := 2.14  # 拉机柄复位

var dropped_mags: Array = []
var mag_drop_spawned := false

const DROPPED_MAG_COUNT := 3
const DROPPED_MAG_LIFE := 2.4

var gun: Node3D
var mag: Node3D
var bolt: Node3D
var left_hand: Node3D
var muzzle_flash: MeshInstance3D
var muzzle_light: OmniLight3D
var shell_spawn: Node3D
var shells: Array = []

# ---------------- 换弹关键帧轨道 [时间, 值, 缓动类型] ----------------
# 缓动: 0线性 1平滑 2缓出 3缓入 4过冲
var track_pos := [
	[0.00, Vector3(0.000, 0.000, 0.000), 1],
	[0.24, Vector3(-0.032, 0.048, -0.060), 1],
	[0.44, Vector3(-0.058, 0.096, -0.116), 1],
	[0.62, Vector3(-0.060, 0.100, -0.120), 1],
	[0.86, Vector3(-0.058, 0.098, -0.118), 1],
	[1.06, Vector3(-0.054, 0.094, -0.112), 1],
	[1.30, Vector3(-0.050, 0.088, -0.106), 1],
	[1.50, Vector3(-0.046, 0.082, -0.098), 1],
	[1.66, Vector3(-0.042, 0.076, -0.092), 1],
	[1.84, Vector3(-0.034, 0.060, -0.074), 1],
	[2.00, Vector3(-0.028, 0.052, -0.064), 1],
	[2.20, Vector3(-0.018, 0.032, -0.040), 1],
	[2.48, Vector3(0.003, 0.006, -0.010), 4],
	[2.66, Vector3(0.000, 0.000, 0.000), 1],
	[2.80, Vector3(0.000, 0.000, 0.000), 1],
]

# 负 X = 枪口上抬、弹匣井口朝向镜头（搜出来的可达姿态）
var track_rot := [
	[0.00, Vector3(0.000, 0.000, 0.000), 1],
	[0.24, Vector3(-0.150, 0.000, -0.060), 1],
	[0.44, Vector3(-0.400, -0.050, -0.200), 1],
	[0.62, Vector3(-0.420, -0.060, -0.215), 1],
	[0.86, Vector3(-0.415, -0.060, -0.212), 1],
	[1.06, Vector3(-0.400, -0.058, -0.205), 1],
	[1.30, Vector3(-0.380, -0.055, -0.196), 1],
	[1.50, Vector3(-0.355, -0.052, -0.183), 1],
	[1.66, Vector3(-0.330, -0.048, -0.170), 1],
	[1.84, Vector3(-0.255, -0.036, -0.132), 1],
	[2.00, Vector3(-0.220, -0.030, -0.112), 1],
	[2.20, Vector3(-0.135, -0.020, -0.070), 1],
	[2.48, Vector3(0.040, 0.000, 0.020), 4],
	[2.66, Vector3(0.000, 0.000, 0.000), 1],
	[2.80, Vector3(0.000, 0.000, 0.000), 1],
]

# 旧弹匣：沿弹匣井向下拔出（脱手后由独立掉落物接管）
var track_mag := [
	[0.00, Vector3(0.0, 0.0, 0.0), 1],
	[0.38, Vector3(0.0, 0.0, 0.0), 1],
	[0.48, Vector3(0.0, -0.035, 0.0), 3],
	[0.62, Vector3(0.0, -0.120, 0.012), 2],
	[0.76, Vector3(0.0, -0.205, 0.018), 3],
	[2.80, Vector3(0.0, -0.205, 0.018), 0],
]

var track_mag_rot := [
	[0.00, Vector3(0.0, 0.0, 0.0), 1],
	[0.38, Vector3(0.0, 0.0, 0.0), 1],
	[0.62, Vector3(0.10, 0.0, -0.04), 1],
	[0.76, Vector3(0.16, 0.0, -0.08), 1],
	[2.80, Vector3(0.16, 0.0, -0.08), 0],
]

# 新弹匣：沿弹匣井轴向（gun 局部 -Y）竖直插入，全程在镜头可见范围
var track_newmag := [
	[1.06, Vector3(0.0, -0.150, 0.016), 0],
	[1.16, Vector3(0.0, -0.125, 0.012), 1],
	[1.30, Vector3(0.0, -0.075, 0.007), 1],
	[1.50, Vector3(0.0, 0.0, 0.0), 2],
	[1.56, Vector3(0.0, 0.0, 0.0), 1],
	[2.80, Vector3(0.0, 0.0, 0.0), 0],
]

var track_bolt := [
	[0.00, Vector3(0.0, 0.0, 0.0), 1],
	[1.90, Vector3(0.0, 0.0, 0.0), 1],
	[1.98, Vector3(0.0, 0.0, 0.058), 2],
	[2.14, Vector3(0.0, 0.0, 0.0), 3],
	[2.80, Vector3(0.0, 0.0, 0.0), 1],
]

# 左手：护木 -> 到弹匣井外侧握住弹匣 -> 拔出 -> 松手 -> 接新弹匣送入 -> 拍底 -> 拉机柄 -> 回护木
var track_lhand := [
	[0.00, Vector3(0.0, 0.0, 0.0), 1],
	[0.20, Vector3(0.0, 0.0, 0.0), 1],
	[0.36, Vector3(-0.055, -0.075, 0.180), 1],
	[0.48, Vector3(-0.055, -0.120, 0.184), 1],
	[0.62, Vector3(-0.055, -0.230, 0.190), 2],
	[0.76, Vector3(-0.055, -0.330, 0.194), 3],
	[0.90, Vector3(-0.070, -0.300, 0.176), 1],
	[1.06, Vector3(-0.075, -0.235, 0.158), 1],
	[1.16, Vector3(-0.072, -0.195, 0.148), 1],
	[1.30, Vector3(-0.062, -0.130, 0.126), 1],
	[1.50, Vector3(-0.052, -0.055, 0.100), 2],
	[1.56, Vector3(-0.050, -0.024, 0.096), 1],
	[1.66, Vector3(-0.050, -0.092, 0.098), 2],
	[1.74, Vector3(-0.050, -0.062, 0.094), 1],
	[1.90, Vector3(-0.022, 0.070, 0.060), 1],
	[2.00, Vector3(0.018, 0.078, 0.128), 2],
	[2.14, Vector3(0.018, 0.068, 0.062), 3],
	[2.40, Vector3(0.008, 0.028, 0.022), 1],
	[2.62, Vector3(0.0, 0.0, 0.0), 1],
	[2.80, Vector3(0.0, 0.0, 0.0), 0],
]

func _ready() -> void:
	_build_gun()
	_build_muzzle()
	_build_shells()
	_build_dropped_mags()
	_build_fill_light()
	gun.position = POS_HIP
	gun.rotation = ROT_HIP
	gun.scale = Vector3.ONE * 1.0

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
#  对外接口
# =========================================================

func weapon_name() -> String:
	return "VX-9  CARBINE"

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
	kick_streak = minf(kick_streak + 1.0, 6.0)

	var ads_scale := lerpf(1.0, 0.62, ads_amount)
	var streak_scale := 1.0 + kick_streak * 0.09

	# 后坐冲量：枪身向后(+Z) + 枪口上抬(+X) + 随机偏航/横滚
	recoil_vel_pos += Vector3(randf_range(-0.22, 0.22), randf_range(-0.06, 0.18), 1.55) * ads_scale * streak_scale
	recoil_vel_rot += Vector3(randf_range(2.2, 3.1), randf_range(-0.35, 0.35), randf_range(-0.85, 0.85)) * ads_scale * streak_scale

	muzzle_timer = muzzle_time
	_spawn_shell()
	shot_fired.emit()

	if ammo <= 0:
		start_reload()
	return true

func start_reload() -> void:
	if reloading or ammo >= MAG_SIZE:
		return
	reloading = true
	reload_t = 0.0
	mag_drop_spawned = false
	mag.visible = true
	mag.position = Vector3.ZERO
	mag.rotation = Vector3.ZERO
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
	mag_drop_spawned = false
	mag.visible = true
	mag.position = Vector3.ZERO
	mag.rotation = Vector3.ZERO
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
		if reload_t >= T_MAG_TOSS and not mag_drop_spawned:
			mag_drop_spawned = true
			_launch_dropped_mag()
			mag.visible = false
			mag_dropped.emit()
		# 新弹匣开始进入
		if reload_t >= T_MAG_RETURN and reload_t < RELOAD_TIME:
			mag.visible = true
		if reload_t >= RELOAD_TIME:
			reloading = false
			reload_t = 0.0
			ammo = MAG_SIZE
			mag.visible = true
			mag.position = Vector3.ZERO
			mag.rotation = Vector3.ZERO
			reload_finished.emit()
	if reloading:
		reload_pos = _sample(track_pos, reload_t)
		reload_rot = _sample(track_rot, reload_t)
		bolt_offset = _sample(track_bolt, reload_t)
		lhand_offset = _sample(track_lhand, reload_t)
		if reload_t < T_MAG_TOSS:
			mag_offset = _sample(track_mag, reload_t)
			mag_rot = _sample(track_mag_rot, reload_t)
		elif reload_t < T_MAG_RETURN:
			mag_offset = Vector3.ZERO
			mag_rot = Vector3.ZERO
		else:
			mag_offset = _sample(track_newmag, reload_t)
			mag_rot = Vector3.ZERO
	else:
		reload_pos = Vector3.ZERO
		reload_rot = Vector3.ZERO
		mag_offset = Vector3.ZERO
		mag_rot = Vector3.ZERO
		bolt_offset = Vector3.ZERO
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
	pos += Vector3(0.015, -0.042, 0.030) * spr
	rot += Vector3(-0.26, 0.42, 0.20) * spr

	# 横移：枪身朝移动方向轻微倾斜，增加重量感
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

	# 垂直速度惯性：上升时枪下沉，下落时枪上浮
	var vscale := clampf(vertical_vel / 8.0, -1.0, 1.0)
	pos.y += vscale * 0.016
	rot.x += vscale * 0.055

	gun.position = pos
	gun.rotation = rot
	mag.position = mag_offset
	mag.rotation = mag_rot
	# 拍底瞬间弹匣轻微上顶
	if reloading and reload_t > T_MAG_SLAP - 0.02 and reload_t < T_MAG_SLAP + 0.08:
		var slap := sin(clampf((reload_t - (T_MAG_SLAP - 0.02)) / 0.10, 0.0, 1.0) * PI)
		mag.position.y += slap * 0.010
	bolt.position = bolt_offset
	left_hand.position = lhand_offset

func _update_muzzle(delta: float) -> void:
	if muzzle_timer > 0.0:
		muzzle_timer -= delta
		var k := clampf(muzzle_timer / muzzle_time, 0.0, 1.0)
		muzzle_flash.visible = true
		muzzle_flash.rotation.z = randf() * TAU
		var s := randf_range(0.75, 1.25) * (0.6 + k * 0.6)
		muzzle_flash.scale = Vector3(s, s, s)
		muzzle_light.light_energy = 5.0 * k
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
	for s in shells:
		if s["life"] <= 0.0:
			var node: MeshInstance3D = s["node"]
			node.visible = true
			node.position = shell_spawn.position
			node.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
			s["vel"] = Vector3(randf_range(1.3, 1.9), randf_range(0.8, 1.3), randf_range(0.1, 0.4))
			s["ang"] = Vector3(randf_range(-18, 18), randf_range(-18, 18), randf_range(-18, 18))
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
	# 以当前弹匣的位姿生成掉落物，向画面左下方甩出并翻转
	for dm in dropped_mags:
		if dm["life"] <= 0.0:
			var node: Node3D = dm["node"]
			node.global_transform = mag.global_transform
			node.visible = true
			dm["vel"] = Vector3(randf_range(-1.20, -0.80), randf_range(-0.30, 0.10), randf_range(0.30, 0.70))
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
	var accent := _make_mat(Color(0.16, 0.17, 0.18), 0.7, 0.42)
	var wood := _make_mat(Color(0.30, 0.20, 0.11), 0.05, 0.78)
	var tan := _make_mat(Color(0.42, 0.37, 0.27), 0.0, 0.88)
	var steel_dark := _make_mat(Color(0.17, 0.18, 0.20), 0.9, 0.30)
	var glow := _make_glow(Color(1.0, 0.55, 0.25), 1.6)
	var glove := _make_mat(Color(0.085, 0.085, 0.08), 0.0, 0.88)
	var sleeve := _make_mat(Color(0.17, 0.18, 0.14), 0.0, 0.93)
	var cuff := _make_mat(Color(0.10, 0.11, 0.09), 0.0, 0.9)

	# ---- 上机匣 ----
	_box(gun, "Receiver", Vector3(0.050, 0.072, 0.30), Vector3(0.0, 0.0, -0.08), metal)
	_box(gun, "UpperRail", Vector3(0.042, 0.014, 0.30), Vector3(0.0, 0.043, -0.08), poly)
	_box(gun, "EjectionPort", Vector3(0.006, 0.026, 0.070), Vector3(0.026, 0.018, -0.04), steel)
	_box(gun, "ChargingHandle", Vector3(0.030, 0.010, 0.026), Vector3(0.0, 0.032, 0.045), steel)
	_box(gun, "AccentStripe", Vector3(0.052, 0.006, 0.14), Vector3(0.0, -0.024, -0.10), tan)

	# ---- 护木 / 枪管 ----
	_box(gun, "Handguard", Vector3(0.046, 0.050, 0.24), Vector3(0.0, 0.006, -0.36), wood)
	_box(gun, "HandguardRail", Vector3(0.020, 0.010, 0.24), Vector3(0.0, 0.036, -0.36), metal)
	_box(gun, "HandguardVentA", Vector3(0.048, 0.008, 0.030), Vector3(0.0, 0.012, -0.30), steel)
	_box(gun, "HandguardVentB", Vector3(0.048, 0.008, 0.030), Vector3(0.0, 0.012, -0.36), steel)
	_box(gun, "HandguardVentC", Vector3(0.048, 0.008, 0.030), Vector3(0.0, 0.012, -0.42), steel)
	_cyl(gun, "Barrel", 0.010, 0.22, Vector3(0.0, 0.012, -0.56), steel, Vector3(PI * 0.5, 0.0, 0.0))
	_cyl(gun, "MuzzleBrake", 0.018, 0.058, Vector3(0.0, 0.012, -0.665), metal, Vector3(PI * 0.5, 0.0, 0.0))
	_cyl(gun, "MuzzleRing", 0.020, 0.012, Vector3(0.0, 0.012, -0.695), steel, Vector3(PI * 0.5, 0.0, 0.0))

	# ---- 枪托 / 握把 ----
	_box(gun, "Stock", Vector3(0.040, 0.072, 0.20), Vector3(0.0, -0.006, 0.16), wood)
	_box(gun, "StockPad", Vector3(0.046, 0.086, 0.022), Vector3(0.0, -0.008, 0.27), _make_mat(Color(0.03, 0.03, 0.035), 0.0, 0.9))
	_box(gun, "StockRiser", Vector3(0.030, 0.020, 0.16), Vector3(0.0, 0.036, 0.16), metal)
	_box(gun, "Grip", Vector3(0.032, 0.105, 0.046), Vector3(0.0, -0.078, 0.022), wood, Vector3(-0.24, 0.0, 0.0))
	_box(gun, "TriggerGuard", Vector3(0.022, 0.010, 0.080), Vector3(0.0, -0.060, -0.040), metal)
	_box(gun, "Trigger", Vector3(0.008, 0.026, 0.008), Vector3(0.0, -0.048, -0.034), steel, Vector3(0.25, 0.0, 0.0))

	# ---- 瞄具 ----
	_box(gun, "Rail", Vector3(0.020, 0.008, 0.27), Vector3(0.0, 0.055, -0.07), metal)
	_box(gun, "RearSightBase", Vector3(0.036, 0.014, 0.022), Vector3(0.0, 0.066, 0.045), metal)
	_box(gun, "RearSightL", Vector3(0.008, 0.028, 0.016), Vector3(-0.013, 0.086, 0.045), steel)
	_box(gun, "RearSightR", Vector3(0.008, 0.028, 0.016), Vector3(0.013, 0.086, 0.045), steel)
	_box(gun, "FrontSightBase", Vector3(0.022, 0.014, 0.022), Vector3(0.0, 0.058, -0.44), metal)
	_box(gun, "FrontSightPost", Vector3(0.006, 0.032, 0.008), Vector3(0.0, 0.082, -0.44), steel)
	_box(gun, "FrontSightL", Vector3(0.004, 0.026, 0.012), Vector3(-0.011, 0.082, -0.44), metal)
	_box(gun, "FrontSightR", Vector3(0.004, 0.026, 0.012), Vector3(0.011, 0.082, -0.44), metal)
	_box(gun, "FrontSightDot", Vector3(0.006, 0.006, 0.004), Vector3(0.0, 0.092, -0.434), glow)
	_box(gun, "RearSightDotL", Vector3(0.005, 0.005, 0.004), Vector3(-0.013, 0.094, 0.038), glow)
	_box(gun, "RearSightDotR", Vector3(0.005, 0.005, 0.004), Vector3(0.013, 0.094, 0.038), glow)

	# ---- 弹匣井 ----
	_box(gun, "MagWell", Vector3(0.058, 0.070, 0.098), Vector3(0.0, -0.055, -0.118), poly, Vector3(0.14, 0.0, 0.0))
	_box(gun, "MagWellLip", Vector3(0.064, 0.016, 0.104), Vector3(0.0, -0.090, -0.122), metal, Vector3(0.14, 0.0, 0.0))

	# ---- 弹匣（可动节点） ----
	mag = Node3D.new()
	mag.name = "Mag"
	gun.add_child(mag)
	_build_mag_mesh(mag)

	# ---- 枪机/拉机柄（可动节点） ----
	bolt = Node3D.new()
	bolt.name = "Bolt"
	gun.add_child(bolt)
	_box(bolt, "BoltBody", Vector3(0.036, 0.022, 0.050), Vector3(0.026, 0.026, -0.035), steel)
	_box(bolt, "BoltHandle", Vector3(0.022, 0.012, 0.024), Vector3(0.044, 0.026, -0.010), accent)

	# ---- 枪口锚点 ----
	shell_spawn = Node3D.new()
	shell_spawn.name = "ShellSpawn"
	shell_spawn.position = Vector3(0.032, 0.030, -0.045)
	gun.add_child(shell_spawn)

	# ---- 右手（固定握把） ----
	var right := Node3D.new()
	right.name = "RightHand"
	gun.add_child(right)
	_sphere(right, "Palm", 0.046, Vector3(0.0, -0.088, 0.026), glove, Vector3(0.86, 1.15, 1.0))
	_box(right, "Fingers", Vector3(0.052, 0.064, 0.042), Vector3(0.0, -0.062, -0.010), glove, Vector3(-0.32, 0.0, 0.0))
	_box(right, "Thumb", Vector3(0.020, 0.052, 0.024), Vector3(-0.027, -0.050, 0.022), glove, Vector3(0.30, 0.0, 0.25))
	_limb(right, "Forearm", Vector3(0.030, -0.130, 0.060), Vector3(0.230, -0.360, 0.230), 0.040, sleeve)
	_limb(right, "Cuff", Vector3(0.014, -0.104, 0.050), Vector3(0.050, -0.168, 0.090), 0.043, cuff)

	# ---- 左手（托护木，可动节点） ----
	left_hand = Node3D.new()
	left_hand.name = "LeftHand"
	gun.add_child(left_hand)
	_sphere(left_hand, "Palm", 0.040, Vector3(-0.008, -0.050, -0.36), glove, Vector3(0.90, 1.0, 1.20))
	_box(left_hand, "Fingers", Vector3(0.050, 0.030, 0.078), Vector3(-0.004, -0.030, -0.36), glove, Vector3(0.0, 0.0, 0.35))
	_box(left_hand, "Thumb", Vector3(0.020, 0.046, 0.024), Vector3(0.020, -0.020, -0.32), glove, Vector3(0.20, 0.0, -0.30))
	_limb(left_hand, "Forearm", Vector3(-0.030, -0.082, -0.37), Vector3(-0.260, -0.320, -0.10), 0.038, sleeve)
	_limb(left_hand, "Cuff", Vector3(-0.018, -0.086, -0.352), Vector3(-0.060, -0.138, -0.306), 0.041, cuff)

func _build_mag_mesh(parent: Node3D) -> void:
	# 清晰可辨的金属弹匣：钢本体 + 深色加强筋 + 黄铜底板 + 露出的铜弹
	var mag_metal := _make_mat(Color(0.42, 0.46, 0.52), 0.85, 0.32)
	var mag_ridge := _make_mat(Color(0.15, 0.17, 0.20), 0.9, 0.30)
	var mag_base := _make_mat(Color(0.82, 0.64, 0.24), 0.9, 0.34)
	var brass := _make_mat(Color(0.92, 0.70, 0.30), 1.0, 0.24)
	var stripe := _make_mat(Color(0.78, 0.30, 0.12), 0.2, 0.6)
	var tilt := Vector3(0.14, 0.0, 0.0)
	_box(parent, "MagBody", Vector3(0.036, 0.150, 0.072), Vector3(0.0, -0.100, -0.118), mag_metal, tilt)
	_box(parent, "MagSpine", Vector3(0.012, 0.142, 0.020), Vector3(0.0, -0.102, -0.156), mag_ridge, tilt)
	_box(parent, "MagSpineB", Vector3(0.012, 0.142, 0.020), Vector3(0.0, -0.102, -0.080), mag_ridge, tilt)
	_box(parent, "MagWindow", Vector3(0.038, 0.050, 0.030), Vector3(0.0, -0.108, -0.118), _make_mat(Color(0.08, 0.09, 0.11), 0.6, 0.4), tilt)
	_box(parent, "MagStripe", Vector3(0.040, 0.018, 0.076), Vector3(0.0, -0.160, -0.118), stripe, tilt)
	_box(parent, "MagBase", Vector3(0.044, 0.018, 0.084), Vector3(0.0, -0.184, -0.130), mag_base, tilt)
	_box(parent, "MagRound", Vector3(0.030, 0.014, 0.060), Vector3(0.0, -0.020, -0.112), brass, tilt)
	_box(parent, "MagRoundTip", Vector3(0.022, 0.010, 0.018), Vector3(0.0, -0.014, -0.146), brass, tilt)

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
	mesh.radius = 0.05
	mesh.height = 0.10
	mesh.radial_segments = 8
	mesh.rings = 4
	muzzle_flash.mesh = mesh
	var mat := _make_glow(Color(1.0, 0.78, 0.42), 8.0)
	muzzle_flash.material_override = mat
	muzzle_flash.position = Vector3(0.0, 0.012, -0.73)
	muzzle_flash.scale = Vector3(1.0, 1.0, 2.4)
	muzzle_flash.visible = false
	gun.add_child(muzzle_flash)

	muzzle_light = OmniLight3D.new()
	muzzle_light.name = "MuzzleLight"
	muzzle_light.position = Vector3(0.0, 0.02, -0.76)
	muzzle_light.light_color = Color(1.0, 0.8, 0.55)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 2.6
	muzzle_light.omni_attenuation = 1.6
	gun.add_child(muzzle_light)

func _build_shells() -> void:
	var mat := _make_mat(Color(0.75, 0.56, 0.25), 1.0, 0.3)
	for i in SHELL_COUNT:
		var mi := MeshInstance3D.new()
		mi.name = "Shell%d" % i
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0055
		mesh.bottom_radius = 0.0055
		mesh.height = 0.028
		mesh.radial_segments = 8
		mi.mesh = mesh
		mi.material_override = mat
		mi.visible = false
		add_child(mi)
		shells.append({"node": mi, "vel": Vector3.ZERO, "ang": Vector3.ZERO, "life": 0.0})
