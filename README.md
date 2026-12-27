# 喵途 MiaoTu · AI 学习助手

> 一款用 **Flutter** 开发的跨端备考学习 App：把「AI 答疑 → 备考计划 → 每日打卡 → 错题库」接成一条完整闭环。数据纯本地 SQLite 存储，无需注册；AI 走用户自配的 OpenAI 兼容接口（默认接入智谱 GLM），API Key 加密保存在本机。

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart)](https://dart.dev)
[![Platform](https://img.shields.io/badge/platform-Android-3DDC84?logo=android)](https://developer.android.com)
[![Version](https://img.shields.io/badge/version-1.7.0%2B18-blue)](https://github.com/Mandy528/miaotu-app/releases)
[![Tests](https://img.shields.io/badge/tests-190%2B-success)]()

- 📱 **真机录屏演示（2 分 20 秒）**：<https://www.bilibili.com/video/BV1BTSuzAE5t>
- 🖱️ **免安装可交互原型**：直接用浏览器打开本仓库的 [`showcase/interactive-demo.html`](showcase/interactive-demo.html)（高保真原型，内置示例数据，无需联网）
- 🗺️ 功能流程图：[`showcase/flow.html`](showcase/flow.html)

---

## 这是什么

喵途面向**有明确考试目标和截止日期的备考学生**（考研、考公、四六级、教资等）。它不是又一个搜题工具，而是覆盖「卡住 → 解答 → 沉淀错题 → 制定计划 → 每天执行打卡 → 复习回顾」的学习闭环：

1. **刷题卡住的晚上**：文字或拍照提问，拿到「答案 + 知识点 + 相似例题 + 易错点」结构化讲解，一键收进自建分类的错题库。
2. **距离考试还有几周**：只填考试内容和周期，AI 生成阶段化计划；预览、就地编辑到满意再采纳，首页自动出现今日任务，晚上三态打卡。
3. **方向还没想清楚**：在「方向咨询」里聊「该考研还是考公」，得到四段式建议，一键转成计划需求并自动预填。

## 功能一览（v1.7.0 全部已实现）

| 模块 | 核心能力 |
| --- | --- |
| **AI 答疑** | 文字 / 拍照 / 相册多模态提问（不依赖独立 OCR）；固定五要素回答；生成中、失败、离线态完整；断网题目进入本地待提交队列，联网自动重试 |
| **错题库** | 用户自建分类；分类 → 题目列表 → 题目详情；只存文本不存原图；复习、重分类、删除、标记「已掌握」 |
| **备考计划** | AI 生成阶段 + 任务 + 日期区间；采纳前可预览/编辑；事务化拆解为每日任务；覆盖旧计划二次确认；支持按完成情况自动重排、手动改期/增删改（已打卡任务锁定） |
| **今日打卡** | 完成 / 部分完成 / 未完成三态；历史记录、累计统计、补卡与改卡；区间日历视图 |
| **方向咨询** | 对话式四段回答（结论 / 路径 / 节点 / 误区），仅最新一条可「用它生成计划」，预填跳转、截止日仍由用户选择；对话不落库 |
| **复习笔记** | 拍照/粘贴资料生成结构化笔记（标题 + 分节要点 + 关键词），可编辑、保存、关键词搜索、删除 |
| **每日提醒** | 本地通知、自定义时间；当天全部完成则不提醒，文案带未完成数量 |
| **体验体系** | 底部 5 Tab；全站长按选中 + 上下文操作条；区间选择日历；首页流光卡与成体系动效；完整设计令牌（颜色/字号/间距/组件） |
| **AI 配置** | base_url / model / api_key 可配，测试连接、实际请求地址展示、恢复默认；Key 用 `flutter_secure_storage` 加密，不硬编码、不入仓库；未配置时自动使用 Mock AI 并明确标注 |

## 界面截图

| 首页三态打卡（0/1 → 1/1 即时联动） | 拍照多模态提问 |
| --- | --- |
| ![](showcase/screenshots/01-home-partial.jpg) | ![](showcase/screenshots/03-photo-asking.jpg) |
| ![](showcase/screenshots/02-home-complete.jpg) | ![](showcase/screenshots/04-qa-probability.jpg) |

| AI 五要素解答（知识点 / 坑 / 录入） | 计划预览（可就地编辑） |
| --- | --- |
| ![](showcase/screenshots/05-qa-knowledge.jpg) | ![](showcase/screenshots/06-plan-preview.jpg) |

| 区间周期日历 | 错题库详情 |
| --- | --- |
| ![](showcase/screenshots/07-range-calendar.jpg) | ![](showcase/screenshots/08-wrongbook-detail.jpg) |

| 方向咨询四段回答 → 一键转计划 | AI 配置（Key 密文掩码） |
| --- | --- |
| ![](showcase/screenshots/09-direction.jpg) | ![](showcase/screenshots/10-ai-config.jpg) |

| 错题复习 | 打卡记录与累计统计 |
| --- | --- |
| ![](showcase/screenshots/11-review.jpg) | ![](showcase/screenshots/12-checkin-records.jpg) |

## 技术栈

- **框架**：Flutter（Dart 3），当前交付 Android（可扩展 iOS）
- **状态管理 / 路由**：flutter_riverpod 3、go_router
- **本地存储**：sqflite（带版本化迁移脚本 + 迁移测试）、shared_preferences、flutter_secure_storage
- **网络**：dio（OpenAI 兼容协议，统一错误归一 / 重试退避 / 诊断日志）
- **其他**：image_picker（拍照/相册）、flutter_local_notifications（本地提醒）、lucide_icons、material_ui

## 工程亮点（面试重点）

1. **SPEC 驱动的完整研发流程**：每个里程碑先冻结需求规格（范围 / 不做什么 / 逐条可判定的验收标准 AC），研发按 SPEC + 设计令牌实现，测试独立对照 AC 真机验收并输出分级问题清单，Git 管理按固定提交合并、打标签、维护版本记录与回退索引。
2. **严格的分支模型**：`main`（只在整版验收后前进）→ `release/x.y.z` → `feature/*`，每个功能独立 Git worktree 并行开发；`--no-ff` 保留合并记录，标签始终指向 main 合并提交。12 天内迭代 11 个里程碑、12 个发布标签（`v0.1.0` … `v1.7.0`，含未发布版本归档）。
3. **可演进的本地数据库**：从 6 张表起步，随版本增量迁移（错题掌握字段、`notes` 表与 `idx_notes_updated` 索引等），每个迁移都有自动化测试覆盖「旧库升级」路径。
4. **离线优先与可靠性**：断网提问进入 SQLite 待提交队列，网络恢复自动重试；429 限流按 1s/3s/8s 退避；失败按七类归一为可读文案与错误卡。
5. **真实大模型联调踩坑闭环**：`thinking` 参数导致空回答 → 统一显式关闭；JSON 被 Markdown 围栏包裹 → `response_format: json_object` + 剥围栏双保险；免费模型 429 → 按实测选模型与退避策略。详见版本记录。
6. **质量门禁**：`flutter analyze` 无 error；190+ 自动化测试覆盖业务流程、数据库迁移、AI 解析、离线队列与交互；Release 包在华为 nova 8（HarmonyOS）等真机完成验收。
7. **安全意识**：API Key 仅存本机加密存储，仓库中没有任何密钥；`.gitignore` 排除构建产物与签名材料；截图中的 Key 均为掩码状态。

## 快速开始

```bash
# 环境：Flutter 3.x（Dart 3）
flutter pub get
flutter run            # 连接 Android 真机/模拟器

# 静态检查与测试
flutter analyze
flutter test
```

首次启动未配置 AI Key 时自动使用 **Mock AI**，可完整体验全部流程；在「我的 → AI 配置」填入自己的 OpenAI 兼容 `base_url` / `model` / `api_key` 后即可切换真实模型（Key 加密保存在本机）。

## 目录结构

```
lib/
├── app/            # 应用入口、路由、依赖装配
├── core/           # 网络(AI 客户端)、数据库、存储、UI 基础组件、提交队列
└── features/       # home / plan / qa / wrong_book / notes / reminder / profile / submission
test/               # 19 个测试文件、190+ 用例（含数据库迁移与 Fake HTTP 适配器）
showcase/           # 免安装交互原型、功能流程图、README 截图
```

## 版本历程（摘要）

| 版本 | 里程碑 | 内容 |
| --- | --- | --- |
| 0.1.0 | M1 | 五 Tab 骨架、SQLite 底座、AI 配置、Mock AI |
| 0.2.x | M2 | 备考主流程：生成 → 预览编辑 → 采纳 → 今日任务 → 三态打卡 → 补卡 |
| 0.3.0 | M3 | 拍照/文字答疑、五要素解答、错题库与自建分类 |
| 1.0.0 | M4 | 离线排队自动重试、错误态与引导、P0 全量验收 |
| 1.1.0 | M5 | 每日提醒与本地通知 |
| 1.2.1 | M6 | 错题复习、掌握标记与整理（1.2.0 未发布，缺陷由 1.2.1 取代） |
| 1.3.1 | M7 | 计划自动重排、改期/编辑/删除（1.3.0 未发布，由 1.3.1 取代） |
| 1.4.0 | M8 | 复习笔记生成/编辑/搜索/删除，新增 `notes` 表迁移 |
| 1.5.0 | M9 | 方向咨询四段回答，一键转计划 |
| 1.6.0 | M10 | 区间日历、全站长按操作条、快捷录入、动效体系 |
| 1.7.0 | M11 | 真实 AI 接入（dio + 按 Key 装配 + 失败归一 + 诊断日志） |

> 完整的功能范围、合并提交、标签、测试机型与验收结论见仓库 `docs` 分支的 [`docs/版本记录.md`](https://github.com/Mandy528/miaotu-app/tree/docs/docs) 与 Git Tags。

## 作者

Mandy528 · GitHub：[@Mandy528](https://github.com/Mandy528)

> 面试联系信息（姓名 / 邮箱 / 简历链接）可在此补充。
