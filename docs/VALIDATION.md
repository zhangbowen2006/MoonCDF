# 本地验证记录

## 0.1.8 JSON 编辑复验（2026-12-11）

原 SciPy CDF-2 文件的变量 `v` 为 `[10,20,30]`。用同一文件重放 0.1.7 的两个失败 JSON：`start:[0.99999999999999999]` 和同时声明 `start:[9]` 与 `start:[1]`。0.1.8 的 CLI 在 JS 与 Wasm GC 均退出 1，分别返回 `INVALID` 和 `INVALID_JSON`。残缺 JSON 同样被拒绝。每次拒绝都检查目标文件未创建、源文件 SHA-256 不变，并用 SciPy 重读原数据。合法 `start:[1]` 退出 0，SciPy 重读新文件为 `[10,99,30]`。公开 JSON API 回归同时检查未返回文件，以及合法十进制、指数和字符串索引。

- 固定工具链 `0.10.17+093cb8f9c` 通过 `moon fmt --check`、`moon check --target all --deny-warn` 和 `moon info` 接口差分。该工具链和 `1.0.0-rc1+3c0520448` 的 JS、Wasm、Wasm GC 源码测试各 123 项通过。
- `node scripts/build.mjs`、Node 测试 33 项和 `node tests/falsification.mjs` 的 64 次执行全部通过。`moon package` 后从空白下游消费本地归档，JS、Wasm、Wasm GC 各 28 项通过。
- `moon publish` 返回 `200 OK`。`python scripts/test-package.py --registry --version 0.1.8` 在空白项目安装精确版本，JS、Wasm、Wasm GC 各 28 项通过。公开归档共 72 个文件，与安装目录逐字节一致，与发布 tag 校验时仅统一 Git 行尾。SHA-256 为 `4f32a9d65ac4736cbea5b4e638d463f477c07b0cf66d0e44668a2d1e100fa901`。公开包示例输出 `valid=2, missing=1` 和 `physical mean=7.5`。[Mooncakes 0.1.8](https://mooncakes.io/docs/zhangbowen2006/mooncdf@0.1.8) · [发布源码 tag](https://github.com/zhangbowen2006/MoonCDF/tree/v0.1.8)
- 同一 tag 的 Linux 与 Windows 发布后 CI 全部成功。下载日志确认两个平台的公开包 JS、Wasm、Wasm GC、Native 各 28 项通过。Linux 固定工具链四个目标的源码测试各 123 项通过，Chromium 16 项通过。Windows 两套工具链的 Native 默认和 Release 各 123 项通过。[Linux CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48727134431) · [Windows Native CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48727140237)

## 0.1.7 发布与注册表复验（2026-12-11）

`moon publish` 返回 `200 OK`，退出码为 0。发布 tag [`v0.1.7`](https://github.com/zhangbowen2006/MoonCDF/tree/v0.1.7) 对应提交 `62509c71d3c321142140a987cc4809c14b8b16f2`。从已通过候选验证的 `c43e487` 到该提交，只有 README、CHANGELOG 和两份说明文档修改。安装命令为 `moon add zhangbowen2006/mooncdf@0.1.7`。[公开模块](https://mooncakes.io/docs/zhangbowen2006/mooncdf@0.1.7)

公开归档有 72 个文件，SHA-256 为 `a2211185fdb922408f4853c950c072d611b85b7137aee7af36cbe3c5164b5ddd`。本机从空白下游安装并直接下载，安装内容与下载归档逐字节一致，全部文件与 tag 对照一致（统一 Git 行尾）。0.1.6 的发布 tag 为 `a5e4039`，外部复核使用的 `8373973` 与该 tag 仅有文档差异。

Linux 和 Windows 的发布后作业均从注册表安装精确 0.1.7，JS、Wasm、Wasm GC 和 Native 各 26 项通过。Windows 固定版和当前版工具链的 Native 默认与 Release 模式各 122 项通过。Linux 两套工具链的四目标源码测试各 122 项，固定版作业完成 Node 32 项、浏览器 16 项与独立 Python 对照。两个平台均核对了公开包哈希、文件清单和安装内容。[Linux 注册表 CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48719037885) · [Windows 注册表 CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48719043886)

## 0.1.7 源码候选的五轮检查

| 轮次 | 检查和实测 |
|---|---|
| 1. 公开交付 | 0.1.6 在空白下游从注册表安装，JS、Wasm、Wasm GC 每个目标 25 项通过。公开归档 71 个文件，安装内容与下载一致，哈希与下方发布记录一致。首轮归档直连超时，重试完成下载校验。 |
| 2. 格式与数值 | NetCDF-C 独立编码的 CDF-5 中，`valid_range=[0,100]` 可以先排除 `2^63`，JS 与 Wasm GC 物理值均为 `[42,null,99]`，均值 `70.5`。合法的 `UInt64` 最大值属性可读。仍在范围内且无法精确转换的宽整数明确报错。固定工具链 JS、Wasm、Wasm GC 每个目标 122 项通过。 |
| 3. 用户入口 | 物理 CSV 的转置切片和超限导出会报错，合法带步长导出保留原坐标。文件拼接接受合计预算内的输入，超过总量或个数会在保存前拒绝。浏览器切换到无变量文件时清除旧状态，随后可重开并导出。Node 32 项与浏览器 16 项通过。 |
| 4. 可复现构建 | 旧证据脚本在 8 个并发进程共写目录时有 7 个失败。使用跨进程锁后，20 个进程全部完成，索引与各报告一致。并发回归纳入现有证据测试，共 11 项。Windows CI 也会在数值基准文件改变时运行。 |
| 5. 交付身份 | 0.1.7 本地源码归档 72 个文件，空白下游三个目标各 26 项通过。GitHub `main` 提供当前源码候选，Mooncakes 0.1.6 对应下方固定发布提交。 [CI 记录](https://github.com/zhangbowen2006/MoonCDF/actions) |

## 0.1.6 数值与计数修复（2026-12-11）

0.1.6 已实际发布：`moon publish`返回 `200 OK`、退出码0。实际发布源提交为 [`a5e4039a77ab3010ea6f5696ff2708050149bcdb`](https://github.com/zhangbowen2006/MoonCDF/commit/a5e4039a77ab3010ea6f5696ff2708050149bcdb)，[v0.1.6注解tag](https://github.com/zhangbowen2006/MoonCDF/tree/v0.1.6)指向同一提交，tag对象为 `2e58a1cbdb097b2e114781c1b2528df4c1d33635`。安装：`moon add zhangbowen2006/mooncdf@0.1.6`。旧0.1.5及其tag不变。

实际公开归档71文件，SHA-256 `5f858d55d4e8c3311fa007cd9ec12d1f07d54032af79d27294a384e675ed8d57`。本机直接下载与注册表checksum、安装清单、当前运行时代码一致，版本未撤回、无本地覆盖，三个目标各25项通过；首次下载超时后第二次成功，真实尝试保留。原四项失败用同一份未改测试文件在公开0.1.6的JS/Wasm/Wasm GC各4/4通过，对照公开0.1.5原4/4失败。发布后同输入生态比较亦通过，CF竞品仍为hrwqe/cf_ocean@0.1.4。

[发布前Linux复验](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48590239066)、[发布后Linux注册表复验](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48590879557)、[发布后Windows注册表复验](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48590890226)均实际成功，包括两个平台的固定及当前工具链各作业真实success。Linux四目标各118项，宿主29项、浏览器15项、日志故障回归10项通过；Windows Native默认/Release各118项，两个demo输出正确。两平台公开注册表消费者四目标各25项，均包括原四项失败及256组精确有理数向量，71文件和公开SHA一致、无本地覆盖且未撤回。原始stdout/stderr及身份来自各CI自己的artifact，未将本机结果代入远端结果。

首轮[Linux源码CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48589336229)的固定版在日志故障回归末尾用立即bind检查端口时触发TIME_WAIT误判；当次失败保留，未发布。测试改为同时核对真实子进程退出码和连接拒绝，原有日志故障/组失败断言均保留。本地10项重新通过后再推送复验。oracle文本按仓库LF规范写入，修正文档中的平台换行SHA差异，数值预期与已推送Git blob均未变。

先在精确公开0.1.5、没有工作区覆盖的下游，实际复现四项失败，原始日志在 `generated/maintenance-016/baseline.*`：取消误差mean/sum错误、NaN直接汇总抛错、physical与scan的missing不一致。公开原测试文件 `tests/numeric-original-cases.mbt` 的SHA-256为 `4bebe0b1d27b521a38f90298ac53d380994561463a460062135bf8d73f6f8bda`，0.1.6包消费者原样复跑这四项，不改正确预期。核实本机main与远端一致，不存在外部报告中的f9a53cf分叉；没有reset、删分支或强推。

实际修改有限Float64的求和/均值实现，而不是只补文档；整数位模式累加和一次舍入保留取消残差、极值及次正规值。标准差原缩放中心矩路径保留。missing统一为总排除，marked_missing/nonfinite/outside_valid_range为互斥原因；PhysicalData::summarize、SDK read/stats与分块scan保留同一原因计数。保持CF缺省范围推导、物理写入拒绝非有限输入及64位整数精度规则。兼容迁移见 [NUMERIC-SEMANTICS.md](NUMERIC-SEMANTICS.md)。

本地固定工具链严格检查及JS/Wasm/Wasm GC各118项通过；Node29项通过，含两个后端各256组Python Fraction独立预期，覆盖25种最终sum溢出、强取消、排列、次正规、halfway、负零及分组隔离。Python oracle默认只读重算，fixture SHA-256为 `b203dc41abb215e70aab4960de6aa18a437e25d29dfb37aab3f1b3cd8cb676a7`；本地源码归档下游三个目标各25项通过，含原四项失败和整组256向量的公共API复验。旧0.1.5消费者仍按原18项断言通过，不能把旧包改测成新语义。

本地补充复验：148项外部对照、7个独立浮点文件、64次反例、12次大文件、公开CCSM28项、15项浏览器、许可材料及5项许可负向检查均通过。一次并行证据采集遇到共享日志索引的Windows文件锁，未计作通过；改用独立证据目录重跑浏览器15项通过，原失败记录保留。发布源a5e4039的本地自包含ZIP实际提取、校验163文件、执行两个SDK后端及许可通过，SHA-256 `59fe8d62c286102205ed106de53dee0b7f3a91cc7b356a1d961352677a55bc6d`；它不是Mooncakes源码ZIP。历史不可变包及tag保留，后续文档补录不改变库实现或上传归档，发布事实以GitHub main记录为准；不改申报书。

## Windows Native 补验（2026-12-10，公开包0.1.5）

[Windows专项CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48526081220)以 `workflow_dispatch` 实际执行源码提交 [`bbe471498e6dcc6d17c0a93c4c5e7816ae6d884c`](https://github.com/zhangbowen2006/MoonCDF/commit/bbe471498e6dcc6d17c0a93c4c5e7816ae6d884c)，固定及当前工具链两个作业均success。实际宿主是Windows Server 2025 AMD64，cl `19.52.37029.0`、Windows SDK `10.0.26100.0`、x64；工具链分别为固定 `0.10.17+093cb8f9c` 和当前 `1.0.0-rc2+ca74ebe6d`。不将此前Linux Native结果当作Windows证据，也不将runner文档中的旧编译器版本当作实际环境。

| 实际入口 | 固定工具链 | 当前工具链 |
|---|---|---|
| `moon test --target native --deny-warn` | 109/109 | 109/109 |
| `moon test --target native --release --deny-warn` | 同一组109/109 | 同一组109/109 |
| Native默认与Release的`cmd/demo` | 两模式均bytes180、valid2、missing1、mean7.5 | 两模式同预期 |
| 提取本地源码包，新下游`--native` | JS/Wasm/Wasm GC/Native各18/18 | 四目标各18/18 |
| `test-package.py --registry --native` | 精确公开0.1.5四目标各18/18 | 精确公开0.1.5四目标各18/18 |

两个作业均实际直接下载公开ZIP：67文件，SHA-256 `d5f9bff4f5f47918ca8502a6e99782f0cc088e383fc88e71e9c60a62c090476d`，与原发布记录、注册表checksum及安装内容一致，无本地源码覆盖、版本未撤回。下载并核查两个artifact共96份stdout/stderr，步骤真实退出码均0、无记录错误；报告的HEAD、0.1.5及干净状态一致。证据摘要在 `generated/windows-native/ci-evidence-audit.json`，可通过上述公开CI的artifact独立核对。

新增Windows持续验证和显式`--native`，因为旧消费者脚本只在Linux自动加入Native。使用`vswhere`定位MSVC，通过vcvars64仅在当前进程导入编译环境；带空格路径已独立复现并修正PowerShell参数转义问题，不打印或保存完整环境。此轮未改库运行时，未覆盖0.1.5包或tag，因此不需要仅为补验证重新发布版本；原有[Linux CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48526054029)亦通过。

这关闭的是Windows Native源码与公开包的验证缺口。本机仍没有安装MSVC/SDK，其他浏览器、macOS Native、生产部署、峰值内存和吞吐没有因此得到验证。以下历史段落的“Windows Native未执行”保留为当时的真实状态。

## 0.1.5 兼容与交付复验（2026-12-10）

0.1.5 已实际发布，`moon publish` 返回 `200 OK`、退出码 0。实际上传源码为 [`6c72d3cae1f69ac0443d9a1b86a5fcb52c17db8a`](https://github.com/zhangbowen2006/MoonCDF/commit/6c72d3cae1f69ac0443d9a1b86a5fcb52c17db8a)，[v0.1.5 注解 tag](https://github.com/zhangbowen2006/MoonCDF/tree/v0.1.5) 指向同一提交，本地与远端 tag 对象均为 `0b5e9ed3f6589bc5272525ed36f327ac112bf544`。安装：`moon add zhangbowen2006/mooncdf@0.1.5`。

公开源码归档含 67 文件，SHA-256 `d5f9bff4f5f47918ca8502a6e99782f0cc088e383fc88e71e9c60a62c090476d`。本机已从注册表安装，直接下载实际公开 ZIP，校验注册表 checksum、安装清单及当前运行时代码一致；无本地源码覆盖，JS/Wasm/Wasm GC 各 18 项通过，包未撤回。发布后同输入生态比较亦通过：三个本地目标各 3 类、Node 6 项、两份 CDF-5 独立读回。

[源码推送 CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48523111628) 与 [发布后精确注册表 CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48523630884) 均实际成功。源码 CI 的固定版及 current-toolchain 两个作业各四目标 109 项通过，格式、全目标 deny-warn、接口差分均通过；宿主 25 项、浏览器 15 项和新增日志故障回归 10 项通过。current 作业实际使用 `moonc 1.0.0-rc2+ca74ebe6d`，不是把非阻断作业默认算作成功。已下载并打开两个作业的 host-evidence artifact，核对完整 stdout/stderr、退出码、精确提交、0.1.5 和干净状态，未发现记录错误或未执行门禁。

发布后 CI 在空白 Linux 下游实际安装并直接下载 0.1.5，JS/Wasm/Wasm GC/Native 各 18 项通过；归档 SHA 与上述本机结果相同，67 文件、安装内容、当前运行时代码一致，无本地覆盖且未撤回。同输入生态比较四目标各 3 类、Node 6 项及两份独立重写通过。发布后两个 artifact 也已实际下载检查，注册表组两条命令均为退出码 0；竞品 `hrwqe/cf_ocean` 仍固定 0.1.4。

本轮保持获批的 NetCDF Classic 读写与处理方向，不扩充无关功能。发布归档中的文档冻结于上传时，后续交付事实以 GitHub main 的本文件为准，不将补录文档冒称上传归档的一部分；0.1.4 及更早不可变归档保持原样。

已在固定 `moonc 0.10.17+093cb8f9c` 与隔离的 `1.0.0-rc1+3c0520448` 上分别执行格式、全目标严格检查和接口生成；两者 JS/Wasm/Wasm GC 各 109 项通过，生成的接口文件逐字节相同。手写 Eq/Debug 避免不兼容的 derive 语法，没有关闭警告。JSON 仍拒绝重复键、保留原始数字文本并限制 32 层容器嵌套；新增 4 项边界回归。Windows Native 因缺少 C/MSVC 工具链未执行，不能据此算通过。

独立 SciPy 编码的 7 份浮点输入同时经过两个 SDK 后端，核对原始值、物理值、原因计数、统计与源字节不变。原审查中“浮点不能推导范围”的判断与 NUG 明文规则不符，因此保留有标准依据的行为，并增加显式 valid_range 对照；详见 [浮点复核](FLOAT-VALIDITY-REVIEW.md)。`compare-ecosystem.py` 的 `CF_VERSION = '0.1.4'` 固定的是对照包 cf_ocean，并非本项目版本。

0.1.5 下游模板新增浮点存储/CF 对照，本地源码归档的 JS/Wasm/Wasm GC 各 18 项实际通过；历史包仍执行各自适用的旧模板。Node 24.22.3 上宿主 25 项、浏览器 Chromium 15 项、两个后端三场景、64 次反例、12 次大文件边界、148 项外部对照、公开 CCSM 样本 28 项和许可负向 5 项均实际通过。生态同输入对照三个本地目标各 3 类、Node 6 项和两份 CDF-5 独立读回通过。源码归档测试不能冒充发布后的注册表测试。

CI 使用 `scripts/verify-host-evidence.py` 保留真实命令、版本、退出码与完整日志，失败时也上传 artifact；最新工具链有独立兼容作业，发行物仍由固定工具链构建。日志 open/write/flush/read/close 故障即使子进程返回 0 也使组失败；大输出写入失败后继续排空管道，读取失败会停止子进程，包含可选环境采集和浏览器清理路径，10 项负向/正常回归实际通过。运行时规模重新按既有脚本统计为 5,554 行，其中 MoonBit 5,041 行；新增显式 trait 实现是双编译器兼容需要，不将行数当作验收条件。

源码提交的本地编译 ZIP 校验 153 文件，实际提取运行两个 SDK 后端、CF 反例、HTML 版本和完整许可通过，SHA-256 `1d4d8357c99545aed2f6b1a1f6ecda4a8a0e0f09364841001e0588e4c28c9723`。它是本地编译归档，与上述 Mooncakes 源码 ZIP 不同，也没有冒称 GitHub Release 资产。发布后文档补录不改变 tag、已发布源码或运行时代码；最终 main 的本地 ZIP 另行重建。

## 0.1.4 修复复验（2026-12-05）

0.1.4 已实际发布，`moon publish`返回200 OK、退出码0。发布源提交为 [`5d0f7f5a287de459f827fd13ddbb3518b3ed553b`](https://github.com/zhangbowen2006/MoonCDF/commit/5d0f7f5a287de459f827fd13ddbb3518b3ed553b)，[普通推送CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/47511875887)和[发布后精确注册表CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/47512220859)均实际success。安装：`moon add zhangbowen2006/mooncdf@0.1.4`。

公开ZIP含63文件，SHA-256 `bddd035e045684bb00c0676e8507ae3c86470f03a3ade778d97a91be7d9b23fe`；发布后Linux CI实际直接下载，并核对注册表checksum、完整安装清单和当前运行时代码，版本未撤回。本机直接下载曾多次超时，保留为 `generated/maintenance-014/registry-network-incomplete.json`，没有将本机未完成报告改成通过；完整公开归档的通过证据来自上述独立Linux CI。Moon CLI安装后的本地17项/目标测试和原失败复验另行记录。

保留0.1.3的两项CF失败输入及合法对照，修复见 [CF范围说明](CF-VALIDITY.md)。原 `defects_test.mbt` 源码逐字节未改（SHA-256 `16781cdd5ebc1e417865eefd298cf1d50481789fa6b57b6bbece01567d995c72`），另建下游仅将依赖切换为0.1.4：JS/Wasm/Wasm GC均由原“两失败一通过”变为三项全通过。证据 `generated/maintenance-014/original-failure-retest.json`。

| 本轮实际检查 | 结果和证据 |
|---|---|
| 严格检查、105项MoonBit用例 | 本地JS/Wasm/Wasm GC各105通过；上述CI四目标各105通过，含Linux Native。新增22项覆盖两个原缺陷、byte例外、64位、浮点边界、标志及计数语义。 |
| 宿主、CLI及工作台版本 | Node23项通过；HTML版本由清单生成；实际提取ZIP也断言版本和新CF行为。 |
| 实际本地归档和公开包消费者 | 本地归档三个目标各17通过；Linux实际公开包四目标各17通过。历史版本消费者保留15项原用例，不向不可变旧包套用新增已知失败断言。 |
| 既有反例、边界、独立预期 | 64次反例、12次大文件、148项外部对照、公开CCSM28项、浏览器15项及许可负向5项均通过；本地完整日志 `generated/verification/20261205-185407.log`。 |
| 独立公开入口 | 从GitHub干净克隆5d0f7f5，严格检查、JS105、Node23和三场景两后端通过，结束时无源码改动。见 `generated/maintenance-014/fresh-source.json`。 |
| 真实编译发行物 | 源码提交5d0f7f5的实际本地ZIP校验144文件，两个SDK后端执行原CF反例、统计和极端幅值；检查HTML版本及完整NOTICE。后续文档补录的最终ZIP单独重建，不冒充Mooncakes源码包。 |
| 同输入生态比较 | 发布后CI的cf_ocean对照四目标各3类、Node6项和两份改写CDF5独立读回全部通过；本地注册表比较亦通过。 |

本轮关闭两项数值缺陷及页脚显示错误，保持Classic范围和资源上限。运行时代码按原统计口径为5,373行，其中MoonBit4,860行；新增测试、文档、构建脚本不计入该数量。后续文档补录提交不改变不可变0.1.4归档及运行时代码。获批正文逐句覆盖、Windows Native和全部CF仍按未验证范围处理。

本轮独立复核核对NUG/CF规则，并用不导入MoonCDF的IEEE位模式oracle检查Float32共23,570和Float64共48,658个有限样本的首步距离双倍边界；这是算法边界证据，不等于全部CF认证。Windows Native缺MSVC与Windows SDK，未执行；Linux Native在CI单独验证。原有历史测试计数不改写为新版本计数。

## 0.1.3 维护复验（2026-12-05）

本轮围绕 12 月 4 日自审发现补齐 core NOTICE、公开同输入比较及反例，不改变 NetCDF Classic 核心 API。0.1.2 原包保持不变。源码包与编译发行物分开核验，下面记录实际已完成的公开交付复验。

### 已完成的精确交付验证

2026-12-05 核实 GitHub 与 Mooncakes 均为 `zhangbowen2006` 后，推送源码提交 [`eec51619b6ad0f6dbe8e43911c77576d445ba2bc`](https://github.com/zhangbowen2006/MoonCDF/commit/eec51619b6ad0f6dbe8e43911c77576d445ba2bc)。该提交的 [GitHub CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/47484310065) 实际成功，包含 Linux Native。随后 `moon publish` 返回 `200 OK`、进程退出码 0，发布 [zhangbowen2006/mooncdf@0.1.3](https://mooncakes.io/docs/zhangbowen2006/mooncdf@0.1.3)。

公开源码归档有 61 个文件，直接下载、安装内容及注册表 checksum 核对一致，SHA-256 为 `da1c1f551cbe26bddc538a34b9245a3d00130f280202abf08e4ff93f135faa3f`，版本未撤回。发布后的文档补录提交不改变这个不可变归档；消费者脚本仍核对已发布版本与当前运行时代码，不能把补录后的全部源码说成原上传归档。

| 入口与版本 | 实际结果 | 可追溯证据 |
|---|---|---|
| 干净公开 GitHub 克隆，精确 `eec5161` | 格式、全部目标严格检查、JS 83项、SDK/CLI 20项、两后端三场景、实际许可检查通过；结束时工作树干净 | 本地 `generated/acceptance-013-public/`；上述公开 CI 完成四目标各83项 |
| 0.1.3 公开 Mooncakes，空白下游无本地覆盖 | Windows 的 JS/Wasm/Wasm GC **每目标15项通过**；下载与安装文件一致，核心许可齐全 | `generated/registry-consumer/report.json`；手动 [发布后CI入口](https://github.com/zhangbowen2006/MoonCDF/actions/workflows/ci.yml) 还包含 Linux Native 注册表复验 |
| `eec5161` 干净 SDK 的反例与边界 | 32类反例×两后端=64次通过；6类大文件×两后端=12次通过；64MiB合法、超限4B拒绝 | `generated/falsification/report.json`、`generated/large-files/report.json`；同样命令已在上述 CI 通过 |
| 0.1.3 注册表及同提交 SDK 的同输入对照 | cf_ocean 三类对照每本地目标通过；含公开CCSM样本的Node对照8项通过；两份CDF5改写由NetCDF-C独立读回 | `generated/ecosystem-comparison/registry-d8zn6a__/report.json`；可选网络样本不纳入确定性 CI |
| 源码以外的真实编译交付物 | SDK/Web含完整core NOTICE原字节；缺失/损坏/恢复材料5项通过；提取实际ZIP执行两个SDK后端并检查140文件 | `generated/license-gate-report.json`、`generated/dist/verification.json`；本地ZIP可因平台、换行与构建元数据不同于CI ZIP，不与Mooncakes源码包混淆 |

完整 Windows 验证命令为 `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/verify-local.ps1 -Browser -PublicSample`，本轮通过，日志 `generated/verification/20261205-132816.log`；包含三个目标各83项、SDK20项、外部对照148项、真实公开样本28项、浏览器15项。最终干净提交另重建并复跑64/12及实际ZIP，避免将未提交构建冒充最终源码证据。源码无已知阻断失败；获批申报全文逐句覆盖、当期具体截止和正式验收结论仍须按 [验收矩阵](ACCEPTANCE-MATRIX.md) 的未核实项区分。

新增公开入口：`node tests/falsification.mjs`（32类×两后端）、`python scripts/generate-large-file-tests.py` 后 `node --max-old-space-size=2048 tests/large-files.mjs`（6类×两后端）、`python scripts/test-license-gate.py`（完整/缺失/损坏/恢复材料共5项）。许可脚本同时检查SDK/Web中保留的实际原文字节；提取后的真实自包含ZIP也由 test-local-release.py 调用同一门禁。原缺失声明的失败样例和相邻合法样例分别验证。

`python scripts/test-package.py` 使用 tests/package-consumer.mbt 的15项公开API工作流，目标包括本机JS/Wasm/Wasm GC及Linux Native。`--registry` 不允许本地路径替代，并直接下载归档、核对注册表SHA/实际安装文件/许可/当前运行时源码。网络取证失败标记 incomplete，不冒用旧报告。

`python scripts/compare-ecosystem.py` 默认消费当前本地候选归档；发布后 `--registry` 安装精确版本。与cf_ocean的三类对照每目标分别运行；netcdfjs默认六项同输入比较，可选真实样本为八项，另有两份编辑CDF5由NetCDF-C独立重读。SDK的源码构建来源和Mooncakes消费者来源单独记录，不能把checkout-built SDK冒充注册表SDK发行物。[详细范围](ACCEPTANCE-MATRIX.md)。

以下为历史已发布版本及此前检查记录，不把旧版本结果自动当成0.1.3发布验证：

2026-12-02 验收自查复跑：严格静态检查、三个本地目标各 83 项、SDK/CLI 20 项、独立对照 148 项、公开样本 28 项、浏览器 15 项、本地归档消费者三个目标各 5 项均通过；另在全新工程从注册表消费 0.1.2，三个目标各 5 项再次通过。本地日志为 `generated/verification/20261202-132401.log`，注册表报告为 `generated/registry-consumer/report.json`。Linux Native 的实际执行证据仍来自下述 GitHub CI，不冒称本机 Windows 已运行 Native。

本轮先复现再修复 Windows PowerShell 5.1 验证脚本对 native stderr 的误判。按 README 的 `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/verify-local.ps1 -Browser -PublicSample` 实际执行完整通过；额外验证成功进程的 stderr 被接受、非零退出与缺失命令仍被拒绝。没有改动已发布的 MoonBit 核心或重发 0.1.2。当前 HEAD 重新 `moon package` 的文档可能与历史发布归档不同；正式发布 checksum 对应的原归档保存在注册表缓存，并另保留于 `generated/published/`。

日期：2026-12-01，版本 0.1.2；本地 Windows、Node 24.22.3，Moon CLI 0.1.20261021、moonc 0.10.17+093cb8f9c。另在 Ubuntu 24.04 GitHub Actions 实际完成运行，使用同一固定 MoonBit 工具链。Windows Native 未运行；Linux Native 已通过下述测试。

| 检查 | 命令 | 结果 |
|---|---|---|
| 严格静态检查 | `moon check --target all --deny-warn` | 通过 |
| MoonBit 单元与参考 fixture | 本地分别执行 `moon test --target js/wasm/wasm-gc --deny-warn`；Linux CI 执行 `moon test --target all --deny-warn` | 本地三个、CI 四个目标（含 Native），每个目标 83 项，无失败 |
| MoonBit 示例 | `moon run cmd/demo` | CDF-2 180 字节，valid=2、missing=1、物理均值 7.5 |
| SDK 与 CLI | `node --test tests/*.test.mjs` | 20 项通过，包含两个后端、精确整数、文本/标志、CSV 回灌、投影、分块统计、直方图和禁止覆盖 |
| 三场景 | `node examples/scenarios.mjs js`、`wasm-gc` | 两后端均通过 README 中三场景断言并写出实际文件 |
| 独立格式/数值对照 | `python scripts/verify-external.py` | 两后端共 148 项检查，无失败 |
| 公开 CCSM 样本 | `python scripts/verify-public-sample.py` | 两后端共 28 项检查，无失败；含明确的源数据元数据修正步骤，见下文 |
| 真实浏览器 | `python tests/browser.py`，另开 `node scripts/serve.mjs` | Chromium，15 项工作流检查通过，无页面异常或外部网络响应 |
| Mooncakes 源码归档 | `moon package`、`python scripts/test-package.py` | 新工作区通过实际 zip 引入，本地三个、Linux CI 四个目标（含 Native）各 5 项公共 API 测试；这是本地归档验证，注册表安装另行验证 |
| 已发布 Mooncakes 包 | `moon publish`、`python scripts/test-package.py --registry` | 发布返回 200 OK、进程退出码 0；全新工程从注册表下载 0.1.2，JS/Wasm/Wasm GC 各 5 项通过，无本地源码覆盖 |
| 运行时代码口径 | `python scripts/source-metrics.py` | generated/source-metrics.json；排除测试、生成代码、依赖、声明、脚本、示例、HTML/CSS、文档 |

开发参考环境实际为 NumPy 2.5.4、SciPy 1.18.1、netCDF4-python 1.7.5.1.post1、NetCDF-C 4.10.1、cftime 1.6.6.1、Playwright 1.60.0。Python 命令可使用 `generated/venv/Scripts/python.exe`；该本地隔离环境允许读取已装系统包。requirements-dev.txt 固定用于重建的版本。

## Mooncakes 发布证据

2026-12-01 核实 `moon whoami` 为 `zhangbowen2006`，发布 [zhangbowen2006/mooncdf@0.1.2](https://mooncakes.io/docs/zhangbowen2006/mooncdf@0.1.2)。发布源提交为 `04ee4a1581e52cdc00f2186a4b32dc2cabc60cd2`。归档含 57 个文件；注册表索引 checksum 与本地上传归档 SHA-256 均为 `5b06e67fe8e9d793b9d5beefd4a3d2b445e882bff42f624e47459cd0d42051f0`，版本未撤回。

`--registry` 在全新消费者中真实执行 `moon add zhangbowen2006/mooncdf@0.1.2`，不创建本地 source 成员，并拒绝祖先工作区覆盖。已下载的包保留 LICENSE、NOTICE 与依赖许可。五项公共 API 测试涵盖精确 UInt64、文本/CSV/直方图、年份零、Float32 填充碰撞及极值统计；三个目标分别通过。结果见 `generated/registry-consumer/report.json`；Windows Native 未执行。包仅含 MoonBit 库和示例，SDK/CLI/工作台从完整 GitHub 源码构建。

后续文档维护提交不覆盖已发布的 0.1.2 归档；发布版本与源提交以上述 checksum 和提交记录对应。

## 独立检查涵盖什么

`scripts/generate-reference-tests.py` 调用真正的 NetCDF-C 库生成 26 个自行设计的小文件：CDF-1/2/5，全部存储类型、混合记录、单窄类型记录、空记录及 Unicode 名称。保存哈希、版本和独立期望值；MoonBit golden fixture 从这些字节生成，不计入运行时代码。

`verify-external.py` 执行独立文件读取，并将 MoonBit 重写结果交由 NetCDF-C 重读；CDF-1/2 另用 SciPy。原始整数按十进制字符串比较，浮点读取精确比较，64 位编号不转 Double。SciPy 的旧名称解码为 Latin-1，验证器只对已知 UTF-8 名称恢复编码，不改变数值期望。

另有实际文件追加、共享维度裁剪、拼接、mask/scale、逆向打包、六类日历与 cftime 对照；用 NetCDF-C 生成 120 万值文件，确认整数组读取按预算失败，而分块统计和直方图与 NumPy 一致。500 次确定性截断/变异请求验证正常结束；可被合法解析的变异不被错误地要求全部拒绝。

这些是有独立实现参与的差分测试，输入主要为自写合成文件，不称为整个 NetCDF 标准的完整一致性套件，也不冒称公开行业基准。

## 公开真实样本

来源：[Unidata 官方样本索引](https://archive.unidata.ucar.edu/software/netcdf/examples/files.html) 中 CCSM 模型的一时刻降水、气温与风场文件。

- 文件 2,767,916 字节，CDF-1，12 个变量。
- SHA-256：`2c2047ee329654f3bebf0a4b0d99eada50f1183728a3c7c129b0bc50d404511b`。
- 比对 12 个变量的有界切片，时间解释、变量投影和区域写出；不声称对整个文件每个元素穷举验证。
- 实际修复两个兼容问题：`days since 0000-1-1` 理想化日历原点，以及历史 NC_CHAR 属性末尾的 NUL。原始属性字节仍保留。
- 源文件 `tas:coordinates="height"` 指向不存在的变量。默认投影明确拒绝。测试在内存副本中**显式移除这一悬空引用**，然后验证坐标/边界变量依赖保留和区域结果。下载的原文件及哈希不变，不把副本处理说成源文件本身完全符合 CF。
- 原样本未核实再分发许可，未提交源码或包含于交付归档。脚本可从官方重新下载并核对固定哈希；下载不作为确定性 CI 门禁。

## 完整重跑

先准备参考输入：

```powershell
python -m venv generated/venv
generated/venv/Scripts/python.exe -m pip install -r requirements-dev.txt
generated/venv/Scripts/python.exe scripts/generate-reference-tests.py
moon fmt
node scripts/build.mjs
```

另一个终端运行 `node scripts/serve.mjs`。随后：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/verify-local.ps1 -Browser -PublicSample
```

脚本逐命令记录实际输出并在失败时停止。结果 JSON 位于 generated/external、public-sample、browser、package-consumer；日志位于 generated/verification。

首次公开源码 CI：[verify / 46622038919](https://github.com/zhangbowen2006/MoonCDF/actions/runs/46622038919)，对应提交 `c172ef68e55b354c8806ddff4843cbd09213e31d`，实际结论 success。严格检查、四目标各 83 项、SDK/CLI 20 项、三场景、独立格式/数值对照 148 项、四目标消费者各 5 项及 Chromium 工作流 15 项全部通过。公开 CCSM 下载仍只在本地验证，不在 CI 门禁中。后续提交的即时状态以仓库 Actions 页面为准。

本轮回归：SDK 的 NaN、Infinity、数组空洞及 undefined 不再隐式变成缺失值；Float32 元数据按存储精度校验；空字符数组不能绕过数值扫描类型检查。浏览器通过控制 File.arrayBuffer 完成时机，验证取消后迟到读取不能替换恢复的数据。对应问题已先复现，再修复验证。

0.1.2 新增八组数值对照：极小/极大幅值、Double 极值、大偏置小离散度、常量、缺失、零和非对称样本。以 Decimal.from_float 构造实际 Float64 输入，800 位精度计算总体标准差，同时检查整数组、按轴聚合和多个分块大小。相对误差阈值为 5e-14；这些检查不等于对所有浮点输入的精度保证。另先复现再修复零轴形状及两个 CSV 容量边界问题。

最终只读双代理审查后，修复空数组恒等归约对不可达权重的多余容量检查；回归覆盖六种操作、两种 keep_dimensions 和不同零轴位置。浏览器测试先等待 HTTP 服务就绪，避免 CI 启动竞争；修补后三目标各 83 项及浏览器 15 项已重新通过。
