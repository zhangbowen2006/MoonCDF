# CF 有效范围及填充值

0.1.4 修复物理数值及整数标志解释中的缺省范围和互斥属性问题。原始CDF读写与精确原始整数值不因此变成CF验证入口；CF解释发生在物理读取、扫描、统计、打包及标志接口。

依据：[CF 1.12 §2.5.1](https://cfconventions.org/Data/cf-conventions/cf-conventions-1.12/cf-conventions.html#missing-data)、[NUG属性约定](https://docs.unidata.ucar.edu/netcdf-c/current/attribute_conventions.html)。signed/unsigned byte的无缺省缺失标记例外另见 [Unidata已知问题说明](https://docs.unidata.ucar.edu/netcdf-c/4.9.0/known_problems.html#ncdump_ubyte_fill)。不是全部CF一致性认证。

## 解释顺序

1. 属性按实际存储类型和精度规范化；拒绝不符类型、数量或存储范围的相关元数据。
2. `valid_range` 不得与 `valid_min` 或 `valid_max` 共存。仅有一种显式单边范围时，保留另一侧无界，不额外推导。

   0.1.7 在存储域精确比较显式范围和观测。以 `UInt64 [42, 2^63, 99]`、`valid_range=[0,100]` 为例，0.1.6 提前报 `Unsupported`，0.1.7 返回物理值 `[42,None,99]`，范围外计数为 1。`2^63` 通过范围筛选时仍拒绝物理转换，可从原始入口读取精确值。
3. 若三种显式范围均不存在，signed/unsigned byte且无显式 `_FillValue` 时全部位模式有效，不设默认缺失标记或隐含范围。`missing_value`仍可显式标记缺失。
4. 其余类型从显式或类型默认填充值推导范围。`_Unsigned`先重解释原值和填充值，再决定有效边界，仍在存储域校验，之后才应用缩放与偏移。
5. 整数填充值大于零时取最大有效值 `fill-1`，其余取最小有效值 `fill+1`。界限以精确有符号/无符号整数比较，不先转换为Double；有效但超出Float64精确整数范围的值仍按原约定拒绝物理转换。
6. 浮点采用存储类型朝有效侧首个相邻可表示值的距离 `d`，再取 `fill-2*d`（正fill）或 `fill+2*d`（非正fill）。Float32使用其自身存储精度；正负零使用该类型最小次正规数作 `d`。这是对NUG“两倍最低位间距”的明确离散约定；跨二进制幂边界也使用同一个首步距离，不使用任意固定epsilon。极端值先算距离再加减，避免先乘fill导致溢出。
7. NaN/Infinity填充值没有有限的可推导边界；本项目保留这些标记，其他非有限观测也在缩放前排除。0.1.6明确填充标记计入marked_missing，其余非有限数计入nonfinite，不把Infinity误计为outside_valid_range；missing统一为三类原因的总数。历史0.1.5的PhysicalData.missing原为标记数，迁移见[数值语义](NUMERIC-SEMANTICS.md)。

物理打包使用同一个模型。无显式 `_FillValue` 的byte不能编码None：默认字节可能是真实数据，接口因此报Invalid。原始值写入仍可使用所有位模式；若需缺失写入，应明确声明填充值。整数标志接口也执行同样的范围及byte例外，保持64位位掩码精度。

## 原失败和合法对照

| 输入 | 0.1.3 | 0.1.4预期 |
|---|---|---|
| Int16 `[50]`，range `[0,100]`且max10 | 静默忽略max，成功50 | CF解释报Invalid；原始读取仍为50 |
| Int16 `[-1000,-999,-998]`，fill -999，无范围 | 物理均值-999 | 物理值 `[None,None,-998]`，均值-998 |
| 同上，显式range `[-1000,-998]` | 显式范围解释 | `[-1000,None,-998]`，不额外推导 |
| byte默认-127或255，未声明fill | 被误认为缺失 | 位模式正常保留；显式fill仍能表示缺失 |
| 默认Int64/UInt64填充值附近的无效大整数 | 可能先触发Double转换限制 | 精确判为outside或missing；有效超精度值仍Unsupported |

复验：`moon test --target js --deny-warn`、`node --test tests/cf-validity.test.mjs`、`python scripts/test-package.py`。22条独立MoonBit用例含浮点位模式、±0、非有限数、byte全256位模式、读取/扫描/打包/标志一致性；宿主回归同时复查失败后的源字节及原始业务读取。消费者新增两项保存原失败断言和合法对照。

极端幅值统计fixture现显式声明全有限存储范围，使其测试数学稳定性的意图不与缺省fill范围相冲突；原独立800位Decimal预期和容差未改。旧0.1.3失败归档及历史记录不覆盖。
