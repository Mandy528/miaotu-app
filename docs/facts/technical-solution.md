# 技术方案（喵途）

> 维护规则：本文件只记录已经确认的技术选型与架构，同一项事实只在此处维护，其他文档用链接引用。
> 关联：产品定位见 [产品概述.md](产品概述.md)；功能清单见 [product-functions.md](product-functions.md)；页面结构见 [page-structure.md](page-structure.md)；用户故事见 [user-stories.md](user-stories.md)；数据库设计见 [database-schema.md](database-schema.md)。
> 来源：用户于 2026-12-10 与 AI 讨论确认。
> 版本/费用等会变化的信息以官方为准，本文标注查阅时点与来源。

## 已确认的建设范围（本方案依据）

- 平台：iOS + Android 跨端 App。
- 数据：纯本地、无账号、无服务端数据库、无跨设备同步。
- AI：云端 API，按 OpenAI 兼容协议预留接入层，具体模型与密钥由用户后续提供。
- 本轮（P0）：US-001 答疑、US-002 错题库、US-005 计划、US-007 打卡、US-012 本地持久化。
- 规模：自用 / 小范围，AI 按量付费，不建独立后端。

## 技术选型汇总

| 类别 | 选型 | 版本/状态（2026-12 核实） | 理由 |
| --- | --- | --- | --- |
| 框架 | Flutter | 3.50 稳定 / Dart 3.14（[官方博客](https://flutter.dev/blog/whats-new-in-flutter-3-50)） | 一套代码覆盖 iOS+Android，自绘 UI 跨端一致，相机/存储插件生态成熟 |
| 语言 | Dart | 3.14 | 随 Flutter |
| 状态管理 | Riverpod | 3.5.0 稳定，pub.dev 满分（[riverpod](https://pub.dev/packages/riverpod)） | 编译期安全、不依赖 context、全局 provider 便于组合与测试；3.x 为新项目默认写法 |
| 路由 | go_router | 取最新稳定 | Flutter 官方推荐声明式路由，配底部 Tab |
| 本地数据库 | sqflite | 2.4.6，Flutter Favorite、活跃维护（[sqflite](https://pub.dev/packages/sqflite)） | 零配置关系型单文件，支撑关联与按分类/日期查询；纯本地无费用 |
| 网络 | dio | 取最新稳定（5.x/6.x） | 主流 HTTP 客户端，支持超时、拦截器、统一错误处理 |
| 加密存储 | flutter_secure_storage | 取最新稳定 | 存 API Key 等敏感信息，不落明文 |
| 轻量配置 | shared_preferences | 取最新稳定 | 存 base_url / model 等非敏感配置 |
| 网络状态 | connectivity_plus | 取最新稳定 | 检测联网，驱动离线队列重试 |
| 图片选择 | image_picker | 取最新稳定 | 拍照 / 相册选图 |
| 路径 | path_provider | 取最新稳定 | 取应用文档目录（离线图片暂存） |
| 测试 | flutter_test（内置）+ 单元测试 | — | 业务逻辑优先；首版不接崩溃上报 |

> 第三方包版本在 `flutter pub get` 时取当前最新稳定，本文档不锁死具体小版本；如遇 3.x 破坏性变更以包官方迁移文档为准。

## 是否需要后端 / 数据库

- **后端**：不需要独立后端。App 直连云端 AI API。API Key 存在本机客户端——这是已知风险，自用 / 小范围可接受；用户量扩大后需增加后端代理来隐藏 Key，列为后续项。
- **数据库**：需要。本地 SQLite（sqflite），详见 [database-schema.md](database-schema.md)。数据之间有明确关联（分类→错题、计划→任务→打卡），且需按分类、按日期查询，关系型存储最合适。
- **图片持久化**：不持久化原图。错题库只存题目原文 + AI 解答文本（已确认 F-004）；仅离线重试时在应用文档目录暂存图片，成功即删。

## AI 客户端与契约设计

### 协议
- 采用 OpenAI Chat Completions 兼容协议：`POST {base_url}/chat/completions`，Header `Authorization: Bearer {api_key}`。
- 文字提问：message 内容为文本。
- 拍照搜题：message 内容为多模态（文本 + 图片，图片以 base64 data URL 内嵌），由多模态模型同时识别题目并解答——**不引入独立 OCR 服务**（已确认）。

### 输出格式：结构化 JSON（已确认）
- 在 prompt 中要求 AI 按固定 JSON Schema 返回，App 解析后分字段展示与入库。
- 答疑响应契约（camelCase）：
  ```json
  {
    "answer": "string",
    "knowledgePoints": ["string"],
    "similarExamples": ["string"],
    "pitfalls": ["string"],
    "shouldSave": true
  }
  ```
- 计划响应契约（camelCase）：
  ```json
  {
    "phases": [
      { "name": "string", "tasks": [ { "date": "YYYY-MM-DD", "title": "string" } ] }
    ]
  }
  ```

### 契约健壮性（参考跨端联调经验，避免字段错配）
1. **冻结契约**：每个接口先写清「请求语义 + 返回语义」，字段含义唯一。
2. **统一命名**：Dart DTO 以 camelCase 为主字段（`json_serializable` 的 `fieldRename: camelCase` 或显式 `@JsonKey`）。
3. **容错兜底**：解析层对可能出现的 snake_case 旧字段提供兜底映射，归一化到唯一内部字段后再进业务逻辑；业务层不分支处理多命名。
4. **多类型归一**：对可能 number/string 混用的字段（如计数、标记），在解析层统一为内部单一类型（如 `int`/`bool`），业务层禁止再分支。
5. **失败处理**：模型不遵守 JSON 格式时，解析失败 → 标记失败 → 进入重试 / 提示用户，不造默认值占位。
6. **DTO 与持久化一一对应**：AI 返回字段 → 解析归一 → 入库字段三段对齐，修复优先落在写入与映射链路。

### API Key 与配置管理（已确认）
- 「我的」页（P-13）提供 provider 配置入口：`base_url`、`model`、`api_key`。
- `api_key` → `flutter_secure_storage` 加密存储；`base_url` / `model` → `shared_preferences`。
- 不硬编码、不入库、不上报。换 provider 无需发版。

### 离线队列（已确认）
- AI 请求失败时，将请求写入 `pending_submissions` 表（见 [database-schema.md](database-schema.md)），含文字 payload；拍照时附带本地图片临时路径。
- `connectivity_plus` 监听网络恢复，后台调度器按序重试；成功后写回结果、删除队列行与临时图片；失败保留并累加 retry_count。
- 首版不提供手动重试按钮（后台自动重试即可）。

## 整体架构

分层架构，跨层访问经 Riverpod provider，便于测试与替换。

```text
Presentation (features/*/presentation)
  页面 P-01~P-13 + Widget，消费 Riverpod 状态
        │
State (Riverpod Notifier / Provider)
  持有页面状态，调用 service，不直接碰 DB/网络
        │
Domain / Service (features/*/domain + core)
  业务规则：JSON 解析归一、计划拆解、打卡状态流转、队列调度
        │
   ┌────┴─────────────────────┐
   ▼                          ▼
Data - Local                Data - Remote
sqflite DAO                 dio AI Client
(错题库/计划/任务/打卡/队列)  (OpenAI 兼容，多模态)
事务保证一致性               失败 → 写待提交队列
```

### `src/` 目录职责划分

```text
src/
├── lib/
│   ├── main.dart                # 入口：ProviderScope + 初始化 DB/路由
│   ├── core/
│   │   ├── db/                  # sqflite 初始化、建表、迁移、事务辅助
│   │   ├── network/             # dio 实例、AI 客户端、错误模型
│   │   ├── queue/               # 待提交队列调度器（connectivity_plus 触发重试）
│   │   ├── storage/             # secure_storage / shared_preferences 封装
│   │   ├── router/              # 底部 Tab + go_router 命名路由
│   │   ├── models/              # 共享实体、DTO（含 JSON 解析归一）
│   │   └── utils/               # 本地日期、JSON 容错、图片 base64
│   └── features/
│       ├── qa/                  # 答疑 F-001~F-004 → P-02/P-03
│       ├── wrong_book/          # 错题库 F-005/F-006 → P-04~P-06
│       ├── plan/                # 规划+执行 F-007~F-013 → P-07~P-12
│       └── home/                # 首页/我的/导航 F-014/F-016 → P-01/P-13
├── test/                        # 单元 / Widget 测试，业务逻辑优先
└── (Flutter 工程配置)
```

## 关键数据流

### 路径 A · 答疑并收录错题（US-001 / US-002）
P-02 输入（文字 / 拍照）→ `qa` Notifier → AI Client（多模态，返回结构化 JSON）→ 解析归一 → 成功：P-03 展示五要素 → 点「录入错题库」→ 选 / 建分类 → `wrong_book` 仓库事务写入（错题 + 分类关联）→ P-04/P-05/P-06 可见。
离线：提交失败 → 写 `pending_submissions`（含图片临时路径）→ 联网后调度器重放 → 成功后展示结果并清理临时文件。

### 路径 B · 生成计划并打卡（US-005 / US-007）
P-08 填考试内容 + ddl → AI Client（JSON）→ P-10 预览编辑 → 采纳 → `plan` 仓库事务：删旧计划及任务 → 插新计划 → 按日期拆解插 `plan_tasks` → P-01 刷新今日任务 → 打卡写 `checkin_records`（三态，`INSERT OR REPLACE` 利用 task+date 唯一）→ P-12 累计统计 / 补卡。

### 路径 C · 本地持久化（US-012）
所有写操作经 sqflite 存应用沙盒单文件；重启后各页从 DB 读取恢复状态。

## 责任边界（失败处理 / 敏感数据）

| 关注点 | 负责部分 | 处理方式 |
| --- | --- | --- |
| API Key 泄露 | `core/storage` | `flutter_secure_storage` 加密；不硬编码 / 不入库 / 不上报；客户端直连为已知风险，规模扩大需后端代理（后续项） |
| AI 调用失败 | `core/network` + `core/queue` | 统一错误模型 → UI 提示（F-016）；可重试请求入离线队列 |
| 数据一致性 | `core/db` 事务 | 采纳计划、录入错题等多表写入同一事务，失败全回滚；打开库时 `PRAGMA foreign_keys = ON` |
| 图片隐私 | 不持久化 | 错题库不存原图；仅离线重试时文档目录暂存，成功即删 |
| 日期时区 | `core/utils` | 统一用本地时区 `YYYY-MM-DD` 文本，避免跨时区错乱 |

## P0 覆盖自检

| P0 故事 | 技术责任 | 闭环 |
| --- | --- | --- |
| US-001 答疑 | AI Client 多模态 + JSON 解析 + P-02/P-03 | ✓ |
| US-002 错题库 | sqflite 事务 + F-004/F-005/F-006 + P-03a/P-04~P-06 | ✓ |
| US-005 计划 | AI Client + JSON + 计划拆解事务 + P-07~P-10 | ✓ |
| US-007 打卡 | checkin_records 三态 + 补卡 + P-01/P-12 | ✓ |
| US-012 持久化 | sqflite 全量读写 | ✓ |

## 仍待确认 / 后续项

- 具体 AI provider、model、API Key（用户后续提供；接入层已预留可配置）。
- 多模态图片输入的定价与调用上限，以所选 provider 官方定价页为准。
- 离线队列的重试间隔、最大重试次数、超时阈值——留待 SPEC / 实现时定。
- Riverpod 3.x 相对 2.x 的破坏性变更在初始化工程时按官方迁移文档处理。
- 后续规模扩大时：增加后端代理隐藏 API Key、崩溃上报（如 Sentry）、服务端推送提醒（F-020 升级）。
- AI 响应 DTO 与数据库字段的最终映射，在实现 SPEC 时固化。
