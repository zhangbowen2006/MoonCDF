# 0.1.6 数值统计与排除原因

## 已复现的问题

在没有本地覆盖的公开0.1.5下游运行 `tests/numeric-original-cases.mbt`，4项全部失败：`[1e16,1,-1e16]`的mean为0而不是1/3、sum为0而不是1、直接汇总NaN抛错、同变量physical.missing=0而scan.missing=1。原用例SHA-256为 `4bebe0b1d27b521a38f90298ac53d380994561463a460062135bf8d73f6f8bda`；新版本消费者原样重跑，不改正确预期。

## 和与均值

普通Kahan/Neumaier仍可能在强取消时失去小残差；按最大幅值缩放又可能让 `[1e308,1e-308,-1e308]` 的中间项下溢。0.1.6将每个有限Float64按IEEE位模式表示为2^-1074的整数倍，正负分别存入72个base-2^30整数limb，最后相减。2160bit足以覆盖Int32最大计数的有限Float64之和，实际数组/文件预算更小。

mean先对整数和除以有效计数，保留余数，再以最高53位、round/sticky位和余数按nearest/ties-to-even构造Float64。sum的最终结果不可表示时抛Unsupported；mean不会因可表示观测的中间和溢出而报错。没有先把sum舍入后再除。分块统计持有一个定长累加器；分组归约使用输入索引链，并复用单个累加器，不为每个输出分配72个limb。

这描述的是有限Float64输入的和/均值，不等于十进制文本的任意精度，也不使标准差成为精确有理数算法。标准差保留原来的缩放中心矩路径。精确零的统计结果为+0；负的非零有理数下溢可以是-0，SDK传输保留原始-0。

独立预期来自Python标准库 `Fraction.from_float`，不是复用MoonCDF算法。`python scripts/verify-numeric-oracle.py`只读重算核对 `tests/fixtures/numeric-oracle.json` 的256组输入与sum/mean位模式；只有显式 `--write`才生成文件。两后端Node测试通过公开encode/raw/stats/scan/reduce入口逐位核对，25组最终sum溢出必须报错，不能改成null或成功。

## 计数及兼容迁移

对NumericSummary和PhysicalData统一：

| 字段 | 0.1.6含义 |
|---|---|
| count | 有限有效观测数（NumericSummary） |
| missing | 全部排除数 |
| marked_missing | 显式None，或CF fill/missing_value标记 |
| nonfinite | 未被声明为缺失标记的NaN/Infinity |
| outside_valid_range | 有限但位于有效范围外的值 |

三个原因互斥，相加等于missing。NaN若被明确声明为填充值，优先计marked_missing，不再重复计nonfinite。0.1.5的PhysicalData.missing只表示标记数；依赖旧含义的代码请改读marked_missing。SDK既有summary.missing总数含义保持，增加三个原因字段。

直接 `summarize([Some(1),None,Some(NaN),Some(+Inf),Some(-Inf)])` 返回count1/missing4/marked1/nonfinite3。读文件 `[1,NaN,+Inf,-Inf,-999,20]`，fill=-999、显式范围[0,10]，应为count1/missing5/marked1/nonfinite3/outside1，整段、所有tile尺寸及SDK read/stats/scan一致。

请用 `physical.summarize()` 汇总物理结果；只传physical.values会丢弃原因元数据，None只能当作显式缺失。物理结果数组若被调用者改成与计数不符或包含非有限Some，新方法报Invalid，避免以陈旧计数出具结果。直接数组归约和直方图仍要求有限Some或显式None；文件入口先按CF过滤。对用户输入的物理写入、JSON NaN/Infinity、缩放溢出与超2^53整数转换，已有拒绝规则不变。

## CF约定与交付

0.1.6不修改inferred_bounds。缺省有效范围仍按NUG解释，合法存储值与CF有效值分开；原始读取保留所有值，显式valid_*可声明完整有效域。许可与依赖不变，未复制其他项目的求和实现。精确发布提交、tag、注册表归档和跨平台日志以 [VALIDATION.md](VALIDATION.md) 为准。
