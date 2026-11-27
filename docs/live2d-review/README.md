# MoriMate Live2D 技术审查基线

快照日期为 2026-11-27。应用通过 FastAPI 提供 `backend/live2d-models/`，浏览器、Electron 和 macOS WebKit 共用 React 界面与 Cubism Web SDK。形象选择按客户端保存，首次默认 Hiyori。本目录为审查提供配置副本，应用仍从原有运行目录加载。

## 制作与版本

- 琴寄文乃以原作半身立绘为基础，在 Krita 拆层并补绘转头、眨眼和双臂姿态露出的区域。KRA 保留可编辑图层，经分层 PSD 导入 Cubism。Cubism 负责网格、变形器、九点头姿、表情、双臂姿态和物理绑定，并导出 MOC3、2048 纹理及配套 JSON。
- [installed](installed/) 对应本机 `backend/live2d-models/fumino/` 的当前入口。它引用 v12b 的 MOC3、纹理和显示信息，沿用早期物理文件，提供五个表情组合。其入口没有声明 Motion，展示清单的动作、姿态和外观列表为空。
- [candidate-v12b](candidate-v12b/) 保留独立审查候选的完整数值配置。它使用与本机入口同哈希的 MOC3 和纹理，另外登记双姿态、头手命中区及 60 fps 六组物理。动作曲线为 30 fps，待机 6 秒循环、摸头 2 秒、碰手 2.4 秒。候选 JSON 的相对目录结构可直接与授权的模型二进制配对。
- 共用 v12b 二进制的 SHA-256 为 `f20ebe588114f81fcb8deebda9f0abacbabe50b6ee971c3946ebb58477b63678`（MOC3）和 `0dd532656e527e7491f8230bb404066fd2fb9e2d4fff318c29ce7838095296b5`（纹理）。

## 参数与运行时

| 功能 | 绑定与驱动 |
| --- | --- |
| 头与身体 | `ParamAngleX/Y/Z` 驱动九点头姿。SDK 叠加拖动姿态、`ParamBodyAngleX` 和 `ParamBreath`。候选以 `ParamPose` 在交叠双手和双臂分开间切换，应用插值 250 ms。 |
| 眨眼、表情与口型 | `EyeBlink` 绑定 `ParamEyeLOpen`、`ParamEyeROpen`，闭眼笑还写入左右 `ParamEye*Smile`。笑容用 `ParamMouthForm`，脸红用 `ParamCheek`。音频 RMS 单独驱动 `LipSync` 的 `ParamMouthOpenY`。 |
| 跟随视线 | 文乃用 `ArtMesh52`、`ArtMesh46` 的投影中点作为眼位，偏移写入 `ParamEyeBallX/Y`，远距离回中。浏览器使用页面鼠标，macOS 本机主人窗口还可接收 WebSocket 全局坐标。原生壳从 Swift 桥接坐标。 |
| 物理 | 候选以头部角度驱动刘海、后发、侧发、发辫、发带、袖口。发带另取发辫输出。物理在展示参数覆盖之后、口型叠加之前计算。每条输入权重及摆链顶点见两套 `fumino.physics3.json`。 |

- [形象选择与入口](../../desktop/src/renderer/src/companion/avatar-panel.tsx) 加载 `presentation.json`，并隔离过期的异步加载。[展示状态](../../desktop/src/renderer/src/companion/avatar-controller.ts) 每帧从模型默认值组合外观、姿态、表情及动作停留值。
- [动作与表情运行时](../../desktop/src/renderer/src/companion/avatar-runtime.ts) 管理预览、点触、聊天表情和动作参数占用。[Cubism 帧循环](../../desktop/src/renderer/WebSDK/src/lappmodel.ts) 按动作、眨眼、表达式、拖动、呼吸、展示覆盖、物理、口型、姿态更新模型。[遮罩分配](../../desktop/src/renderer/WebSDK/src/renderer-mask-budget.ts) 按独立裁切组数增配缓冲区。
- [视线映射](../../desktop/src/renderer/src/companion/fumino-gaze.ts)、[页面接线](../../desktop/src/renderer/src/companion/Companion.tsx)、[后端取点](../../backend/src/open_llm_vtuber/companion/cursor.py) 和 [原生窗口桥接](../../native/DesktopPet/Sources/DesktopPetCore/NativeWindowController.swift) 可一起审查。[资源检查工具](../../tools/prepare_avatar.py) 核对引用路径，按本地大肥鱼源包生成展示清单。

## 视觉复核

本地 v12b 记录在 Cubism Core 5.0 检查了 92 个 drawable、26 个参数及 36 组头姿与表情组合，几何值有限。用户视觉认可、换装绑定、动态复核和 30 分钟连续聊天仍待确认。

- 在 350 和 500 CSS 像素逐项检查左右斜向头姿时的刘海与上眼睑交界。v12b 针对转头中半闭眼做过调整，重点观察遮罩是否连续、抬头时下颌与颈部是否出现浅色双边，以及鬓发与画面右肩间的空隙。
- 在双臂分开姿态检查画面右侧红发带至腰带间的衣料接缝，再往返转头观察发辫与发带的响应顺序和摆幅。候选袖口物理已分别绑定两姿态，运行入口仍使用旧物理。
- 核对闭眼笑叠加脸红和连续口型时的变形，再测试点击头手、动作结束恢复、拖动和同一窗口缩放。候选中有动作和命中区的数值记录，验证时应明确使用哪一套配置。

## 外部复现与本机资源

- Hiyori 可按 [安装说明](../../README.md#首次安装--复现) 从 [固定的官方样例来源](../../config/assets.json) 获取，同一入口也用于获取公开语言模型及语音引擎。前端构建命令为 `npm --prefix desktop run build`，启动命令为 `.venv/bin/python scripts/run_local.py --web`。模型安装条款见 [Live2D 样例许可](../../backend/LICENSE-Live2D.md)。
- 文乃完整运行还需 `backend/live2d-models/fumino/fumino-refined.moc3` 与 `fumino-refined.2048/texture_00.png`。文乃早期 `fumino-expressions*`、大肥鱼运行包、其他本机样例的模型与纹理均留在本机。文乃的 KRA、PSD、CMO3、原作图像及视觉对照记录保存在相邻素材工作区。候选编辑工程为 `live2d/review/task3-work/blink-fringe-v12b/fumino-v12b-EDITOR.cmo3`，候选运行目录为 `live2d/review/task3-runtime-20261113/candidate/`，路径相对于文乃资料包。
- 文乃本机语音的权重、原作参考音和对应配置，以及用户人格、聊天数据库、屏幕记录、凭据和构建产物保留在本机或相邻工作区。公开分支的语音配置沿用既有设置。
