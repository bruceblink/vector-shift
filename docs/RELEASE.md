# Vector Shift Release 规范

## 版本与发布状态

当前处于 P5 开发阶段。工程版本不是已发布版本。使用 MAJOR.MINOR.PATCH 与对应 vMAJOR.MINOR.PATCH Tag；正式版本号在版本准备时明确冻结。CHANGELOG 的 Unreleased 段保留未发布变更，历史 dev 记录不冒充已发布版本。发布候选将待发布内容整理为 `## [X.Y.Z] - YYYY-MM-DD`，不保留 Unreleased 段；下一轮开发再恢复 Unreleased 段。

project.godot 是版本来源。README 的当前工程版本、Windows 文件/产品版本（末尾补 .0）、macOS short_version、构建器 VERSION 和试玩说明必须一致。macOS 构建号 application/version 独立管理，每次正式发行按渠道规则递增。执行 bash tools/check_release_version.sh；冻结候选额外执行 bash tools/check_release_version.sh --release。

## G1 版本准备与本地验证

1. 同步 README、CHANGELOG、DEVELOPMENT_PLAN、DEPLOYMENT 及版本配置；核对项目许可、资源登记及发布范围。
2. 完成完整 Godot 工程检查、工具测试、必要平台测试。记录准确提交、引擎版本、命令、结果与未验证项。保持既有 CI 测试，不以文档变更跳过运行时验收。
3. 提交独立 PR，经审查和对应 PR CI 后合并 main。不得强推、绕过门禁或用旧分支覆盖 main。

## G2 主线候选 CI（创建 Tag 前）

合并后获取 main 的完整 SHA；确认工作树干净、候选版本一致、没有并行发布者或同名 Tag/Release。运行 Project checks 工作流的 workflow_dispatch，选择 main、release_candidate=true。所有手动运行均执行 tools/run_ci.sh full，包含原实时模式和中英文完整报告回归；日常 quick CI 不替代此门禁。即使版本准备只修改文档，也必须执行此显式检查。确认实际运行的 head_sha 等于候选 SHA、head_branch 为 main、事件为 workflow_dispatch、工作流及所有要求的步骤成功。记录 run URL、SHA、版本和发布范围。历史运行、PR 合并前 SHA、取消、跳过或未完成均不能放行。

使用已授权的 GitHub UI 或 CLI 可执行：
```bash
gh workflow run ci.yml --ref main -f release_candidate=true
gh run list --workflow ci.yml --branch main --event workflow_dispatch
gh run view RUN_ID --json headSha,headBranch,event,status,conclusion,jobs,url
```
检查实际运行输入、Check frozen release candidate 步骤成功及 Run project regression suite 的 CI SUITE profile=full 记录，确认 full_only_skipped=0；不能只看命令退出码。

## G3 正式 Tag（需明确发布授权）

重新确认远端 main 未变化，G2 对应准确 SHA 成功，版本未被使用，仓库可见性与发行权限一致。仅对该 SHA 创建带说明的 vX.Y.Z Tag（例如 git tag -a vX.Y.Z CANDIDATE_SHA -m "Vector Shift X.Y.Z"）。如发行政策要求签名 Tag，使用已授权签名身份并验证签名。禁止将 Tag 指向未验收提交、覆盖、强推或自动公开专有内容。推送后回读远端 Tag 解引用 SHA，必须匹配 G2；不一致立即停止。

## G4 发行构建与验收

从 G3 的准确源提交构建目标平台包。验证版本、源码树、模板版本与摘要、二进制架构、许可证和最终 SHA-256，按发行范围执行真实平台验证。现有 build_playtest.py 仅生成未签名私有试玩包；正式分发需要相应打包与签名能力。开发期可保留 unsigned 试玩候选及限制，但不得伪称正式发行。按 [部署手册](DEPLOYMENT.md) 核验必要平台签名、公证与最终归档。当前不发行 OCI 镜像，记为 N/A；未来如引入，必须核对不可变 digest、标签、来源提交、架构、签名（如适用）和实际烟雾测试。

## G5 GitHub Release 与回读

再次核对仓库可见性、发行授权、Tag 及资产。先准备草稿（不自动公开），Release notes 与 CHANGELOG 版本段一致，明确平台、已知限制及签名状态。必要验收均成功后，经授权发布。回读实际 GitHub Release：Tag、解引用 SHA、版本、draft/prerelease 状态、文件名、长度、下载后 SHA-256 与最终清单一致；必要签名复验成功。记录 Release URL、CI URL、源 SHA、资产摘要和签名状态。缺项则保留草稿或停止分发。

## G6 失败与修订

在任一门禁失败时停止后续步骤，保存实际失败证据。不修改历史正式 Tag 或覆盖已发布资产。若已创建 Tag 后失败，保留该事实并由用户决定撤回、重试或新版本；不得静默宣告成功。阶段研发验收、私有试玩交付、远端 CI 和正式发布分别记录。
