# 第三方依赖与资源登记

| 名称 | 版本 | 来源 | 许可证 | 用途 | 状态 |
|---|---|---|---|---|---|
| Godot Engine | 4.7.2 | https://godotengine.org/ | MIT（Expat）及内置第三方组件各自许可证 | 编辑器、运行时和导出工具 | 已确认工具可用 |
| Agent Sprite Forge | `dfdb450` | [0x0funky/agent-sprite-forge](https://github.com/0x0funky/agent-sprite-forge/tree/dfdb45086a2a660443215f5780d73c1b0bae401a) | MIT | 用本机 `codeart2d` 烘焙原创场景、角色、交互物件和菜单 | 仅构建时使用 |
| resvg-py | 0.5.0 | [PyPI](https://pypi.org/project/resvg-py/0.5.0/) | MIT | Forge 栅格化工具 | 仅构建时使用 |

实验室观察墙、装配站背景（收料区馈电墙、货运闸门、中继检修区、弹性回流舱、制动校准舱、双路供电舱、空轨拦截机库、龙门机房机位）、桁架、首领外壳、玩家机器人、普通守卫、交互物件与装备和奖励界面素材使用本项目的原创 SVG，源文件位于 `tools/art/`。Forge 直接渲染 SVG。运行时使用烘焙 PNG。Forge 的示例素材、代码和栅格化工具不随游戏打包。新增资源需在提交前登记。

官方 4.7.2.stable 导出模板与编辑器版本绑定，来源为 Godot 官方 godot-builds 发布。私有试玩包附带 Godot 引擎的许可证、内置组件版权和许可证文本（由对应引擎公开 API 生成），以及 Vector Shift 专有版权声明。参见 PLAYTEST_BUILD.md。
