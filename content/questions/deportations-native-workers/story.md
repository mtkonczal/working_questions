---
title: Are Deportations Helping Native-Born Workers?
answer: Across unemployment, prime-age employment, non-college workers, state comparisons, bottom-half wages, and job-finding rates, the data show no broad employment or wage payoff for native-born workers.
---
*(This is more AI-driven than the rest of the site for now.)* The standard case for mass deportations is that shrinking the foreign-born workforce should tighten the labor market for native-born workers, lifting employment and wages, especially for prime-age men and workers without a college degree. Some commentators pointed to raw CPS employment levels in 2025 as proof that it was already working, though [Jed Kolko](https://jedkolko.substack.com/p/no-native-born-employment-has-not) showed why population-control adjustments make raw CPS level comparisons useless here.

Looking across rates, ratios, wages, and transition flows in BLS and IPUMS CPS data through November 2026, I can't find any sign of a native-born employment or wage boom. I walked through the full ten tests on my Substack in [Can We Find Literally Any Sign Deportations Are Helping Native-Born Workers?](https://newsletter.mikekonczal.com/p/can-we-find-literally-any-sign-deportations) (September 2026); the main indicators are below.

## Has native-born unemployment fallen?

{{chart jobs/jobs-native-unemployment-by-month}}

The published BLS native-born series isn't seasonally adjusted, so the cleanest check is comparing each calendar month with the same month in prior years. In every month of 2026 through November, native-born unemployment has run above 2024 levels rather than below them, though the gap narrowed to 0.03 percentage points in November.

## Are more prime-age native-born workers, especially men, working?

{{chart deportations/dep-native-prime-epop}}

No. The published BLS prime-age (25–54) employment-to-population ratio for native-born workers ran below 2024 in every month of 2026 through November, though barely so in November (-0.05 percentage points).

During the 2024 campaign, J.D. Vance argued deportations would pull back in "seven million prime-age men who have dropped out of the labor force." Click the second tab for native-born prime-age men in IPUMS CPS: their employment rate hovered near 2024 through May 2026, slipped below 2024 from June through October, and edged back just above 2024 in November (+0.12 percentage points).

## Are native-born workers without a college degree doing better?

{{chart deportations/dep-education-unrate}}

If enforcement tightened the market for less-educated workers first, it should show up here. Smoothing monthly IPUMS CPS noise with a three-month moving average, unemployment averaged higher across January–November 2026 than in 2024 in all three non-college groups. High school graduates and workers with some college or an associate degree were above 2024 in most months, including November, while the noisier less-than-high-school series dipped below 2024 from September through November (6.6% versus 7.3% in November).

## Did states with bigger noncitizen drops see native employment gains?

{{chart deportations/dep-state-exposure}}

Here's the 50-state scatter from 2024 to the 12 months through November 2026. Moving left on the horizontal axis means a bigger drop in measured noncitizen employment as a share of the state's prime-age population. If deportations were lifting native-born employment, the fitted line should slope downward from left to right. Instead, the unweighted OLS line slopes upward (+0.26 for all prime-age native workers, p = 0.14; +0.36 for non-BA native men, p = 0.24), though neither slope is statistically distinguishable from zero. Bigger noncitizen drops did not line up with stronger native employment.

State CPS cells are noisy, and a scatter can't separate enforcement from other local shocks. Still, the lack of a gain fits causal work on earlier enforcement waves: [East et al. (2023)](https://www.journals.uchicago.edu/doi/10.1086/721152) found that Secure Communities actually *reduced* employment and hourly wages for U.S.-born workers.

## Are lower-wage native-born workers seeing faster wage growth?

{{chart deportations/dep-wage-percentiles}}

I'm using nominal hourly wages here to separate employer wage-setting from the energy-driven inflation spike (real wages fell too, which is a separate hit to workers). In 12-month rolling samples from the IPUMS CPS Outgoing Rotation Groups, nominal wage growth slowed across the entire bottom half of native-born workers from 2023 into 2026. Through November 2026, 12-month nominal wage growth was 2.5% at the 10th percentile, 2.6% at the 20th, 2.3% at the 40th, and 2.4% at the median.

## Are unemployed native-born workers finding jobs faster?

{{chart deportations/dep-job-finding}}

The 12-month rolling job-finding rate for unemployed native-born prime-age workers slid through 2024, flattened in 2025, and dropped again in 2026 to 23.2% through October (22.9% without a college degree), its lowest reading since 2021.

Everything else in the labor market points the same way. Labor's share of income fell sharply in 2025 and 2026 ([Labor's Share of Income](../../lab/labor-share/index.html)), openings and quits stayed near post-2022 lows ([How Is the Labor Market Doing?](../labor-market/index.html)), and the foreign-born share of construction employment fell from 30.4% in 2024 to 27.5% over the past year ([the industry-level immigration tracker](../immigration-jobs/index.html)) while the native-born prime-age employment rate stayed below 2024.
