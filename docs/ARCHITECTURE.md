# MoonSheet 架构与兼容矩阵

## 包边界

```text
src/core
  ├─ types.mbt        单元格、工作表、错误与 A1 地址
  ├─ formula.mbt      词法、AST、优先级、格式化与引用收集
  ├─ functions.mbt    首批函数与注册表
  ├─ functions_ext.mbt 数学/统计/文本/逻辑/信息/查找/日期/金融扩展
  └─ workbook.mbt     依赖图、脏队列、增量重算、事件错误
src/formula           兼容包，重导出 core 公式 API
src/functions         兼容包，重导出 208 函数注册表
src/xlsx
  ├─ zip.mbt          ZIP 中央目录、CRC32、stored/deflate
  ├─ zlib.mbt         raw DEFLATE 与 zlib 解码
  ├─ xml.mbt          最小 XML 树解析器与实体解码
  └─ xlsx.mbt         OOXML workbook/sheet/sharedStrings/styles 子集
cmd/main              native CLI
src/web               WASM 公式工作台
```

## 重算数据流

1. `set_formula` 解析公式并收集引用，区域展开为 precedent 键。
2. 删除旧依赖，写入新依赖，并把当前单元及全部 dependents 标脏。
3. `recalculate` 用数组游标遍历脏队列，用 HashMap 集合判断成员，避免前端删除。
4. `eval_cell` 递归求值脏 precedent；`visiting` 数组检测环。
5. 结果写回单元格缓存，错误转换为 `CellValue::Error`。

## 复杂度

- 单次公式解析：O(token 数)。
- 依赖注册：O(引用数)。
- 脏标记：O(受影响依赖子图)。
- 批量重算：O(脏单元数 + 求值边数)，数组游标避免 O(n²) 出队。
- xlsx 写出：O(单元格数 + XML 字节数)，ZIP 使用 stored 以保持实现可审计。

## 兼容矩阵

| 能力 | v1 | 说明 |
|---|---|---|
| A1/绝对/跨表引用 | 是 | `$A$1`、`Sheet!A1`、`'Sheet Name'!A1` |
| 算术/比较/文本连接 | 是 | 包含幂与百分比 |
| 区域与聚合函数 | 是 | 行优先展开，最多 100,000 单元格 |
| 增量重算/环检测 | 是 | 脏队列 + visiting |
| 208 函数 | 是 | 注册表测试审计唯一性 |
| xlsx stored/deflate | 是 | 纯 MoonBit ZIP/DEFLATE |
| 公式与缓存值往返 | 是 | openpyxl 双向验证 |
| 宏/加密/外部链接 | 否 | 明确拒绝 |
| ZIP64/data descriptor | 否 | 明确拒绝 |
| 共享公式/数组公式 | 否 | 只读普通 `<f>` |
| 样式/图表/透视表 | 否 | v1 不保留 |
| LibreOffice 全量语义 | 未验证 | 环境未安装 |
| 完整 Excel 函数集 | 否 | 只承诺 208 个实现 |

## 设计取舍

- 计算核心不依赖文件系统或平台绑定，因此同一套代码可编 WASM。
- xlsx 优先实现可复现的常用子集，而不是用字符串拼接模拟完整 OOXML。
- 所有未支持范围在 README、INTERFACES 与证据中明确记录，不用“部分支持”冒充完整兼容。
