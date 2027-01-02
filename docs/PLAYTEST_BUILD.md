# Vector Shift 0.1.0 私有试玩构建

此文件记录私有试玩构建及历史证据，不代表正式发行。当前部署操作见 [部署手册](DEPLOYMENT.md)，正式发布门禁见 [Release 规范](RELEASE.md)。

## 权限边界

默认只在本地开发、提交和导出。未经用户明确授权，不得上传试玩包、推送代码、创建或合并 PR、触发 GitHub Actions 或发布 Release。试玩包保留专有版权，不是公开发行版。

## 工具与模板

- 构建宿主：Linux x86-64；macOS 宿主支持仅导出 macOS Universal；Python 3.12 或更新版本；Git。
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

macOS 本机可使用已安装的 Godot 4.7.2 导出 macOS 试玩包：

```bash
python3 tools/build_playtest.py \
  --godot /Applications/Godot.app/Contents/MacOS/Godot \
  --platform macos
```

macOS 宿主只接受 `--platform macos`。Windows、Linux 和三平台交叉导出继续使用 Linux x86-64 构建宿主。

可指定 `--platform linux`、`--platform windows` 或 `--platform macos`；默认全部导出。默认从 HEAD 创建独立的 Git archive 源码快照，也可用 `--ref <local-commit>` 指定已存在的本地提交。输出目录默认为 `.export/playtest/<commit>/`，也可用 `--output <new-directory>` 指定新目录；禁止覆盖。构建失败不保留被标记为完成的输出。

| 平台 | 文件 |
|---|---|
| Linux x86-64 | VectorShift-0.1.0-linux-x86_64.tar.gz |
| Windows x86-64 | VectorShift-0.1.0-windows-x86_64.zip |
| macOS Intel / Apple Silicon | VectorShift-0.1.0-macos-universal.zip |

每个包包含运行文件、专有版权声明、Godot 与内置组件许可证及试玩说明。PCK 逐项校验内容，拒绝测试、设计文档、Git 数据及构建工具。脚本核对原生二进制架构和 macOS bundle 元数据，并从最终 Linux 归档解包执行无头启动测试。输出 manifest.json、SHA256SUMS.txt 和实际构建日志。Windows 和 macOS 的 native_execution 字段保留 not_verified，直至真机验收。macOS bundle identifier 为原型暂定的 com.bruceblink.vectorshift，未作注册或正式发行承诺。macOS 应用不签名、不公证；Windows 亦不签名。

## 真人试玩验收

在授权的本机环境解包。Linux 运行 VectorShift.x86_64；Windows 运行 VectorShift.exe；两个平台需保留同目录的 VectorShift.pck。macOS 解包后启动 Vector Shift.app；不得为试玩而关闭系统级安全保护。出现签名或 Gatekeeper 阻塞则记录，另行处理正式签名。先验证菜单及进入战斗；使用 P 或 Esc 测试暂停、恢复及输入隔离，再完成四房间并查看 View trial report。点击 Save JSON locally 保存报告。报告存于 Godot 的 user://playtest_reports 目录，保存按钮的提示包含绝对路径；不会自动上传。报告区分整轮墙钟时间、暂停墙钟时间和物理模拟时间，并包含打包源提交与文件树。记录操作时长、装备、重试、输入反馈、能量容错、敌人预警是否清晰、崩溃与穿透等问题。重点覆盖未安装供能或反应模块的重载耦合器组合，以及带驱动增幅器的低质量弹体折回策略。人工试玩目标八至十二分钟；自动化模拟时间不是验收依据。

## 验收范围

P4 本地验收使用 Windows 和 macOS 的本机运行记录，详见 [开发计划](DEVELOPMENT_PLAN.md#p4-原型验收)。导出和架构校验、无头启动、窗口交互及人工试玩各自记录实际覆盖范围。

## P5 空轨拦截版私有试玩包

WSL Ubuntu 24.04 使用 Godot `4.7.2.stable.official.ed1daf0bf` 和通过摘要检查的官方模板，从提交 `9c55c77b52fdaa2352b276ab14be955ddc9dfbf2` 导出。文件树为 `c13da56abf78506b6d023df7933b9b7cd555e9b9`。本机未签名归档、清单和验收日志位于 `.export/playtest/9c55c77b52fdaa2352b276ab14be955ddc9dfbf2/`。[远端 Quick](https://github.com/bruceblink/vector-shift/actions/runs/53286863660) 通过版本核对、工程导入、无头启动和 44 项回归。

三个归档均通过 `sha256sum -c SHA256SUMS.txt`。每份资源包均含 196 项，包含复盘、计时、机库墙面和守卫战斗资源。内嵌提交和文件树匹配 Git 快照，逐项摘要校验通过。三份资源包的 SHA-256 均为 `a57527fc2b2a8d071b7df2cd3230b69666834007f4bb4ec7f6323eb1d5cc9357`。

| 平台 | 归档字节数 | 归档 SHA-256 |
|---|---:|---|
| Linux x86-64 | 32382496 | `8f4dabf15bdc7729ecd1278254167b2ea48984abbcae57f781d7e7de2458cf7d` |
| Windows x86-64 | 41974303 | `337891c101a902d72059f87abc0b511265b7a0136b88246b6d52568ffd29f527` |
| macOS Universal | 63608877 | `0408b8b5647ffacbfd6cbd9d05a0d1ca2171ce3c8916df2307c67b90e54b9ab8` |

- Windows 和 Linux 从各自最终归档解包，可执行文件通过 `--headless --quit-after 8` 启动检查。清单仅记录导出阶段的启动结果。后续检查日志位于 `windows-automated/` 和 `linux-automated/`。
- 两端各自使用 Godot 4.7.2 的 `--main-pack` 加载归档内的资源包。脚本取自相同提交，在包外调整测试继承路径、构建身份预期和报告保留位置。每项使用独立数据目录和 `--fixed-fps 60`。冲刺复盘与再战、空轨拦截两种顺序、双路供电计时、装配站整轮、实验室四房间与矢量反馈均通过。
- 两端各保留一份装配站 `crossfeed.json` 和一份实验室 `lab.json`。四份报告均通过 `tools/verify_playtest_report.py` 的平台、提交、文件树和房间数据核验。装配站各重试一次，实验室均为零次重试。
- macOS 通过 ZIP 完整性、Intel 和 Apple Silicon 架构、可执行权限、应用信息及资源检查。当前主机未运行 macOS 应用。本轮采用自动输入验收。

## P5 三舱冲刺版私有试玩包

WSL Ubuntu 24.04 使用 Godot `4.7.2.stable.official.ed1daf0bf` 和通过摘要检查的官方模板，从 `047b838f719bb882b0079e4ba301a2c87dcd2be7` 导出。文件树为 `f49b74b8be2f96502e548693feb5dfd29a4ea16c`。本机未签名归档、清单和运行日志位于 `.export/playtest/047b838f719bb882b0079e4ba301a2c87dcd2be7/`。

源提交的[远端 Quick](https://github.com/bruceblink/vector-shift/actions/runs/53281518767) 通过版本核对、项目导入、无头启动和 43 项回归。三个归档均通过 `sha256sum -c SHA256SUMS.txt`。每份资源包均含 192 项，内嵌提交及文件树与 Git 快照一致。包内包含计时逻辑、挑战入口、时钟和双路机关。三个资源包的 SHA-256 均为 `403d63d85d67a5a616129234eb5f6f4a187341b42c759d2e29e830ba039e9643`。

| 平台 | 归档字节数 | 归档 SHA-256 |
|---|---:|---|
| Linux x86-64 | 32232171 | `d04313ea833d49de1f0b4c5b27cd004bf7325580007b0abd70d52f09c8d5977d` |
| Windows x86-64 | 41824214 | `0ee218f6a8ce51ab0b7c3c47fa847a64538e8860403fbd041ff5758b78225875` |
| macOS Universal | 63458788 | `4f1ac8a336d5f75e3a7d7c2316090e9f8f52ce55c4a1bac58c9f2c5a63e70a99` |

- Windows 和 Linux 分别从最终归档解包，运行可执行文件并通过 `--headless --quit-after 8` 启动检查。清单中的启动记录来自导出阶段。后续两端日志分别位于 `windows-automated/` 和 `linux-automated/`。
- 两端使用各自的 Godot 4.7.2，通过 `--main-pack` 加载最终归档资源。测试脚本取自相同提交，在归档外调整继承路径、构建身份预期与报告保留位置。每项测试隔离数据目录并使用 `--fixed-fps 60`。单舱计时和三舱冲刺均通过。两端冲刺专项最佳一轮的累计毫秒数均为 1133、1767、4500。这些数值来自自动输入。
- 装配站专项经双路供电舱完成首领战，实验室专项完成四个房间，矢量反馈专项也通过。两端各保留一份 `crossfeed.json` 和一份 `lab.json`。四份报告均通过 `tools/verify_playtest_report.py` 的平台、提交、文件树和房间数据检查。
- macOS 检查了 ZIP 完整性、Intel 与 Apple Silicon 架构、可执行权限、应用信息及资源。当前主机未运行 macOS 应用。本轮按自动回归验收。

## P5 双路供电与美术更新版私有试玩包

### 构建来源与归档检查

WSL Ubuntu 24.04 使用 Godot `4.7.2.stable.official.ed1daf0bf` 和固定 SHA-256 的官方模板，从本地提交 `73368e0a3f52be2fb1b14de621c60f197b761251` 导出三个平台的私有归档。文件树为 `be296a7fc7c560a0eb942d76fdc67a2b9c3bee67`。本机目录为 `.export/playtest/73368e0a3f52be2fb1b14de621c60f197b761251/`。新增的双路供电舱、计时挑战、环境光照和前景反馈都包含在本次构建中。[源提交的远端 Quick](https://github.com/bruceblink/vector-shift/actions/runs/53274981436)

同一提交的本地版本检查、工程导入、无头启动、Quick 42 项和 Python 工具测试 38 项均通过。三个最终归档都通过 `sha256sum -c SHA256SUMS.txt`。每个归档中的 `VectorShift.pck` 均含 188 项，逐项核对路径、内容摘要和内嵌构建身份。三份资源包的 SHA-256 相同，均为 `4767a3a585025f28990aec27ee41c9292d9b4bd787c261611cdebb07982022a2`。

| 平台 | 归档字节数 | 归档 SHA-256 |
|---|---:|---|
| Linux x86-64 | 32221267 | `79bd1b1bdd257058809c78baaee8a2a649ff98613f5ca47d5cbae1b0ef4ff8a9` |
| Windows x86-64 | 41817840 | `c07a9e5a14ab6b9ec93c7fce0fca3f1f8bd5fb52cbff998c4ef86deec6e73ac5` |
| macOS Universal | 63452414 | `e28ab0324250f64944a32273f735a53a6577027c0cba01bb91cf1a1f384b6224` |

### 自动回归证据

- Linux 在 WSL 中从最终 tar.gz 解包，Windows 从最终 ZIP 解包。两个发布模板的可执行文件均以 `--headless --quit-after 8` 启动并正常退出。构建清单保留导出时的结果，后续日志位于 `linux-automated/startup/` 和 `windows-automated/startup/`。
- Windows 和 Linux 分别使用本平台 Godot 4.7.2 的 `--main-pack` 加载解包后的资源。测试脚本来自构建提交，在归档外运行。仅调整测试继承路径、实验室报告的构建身份预期和保存证据的位置。每项测试使用独立数据目录，按每秒 60 个固定物理步输入。
- 双路供电舱回归通过重试、奖励暂存、恢复、首领战和路线记录。两端各保存一份装配站报告，路线为 `crossfeed`，种子为 0，重试 1 次，三个工段离场时的最低耐久为 100。
- 计时专项覆盖两种通电顺序、暂停、重试、放弃、个人最佳的更新与重新读取，以及独立记录损坏时的处理。两端的矢量反馈专项通过悬停、折轨、失焦和弹体回收检查。
- 实验室完成四个房间并保存报告，两端均为 0 次重试，最低离场耐久为 100。使用 `tools/verify_playtest_report.py` 对两端的 `crossfeed.json` 和 `lab.json` 分别检查平台、提交、文件树、房间、资源和计时汇总。报告和运行日志分别保存在 `windows-automated/` 与 `linux-automated/`。
- macOS 通过 ZIP 完整性、Intel 与 Apple Silicon 架构、应用包标识及版本、执行权限和资源检查。当前主机未运行 macOS 应用。三平台归档为本机未签名私有构建。本轮验收采用自动化输入，未测真人手感、操作时长或实体音频设备。

## P5 输入与退出修复版私有试玩包

- WSL Ubuntu 24.04 使用官方 Godot `4.7.2.stable.official.ed1daf0bf` 从 `220681399b86ce68a6aa9ac437c369413011ffaa` 导出三平台归档。文件树为 `be84e84e6a02b2d5ab81405afae9d4a4e5d34596`。各资源包通过 182 项内容检查，三份归档均通过 SHA-256 校验。归档和证据位于 `.export/playtest/220681399b86ce68a6aa9ac437c369413011ffaa/`。[源提交的远端 Quick](https://github.com/bruceblink/vector-shift/actions/runs/53248415465)
- Linux 最终归档通过无头启动。在 Xvfb 和 Mesa 环境中，测试脚本以默认速度用系统键鼠完成四个实验室房间，并通过游戏按钮保存报告。报告通过身份及结构校验。重试 0 次，模拟用时 12.1 秒，最低离场耐久 100。证据见 `linux-blackbox/`。
- Linux 最终归档在 WSL Ubuntu 24.04 的 Xvfb 实窗以默认速度运行。游戏使用 PulseAudio 驱动，测试只录取游戏进程写入独立虚拟输出的双声道 44.1 kHz、16 位 PCM。环境声峰值为 1178，鼠标冲击后升至 19633。装配菜单、暂停和静音时采样均为零。恢复后有环境声，游戏界面将音量设为 40% 并保存，测得的均方根幅度从 383.93 降至 188.96。测试结束后移除了临时输出。同期 Windows 没有活动音频输出设备，WSLg 默认的 `RDPSink` 两次均未能持续提供采样。实际扬声器或耳机播放仍待验收。证据见 `linux-wslg-audio/`。
- Windows 从最终 ZIP 解包运行 `VectorShift.exe`。在 1920×1080 OpenGL 实窗以系统键鼠验证 D 短按、跳跃、闪避和冲击。暂停期间重复短按 D，恢复后角色保持原位。分别从活动教学房和暂停中的装配站收料区用 Alt+F4 退出。两次进程均结束，日志无对象泄漏警告，隔离目录未生成通关记录。默认 WASAPI 无法打开本机输出设备，游戏回退至虚拟音频驱动。暂停退出检查直接指定虚拟驱动。日志见 `windows-native-keyboard/`、`windows-native-active-close/` 和 `windows-native-paused-close/`。
- Windows 从同一 ZIP 重新解包，在隔离存档目录运行 `VectorShift.exe`，使用 1920×1080 OpenGL 实窗、虚拟音频驱动和标准装备。Computer Use 以系统键鼠和默认速度完成实验室四房间。教学房点击运动中的配重边缘，实际消耗能量并完成折轨。动量中继房通过刚体碰撞激活开关。综合房用左键冲量将弹体打回悬空守卫并清场。
- 通过游戏按钮保存的 JSON 已通过构建身份与结构检查。报告记录最低离场耐久 64、整房重试 0 次，综合房曾用空格复活。墙钟时间 1044.873 秒包含工具等待，暂停时间为 78.999 秒。这次运行用于检查通关和报告保存。日志无对象泄漏警告。证据见 `windows-native-laboratory-20270102-125630/`。
- Windows 使用同版本 Godot 加载最终 ZIP 内的 `VectorShift.pck`。包外自动回归在 OpenGL 实窗以默认速度用游戏输入事件完成实验室四房间，并验证暂停、显式报告保存和音频释放。报告通过身份和结构检查，重试 0 次，最低离场耐久 100。日志无对象泄漏警告。证据见 `windows-packed-regression/`。
- 同一 Windows 资源包以默认速度通过两处奖励暂存与恢复检查，以及首领的贴地脉冲受击、跳跃和折轨检查。装配站报告专项首轮完成通关和保存后，Godot 报告两个对象未释放。固定帧率诊断确认，测试结束时混音线程仍持有实验室的两个音频对象。修复后的包外测试等待释放，再结束进程。默认速度两轮、固定帧率一轮均通过，日志无泄漏警告。三份报告均通过构建身份与结构检查，记录种子 11、中继检修区、重试 1 次和通关进度已保存。证据见 `windows-packed-station/`。
- macOS 归档通过 Intel 与 Apple Silicon 双架构、应用包信息、可执行权限及资源内容检查。Windows 实窗还需验收按住右键、移动指针瞄准及释放折轨的完整手势。macOS 目标设备运行、实际音频输出和真人试玩仍待验收。

## P5 贴地脉冲版私有试玩包

- WSL Ubuntu 24.04 使用官方 Godot `4.7.2.stable.official.ed1daf0bf` 从 `9318a91bcd58a3747e2d6e8d5768b321d76bd2e5` 导出三平台归档。文件树为 `779bf3914e9f8db6f8758f976135ee0c62858ed5`。每个平台的资源包通过 180 项内容检查，归档均通过 SHA-256 校验。源提交的远端 Quick 通过 40 项。归档、清单和证据位于 `.export/playtest/9318a91bcd58a3747e2d6e8d5768b321d76bd2e5/`。[远端 Quick 记录](https://github.com/bruceblink/vector-shift/actions/runs/53095359212)
- Linux 最终归档通过无头启动。在 Xvfb 和 Mesa 环境中，测试脚本用系统键鼠逐一核对四条路线的预览，进入制动校准舱，经实际减速、再冲击和清场后暂存第二奖励。原下拉菜单的焦点信号错误未复现。重启恢复后以默认速度击败首领并保存报告。报告通过构建身份和结构检查，记录 0 次重试和最低离场耐久 100。版本 2 通关记录保留原有 2 次历史通关，并新增 1 次校准舱通关，最佳模拟用时为 8.233 秒。证据见 `linux-route-tabs-window-xvfb/` 与 `linux-calibration-boss-route-records-final-review/`。
- 同一 Linux 归档在 Xvfb 和 Mesa 环境中以默认速度完成实验室四房间。测试脚本用系统键鼠检查暂停和恢复，将音效音量调整并保存为 79%。游戏保存的报告通过构建身份和结构检查，记录 0 次重试和最低离场耐久 100。证据见 `linux-laboratory-pause/`。
- Windows 从最终 ZIP 解包运行 `VectorShift.exe`，在 1600×900 OpenGL 实窗使用系统键鼠和默认速度。用键盘切换至中继检修区，用鼠标切换至制动校准舱，核对路线墙面和目标。首项奖励暂存后关闭游戏，重启后确认种子 0 和三张候选卡的顺序。选择冲击强度进入货运线，以实际碰撞清除守卫。选择第二项强化后进入龙门机房，核对首领、满血阶段和待机的地面发射器。WASAPI 无法打开本机输出设备，游戏回退至虚拟音频驱动。证据见 `windows-native/`。
- Windows 使用同版本 Godot 加载 ZIP 内的 `VectorShift.pck`。三项专项均以默认速度在 OpenGL 实窗执行，使用虚拟音频驱动和游戏输入事件。实验室四房间与中继检修区超载路线完成结算，游戏保存的报告均通过构建身份和结构检查。首领专项完成一种双强化构筑，验证贴地脉冲的受击、跳跃躲避和付费折轨回击。两次首领专项均完成玩法断言并以退出码 0 结束，两次控制台均记录六个 WAV 音频流或播放实例未释放。证据见 `windows-packed-normal-speed/` 和 `windows-packed-normal-speed-retry-20270101-134749/`。
- 首领专项的诊断脚本在房间销毁前记录 7 个音源和 3 个播放实例的弱引用。原有三帧等待结束后，混音线程再用一帧释放剩余对象，本次额外等待 17 毫秒。更新包外测试脚本后，使用同一份 `VectorShift.pck` 连续复跑两次。两轮均通过玩法和音频释放检查，退出码均为 0。控制台和运行日志均无错误或对象泄漏警告。诊断和复跑证据见 `windows-packed-normal-speed-audio-diagnostic-corrected-20270101-135446/` 和 `windows-packed-warden-audio-release-20270101-135723/`。
- Windows 从同一 ZIP 重新解包，在独立数据目录启动 `VectorShift.exe`。Computer Use 在 1600×900 OpenGL 实窗以系统键鼠和默认速度完成装配站三工段。使用标准装备、种子 0 和货运线，依次选择冲击强度和控制距离。收料区和货运线均无伤通过。龙门机房重试 3 次，两次冲击回击各造成 20 点伤害，最终剩余耐久 10。运行使用虚拟音频驱动。
- 通过游戏按钮保存报告，核对构建身份和结构。报告记录实际用时 211.824 秒、模拟用时 180.567 秒、暂停 0 秒。装配菜单显示精密透镜已解锁，路线记录显示货运线通关 1 次，最佳 180.6 秒，已完成 1/4 条路线。版本 2 存档中的总通关次数、货运线次数、最佳用时和重试次数均与报告一致。日志、报告、进度和校验结果位于 `windows-native-normal-station/`。
- macOS 归档通过 Intel 与 Apple Silicon 双架构、应用包信息、可执行权限及内容检查。macOS 目标设备运行、实际音频输出和真人试玩仍待验收。

## P5 路线记录版私有试玩包

- 官方 Godot `4.7.2.stable.official.ed1daf0bf` 在 WSL Ubuntu 24.04 从 `4cdcc1d7e786e398799055e8f38dbc53a804f004` 导出三平台归档。文件树为 `52822f77e648b7b847231e600d6a447929d47344`。各资源包通过 176 项内容检查，三份归档均通过 SHA-256 校验。Python 工具测试通过 38 项。归档、清单与证据位于 `.export/playtest/4cdcc1d7e786e398799055e8f38dbc53a804f004/`。[源提交的远端 Quick](https://github.com/bruceblink/vector-shift/actions/runs/53091143375)
- Linux 最终归档通过无头启动。在 Xvfb 和 Mesa 环境中，测试脚本用系统键鼠以默认速度完成实验室四房间、暂停和音量保存。装配站验证四条路线预览，完成制动校准舱的减速、再冲击及清场，并在第二奖励暂存。重启恢复后击败首领，旧版记录从总通关 2 次升级为总通关 3 次，校准舱通关 1 次，最佳模拟用时 8.1 秒。两份游戏报告通过构建身份和结构检查。证据见 `linux-laboratory-pause/`、`linux-station-preview-verified/` 和 `linux-calibration-boss-route-records/`。
- Linux 导出包用键盘切换路线下拉菜单时，Godot 4.7.2 记录 `focus_entered` 和 `tree_exited` 连接错误。`07dbd06` 的历史归档有相同日志。复验确认切换后缩略图、所选路线及结算正确，进入校准舱后无新增连接错误。复验日志见 `linux-station-preview-route-records-review/`。该引擎问题仍存在于当前固定版本。[Godot 问题记录](https://github.com/godotengine/godot/issues/89657)
- Windows 解包后直接运行 `VectorShift.exe`。用系统鼠标在英文装配菜单查看版本 1 记录，并核对查看前后的文件摘要一致。恢复 `07dbd06` 试玩包的校准路线第二奖励。首领房使用 `--time-scale 0.025`，两次击回能量球后结算。版本 2 记录保留总最佳 15.3 秒，记录总通关 2 次、校准舱 1 次和未记录路线的历史通关 1 次。游戏保存的报告通过构建身份和结构检查，记录重试 0 次、最低离场耐久 100。重启后在中文路线面板复核相同数据。证据见 `windows-native-route-records/`。慢速操作只用于验收回击和结算流程。
- macOS 归档通过 Intel 与 Apple Silicon 架构、应用信息、可执行权限及内容检查。macOS 目标设备运行、实际音频输出、Windows 常速整轮通关和真人平衡仍待验收。

## P5 资源仪表版私有试玩包

- 官方 Godot `4.7.2.stable.official.ed1daf0bf` 在 WSL Ubuntu 24.04 从 `07dbd06633ec21178733a4bd4d9aeca158c48997` 导出三平台归档。文件树为 `ff2c92059100f2eb713e6b4eeef6d5588bd8cd1a`。各资源包通过 174 项内容检查，三份归档通过 SHA-256 校验。WSL 的 Python 工具测试通过 38 项。归档、清单和验收证据位于 `.export/playtest/07dbd06633ec21178733a4bd4d9aeca158c48997/`。[源提交的远端 Quick](https://github.com/bruceblink/vector-shift/actions/runs/53085478580)
- Linux 从归档解包，在 Xvfb 和 Mesa 渲染环境用系统键鼠复验暂停、音量保存和实验室四房间。装配站核对四条路线预览，完成制动校准路线的减速、再冲击、第二奖励暂存恢复及首领战。两份报告均通过构建身份和结构检查，重试均为 0，最低离场耐久均为 100。证据见 `linux-laboratory-pause/`、`linux-station-preview-verified/` 和 `linux-calibration-boss/`。
- Windows 从 ZIP 解包启动 `VectorShift.exe`。在 1600×900 OpenGL 窗口用 Computer Use 的系统键鼠验证能量与耐久仪表、暂停、音量保存及恢复后施加冲量。隔离数据目录保存了 `sfx_volume=0.79`。WASAPI 无法打开本机输出设备，游戏回退到虚拟音频驱动。证据见 `windows-native-hud/`。
- Windows 用同版本 Godot 加载归档内的 `VectorShift.pck`。脚本在 OpenGL 窗口通过游戏输入事件完成实验室四房间和装配站中继路线，并用游戏按钮保存报告。实验室报告记录 0 次重试。装配站报告记录种子 11、1 次重试、最低离场耐久 100 和通关进度已保存。两份报告均通过构建身份和结构检查。证据见 `windows-packed-regression/`。
- macOS 归档通过 Intel 与 Apple Silicon 的 Mach-O 架构、应用信息、可执行权限及资源检查。当前包的 macOS 目标设备运行、Windows 系统键鼠完整通关、实际音频输出与真人试玩仍待验收。

## P5 观察墙与暂停修复版私有试玩包

- 官方 Godot `4.7.2.stable.official.ed1daf0bf` 在 WSL Ubuntu 24.04 从 `e068f90ab674dd9229d2e5496b133afcc7f63aa5` 导出三平台归档。文件树为 `677a1b3c20045175220595c6237327375730e0e2`。三份归档通过 SHA-256 校验，各资源包通过 174 项内容检查。Python 工具测试通过 38 项。本机归档和记录位于 `.export/playtest/e068f90ab674dd9229d2e5496b133afcc7f63aa5/`。[源提交的远端 Quick](https://github.com/bruceblink/vector-shift/actions/runs/53082629497)
- Linux 从最终归档解包，在 Xvfb 和 Mesa 渲染环境用系统键鼠验证观察墙、暂停、音量调整与保存。按 P 不会在音效设置打开时恢复游戏，按 Esc 关闭设置后可以继续。追加 24 次暂停与恢复后，以默认速度完成实验室四房间并通过游戏按钮保存报告。报告记录 0 次重试、最低离场耐久 100、暂停墙钟时间 3.522 秒。日志无脚本或引擎错误。证据见 `linux-laboratory-pause/`。
- 同一 Linux 归档核对四条路线预览，完成制动校准舱的真实减速和再冲击。暂存第二奖励，重启后恢复，击败首领并保存报告。报告记录 3 个工段、0 次重试、最低离场耐久 100，通关进度已保存。两份 Linux 报告均通过构建身份和结构检查。证据见 `linux-station-preview-verified/` 与 `linux-calibration-boss/`。
- Windows 从最终 ZIP 解包启动 `VectorShift.exe`。在 1920×1080 OpenGL 窗口用 Computer Use 的系统键鼠进入实验室，核对观察墙、P 暂停、Tab 移动焦点、Enter 打开音效设置、方向键将音量从 80% 调整到 79%、Esc 返回焦点、点击继续和恢复后的实际冲击。隔离目录中的设置文件记录 `sfx_volume=0.79`，窗口正常关闭。证据见 `windows-computer-use/`。
- Windows 使用同版本 Godot 加载解包后的 `VectorShift.pck`。包外脚本通过游戏输入事件验证中英文暂停界面、实验室四房间、中继超载通关及两处奖励暂存恢复。两份显式保存的报告均通过构建身份和结构检查。实验室报告记录 0 次重试，装配站报告记录 1 次重试及进度已保存。证据见 `windows-candidate/`。
- macOS 归档通过 Intel 与 Apple Silicon 的 Mach-O 架构、应用信息、可执行权限及资源检查。当前候选的 macOS 目标设备运行、实际音频输出与真人试玩仍待验收。Windows 与 Linux 窗口测试均使用虚拟音频驱动。

### Windows 装配站货运线系统键鼠通关

- 核对当前 Windows ZIP 摘要后解包，在独立数据目录运行 `VectorShift.exe`。以 1920×1080 OpenGL 窗口和 Computer Use 的系统键鼠操作。默认速度输入种子 0，击中收料区配重通电。通过游戏按钮暂存第一奖励，关闭并重启进程。恢复后核对种子及控制距离、能量容量、冲击强度三张奖励卡的原顺序。
- 在恢复后的第一奖励界面启用超载并选择冲击强度。第二工段以 50/100 能量和 100/100 耐久进入。用货块实际碰撞清除守卫，无伤且未重试。结算后获得第三候选，暂存第二奖励。该暂存记录种子 0、货运线、首项强化和已完成的超载条件。
- 重启后恢复第二奖励，选择控制距离强化。首领房使用 `--time-scale 0.025` 验证发射、回击和结算。击败龙门守卫长后返回装配菜单并保存报告。报告记录三个工段、零重试、最低离场耐久 100、超载成功和进度已保存。隔离目录内的通关记录为 1 次。用 `tools/verify_playtest_report.py --target windows` 核对游戏保存的报告，构建身份和结构均通过。证据见 `windows-native-station/`。常速首领手感和实验室系统键鼠完整通关仍待验收。

## P5 路线预览版私有试玩包

- 官方 Godot `4.7.2.stable.official.ed1daf0bf` 在 WSL Ubuntu 24.04 从 `d10b7a097becc3d066cfffe9c3abaae86867a747` 导出三平台归档。文件树为 `0dccb607e9ff21ae5c087667ca7c51f79b6e815f`。每个资源包通过 172 项内容检查，三份归档通过 `sha256sum -c SHA256SUMS.txt`。Python 工具测试通过 38 项。本机归档、清单和证据均在 `.export/playtest/d10b7a097becc3d066cfffe9c3abaae86867a747/`。[源提交的远端 Quick](https://github.com/bruceblink/vector-shift/actions/runs/53077637268)
- Linux 从最终归档解包并通过无头启动。Xvfb 和 Mesa 软件渲染环境以系统键鼠按默认速度完成标准装配的四个实验室房间。游戏保存的 `linux-blackbox/trial-report.json` 通过结构和构建身份校验。重试 0 次，物理模拟时间 12.85 秒，最低离场耐久 100。
- 同一 Linux 归档在独立本地数据目录测试装配站。首项奖励用键盘切换四条路线，屏幕中的四张缩略图均与对应工段的墙面匹配。选择制动校准舱和控制距离强化后，利用货块制动后再次施加冲量，触发开关并清场。通过游戏按钮暂存第二奖励。证据见 `linux-station-preview-verified/`。
- 从上述暂存开启新进程，以默认速度恢复种子 0 的制动路线，选冲击强度强化。用鼠标击回龙门机房首领的弹体并结算。游戏保存的 `linux-calibration-boss/station-report.json` 通过结构和构建身份校验。报告记录 3 个工段、重试 0 次、最低离场耐久 100，通关进度已保存。该结果用于验证流程。真人手感、平衡和体验时长按[真人试玩清单](PLAYTEST_ACCEPTANCE.md)记录。
- Windows 从最终 ZIP 解包，在本机启动 `VectorShift.exe`。在 1920×1080 OpenGL 窗口观察到进程标题 `Vector Shift`，Godot 录帧显示主菜单，进程以状态码 0 退出。证据见 `windows-startup/`。此次使用虚拟音频驱动，验收范围为启动和菜单绘制。
- macOS 通过 Intel 与 Apple Silicon 的 Mach-O 架构、应用信息、可执行权限、资源和归档校验。macOS 目标设备运行仍待验收。

### Windows 资源包窗口回归

- 再次核对 Windows ZIP 的 SHA-256 后解包。官方 Windows Godot `4.7.2.stable.official.ed1daf0bf` 用 `--main-pack` 加载解包出的 `VectorShift.pck`。从构建源提交提取回归脚本，在包外加载。脚本通过 Godot 输入事件操作 1920×1080 OpenGL 窗口，使用默认模拟速度和虚拟音频驱动。
- 装配站中继路线完成超载目标并击败首领。中英文均显示通关报告，通过界面显式保存并复用种子。报告记录种子 11、3 个工段、1 次重试、最低离场耐久 100 和进度已保存。暂存专项另验证两处奖励暂存、重新创建游戏实例后恢复、首领结算、写入失败和主动丢弃。
- 实验室完成四房间，覆盖暂停输入、物理时钟、敌人预警和弹体寿命。显式保存的报告记录重试 0 次和最低离场耐久 100。将源码测试中的构建身份预期改为试玩清单的提交及文件树，并保留游戏写出的报告。首轮通过时，Godot 退出报告 2 个对象未释放。独立目录的详细日志复跑通过，未再出现该警告。
- 两份游戏报告均用 `tools/verify_playtest_report.py --target windows` 通过构建身份和结构检查。日志和报告位于 `windows-packed-regression/` 与 `windows-packed-extended/`。归档的系统键鼠操作仍待验收。
- 单独启动解包后的 `VectorShift.exe`，日志确认 WASAPI 曾以双声道、48 kHz 初始化。后续试音时系统无活动输出设备，WASAPI 初始化失败并回退到虚拟驱动。实际设备输出和听感仍待验收。

## P5 装配站美术版私有试玩包

- 使用官方 Godot `4.7.2.stable.official.ed1daf0bf` 和 WSL Ubuntu 24.04 构建三平台归档。源提交为 `e9fc5ac112c9ef53f2307122f93259291f28a254`，文件树为 `9da6520533429c29a84c1302874079ccc882525a`。每个资源包包含 166 项。三份归档均通过 `sha256sum -c SHA256SUMS.txt`。[源提交的远端 Quick](https://github.com/bruceblink/vector-shift/actions/runs/52103603582)
- Linux 从最终归档解包并通过无头启动。在 Xvfb 和 Mesa 软件渲染环境中，工作区版校验器以系统键鼠完成标准装配的四个实验室房间，通过游戏按钮保存报告。报告通过结构及构建身份校验，重试 0 次，模拟时间 15.43 秒，最低离场耐久 82。证据位于构建目录内的 `linux-blackbox-working/`。
- 主线版 Linux 校验器因新版装备菜单改变了背景像素，在发出游戏输入前超时。工作区版以标题和入口文字识别就绪。它已通过当前归档和 `351b68e` 归档的完整四房间复验。失败和旧包复验证据分别位于 `linux-blackbox-baseline/` 和 `linux-blackbox-legacy-check/`。
- 另用新版 Linux 归档中的 `VectorShift.pck` 在同版 Godot 执行固定步长专项。三次装配站通关覆盖中继契约成功、货运契约失效和通关进度写入失败。三份由游戏保存的报告均通过清单身份和结构校验，证据位于 `packed-report-check/`。
- Windows 从最终 ZIP 解包启动，在 1920×1080 OpenGL 窗口用系统鼠标完成收料区供电、货运线无伤清场、超载奖励、两个奖励点暂存和重启恢复。恢复第二奖励后进入龙门机房并观察首领发射。证据为 `windows-native/` 中的日志。此次使用虚拟音频驱动。该包的 Windows 验收止于首领发射。
- macOS 归档通过 Universal 架构、资源和摘要校验，目标设备运行仍待验收。真人手感、平衡和体验时长按[真人试玩清单](PLAYTEST_ACCEPTANCE.md)记录。

### Windows 跨版本暂存与首领通关

- 从 `6ff239c` 单独导出 Windows 私有试玩包。解包前比对 ZIP 与清单的 SHA-256。资源包共 172 项。用独立的本地数据目录启动解包后的 `VectorShift.exe`，参数为 `--audio-driver Dummy --time-scale 0.025`。证据在该提交的构建目录下的 `boss/`。
- 将 `8c130a2` 导出包中的 `windows-station-acceptance/second-reward-checkpoint.json` 复制到隔离目录的 `user://station_suspension.json`。在 1920×1080 OpenGL 实窗点继续，核对种子 0、货运线、冲击强度和超载成功的第三张候选。选控制距离后，用鼠标左键两次击回能量球。首领从 40 点耐久降至 20 点，进入追发瞄准，再次受击后清场。点击完成并返回装配，通关计数为 1。
- 打开装配站报告，点击保存本地 JSON。用下列命令复核。三工段离场耐久均为 100，重试 0 次，超载成功，进度已保存。前两工段来自旧包暂存，报告中的构建身份对应结算时的新版包。校验器核验结构及构建身份。游戏以物理帧数除以固定帧率计时，本次慢速结果不用于评估常速手感与时长。

```powershell
$build = Resolve-Path .export/playtest/6ff239c9d69e88bf2c722f40a0b51965e9f5bdbb
$report = Get-ChildItem "$build/boss/Godot/app_userdata/Vector Shift/station_reports/vector-shift-*.json"
python tools/verify_playtest_report.py --report $report.FullName --manifest "$build/manifest.json" --target windows
```

### Linux 装备菜单启动识别修正

- 校验器原先按固定的菜单背景像素判断启动。1280×720 实窗在旧包 `351b68e` 的该位置显示 RGB `(23, 33, 43)`，美术版 `e9fc5ac` 显示 `(32, 45, 55)`。校验器现在检查同一帧的装备标题和实验室入口区域是否均出现浅色文字。等待超时时保存截图。
- Python 工具测试通过 38 项。两份归档分别在 WSL Ubuntu 24.04 的独立 Xvfb 显示中，用系统键鼠完成实验室四房间，重试均为 0。报告均由游戏内按钮保存，并通过各自构建清单的身份校验和报告结构校验。本地证据位于 `.export/linux-menu-readiness-MsHJoh/`。
- 另从 `b3b58d1` 构建单平台 Linux 验收包，覆盖开关提示更新后的主线运行时。归档通过解包无头启动和四房间黑盒复验，重试 0 次。实测报告身份与该包清单一致。归档位于 `.export/linux-menu-readiness-MsHJoh/main-linux/`，运行证据位于 `.export/linux-menu-readiness-8TwMG5/main-linux/`。

## 本地验收记录（2026-12-11）

- 构建源提交：`50d2ad0d178d3177a3b68632e63d69ad5a924347`。
- 源文件树：`c53495f8b470e00cf5fd81a017e622da424c2725`。
- 本地输出：`.export/playtest/50d2ad0d178d3177a3b68632e63d69ad5a924347/`。
- Godot 清缓存导入、无头启动、22/22 游戏烟雾测试（含 36 套装配 / 144 房间）、8/8 构建校验器测试通过。
- `VectorShift-0.1.0-linux-x86_64.tar.gz`：28529053 字节，PCK 71 项，SHA-256 `57ce0dbef5b4840ac1ac182e14219fec887d82a025e2c320090dd37c5e731045`。
- `VectorShift-0.1.0-windows-x86_64.zip`：38121357 字节，PCK 71 项，SHA-256 `7400e7b48dc4eb52b7c98b135f47cb5938dad084fd1ad25e6a90d810dbdfb6cb`。
- `VectorShift-0.1.0-macos-universal.zip`：59755348 字节，PCK 71 项，SHA-256 `a86df0be09ba35aa84079825daab51ea8487e5b537113549324076df47e883e9`。

Linux：最终归档解包后无头启动通过；Xvfb / Mesa OpenGL 软件渲染窗口为 1280×720，正常鼠标点击进入教学实验室，D 与 Space 输入后进程持续运行，无脚本错误。实际窗口证据为 linux-window.log、linux-menu.png、linux-room.png。该记录不是实体 GPU 或真人手感验收。Windows、macOS 原生运行待目标系统测试；macOS Universal 应用的最低系统版本字段为 arm64 13.00、x86_64 11.00。三个构建包均未上传或发布。

## P4-S3-B1 更新后本地验收记录（2026-12-11）

- 构建源提交：`20a97b6c81fef6f3e334a979ea3d64e017d2f3b4`。
- 源文件树：`4a7602fb4f6d31b7a9256ea889b7af04492459e5`。
- 本地输出：`.export/playtest/20a97b6c81fef6f3e334a979ea3d64e017d2f3b4/`。
- 23/23 游戏烟雾测试（含全部 36 套装配和 144 房间）、9/9 构建校验器测试通过。暂停冻结、跨暂停输入清理、反应资格、储备延迟、敌人预警、弹体寿命及显式本地 JSON 保存通过；Xvfb OpenGL 环境专项测试通过。
- `VectorShift-0.1.0-linux-x86_64.tar.gz`：28534917 字节，PCK 76 项，SHA-256 `92c04f6ef79622d1020ebdfb0a7fdb0165944af8eb625a85ba145dfeb3c5cfea`。
- `VectorShift-0.1.0-windows-x86_64.zip`：38132152 字节，PCK 76 项，SHA-256 `f92c011a32f2e16ba83bb9bdf27b8f9ff0675d5cddeae8b0cc66ea7dd1c5879d`。
- `VectorShift-0.1.0-macos-universal.zip`：59766143 字节，PCK 76 项，SHA-256 `ecfcca617d2a502fe202dd94439960c5ae5293f189fa70bf84382918a9f34f63`。

三个包均逐项核对构建身份。Linux 最终归档独立解包，无头启动及 1280×720 OpenGL 实际窗口输入通过。P 暂停后按 D 并点击背景，暂停画面无像素变化；Esc 恢复后画面正常切换。未自动保存报告。证据：linux-pause-verification.log、linux-window.log、linux-paused.png、linux-resumed.png。报告保存与内容边界已在源工程真实输入回归验证，尚未在导出二进制中完成整轮并保存报告。Windows 和 macOS 真机、真实设备、人工试玩及 P4 最终验收仍待独立证据。不推送、不上传、不发布。

## S3-B2A 最终 Linux 归档黑盒验收（2026-12-11）

已验收的实际试玩包来自本地提交 20a97b6c81fef6f3e334a979ea3d64e017d2f3b4，文件树 4a7602fb4f6d31b7a9256ea889b7af04492459e5；对应已同步远端提交 f8f1a7b43710d1153f887ee1f29954c5bfc0c1ff，文件树完全一致。使用独立 Linux X11/Xvfb 显示及 Mesa 软件渲染，从最终归档解包而不是从源码或 Godot 编辑器启动。测试仅通过真实系统键鼠和屏幕观察完成标准装配的四房间，最后由实际 Save JSON locally 按钮保存报告。

复跑（Python 3.12+、Pillow、xdotool、xwininfo、Xvfb）：

```bash
python3 -m unittest discover -s tools -p 'test_*.py' -v
BUILD=.export/playtest/20a97b6c81fef6f3e334a979ea3d64e017d2f3b4
xvfb-run -a -s '-screen 0 1600x900x24 +extension GLX' \
  python3 tools/verify_linux_playtest.py --build-dir "$BUILD" \
  --evidence "$BUILD/exported-full-trial/new-run"
python3 tools/verify_playtest_report.py --target linux \
  --manifest "$BUILD/manifest.json" \
  --report "$BUILD/exported-full-trial/new-run/trial-report.json"
```

实际运行证据（exported-full-trial 下）：

- run-03：四房间完成、实际 JSON 保存、构建身份通过。模拟时间 18.75 秒，墙钟 18.82 秒，重试 0 次，最低离场生命 64.00，最低离场能量 65.44。
- run-04：四房间完成、实际 JSON 保存、构建身份通过。模拟时间 18.77 秒，墙钟 18.81 秒，重试 0 次，最低离场生命 64.00，最低离场能量 65.44。
- run-05：四房间完成、实际 JSON 保存、构建身份通过。模拟时间 12.92 秒，墙钟 12.98 秒，重试 0 次，最低离场生命 100.00，最低离场能量 65.44。

早期 run-01 在第二房间未清场，run-02 在启动画面尚未渲染完成时误发输入。两次失败证据保留，后续修正工具等待与有限重试逻辑；最终工具连续三次通过，不宣称任意输入时序均可通关。报告结构/身份校验和原构建校验器合计 17/17 测试通过。工具自身不加入运行时游戏包，不重建已有试玩包。真人试玩、Windows/macOS 原生运行仍待证据，详见 PLAYTEST_ACCEPTANCE.md。

## macOS 本机试玩构建记录（2026-12-12）

- 构建源提交：`201a1b5de960eb2381fccf5d95342b08697f8a0c`。
- 源文件树：`38e28d178695f6acaeacf8d4582cef58e413747a`。
- 本地输出：`.export/playtest-macos-201a1b5-tool/`。
- 构建命令使用本机 Godot 4.7.2 和 `--platform macos`，构建工具单元测试 `20/20` 通过。
- `VectorShift-0.1.0-macos-universal.zip`：59766243 字节，PCK 76 项，SHA-256 `ab2c8427fb387d7a9918a3276a2d48fc43d3c11fb61f8a492d3ddf6333380793`。
- Bundle ID 为 `com.bruceblink.vectorshift`，Universal Mach-O 包含 arm64 与 x86_64，最低系统版本字段为 arm64 13.00、x86_64 11.00。
- 从最终 ZIP 解包后的 `Vector Shift.app` 无头启动退出码为 `0`。源工程的真实 macOS 显示后端检查确认窗口最小尺寸为 `(1920,1080)`。该记录覆盖构建、归档校验和窗口尺寸检查，不替代真实窗口视觉、键鼠操作和真人手感验收。

## P4-S3-B2B 试玩候选检查（2026-12-12）

- 构建源提交为 `0392672cc5ab1c14b64d0a0754ebeb90fcb6d1f6`，文件树为 `0edd61b69e4f232e5230b7f4137368d2f5c2c924`。
- 使用 WSL Ubuntu 24.04 x86-64 和官方 Godot `4.7.2.stable.official.ed1daf0bf` 生成三平台私有包。输出位于 `.export/playtest/0392672cc5ab1c14b64d0a0754ebeb90fcb6d1f6/`。三个包的大小和 SHA-256 均与 `manifest.json` 一致。Windows 源工程通过解析、无头启动及 24 项烟雾测试，包含 36 套装配的 144 个房间。构建和报告工具的 20 项单元测试也通过。
- Windows 11 x86-64（构建 26300）、RTX 3060、2560×1440 显示设备。解包并启动基线 `7823898` 的 Windows 试玩包，用系统鼠标进入教学房、点击训练刚体并观察到冲击进度更新。P 打开暂停面板，暂停时的 Space 输入在 Esc 恢复后没有触发跳跃。源工程另行通过真实显示后端的 1920×1080 最小尺寸检查。
- 在基线窗口发现减速比例被地面遮挡。修复后从候选 Windows ZIP 重新解包启动，教学房完整显示 `BRAKE FIELD / -45% SPEED`。本机的 Windows 音频服务正在运行，系统没有处于活动状态的音频输出端点。WASAPI 初始化失败后，Godot 使用 Dummy 音频驱动继续运行。候选运行日志保存在构建目录下的 `windows-native/runtime.log`。
- Windows 候选源工程在 RTX 3060 的 OpenGL 窗口中通过 `window_size_smoke.gd` 和 `playtest_session_smoke.gd`。后者通过 Godot 注入键鼠事件完成四房间，经游戏界面保存本地 JSON，并核查暂停后的输入和计时。两个用例均指定 Dummy 音频驱动。日志保存在构建目录下的 `windows-rendered/`。本次检查中，Windows 导出包的整轮通关和实际音频输出未验证。
- 从候选 Linux 归档解包，在 WSL 的 Xvfb 显示中使用系统键鼠完成四房间。使用标准装配，重试 0 次，模拟时间 11.85 秒，墙钟时间 11.915 秒。通过游戏内按钮保存的 JSON 已通过结构和构建身份校验。证据位于构建目录下的 `exported-linux/run-01/`。基线曾在综合房未能通过弹体折回清场，失败记录保存在基线构建目录下的 `exported-linux/run-01/`，随后基线与修复候选均有完整通过记录。
- macOS 当前候选 `0392672` 通过归档格式、架构和资源校验。本机运行证据来自上方记录的 `201a1b5`。后续如需评估真人手感、难度和体验时长，使用 [真人试玩清单](PLAYTEST_ACCEPTANCE.md)。


## Linux 黑盒弹体跟踪修复（2026-12-13）

旧工具使用单帧颜色定位和固定像素偏移。2026-12-13 在发布治理 PR #14 候选及合并前主线的 Linux 导出归档中，三次运行均在综合房的实际弹体折回环节失败；失败截图显示 NO TARGET，未发现脚本错误。基线失败证据及 PR 审计记录保留，不把它们标记为通过。

本次仅调整 tools/verify_linux_playtest.py 和工具测试：限制弹体观察区域，使用连续截图估计运动方向和速度，按截图年龄与有界输入延迟估计点击位置，拒绝静止、反向、过期、异常速度或越界候选。综合房保留 12 秒有界观察窗口及每次按下、释放后的实际屏幕证据。没有扩大物理碰撞体、修改 Vector System、敌人、能量、伤害或通关规则。

针对此前失败的同一 Linux 归档（源提交 5bcc71e92d4aae893cd8d0c6a17f04a085398912，SHA-256 73d661c772cf7c31c1d29c81c1196a2330a926e014bde2ccf848a1bd616bb90f），修复后的工具在独立 Xvfb 实际窗口连续四次完成四房间、显式保存及报告身份校验，均为标准装配、零次房间重试、最低离场生命 100、最低离场能量约 65.44。模拟耗时 12.28–13.20 秒。证据位于本地修复工作树 .export/tracking-run-01 至 .export/tracking-run-04。新增四项运动预测单元测试通过，全部工具测试 29/29 通过。

该结果支持黑盒输入定位是上述失败的主要原因；不保证所有设备、所有帧调度或人工操作均可稳定折回。当前修复不是游戏机制变更，不等同于真人手感、目标平台真机或正式发行验收。


## P5 双奖励构筑窗口复验（2026-12-13）

使用 Godot 4.7.2 和 Xvfb/Mesa OpenGL 软件渲染。无头装配站测试覆盖全部六条有序奖励路径；装备目录测试覆盖 36 套装配的 108 项单强化和 216 项有序双强化。实际窗口运行全量装配站测试在 90 秒内完成两轮通关但未完成整个测试，按超时记录，不作为完整渲染通过证据。

代表性专项使用原生窗口与正常 Godot 键鼠输入，完成冲击＋容量构筑的三工段、第二奖励中英文布局检查、真实首领回击、确认结束和本地记录保存。测试脚本为 tests/station_rewards_rendered_smoke.gd，必须使用实际显示后端；复跑示例：

```sh
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 1600x900x24 +extension GLX' \
  godot --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 1280x720 --fixed-fps 60 --path . \
  --script res://tests/station_rewards_rendered_smoke.gd
```

无头完整矩阵与实际窗口代表性路线属于不同证据。此检查不是人工试玩、Windows/macOS 真机运行或正式发行验收。证据保留于本地 .export/station-rewards-checks/。


## P5 中继检修区分支验收

第二工段可选择原货运线或中继检修区。中继区沿用真实刚体接触、动量开关及碰撞伤害机制。无头专项以 36 套装配和 3 种首项强化枚举 108 个实际输入清场样本，并完成 6 条有序双强化首领路线；全部通过。实际窗口代表性路线在 Xvfb/Mesa OpenGL 软件渲染下通过，验证路线选择、重试、物理清场、首领战与结算。复跑窗口专项：

```sh
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 1600x900x24 +extension GLX' \
  godot --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 1280x720 --fixed-fps 60 --path . \
  --script res://tests/station_branch_smoke.gd -- --rendered
```

完整无头专项执行 tests/station_branch_smoke.gd，不传 --rendered。日志保存在本地 .export/station-branch-checks/。实际窗口代表性路线不等同于全部组合的图形后端验证、真人测试或 Windows/macOS 真机运行。


## P5 固定种子随机奖励池验收

固定 Godot 4.7.2。无头专项覆盖 256 个首阶段种子、1024 个第二阶段抽样、全部可能候选集合、固定向量、重复与未抽中选项拒绝；完整中继分支完成 12 条有序奖励路径。原有六条货运线和中继区固定池路径以种子 0 保留。36 套装备的 144 项单强化和 432 项有序双强化数值矩阵、144 个中继区正常物理输入样本通过。

实际窗口专项使用折轨效率＋距离组合，验证中英文奖励卡片及种子显示、真实物理首领战、重试和结算。复跑：

```sh
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 1600x900x24 +extension GLX' \
  godot --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 1280x720 --fixed-fps 60 --path . \
  --script res://tests/station_reward_pool_smoke.gd -- --rendered
```

完整无头专项不传 --rendered，日志保存在 .export/station-random-checks/。本轮不保证跨引擎版本随机序列相同；未提供玩家手动输入种子的界面，不是随机遭遇、真人平衡或目标平台真机验收。


## P5 货运线制动场遭遇验收

新增奇数种子对应的货运线制动场事件，偶数种子保留标准布局。专项验证 256 个种子映射、144 个装配与首项强化组合实际输入、真实 55% 减速事件、再次冲击及守卫实际碰撞清除。使用种子 1 完成一条完整装配站路线，验证重试保留、奖励和首领衔接、通关记录与下一轮重置。Linux OpenGL 软件渲染代表性路线通过；复跑：

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/station_encounter_smoke.gd
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 1600x900x24 +extension GLX' \
  godot --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 1280x720 --fixed-fps 60 --path . \
  --script res://tests/station_encounter_smoke.gd -- --rendered
```

证据保留于 .export/station-encounter-checks/，不替代全组合渲染、真人平衡或目标平台验证。


## P5 混合巡逻与种子布局验收

种子低两位选择四种货运线预设：标准、制动场、混合巡逻、混合巡逻与制动场；固定种子 0、1 保留原布局。混合巡逻同时使用地面冲撞守卫、悬空射击守卫及真实弹体折轨；清除第一名守卫不得提前推进。无头专项验证 256 个种子映射、全部 36 套装备在两种混合布局中的 72 个实际输入样本（轮换四种首项强化）、两条完整首领通关路线、部分清场后的重试、持久化及实验室隔离。首次专项的监听对象生命周期及重试断言缺陷已修正，重跑无错误日志。

Quick 全量 30/30、Python 33/33。Linux Xvfb/Mesa OpenGL 代表性路线（种子 3）通过，不替代全部组合的实际窗口验收。专项复跑：

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/station_patrol_smoke.gd
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 1600x900x24 +extension GLX' \
  godot --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 1280x720 --fixed-fps 60 --path . \
  --script res://tests/station_patrol_smoke.gd -- --rendered
```

日志保存在 .export/station-patrol-checks/。该变更不增加 GitHub Actions 步骤或扩大触发范围；不等同于任意地图生成、真人难度平衡或 Windows/macOS 真机验收。


## P5 约束式程序化货运线布局验收

种子 0–3 保留四种旧坐标；其他种子在 5 px 网格独立生成货物、守卫和制动场坐标。生成器在创建实际场景前检查控制距离、几何间距、制动后操作余量和远程射击可达性。其他工段、奖励与存档格式不变。

专项检查 1024 个种子与种子上界、固定基线、无效布局拒绝、随机序列隔离、实际节点位置和重试一致性。获得 685 个不同布局（四类分别为 61、145、230、249）；144 个实际生成布局清场样本覆盖 36 套装配 × 4 类遭遇，轮换首项强化。四条生成布局完整首领路线通过。Linux 实际 OpenGL 软件渲染代表性混合巡逻与制动场完整路线通过。

Quick 31/31、Python 33/33。本地 Quick 测试主体 108 秒，其中布局专项 22 秒。复跑：

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/station_layout_smoke.gd
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 1600x900x24 +extension GLX' \
  godot --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 1280x720 --fixed-fps 60 --path . \
  --script res://tests/station_layout_smoke.gd -- --rendered
```

证据位于 .export/station-layout-checks/。抽样可通关性不等同于全种子、全强化组合或真人平衡证明；尚未实现任意地形生成，不替代目标平台真机及正式发行验收。


## P5 超载契约与风险奖励验收

第一奖励界面主动启用超载契约后，第二工段以 50% 当前最大控制能量进入，容量、生命及储备恢复机制不变。确认清场前无伤且未重试时，第二奖励开放同一抽样序列的第三项；失败保留原两项，仍只选一项。重试保持半能量但不可恢复资格，首领房恢复满能量。契约及候选仅属于本轮，不写入存档。

验收覆盖 1024 个奖励扩展样本、36 套装配半能量真实无伤清场（轮换首选与生成布局）、五条完整首领路线（货运线成功、重试失败、实际敌方弹体伤害失败、普通模式、检修分支成功）、放弃及实验室隔离。确认主场景拒绝通过修改菜单副本领取未提供候选；成功路线实际选择原普通抽样未提供的第三项。Quick 32/32、Python 工具测试 33/33。首次实际窗口中文测试因读取未翻译文本导致断言失败，修复后两次复验通过，最终实际窗口覆盖中英文风险选择及三张奖励卡片。

专项复跑：

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/station_risk_smoke.gd
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 1600x900x24 +extension GLX' \
  godot --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 1280x720 --fixed-fps 60 --path . \
  --script res://tests/station_risk_smoke.gd -- --rendered
```

证据位于 .export/station-risk-checks/。本轮不等同于全部风险组合的渲染验收、真人难度平衡或 Windows/macOS 真机运行。


## P5 弹性回流舱与实体反弹机关验收

新增第二工段第三分支：弹性回流舱。玩家向右冲击弹性刚体，Godot 实体碰撞材质产生反弹。反弹板在下一次输入前确认真实反向速度；回流开关仅接受同一已反弹刚体的有效左向进入及足够线动量，且须击败守卫才可推进。独立种子序列生成有界布局，重试重建房间并恢复机关初始状态。普通及超载契约奖励、存档、旧路线与实验室规则保持兼容。

专项通过 512 个种子几何检查（75 个不同布局）、36 套装配实际反弹清场（轮换首项强化）、真实节点布局检查、未经反弹直接接触开关并击杀守卫的拒绝测试、两条完整首领路线（普通与契约成功）、重试及放弃、存档与实验室隔离。首次负向测试因守卫阻挡普通移动而失败，改用正常跳跃后复跑通过。实际 Linux OpenGL 窗口代表性生成布局路线及中英文第三路线选择器通过。Quick 33/33、Python 工具测试 33/33；新增专项约 3 秒，Quick 主体 127 秒。未增加 CI 工作流步骤和触发范围。

复跑：

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/station_rebound_smoke.gd
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 1600x900x24 +extension GLX' \
  godot --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
  --resolution 1280x720 --fixed-fps 60 --path . \
  --script res://tests/station_rebound_smoke.gd -- --rendered
```

证据保留于 .export/station-rebound-checks/。样本通过不等同于全种子、全强化组合的图形后端验证、真人平衡及目标平台真机验收。
