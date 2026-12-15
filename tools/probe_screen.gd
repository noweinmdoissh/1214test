extends Node
## 屏幕投影探针：把 viewmodel 关键点在各个时刻投影成屏幕像素，输出 JSON 行，便于调参
## 用法: godot --path . res://tools/probe_screen.tscn

const W := 1600.0
const H := 900.0

var main: Node
var player: Node

func _ready() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	main.demo_mode = true
	main.demo_name = "reel"
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	player = main.player

func _bbox(cam: Camera3D, pts: Array) -> Dictionary:
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)
	var behind := 0
	for p in pts:
		var w: Vector3 = p
		if cam.is_position_behind(w):
			behind += 1
			continue
		var s: Vector2 = cam.unproject_position(w)
		mn = mn.min(s)
		mx = mx.max(s)
	return {"min": [snappedf(mn.x, 0.1), snappedf(mn.y, 0.1)], "max": [snappedf(mx.x, 0.1), snappedf(mx.y, 0.1)], "behind": behind}

func _key_points(vm) -> Array:
	var g = vm.gun
	var pts := []
	for n in ["Receiver", "Handguard", "Barrel", "MuzzleBrake", "RearSightL", "RearSightR", "FrontSightPost", "MagWell", "Stock", "StockPad", "Grip"]:
		var node = g.get_node_or_null(n)
		if node:
			pts.append(node.global_position)
	for n in ["MagBase", "MagBody", "MagRound"]:
		var node = vm.mag.get_node_or_null(n)
		if node:
			pts.append(node.global_position)
	return pts

func _process(_delta: float) -> void:
	if main == null or not is_instance_valid(main):
		return
	if main.demo_step == 3:
		var vm = player.viewmodel
		var t: float = main.demo_t
		var cam: Camera3D = player.camera
		var bb := _bbox(cam, _key_points(vm))
		var mag_bb := _bbox(cam, [vm.mag.get_node("MagBase").global_position, vm.mag.get_node("MagBody").global_position, vm.mag.get_node("MagRound").global_position])
		var hand_bb := _bbox(cam, [vm.gun.get_node("Receiver").global_position, vm.gun.get_node("Handguard").global_position])
		print("T %.2f fov=%.0f gun=%s mag=%s core=%s" % [t, cam.fov, str(bb), str(mag_bb), str(hand_bb)])
