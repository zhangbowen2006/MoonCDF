# 十二月选题调查

核对时间为 2026-12-01。官网仍显示十一月赛季，十二月的具体截止日期和表单状态需要官方通知确认。工程先按现行的 MoonBit 主要实现、公开开发记录、运行示例、必要测试和许可要求准备。[官网](https://moonbitlang.github.io/Hackathon2026/)

| 候选方向 | 使用价值与成熟参考 | MoonBit 调查结果 | 判断 |
|---|---|---|---|
| 日历重复规则 | 日历、排班和提醒系统需要按 RFC 5545 展开重复事件。成熟参考为 rrule.js 和 libical。 | 已有 `cjkzD/rrule_lab`、`lxz123411/moonrrule`、`justinwongcn/moon-ical`。 | 已有明确核心实现，放弃重新申报同类项目。 |
| LAS 点云文件 | GIS 和激光扫描工具需要点属性、波形、坐标与元数据读写。成熟参考为 laspy 和 PDAL。 | 已有 `wrMamba/moonlas`，覆盖 LAS 1.1–1.4 点格式及元数据。 | 已有明确核心实现，放弃重新申报同类项目。 |
| NetCDF Classic 数据库 | 气象网格、监测记录和科学数组工具需要具名维度、类型保持、跨平台读写及局部切片。成熟参考为 NetCDF-C、SciPy 和 netcdfjs。 | 本地 Mooncakes 索引未找到 NetCDF 核心库；GitHub `netcdf language:MoonBit`、`netcdf.mbt` 检索均为 0。搜索引擎主要命中格式识别和许可证文本。 | 选择有明确二进制规范的 CDF-1/2/5 范围。检索结果不能证明整个生态绝无同类项目。 |

## 可访问的参考

- [rrule_lab](https://mooncakes.io/docs/cjkzD/rrule_lab) 和 [moon-ical](https://mooncakes.io/docs/justinwongcn/moon-ical) 已覆盖日历类需求。
- [MoonLAS](https://github.com/wrMamba/moonlas) 是现成 MoonBit LAS 库。
- [NetCDF-C](https://github.com/Unidata/netcdf-c) 是标准库参考，支持多个 NetCDF 格式，采用 NetCDF 许可证。
- [SciPy netcdf_file](https://docs.scipy.org/doc/scipy/reference/generated/scipy.io.netcdf_file.html) 提供 CDF-1/2 读写、追加和可选 mask/scale，采用 BSD-3-Clause。
- [netcdfjs](https://github.com/cheminfo/netcdfjs) 提供浏览器与 Node 的 NetCDF v3 读取，采用 MIT。公开文档列出 CDF-1/2 和元数据查询。
- [moon-hdf5](https://github.com/Zz04321/moon-hdf5) 是相邻格式库。NetCDF-4 的 HDF5 存储与 Classic 的 CDF-1/2/5 文件布局存在区别。

## 项目定位

MoonCDF 提供可嵌入 MoonBit、JS 与 Wasm 的 Classic 文件访问和编辑能力。核心计算和二进制读写由 MoonBit 执行。实际贡献在于该语言的类型化接口、精确整数、记录布局、切片与写出工作流。成熟 NetCDF 生态已有完整工具，选题价值需要用可用接口与互操作测试证明。

BoxRIR、NeedleRail、AgentCanary、MoonGate、WasmSlim 和 ExampleLoom 均为关联账号的其他项目。MoonCDF 不复用其核心实现和提交历史。
