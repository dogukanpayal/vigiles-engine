---
name: t
description: >-
  Short slash-command alias for /think (Vigiles Think / Consilium Protocol).
  Triggered explicitly ONLY when the user types /t; NEVER self-activate for general requests.
---

# `/t` -> `/think` Alias

1. Immediately read the canonical sibling file `../think/SKILL.md` (i.e. `~/.gemini/config/skills/think/SKILL.md` in the same `skills/` root) with `read_file`.
2. Execute the full Vigiles Think (Consilium) Protocol verbatim as if the user typed `/think` (single-turn strict read-only via `think-readonly-guard`, no implementation plan, conditional `ask_question`, plain Turkish).
3. Do not duplicate or diverge from the canonical protocol: `../think/SKILL.md` is the single source of truth.
