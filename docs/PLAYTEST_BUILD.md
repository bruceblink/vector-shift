# Vector Shift 0.1.0 私有试玩构建

## 权限边界

默认只在本地开发、提交和导出。未经用户明确授权，不得上传试玩包、推送代码、创建或合并 PR、触发 GitHub Actions 或发布 Release。试玩包保留专有版权，不是公开发行版。

## 工具与模板

- 构建宿主：Linux x86-64；Python 3.12 或更新版本；Git。
- Godot 编辑器：`4.7.2.stable.official.ed1daf0bf`。
- 官方模板：`Godot_v4.7.2-stable_export_templates.tpz`。
- 下载来源：[Godot 官方发布 4.7.2-stable](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable)。
- 官方归档 SHA-256：`f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011`。

将模板归档校验后，安装以下文件至 `$HOME/.local/share/godot/export_templates/4.7.2.stable/`（若配置 XDG_DATA_HOME，则使用对应 data 目录）：`version.txt`、`linux_release.x86_64`、`windows_release_x86_64.exe`、`windows_release_x86_64_console.exe`、`macos.zip`。这些是归档中 templates/ 下的文件；Linux 模板应可执行。构建脚本会校验目标平台实际使用的模板 SHA-256，不会自动下载、替换版本或访问远端。

## 本地构建

在仓库根目录执行：

```bash
python3 -m unittest discover -s tools -p test_build_playtest.py -v
python3 tools/build_playtest.py --godot /path/to/Godot
```

可指定 `--platform linux`、`--platform windows` 或 `--platform macos`；默认全部导出。默认从 HEAD 创建独立的 Git archive 源码快照，也可用 `--ref <local-commit>` 指定已存在的本地提交。输出目录默认为 `.export/playtest/<commit>/`，也可用 `--output <new-directory>` 指定新目录；禁止覆盖。构建失败不保留被标记为完成的输出。

| 平台 | 文件 |
|---|---|
| Linux x86-64 | VectorShift-0.1.0-linux-x86_64.tar.gz |
| Windows x86-64 | VectorShift-0.1.0-windows-x86_64.zip |
| macOS Intel / Apple Silicon | VectorShift-0.1.0-macos-universal.zip |

每个包包含运行文件、专有版权声明、Godot 与内置组件许可证及试玩说明。PCK 逐项校验内容，拒绝测试、设计文档、Git 数据及构建工具。脚本核对原生二进制架构和 macOS bundle 元数据，并从最终 Linux 归档解包执行无头启动测试。输出 manifest.json、SHA256SUMS.txt 和实际构建日志。Windows 和 macOS 的 native_execution 字段保留 not_verified，直至真机验收。macOS bundle identifier 为原型暂定的 com.bruceblink.vectorshift，未作注册或正式发行承诺。macOS 应用不签名、不公证；Windows 亦不签名。

## 真人试玩验收

在授权的本机环境解包。Linux 运行 VectorShift.x86_64；Windows 运行 VectorShift.exe；两个平台需保留同目录的 VectorShift.pck。macOS 解包后启动 Vector Shift.app；不得为试玩而关闭系统级安全保护。出现签名或 Gatekeeper 阻塞则记录，另行处理正式签名。先验证菜单及进入战斗，再完成四房间并查看 View trial report。记录操作时长、装备、重试、输入反馈、能量容错、敌人预警是否清晰、崩溃与穿透等问题。重点覆盖未安装供能或反应模块的重载耦合器组合，以及带驱动增幅器的低质量弹体折回策略。人工试玩目标八至十二分钟；自动化模拟时间不是验收依据。

## 验收范围

导出与架构校验不等同于目标平台原生运行。Linux 实际启动和后续真人试玩分开记录。Windows 与 macOS 真机、签名、真实显示设备、外部试玩及 P4 最终验收仍需独立证据。本地提交不等同于远端合并。
