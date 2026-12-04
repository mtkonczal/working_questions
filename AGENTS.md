# AGENTS.md (Working Questions)

Instructions for coding agents (Codex/GPT, Gemini, others) working in this repository.

## Skills

Project skills live in `.agents/skills/<name>/SKILL.md`, with identical copies in `.claude/skills/<name>/` for Claude Code. When a request matches one, read its SKILL.md before running anything and follow it. Edit both copies together.

- `new-data-launch`: release day. Mike names a release ("jobs", "CPI", "JOLTS", "PCE", "GDP", "ECI"); pull, build, publish every graphic with no draft step, refresh questions, check, commit and push.
- `monthly-data-writeup`: write the release briefing text from Mike's notes and publish it.
- `chart-text`: titles, subtitles and captions for any chart.
- `add-question`: add a Working Questions editorial question.

Gemini also reads `GEMINI.md`, which has its local preview policy.
