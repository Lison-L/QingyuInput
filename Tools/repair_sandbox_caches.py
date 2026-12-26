#!/usr/bin/env python3
"""Clear stale per-app macOS input-source caches after installing Qingyu.

Sandboxed apps keep their own com.apple.IntlDataCache.le* files. If such an
app was already running when an input method was installed or updated, its
cache can omit the new input source, making the system fall back to ABC.
Only the two cache files in first-level, non-symlink app cache directories are
removed. macOS recreates them. The affected apps must then be restarted.
"""
import argparse
import os
from pathlib import Path
import subprocess
import sys

MODE_ID = b"com.leeson.inputmethod.qingyu.Hans"
CACHE_NAMES = ("com.apple.IntlDataCache.le", "com.apple.IntlDataCache.le.kbdx")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    cache_root = Path(subprocess.check_output(["getconf", "DARWIN_USER_CACHE_DIR"], text=True).strip())
    plist = Path.home() / "Library/Input Methods/QingyuInput.app/Contents/Info.plist"
    installed_at = plist.stat().st_mtime if plist.exists() else 0
    changed = []
    # The global text-input cache drives the menu bar and is refreshed first.
    top_kbdx = cache_root / CACHE_NAMES[1]
    if top_kbdx.is_file() and not top_kbdx.is_symlink():
        data = top_kbdx.read_bytes()
        if MODE_ID not in data or top_kbdx.stat().st_mtime < installed_at:
            changed.append(("<global input menu>", "missing Qingyu" if MODE_ID not in data else "older than app"))
            if not args.dry_run:
                top_kbdx.unlink(missing_ok=True)
                (cache_root / CACHE_NAMES[0]).unlink(missing_ok=True)
    for entry in sorted(cache_root.iterdir(), key=lambda p: p.name):
        try:
            if not entry.is_dir() or entry.is_symlink():
                continue
            kbdx = entry / CACHE_NAMES[1]
            if not kbdx.is_file() or kbdx.is_symlink():
                continue
            kbdx_bytes = kbdx.read_bytes()
            le = entry / CACHE_NAMES[0]
            stale = MODE_ID not in kbdx_bytes or kbdx.stat().st_mtime < installed_at
            if not stale:
                continue
            reason = "missing Qingyu" if MODE_ID not in kbdx_bytes else "older than app"
            changed.append((entry.name, reason))
            if not args.dry_run:
                kbdx.unlink(missing_ok=True)
                if le.is_file() and not le.is_symlink():
                    le.unlink(missing_ok=True)
        except (OSError, PermissionError):
            # System-protected extensions are not relevant to normal user apps.
            continue
    verb = "would clear" if args.dry_run else "cleared"
    for bundle_id, reason in changed:
        print(f"{verb}: {bundle_id} ({reason})")
    print(f"{len(changed)} sandbox cache(s) {verb}. Restart those apps to finish.")
    return 0


if __name__ == "__main__":
    sys.exit(main())

