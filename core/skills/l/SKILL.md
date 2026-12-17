---
name: l
description: >-
  Short slash-command alias for /lite (Vigiles Light Fast-Strike Protocol).
  Triggered explicitly ONLY when the user types /l; NEVER self-activate for general requests.
---

# `/l` -> `/lite` Alias

1. Immediately read the canonical sibling file `../lite/SKILL.md` (i.e. `~/.gemini/config/skills/lite/SKILL.md` in the same `skills/` root) with `read_file`.
2. Execute the full Vigiles Light Protocol verbatim as if the user typed `/lite` (0-subagent, 3-line micro-plan, Zero-Leak, Zero Auto-Git).
3. Do not duplicate or diverge from the canonical protocol: `../lite/SKILL.md` is the single source of truth.
