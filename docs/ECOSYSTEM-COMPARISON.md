# 版本化同输入对照

本轮调查发现最初漏查了 Mooncakes `hrwqe/cf_ocean@0.1.4`。原“未查到 NetCDF 核心库”的表述已更正，不能作为生态首个的证据。比较是为了说明适用任务和独立贡献，不是为了宣布功能相同部分不存在。

## 锁定对象

| 实现 | 锁定版本及来源 | 许可证和已查证范围 |
|---|---|---|
| MoonCDF | 本仓库候选提交及清单版本；已发布基线 0.1.2，维护版 0.1.3 | Apache-2.0；CDF-1/2/5、类型保持与科学数组工作流 |
| cf_ocean | [0.1.4 发布 API](https://mooncakes.io/docs/hrwqe/cf_ocean@0.1.4/src/binary)，[源码 6a6004b](https://github.com/hrwqe/moonbit-cf-ocean/tree/6a6004bd1b4bfb8204fa34cb8db3a80d488c1ab9)；发布归档 SHA-256 `6a3546a834d1cb73ad347bbc2001edab54e3ebdcf3232dfd8cbc619697987658` | Apache-2.0；真实 API 有 CDF-1/2 读写、记录、CF 和切片；不能笼统说它不能写 CDF-2 或记录 |
| netcdfjs | [4.0.0 / 40ce2aa](https://github.com/cheminfo/netcdfjs/tree/40ce2aa8c570931920c35bf162b83829121e962c)，实际 Node 对照另锁定 iobuffer 6.0.1 | MIT；公开 Reader，所测 CDF-1/2 可读，实际构造函数拒绝版本字节 5 |
| netcdf4-wasm | [0.4.0 / 5e23000](https://github.com/EarthyScience/netcdf4-wasm/tree/5e23000539bae553691c9a4b850b429af3cf9ec3) | MIT；[构建脚本](https://github.com/EarthyScience/netcdf4-wasm/blob/5e23000539bae553691c9a4b850b429af3cf9ec3/scripts/build-wasm.sh)携带 NetCDF-C 4.10.1/HDF5 2.2.0，浏览器/Node 已有读写方案。本轮没有执行它的同输入实测 |

## 同一任务、输入和约束

输入均由独立 NetCDF-C 生成，双方接收相同字节。MoonBit 对照使用相同工具链与目标后端；Node 对照使用同一 Node 进程、固定 npm 包和相同文件。不是基于竞品 README 未提及某能力就判定它不存在。

| 用户任务 | 输入与约束 | 既有版本的实际表现 | MoonCDF 已验证行为 | 复验入口 |
|---|---|---|---|---|
| 读取 Classic 浮点数组 | CDF-1/2 固定数组，double 为 -0.125、0、1e50 | cf_ocean 0.1.4 和 netcdfjs 4.0.0 都读取正确 | 读取同样数值；明确属于重合能力 | 下述比较脚本 |
| 编辑文件时保持精确编号 | 同一合法 CDF-5，UInt64 为 0、9223372036854775808、18446744073709551615，另含 double 数组 | cf_ocean 0.1.4 的头解析返回 None；netcdfjs 4.0.0 报 unknown version | 精确读取 UInt64；把 double 第三项改成 99.25 后写出，UInt64 类型和值不变，由 NetCDF-C 独立重读 | 比较脚本生成的文件和报告 |
| 在 Node 读取真实气象文件（可选） | Unidata CCSM 样本，原始 tas 前三值 | netcdfjs 正确读取 215.89349365234375、215.80531311035156、215.73934936523438 | 两个 SDK 后端得到相同值 | 可选公开样本比较；下载不作为确定性 CI 门禁 |

CDF-5 fixture SHA-256 为 `9a44e10da77f715e12a772c1ad89fa050bf9ab3b347fef9456075a52255fe6e8`。所测真实样本 SHA-256 为 `2c2047ee329654f3bebf0a4b0d99eada50f1183728a3c7c129b0bc50d404511b`。这些具体结果不等于测试了竞品的所有接口或其他版本，也没有得出速度或体积结论。

## 从公开入口重跑

先构建本仓库 SDK，并生成 NetCDF-C 参考输入：

```powershell
python -m pip install -r requirements-dev.txt
node scripts/build.mjs
python scripts/generate-reference-tests.py
moon fmt
python scripts/compare-ecosystem.py
```

默认模式明确使用本地候选源码作 MoonBit 成员，用于未发布版本的检查；**不把本地模式说成注册表发布验证**。发布完成后，使用 `python scripts/compare-ecosystem.py --registry` 验证清单中的精确公开包。输出在 `generated/ecosystem-comparison/`，记录所用版本、输入 hash、后端和结果；下载的竞品包及许可证留在生成目录，不随 Mooncakes/SDK ZIP 分发。

## 独立贡献与仍未验证的能力

既有 cf_ocean 已经解决一批 CDF-1/2、CF 和切片任务。在要求无损保留 CDF-5 UInt64 标识并完成编辑写回的场景，固定版本的现有解析入口不能直接完成该任务。本工程使用 normalization/ucd 处理 Unicode，依据公开标准独立实现有符号/无符号/实数值模型、存储布局及写回工作流，未移植 cf_ocean、netcdfjs 或 NetCDF-C 的实现。

只需要成熟 C/Wasm 方案的 JS 应用已有其他选择；MoonCDF 的贡献还在于原生 MoonBit 可导入接口和跨目标部署，不宣称比 netcdf4-wasm 更快、更小或更全面。未验证其同输入表现、全部 NetCDF 标准一致性、Windows平台的同输入生态比较、生产部署及峰值内存。MoonCDF自身Windows Native源码和公开包已另经[Windows CI](https://github.com/zhangbowen2006/MoonCDF/actions/runs/48526081220)补验，具体工具链、109项默认/Release和18项消费者范围见[验证记录](VALIDATION.md)，不能将自身包通过推论为竞品Windows差异已验证。
