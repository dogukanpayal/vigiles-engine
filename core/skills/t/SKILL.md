---
name: t
description: >-
  Short slash-command alias for /thinkdeep (Vigiles ThinkDeep Protocol).
  Triggered explicitly ONLY when the user types /t; NEVER self-activate for general requests.
---

# `/t` -> `/thinkdeep` Alias

1. Immediately read the canonical sibling file `../thinkdeep/SKILL.md` (i.e. `~/.gemini/config/skills/thinkdeep/SKILL.md` in the same `skills/` root) with `read_file`.
2. Execute the full Vigiles ThinkDeep Protocol verbatim as if the user typed `/thinkdeep` (single-turn strict read-only via `think-readonly-guard`, no implementation plan, conditional `ask_question`, plain Turkish).
3. Do not duplicate or diverge from the canonical protocol: `../thinkdeep/SKILL.md` is the single source of truth.
