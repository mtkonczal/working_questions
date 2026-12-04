# GEMINI.md (Working Questions workspace)

## Local Preview Policy

- **Do not start background HTTP servers or local preview server tasks** (e.g., `python3 -m http.server`) in this repository.
- Mike inspects the site directly through `public/index.html` in the directory.

## Skills (repository workflows)

Project skills live in `.agents/skills/<name>/SKILL.md` (identical copies in `.claude/skills/`). When Mike's request matches one, read that file first and follow it:

- `new-data-launch`: release day. Mike names a release ("jobs", "CPI", "JOLTS", "PCE", "GDP", "ECI"); pull, build, publish every graphic with no draft step, refresh questions, check, commit and push.
- `monthly-data-writeup`: write the release briefing text from Mike's notes and publish it.
- `chart-text`: titles, subtitles and captions for any chart.
- `add-question`: add a Working Questions editorial question.
