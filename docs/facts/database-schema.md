# 数据库设计（喵途）

> 维护规则：本文件只记录已经确认的本地数据库结构，同一项事实只在此处维护，其他文档用链接引用。
> 关联：技术方案见 [technical-solution.md](technical-solution.md)；功能清单见 [product-functions.md](product-functions.md)；产品需求引用 [user-stories.md](user-stories.md) / [product-functions.md](product-functions.md) 对应编号。
> 来源：用户于 2026-12-10 与 AI 讨论确认。
> 数据库：SQLite（Flutter 端通过 sqflite 访问），单文件存于应用沙盒。

## 设计原则与约定

- 仅保存本项目负责的本地数据；AI 服务端不保存任何用户数据（纯本地约束）。
- 日期统一用本地时区的 `'YYYY-MM-DD'` 文本（TEXT），避免时区错乱；时间戳用 epoch 毫秒（INTEGER）。
- 主键均为 `INTEGER PRIMARY KEY AUTOINCREMENT`。
- **外键默认关闭**：打开数据库时必须执行 `PRAGMA foreign_keys = ON`，否则级联与约束不生效。
- JSON 字段存为 TEXT 字符串，应用层负责序列化/反序列化。
- 首版不做数据库迁移框架；若后续结构变更，在 `core/db` 中按版本号手动迁移。

## 关系概览

```text
categories (错题库分类)  1 ─── N  wrong_questions (错题)
plans (学习计划)         1 ─── N  plan_tasks (每日任务)
plan_tasks              1 ─── N  checkin_records (打卡记录, task+date 唯一)
pending_submissions (离线待提交队列，独立)
```

## 表结构

### 1. `categories` — 错题库分类（F-005）

| 字段 | 类型 | 必填 | 默认 | 约束 / 说明 |
| --- | --- | --- | --- | --- |
| id | INTEGER | 是 | — | PRIMARY KEY AUTOINCREMENT |
| name | TEXT | 是 | — | 分类名（用户自建） |
| created_at | INTEGER | 是 | — | 创建时间，epoch 毫秒 |

- 无额外唯一约束：**允许重名**（已确认）。
- 被 `wrong_questions.category_id` 引用。

### 2. `wrong_questions` — 错题（F-004 / F-006）

| 字段 | 类型 | 必填 | 默认 | 约束 / 说明 |
| --- | --- | --- | --- | --- |
| id | INTEGER | 是 | — | PRIMARY KEY AUTOINCREMENT |
| category_id | INTEGER | 是 | — | FK → categories.id，ON DELETE CASCADE |
| question_text | TEXT | 是 | — | 题目原文（OCR 识别 / 文字输入） |
| answer | TEXT | 是 | — | AI 答案 |
| knowledge_points | TEXT | 是 | — | 知识点，JSON 数组字符串 |
| similar_examples | TEXT | 是 | — | 相似例题，JSON 字符串 |
| pitfalls | TEXT | 是 | — | 容易踩的坑，JSON 字符串 |
| should_save | INTEGER | 是 | 1 | AI 是否建议收录，0/1，存档备查 |
| source_type | TEXT | 是 | — | 来源：'text' / 'photo' |
| created_at | INTEGER | 是 | — | 录入时间，epoch 毫秒 |

- 索引：`idx_wrong_questions_category` ON (`category_id`)。
- 设计决策（已确认）：`knowledge_points` / `similar_examples` / `pitfalls` 存 JSON TEXT，不拆子表——首版只按分类浏览，不按这些字段检索；后续若需知识点检索再迁移。
- 不存拍照原图（已确认 F-004）。

### 3. `plans` — 学习计划（F-007 ~ F-010）

| 字段 | 类型 | 必填 | 默认 | 约束 / 说明 |
| --- | --- | --- | --- | --- |
| id | INTEGER | 是 | — | PRIMARY KEY AUTOINCREMENT |
| exam_content | TEXT | 是 | — | 考试 / 目标内容 |
| ddl | TEXT | 是 | — | 截止日期，'YYYY-MM-DD' |
| raw_plan_json | TEXT | 是 | — | AI 原始返回（结构化计划），便于回溯 / 重拆解 |
| created_at | INTEGER | 是 | — | 采纳时间，epoch 毫秒 |

- 设计决策（已确认）：首版**只保留一份当前计划**，采纳新计划时事务删除旧计划及其任务再插入，不保留历史、不加 status 字段。
- 被 `plan_tasks.plan_id` 引用。

### 4. `plan_tasks` — 每日任务（F-010 / F-011）

| 字段 | 类型 | 必填 | 默认 | 约束 / 说明 |
| --- | --- | --- | --- | --- |
| id | INTEGER | 是 | — | PRIMARY KEY AUTOINCREMENT |
| plan_id | INTEGER | 是 | — | FK → plans.id，ON DELETE CASCADE |
| date | TEXT | 是 | — | 任务日期，'YYYY-MM-DD'（本地） |
| phase | TEXT | 否 | NULL | 所属阶段名 |
| title | TEXT | 是 | — | 任务内容 |
| sort_order | INTEGER | 是 | 0 | 同日任务排序 |

- 索引：`idx_plan_tasks_date` ON (`date`)；`idx_plan_tasks_plan` ON (`plan_id`)。
- 今日任务查询：`WHERE date = :today`，关联 `checkin_records` 取完成状态。

### 5. `checkin_records` — 打卡记录（F-012 / F-013）

| 字段 | 类型 | 必填 | 默认 | 约束 / 说明 |
| --- | --- | --- | --- | --- |
| id | INTEGER | 是 | — | PRIMARY KEY AUTOINCREMENT |
| task_id | INTEGER | 是 | — | FK → plan_tasks.id，ON DELETE CASCADE |
| date | TEXT | 是 | — | 打卡日期，'YYYY-MM-DD'（补卡时为历史日期） |
| status | TEXT | 是 | 'pending' | 三态：'pending' / 'partial' / 'done' |
| updated_at | INTEGER | 是 | — | 最后更新时间，epoch 毫秒 |

- 约束：`UNIQUE(task_id, date)`——每个任务每天一条记录。
- 索引：`idx_checkin_date` ON (`date`)。
- 设计决策（已确认）：`date` 在 `plan_tasks` 与本表各存一份（冗余），换取按日期查打卡 / 补卡时不必回连任务表。
- 打卡写入用 `INSERT OR REPLACE`（依赖 task+date 唯一），补卡即对历史 task+date 写入。

### 6. `pending_submissions` — 离线待提交队列（F-002 / F-008）

| 字段 | 类型 | 必填 | 默认 | 约束 / 说明 |
| --- | --- | --- | --- | --- |
| id | INTEGER | 是 | — | PRIMARY KEY AUTOINCREMENT |
| type | TEXT | 是 | — | 'qa' / 'plan' |
| payload_json | TEXT | 是 | — | 请求参数（文字等） |
| image_path | TEXT | 否 | NULL | 离线拍照时的本地临时图路径 |
| status | TEXT | 是 | 'pending' | 'pending' / 'failed' |
| retry_count | INTEGER | 是 | 0 | 已重试次数 |
| created_at | INTEGER | 是 | — | 创建时间，epoch 毫秒 |

- 索引：`idx_pending_status` ON (`status`)。
- 成功重试后：删除该行 + 删除 `image_path` 指向的临时文件。

## 索引汇总

| 索引名 | 表 | 字段 | 用途 |
| --- | --- | --- | --- |
| idx_wrong_questions_category | wrong_questions | category_id | 按分类列错题 |
| idx_plan_tasks_date | plan_tasks | date | 取今日任务 |
| idx_plan_tasks_plan | plan_tasks | plan_id | 取计划全部任务 |
| idx_checkin_date | checkin_records | date | 查历史打卡 / 补卡 |
| idx_pending_status | pending_submissions | status | 取待重试请求 |

## 事务（必须原子成功或失败）

- **采纳计划**：`DELETE FROM plan_tasks WHERE plan_id = :old` → `DELETE FROM plans WHERE id = :old` → `INSERT INTO plans ...` → `INSERT INTO plan_tasks ...`（批量），同一事务，失败全回滚。
- **录入错题（含新建分类）**：`INSERT INTO categories ...` → `INSERT INTO wrong_questions ...`，同一事务。
- **打卡**：`INSERT OR REPLACE INTO checkin_records ...`，单条，利用 task+date 唯一。

## 建表 SQL（供实现参考，以最终 SPEC 为准）

```sql
PRAGMA foreign_keys = ON;

CREATE TABLE categories (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE wrong_questions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  category_id INTEGER NOT NULL,
  question_text TEXT NOT NULL,
  answer TEXT NOT NULL,
  knowledge_points TEXT NOT NULL,
  similar_examples TEXT NOT NULL,
  pitfalls TEXT NOT NULL,
  should_save INTEGER NOT NULL DEFAULT 1,
  source_type TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE CASCADE
);
CREATE INDEX idx_wrong_questions_category ON wrong_questions(category_id);

CREATE TABLE plans (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  exam_content TEXT NOT NULL,
  ddl TEXT NOT NULL,
  raw_plan_json TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE plan_tasks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  plan_id INTEGER NOT NULL,
  date TEXT NOT NULL,
  phase TEXT,
  title TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  FOREIGN KEY (plan_id) REFERENCES plans(id) ON DELETE CASCADE
);
CREATE INDEX idx_plan_tasks_date ON plan_tasks(date);
CREATE INDEX idx_plan_tasks_plan ON plan_tasks(plan_id);

CREATE TABLE checkin_records (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  task_id INTEGER NOT NULL,
  date TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  updated_at INTEGER NOT NULL,
  UNIQUE (task_id, date),
  FOREIGN KEY (task_id) REFERENCES plan_tasks(id) ON DELETE CASCADE
);
CREATE INDEX idx_checkin_date ON checkin_records(date);

CREATE TABLE pending_submissions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT NOT NULL,
  payload_json TEXT NOT NULL,
  image_path TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  retry_count INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
);
CREATE INDEX idx_pending_status ON pending_submissions(status);
```

## 功能与查询对照

| 功能 | 涉及表 | 主要查询 / 写入 |
| --- | --- | --- |
| F-005 新建分类 | categories | INSERT |
| F-004 录入错题 | categories, wrong_questions | 事务：INSERT categories（如需）+ INSERT wrong_questions |
| F-006 按分类看错题 | categories, wrong_questions | SELECT 分类列表；SELECT WHERE category_id 列表；SELECT WHERE id 详情 |
| F-007~F-010 生成 / 采纳计划 | plans, plan_tasks | 事务：删旧 + 插新 plans + 批量插 plan_tasks |
| F-011 今日任务 | plan_tasks, checkin_records | SELECT plan_tasks WHERE date=today LEFT JOIN checkin_records |
| F-012 打卡 | checkin_records | INSERT OR REPLACE（task+date） |
| F-013 打卡记录 / 补卡 | checkin_records, plan_tasks | SELECT WHERE date 范围；INSERT OR REPLACE 历史日期 |
| F-002/F-008 离线重试 | pending_submissions | INSERT 失败请求；SELECT WHERE status='pending' 重试；成功 DELETE + 删临时图 |

## 仍待确认

- 各表是否需要 `updated_at` 之外的审计字段（首版默认不需要）。
- `plans` 覆盖时是否永远物理删除，还是后续需要软删除归档（首版确认物理删除，后续 F-021 可能调整）。
- 离线队列的最大保留时长与重试上限，留待 SPEC。
