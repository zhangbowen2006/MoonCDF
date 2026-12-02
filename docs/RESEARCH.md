# 十二月选题调查

核对时间为 2026-12-01。官网仍显示十一月赛季，十二月的具体截止日期和表单状态需要官方通知确认。工程先按现行的 MoonBit 主要实现、公开开发记录、运行示例、必要测试和许可要求准备。[官网](https://moonbitlang.github.io/Hackathon2026/)

2026-12-02 补充：官网已更新十二月赛。以上是选题当时的记录，当前规则、报名状态和待确认事项以 CONTEST-STATUS.md 的最新核对为准。

| 候选方向 | 使用价值与成熟参考 | MoonBit 调查结果 | 判断 |
|---|---|---|---|
| 日历重复规则 | 日历、排班和提醒系统需要按 RFC 5545 展开重复事件。成熟参考为 rrule.js 和 libical。 | 已有 `cjkzD/rrule_lab`、`lxz123411/moonrrule`、`justinwongcn/moon-ical`。 | 已有明确核心实现，放弃重新申报同类项目。 |
| LAS 点云文件 | GIS 和激光扫描工具需要点属性、波形、坐标与元数据读写。成熟参考为 laspy 和 PDAL。 | 已有 `wrMamba/moonlas`，公开仓库说明列出 LAS 1.2/1.4 点读写、元数据过滤及高程网格。 | 已有明确核心实现，放弃重新申报同类项目。 |
| NetCDF Classic 科学数组文件库 | 气象网格、监测记录和科学数组工具需要具名维度、类型保持、跨平台读写及局部切片。成熟参考为 NetCDF-C、SciPy 和 netcdfjs。 | 本地 Mooncakes 索引未找到 NetCDF 核心库；GitHub `netcdf language:MoonBit`、`netcdf.mbt` 检索均为 0。搜索引擎主要命中格式识别和许可证文本。 | 选择有明确二进制规范的 CDF-1/2/5 范围。检索结果不能证明整个生态绝无同类项目。 |

## 参考与访问状态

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
| NetCDF-C / netCDF4-python | 完整成熟生态，支持 Classic 与 NetCDF-4；Python 层含 mask/scale、数组切片与日历集成。 | 不依赖 C 运行时的 MoonBit Classic 编解码，编译成 JS/Wasm GC；已用同一批字节做双向读写与 cftime 对照。 | 不表示更快、更完整，也不能替代大文件、HDF5、压缩、并行 I/O。 |
| SciPy netcdf_file | 公开 API 列出 CDF-1/2 读写、追加和可选 mask/scale。 | 增加经独立文件验证的 CDF-5 精确整数和统一 MoonBit API，包含文件编辑与宿主工作流。 | 未以性能评测证明优于 SciPy；同有功能不称为新算法。 |
| netcdfjs | JS/浏览器 NetCDF v3 读取、头信息与变量读取。 | 本项目实测 Classic 写出、CDF-5、切片、CF 解释、原始 CSV 回灌和结构编辑。 | 未对 netcdfjs 全部代码做功能排查；其 README 未列出的能力不一概断言不存在。 |
| moon-hdf5 | MoonBit 相邻科学文件格式读取实现。 | 独立处理 CDF-1/2/5 字节布局，不依赖其 HDF5 解析。 | 不代表 NetCDF-4 或 HDF5 已被本项目覆盖。 |

重点使用者是需要 MoonBit 库或无 C FFI 浏览器/JS 部署的开发者。已有成熟 Python/C 环境可继续使用原生工具；本项目必须凭目标平台部署、类型保持、实际读写能力和维护质量体现价值。尚未验证生产部署、不同浏览器/平台全覆盖或整个 NetCDF 标准一致性，不能保证审核/获奖。
