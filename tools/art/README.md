# 游戏美术源文件

`laboratory-observation-wall.svg` 绘制实验室四房间共用的观察窗。层叠的操作台、走道和后方通风设备构成纵深，柔和反光沿玻璃斜过。画面为 1280×520 px，从视口 y=80 到 y=600。下部压暗，衬托地面上的角色、配重和机关。烘焙 PNG 放入 `assets/laboratory/`。

装配站墙面宽 1280 px，高 520 px，从视口 y=80 延伸到地面。`station-wall.svg` 绘制货运线共用的半开货门，门后可见货箱和远处轨道。`station-gantry-control-wall.svg` 绘制龙门机房的承重结构和深井，首领核心与贴地预警区域保持较暗。`station-gantry.svg` 绘制共用桁架，宽 1192 px，高 48 px，边缘采用低亮度反光。局内的青色、琥珀色和红色提示由 Godot 绘制。

`station-relay-wall.svg` 绘制双接线柜、陶瓷插座和弯曲铜缆。`station-rebound-wall.svg` 绘制错层的液压杆、密封波纹和筒体。`station-calibration-wall.svg` 绘制厚观察窗与窗后的测量转鼓。三张墙面的下部压暗，衬托配重、动量开关、减速场和反弹板。

`station-crossfeed-wall.svg` 绘制双路供电舱的检修井和变压器。冷色井壁衬出两侧不同高度的铜制管线，下部压暗以便辨认配重和开关。管线上的检修灯常亮，两个开关的提示由游戏根据实际状态绘制。

`station-receiving-wall.svg` 是收料区墙面，尺寸和位置与共用墙面相同。暖色检修灯衬出凹入式馈电设备的铜排和陶瓷绝缘子。右侧弧形开口露出较冷的检修通道。墙面下部压暗，以衬托玩家、配重和动量开关。Godot 在墙面坐标 (637, 368) 处绘制馈电灯。只有动量开关已接通时，灯才亮起。

`station-deck.svg`（1280×40 px）、`station-track.svg`（1192×20 px）、`station-hoist.svg`（76×116 px）与 `station-cabinet.svg`（78×126 px）绘制地板、轨道、吊车和配电柜。按逻辑尺寸烘焙与显示。地板起点 y=600 对齐物理地面，配电柜灯由动量开关状态决定。

`warden-chassis.svg` 绘制龙门守卫长的横梁、夹具和核心外壳。图形大小为 256×168 px，核心中心为 (128, 114)。`warden-pod.svg` 绘制两侧共用的液压舱，大小为 40×78 px，中心为 (20, 39)。Godot 按战斗阶段移动液压舱并绘制活塞、信号灯、瞄准和地面预警。

`warden-floor-emitter.svg` 绘制 64×36 px 的贴地发射器，中心对齐弹体生成位置。`warden-floor-pulse.svg` 绘制 32×32 px 的贴地弹体轮廓，中心对齐刚体原点。两张图均以两倍分辨率烘焙。Godot 根据实际预警点亮发射器，并根据弹体归属为轮廓着色。

`player-chassis.svg` 绘制玩家维护机器人的浅色陶瓷护板、深色面罩和前伸工具臂。背部设备留在机体另一侧，帮助辨认朝向。`player-foot.svg` 绘制双腿共用的足部。机体逻辑大小为 72×56 px，原点为 (36, 40)。足部逻辑大小为 18×10 px，腿部连接点为 (8, 6)。两张图均以两倍分辨率烘焙。玩家跑动时机体前倾，腾空时双腿回收，闪避时机体下沉、双脚张开。

`guard-charger.svg` 绘制冲撞守卫的低矮履带与楔形撞角，逻辑大小为 60×44 px。`guard-shooter.svg` 绘制射击守卫的外展悬翼与中央炮口，逻辑大小为 64×44 px。`guard-sentinel.svg` 绘制被动守卫的圆形护壳与纵向传感口，逻辑大小为 40×40 px。三张图均以两倍分辨率烘焙。游戏用宽箭头表示冲撞方向，用细虚线表示射击瞄准。

交互物件使用 `kinetic-wheel.svg`（32×32 px）、`switch-cap.svg`（36×12 px）、`rebound-rail.svg`（20×116 px）和 `braking-emitter.svg`（90×10 px）。四张图均以两倍分辨率烘焙。轮芯保留质量和弹性标记，开关与反弹板根据实际激活和反弹状态绘制信号灯，减速场端部保留半透明作用区。

装备与奖励界面共用 `menu-background.svg`（1280×720 px）。`menu-impulse.svg`、`menu-range.svg`、`menu-capacity.svg`、`menu-efficiency.svg` 和 `menu-reaction.svg` 对应冲击、范围、容量、折轨效率和碰撞回收。五张功能图标的逻辑大小均为 88×80 px，以两倍分辨率烘焙。界面缩放图标，原生控件处理焦点、点击和实际装备数据。

使用 [Agent Sprite Forge](https://github.com/0x0funky/agent-sprite-forge/tree/dfdb45086a2a660443215f5780d73c1b0bae401a) 提交 `dfdb45086a2a660443215f5780d73c1b0bae401a` 的 `codeart2d` 烘焙。使用 `resvg-py` 0.5.0。素材由原创 SVG 渲染。`station-palette.json` 提供共用的钢材和锈色。

在仓库根目录运行下列命令。将 `<forge>` 换成该仓库的本地目录，并为每次烘焙指定新的输出目录。

```text
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/laboratory-observation-wall.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/laboratory-observation-wall --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-wall.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/wall --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-relay-wall.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/relay-wall --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-rebound-wall.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/rebound-wall --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-calibration-wall.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/calibration-wall --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-crossfeed-wall.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/crossfeed-wall --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-receiving-wall.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/receiving-wall --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-gantry-control-wall.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/gantry-control-wall --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-gantry.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/gantry --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-deck.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/station-deck --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-track.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/station-track --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-hoist.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/station-hoist --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/station-cabinet.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/station-cabinet --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/warden-chassis.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/warden-chassis --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/warden-pod.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/warden-pod --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/warden-floor-emitter.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/warden-floor-emitter --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/warden-floor-pulse.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/warden-floor-pulse --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/player-chassis.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/player-chassis --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/player-foot.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/player-foot --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/guard-charger.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/guard-charger --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/guard-shooter.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/guard-shooter --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/guard-sentinel.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/guard-sentinel --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/kinetic-wheel.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/kinetic-wheel --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/switch-cap.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/switch-cap --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/rebound-rail.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/rebound-rail --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/braking-emitter.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/braking-emitter --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/menu-background.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/menu-background --backend resvg_py --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/menu-impulse.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/menu-impulse --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/menu-range.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/menu-range --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/menu-capacity.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/menu-capacity --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/menu-efficiency.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/menu-efficiency --backend resvg_py --zoom 2 --strict-qc
python <forge>/skills/codeart2d/scripts/svg_render.py render --svg tools/art/menu-reaction.svg --palette tools/art/station-palette.json --output-dir .export/art-forge/menu-reaction --backend resvg_py --zoom 2 --strict-qc
```

检查各输出的 `codeart-meta.json` 和 `base/` 中的 PNG。将验收后的环境、首领和交互物件素材放入 `assets/assembly_station/`，玩家素材放入 `assets/player/`，普通守卫素材放入 `assets/guards/`，菜单素材放入 `assets/ui/`。
