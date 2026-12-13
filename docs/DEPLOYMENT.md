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

保留失败日志、源提交、产物摘要和失败平台；不得覆盖既有版本或公开未经授权的试玩产物。修复后从新的准确候选提交重新验收。游戏本地报告仅由玩家显式保存，不自动上传。装配站完成确认时自动写入独立的 user://station_progress.json，格式为 schema 1，包含 completed_runs、best_simulation_ms、last_simulation_ms 和 last_retries。时间为实际有效物理模拟用时（毫秒，含房间重试，不含暂停与强化菜单等待）。记录不保存个人身份、设备标识或局中状态；不联网。两次局内奖励、随机种子、货运线遭遇变体、超载契约状态与第二工段路线选择仅在当前整轮内有效，不写入存档。奖励种子在选择界面可见，开发可通过 station_seed_override 复现固定 Godot 4.7.2 和当前布局算法下的奖励抽样及货运线坐标，不改变存档版本。种子 0–3 保留原布局；旧版本的其他种子可能对应不同坐标。三条分支共享同一通关记录。弹性回流舱采用独立种子布局序列，反弹确认和开关状态仅属于当前房间，不写入存档。模块解锁直接由有效 completed_runs 派生，不改变 schema 1，也不迁移或增加独立解锁文件。记录不可读或无效时，装配站仅允许基础模块，实验室仍可使用全部模块。缺失文件不自动创建，损坏或未知版本文件保持原样，失败在装配菜单提示。同目录临时文件写完后替换记录；单游戏实例使用，不承诺多实例并发写入或断电持久化。迁移或排障前先备份原文件，不删除其他 user:// 数据。
