extends Node
## 截图工具：自动跑一遍演示序列，在指定时刻把 viewport 存成 PNG
## 用法: godot --path . res://tools/shot.tscn -- [--out=DIR] [--steps=0,1,2]

const DEFAULT_OUT := "/tmp/fps_shots"

# step -> [时刻...]
var WANT := {
	0: [1.2],
	1: [0.10, 0.30, 0.55],
	2: [0.50, 0.90, 1.30],
	3: [0.30, 0.62, 0.80, 1.10, 1.55, 1.95, 2.30],
	4: [0.40, 1.00],
	5: [0.30, 0.55, 0.95],
	6: [0.35, 0.70],
	7: [0.30, 0.80, 1.50],
}

var main: Node
var out_dir := DEFAULT_OUT
var only_steps: Array = []
var last_t := 0.0
var last_step := -1
var taken := {}
var done := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--steps="):
			for s in a.substr(8).split(","):
				only_steps.append(int(s))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	main.demo_mode = true
	main.demo_name = "reel"
	main.demo_record = false
	add_child(main)
	process_priority = 100

func _process(_delta: float) -> void:
	if done:
		return
	await RenderingServer.frame_post_draw
	if not is_instance_valid(main):
		return
	var step: int = main.demo_step
	var t: float = main.demo_t
	if step >= 8:
		done = true
		get_tree().quit()
		return
	if step != last_step:
		last_t = 0.0
		last_step = step
	if only_steps.is_empty() or only_steps.has(step):
		for wt in WANT.get(step, []):
			var key := "%d_%d" % [step, int(wt * 100)]
			if not taken.has(key) and last_t < wt and t >= wt:
				taken[key] = true
				var img: Image = get_viewport().get_texture().get_image()
				var p := "%s/step%d_t%03d.png" % [out_dir, step, int(wt * 100)]
				img.save_png(p)
				print("SHOT ", p)
	last_t = t
