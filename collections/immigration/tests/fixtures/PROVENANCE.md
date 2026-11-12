# Test fixtures

Extracted by `make_fixtures.R` on 2026-11-11 from the blog repos' cached CES (employment, aggregates, wages and hours; the repos hold no raw flat files).
- `may_vintage_*`: `blogs_2026_05_tracking_noncitizen_jobs/data/ces_diffusion.rds` and `ces_aggregates.rds`. Employment through 2026-06, latest full month 2026-05, aggregates through 2026-04. Reproduces the April and May posts' published numbers.
- `april_vintage_*`: `blogs_2026_04_noncitizens_by_industry/data/` (employment, wages, nonsupervisory wages and hours), from 2022. Newer than the April post (CES through 2026-09), so it does NOT reproduce the post; used only for wage and hours consistency tests.
Both repos' HEAD is `7e6f2a1553077e089e965794caa0f5e9a810bcb4`; the May repo has no commits of its own and its cache files are not tracked.
