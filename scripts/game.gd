extends Node
## 全局游戏状态与命中统计（autoload: Game）

signal hit_confirmed(headshot: bool)
signal target_reset()

var shots_fired := 0
var shots_hit := 0
var headshots := 0
var score := 0
var combo := 0
var best_combo := 0
var time_left := 60.0
var running := false
var demo_mode := false
var demo_label := ""
var sensitivity := 0.0022

func reset_stats() -> void:
	shots_fired = 0
	shots_hit = 0
	headshots = 0
	score = 0
	combo = 0
	best_combo = 0
	time_left = 60.0
	running = true

func register_shot() -> void:
	shots_fired += 1

func register_hit(headshot: bool, points: int) -> void:
	shots_hit += 1
	combo += 1
	best_combo = maxi(best_combo, combo)
	var mult := 1.0 + minf(float(combo - 1) * 0.1, 1.0)
	if headshot:
		headshots += 1
	score += int(round(points * (2.0 if headshot else 1.0) * mult))
	hit_confirmed.emit(headshot)

func register_miss() -> void:
	combo = 0

func accuracy() -> float:
	if shots_fired <= 0:
		return 0.0
	return float(shots_hit) / float(shots_fired) * 100.0
