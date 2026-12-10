# 浮点存储与CF有效范围的独立复核

复核日期：2026-12-10。0.1.5保留已声明的NUG/CF范围解释，不采用“Real一律不推导范围”的建议，也不把修改断言作为正确性依据。

## 规范与行为

[NUG属性约定](https://docs.unidata.ucar.edu/netcdf-c/current/attribute_conventions.html)明确说明：没有任何显式valid属性时，从显式或默认填充值定义有效范围；并分别说明整数间隔1、浮点间隔为最低可表示差的两倍。[CF1.12 §2.5.1](https://cfconventions.org/Data/cf-conventions/cf-conventions-1.12/cf-conventions.html#missing-data)引用这项缺省范围约定。因此“规范只把等于fill视为缺失，从未规定浮点范围”的报告归因不成立。

该约定解释物理有效值，不改变CDF二进制文件中可表示的原始值。原始读取仍返回全部存储值；显式声明有效范围时，按声明解释。库没有声称所有合法CDF文件都会满足所有CF约定。

## 同字节输入的对照

输入由SciPy独立编码成CDF-2，不使用MoonCDF写入器。向量及SHA见 `tests/fixtures/float-validity.json`；`python scripts/verify-float-fixtures.py`重新独立编码并核对字节，不能自动更新预期。JS/Wasm GC均实际执行了原始、物理、统计、扫描、原字节及重读对照。

| 原始存储及元数据 | 缺省CF物理输出 | 显式声明完整有限范围后的输出 |
|---|---|---|
| Float32 `[1,3e38]`，无fill和valid属性 | `[1,None]`，outside=1 | `[1,3.0000000054977558e38]`，outside=0 |
| Float32 `[3.4e38]`，fill=1e30 | `[None]`，outside=1 | `[3.3999999521443642e38]`，outside=0 |
| Float64 `[0]`，fill=最小正次正规数 | `[None]`，outside=1 | `[0]`，outside=0 |

两列的原始读取值始终一致，文件字节保持不变。最后一例推导上界为负不代表所有可表示值的区间为空：负数仍可能在有效侧；0位于推导上界外。若业务要求0有效，应明确声明有效范围，而不能同时要求按缺省推导忽略该边界。

## 如何区分原因

历史0.1.5的 `PhysicalData.missing`统计填充/缺失标记，SDK `summary.missing`则为最终空值总数。0.1.6修复这个同名歧义：两者missing均为总排除，旧标记计数改由marked_missing提供；outside_valid_range和nonfinite分别为范围外和其他非有限数，三个原因互斥相加等于missing。[完整迁移说明](NUMERIC-SEMANTICS.md)。独立向量 `[1,3e38,默认fill,+Infinity]`在Float32下返回一个有效值、一个范围外值、一个填充值和一个其他非有限值，各原因可核对，原始值均可重读。

公开复验：`node --test tests/float-validity.test.mjs`。7个独立输入含三组范围对照及一组原因计数，测试不会把“所有浮点数返回None”作为通过条件。0.1.5的包消费者另从公共MoonBit入口验证原始值、缺省物理范围及显式范围对照。

## 这轮实际修复的交付问题

- 固定与当前工具链严格检查兼容，不关闭警告或回退安全限制。
- CI可下载原始命令、环境版本、退出码、宿主和浏览器日志，失败也保留材料。
- 当前源码包文档明确0.1.5及冻结语义，后续发布事实追加到main；历史记录不抹去。
- 版本tag定位实际发布源提交，旧包和既有tag不覆盖。

`scripts/compare-ecosystem.py`中的 `CF_VERSION='0.1.4'`是 `hrwqe/cf_ocean` 的锁定版本。MoonCDF自身版本由moon.mod读取，不能把竞品常量改为0.1.5冒充验证了另一版本。
