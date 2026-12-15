extends Node
## 搜索换弹姿态：枪略微远离相机 + 弹匣井朝镜头 + 弹匣完整可见且不压边

const POS_HIP := Vector3(0.255, -0.262, -0.560)
const FOV := 80.0
const ASPECT := 1600.0 / 900.0
const MAG_BASE := Vector3(0.0, -0.190, -0.130)
const MAG_TOP := Vector3(0.0, -0.020, -0.118)
const STOCK_END := Vector3(0.0, -0.008, 0.280)
const MUZZLE := Vector3(0.0, 0.012, -0.700)

func project(p: Vector3) -> Vector2:
	var f := 1.0 / tan(deg_to_rad(FOV * 0.5))
	var z := -p.z
	if z <= 0.05:
		return Vector2(99, 99)
	return Vector2((p.x * f / ASPECT) / z, (p.y * f) / z)

func _ready() -> void:
	var best := []
	for rx in [-0.50, -0.42, -0.34, -0.26, -0.18]:
		for rz in [-0.70, -0.60, -0.50, -0.40, -0.30]:
			for ox in [-0.24, -0.18, -0.12, -0.06]:
				for oy in [0.06, 0.10, 0.14, 0.18, 0.22]:
					for oz in [-0.20, -0.14, -0.08, -0.02]:
						var b := Basis.from_euler(Vector3(rx, 0.0, rz))
						var off := Vector3(ox, oy, oz)
						var base_w: Vector3 = POS_HIP + off + b * MAG_BASE
						var top_w: Vector3 = POS_HIP + off + b * MAG_TOP
						var stock_w: Vector3 = POS_HIP + off + b * STOCK_END
						var muzzle_w: Vector3 = POS_HIP + off + b * MUZZLE
						var axis := (b * Vector3(0, -1, 0)).normalized()
						var nb := project(base_w)
						var nt := project(top_w)
						var hpx := absf(nb.y - nt.y) * 450.0
						# 弹匣完整落在画面内（含底板），留边距
						if nb.y < -0.88 or nt.y > -0.15: continue
						if absf(nb.x) > 0.42 or absf(nt.x) > 0.42: continue
						if hpx < 135.0: continue
						if axis.z < 0.25: continue
						# 枪托与枪口都不许贴近相机（防止插进近裁剪面）
						if -stock_w.z < 0.32: continue
						if -muzzle_w.z < 0.30: continue
						var score := hpx * 0.55 + axis.z * 300.0 - absf(nb.x) * 170.0 - absf(nb.y + 0.60) * 120.0
						best.append([score, rx, rz, ox, oy, oz, nb, nt, axis, hpx, stock_w, muzzle_w])
	best.sort_custom(func(a, b): return a[0] > b[0])
	print("TOP 12:")
	for i in mini(12, best.size()):
		var r = best[i]
		print("rx%.2f rz%.2f off(%.2f,%.2f,%.2f) | base(%.2f,%.2f) top(%.2f,%.2f) h=%.0f axis.z=%.2f camDistStock=%.2f score=%.0f" % [r[1], r[2], r[3], r[4], r[5], r[6].x, r[6].y, r[7].x, r[7].y, r[9], r[8].z, -r[10].z, r[0]])
	get_tree().quit()
