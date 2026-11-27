## Agent skills

### Issue tracker

Issues and specs for this repo live as GitHub issues, driven with the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The five canonical triage roles, each label string equal to its role name (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one shared `CONTEXT.md` at the repo root, with architecture decisions in `docs/adr/`. See `docs/agents/domain.md`.


## Skill 使用规范

根据任务复杂度、需求明确程度和修改风险，选择适当的 Skill，不要机械地执行完整开发流程。

- 需求不明确的新项目：使用 grill-me。
- 涉及现有项目的重大功能或架构决策：使用 grill-with-docs。
- 需要探索和比较设计方案：使用 brainstorming 或 prototype。
- 已明确需求的复杂开发任务：使用 writing-plans。
- 已有实施计划：使用 executing-plans，必要时使用 subagent-driven-development。
- Bug 排查：使用 systematic-debugging。
- 核心业务逻辑开发：优先使用 TDD。
- 跨 Agent 任务交接：使用 handoff。
- 完成实际开发任务前：使用 verification-before-completion。

对于简单、低风险且需求明确的修改，直接实施并验证，不进行重复的需求访谈，不编写冗长的设计文档或实施计划。

避免重复调用功能相近的 Skill。能够通过代码、文档及测试获得的信息自行调查，只向用户询问必须由用户决定的问题。

优先保证开发质量、可维护性与实际验收，同时控制 Token 消耗和执行时间。在遵守已安装 Skill 的强制流程要求的前提下，选择满足任务需求的最轻量工作流程。