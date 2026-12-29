<p align="center">
  <img src="assets/keepalive2-header.svg" width="100%" alt="KeepAlive2 — PAC-GHOST KEEPALIVE · Retro Arcade Edition" />
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-Windows-2563eb?style=flat-square" alt="Platform Windows" />
  <img src="https://img.shields.io/badge/Format-CMD_%2B_PowerShell_5.1-0f766e?style=flat-square" alt="Format CMD + PowerShell 5.1" />
  <img src="https://img.shields.io/badge/Win32-P%2FInvoke_C%23-4f46e5?style=flat-square" alt="Win32 P/Invoke C#" />
  <img src="https://img.shields.io/badge/Dependencies-None_(1_file)-16a34a?style=flat-square" alt="No external dependencies" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-a78bfa?style=flat-square" alt="MIT License" /></a>
</p>

<p align="center">
  <a href="#preview">Preview</a> ·
  <a href="#features">Features</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#live-hotkeys">Live hotkeys</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#what-it-does-not-do">Limits</a>
</p>

**KeepAlive2** (`keepalive2.cmd`) is a portable anti-idle utility for Windows packaged in a single polyglot file (Batch + Windows PowerShell 5.1 + Win32 C# helpers). Its console interface (*PAC-GHOST KEEPALIVE — Retro Arcade Edition*) pairs TrueColor pixel-art animation with live controls for power requests, pacing, and auto-stop timing.

## Preview

<p align="center">
  <img src="assets/keepalive2-demo.gif" width="840" alt="KeepAlive2 — PAC-GHOST KEEPALIVE animated terminal demo" />
</p>

<p align="center">
  <sub>Animated demo of the real 62×25 frame (26 lines including the bottom border): <code>Smart + Human</code> patrol, automatic <code>+100 F16!</code> pulse, live ghost themes (<code>[C]</code>) and key toggle (<code>[K]</code>), <code>Auto-PC</code> mode (<code>[A]</code>) with manual pulse (<code>[F]</code>), and pause (<code>[P]</code>). Below <code>62×26</code> it switches to a single compact status line; without VT100 support it degrades to plain text.</sub>
</p>

## Features

| Component | Behavior in `keepalive2.cmd` |
| --- | --- |
| **Single-file polyglot** | A single `.cmd` switches the console code page to UTF-8, launches PowerShell 5.1, and runs the PowerShell block embedded in the same file with no installer or helper files. |
| **Win32 keep-awake** | Calls `SetThreadExecutionState` (`ES_SYSTEM_REQUIRED` and `ES_DISPLAY_REQUIRED`) to ask Windows to keep the system and display awake while unpaused. |
| **Smart idle detection** | Reads session idle time via `GetLastInputInfo`, waits until both user and script activity are idle, and defers a pulse while modifier keys (`Shift`/`Ctrl`/`Alt`/`Win`) are held. |
| **Human rhythm (`±25%`)** | Applies bounded randomized jitter to intervals (between `5s` and `3600s`, capped against the Windows timeout safety margin), or toggles to a fixed interval. |
| **Auto-PC mode** | Reads the active power plan (AC or battery), screensaver settings (`HKCU`), and inactivity policy (`HKLM`), computing a conservative base interval (refreshed every 60 s). |
| **Retro Arcade TUI** | Renders a ~10 FPS `14×14` pixel-art ghost using TrueColor half-blocks with twinkling stars, motion trail, dynamic shadow, progress bar, and a two-column telemetry table. |
| **Clean shutdown** | On exit (manual or `Auto-Off`), releases the execution-state request, restores cursor visibility, encoding, and window title, and releases the `WScript.Shell` COM object. |

## Quick start

You can **double-click** `keepalive2.cmd` directly: it opens a menu with a **5-second countdown** defaulting to `2m + Smart + Human`, and automatically resizes the window to `66×28` (Windows Terminal or classic CMD).

It also accepts direct command-line usage:

```bat
:: Interactive menu with 5 s auto-start (2m + Human)
keepalive2.cmd

:: Auto-PC mode adapted to Windows power/lock timeouts
keepalive2.cmd auto
keepalive2.cmd auto 18:00

:: Direct interval (with optional Auto-Off timer)
keepalive2.cmd 45s
keepalive2.cmd 2m 2h30m
keepalive2.cmd 90 18:00

:: Run inside the current window without resizing
keepalive2.cmd --inline auto

:: Show full CLI help
keepalive2.cmd --help
```

**Accepted ranges:**

- **Interval:** `5s` to `3600s` (`1h`) in seconds, `m`, `h`, or combined notation (e.g., `45`, `45s`, `2m`, `1m30s`).
- **Auto-Off:** duration (`2h`, `1.5h`, `90m`, `2h30m`, up to `72h`), clock time `HH:mm` (e.g., `18:00`), or `0` to disable.

## Live hotkeys

| Key | Action |
| --- | --- |
| `+` / `-` / `↑` / `↓` | Adjusts the base interval by `±10s` (turns off Auto-PC). |
| `P` / `Space` | Pauses or resumes the cycle (pausing releases `SetThreadExecutionState`). |
| `F` | Fires an immediate manual pulse when unpaused. |
| `S` | Toggles **Smart** mode (real system idle detection). |
| `H` | Toggles **Human** mode (`±25%` jitter) vs. fixed interval. |
| `A` | Toggles **Auto-PC** mode derived from Windows timeouts. |
| `C` | Cycles through the ghost color themes. |
| `K` | Toggles the synthetic key sent (`F16` ↔ `F15`). |
| `T` | Sets or clears the **Auto-Off** timer without restarting. |
| `Q` / `Esc` / `Ctrl+C` | Exits cleanly and restores console state. |

## Ghost themes

| Theme | Body color | Highlight | Behavior |
| --- | --- | --- | --- |
| `INKY` | `#00E6FF` | `#A0FFFF` | Fixed (cyan) |
| `BLINKY` | `#FF2D2D` | `#FF9696` | Fixed (red) |
| `PINKY` | `#FF8CFF` | `#FFD7FF` | Fixed (magenta) |
| `CLYDE` | `#FFAF37` | `#FFE69B` | Fixed (orange) |
| `ARCADE` | Cycling | Cycling | Advances to the next ghost on each pulse |

## How it works

```mermaid
flowchart LR
    A["keepalive2.cmd (CMD launcher)"] --> B["PowerShell 5.1 (UTF-8)"]
    B --> C["GhostNative (Win32 P/Invoke C#)"]
    C --> D["~10 FPS loop"]
    D --> E["62×25 TUI render"]
    D --> F["SendKeys F16 / F15"]
    D --> G["Clean shutdown (finally)"]
```

## What it does not do

- **Windows policies.** Only reads active power plan, inactivity lock, and screensaver values; it does not modify the Registry or change the power plan.
- **PC shutdown.** **Auto-Off** only terminates the script cleanly; Windows stays powered on.
- **Network or persistence.** Opens no network connections and installs no scheduled tasks, services, or startup entries.

## Limits

- The counter tracks synthetic keystrokes **sent** by the script; it does not verify whether the foreground application processed them or whether a screen lock occurred.
- Synthetic keystrokes (`F16` / `F15`) are dispatched via `WScript.Shell.SendKeys` and may be received by whatever window has focus.
- If `Add-Type` fails and the native helpers (`GhostNative`) cannot load, real idle polling, power timeout lookup, `SetThreadExecutionState`, and VT100 mode are disabled; timer-based keystrokes and plain-text output may still run.
- Designed for Windows Terminal or classic CMD on Windows with PowerShell 5.1 available.

## License

Released under the [MIT License](LICENSE).
