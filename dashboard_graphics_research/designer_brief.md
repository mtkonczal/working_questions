# Designer brief: a personal Mike Konczal economics dashboard

You are one of two independent designers ("designer"). Work alone. Do NOT read the other designer's output file. Do not modify anything in this folder except your own output file, and do not modify any repo under /Users/mtkonczal/Documents/GitHub or /Users/mtkonczal/Documents/command_line_AI_projects.

## About the client
Mike Konczal is a policy economist and writer (VP of Policy and Research at the Economic Security Project, former chief economist at the White House National Economic Council). Audience: a serious economic audience plus journalists and political actors he briefs. Rigor and credibility matter; the product must survive scrutiny but stay readable. His site is Quarto-based (github/mtkonczal.github.io, published at mikekonczal.com) and already has a homepage "macro strip" of 8 indicators. This dashboard will be a subpage.

## What he wants to build
A personal, CURATED economics dashboard, not a data terminal.

1. **Big questions.** The organizing idea is "What are the big questions in our economy right now?" Each question is clickable and opens a page of graphics that explain what he is watching to understand it.
2. **Data releases.** Each major data release (BLS jobs report, CPI, JOLTS, ECI, BEA PCE/GDP, etc.) is clickable and opens a walkthrough of the things he follows in that release.
3. **Many-to-many.** Every graphic lives in two places: one data release, and one or more big questions.
4. **Calendar on the front page** covering BEA, BLS and some other related release schedules (he wants you to think through which others).
5. Graphics are monthly/quarterly, automated, and are NOT things easily seen on the BLS/BEA sites. No plain headline statistics.

## What he does NOT want
- Not specific-data-point trackers like his own affordability dashboard (github.com/mtkonczal/affordability_dashboard; see /Users/mtkonczal/Documents/GitHub/affordability_dashboard, README.md and index.html).
- Not the raw-materials, heavily-AI-driven approach of Jason Furman's EconVitals. Look at EconVitals (use web access if you have it; if you cannot reach it, say so plainly and rely only on what you can verify, do not invent details about it).

## Material to read first (in this folder)
- claude_economics_graphics.md and codex_economics_researcher_graphics.md: two independent audits of ~35 candidate graphics each, with sources, frequency, paths and caveats.
- dashboard_graphics_preview.html: the candidate graphics rendered (images in graphics/).
- /Users/mtkonczal/Documents/GitHub/mtkonczal.github.io (homepage macro strip: index.qmd, scripts/build_macro.R) to see current site style and constraints. Read only.

## What to produce
Write ONE markdown file (path given in your prompt) with:
1. **How I would approach it**: a walk-through for Mike of the steps, in order, from information architecture to first launch. Be concrete.
2. **Pros and cons of the questions + releases + calendar approach**, honestly. Include failure modes (staleness, editorial burden, questions going out of date, graphics that do not fit one question, release-day workload).
3. **Proposed big questions** (5 to 8) drawn from the candidate graphics, each with a one-line framing and which candidate graphics (by their numbers in the audit files) belong to it. Also list the releases and which graphics sit under each, showing the many-to-many mapping, and flag orphan graphics.
4. **The calendar**: what to include (BLS, BEA, Fed/FOMC, Treasury, Census, NY Fed, others you recommend), how to source schedules reliably and keep them current, and how it should look on a front page.
5. **EconVitals comparison**: what it does, what to borrow, what to avoid, and how Mike's version differs. State what you could and could not verify.
6. **Other ideas** for a personal Mike Konczal dashboard that fit his strengths (his voice, annotations, "what I am watching" notes, release-day mode, etc.). Say which ones you would skip.
7. **Technical approach** at a high level compatible with a Quarto site and R scripts (data in dated CSVs, one scheduled job per source, static pages), and the top 5 risks.
8. **Your single strongest recommendation**, and what you would cut.

Style: direct, no filler, no em-dashes, no hype. Push back where Mike's idea has a gap; he prefers being challenged to being flattered. Keep it to roughly 1,500 to 2,500 words. Do not claim to have run or verified anything you did not.
