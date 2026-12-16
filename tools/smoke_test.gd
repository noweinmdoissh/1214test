extends Node
## 无头冒烟测试：加载主场景，驱动玩家移动/开火/换弹/瞄准，校验核心逻辑

var main: Node
var player: Node
var frame := 0
var phase := 0
var fail := 0
var report := []
var game: Node

func _ready() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	game = get_node("/root/Game")
	player = main.get_node("Player")
	_run.call_deferred()

func _check(name: String, cond: bool, detail: String = "") -> void:
	report.append("%s %s %s" % ["PASS" if cond else "FAIL", name, detail])
	if not cond:
		fail += 1

func _run() -> void:
	# 等待 _ready 完成
	for i in 5:
		await get_tree().process_frame
	var vm = player.viewmodel
	_check("initial_ammo", vm.ammo == 30, str(vm.ammo))
	_check("player_grounded", player.is_on_floor(), str(player.is_on_floor()))

	# 1) 移动：模拟前进按键
	Input.action_press("move_forward")
	for i in 30:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	var moved: float = player.global_position.z
	_check("walk_moves_player", moved < 1.5, "z=%.2f" % moved)

	# 2) 开火：通过输入动作驱动（与玩家实际操作同一路径）
	var before_shots: int = game.shots_fired
	Input.action_press("fire")
	for i in 3:
		await get_tree().process_frame
	Input.action_release("fire")
	await get_tree().process_frame
	_check("fire_consumes_ammo", vm.ammo < 30, str(vm.ammo))
	_check("fire_registers_shot", game.shots_fired == before_shots + 1, "%d -> %d" % [before_shots, game.shots_fired])

	# 3) 连发冷却
	var ok2: bool = vm.try_fire()
	_check("fire_cooldown_blocks", not ok2)

	# 4) 换弹：强制打空后换弹
	vm.ammo = 0
	vm.start_reload()
	_check("reload_starts", vm.reloading)
	var frames := 0
	while vm.reloading and frames < 900:
		await get_tree().process_frame
		frames += 1
	_check("reload_completes", vm.ammo == 30 and not vm.reloading, "frames=%d ammo=%d" % [frames, vm.ammo])

	# 5) 瞄准：ADS 收敛（通过 aim 输入动作）
	Input.action_press("aim")
	for i in 30:
		await get_tree().process_frame
	_check("ads_reaches_full", vm.ads_amount > 0.9, "%.2f" % vm.ads_amount)
	_check("ads_fov_narrows", player.camera.fov < 70.0, "%.1f" % player.camera.fov)
	Input.action_release("aim")
	for i in 20:
		await get_tree().process_frame
	_check("ads_releases", vm.ads_amount < 0.3, "%.2f" % vm.ads_amount)

	# 6) 后坐弹簧会回位
	vm.ammo = 30
	vm.fire_cooldown = 0.0
	vm.try_fire()
	var peak: float = 0.0
	for i in 40:
		await get_tree().process_frame
		peak = maxf(peak, vm.recoil_rot.x)
	_check("recoil_kicks_up", peak > 0.05, "peak=%.2f" % peak)
	for i in 90:
		await get_tree().process_frame
	_check("recoil_settles", absf(vm.recoil_rot.x) < 0.05, "%.3f" % vm.recoil_rot.x)

	# 7) 跳跃与落地
	player.velocity.y = Player.JUMP_VELOCITY
	for i in 10:
		await get_tree().physics_frame
	var air: bool = not player.is_on_floor()
	for i in 150:
		await get_tree().physics_frame
	_check("jump_leaves_ground", air)
	_check("lands_again", player.is_on_floor())

	# 8) 目标命中与得分
	var target = main.targets[0]
	target.alive = true
	target.hp = 100
	var prev_score: int = game.score
	target.take_hit(true, target.global_position + Vector3(0, 1.6, 0), Vector3(0, 0, -1))
	_check("headshot_scores", game.score > prev_score, "score=%d" % game.score)
	_check("headshot_damages", target.hp < 100, "hp=%.0f" % target.hp)

	# 9) 手枪：切换武器、弹药/射速、换弹、ADS FOV
	player.set_weapon("pistol")
	await get_tree().process_frame
	var pistol = player.viewmodel
	_check("switch_to_pistol", player.weapon_id == "pistol" and pistol != vm, "id=%s" % player.weapon_id)
	_check("pistol_mag_size", pistol.ammo == 15, str(pistol.ammo))
	_check("pistol_weapon_name", pistol.weapon_name().find("P-9") >= 0, pistol.weapon_name())
	_check("rifle_hidden", not vm.visible and pistol.visible)
	# 单发 + 射速：第一枪成功、紧接着第二枪被冷却拦下
	pistol.fire_cooldown = 0.0
	_check("pistol_fires", pistol.try_fire() and pistol.ammo == 14, str(pistol.ammo))
	_check("pistol_semi_auto_cooldown", not pistol.try_fire())
	# 手枪换弹
	pistol.ammo = 0
	pistol.start_reload()
	_check("pistol_reload_starts", pistol.reloading)
	var pframes := 0
	while pistol.reloading and pframes < 900:
		await get_tree().process_frame
		pframes += 1
	_check("pistol_reload_completes", pistol.ammo == 15 and not pistol.reloading, "frames=%d ammo=%d" % [pframes, pistol.ammo])
	# 手枪 ADS：FOV 收窄到 52
	Input.action_press("aim")
	for i in 30:
		await get_tree().process_frame
	_check("pistol_ads_reaches_full", pistol.ads_amount > 0.9, "%.2f" % pistol.ads_amount)
	_check("pistol_ads_fov", absf(player.camera.fov - 52.0) < 1.0, "%.1f" % player.camera.fov)
	Input.action_release("aim")
	# 切回步枪，步枪应恢复可见与可用
	player.set_weapon("rifle")
	await get_tree().process_frame
	_check("switch_back_to_rifle", player.weapon_id == "rifle" and vm.visible and not pistol.visible)
	_check("rifle_ammo_restored", vm.ammo == 30, str(vm.ammo))

	print("\n".join(report))
	print("SMOKE_RESULT fail=%d" % fail)
	get_tree().quit(0 if fail == 0 else 1)
