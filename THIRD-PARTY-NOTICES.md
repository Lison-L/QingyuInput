# Third-party components

轻语输入法 0.1.2 is a local prototype assembled on 2026-12-26. The native host source in this directory is provided under GPL-3.0 to match the redistributed rime-ice data it runs with.

## librime

- Project: https://github.com/rime/librime
- Installed version: 1.17.0_2 (Homebrew arm64 bottle), unmodified API used through dynamic linking.
- License: BSD-3-Clause, Copyright (c) 2014, RIME Developers. The copyright notice and license text are installed with the Homebrew Cellar copy at `/opt/homebrew/Cellar/librime/1.17.0_2/LICENSE`.
- Homebrew bottle dependencies linked at runtime: capnp, gflags, glog, leveldb, lua, marisa, opencc, snappy and yaml-cpp, each under the license shipped in its own bottle. librime's Lua and octagram plugins are loaded by this app.

## 雾凇拼音 / rime-ice

- Project: https://github.com/iDvel/rime-ice
- Revision used: see `UPSTREAM-REVISIONS.txt`.
- License: GNU GPL v3.0. The full license travels with this source tree as `LICENSE`, and also inside `QingyuInput.app/Contents/Resources/rime/LICENSE`.
- Use: Chinese dictionaries, frequency and correction data, full-pinyin schema, OpenCC emoji assets (emoji candidates disabled by the Qingyu patch), Lua filters and auxiliary dictionaries. `config/rime_ice.custom.yaml` adds grammar parameters; `config/default.custom.yaml` changes page size and routing.

## 万象语法模型 / Wanxiang LTS

- Project and model information: https://github.com/amzxyz/rime-wanxiang-data (the former RIME-LMDG download URL redirects here).
- File used: `wanxiang-lts-zh-hans.gram`, SHA-256 recorded in `UPSTREAM-REVISIONS.txt`.
- Size: 383,997,996 bytes. Installed locally at `~/Library/Rime/wanxiang-lts-zh-hans.gram`; not embedded in the source archive because of its size.
- License: Creative Commons Attribution 4.0 International for the project's original data assets, per that repository's LICENSE and LICENSE-SCOPE.md. Attribution is provided here and in the user-facing README. No endorsement by the model authors is implied.

## Original work in this prototype

The Swift InputMethodKit host, AppKit candidate panel, Rime C bridge, local adaptation layer, icon, documentation and configuration patches were written for this task. They are supplied under GPL-3.0 without warranty. Product names and third-party trademarks belong to their respective owners.

