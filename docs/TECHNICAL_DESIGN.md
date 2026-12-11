# Vector Shift 技术设计

## 命名规则

Vector System（矢量系统）只计算目标选择、锁定状态、运动改变请求和能量成本。Physics System（物理系统）只执行刚体和角色的物理行为。Combat System（战斗系统）只接收物理碰撞结果并产生伤害和战斗事件。World 场景负责房间节点和环境机关。UI 负责向玩家显示目标、方向和能量状态。

## 当前架构

Godot 原生 Node2D、CharacterBody2D、RigidBody2D、StaticBody2D、CanvasLayer、场景和 GDScript 组成初始工程。`scenes/laboratory/motion_laboratory.tscn` 是当前入口。`scripts/core/laboratory.gd` 负责实验室背景和提示。`scripts/player/laboratory_player.gd` 负责玩家移动、跳跃和闪避。`scripts/physics/laboratory_body.gd` 负责实验刚体的可视化和碰撞监听准备。`scripts/vector/vector_system.gd` 负责目标点查询、Impulse、Redirect、能量成本和操控限制。`scripts/enemies/kinetic_enemy.gd` 负责基础敌人的生命值与已结算伤害。`scripts/combat/combat_system.gd` 统一监听真实刚体接触、采样速度、结算相对速度与战斗事件，并显示战斗反馈。

## 物理边界

物理更新使用 Godot 2D 默认固定物理步长，每秒 60 次。移动对象必须使用质量、速度和冲量计算。跨平台逐帧确定性不属于产品要求，测试检查结果范围和规则约束。目标锁定不冻结对象。后续 Vector System 只能通过刚体 API 改变速度或施加冲量，不能直接替代 Physics System 的位置积分。

## 矢量输入与成本

鼠标事件保留 Viewport 坐标，转换到世界坐标后在物理步执行目标查询和操控请求。实验室 HUD 不拦截游戏鼠标事件。折轨使用释放时的速度模长，保持原速率。成本为目标质量乘以实际速度矢量变化的模长，再乘以 0.12。锁定和释放均检查目标有效性、质量、距离与最小运动速率；取消、失败或失效不消耗能量。玩家失效立即取消锁定并清除待处理请求。

## 装备构筑与参数快照

`scripts/equipment/vector_driver.gd` 定义基础矢量驱动器及四个装备槽。`scripts/equipment/vector_module.gd` 定义单个模块及参数倍率。当前实现驱动槽（冲击强度）、矢量槽（距离、质量上限、折轨成本）和供能槽（容量）；反应槽明确拒绝安装，等待实际反应机制实现。

每槽最多安装一个模块；ID 不可重复，倍率必须有限并处于 [0.5, 1.5]，不得修改不属于当前槽位的参数。驱动器按基础值与对应倍率相乘形成数值快照；组合结果与模块顺序无关。Vector System 在进入房间时验证并取得快照，能量仅初始化一次。非法资源关闭矢量操控，禁止回退默认权限。当前不支持运行中换装；共享资源和返回快照的修改不影响已启动房间。默认数值保持 P2，折轨仍保持速率并按质量、速度矢量变化和装备成本系数扣除能量，能量不足不执行。玩家重启不补充能量。

## 碰撞速度与去重

Combat System 的物理处理优先级为 100，在当前实验室的移动和矢量输入之后执行。每次采样从 PhysicsServer2D 获取同一物理步所有场景直属刚体的线速度（包含刚施加的冲量），并记录玩家实际移动速度。下一个物理同步阶段的 body_entered 事件使用该样本计算相对速度，不使用碰撞求解后近似相同的速度。该方案是固定步采样，不保证重建子步接触瞬间速度；不改变 Godot 碰撞求解和动量传递。

同一物理步按无序实例 ID 对去重；持续接触由引擎的 body_entered 生命周期控制，不重复结算。刚体间相对速度达到 80 px/s 才计入连锁统计；超过敌人伤害阈值时按既有系数扣血。敌人与玩家接触单独结算；弹体自身负责一次性玩家伤害，Combat System 不重复扣血。当前采样范围为实验室直接子节点；动态生成房间与物体时需扩展注册生命周期。

## 事件边界

后续实现通过信号传递 `target_locked`、`target_released`、`impulse_applied`、`redirect_applied`、`control_energy_changed` 和 `collision_resolved`。事件应携带目标实例、速度、质量、成本和结果状态。不得记录凭据或私密数据。

## 失败处理

目标失效、超出距离、质量超限、能量不足和静止目标缺少先行冲击时，操作请求必须拒绝并提供 UI 反馈。物理对象删除时应清理锁定引用。场景切换时应停止输入和释放临时预览。
