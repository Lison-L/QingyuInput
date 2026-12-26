# Changelog

## 0.1.2 — 2026-12-26

- Replaced the colored badge with a charcoal, system-style character tile.
- Increased the visible menu-bar glyph to roughly 15.75 pt and shipped a 256 px / 1024 DPI icon for the larger input-switcher HUD.
- Pointed all input-method icon keys at the new resource and refreshed IconServices / TextInputMenuAgent / TextInputSwitcher caches.

## 0.1.1 — 2026-12-26

- Restored literal Arabic digits outside composition while preserving 1–9 candidate selection during composition.
- Removed the private Caps Lock uppercase mode and returned Caps Lock to macOS text-input switching.
- Added the standard IMK server delegate declaration.
- Added a repair utility for stale per-app sandbox IntlDataCache files that prevented switching in WeChat, DingTalk, Office, WPS and other already-running apps.
- Corrected the menu-bar icon's point size.

## 0.1.0 — 2026-12-26

- Initial native macOS InputMethodKit prototype around librime, rime-ice and Wanxiang LTS.
- Inline preview, custom AppKit candidate panel, partial phrase selection, Shift capitalization and local adaptation.

