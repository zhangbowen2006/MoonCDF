# 十二月选题调查

**2026-12-05 更正：初次检索不完整，漏掉了已发布的 `hrwqe/cf_ocean@0.1.4`。此前“未找到 NetCDF 核心库”的观察不能用作生态空缺或独立性的证据，相关判断在此撤回。**本期继续做独立的 Classic 类型化库，依据是同输入可复验的 CDF-5 精确类型与保类型编辑任务，而非包名、语言重写或“生态首个”。详见 [版本化同输入对照](ECOSYSTEM-COMPARISON.md)。

核对时间为 2026-12-01。官网仍显示十一月赛季，十二月的具体截止日期和表单状态需要官方通知确认。工程先按现行的 MoonBit 主要实现、公开开发记录、运行示例、必要测试和许可要求准备。[官网](https://moonbitlang.github.io/Hackathon2026/)

2026-12-02 补充：官网已更新十二月赛。以上是选题当时的记录，当前规则、报名状态和待确认事项以 CONTEST-STATUS.md 的最新核对为准。

| 候选方向 | 使用价值与成熟参考 | MoonBit 调查结果 | 判断 |
|---|---|---|---|
| 日历重复规则 | 日历、排班和提醒系统需要按 RFC 5545 展开重复事件。成熟参考为 rrule.js 和 libical。 | 已有 `cjkzD/rrule_lab`、`lxz123411/moonrrule`、`justinwongcn/moon-ical`。 | 已有明确核心实现，放弃重新申报同类项目。 |
| LAS 点云文件 | GIS 和激光扫描工具需要点属性、波形、坐标与元数据读写。成熟参考为 laspy 和 PDAL。 | 已有 `wrMamba/moonlas`，公开仓库说明列出 LAS 1.2/1.4 点读写、元数据过滤及高程网格。 | 已有明确核心实现，放弃重新申报同类项目。 |
| NetCDF Classic 科学数组文件库 | 气象网格、监测记录和科学数组工具需要具名维度、类型保持、跨平台读写及局部切片。成熟参考为 NetCDF-C、SciPy 和 netcdfjs。 | 初次检索漏掉 `hrwqe/cf_ocean@0.1.4`，其 CDF-1/2、CF、记录和切片能力现已核实，存在明确重合。 | 保留 CDF-1/2/5 范围，按 CDF-5 精确整数及保类型编辑工作流说明差异；不以检索无结果证明创新。 |

## 参考与访问状态

- [cf_ocean 0.1.4](https://mooncakes.io/docs/hrwqe/cf_ocean@0.1.4/src/binary)，Apache-2.0，[锁定源码](https://github.com/hrwqe/moonbit-cf-ocean/tree/6a6004bd1b4bfb8204fa34cb8db3a80d488c1ab9)。本轮读取实际发布包 API、解析/写出/CF 实现，并在相同后端输入同一批 NetCDF-C 字节；不能笼统说它没有记录或写出能力。
- [netcdf4-wasm 0.4.0](https://github.com/EarthyScience/netcdf4-wasm/tree/5e23000539bae553691c9a4b850b429af3cf9ec3)，MIT；其实际构建包含 NetCDF-C/HDF5，浏览器/Node 读写已有方案。本轮未完成与它的同输入性能或完整功能比较，不宣称 MoonCDF 更快、更小或更完整。

- [rrule_lab](https://mooncakes.io/docs/cjkzD/rrule_lab) 和 [moon-ical](https://mooncakes.io/docs/justinwongcn/moon-ical) 的索引条目已查证；文档页面本次工具未能读取，网页可访问性尚未查证。不能仅据名称认定其全部兼容范围。
- [MoonLAS](https://github.com/wrMamba/moonlas) 是现成 MoonBit LAS 库。
- [NetCDF-C](https://github.com/Unidata/netcdf-c) 是标准库参考，支持多个 NetCDF 格式，采用 NetCDF 许可证。
- [SciPy netcdf_file](https://docs.scipy.org/doc/scipy/reference/generated/scipy.io.netcdf_file.html) 提供 CDF-1/2 读写、追加和可选 mask/scale，采用 BSD-3-Clause。
- [netcdfjs](https://github.com/cheminfo/netcdfjs) 提供浏览器与 Node 的 NetCDF v3 读取，采用 MIT。公开文档列出 CDF-1/2 和元数据查询。
- [moon-hdf5](https://github.com/Zz04321/moon-hdf5) 是相邻格式库。NetCDF-4 的 HDF5 存储与 Classic 的 CDF-1/2/5 文件布局存在区别。

## 项目定位

MoonCDF 提供可嵌入 MoonBit、JS 与 Wasm 的 Classic 文件访问和编辑能力。核心计算和二进制读写由 MoonBit 执行。实际贡献在于该语言的类型化接口、精确整数、记录布局、切片与写出工作流。成熟 NetCDF 生态已有完整工具，选题价值需要用可用接口与互操作测试证明。

BoxRIR、NeedleRail、AgentCanary、MoonGate、WasmSlim 和 ExampleLoom 均为关联账号的其他项目。MoonCDF 不复用其核心实现和提交历史。

## 已验证的贡献与尚未验证之处

| 近似实现 | 可参考的能力与范围 | MoonCDF 已做的工作 | 不能推出的结论 |
|---|---|---|---|
| cf_ocean@0.1.4 | 发布 API 与源码有 CDF-1/2 读写、交错记录读取、CF 缺失/缩放和海洋切片；低层 writer 可手工布局。 | 同输入确认固定版本不接受 CDF-5；MoonCDF 精确保留 UInt64 并完成保类型编辑，输出由 NetCDF-C 重读。 | 不把已有的 CDF-1/2/CF/切片能力当独家贡献；不称其所有版本、未来版本或低层手工能力均不存在。 |
| NetCDF-C / netCDF4-python | 完整成熟生态，支持 Classic 与 NetCDF-4；Python 层含 mask/scale、数组切片与日历集成。 | 不依赖 C 运行时的 MoonBit Classic 编解码，编译成 JS/Wasm GC；已用同一批字节做双向读写与 cftime 对照。 | 不表示更快、更完整，也不能替代大文件、HDF5、压缩、并行 I/O。 |
| SciPy netcdf_file | 公开 API 列出 CDF-1/2 读写、追加和可选 mask/scale。 | 增加经独立文件验证的 CDF-5 精确整数和统一 MoonBit API，包含文件编辑与宿主工作流。 | 未以性能评测证明优于 SciPy；同有功能不称为新算法。 |
| netcdfjs | JS/浏览器 NetCDF v3 读取、头信息与变量读取。 | 本项目实测 Classic 写出、CDF-5、切片、CF 解释、原始 CSV 回灌和结构编辑。 | 未对 netcdfjs 全部代码做功能排查；其 README 未列出的能力不一概断言不存在。 |
| moon-hdf5 | MoonBit 相邻科学文件格式读取实现。 | 独立处理 CDF-1/2/5 字节布局，不依赖其 HDF5 解析。 | 不代表 NetCDF-4 或 HDF5 已被本项目覆盖。 |

重点使用者是需要 MoonBit 库或无 C FFI 浏览器/JS 部署的开发者。已有成熟 Python/C 环境可继续使用原生工具；本项目必须凭目标平台部署、类型保持、实际读写能力和维护质量体现价值。尚未验证生产部署、不同浏览器/平台全覆盖或整个 NetCDF 标准一致性，不能保证审核/获奖。

直接复用 cf_ocean 可满足其现有 CDF-1/2/Double 数据通路的任务；扩展其格式枚举、存储类型和面向 Double 的读取接口以表达 CDF-5 UInt64 精确读改写，需要调整数据表示与编解码。MoonCDF 采用独立的有符号/无符号/实数值模型并对所有写回保留存储类型，因此本期选择独立库；这不是断言向上游扩展不可行，也不是将通用标准包装为新算法。并未移植或复用 cf_ocean 的实现代码。
