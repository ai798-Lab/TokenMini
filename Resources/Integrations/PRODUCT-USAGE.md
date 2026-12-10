# 把真实产品用量接入 TokenMini

在监控台的用量来源中打开产品用量目录。TokenMini 运行时每 60 秒检查一次，按记录时间把最近一年的数字显示在相应产品和模型下。目录为 `~/Library/Application Support/TokenMini/product-usage/`。生产方可以在此目录直接创建 UTF‑8 的 `.jsonl` 文件，每行追加一条完整的 JSON 对象；同一文件可以包含多个产品。

记录来自产品导出的用量明细、API 的 `usage` 返回值，或能确认所属产品的账单。请只写计量字段。模型对话、提示词、工具结果、账号、密钥和本机绝对路径都无需写入。

## 填写记录

下表是写入协议。下方模板含占位文字，替换为来源的真实数值和时间后再保存到 `.jsonl` 文件。

| 字段 | 填写方式 |
| --- | --- |
| `productID` | 产品目录中显示的稳定标识，区分大小写。例如 `workbuddy`、`qwenWork`、`doubaoWork`、`trae`、`traeWork`、`grok`、`cursor`、`openCodeGo`、`deepseekAPI`。`grok` 是 Grok 对话，`cursor` 是 Grok Build（原 Cursor）。 |
| `id` | 来源给出的稳定请求 ID 或账单明细 ID。同一产品内每条明细用唯一的 ID，重试、文件备份和再次导入均沿用原值。多模型分行计量时，使用来源的明细 ID 或在请求 ID 后附加模型 ID。 |
| `timestamp` | 记录实际发生时间，支持带时区的 ISO 8601 字符串，以及 Unix 秒或毫秒数。 |
| `model` | 返回的实际模型 ID。来源未提供时可省略或填 `unknown`，用量仍归产品名下。 |
| `input`、`output` | 一条请求的未缓存输入、输出 Token，两个字段一起填非负整数。输出已包含的推理 Token 保持在输出中。来源只有金额时，可省略全部 Token 字段。 |
| `cacheRead`、`cacheWrite` | 可选。命中缓存的输入与写入缓存的输入分别记录。如果来源的总输入已含两类缓存，应先从 `input` 中扣除。 |
| `billedCostUSD` | 可选。仅用于官方账单明确扣取的美元金额。 |
| `costUSD` | 可选。来源给出的美元费用，例如客户端记录的 API 等值金额。与 `billedCostUSD` 同时存在时采用明确扣费的金额，整条只计费一次。 |
| `project`、`session` | 可选。项目简称和稳定的任务或会话编号。 |

按请求写入 Token 的字段模板如下。示例里的数量需要替换成 JSON 数字。

```json
{"productID":"qwenWork","id":"替换为真实请求ID","timestamp":"替换为带时区的实际时间","model":"unknown","input":"替换为未缓存输入数","output":"替换为输出数","project":"项目简称","session":"任务编号"}
```

只有明确账单金额的明细也可以记录。该行会显示费用，Token 明细保持未提供。

```json
{"productID":"doubaoWork","id":"替换为真实账单明细ID","timestamp":"替换为带时区的实际时间","billedCostUSD":"替换为美元数值"}
```

该格式也可用于手动导入的 CSV 或 JSON。CSV 的字段名与上表一致，JSON 文件使用记录数组。运行中的自动读取只监听上述目录第一层的 `.jsonl` 文件。手动导入成功或自动处理后，记录进入本机账本；移走原文件、复制备份或重启应用均保留记录。坏行不会撤销已记录的数据，修正后自动重读。同一 ID 可以补交缺失的 Token 或官方扣费，重复的计数保持首次核实值。

## 与已有来源对齐

应用按产品和稳定 ID 识别重复记录。来源覆盖的时段相同但没有共同明细 ID 时，请选择其中一份，或按不重叠时段导入。同一份文件若只是改了产品标识，会归入另一个产品。

- WorkBuddy 本机会话可直接采集模型调用，外部文件记录同一调用时使用 `providerData.messageId`。产品只返回 `auto` 时显示未知模型。积分不折算成 Token 或美元。
- Grok Build 终端可直接读取已完成请求的分模型 Token。外部文件记录同一明细时使用 `prompt_id#模型ID`。桌面端可以导入官方使用报表。网页 Grok 对话使用 `grok`。
- OpenCode 采用消息表的消息 ID。明确标记 `opencode-go` 的记录归入 `openCodeGo`。TRAE Work 的官方同步需要用户在监控台授权并点击同步；使用同一份官方会话明细时，文件的 `id` 取 `session_id`。
- Claude Code 原生日志在同时给出 `message.id` 和 `requestId` 时可与标准文件对齐，文件的 `id` 填 `message.id:requestId`。Codex 本机的 `token_count` 缺少可与外部账单对应的请求 ID，导入额外明细时应选择互不重叠的时段。
- DeepSeek 原有接入目录 `~/Library/Application Support/TokenMini/api-usage/deepseek/` 仍支持原格式；通用目录使用 `deepseekAPI`，同一个请求 ID 会只计一次。

本地检测只处理已提供的数据。只有积分、剩余额度、上下文窗口占用、请求次数或余额变化时，请保留其原单位。实际调用缺失计量字段时，可使用另有依据的官方用量导出补齐。
