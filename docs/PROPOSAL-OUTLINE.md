# 本人独立撰写申报书的事实与空白提纲

这是事实材料，不是正式申报书。请先核对十二月表单与组委会答复，不把本文件当作报名成功证明。

- 名称 MoonCDF，版本 0.1.2；按张博文 / zhangbowen2006、个人参赛准备。
- 独立 NetCDF Classic 文件与科学数组库，主要实现为 MoonBit，附 JS/Wasm GC SDK、CLI、工作台。
- 功能、三个完整场景、真实期望值见 README；验证命令、版本与结果见 VALIDATION.md。
- 标准和成熟生态已存在类似科学数据能力。本项目贡献为 MoonBit 可嵌入实现及验证工作流，不宣称独家发明或整个生态绝无同类。
- 未支持范围、内存边界及公开样本的元数据问题须披露。Linux Native 已通过实际 CI；Windows Native 未运行，不能由此声称所有平台均已验证。
- Apache-2.0，依赖和旧项目关系见 PROVENANCE.md、NOTICE。
- 真实 GitHub 仓库：[zhangbowen2006/MoonCDF](https://github.com/zhangbowen2006/MoonCDF)；已发布 [Mooncakes 0.1.2](https://mooncakes.io/docs/zhangbowen2006/mooncdf@0.1.2)，安装命令 `moon add zhangbowen2006/mooncdf@0.1.2`。发布与注册表消费证据见 VALIDATION.md，不等于已报名或验收。
- 提交数量以 `git log --oneline` 为准；规模以 `python scripts/source-metrics.py` 为准，不把测试、生成文件和依赖计作自写运行时。

一页 Markdown 空白提纲：

1. 项目名称、作者/队伍、实际仓库及发布地址：______
2. 使用者、具体问题、现有方法的不足：______
3. 本人理解的技术路线、难点和已完成边界：______
4. 场景一：使用者______；输入______；操作______；输出______；验证______。
5. 场景二：使用者______；输入______；操作______；输出______；验证______。
6. 场景三：使用者______；输入______；操作______；输出______；验证______。
7. 与近似项目的区别、依赖和关联披露：______
8. 验证证据、剩余工作和本月交付承诺：______
