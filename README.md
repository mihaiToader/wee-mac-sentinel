# Wee Mac Sentinel

A menu bar app that guards an unlocked Mac you've left running (for example,
running agents at the office). While it's guarding, any key, click or scroll
from someone else locks the screen. Your running apps keep running. To stop
guarding without locking, type your secret.

## How it works

- **Starts guarding** after a set time with no input (default 5 min), or right
  away with a shortcut (default ⌃⌥⌘L) or from the menu bar.
- **While guarding:**
  - Typing your secret stops guarding. You don't need to press Return.
  - A wrong secret locks the screen. So do a click, a scroll, a gesture, a key
    that can't be part of a secret (Return, Tab, Delete, Escape, arrow keys)
    and any ⌘ or ⌃ shortcut.
  - Moving the pointer more than the allowed drift (default 40 pt) also locks it.
  - The input that sets it off is blocked and never reaches the app.
- **The secret** is stored only as a salted PBKDF2 hash in
  `~/Library/Application Support/WeeMacSentinel/secret.json` (mode 600).

## Build and run

```sh
./scripts/build.sh                     # → build/Wee Mac Sentinel.app
open "build/Wee Mac Sentinel.app"
swift test                             # unit tests for the secret logic
```

On first launch, allow **Accessibility** and **Input Monitoring** in System
Settings → Privacy & Security, then set your secret in Settings.

### Permissions and rebuilds

The app is signed ad-hoc, so each rebuild looks like a new app to macOS. After a
rebuild, remove the old entry from both permission lists and allow the new app
again. To avoid this, build with a stable signing identity:
`SIGN_IDENTITY="Your Identity" ./scripts/build.sh`.

## Known limits

- **Secure Keyboard Entry** (Terminal, iTerm, focused password fields) hides
  keystrokes from every app. While it's on, typing isn't seen, but clicks still
  are. The menu shows a warning when it's on.
- **Synthetic input:** input that software sends (automation, remote control)
  counts as activity too.
