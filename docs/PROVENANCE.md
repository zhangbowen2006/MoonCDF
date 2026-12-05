# 开发来源与项目关系

MoonCDF 于 2026-12-01 在独立目录新建，按张博文 / `zhangbowen2006`、个人参赛准备。源码仓库为 [zhangbowen2006/MoonCDF](https://github.com/zhangbowen2006/MoonCDF)，保留本地开发历史；Mooncakes 模块名为 `zhangbowen2006/mooncdf`。报名状态由作者另行确认，不以包发布作为报名证明。

文件游标、编解码、记录布局、数组选择、CF 数值/日历/标志、分块扫描与结构编辑均为本工程新增的 MoonBit 实现，有 AI 辅助。算法、格式和 CF 规则是既有标准。未复制旧项目核心，未移植 NetCDF-C、SciPy、netcdfjs 的实现代码。

BoxRIR、NeedleRail、AgentCanary、MoonGate、WasmSlim、ExampleLoom 为关联旧项目，不复用其核心、仓库或提交历史。不在本工程中认定 AgentCanary 的审核状态。开发时查阅旧工程的外部包配置、Wasm 加载及本地包消费方法，属于通用构建经验。Apache-2.0 标准许可证正文从本机旧工程复制，未计入原创代码。

运行依赖：MoonBit core、normalization@0.5.2、ucd@0.5.2。NFC 与 Unicode 数据依赖未计入自写代码。许可见 docs/licenses/。工程不包含作者电话、邮箱、证件或金融信息；Git 使用 GitHub noreply 地址。

独立开发参考：NetCDF-C 4.10.1（NetCDF 许可）、netCDF4-python 1.7.5.1.post1（MIT）、SciPy 1.18.1（BSD-3-Clause）、NumPy 2.5.4（BSD-3-Clause）、cftime 1.6.6.1（MIT）。仅用于测试，未嵌入运行时。fixture 和三个场景为自写合成输入。

额外读取 Unidata 公开 CCSM 样本。来源、哈希和测试结果留于验证记录及 generated/。尚未核实其独立再分发授权，因此原数据不随源码或本地发行包分发。参考来源不等于拥有其数据或算法。

2026-12-04/05 验收自审补充：初次生态检索漏掉 cf_ocean@0.1.4，现已更正并实跑其公开 API；仅为比较导入其已发布包，未复用其实现作为 MoonCDF 运行时。netcdfjs@4.0.0 与 iobuffer@6.0.1 同样只用于可选比较。下载、合成数据和比较工作区均在 generated/，不进入源码包或 SDK 发行 ZIP。出处和重合能力见 ECOSYSTEM-COMPARISON.md。

维护版 0.1.3 保留实际固定工具链 core 的完整 NOTICE（含附带第三方许可），原文为 docs/licenses/MoonBit-core-NOTICE.txt，元数据及 SHA 在相邻 JSON。SDK、工作台和自包含发行 ZIP 复制这些原字节，构建和提取后的实物分别校验。此修正针对编译发行物的声明缺口，不把旧 Mooncakes 0.1.2 源码包的 API 判为损坏，也不覆盖其不可变归档。
