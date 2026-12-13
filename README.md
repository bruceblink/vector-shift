# Vector Shift

Vector Shift（矢量偏移）是一款原创的 2D 物理动作 Roguelite。玩家控制维护机器人，通过 Impulse（冲击）与 Redirect（折轨）改写物体运动，让环境碰撞产生战斗结果。

核心宣传语是 **Rewrite Motion. Turn the World into Your Weapon.**

当前工程版本：`0.1.0`（开发中，未正式发布）。P4 原型已按约定范围完成验收，当前推进 P5 垂直切片“废弃装配站”。项目使用 Godot 4.7.2 和 GDScript，目标平台是 Windows、macOS、Linux。

## 运行

1. 安装 Godot 4.7.2。
2. 在 Godot Project Manager 中导入本目录。
3. 运行项目（F5），在装备选择界面选好模块，然后进入废弃装配站或 Motion Laboratory。
4. 若仅调试物理机制，可直接运行 `scenes/laboratory/motion_laboratory.tscn`（F6）。

命令行启动检查使用以下命令。

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --editor --quit
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 3
```

正常运行的初始窗口为 `1920×1080`，逻辑视口保持 `1280×720` 以兼容现有物理布局。Linux 黑盒工具的固定窗口尺寸属于自动化验证参数。

## 当前操作

游戏支持简体中文和英文。首次启动时跟随系统语言，装配菜单右上角的 **中文 / English** 可即时切换，游戏会记住本机选择。试玩报告界面使用当前语言，本地 JSON 保留原字段和装备标识。

在装配菜单选择模块后，点击 **ENTER ABANDONED ASSEMBLY STATION** 可进入废弃装配站。先将轨道配重击入收料区的动量开关，再到装运区用货物撞击守卫。完成两个工段后返回装配菜单。下方 **ENTER LABORATORY** 进入原有四房间试验。

启动时选择四个装备槽位，实时预览参数，点击 ENTER LABORATORY 进入四房间试验。完成当前房间后点击 NEXT ROOM 进入下一间；第四间完成后点击 FINISH / LOADOUT 返回装备界面。ABANDON TRIAL 需再次点击 CONFIRM ABANDON 才会放弃整轮，清除进度且不计完成。玩家普通重启不刷新能量。RETRY ROOM 需再点击 CONFIRM RETRY，才会重建未完成的当前房间；丢弃该房间的全部状态，保留此前通过的房间及装配。

- `A / D` 移动
- `Space` 跳跃
- `Shift` 闪避
- 鼠标左键执行定向冲击（Impulse）
- 鼠标右键按下锁定运动目标，移动鼠标指定方向，释放右键执行折轨（Redirect）
- `Esc` 优先取消当前折轨锁定；未锁定时暂停或恢复连续试验
- `P` 直接暂停或恢复，暂停面板也提供恢复按钮

## 目录

- `assets/` 保存美术、音频、字体和着色器资源
- `docs/` 保存设计、技术、路线和许可证记录
- `scenes/` 保存 Godot 场景
- `scripts/` 保存按职责划分的 GDScript
- `resources/` 保存可复用 Godot Resource
- `tests/` 保存机制回归测试

## 开发状态

- [x] P0 项目初始化
- [x] Godot 4.7.2 空白物理实验室场景
- [x] 玩家基础移动、跳跃和闪避入口
- [x] 两个可观察的刚体实验物
- [x] P1 Vector System 第一段目标选择、冲击、折轨和限制
- [x] P2 Combat System 第一段实现：碰撞伤害、基础敌人、连锁事件、玩家生命值、环境伤害、敌方弹体与基础战斗房间
- [x] P2 正常输入回归：冲击、折轨、取消、失效目标和能量边界
- [x] P2 真实碰撞回归：碰撞前速度、伤害阈值、动量传递、折轨命中和接触去重
- [x] P2 默认房间自动化正常输入通关：两个敌人失效，玩家存活，唯一清场事件
- [x] P2 Linux X11 虚拟显示窗口启动和输入烟雾检查
- [x] P2 阶段远端 CI 与合并验收（[PR #2](https://github.com/bruceblink/vector-shift/pull/2)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48708185479)）
- [x] P3-S1 矢量驱动器、驱动/矢量/容量型供能模块和基础组合验收（[PR #3](https://github.com/bruceblink/vector-shift/pull/3)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48709543530)）
- [x] P3-S2 反应模块、有限储备供能与伤害/能量循环边界验收（[PR #4](https://github.com/bruceblink/vector-shift/pull/4)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48714719618)）
- [x] P3-S3 六模块装备目录、36 种合法组合、实时预览与装备交互验收（[PR #5](https://github.com/bruceblink/vector-shift/pull/5)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48716759653)）
- [x] P4-S1 四房间连续流程与正常输入通关验收（[PR #6](https://github.com/bruceblink/vector-shift/pull/6)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48718694083)）
- [x] P4-S2A 矢量操控可读性、程序化视觉、窗口失焦与离场弹体生命周期验收（[PR #7](https://github.com/bruceblink/vector-shift/pull/7)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48720968213)）
- [x] P4-S2B-1 精密/重载两套代表性装备连续通关、整房重试与耗时统计验收（[PR #8](https://github.com/bruceblink/vector-shift/pull/8)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48722232417)）
- [x] P4-S2B-2A 轻质弹性刚体、减速场、动量开关与中继房初始高度校正验收（[PR #9](https://github.com/bruceblink/vector-shift/pull/9)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48725762113)）
- [x] P4-S2B-2B 地面冲撞守卫、悬空射击守卫及动态弹体折回验收（[PR #10](https://github.com/bruceblink/vector-shift/pull/10)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48736689514)）
- [x] P4-S2C-1 高速冲量边界、同帧速度一致性、路线 CCD 与动态弹体生命周期验收（[PR #11](https://github.com/bruceblink/vector-shift/pull/11)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48738454686)）
- [x] P4-S2C-2A 全部 36 套装配连续通关、装配策略提示与房间结果报告（本地验收）
- [x] P4-S2C-2A 远端 CI 通过（[PR #12](https://github.com/bruceblink/vector-shift/pull/12)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48742464860)）
- [x] PR #12 已合并（[PR #12](https://github.com/bruceblink/vector-shift/pull/12)）
- [ ] 后续真人试玩、手感和关卡平衡评估
- [x] P4-S3-A 三平台私有试玩包本地导出、资源/架构校验与 Linux 实际窗口启动（本地验收）
- [x] P4-S3-B1 暂停与输入隔离、本地试玩 JSON、构建身份追溯与更新后的三平台试玩包（本地验收）
- [x] P4-S3-B2A Linux 导出包黑盒四房间完整通关、显式报告保存及构建身份校验（本地验收）
- [x] P4-S3-B2B Windows 与 macOS 本机运行检查（本地验收）
- [x] P5 废弃装配站首段：收料区与装运区（[实现提交](https://github.com/bruceblink/vector-shift/commit/5efa09a)）
- [x] 简体中文与英文切换、语言偏好本地保存（[实现提交](https://github.com/bruceblink/vector-shift/commit/e1e7e29)）
- [ ] P5 完整垂直切片、正式美术与声音、成长、首领及存档
- [ ] 正式版本发布

P4 已按 Windows 和 macOS 本机运行检查的范围完成本地验收。参见 [开发计划](docs/DEVELOPMENT_PLAN.md#p4-原型验收)。

## P3 装备实验

默认场景使用 `resources/equipment/standard_driver.tres`，保持 P2 参数。可在 Godot Inspector 中选择 VectorSystem 节点，将 Driver Config 改为 `resources/equipment/laboratory_combo.tres`，重新运行场景进行组合实验。

实验组合包含 Drive Amplifier、Precision Lens 和 Expanded Cell。它将冲击强度从 420 提升至 525、距离从 420 px 提升至 504 px、质量上限从 3.0 降至 2.55、能量容量从 100 提升至 140，并将折轨成本系数从 0.12 降至 0.096。数值为原型实验参数，不代表正式平衡。

另一组 `resources/equipment/recovery_combo.tres` 装备 Drive Amplifier、Precision Lens、Kinetic Reclaimer（动能回收器）及 Reserve Cell（储备电芯）。控制能量容量为 100；付费折轨后的同一物体在 120 个物理帧（2 秒）内首次实际损伤敌人时，返还该次成本的 25%。再次折轨替换旧资格；免费冲击、零成本折轨、资格过期和玩家失效均不能产生或保留旧资格。储备电芯提供每房间 30 点独立储备；距最近付费折轨 45 帧后，以每秒最多 10 点补充未满能量。锁定与失效时暂停。扩容电芯与储备电芯同属供能槽，不能同时安装。

第六个模块 Mass Coupler（重载耦合器）位于矢量槽，与 Precision Lens 互斥：操控距离 336 px、质量上限 4.2、折轨成本系数 0.138。它以缩短距离和增加折轨成本换取重载操控。四个槽位的六个模块和空槽可组成 36 种合法装配。

正常入口提供装备选择和实时参数预览。整轮试验保持同一装备；进入每个新房间时独立初始化生命、控制能量和储备。普通玩家重启既不补满能量，也不刷新储备或恢复已清除的资格。整轮完成或明确放弃后才可返回装配，保留上次选择。

## P4-S1 四房间试验

1. Motion & Redirect：移动至少 60 px、实际跳跃、冲击并完成一次正成本折轨。
2. Dynamic Combat：沿用基础战斗布局，击败两名会预警并主动冲撞的地面守卫。
3. Momentum Relay：至少一次高速实验刚体间接触，激活动量开关，并击败中继守卫。
4. Combined Trial：地面与悬空守卫、危险区及敌方弹体；利用冲击与向上折轨击败守卫。

四个房间使用原有 Godot 物理系统，不通过脚本强制击杀。标准装备的连续输入回归已验证全部四间；其中第三间的中继刚体实际造成伤害，第四间的付费折轨实际命中悬空目标。S1 当时仅验收标准装配；后续 S2C-2A 已完成 36 种合法装配的连续通关自动化矩阵。当前图形为原创程序化原型表现，HUD 支持简体中文和英文，目标体验时长及真人手感尚未验证。

## P4-S2A 操控与视觉反馈

- 悬停显示刚体质量、速度及不可控原因；重叠目标优先选择符合操控约束的对象。
- 折轨锁定时显示原运动箭头、目标方向箭头、实时预计能量成本与可执行状态。预计成本和释放结算共用同一计算，释放时按当时位置与速度重新验证；箭头不代表精确未来碰撞轨迹。
- 原创程序化维护机器人、地面与悬空敌人轮廓、分层刚体外壳、工业装配舱背景和房间状态栏。走路、闪避与受击反馈不改变角色碰撞形状。
- 实际冲击、折轨、动量传递及损伤产生短时轨迹和事件反馈；每房间最多 24 个效果、24 条轨迹、每条 12 个采样点。
- 窗口失焦清空待执行矢量操作和锁定。路线房间离场弹体自然回收，不影响房间内折轨或敌人清场规则。

新增反馈回归验证真实输入、实时扣费、能量不足拒绝、目标删除、固定物体、模拟失焦信号、表现层容量及离场弹体。实测报价与实际释放均为 71.7842 点，剩余 28.2158 点。整套 17 项烟雾测试及标准四房间连续通关通过；反馈测试和四房间流程均通过 Linux X11 OpenGL 软件渲染复验。原型仍未完成人工手感、代表性装备全部通关、性能及三平台验收。

## P4-S2B-1 代表性装配与重试

标准装备之外，精密透镜 + 动能回收器 + 扩容电芯、重载耦合器 + 动能回收器 + 储备电芯均已通过自动化真实输入连续通关。重载组合必须靠近目标，且以较小角度折轨，避免超过能量预算。测试未降低敌人伤害或更改关卡物理布局。

整房重试仅在未完成房间可用，二次点击确认；删除旧房间，重新初始化生命、能量、储备、敌人和目标进度，不保留上一轮的伤害、锁定或回收资格。完成房间不允许重试；整轮累计时间和重试次数保留。菜单显示物理模拟秒数与重试次数，未完成整轮不计通关；完成后菜单等待不计时。自动化时间不是人工游玩时间，尚未验收八至十二分钟体验目标。

## P4-S2B-2A 物体与环境机关

四类原型可操控物体为标准刚体（质量 1.0）、重载刚体（2.5）、轻质弹性刚体（0.75）及敌方弹体（0.4）。弹性刚体使用 Godot PhysicsMaterial（回弹系数 0.85），可通过壁面反弹调整运动路线。教学房右侧提供弹性刚体与减速场的可选实验。

环境机关包括既有危险区、新增减速场与动量开关。减速场只对本房间实验刚体每次进入施加一次反向冲量，默认减少 45% 线速度，不改变方向、不补充控制能量。动量开关需要实验刚体进入感应区时满足质量乘速率不低于 180（游戏内部质量单位·px/s），每房间仅激活一次；中继房必须同时完成中继接触、开关激活和敌人清场。

中继房玩家及实验刚体初始高度对齐，等待两秒后仍可完成真实输入中继。实测弹性刚体冲击初速度 560 px/s，首次减速至 308 px/s，壁面水平速度回弹比 0.85；动量开关实测触发值 600。三套代表性装备四房间回归继续通过。敌人主动行为见下节；后续 S3 已完成三平台试玩导出，人工体验时长仍待评估。

## P4-S2B-2B 主动敌人与折回攻击

- 地面冲撞守卫：稳定落地后，在水平警戒距离 220 px 内且高度差不超过 65 px 时，锁定冲撞方向，预警 0.60 秒，然后施加真实中心冲量（基准速度增量 480 px/s）。
- 悬空射击守卫：在 520 px 警戒距离内、视线无遮挡时，锁定方向并预警 0.75 秒，发射质量 0.4、初速度 360 px/s 的可操控实体弹体。
- 两者释放或中断后进入 2.5 秒冷却；蓄力时受到真实伤害、速度超过打断阈值或玩家失效会中断。预警方向不自动跟踪。伤害仍由实际碰撞结算，不覆盖刚体运动。
- 新发射弹体在被玩家成功操控前豁免同阵营碰撞，成功冲击或折轨后解除豁免；每房间最多 3 枚动态守卫弹体，最长生存期 4 秒，撞击静态结构、命中玩家或离场时回收。弹体仍可能伤害玩家，折回成功不提供无敌效果。

中继房保留被动靶机。原独立实验室保留既有被动敌人与预置弹体，便于复现实验。动态守卫在实际路线第二、第四房间启用。隔离夹具实测地面冲撞使玩家生命降至约 85.79，射击命中降至 82；实际输入可躲避两种攻击。折回动态弹体消耗 34.56 点能量，造成 24 点有效伤害击败悬空守卫，安装动能回收器后剩余能量约 74.08。保留标准、精密、重载三套装备连续通关回归。正式巡逻、真人手感和全部装备组合平衡尚未验收。

## P4-S2C-1 高速物理稳定性

同一物理步内连续 24 次标准冲击曾使刚体达到 10080 px/s，造成路线墙体穿透。当前将玩家主动 Impulse 产生的速率限制为原型参数 1400 px/s；使用真实速度矢量和计算沿请求方向剩余可施加冲量。未达到限制的正常冲量保持原强度，部分可用时施加限幅冲量，无剩余空间时拒绝并提示 SPEED LIMIT。此限制不是全局速度截断：碰撞、重力等其他来源仍可能产生更高速度；已有高速物体不强制减速，折轨继续保持实际速率并支付原公式成本。

冲击、锁定和折轨读取 PhysicsServer2D 即时线速度，避免同帧多输入依据过时的节点缓存。只在实际施加冲量后清除对应反应回收资格。路线房间刚体启用形状连续碰撞检测；动态守卫弹体继续使用同类检测及原寿命/离场回收规则。独立实验室保持原碰撞配置以便复现实验。

实际输入回归：24 次冲击只接受 420、420、420、140 四次冲量，达到 1400 px/s；与右墙真实接触且未出界。同帧冲击与折轨实际消耗约 71.2764 点，保留 420 px/s；斜向冲击按矢量和限幅；外部 1500 px/s 样本不被截断并可折轨；高速碰撞实际造成单次 40 点伤害；驱动增幅器的动态弹体实际限幅冲量为 416，撞墙后回收且清除采样和轨迹。原型速度参数仍待真人试玩和跨平台稳定性验收。

## P4-S2C-2A 全装备通关与试玩报告

启动装配界面显示根据实际装备参数生成的策略提示。增幅驱动提高速度，也会提高折轨成本；综合房可改用轻质敌方弹体折回。重载耦合器缩短控制距离，玩家应接近目标后再锁定。提示不修改装备数值、伤害、能量或关卡布局。

完成四房间后，点击 View trial report 查看各房间离场时的生命、控制能量与容量、剩余储备、连锁计数，以及累计模拟耗时和重试次数。时间包含当前房间各次重试及清场后等待，不包含装配菜单和场景切换；生命、能量、储备和连锁为最终成功离场的当前房间状态，不是全部失败尝试的累计损伤。报告只保存在本次返回的装配界面中，修改下一轮装备不会改写报告，放弃整轮不产生完成报告。

完整自动化矩阵枚举四槽 36 套合法装配，使用原生菜单选择、键鼠输入、真实碰撞与清场推进，完成 144 个房间。18 套非增幅装配使用刚体折轨，18 套增幅装配通过实际敌方射击折回悬空守卫。固定物理帧模式下实测整轮模拟时间 11.10–12.37 秒；全部离场生命为 100，最低离场控制能量为 2.5129（无其他模块的重载耦合器组合）。这只证明所测策略存在完整可行路径，不证明全部玩法、等待时长或人体操作条件下的平衡。重载低能量组合应重点纳入真人试玩。八至十二分钟目标尚未验收。

复跑完整矩阵：

```bash
godot --headless --fixed-fps 60 --path . --script res://tests/full_loadout_matrix_smoke.gd
```

## P4-S3-A 本地试玩构建

使用固定 Godot 4.7.2 官方模板，在 Linux x86-64 宿主上从本地 Git 提交生成 Windows x86-64、macOS Universal 和 Linux x86-64 私有试玩包。构建脚本 `tools/build_playtest.py` 校验模板、资源包内容、二进制架构并生成 SHA-256 清单；不下载、不推送、不发布。详见 [本地试玩构建说明](docs/PLAYTEST_BUILD.md)。

## P4-S3-B1 试玩会话与本地报告

连续试验支持 P 暂停/恢复、Esc 优先取消折轨锁定（无锁定时暂停/恢复）以及 HUD 暂停按钮。暂停冻结玩家、刚体、主动敌人预警、弹体寿命、能量恢复与有效物理步计时；清理跨暂停的临时输入和锁定，不重置已支付折轨资格或资源。独立实验室仍保留原 Esc 取消行为。

完成四房间后，在 View trial report 中查看物理模拟时间、整轮墙钟时间（含暂停）、暂停墙钟时间和原装配数值快照。点击 Save JSON locally 才在 `user://playtest_reports/` 写入独立 JSON 文件；报告包含平台、引擎版本、打包身份、装备 ID、离场资源、重试与耗时，不包含账户或设备标识，不自动上传。正式本地构建在临时源码副本中生成资源 `resources/playtest_build.json`，将准确源提交与源文件树写入游戏包；编辑器直接运行标记为 unpackaged。真人反馈仍需由实际试玩者提供。

## P4-S3-B2A 导出版本完整试玩回归

Linux X11 黑盒工具 `tools/verify_linux_playtest.py` 从经过 SHA-256 校验的最终试玩归档解包，以系统键鼠及屏幕观察完成四房间并点击游戏内保存按钮，校验实际 JSON。它不读取或修改游戏内存、能量、伤害、场景位置或清场状态。工具依赖 Linux X11、xdotool、xwininfo、Python 3.12+ 与 Pillow；使用独立 Xvfb，避免操作用户实际桌面。失败保留截图和日志；第二房间最多三次正常尝试。当前工具固定原型逻辑视口和验证窗口为 `1280×720`，不保证不同设备上的输入时序。 综合房通过连续截图跟踪飞向玩家的弹体，估计点击时刻位置；排除静止或异常运动候选，保留按下与释放截图。工具不读取游戏状态，不修改碰撞、伤害或能量。

`tools/verify_playtest_report.py` 可独立校验 Linux、Windows 或 macOS 完成报告与相应构建 manifest.json；这仅是结构和身份校验，不是签名或真人认证。复跑说明见 [本地试玩构建](docs/PLAYTEST_BUILD.md)，人工验收使用 [真人试玩清单](docs/PLAYTEST_ACCEPTANCE.md)。

## CI 触发规则

纯文档变更（README.md、AGENTS.md、CHANGELOG.md、docs/ 等文档目录以及 Markdown、reStructuredText、AsciiDoc 文件）不触发 GitHub Actions 游戏检查。代码、场景、工程配置、游戏资源、测试与工作流变更仍触发检查；混合提交只要包含上述运行时或工程文件，就必须通过 CI。

## 构建、部署与发布

- [部署手册](docs/DEPLOYMENT.md)：固定工具链、三平台构建、安装、完整性和签名边界。
- [Release 规范](docs/RELEASE.md)：版本准备、CI、Tag、产物验收和 GitHub Release。
- [CHANGELOG](CHANGELOG.md)：未发布变更与历史开发记录。

正式发布必须先核验版本准备后的准确主线提交的 CI；历史试玩包不等于正式发行包。纯文档提交仍不自动触发游戏 CI，可针对主线手动执行发布候选检查。

## IP 与资源

Vector Shift 是独立原创项目。项目不复制 Polygon Relay 或 n-gon 的源代码、关卡、角色、美术、音频、剧情和其他受保护内容。第三方资源和人工智能生成素材必须先登记来源、许可证和使用范围，详见 `docs/IP_POLICY.md` 与 `docs/THIRD_PARTY_ASSETS.md`。
