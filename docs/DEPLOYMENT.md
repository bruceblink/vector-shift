# Vector Shift 部署手册

## CI 验收入口

日常检查：`bash tools/run_ci.sh quick`。手动完整检查：`bash tools/run_ci.sh full`。可通过 GODOT_BIN 指定已安装的 Godot 4.7.2 官方二进制。两者均执行工程导入、无头启动、独立测试数据目录与有界超时；检测非零退出和实际脚本错误。发布候选仍执行完整模式及冻结版本检查，不能使用快速模式替代。Python 工具测试仍需在本地执行。

## 构建范围

当前工程版本由 project.godot 的 config/version 确定。Windows x86-64、macOS Universal（Intel 与 Apple Silicon）、Linux x86-64 为目标平台。当前没有服务端、容器镜像或镜像仓库部署需求；镜像验收记为不适用。Godot CI 容器不是游戏发行产物。

开发试玩与正式发行分离。未经明确授权，不上传或公开专有代码、游戏包和试玩报告。先核实目标仓库可见性与授权发行对象。

## 环境与构建

安装官方 Godot 4.7.2、对应官方导出模板、Git 和 Python 3.12 或更新版本。模板下载、SHA-256 和安装路径见 [私有试玩构建](PLAYTEST_BUILD.md)。Linux x86-64 支持三平台导出；macOS 宿主只支持 macOS 导出。Windows 原生运行需要目标机器。

从干净工作树的已确认提交执行：

```bash
bash tools/check_release_version.sh
python3 -m unittest discover -s tools -p 'test_*.py' -v
godot --headless --path . --editor --quit
godot --headless --path . --quit-after 3
python3 tools/build_playtest.py --godot /path/to/Godot --ref "$(git rev-parse HEAD)"
```

构建器读取 Git 快照，不读取未提交修改。默认输出 .export/playtest/ 下对应提交的独立目录，不覆盖历史产物。macOS 宿主须额外指定 --platform macos。现有构建器仅生成私有试玩包，不具备正式发行签名能力。

## 安装与验收

- Linux：解包 tar.gz，运行 VectorShift.x86_64；保留同目录 VectorShift.pck。
- Windows：解包 ZIP，运行 VectorShift.exe；保留同目录 VectorShift.pck。
- macOS：解包 ZIP，运行 Vector Shift.app；不关闭系统级安全保护。遇到签名或 Gatekeeper 阻塞则记录。
- 校验 manifest.json 中版本、引擎、source_commit、source_tree 和每个平台的文件名、长度、SHA-256；从实际交付包重新计算 SHA-256（Linux 使用 sha256sum -c SHA256SUMS.txt，macOS 使用 shasum -a 256 -c SHA256SUMS.txt，Windows 使用 Get-FileHash -Algorithm SHA256 逐项比较）。
- 记录实际平台启动、关键流程、日志及已知限制。导出成功或架构检查通过不能替代目标系统执行。

## 签名与分发

开发期私有试玩包标记 unsigned，不作签名、公证或发布成功承诺。正式分发前按目标平台和发行范围确认签名要求：Windows Authenticode 使用 Get-AuthenticodeSignature 核验；macOS 使用 codesign --verify --deep --strict、spctl --assess --type execute 及适用的公证票据核验；Linux 按实际分发渠道核验签名或明确记录不适用。缺少必要签名凭据时停止对应平台正式分发，不用 SHA-256 代替身份认证。

签名改变字节时重新生成最终产物 SHA-256 与清单，复验最终签名后的归档。禁止提交证书、私钥或令牌。正式 Tag、Release、资产回读和失败处理见 [Release 规范](RELEASE.md)。

## 故障处理

保留失败日志、源提交、产物摘要和失败平台；不得覆盖既有版本或公开未经授权的试玩产物。修复后从新的准确候选提交重新验收。游戏报告由玩家显式保存到本机。

装配站共用 `user://station_progress.json`。玩家确认完整通关时，程序按 schema 3 记录 `completed_runs`、`best_simulation_ms`、`last_simulation_ms` 和 `last_retries`。`routes` 按 `freight`、`relay`、`rebound`、`calibration` 和 `crossfeed` 记录各路线的次数与最佳模拟用时。模拟用时以毫秒记录，包含房间重试，排除暂停和奖励菜单等待。模块解锁来自已保存的 `completed_runs`。通关记录不可读时，装配站开放基础模块，实验室仍可使用全部模块。

版本 1 和 2 的记录可直接读取。程序只在后续完整通关结算成功时写入版本 3。历史总通关次数与已知路线次数之差显示为未记录路线的历史通关。

需要回退时，先关闭游戏，并将版本 3 的原文件完整备份到另一目录。制作旧版可读的副本并保留四项总统计字段。回退到版本 2 时，将 `schema` 设为 2，并从 `routes` 中移除 `crossfeed`。回退到版本 1 时，将 `schema` 设为 1，并移除整个 `routes` 字段。使用旧程序核对通关次数和模块解锁。双路供电舱的奖励暂存需要新版才能继续。回到新版前，保留回退期间新增的通关记录。

玩家在奖励界面主动暂存时，程序写入 `user://station_suspension.json`，保存种子、已确认的路线和强化、超载资格及已完成工段快照。继续成功后移除暂存。房间内的刚体位置、反弹确认和开关状态随房间销毁。开发时可通过 `station_seed_override` 复现当前 Godot 4.7.2 和布局算法下的抽样与坐标。种子 0–3 保留原布局，旧版本的其他种子可能得到不同坐标。

双路供电计时挑战将个人最佳保存至 `user://crossfeed_time_trial_v1.json`，`best_ms` 为一次挑战的清场毫秒数。暂停、清场后等待和之前的重试均不计入成绩。现场布局、固定装备或计时规则改变时，使用新的文件版本。回退到尚无计时挑战的版本时，可以将该文件保留在原处或完整备份。

三舱冲刺将个人最佳保存至 `user://bay_sprint_v1.json`。`splits_ms` 保存同一轮三次清场的累计毫秒数，三个正整数严格递增，末项为总成绩。确认结束且总成绩更快时一次性替换三项。回退到旧版本时保留该文件即可。

空轨拦截独立使用 `user://aerial_relay_v1.json`，以 `best_ms` 保存确认离场后的最佳清场毫秒数。回退到旧版本时可保留此文件。

上述文件由单个游戏实例写入。程序先在同目录写完临时文件，再替换目标文件。缺失时按无记录处理。损坏或未知版本由装配菜单提示，并保留原文件。迁移或排障前先备份原文件，保留其他 `user://` 数据。
