# 轻语输入法 · QingyuInput

<img src="docs/icon.svg" width="72" align="right" alt="Qingyu Input icon">

一个为 macOS 重新实现输入体验的本地中文拼音输入法原型。使用开源的 [librime](https://github.com/rime/librime)、[雾凇拼音](https://github.com/iDvel/rime-ice) 与 [万象 LTS 语法模型](https://github.com/amzxyz/rime-wanxiang-data)，输入法外壳、候选栏、内联预览、大小写按键与本地个性化重排均为本项目源码。

当前版本：**0.1.2**。没有广告、账号、弹窗、云同步或联网代码。

> 这是可试用的个人原型，不是完整商业输入法的替代品。当前构建目标为 Apple Silicon / macOS 15，使用临时签名；仓库不包含 Apple 公证安装包。

## 已实现

- 原生 `InputMethodKit` 输入法，不依赖 Electron、Python 运行时或第三方输入法客户端。
- 输入框内联中文预览与不抢焦点的 AppKit 候选窗；每页九个候选。
- 雾凇拼音大词库、纠错规则与万象 LTS 本地语法评分。
- 局部/整句组合。数字可选当前页候选；选择长词前半段后，还能继续确认余下音节。
- `Shift` + 字母直接输出大写，不必先切英文；轻点 `Shift` 切换轻语内部中英文模式。
- 本地个性化：记录拼音到选词、前文到后继词、字级搭配；数据只写入用户自己的 `~/Library/Rime`。
- 中文模式空闲时 `0–9` 正常输出阿拉伯数字；组字时 `1–9` 才用于选词。
- 菜单栏采用黑色圆角底、白色“语”字的原生风格图标，菜单栏、输入法菜单与切换浮层共用同一资源。
- `Tools/repair_sandbox_caches.py`：修复升级输入法后，微信、钉钉、Office、WPS 等已运行的沙盒应用仍读取旧输入源缓存的问题。

## 从源码构建

要求：macOS、Apple Command Line Tools（`swiftc` / `clang`）、Git，以及 Homebrew 安装的 librime 1.17 与动态依赖。

```bash
brew install librime
git clone https://github.com/Lison-L/QingyuInput.git
cd QingyuInput

# rime-ice 是体积较大的上游词库，不重复提交到本仓库。
git clone --depth 1 https://github.com/iDvel/rime-ice.git /tmp/rime-ice
bash build.sh /tmp/rime-ice
```

`build.sh` 会编译 Rime C 桥接与 Swift 原生外壳、运行图标生成器、复制 GPL rime-ice 运行时资源、执行临时签名并输出 `build/QingyuInput.app`。图标在构建时由 `Tools/make_icon.swift` 生成，不在 Git 中保存二进制图像。

构建脚本默认 Homebrew 前缀为 `/opt/homebrew`；Intel Homebrew 可用 `HOMEBREW_PREFIX=/usr/local bash build.sh …`，但仓库尚未提供 Intel 成品验证。

## 本地开发安装

```bash
mkdir -p "$HOME/Library/Input Methods" "$HOME/Library/Rime"
ditto build/QingyuInput.app "$HOME/Library/Input Methods/QingyuInput.app"

# 让轻语采用九候选、语法模型及 Shift 路由设置。
cp config/default.custom.yaml config/rime_ice.custom.yaml "$HOME/Library/Rime/"

# 万象 LTS 语法模型（约 366 MB，CC BY 4.0），不属于本仓库源码。
curl -L --fail --output "$HOME/Library/Rime/wanxiang-lts-zh-hans.gram" \
  https://github.com/amzxyz/RIME-LMDG/releases/download/LTS/wanxiang-lts-zh-hans.gram

codesign --verify --deep --strict build/QingyuInput.app
open -g "$HOME/Library/Input Methods/QingyuInput.app"
```

然后在“系统设置 → 键盘 → 文字输入 → 编辑”中添加“轻语拼音”。升级已安装版本后如某个沙盒客户端仍不识别输入源，退出重开该客户端；也可在安装程序或维护脚本中运行：

```bash
python3 Tools/repair_sandbox_caches.py
```

该脚本只清理缺少轻语或早于已安装 `Info.plist` 的 `com.apple.IntlDataCache.le*` 缓存，不修改文档、学习数据或 Rime 用户词库。

## 按键

| 按键 | 行为 |
| --- | --- |
| 普通字母 | 输入拼音，内联显示当前整句/词组预览 |
| `空格` / `1–9` | 组字时上屏高亮项或对应候选 |
| `←` `→` / `Tab` | 在当前页候选间移动高亮 |
| `↑` `↓` / `PageUp` `PageDown` | 翻页 |
| `Backspace` | 修改正在输入的拼音 |
| `Return` | 未部分选词时输出原始字母；已部分确认时确认当前项 |
| `Esc` | 取消组字 |
| `Shift` + 字母 | 直接输出大写字母 |
| 轻点 `Shift` | 切换轻语内部中/英模式 |
| 空闲时 `0–9` | 输出普通阿拉伯数字 |
| `CapsLock`、`Control+Space`、菜单栏输入菜单 | 由 macOS 输入源机制处理 |

## 个性化与数据位置

- `~/Library/Rime/qingyu-learning.json`：本项目实现的本地统计，包含拼音到选词、短上下文到后继词与字级搭配。
- `~/Library/Rime/rime_ice.userdb/`：Rime 自己的用户词典，用于记住选择过的词。
- `~/Library/Rime/default.custom.yaml`、`rime_ice.custom.yaml`：本项目使用的 Rime 参数。
- `~/Library/Rime/build/`：可重建的编译产物，不需要备份。

备份个人习惯时，在退出轻语后复制上述 JSON、用户词典和两个自定义 YAML。不要在两台同时使用中的 Mac 间直接实时共享二进制 `userdb`，可能发生 LevelDB 写入冲突。

## 目录

| 路径 | 内容 |
| --- | --- |
| `Sources/RimeBridge.[ch]` | librime 版本化 C API、插件、会话、候选遍及与提交 |
| `Sources/QingyuCore.swift` | Rime 初始化、用户目录、输入模式存储 |
| `Sources/InputController.swift` | IMK 控制器、键码映射、内联标记、选词、翻页、大小写 |
| `Sources/CandidatePanel.swift` | 不抢焦点的 `NSPanel` 与自绘候选栏 |
| `Sources/Reranker.swift` | 完全本地的个性化重排与 JSON 持久化 |
| `Resources/` | `Info.plist` 与中英文本地化名称；图标由代码在构建时生成 |
| `config/` | 对 rime-ice 的本地化补丁 |
| `Tools/` | 图标生成器、沙盒输入源缓存修复脚本 |
| `THIRD-PARTY-NOTICES.md` | 第三方归属与许可说明 |

## 已知边界

- 当前仅在 Apple Silicon / macOS 15.7.5 真实测试，未提供 Intel 或较旧 macOS 的通用二进制。
- 没有设置窗口、主题、云同步、跨设备合并、双拼图形化切换或神经网络大模型。
- 通用语境主要评分当前一串拼音内的候选；跨已上屏文字的通用理解依靠本地学到的搭配，使用越久越贴合个人输入。
- 代码为临时签名，若要公开分发编译好的 App，仍建议使用 Developer ID 签名并公证。

## 许可与归属

本项目源码按 GPL-3.0 提供，见 [LICENSE](LICENSE)。运行时依赖 librime（BSD-3-Clause）、rime-ice（GPL-3.0）和万象模型数据（CC BY 4.0）；详见 [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md)。

