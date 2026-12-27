# Live a Life! — zak 独立版 iOS MVP

原生 SwiftUI，iOS 17+，零第三方依赖。只做一条核心闭环，砍掉一切非核心：

1. **选瞬间**：一次选最多 9 张照片/视频（PhotosPicker 多选），可删，顺序即书页顺序。
2. **语音谈心**：点按录音，原声文件直接存进本地库；端侧语音转文字（Speech，按系统 locale，中英都支持），转写可编辑；打字备选。AI 只做一件事——根据你刚说的话提**一个**自然追问，绝不编造/暗示新事实、绝不翻转否定；追问可朗读、可静音；可再答一轮或直接成书。
3. **形成电子书**：一页一故事，全屏媒体轮播 + 你的原话成文（可手改，手改永不被覆盖）+ 原声播放 + 日期；书架只列已成页；本地持久化（文件 + JSON），强退重开还在。

不做：账号、云同步、社交、分享、设置中心、多页新手引导、订阅、统计。唯一的设置入口是右上角钥匙图标里的 API key 页。

## 设计

zak 自己的方向，不抄 Afterglow：编辑杂志感、照片为先、暖纸面（固定浅色，像一页印好的书，深色模式下也不变）+ 深墨字 + 陶土红点缀，大号衬线宣言 “I was here. I lived.”，全英文 UI，一屏一个主动作。录音时有呼吸波形、电平与计时、明确的停止按钮；权限被拒友好降级到打字；成书有触感反馈；支持 Dynamic Type 与 VoiceOver 基本标签。

## 隐私边界

- 照片、视频、原声**永远只在本机**（App 沙盒 `Documents/LiveALifeLibrary/`）。
- DeepSeek 追问是**可选**的：用户在 App 内自填 API key（存 Keychain），并打开明示同意开关后，才发送**转写文字**；不发照片/视频/原声。
- 无 key、未同意、请求失败、或 AI 追问未通过真实性护栏时，自动用本地引导问题，并诚实标注 “made on this iPhone”，不假装 AI。
- 代码里没有任何真实 key。

## 工程结构

```
LiveALife.xcodeproj/          手写工程（app + 单元测试 + UI 测试三个 target）
LiveALife/
  LiveALifeApp.swift          入口
  ContentView.swift           首页：宣言 + 书架 + Begin a page
  ComposeView.swift           核心闭环：选图 → 谈心 → 追问 → 成书
  ReaderView.swift            书页：媒体轮播 + 原话 + 原声 + 手改
  Components.swift            MediaView / 波形 / API key 页
  Models.swift                StoryPage / MediaItem / StoryAssembler
  LibraryStore.swift          本地持久化（幂等 upsert，强退不丢）
  AudioRecorder.swift         原声录制 + 原声回放
  SpeechService.swift         端侧转写 + 追问朗读
  FollowUpService.swift       本地追问 + 真实性护栏 + DeepSeek Flash 客户端
  KeychainStore.swift         API key 存 Keychain
  Theme.swift                 暖纸面主题 / 按钮 / 触感
  Info.plist                  麦克风与语音识别权限文案
  Assets.xcassets/            AppIcon（1024 占位图）+ AccentColor
LiveALifeTests/               单元测试：成书组装、持久化往返、幂等重试、追问护栏
LiveALifeUITests/             UI smoke test
.github/workflows/ios.yml     GitHub Actions：模拟器 build+测试、打包 unsigned IPA
```

## 用 Xcode 打开编译

1. 双击 `LiveALife.xcodeproj`（Xcode 15+）。
2. 选 `LiveALife` scheme，选模拟器或真机，Run。
3. 真机运行需在 Signing & Capabilities 里选自己的 Personal Team（免费 Apple ID 即可，7 天有效）。

## 用 GitHub Actions 出 IPA（给 iloader 自签）

1. 把本目录推到一个 GitHub 仓库（`.github/workflows/ios.yml` 已就位）。
2. Actions 里手动 Run workflow（或 push 触发）：`test` job 跑模拟器 build + 单元测试，`ipa` job 产出 `LiveALife-unsigned-ipa` artifact。
3. 下载 artifact 里的 `LiveALife-unsigned.ipa`。
4. Windows 上用 iloader：关 VPN → 登录 Apple ID（如遇拒绝先 Reset Anisette State 再重启）→ Import IPA 选这个文件 → 装完在 iPhone 上信任开发者并开启开发者模式。免费自签 7 天过期，到期用 iloader 刷新重装。

## API key 填法

App 首页右上角钥匙图标 → 粘贴自己的 DeepSeek API key → 打开 “Send my words (text only)…” 同意开关 → Save。模型固定 `deepseek-flash`（`FollowUpService.swift` 里 `DeepSeekClient.model`，如账号模型名不同改这一处即可）。

## 已知限制

- 本包在 Linux 上编写，未在本机编译；首次编译请以 Mac / GitHub Actions 结果为准。
- 转写在停止录音后进行（不是边说边出字），换取录音文件与转写的可靠性；转写失败不丢原声，可打字补齐后成书。
- 端侧转写依赖系统 locale 的语音模型；个别语言/设备可能走 Apple 语音服务或不可用，此时降级为打字。
- 媒体顺序 = 选择顺序，可删除，不支持拖拽调序。
- 放弃一页（Close）时，已导入的媒体/原声文件会留在本地库成为孤儿文件（MVP 取舍，不影响书架）。
- 固定暖纸面浅色主题，不跟随系统深色模式（刻意设计）。
