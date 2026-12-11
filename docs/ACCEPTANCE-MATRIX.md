# 已过初审项目的验收复验矩阵

项目身份为张博文 / zhangbowen2006，用户于 2026-12-04 提供的组委会通知已确认十二月初审通过。维护继续围绕 NetCDF Classic 科学数组读写。各版本源码和发布包的复验见 [验证记录](VALIDATION.md)。

本表区分工程实测、失败样例、尚缺证据与官方判断。现有本地申报稿不自动等于飞书最终获批全文；逐句获批承诺覆盖度需本人核对最终正文及已确认变更。

## 原发现及关闭条件

| 原发现 | 复验入口 | 预期 | 实测或证据位置 |
|---|---|---|---|
| 公开0.1.5取消误差与排除原因不一致 | 原四项测试、256组独立有理数位模式、公共下游及SDK | mean=1/3、sum=1，NaN计数后排除；read/stats/scan总missing及三个原因一致；写入拒绝规则不变 | 0.1.5四失败实际复现；公开0.1.6原4项全过；Linux四目标118、Windows Native默认/Release118、两平台四目标包消费者25及Node29通过，精确交付见VALIDATION.md |
| Windows Native此前缺真实运行证据 | `pwsh -File scripts/verify-windows-native.ps1 -Registry` | 固定及当前工具链真实Native默认/Release测试与公开包消费；不得只执行另外三个目标 | [Windows CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48526081220)：两版两模式各109，公开0.1.5四目标各18；原始artifact已核对，本机未安装MSVC |
| 固定版与当前编译器语法漂移 | `moon fmt --check`、`moon check --target all --deny-warn`、`moon info` 和接口差分 | 两工具链严格通过，公开接口相同；不关闭警告 | 本地两版三目标各109通过；Linux固定版及当前rc2四目标各109通过，实际链接见VALIDATION.md |
| 浮点合法存储值与CF推导范围混淆 | `python scripts/verify-float-fixtures.py`、`node --test tests/float-validity.test.mjs` | 独立编码7输入；raw保留，显式有效范围对照成立，fill/range/nonfinite计数区分 | [标准依据和控制组](FLOAT-VALIDITY-REVIEW.md)；不将CF筛选误称原数据被修改 |
| 宿主日志只有作者环境 | `python scripts/verify-host-evidence.py --group runtime` 及 `--group browser` | 精确版本、源码提交、stdout/stderr、退出码进入CI artifact，失败也保留 | GitHub Actions每次作业的host-evidence artifact；发布后的精确运行链接见VALIDATION.md |
| SDK/Web/ZIP 未含完整 MoonBit core NOTICE | `python scripts/verify-distribution-licenses.py`、`python scripts/test-license-gate.py`、`python scripts/test-local-release.py` | 固定原文 7,992 字节、SHA-256 `a20a618afc132a32e340f567fc2fb4296cfbefda7284422b6085afcd394e478d`，两套编译输出及提取后的真实 ZIP 均保留；缺失/损坏的样例必须失败 | `generated/license-gate-report.json`、`generated/dist/verification.json`；不能只检查源码目录有同名文件 |
| 初次查重漏掉 cf_ocean@0.1.4 | `python scripts/compare-ecosystem.py`；发布后加 `--registry` | 对同一批字节承认 CDF-1/2 的能力重合，准确记录固定版本对 CDF-5 的不同表现 | [比较说明](ECOSYSTEM-COMPARISON.md)、`generated/ecosystem-comparison/latest.json` 指向的报告 |
| 新反例此前仅有本地临时脚本，评委无法公开复跑 | `node tests/falsification.mjs`、大文件生成及检查命令 | 输入、预期、候选构建信息和命令均可追踪，正常结果和失败结果分开 | 公开 tests/ 与 scripts/；报告位于 generated/，不是“本地通过即公开交付” |
| 后续自审发现CF范围冲突被忽略、缺省范围未推导 | `cf_validity_wbtest.mbt`、`node --test tests/cf-validity.test.mjs`、`python scripts/test-package.py --registry` | 冲突属性报Invalid；原负fill例物理均值为-998；合法对照成立，读/扫描/打包/标志一致 | 0.1.4已修复；原失败测试未改，空白注册表下游三个本地目标各3项通过，发布后CI四目标各17项通过 |
| 0.1.7 将接近整数的小数索引用于编辑，CLI 还会覆盖重复键 | `node scripts/build.mjs` 后 `node --test tests/cli.test.mjs`；包消费者的原 SciPy CDF-2 文件回归 | 错误输入报错，无输出，源文件和查询保持 `[10,20,30]`；合法编辑输出 `[10,99,30]` | 0.1.8 验证原始数字字面量并拒绝重复键，实测结果见验证记录 |
| 工作台版本显示0.1.2 | `node --test tests/build.test.mjs`、`python scripts/test-local-release.py` | 真实输出HTML、元数据和清单版本相同，不残留占位符 | 0.1.4构建注入版本，23项宿主测试及真实ZIP复验通过 |

## 核心承诺的实际入口

| 条款或承诺 | 输入/反例 | 预期结果和失败条件 | 公开复验命令 | 证据范围 |
|---|---|---|---|---|
| CDF-1/2/5 类型正确读写 | NetCDF-C 生成的26文件；含精确 UInt64 | 与独立实现读值相同，写出的文件由 NetCDF-C 重读；不能用同一解析器作为唯一预期依据 | `python scripts/generate-reference-tests.py`，`moon fmt`，`python scripts/verify-external.py` | 148项差分检查，不是整个 NetCDF 标准一致性认证 |
| 三个完整科学数组任务 | 区域温度、测站追加、区域编辑与聚合 | 区域 `[null,46,49,50]`；记录2→3且缺省填充；均值 `[43.25,45]` | `node examples/scenarios.mjs js` 和 `wasm-gc` | 合成示例，不冒称真实观测或生产部署 |
| 不静默忽略末尾条件 | CF 末尾 valid_max/missing_value；JSON/CSV 残缺后缀 | 有效末条件改变结论，残缺输入明确报错 | `node tests/falsification.mjs` | 32类×两个后端，共64次；每次之后检查源字节和原业务查询，并有合法编辑对照 |
| 拒绝非法操作后仍保持原数据 | 非法切片、属性或CSV导入等 | 返回错误且原字节/公开读结果不变；不得仅看错误码或对象数量 | 同上及 `node --test tests/*.test.mjs` | 文件值 API；未声称数据库或外部存储的事务能力 |
| 有界大文件读取 | 独立NetCDF-C编码20MiB级、精确64MiB、超限4B | 正确读取尾部及跨65,536边界8值，超文件/结果预算明确拒绝 | `python scripts/generate-large-file-tests.py`，`node --max-old-space-size=2048 tests/large-files.mjs` | 6类×两后端，共12次；整体驻内存，没有峰值内存或流式I/O保证 |
| 精确已发布包可用 | 空白下游、指定公开版本、28 项公共 API 工作流 | 从注册表安装，所测接口均可调用，安装目录和公开下载归档匹配 | `python scripts/test-package.py --registry --version 0.1.8` | 0.1.8 增加原编辑输入的失败及合法对照。历史 0.1.7 有 26 项 |
| 真实外部输入可处理 | Unidata CCSM样本及固定SHA | 12变量切片/时间可对照；悬空height引用默认拒绝，修正副本才投影 | `python scripts/verify-public-sample.py` | 可选网络输入、28项；原样本不分发 |
| 浏览器入口真正运行 | 文件上传、取消、切片、编辑、下载和恢复 | Worker真实执行，文件内容及NetCDF-C下载重读正确 | 启动 `node scripts/serve.mjs` 后 `python tests/browser.py` | 0.1.7 的 Chromium 16 项通过，包含打开无变量文件后清除旧结果并恢复操作。工作台输入上限 8 MiB，SDK 上限 64 MiB。[Linux CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48719037885) |
| 独立贡献清楚 | 同一CDF-1/2/5与可选CCSM样本 | 承认现有包已有的能力；证明CDF-5精确类型和保类型编辑差异 | `python scripts/compare-ecosystem.py`，可选 `--public-sample` | 不宣称 netcdf4-wasm 不能完成任务；它尚未同输入实测，不比较未测速度/体积 |

## 精确交付链

1. 记录公开 GitHub 默认分支、提交号与工具链；从干净目录检出。
2. 对源代码做严格检查、目标测试、真实样本和新反例。
3. `moon package` 后在新的 workspace 中消费**提取的源码包**，报告明确本地模式；不伪装注册表安装。
4. 实际发布新版本后，从注册表安装精确版本并直接下载校验 SHA；0.1.6报告包括实际文件清单和25项测试命令。
5. `node scripts/build.mjs` 记录提交、版本及 dirty 状态；干净源码才能 `python scripts/build-local-release.py`。
6. `python scripts/test-local-release.py` 检查真实 ZIP 清单/哈希、提取后的 SDK 实际执行及许可材料。生成 ZIP 与 Mooncakes 源码包是不同交付物。
7. GitHub 手动 `workflow_dispatch` 在发布后运行精确注册表复验；普通 push/PR 验证本地候选归档，避免把尚未发布的版本当作缺包。

发布记录、实际计数与 CI 链接见 [VALIDATION.md](VALIDATION.md)。报告若因网络取证未完成，会标为 incomplete，不能由此前通过日志推断当前已经通过。

## 仍需独立确认

- 获批申报正文及任何获确认的范围变更。本轮未擅改报名表或代替作者联系组委会。
- 当前官方具体验收截止及当月通知；不把往届门槛套用为本月硬要求。
- Windows Native已在独立Windows/MSVC CI补验；其他浏览器、macOS Native、生产部署、峰值内存和吞吐并未因此验证。
- 初审、工程复验成功都不替代组委会最终验收与季度评选判断。
