# Menu Bar Icons & Alert Semantics

One of the core design goals of **codeagents-quota-monitor** is communicating multi-agent quota health directly in the macOS menu bar without forcing you to click open a popover — while letting you choose how much menu bar space you want to spend.

<p align="center">
  <img src="images/menubar-states.png" alt="Menu Bar Icon Modes and Alert States" width="780" />
</p>

## What Every Bar Measures

Every bar represents **remaining quota capacity** (`100%` = full bar, `0%` = empty bar) — matching the remaining percentages shown inside `agy /usage` and Codex `/status`.

If a single agent exposes multiple model groups (for example, Antigravity's *Gemini Models* and *Claude and GPT models*), that agent's `5h` bar reflects the **tightest (lowest remaining) 5h bucket** across its groups, and its `7d` bar reflects the **tightest weekly bucket**. That way, the menu bar always surfaces the limit you are closest to hitting rather than averaging it away with unused model pools.

---

## Selectable Menu Bar Modes

Switch between modes anytime in **Preferences (`slider.horizontal.3`) → Menu bar icon**:

### 1. Single Icon (Unified Matrix) — Default
Fits the exact footprint of a single macOS menu bar icon (`30 × 18 pt`) while still visually displaying **every active agent** and **both timeframes** at once:

```text
┌──────────┬──────────┐
│ ████░░░░ │ ████████ │  ← Top row:    5h / Daily  (AGY | CDX)
│ ████████ │ ████████ │  ← Bottom row: 7d Weekly   (AGY | CDX)
└──────────┴──────────┘
```

- **Top row** = `5h / Daily` rolling quota (matches **Per-Agent** mode and the popover).
- **Bottom row** = `7d` weekly quota (matches **Per-Agent** mode and the popover).
- **Columns (left to right)** = active accounts only (inactive/signed-out agents are omitted; when you sign into Claude Code, its column appears automatically).

### 2. Per-Agent — Expanded Taskbar View
Displays dedicated labeled columns for each **active** agent side-by-side in the menu bar:

```text
5h  A [██░░░] | C [█████]
7d    [████░] |   [█████]
```

- **`A`** = Antigravity (`agy`)
- **`C`** = Codex (`codex`)
- **`L`** = Claude Code (`claude` — appears automatically only when signed in)

> **Inactive Accounts:** Signed-out or uninstalled agents are **never** rendered in the menu bar icon and are hidden in the popover by default (you can opt in to showing inactive cards in the popover via **Preferences → Show inactive agents in popover**).

---

## Severity & Visual Transitions

| Remaining Quota | Severity | Behavior (Both Modes) |
| :--- | :--- | :--- |
| **> 25%** | Healthy | Native monochrome template image (`isTemplate = true`). Blends cleanly with Apple's Wi-Fi and Battery icons in both Light and Dark menu bars. |
| **11% – 25%** | Warning | Switches to color rendering (`isTemplate = false`). **Only** the affected agent's low bar (`5h` or `7d`) turns amber with an indicator dot; healthy agents and windows stay monochrome. |
| **1% – 10%** *(configurable)* | Critical | Transforms into a dismissible crimson red alert capsule with a warning triangle, 3-letter agent code, timeframe (`5h` or `7d`), and remaining percentage — e.g., `⚠ AGY 5h 8%`. Click **Dismiss** in the popover to return immediately to live multi-agent bars. |
| **0%** | Depleted | Automatically returns to live multi-agent bars (`Single Icon` or `Per-Agent`) so your other active agents never get hidden behind a stuck alert. The depleted slot renders as an empty red-outlined track with a red indicator dot. |
| **Reset (Watched)** | Ready Again | When a watched or auto-watched depleted bucket resets and becomes usable again, the menu bar switches to an emerald green capsule (`✓ CDX 5h Ready`). Clicking the icon once immediately restores normal live bars (showing the green summary once inside the popover), and unclicked capsules auto-expire after **15 minutes**. |
| **Reset (Early)** | Surprise Reset | When a provider grants an unscheduled full reset before the bucket's scheduled expiration (e.g., `34% → 100%` mid-day), the menu bar switches to a teal sparkle capsule (`✦ CDX 5h Reset!`) with the same click-once / 15-minute auto-clear behavior. |

> **Hover Tooltip:** Rolling the mouse pointer over the menu bar icon (in either mode) displays a native macOS quick-summary tooltip with each agent's plan and exact live `5h` and `7d` remaining percentages (for example, `Antigravity (Google AI): 5h 45% · 7d 84%`).

> **Note:** Inactive, signed-out, or uninstalled agents never trigger warning or critical alerts.
