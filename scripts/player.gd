extends CharacterBody3D
class_name Player
## 第一人称控制器：移动、视角、开火判定、相机后坐，并把运动状态喂给 ViewModel

const WALK_SPEED := 4.8
const SPRINT_SPEED := 7.4
const ADS_SPEED := 3.1
const CROUCH_SPEED := 2.5
const ACCEL := 38.0
const AIR_ACCEL := 9.0
const FRICTION := 11.0
const JUMP_VELOCITY := 6.6
const GRAVITY := 18.0
const MOUSE_SENS := 0.0022
const BASE_FOV := 66.0

var head: Node3D
var camera: Camera3D
var viewmodel: Node3D          # 当前武器 viewmodel（ViewModel 或 PistolViewModel）
var weapon_id := "rifle"
var weapons := {}               # id -> viewmodel 实例
var enabled := true
var demo_controlled := false

var yaw := 0.0
var pitch := 0.0
var head_height := 1.62
var crouching := false
var cam_kick := 0.0
var cam_kick_vel := 0.0
var cam_roll := 0.0
var was_on_floor := true
var strafe_lean := 0.0
var step_phase := 0.0
var step_bob := 0.0
var land_dip := 0.0
var land_dip_vel := 0.0
var look_tilt := 0.0
var look_delta_x := 0.0
var head_base_y := 1.62

signal fired(origin: Vector3, dir: Vector3)
signal landed(strength: float)

func _ready() -> void:
	yaw = rotation.y
	# 碰撞胶囊
	var shape := CollisionShape3D.new()
	shape.name = "Body"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.75
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.875, 0.0)
	add_child(shape)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 1.62, 0.0)
	add_child(head)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.current = true
	camera.fov = BASE_FOV
	camera.near = 0.012
	camera.far = 300.0
	head.add_child(camera)

	_register_weapon("rifle", ViewModel.new())
	_register_weapon("pistol", PistolViewModel.new())
	equip("rifle", true)

func _register_weapon(id: String, vm: Node3D) -> void:
	vm.name = "ViewModel_" + id
	vm.visible = false
	camera.add_child(vm)
	vm.shot_fired.connect(_on_shot_fired)
	weapons[id] = vm

func equip(id: String, instant: bool = false) -> void:
	if not weapons.has(id):
		return
	for wid in weapons:
		weapons[wid].visible = false
	weapon_id = id
	viewmodel = weapons[id]
	viewmodel.visible = true
	# 切枪后重置该武器的输入状态，避免沿用旧武器的 ADS/冲刺
	viewmodel.ads_input = false
	viewmodel.sprint_input = false
	if not instant:
		# 切枪过渡：枪身从下方抬起（复用 sway 通道做一点入场位移）
		viewmodel.sway = Vector2(0.015, 0.01)
	else:
		viewmodel.reset()

func next_weapon() -> void:
	equip("pistol" if weapon_id == "rifle" else "rifle")

func _unhandled_input(event: InputEvent) -> void:
	if not enabled or demo_controlled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = event.relative
		yaw -= rel.x * MOUSE_SENS
		pitch -= rel.y * MOUSE_SENS
		look_delta_x += rel.x
		pitch = clampf(pitch, -1.45, 1.45)
		viewmodel.add_look_delta(rel)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	rotation.y = yaw
	head.rotation.x = pitch + cam_kick
	# 落地下压弹簧：落地瞬间镜头向下沉一下再回弹
	land_dip_vel += -land_dip * 190.0 * delta
	land_dip_vel *= exp(-16.0 * delta)
	land_dip += land_dip_vel * delta
	# 步行头部起伏（每一步一次上下，左右轻微摆）
	var speed_h := Vector2(velocity.x, velocity.z).length()
	var bob_target := 0.0
	if is_on_floor() and speed_h > 0.4:
		bob_target = clampf(speed_h / 7.4, 0.0, 1.0)
		step_phase += delta * lerpf(7.2, 11.0, clampf(speed_h / 7.4, 0.0, 1.0))
	step_bob = lerpf(step_bob, bob_target, 1.0 - exp(-10.0 * delta))
	var bob_y := (absf(sin(step_phase)) - 0.5) * 0.028 * step_bob
	var bob_x := sin(step_phase) * 0.014 * step_bob
	head_base_y = lerpf(head_base_y, head_height, 1.0 - exp(-14.0 * delta))
	head.position.y = head_base_y + bob_y - land_dip
	head.position.x = bob_x

	# 相机后坐恢复弹簧
	cam_kick_vel += -cam_kick * 260.0 * delta
	cam_kick_vel *= exp(-22.0 * delta)
	cam_kick += cam_kick_vel * delta

	# 相机 FOV：ADS 时收窄（每把武器自带 ADS FOV）
	var ads: float = viewmodel.ads_amount
	camera.fov = lerpf(BASE_FOV, float(viewmodel.ads_fov()), ads)

	# 横移时轻微倾斜
	var strafe := 0.0
	if not demo_controlled and enabled:
		strafe = Input.get_axis("move_left", "move_right")
	strafe_lean = lerpf(strafe_lean, -strafe * 0.022, 1.0 - exp(-10.0 * delta))
	look_tilt = lerpf(look_tilt, clampf(-look_delta_x * 0.02, -0.03, 0.03), 1.0 - exp(-8.0 * delta))
	look_delta_x = 0.0
	camera.rotation.z = strafe_lean + look_tilt
	camera.position.x = strafe_lean * 0.25

	# 同步给 ViewModel
	viewmodel.move_speed = Vector2(velocity.x, velocity.z).length()
	viewmodel.grounded = is_on_floor()
	viewmodel.vertical_vel = velocity.y
	# 横移输入（供 viewmodel 做枪身侧倾）
	var local_side := Vector3(velocity.x, 0.0, velocity.z).dot(global_basis.x)
	viewmodel.strafe_input = clampf(local_side / 4.8, -1.0, 1.0)

	if not demo_controlled and enabled:
		viewmodel.ads_input = Input.is_action_pressed("aim")
		viewmodel.sprint_input = Input.is_action_pressed("sprint") and Input.get_axis("move_back", "move_forward") > 0.1
		if Input.is_action_pressed("fire"):
			viewmodel.try_fire()
		if Input.is_action_just_pressed("reload"):
			viewmodel.start_reload()
		if Input.is_action_just_pressed("weapon_switch"):
			next_weapon()
		if Input.is_action_just_pressed("weapon_1"):
			equip("rifle")
		if Input.is_action_just_pressed("weapon_2"):
			equip("pistol")

	# 落地检测
	if is_on_floor() and not was_on_floor:
		var strength := clampf(absf(velocity.y) / 9.0, 0.2, 1.0)
		viewmodel.on_land(strength)
		cam_kick_vel += 0.9 * strength
		land_dip_vel += 0.55 * strength
		landed.emit(strength)
	was_on_floor = is_on_floor()

func _physics_process(delta: float) -> void:
	if not demo_controlled:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		elif enabled and Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY

		var input_dir := Vector2.ZERO
		if enabled:
			input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var wish := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y))
		wish.y = 0.0
		if wish.length() > 1.0:
			wish = wish.normalized()

		var speed := WALK_SPEED
		if Input.is_action_pressed("sprint") and input_dir.y < -0.1 and not viewmodel.ads_input:
			speed = SPRINT_SPEED
		if viewmodel.ads_input:
			speed = ADS_SPEED
		if Input.is_action_pressed("crouch"):
			speed = CROUCH_SPEED
		head_height = 1.05 if Input.is_action_pressed("crouch") else 1.62

		var target := wish * speed
		if is_on_floor():
			velocity.x = move_toward(velocity.x, target.x, ACCEL * delta)
			velocity.z = move_toward(velocity.z, target.z, ACCEL * delta)
			if wish.length() < 0.05:
				velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta * 2.0)
				velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta * 2.0)
		else:
			velocity.x = move_toward(velocity.x, target.x, AIR_ACCEL * delta)
			velocity.z = move_toward(velocity.z, target.z, AIR_ACCEL * delta)
		move_and_slide()

func _on_shot_fired() -> void:
	if demo_controlled:
		return
	# 命中判定：从相机中心发射射线，带扩散
	var origin := camera.global_position
	var dir := -camera.global_basis.z
	var base_spread := 0.006 if weapon_id == "pistol" else 0.012
	var ads_spread := 0.0008 if weapon_id == "pistol" else 0.0015
	var spread := lerpf(base_spread, ads_spread, viewmodel.ads_amount)
	dir = (dir + camera.global_basis.x * randf_range(-spread, spread) + camera.global_basis.y * randf_range(-spread, spread)).normalized()

	# 相机上跳（手枪单发上跳更猛、射速更慢）
	var kick_base := 1.05 if weapon_id == "pistol" else 1.75
	var kick_ads := 0.70 if weapon_id == "pistol" else 0.95
	cam_kick_vel += lerpf(kick_base, kick_ads, viewmodel.ads_amount) * (1.0 + viewmodel.kick_streak * 0.06)

	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 120.0)
	q.exclude = [get_rid()]
	q.collide_with_areas = true
	var res := space.intersect_ray(q)
	Game.register_shot()
	if res.is_empty():
		Game.register_miss()
		fired.emit(origin, dir)
		return
	var collider: Object = res["collider"]
	var hit_pos: Vector3 = res["position"]
	var headshot := false
	if collider != null and collider.has_method("take_hit"):
		headshot = bool(collider.call("is_head", hit_pos))
		collider.call("take_hit", headshot, hit_pos, dir)
		fired.emit(origin, dir)

func aim_at(target_pos: Vector3) -> void:
	# 测试/演示用：直接对准目标
	var from := global_position + Vector3(0.0, head_height, 0.0)
	var d := target_pos - from
	yaw = atan2(-d.x, -d.z)
	pitch = atan2(d.y, Vector2(d.x, d.z).length())
	rotation.y = yaw

func fire_once() -> void:
	viewmodel.try_fire()

func set_weapon(id: String) -> void:
	equip(id, true)

func set_ads(on: bool) -> void:
	viewmodel.ads_input = on

func set_sprint(on: bool) -> void:
	viewmodel.sprint_input = on

func teleport(pos: Vector3, look_yaw: float, look_pitch: float = 0.0) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	yaw = look_yaw
	pitch = look_pitch
	rotation.y = yaw
