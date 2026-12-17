---
name: p
description: >-
  Short slash-command alias for /pro (Vigiles Engine Protocol — 19-Element Autonomous Factory).
  Triggered explicitly ONLY when the user types /p; NEVER self-activate for general programming or standard requests.
---

# `/p` -> `/pro` Alias

1. Immediately read the canonical sibling file `../pro/SKILL.md` (i.e. `~/.gemini/config/skills/pro/SKILL.md` in the same `skills/` root) with `read_file`.
2. Execute the full Vigiles Engine Protocol verbatim as if the user typed `/pro` (including any injected worktree isolation system message from `vigiles_session_hook.ps1`).
3. Do not duplicate or diverge from the canonical protocol: `../pro/SKILL.md` is the single source of truth.
