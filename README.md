# First Person Motion — FPS 第一人称动画工程

Godot 4.7.2（Forward+）制作的单机 FPS 训练场，重点是**第一人称武器动画（viewmodel）**：全部由程序化关键帧轨道 + 弹簧动力学驱动，零外部美术资源，写实沙漠训练场风格（非霓虹）。

## 运行

```bash
# 直接运行已导出的 Linux 版
./build/linux/fps-anim.x86_64

# 或从工程运行
~/桌面/Godot_v4.7.2-stable_linux.x86_64 --path .
```

Web 版在 `build/web/`，需要 HTTP 服务（如 `python3 -m http.server -d build/web 8080`）。

## 操作

| 按键 | 动作 |
|---|---|
| WASD | 移动 |
| 鼠标 | 视角 |
| 左键 | 射击（连发 600 RPM，弹匣 30 发） |
| 右键 | 机瞄 ADS（FOV 66→46，枪身收拢到准星） |
| R | 换弹（拔匣→丢出→送入新匣→拍底→拉机柄，3.05s） |
| Shift | 冲刺（压低枪口、枪身斜置） |
| Space | 跳跃 / 落地冲击 |
| C | 下蹲 |
| Esc | 释放鼠标 |
| Q | 切换武器（步枪 ↔ 手枪） |
| 1 / 2 | 直接切步枪 / 手枪 |
| F1 | 重置场地 |
| F2 | 播放自动演示序列 |

## 动画系统（`scripts/viewmodel.gd`）

分层叠加，全部在 `_apply_pose()` 合成到枪节点：

1. **基础姿态**：腰射位 ↔ ADS 位，`ads_amount` 线性插值；待机呼吸微浮动。
2. **移动晃动**：8 字 bob，幅度随移动速度/冲刺增大、随 ADS 衰减。
3. **鼠标摇摆**：视角转动带来的武器滞后，过冲后回弹。
4. **后坐弹簧**：每次开火给位置/旋转冲量，弹簧回位；连发时踢腿递增。
5. **换弹轨道**：`track_pos / track_rot / track_mag / track_mag_rot / track_newmag / track_bolt / track_lhand` 七条关键帧轨道，缓动函数支持平滑/缓出/缓入/过冲。
   - 旧弹匣：左手从护木移到弹匣 → 向下拔出 → 脱手瞬间 `_launch_dropped_mag()` 生成独立掉落弹匣，向右下方甩出翻转并受重力下落（3 个对象池）。
   - 新弹匣：`new_mag` 节点从画面左下升起，斜插摆正推入弹匣井，拍底轻顶一下。
   - 拉机柄：bolt 节点后拉复位。
6. **落地冲击**：弹簧驱动枪身下沉 + 枪口下压。
7. **垂直惯性**：上升/下落时枪身滞后。
8. **枪口火焰**：随机旋转/缩放的发光球 + 点光源闪烁；每发抛壳。
9. **横移侧倾**：左右平移时枪身朝移动方向滚转、轻微外摆（`strafe_input`），腰射最明显、ADS 时衰减。
10. **相机动态**：步行时头部起伏（上下 + 左右摆）、落地下压弹簧、鼠标转向头部滚转、横移镜头倾斜；开火时相机上跳略增强。

### 手枪（`scripts/pistol_viewmodel.gd`，分支 `feature/pistol-hands`）

- 15 发弹匣、半自动射速 0.17s、单发后坐更强；`Player.equip("pistol")` 切换，步枪/手枪各自保留 ammo 与姿态。
- 双手握持：右手握把 + 食指扣扳机（可动），左手托握；FOV 基础 66 → ADS 52。
- 腰射构图：`POS_HIP = (0.150, -0.100, -0.360)`、`ROT_HIP = (0.12, 0.24, -0.14)`、`GUN_SCALE = 1.16`，枪口朝前略偏左上，枪身占画面右下。
- 换弹：旧弹匣沿握把轴线退出并抛落 → 左手从画面左下取新弹匣送入握把 → 拍底 → 拉滑套上膛。

### 视角与构图（2026-12-16 调整）

- 腰射位 `POS_HIP = (0.192, -0.190, -0.352)`、ADS 位 `POS_ADS = (0, -0.088, -0.272)`，枪身缩放 1.0，基础 FOV 66 / ADS FOV 46 —— 枪身比之前更近、更大、更占画面右下角。
- 换弹轨道（`track_pos / track_rot / track_mag / track_newmag`）按新距离重排：托枪角度改为向上抬枪口并向左转（`rot.y` 负向），弹匣拔出行程缩短到 0.205，使弹匣在近距下仍全程留在画面内。

## 文件

- `scripts/viewmodel.gd` — 步枪武器动画控制器 + 程序化枪模/弹匣/手臂建模
- `scripts/pistol_viewmodel.gd` — 手枪 viewmodel：双手握持、套筒后坐/空仓挂机、换弹（退匣/送匣/拍底/拉滑套），接口与步枪一致
- `scripts/player.gd` — 第一人称控制器、命中射线、相机后坐/FOV
- `scripts/target.gd` — 人形靶（受击、爆头、倒地、重生）
- `scripts/main.gd` — 场景搭建（写实训练场）、HUD、演示序列
- `shaders/surface.gdshader` — 程序化噪声表面（沙石/混凝土/砖/木/金属）
- `tools/smoke_test.tscn` — 无头冒烟测试（17 项全过）
- `tools/shot.tscn` — 自动跑演示序列并逐帧截图到指定目录（调参用）
- `tools/probe_screen.tscn` — 把换弹时的关键点投影成屏幕像素（JSON 行），用于检查是否出画
- `captures/` — 演示视频与 GIF：`reel.mp4`（完整 8 段）、`reload.mp4`（换弹特写）

## 校验

```bash
python3 <godot-check>/scripts/validate.py --project .   # 0 错误 0 警告
godot --headless --path . res://tools/smoke_test.tscn   # SMOKE_RESULT fail=0
```
