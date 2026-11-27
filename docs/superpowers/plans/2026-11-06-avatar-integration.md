# 大肥鱼接入与动作预览 Implementation Plan

**Goal:** 接入大肥鱼及可复用形象控制、预览和触摸。
**Architecture:** 私有运行包含展示清单；React页签与独立控制器调用现有Cubism包装层。
**Tech Stack:** Python、React、TypeScript、Cubism WebSDK。
**Spec:** ../specs/2026-11-06-live2d-design.md

## Tasks
- [ ] 1 资源整理：无版权夹具失败测试→运行包生成器→测试通过→真实Core验证。
- [ ] 2 控制器：状态清除/互斥/取消/切换竞态失败测试→实现→回归。
- [ ] 3 UI与SDK：页签、持久选择、输入映射、触摸、加载隔离→构建与运行展示。
- [ ] 4 完整审核：测试、构建、typecheck对比基线、真实动作截图。

## Review Focus
参数残留、旧回调、拖动误触、口型被表情覆盖、资源与SDK不兼容。
