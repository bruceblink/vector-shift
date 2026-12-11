# Vector Shift

Vector Shift（矢量偏移）是一款原创的 2D 物理动作 Roguelite。玩家控制维护机器人，通过 Impulse（冲击）与 Redirect（折轨）改写物体运动，让环境碰撞产生战斗结果。

核心宣传语是 **Rewrite Motion. Turn the World into Your Weapon.**

当前版本是 `Prototype 0.1 — Motion Laboratory`。本阶段用于验证移动、刚体交互、冲击、折轨、目标锁定和持续运动资源的基础体验。项目使用 Godot 4.7.2 和 GDScript，目标平台是 Windows、macOS、Linux。

## 运行

1. 安装 Godot 4.7.2。
2. 在 Godot Project Manager 中导入本目录。
3. 运行 `scenes/laboratory/motion_laboratory.tscn`。

命令行启动检查使用以下命令。

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --editor --quit
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 3
```

## 当前操作

- `A / D` 移动
- `Space` 跳跃
- `Shift` 闪避
- 鼠标左键执行定向冲击（Impulse）
- 鼠标右键按下锁定运动目标，移动鼠标指定方向，释放右键执行折轨（Redirect）
- `Esc` 取消当前折轨锁定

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
- [ ] P2 阶段远端 CI 与合并验收（以候选提交和实际 Actions 记录为准）
- [ ] P3 装备构筑
- [ ] P4 原型验收

完整手感、真实显示设备和 Windows/macOS/Linux 三平台构建仍属于 P4 验收范围。

## IP 与资源

Vector Shift 是独立原创项目。项目不复制 Polygon Relay 或 n-gon 的源代码、关卡、角色、美术、音频、剧情和其他受保护内容。第三方资源和人工智能生成素材必须先登记来源、许可证和使用范围，详见 `docs/IP_POLICY.md` 与 `docs/THIRD_PARTY_ASSETS.md`。
