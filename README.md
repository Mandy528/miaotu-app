# 喵途（项目根目录）

喵途是一款手机端学习小助手。本目录存放文档与源码仓库，是项目的统一入口。

## 目录用途

| 路径 | 用途 |
| --- | --- |
| `docs/facts/` | 产品唯一事实文档：只保存已经确认的产品信息 |
| `docs/Spec/` | 每次开发任务的 SPEC（需求规格说明书） |
| [docs/工程规则.md](docs/工程规则.md) | 工程规则的唯一正文 |
| [DESIGN.md](DESIGN.md) | 界面设计唯一标准：颜色、字体、组件、页面骨架、IP 与动效 |
| `src/` | 应用源码，独立的 Git 仓库（主分支 `main`） |
| 根目录 `.git/` | 文档仓库（本地 `main` → 远端 `docs` 分支），管理 `README.md`、`AGENTS.md` 与 `docs/` |
| [AGENTS.md](AGENTS.md) | AI 开始工作时的阅读入口 |

## 文档入口

- 产品是什么、怎么用、有哪些规则：见 `docs/facts/` 下对应主题的事实文档。
- 工程上怎么协作、分支与验收怎么做：见 [docs/工程规则.md](docs/工程规则.md)，其他文件只引用、不复制。
- 界面长什么样、用什么颜色字体组件：见 [DESIGN.md](DESIGN.md)。
- 本次要开发什么：见 `docs/Spec/` 下对应任务的 SPEC。
- AI 工作流入口：见 [AGENTS.md](AGENTS.md)。

## 当前状态

- 已建立目录结构、文档入口与工程规则。
- 产品细节仍在讨论中，事实文档随讨论结果逐步补充。
- `src/` 已初始化为独立 Git 仓库（`main` 分支），已配置远端 `https://github.com/Mandy528/miaotu-app.git` 并完成首次同步；技术方案尚未确定，暂无源码。
- 根目录已初始化为独立文档仓库（本地 `main` 分支），管理 `README.md`、`AGENTS.md` 与 `docs/`；远端同为 `https://github.com/Mandy528/miaotu-app.git`，推送到 `docs` 分支。

## 版本管理说明

- `src/` 的提交与远端同步只覆盖该仓库内的文件，远端分支为 `main`。
- `docs/` 与根目录管理文件由根目录的独立 Git 仓库管理，`src/` 在该仓库中被忽略，远端分支为 `docs`。
- 两个本地仓库指向同一个远端仓库的不同分支：源码 `main`、文档 `docs`，互不覆盖。
