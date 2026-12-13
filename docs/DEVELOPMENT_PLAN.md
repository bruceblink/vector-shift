# Vector Shift 开发路线与验收标准

## P0 项目初始化

完成独立目录、Godot 工程、版权声明、AGENTS.md、设计文档、技术文档、开发路线、IP 规范、第三方资源登记规范、GitHub CI、可启动实验室场景和启动验证。验收证据是实际 Godot 版本输出、项目解析结果、无头启动结果、可用时的真实窗口结果、Git 提交和 GitHub Actions 结果。

## P1 核心物理系统

按顺序完成玩家移动与跳跃、基础刚体交互、Impulse、Redirect、目标选择与锁定、方向预览、控制能量、距离限制、质量限制、物理实验场和自动化机制回归测试。每项功能单独完成本地验收并提交；未经明确授权不推送、不合并、不触发远端 CI。

## P2 战斗系统

已实现物理碰撞伤害、两个基础敌人、连锁碰撞事件、玩家生命值、Space 重启入口、环境伤害区域、敌方弹体和基础战斗房间状态。正常输入测试覆盖 HUD 区域鼠标冲击、锁定与折轨、速度和能量约束、取消、超距、失效玩家及目标删除。测试夹具固定布局，不等同于默认战斗房间通关。

已修复碰撞伤害读取求解后速度的问题。Combat System 在每个物理步的输入与移动完成后，采集刚体速度；后续真实接触使用该样本结算相对速度。同一物理步的同一对刚体只记录一次碰撞。保持既有伤害和连锁阈值，未修改默认关卡布局或注入伤害。

本地阶段验收：
- Godot 4.7.2 真实接触测试验证高速伤害、低速不伤害、动量传递、折轨命中、弹体单次伤害及敌人接触。
- 默认房间通过玩家移动与鼠标冲击清场，检查两个敌人失效、玩家存活以及唯一清场信号，不直接改写场景物理状态或调用伤害方法。
- Linux X11 虚拟显示环境实际窗口启动和系统输入烟雾检查通过；不等同于真人手感或三平台验证。
- P2 远端 CI 已通过并完成合并：[PR #2](https://github.com/bruceblink/vector-shift/pull/2)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48708185479)。真人试玩和三平台构建仍在 P4。

## P3 装备构筑

按独立增量完成矢量驱动器、驱动模块、矢量模块、反应模块、供能模块及组合验证。

- S1：Resource 驱动器和模块定义、驱动/矢量/容量型供能模块、三个模块组合、运行时只读参数快照及非法组合拒绝。默认装备兼容 P2；测试覆盖正常输入和能量拒绝。已通过远端 CI 并合并（[PR #3](https://github.com/bruceblink/vector-shift/pull/3)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48709543530)）。
- S2：新增 Kinetic Reclaimer 与 Reserve Cell，支持四槽恢复组合；真实敌人损伤触发一次性部分折轨成本回收，有限储备延迟转移。覆盖正常输入、真实碰撞、重复与无关来源、零成本、低速无伤害、过期、失效、容量、锁定及重启边界。已通过远端 CI 并合并（[PR #4](https://github.com/bruceblink/vector-shift/pull/4)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48714719618)）。
- S3：新增重载耦合器、六模块装备目录、启动装配菜单与实时参数预览；枚举并实例化 36 种合法组合，验证重载实际操控、标准房间真实输入清场及清场后重新装配。已通过远端 CI 并合并（[PR #5](https://github.com/bruceblink/vector-shift/pull/5)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48716759653)）。

P3 完整验收通过。六个原型模块与 36 种合法组合已实现。进入 P4 后装备固定于整轮试验，不实现正式随机掉落或成长系统。

## P4 原型验收

- S1：四房间连续原型、教学与动量中继目标、综合战斗悬空守卫；固定整轮装配、房间资源独立初始化、明确放弃整轮。标准装备正常输入连续通关、实际中继命中与付费折轨命中，以及第二轮装备隔离/放弃测试已通过远端 CI 并合并（[PR #6](https://github.com/bruceblink/vector-shift/pull/6)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48718694083)）。
- S2A：原创程序化角色/敌人/刚体与工业背景、HUD 层次、实时折轨报价和双向速度箭头、有限运动轨迹与事件反馈、窗口失焦清理、固定目标拒绝及离场弹体回收。17 项完整烟雾测试通过，新增反馈测试额外重复三次通过，标准四房间通关和反馈测试通过 Linux OpenGL 实际渲染复验。已通过远端 CI 并合并（[PR #7](https://github.com/bruceblink/vector-shift/pull/7)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48720968213)）。
- S2B-1：完成精密/重载两套代表性装备的四房间连续真实输入回归；整房重试、资源重建边界、重试次数和物理模拟时间统计。已通过远端 CI 并合并（[PR #8](https://github.com/bruceblink/vector-shift/pull/8)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48722232417)）。
- S2B-2A：新增轻质弹性刚体、减速场、动量开关及真实事件反馈，中继房初始高度校正。四类原型可操控物体及三种机关已实现；中继房等待两秒后仍通过真实输入，中继开关不可绕过。已通过远端 CI 并合并（[PR #9](https://github.com/bruceblink/vector-shift/pull/9)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48725762113)）。
- S2B-2B：新增地面冲撞守卫、悬空射击守卫、固定方向预警与受击打断、有限动态弹体及折回攻击，保持真实碰撞伤害；验证躲避、冷却、遮挡、容量、生存期、动态碰撞注册和装备反应回收。保留三套装配连续通关。已通过远端 CI 并合并（[PR #10](https://github.com/bruceblink/vector-shift/pull/10)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48736689514)）。
- S2C-1：复现高速冲击穿墙，加入玩家主动冲量 1400 px/s 速度边界、实时物理速度报价、路线刚体形状连续碰撞检测；验证同帧多次冲击/折轨、斜向限幅、外部高速保持、真实敌人碰撞及动态弹体回收。保留三套装配连续通关；已通过远端 CI 并合并（[PR #11](https://github.com/bruceblink/vector-shift/pull/11)、[Actions](https://github.com/bruceblink/vector-shift/actions/runs/48738454686)）。
- S2C-2A：枚举 36 套合法装配，经实际应用入口与正常输入完成 144 个房间；增幅配置使用真实守卫弹体折回，非增幅配置使用刚体折轨。增加根据实际装备参数生成的策略提示与四房间离场报告，记录生命、能量、储备、连锁、模拟耗时和重试。已通过 [PR #12](https://github.com/bruceblink/vector-shift/pull/12) 对应 [远端 CI](https://github.com/bruceblink/vector-shift/actions/runs/48742464860)，按最新本地优先规则暂不合并。
- S2C-2B：后续真人试玩可验证手感、关卡难度、重载装配的低能量容错和实际体验时长，再根据反馈决定是否调整参数。真人试玩已从本阶段完成条件移出，记录方式见 [真人试玩清单](PLAYTEST_ACCEPTANCE.md)。
- S3-A：本地 Windows x86-64、macOS Universal、Linux x86-64 私有试玩构建。固定导出模板及 SHA-256，按本地 Git 提交导出，校验包格式、资源边界、许可证及 Linux 实际启动。三平台导出和校验均通过，Linux 归档解包后的无头启动、1280×720 窗口、正常鼠标进入实验室与基础键盘输入通过；源提交及本地证据详见 PLAYTEST_BUILD.md。已完成本地验收，不推送、不发布。
- S3-B1：完善连续试验暂停、有效物理时钟、输入隔离和操作指引；完成报告支持显式本地 JSON、墙钟与暂停时间、原装配和打包身份。本地专项验收通过，23/23 游戏烟雾测试、9/9 构建校验器测试通过，36 套装配与 144 房间矩阵继续通过。三平台试玩包重新构建及身份校验通过，Linux 归档实际窗口暂停/恢复通过；源提交及证据见 PLAYTEST_BUILD.md。只提交本地 Git，不向远端写入。
- S3-B2A：Linux 最终试玩归档黑盒回归及跨平台报告结构校验。使用实际窗口键鼠、可见物理反馈和显式保存 JSON；最终工具连续三次完成四房间，构建身份、资源和时间合计正确，保留早期定位/时序失败证据；17 项工具单元测试通过。已完成本地验收。
- S3-B2B：按 2026-12-12 确认的范围，Windows 和 macOS 完成本机运行检查即可结束 P4。
  - Windows 使用 `0392672` 的导出包检查装配菜单、教学房和修复后的减速提示。同一提交的源工程通过实际渲染窗口中的四房间自动化通关和报告保存测试。证据见 [Windows 候选检查](PLAYTEST_BUILD.md#p4-s3-b2b-试玩候选检查2026-12-12)。
  - macOS 使用 `201a1b5` 的导出包通过解包后的无头启动，同一提交的源工程通过 macOS 显示后端的 1920×1080 最小窗口尺寸检查。后续运行时代码只调整了教学房减速标签的绘制位置。证据见 [macOS 本机记录](PLAYTEST_BUILD.md#macos-本机试玩构建记录2026-12-12)。

P4 已按上述平台测试范围完成本地验收。正式美术、声音、成长系统和首领仍在 P5 范围。

## P5 垂直切片

原型验收通过后开发第一个正式区域“废弃装配站”，再引入完整 Roguelite 成长、正式美术、声音、首领和存档系统。

- 装配站首段包含收料区和装运区。玩家从装配菜单带入所选模块，用配重启动收料区的动量开关，再以货物撞击装运区守卫。清场后返回装配菜单。房间重试保留前一工段的进度。
- 装配菜单支持简体中文和英文。界面语言覆盖两个区域的提示、装备说明、战斗反馈、暂停和试验报告，选择保存在本机。

## Release 工程治理

- 当前工程版本 0.1.0；P5 仍在开发，尚不冻结正式发行版本。
- 每次版本准备同步 README、CHANGELOG、工程和导出版本、构建脚本及部署手册。
- 版本准备 PR 通过 CI 后合并；对准确主线候选运行发布候选 CI。通过后才允许在另行授权下创建正式 Tag。
- 三平台产物、签名（按发行范围）、SHA-256、构建身份和 GitHub Release 的验收独立于 P4/P5 功能完成状态。
- 详细门禁见 [Release 规范](RELEASE.md)；操作见 [部署手册](DEPLOYMENT.md)。
- Linux 导出包综合房黑盒定位修复：连续屏幕样本运动预测，既有归档连续四次完整通关及 29 项工具测试通过；保留旧失败记录和目标设备验收边界。见 [试玩构建记录](PLAYTEST_BUILD.md#linux-黑盒弹体跟踪修复2026-12-13)。

## 当前验收条件

- Godot 4.7.2 可用并且项目解析无错误。
- 应用入口能创建装备菜单，进入实验室后能创建玩家、地面、平台和两个刚体实验物。
- 玩家脚本能响应移动、跳跃和闪避输入。
- 工程目录不包含 Polygon Relay 或 n-gon 的运行时代码和资源。
- CI 只在工程配置、代码、场景、运行时资源、测试或工作流变更时运行；排除文档目录及 .md、.mdx、.rst、.adoc、.asciidoc 文件。纯文档变更不触发 CI；混合变更仍须验收。
