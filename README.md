# MoonCDF

MoonBit 实现的 NetCDF Classic 科学数组文件库，提供 CDF-1、CDF-2、CDF-5 读写、区域切片、记录追加和 CF 数值解释。面向在 MoonBit、Node 或浏览器中处理气象网格、测站记录与科研数组的开发者。

缺省有效范围按 NUG 从填充值推导；若业务要求该范围之外的存储值有效，请明确声明相应 `valid_*` 属性，或使用原始读取。

已有 `cf_ocean@0.1.4` 和 `netcdfjs@4.0.0` 能完成一批 Classic 读取任务，这部分能力与本项目重合。本项目的已验证区别是 MoonBit 原生 CDF-5 精确整数模型及保类型编辑写回工作流，支持在 MoonBit、Node 与浏览器中复用。版本化同输入对照见 [比较说明](docs/ECOSYSTEM-COMPARISON.md)，不宣称生态唯一或比成熟 C/Wasm 库更全面。

本仓库版本为 **0.1.7**。安装命令见下文。公开包校验值、对应提交及跨平台测试见验证记录。十二月报名初审已通过，最终验收由组委会评估。[GitHub 仓库](https://github.com/zhangbowen2006/MoonCDF) · [Mooncakes 0.1.7](https://mooncakes.io/docs/zhangbowen2006/mooncdf@0.1.7) · [验证记录](docs/VALIDATION.md)

源码包内文档随发布提交冻结；包版本以 `moon.mod` 为准。后续发布状态和验收证据追加在 [main 的验证记录](https://github.com/zhangbowen2006/MoonCDF/blob/main/docs/VALIDATION.md)，不能把历史记录中的旧版本号当成当前包版本。

## 5 分钟验收

在空目录中创建一个下游工程，从 Mooncakes 安装 0.1.7，再直接运行包内的示例。需要 MoonBit 工具链和网络。

```sh
moon new mooncdf-review --user reviewer
cd mooncdf-review
moon add zhangbowen2006/mooncdf@0.1.7
moon run .mooncakes/zhangbowen2006/mooncdf/cmd/demo --target wasm-gc --deny-warn
```

示例写出并重读一份 CDF-2 文件。三个样本中有一个填充值，另外两个应用缩放后，均值为 7.5。程序输出如下。

```text
CDF-2 bytes=180, valid=2, missing=1
physical mean=7.5
```

如需核对源码，在 [v0.1.7 仓库快照](https://github.com/zhangbowen2006/MoonCDF/tree/v0.1.7) 的根目录运行 `moon test --target wasm-gc --deny-warn`。预期为 `Total tests: 122, passed: 122, failed: 0.`。跨平台及公开包的完整日志见 [Linux CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48719037885) 和 [Windows CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48719043886)。

## 安装 MoonBit 库

在使用该库的另一个 MoonBit 工程中执行：

```powershell
moon add zhangbowen2006/mooncdf@0.1.7
```

在消费者的 `moon.pkg` 中添加测试依赖：

```moonbit
import { "zhangbowen2006/mooncdf" @cdf } for "test"
```

新建 `consumer_test.mbt`，运行 `moon test --target js --deny-warn`：

```moonbit
test "mean excludes missing values" {
  let summary = @cdf.summarize([Some(1.0), None, Some(3.0)])
  assert_eq(summary.mean, Some(2.0))
}
```

Mooncakes 包提供 MoonBit 库和 `cmd/demo` 示例。JS SDK、CLI 与浏览器工作台需从上述 GitHub 仓库获取完整源码，再按下节构建。

## 运行

开发环境：MoonBit CLI `0.1.20261021` / moonc `0.10.17+093cb8f9c`、Node `24`。运行核心和工作台无需 Python 或 NetCDF-C；Python 只用于独立验证。

可复验的固定工具链安装方式（Linux/macOS）：

```sh
curl -fsSL https://cli.moonbitlang.com/install/unix.sh -o /tmp/install-mooncdf.sh
bash /tmp/install-mooncdf.sh '0.10.17+093cb8f9c'
moon version --all
```

Windows 的[官方安装脚本](https://cli.moonbitlang.com/install/powershell.ps1)使用 `MOONBIT_INSTALL_VERSION` 指定版本：

```powershell
New-Item -ItemType Directory -Force generated | Out-Null
Invoke-WebRequest https://cli.moonbitlang.com/install/powershell.ps1 -OutFile generated/install-mooncdf.ps1
powershell -NoProfile -ExecutionPolicy Bypass -Command '$env:MOONBIT_INSTALL_VERSION="0.10.17+093cb8f9c"; & ./generated/install-mooncdf.ps1'
moon version --all
```

固定与当前版工具链分别验证，不关闭警告；各版本实际门禁、工具链号和原始输出见 [验证记录](docs/VALIDATION.md)。SDK正式构建使用上面的固定工具链，与随附core许可声明一致。

```powershell
cd D:\CodexProjects\MoonCDF
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm --deny-warn
moon test --target wasm-gc --deny-warn
moon run cmd/demo
node scripts/build.mjs
node --test tests/*.test.mjs
node examples/scenarios.mjs js
node examples/scenarios.mjs wasm-gc
node scripts/serve.mjs
```

最后一条启动 [本地工作台](http://127.0.0.1:8787)，打开 `generated/examples/js/climate.nc` 即可使用。Worker 执行数值、固定宽度文本、质量标志和日历时间视图；可下载区域文件、当前 CSV、原始 CSV，回灌原始 CSV，保留变量与坐标，分块统计。文件不会上传。

`moon run cmd/demo` 输出 `valid=2, missing=1` 与 `physical mean=7.5`。调用方式见 [MoonBit 示例](cmd/demo/main.mbt)、[公共 API](pkg.generated.mbti) 和 [JS/TS 声明](https://github.com/zhangbowen2006/MoonCDF/blob/main/sdk/client.d.mts)。Mooncakes 源码包仅含 MoonBit 库与示例；SDK/工作台从完整工程构建。

## 已实现

| 范围 | 行为 |
|---|---|
| Classic 编解码 | 三种格式、11 种存储类型、标量、具名维度、全局/变量属性、Unicode NFC 名称、大端编码、四字节对齐 |
| 记录布局 | 单个无限制维度、多变量交错记录、单窄类型记录变量的无填充特例、空记录、流式记录数推断 |
| 数据访问 | 任意秩 `start/count/stride` 切片、转置、升/降序坐标范围、按共享维度裁剪相关变量 |
| 文件编辑 | 缺省填充、区域替换、追加、严格模式拼接、格式转换、属性编辑、新增/替换变量、带依赖的变量投影 |
| CF 数值 | `_FillValue`、`missing_value`、存储域有效范围、`_Unsigned`、scale/offset 与逆向打包；拒绝静默丢失整数精度 |
| 科学解释 | 六类日历及别名、1582 年切换、时区、理想化日历年份 0、固定字节宽度 UTF-8/Latin-1 文本、精确 64 位枚举与位掩码标志 |
| 数组与扫描 | 任意轴 mean/min/max/sum/count/stddev、可取消分块遍历、整变量分块统计、显式边界直方图 |
| CSV | 长表原始值导出、引号/换行解析、精确整数与非有限数、坐标顺序验证、CSV 编辑后回灌新文件 |
| 宿主 | JS/Wasm GC SDK、TS 声明、CLI、本地浏览器工作台 |

格式和算法属于既有标准。[同输入对照](docs/ECOSYSTEM-COMPARISON.md)明确记录与 `hrwqe/cf_ocean@0.1.4`、`netcdfjs@4.0.0` 的重合和已验证差异；浏览器读写也已有 NetCDF-C/Wasm 方案。本项目的独立贡献是 MoonBit 类型化 Classic 库中的 CDF-5 精确整数和保类型编辑工作流，不能仅以“MoonBit 重写”解释。来源与调查修正见 [选题调查](docs/RESEARCH.md)。

“流式记录数推断”仅指识别 CDF 文件中的流式记录数标记并在完整文件上推断记录数量；输入文件仍整体驻内存，并未承诺内存流式 I/O。

0.1.4 修正 [CF 有效范围解释](docs/CF-VALIDITY.md)：互斥范围属性报错；未指定范围时从填充值推导存储域有效范围，物理读取、扫描、统计、逆向打包与整数标志一致。signed/unsigned byte 无显式 `_FillValue` 时全部位模式均可表示数据；写入 byte 物理缺失值须声明 `_FillValue`。浮点推导采用朝有效侧首个相邻存储值距离的两倍；非有限填充值不推导有限边界。

浮点可被CDF存储不等于它在缺省CF范围内有效。要保留全部存储值，可使用原始读取；已知完整有效域时，应在文件中明确声明相应 `valid_min` / `valid_max` / `valid_range`。`outside_valid_range`、`nonfinite`和显式缺失标记的计数语义见[报告输入的对照](docs/FLOAT-VALIDITY-REVIEW.md)。

0.1.7 先在存储域比较显式 `valid_*`，因此可排除范围外的宽整数，再转换剩余值。通过筛选且超出 Float64 精确转换范围的整数仍会报错。

0.1.6 修复取消误差：`summarize`、分块均值和任意轴 sum/mean 先准确累加有限 Float64 的整数位模式，再对和或商作一次舍入，覆盖 `[1e16,1,-1e16]` 等输入。`missing` 现统一表示总排除数，等于 `marked_missing + nonfinite + outside_valid_range`；旧 `PhysicalData.missing` 的标记计数改由 `marked_missing` 取得。对物理结果请用 `physical.summarize()` 保留原因，SDK read/stats/scan 已统一；裸 `summarize(physical.values)` 无法从 None 恢复原因。标准差仍使用缩放中心矩算法。详见 [数值语义及迁移](docs/NUMERIC-SEMANTICS.md)。

`histogram_values` 和 `reduce_physical` 的裸数组输入须为有限的 `Some(value)` 或显式 `None`；未过滤的 `Some(NaN/Infinity)` 会报错。`physical.values` 已完成过滤，但单独传值会丢失排除原因；请优先用 `physical.summarize()` 或文件统计入口。

## 三个完整场景

运行 `node examples/scenarios.mjs js` 或 `wasm-gc`，生成五个可独立重读的 `.nc` 文件及 `report.json`。示例输入为自写合成数据，不冒充真实观测。

| 使用者与问题 | 输入和操作 | 已验证输出 |
|---|---|---|
| 气象工具开发者读取区域温度 | 整数压缩 `time × latitude × longitude` 网格，坐标选区，读取起点 `[0,1,1]`、数量 `[1,2,2]`，处理缺失与缩放 | 形状 `[1,2,2]`，值 `[null,46,49,50]`，有效值 3；时间 `2026-12-01T06:00:00.000000`；`region.nc` 保留坐标 |
| 监测系统开发者追加测站记录 | CDF-5，超出 JS 安全整数的编号；追加 time/quality，省略 temperature | 记录 2→3；新温度 `[-999,-999]`；编号 `9007199254740993`、`18446744073709551615` 精确保留 |
| 科研工具开发者编辑和导出 | 区域替换物理值、转 CDF-5、沿 time/latitude 求均值 | 值 `[42.5,null,44,45]`；形状 `[2]`；均值 `[43.25,45]`、有效计数 `[2,1]`；原文件不变 |

```powershell
node generated/sdk/cli.mjs inspect generated/examples/js/climate.nc
node generated/sdk/cli.mjs read generated/examples/js/region.nc temperature --physical
node generated/sdk/cli.mjs scan generated/examples/js/climate.nc temperature
node generated/sdk/cli.mjs csv generated/examples/js/region.nc temperature generated/temperature.csv
node generated/sdk/cli.mjs --help
```

CLI 排他创建输出，目标存在则失败；重复运行导出请更换文件名。原始 CSV 的 `axis_*` 为原文件索引；物理值 CSV 空字段为缺失。回灌只接受原始值格式。

## 验证与限制

真实命令、独立库版本和结果见 [验证记录](docs/VALIDATION.md)。测试含 NetCDF-C 生成的 26 个输入、双向写出、SciPy/NumPy/cftime 对照、真实浏览器及公开 CCSM 气候模型文件。公开样本记录来源及哈希，不随源码分发。

[验收矩阵](docs/ACCEPTANCE-MATRIX.md)按每项承诺列出输入、反例、失败条件和公开命令，明确源码、注册表包、自包含 ZIP 与未验证项。

更严格的后缀/状态反例、大文件边界及实际发行物许可可独立重跑：

```powershell
node tests/falsification.mjs
python scripts/generate-large-file-tests.py
node --max-old-space-size=2048 tests/large-files.mjs
python scripts/verify-distribution-licenses.py
python scripts/test-license-gate.py
python scripts/test-package.py --registry --version 0.1.7
```

大文件为 NetCDF-C 生成的独立合成输入，覆盖 20 MiB 级、精确 64 MiB、超限 4 字节及跨块与末尾读值。上面的注册表命令从空白下游安装指定的 0.1.7。验证 `main` 上的候选源码归档时，先运行 `moon package`，再执行 `python scripts/test-package.py`。固定工具链的 core NOTICE 随源码、SDK、工作台及自包含 ZIP 保留，并按 SHA-256 验证。

0.1.7 在 Windows Server 2025 / MSVC CI 的两套工具链下通过 Native 默认与 Release 各 122 项，注册表公开包的四目标各 26 项。在具备 Visual Studio C++ 工具、Windows SDK 和 PowerShell 7 的 Windows 环境，可运行 `pwsh -NoProfile -File scripts/verify-windows-native.ps1 -Registry` 复验。[Windows CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48719043886) · [验证记录](docs/VALIDATION.md)

- 单文件 64 MiB；秩 16；名称最多 256 个 UTF-8 字节；头部条目总数 4,096、属性值合计 1,000,000。
- 单次结果及完整重写的变量值合计最多 1,000,000。分块扫描可超过此值，但仍受文件大小和 65,536 个分块限制。文件本身仍整体驻内存。
- 工作台输入 8 MiB、预览 100,000 值。CSV 16 MiB、最多 100,000 数据行，另有限定总单元格数与字段长度。
- 原始 64 位整数精确，JSON 用十进制字符串；转物理值时，超过 Float64 精确整数范围会报错。
- 未实现 NetCDF-4/HDF5、压缩、多个无限制维度、超预算大文件、并行 I/O、投影换算或全部 CF 约定。时间不支持闰秒、负年份、自定义日历。
- 变量投影支持常见 CF 引用，拒绝悬空引用及未支持的扩展 grid_mapping。应用私有属性引用需显式选择。
- Windows Native已在上述Windows CI验证；本机未安装MSVC，不能把CI实测冒称这台电脑已配置完成。Linux Native及精确工具链、CI和目标计数见 [验证记录](docs/VALIDATION.md)。测试结果不能保证验收通过。

## 来源与许可

Apache-2.0。依据 [NetCDF 规范](https://docs.unidata.ucar.edu/nug/current/file_format_specifications.html)、[CDF-5 规范](https://parallel-netcdf.github.io/doc/c-reference/pnetcdf-c/CDF_002d5-file-format-specification.html)、[CF 1.12](https://cfconventions.org/Data/cf-conventions/cf-conventions-1.12/cf-conventions.html) 独立编写，有 AI 辅助。未移植 NetCDF-C、SciPy、netcdfjs 的实现。Unicode NFC 使用 `moonbit-community/normalization@0.5.2` 及传递依赖 `ucd@0.5.2`。

[NOTICE](NOTICE) · [依赖许可](docs/licenses/DEPENDENCIES.txt) · [来源与旧项目关系](docs/PROVENANCE.md) · [赛事状态](https://github.com/zhangbowen2006/MoonCDF/blob/main/docs/CONTEST-STATUS.md)

0.1.2 维护说明：物理缺失值须显式使用 `null`；SDK 拒绝 NaN/Infinity 数字、数组空洞和 undefined 元素。原始非有限浮点按接口用字符串 `"NaN"`、`"Infinity"`、`"-Infinity"` 表示。Float32 属性先归一为磁盘精度。运行中可取消任务，旧任务的迟到结果不会覆盖当前文件。详见 [维护记录](CHANGELOG.md)。

本轮维护还补充中心化缩放标准差、空数组形状处理和 CSV 往返容量检查。CSV 总单元格上限为 1,000,000（含表头），与 100,000 数据行及 16 MiB UTF-8 字节上限同时适用。数值结果仍受 Float64 舍入限制。
