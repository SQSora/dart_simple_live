# 参与开发

这份文件写给想提 PR 的人；在仓库里工作的 AI 代理与开发者请先读 [AGENTS.md](AGENTS.md)，那里有模块结构、UI 约定与构建细节，本文只保留流程。

## 环境

Flutter 版本由 [.fvmrc](.fvmrc) 固定，统一用 [fvm](https://fvm.app)：

```bash
fvm install
fvm flutter pub get
```

首次构建会通过 Dart hooks 编译 `packages/dart_quickjs/third_party/quickjs-ng` 的 C 源码（需要 C 工具链），耗时较长，属正常现象。

## 提交前必须过的检查

和 CI（[.github/workflows/ci.yml](.github/workflows/ci.yml)）、发版工作流跑的是同一套命令：

```bash
fvm flutter analyze                                  # 根目录，已排除 packages/**
fvm flutter test                                     # 单元 / widget 测试
fvm dart analyze packages/simple_live_core --no-fatal-warnings   # core 单独检查
```

说明：

- 根目录 `analyze` 按 `analysis_options.yaml` 排除了 `packages/**`，**不要**指望它检查 core。
- 不要进 `packages/simple_live_core` 单独 `pub get`：core 的 `pubspec.yaml` 仍声明 GitHub 源，独立解析会去访问 GitHub；根 `pubspec.yaml` 的 `dependency_overrides` 已把它指向本地 `packages/dart_quickjs`。
- `integration_test/` 下的用例依赖真机、网络或直播状态，不进 CI；改到相关逻辑时本地手动跑。

## 提 PR

1. 从 `master` 切分支，一个 PR 只做一件事。
2. 描述里写清：改了什么、为什么、怎么验证的。涉及平台协议（哔哩哔哩 / 斗鱼 / 虎牙 / 抖音）的改动，附上复现与验证方式。
3. 不要提交：`android/key.properties`、密钥库文件、任何 Cookie / token、个人抓包数据。
4. 不要为了过检查而放宽检查：`analysis_options.yaml` 的排除项、`--no-fatal-warnings` 这类参数改动，需要单独说明理由。

## 平台协议注意事项

各平台的签名与播放地址会不定期变化，改动集中在 `packages/simple_live_core/lib/src/<平台>_site.dart`：

- 请求参数要**自洽**：`User-Agent` 声称的浏览器与 `browser_name` / `browser_version` / `engine_version` 必须对得上，平台风控首先看这几个字段是否一致。
- 签名脚本（`lib/src/scripts/`）是打包进来的第三方 JS，改动风险高，尽量只动调用侧。
- 接口失败时请保留可见的错误提示，不要静默返回空列表——空列表和「加载失败」在界面上必须能区分。
