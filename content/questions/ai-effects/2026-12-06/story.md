---
title: Can We See the Effects of AI?
answer: Aggregate employment has barely moved around major AI launches, while young college graduates face a tougher market whose timing predates generative AI.
---
If AI is reshaping the job market, the place to look first is directly at the occupations most exposed to it—and then at whether any shift shows up in the broader employment numbers or among young college graduates.

## Are AI-exposed occupations losing jobs?

Using trailing 12-month averages from IPUMS CPS microdata through October 2026, the interactive scatter below plots occupation-level employment growth against the Anthropic Economic Index observed AI exposure score. Click any occupation bubble or row to see which major group it belongs to and inspect its longer-term 12-month average employment level alongside its year-over-year growth rate.

{{embed lab/ai-occupations}}

Taken across all occupations at once, employment-weighted regressions show no statistically significant relationship between AI exposure and job growth over the past year (-0.17 percentage points per 10 points of exposure, p = 0.61). Broad sectoral shifts—such as healthcare growth and slower blue-collar production—swamp cross-occupation differences when every job category is pooled together. Adding industry controls alone produces the same flat zero.

Comparing occupations within the same major job category changes the picture. Adding major-occupation fixed effects produces a statistically significant negative slope of -1.51 percentage points per 10 points of AI exposure from October 2025 to October 2026 (p < 0.001; -1.53, p = 0.03 for detailed occupations), and controlling for each occupation’s pre-2025 growth trend leaves the estimate unchanged (-1.57, p < 0.001). That within-group drop also holds when adding industry-sector controls, and it does not appear in a pre-ChatGPT placebo over December 2020 to November 2022 (-0.73, p = 0.29). While point estimates sit near -2.0 across Tech, Business and Finance, Sales, and Office and Administrative Support, statistical significance leans heavily on Sales and Office/Admin.

## Does the aggregate labor market move around AI launches?

{{chart aieffects/aieffects-model-releases}}

In November 2026, 80.7% of adults ages 25–54 were employed and 83.5% were in the labor force. Overlaying headline releases from ChatGPT and GPT-4 through Claude 4, GPT-5, and Opus 5 shows no clear break in either measure. If AI is already changing hiring, it is not yet visible in the aggregate employment rate.

## Are young college graduates losing ground relative to the overall market?

{{chart ipums/ipums-young-unemployment-relative}}

If AI is making it harder to get a first job, young college graduates are one of the first places we’d see it. Comparing each group’s unemployment rate with the overall rate (including students) shows a sharp split. For graduates ages 22–27, the ratio climbed from 1.04 in September 2019 to 1.28 in September 2026, averaging the latest 12 observed months each time. For peers without a bachelor’s degree, it barely moved, from 1.65 to 1.67. The group with the higher unemployment rate and the group losing ground are different.

## Is the entry-level market getting worse?

{{chart aieffects/aieffects-young-college}}

Among 22- to 27-year-olds with at least a bachelor’s degree who were out of school, unemployment averaged 4.1% in January–September 2019 and 5.6% in the same months of both 2025 and 2026. Narrow the comparison to ages 22–25 with a bachelor’s as their highest degree and unemployment edged down over the past year.

Switch to employment to include people who have stopped looking. Among the out-of-school graduate group ages 22–27, 87.5% were employed in January–September 2026, compared with 87.7% a year earlier and 88.1% in 2019. That broader measure also shows a softer market than before the pandemic, with little further deterioration over the past year.

## Can we see predictable misses from what we’d expect?

{{chart aieffects/aieffects-young-college-predicted}}

Using pre-pandemic log-log relationships (1992–2019) to predict group unemployment from the overall rate makes the divergence concrete. For college graduates ages 22–27, the trailing 12-month unemployment rate stood at 5.6% through September 2026 against a predicted 3.4%, a gap of 2.3 percentage points that began opening up well before recent model releases. I first introduced this regression-miss approach for young college graduates on my Substack in [Young College Graduate Unemployment Is Worse Than the Slowdown Explains](https://newsletter.mikekonczal.com/p/young-college-graduate-unemployment) (January 2026).

{{chart aieffects/aieffects-unrate-misses}}

Most other demographic groups still track the overall unemployment rate closely, based on pre-pandemic log-log relationships trained on 1994–2019 BLS data. Over the six months through November 2026, workers ages 25 and older with at least a bachelor’s degree posted the largest positive miss, averaging 2.6% against a predicted 1.9% (+0.68 percentage points). Meanwhile, Black workers (-1.16 points), Hispanic workers (-0.76 points), and adults without a high school diploma (-1.16 points) had lower unemployment than historical patterns would predict.

{{chart aieffects/aieffects-age-misses}}

Breaking those residuals down by single-year age bands in IPUMS CPS microdata through September 2026 shows where the gap sits. The 3- and 6-month views adjust for seasonality with calendar-month fixed effects trained on 1992–2019; the 12-month view uses the unadjusted trailing 12-month average rate at the latest endpoint. Across all three windows, the miss spikes among the youngest college graduates: around age 22, college-educated unemployment ran 2.8 percentage points above projection over the past six months (and 3.4 points on the unadjusted 12-month average), compared with 0.4 points for high-school-plus peers without a bachelor’s degree.
