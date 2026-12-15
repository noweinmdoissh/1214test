extends Node3D
class_name Target
## 训练靶：程序化人形靶，可被击中、击杀、重生，带受击反馈动画

const MAX_HP := 100
const HEAD_MULT := 2.5
const BODY_POINTS := 100

var hp := MAX_HP
var alive := true
var respawn_t := 0.0
var slot := Vector3.ZERO
var drift := 1.2
var phase := 0.0
var speed := 0.8
var yaw := 0.0

var body_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var accent_mat: StandardMaterial3D
var flash := 0.0
var squash := 0.0
var dead_t := 0.0
var dead_dir := Vector3.ZERO
var spawn_anim := 0.0

var rig: Node3D
var head_node: MeshInstance3D
var body_shape: CollisionShape3D
var head_shape: CollisionShape3D

func setup(pos: Vector3, facing: float, move_amp: float, move_speed: float, offset_phase: float) -> void:
	slot = pos
	position = pos
	yaw = facing
	rotation.y = yaw
	drift = move_amp
	speed = move_speed
	phase = offset_phase

func _ready() -> void:
	add_to_group("targets")
	body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.30, 0.32, 0.26)
	body_mat.metallic = 0.1
	body_mat.roughness = 0.82
	head_mat = StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.62, 0.56, 0.46)
	head_mat.roughness = 0.78
	accent_mat = StandardMaterial3D.new()
	accent_mat.albedo_color = Color(0.62, 0.24, 0.12)
	accent_mat.metallic = 0.0
	accent_mat.roughness = 0.85

	rig = Node3D.new()
	rig.name = "Rig"
	add_child(rig)

	var torso := _add_mesh(rig, "Torso", BoxMesh.new(), Vector3(0.46, 0.62, 0.26), Vector3(0.0, 1.15, 0.0), body_mat)
	torso.mesh.size = Vector3(0.46, 0.62, 0.26)
	_add_mesh(rig, "ChestPlate", BoxMesh.new(), Vector3(0.30, 0.26, 0.28), Vector3(0.0, 1.25, 0.0), accent_mat)
	_add_mesh(rig, "Pelvis", BoxMesh.new(), Vector3(0.40, 0.20, 0.24), Vector3(0.0, 0.78, 0.0), body_mat)
	_add_mesh(rig, "LegL", BoxMesh.new(), Vector3(0.15, 0.72, 0.17), Vector3(-0.12, 0.36, 0.0), body_mat)
	_add_mesh(rig, "LegR", BoxMesh.new(), Vector3(0.15, 0.72, 0.17), Vector3(0.12, 0.36, 0.0), body_mat)
	_add_mesh(rig, "ArmL", BoxMesh.new(), Vector3(0.12, 0.58, 0.14), Vector3(-0.31, 1.10, 0.0), body_mat)
	_add_mesh(rig, "ArmR", BoxMesh.new(), Vector3(0.12, 0.58, 0.14), Vector3(0.31, 1.10, 0.0), body_mat)
	_add_mesh(rig, "ShoulderL", BoxMesh.new(), Vector3(0.16, 0.10, 0.20), Vector3(-0.29, 1.40, 0.0), accent_mat)
	_add_mesh(rig, "ShoulderR", BoxMesh.new(), Vector3(0.16, 0.10, 0.20), Vector3(0.29, 1.40, 0.0), accent_mat)
	_add_mesh(rig, "Neck", BoxMesh.new(), Vector3(0.12, 0.10, 0.12), Vector3(0.0, 1.51, 0.0), body_mat)
	head_node = _add_mesh(rig, "Head", SphereMesh.new(), Vector3(0.22, 0.26, 0.24), Vector3(0.0, 1.68, 0.0), head_mat)
	(head_node.mesh as SphereMesh).radius = 0.13
	(head_node.mesh as SphereMesh).height = 0.26
	_add_mesh(rig, "Visor", BoxMesh.new(), Vector3(0.20, 0.05, 0.05), Vector3(0.0, 1.70, -0.115), accent_mat)

	# 碰撞体
	var body := StaticBody3D.new()
	body.name = "Body"
	add_child(body)
	body_shape = CollisionShape3D.new()
	var body_cap := CapsuleShape3D.new()
	body_cap.radius = 0.28
	body_cap.height = 1.45
	body_shape.shape = body_cap
	body_shape.position = Vector3(0.0, 0.80, 0.0)
	body.add_child(body_shape)
	head_shape = CollisionShape3D.new()
	var hs := SphereShape3D.new()
	hs.radius = 0.19
	head_shape.shape = hs
	head_shape.position = Vector3(0.0, 1.68, 0.0)
	body.add_child(head_shape)
	body.set_meta("target", self)

func _add_mesh(parent: Node3D, n: String, mesh: PrimitiveMesh, scl: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scl
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _process(delta: float) -> void:
	if alive:
		phase += delta * speed
		position = slot + Vector3(sin(phase) * drift, 0.0, 0.0)
		# 轻微左右摆动
		rig.rotation.y = sin(phase * 0.7) * 0.18
		rig.position.y = 0.0
		# 受击反馈
		flash = maxf(flash - delta * 6.0, 0.0)
		squash = lerpf(squash, 0.0, 1.0 - exp(-16.0 * delta))
		rig.scale = Vector3(1.0 + squash * 0.10, 1.0 - squash * 0.12, 1.0 + squash * 0.10)
		rig.rotation.x = lerpf(rig.rotation.x, squash * 0.25, 1.0 - exp(-20.0 * delta))
		var e := flash * 1.2
		body_mat.emission_enabled = flash > 0.01
		body_mat.emission = Color(1.0, 0.85, 0.65)
		body_mat.emission_energy_multiplier = e
		head_mat.emission_enabled = flash > 0.01
		head_mat.emission = Color(1.0, 0.9, 0.75)
		head_mat.emission_energy_multiplier = e
		accent_mat.emission_enabled = false
	else:
		dead_t += delta
		# 倒地动画
		rig.rotation.x = lerpf(rig.rotation.x, -1.35, 1.0 - exp(-14.0 * delta))
		rig.position.y = lerpf(rig.position.y, -0.35, 1.0 - exp(-11.0 * delta))
		rig.position += dead_dir * delta * 1.2 * maxf(0.0, 1.0 - dead_t * 2.0)
		rig.rotation.y += delta * 1.5 * maxf(0.0, 1.0 - dead_t)
		dead_dir = dead_dir.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * delta))
		if dead_t > 0.55:
			_respawn()

func is_head(hit_pos: Vector3) -> bool:
	var local := to_local(hit_pos)
	return local.y > 1.46

func take_hit(headshot: bool, hit_pos: Vector3, dir: Vector3) -> void:
	if not alive:
		return
	var dmg := 45.0 * (HEAD_MULT if headshot else 1.0)
	hp -= dmg
	flash = 1.0
	squash = 1.0
	dead_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	Game.register_hit(headshot, BODY_POINTS)
	if hp <= 0.0:
		_die()
	else:
		# 后仰
		rig.rotation.x = -0.12

func _die() -> void:
	alive = false
	dead_t = 0.0
	body_shape.set_deferred("disabled", true)
	head_shape.set_deferred("disabled", true)

func _respawn() -> void:
	alive = true
	hp = MAX_HP
	dead_t = 0.0
	rig.rotation = Vector3.ZERO
	rig.position = Vector3.ZERO
	rig.scale = Vector3.ONE
	rig.rotation.y = 0.0
	phase = randf() * TAU
	# 换一个出生点
	var rng := RandomNumberGenerator.new()
	rng.seed = Time.get_ticks_msec() + get_instance_id()
	slot = Vector3(rng.randf_range(-5.5, 5.5), 0.0, rng.randf_range(-14.0, -7.0))
	position = slot
	body_shape.set_deferred("disabled", false)
	head_shape.set_deferred("disabled", false)

func force_respawn_now() -> void:
	_respawn()
