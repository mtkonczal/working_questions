---
title: What Is Going on with Interest Rates?
answer: The 10-year Treasury yield rose three-quarters of a point in a year. Inflation-protected bonds point to higher real rates for years to come. How much of that can we pin on the Fed?
---
*(This is more AI-driven than the rest of the site for now.)* On December 16, 2025, the U.S. government could borrow for ten years at 4.15%. A year later, it was paying 4.90%. The obvious first guess is that investors wanted protection against higher inflation. Look at TIPS (bonds that already pay you for inflation) and that doesn't hold up. The 10-year real yield rose 89 basis points, while inflation compensation (the spread between nominal Treasuries and TIPS) fell 14 basis points, giving the 75-basis-point increase.

{{chart rates/rates-curve}}

{{chart rates/rates-waterfall}}

At five years, the move was even bigger: real yields rose 122 basis points while inflation compensation dropped 18. Whatever has investors demanding higher rates, they're pricing it in well before year ten.

One caution on TIPS. They're harder to trade than regular Treasuries, so their yields include some extra pay for that. The Fed's DKW model says this liquidity premium rose 27 basis points through November 30, out of an 86-point rise in the 10-year TIPS yield. It also has expected inflation up 15 points, even as the TIPS spread narrowed. That's one model's estimate, but it means the real-rate story is probably somewhat smaller than the raw TIPS numbers, and the inflation story a bit bigger.

## How much is the Fed?

Start at the two-year Treasury, which mostly tracks what investors think the Fed will do over the next couple of years. It jumped 123 basis points over that same year. To see how far that repricing reaches down the curve, the New York Fed's ACM model estimates the average short rate investors expect over the next decade; that climbed from 3.47% to 4.31%. An 84-basis-point jump in a ten-year average is a big move. But that's one model. From December 16, 2025 to November 30, 2026, the latest date all three Fed staff models cover, expected short rates rose 85 basis points in ACM, 54 in DKW and 43 in Kim-Wright. The 10-year yield itself rose about 74 in each.

The Fed has already started. It raised rates in September and again in December, to a range of 4% to 4.25%, saying inflation "remains elevated."[^fomc] So inflation is part of this story through the Fed's response, even though inflation compensation fell.

Fed funds futures on December 17 put the effective rate at 4.35% after the January meeting and 4.68% after June. That's the near-term case for more tightening in the coming months. To see whether investors expect higher short rates to stick, look past year five: DKW has the average short rate expected in years five through ten up 33 basis points through November 30.

{{chart rates/rates-fed-path}}

That also fits with long-run inflation compensation staying contained. If investors think the Fed will hold rates high enough to keep inflation in check, you get higher real yields alongside tame inflation compensation. Five-year, five-year forward breakevens edged down from 2.21% to 2.11%. (Breakevens mix expected inflation with an inflation risk premium, so I wouldn't read them as a pure forecast.)

{{chart rates/rates-breakevens}}

The curve still slopes upward, but it's a lot flatter. On December 16, the 10-year paid 19 basis points more than the 2-year, down from 67 a year earlier. Corporate credit spreads widened too, from 0.81 to 1.03 percentage points for investment-grade bonds and from 2.98 to 3.89 for high-yield. I don't read that as bond investors pricing in a recession, but it's less of an all-clear than it was a year ago.

## Could stronger investment keep real rates up?

Another explanation doesn't rely on the Fed alone: AI investment. Firms have to finance data centers, chips, and power long before they know what those investments will earn. If that spending persists, the economy can sustain a higher real interest rate at full employment (a higher neutral rate, or r-star).

{{chart rates/rates-rstar}}

The 5-year, 5-year forward real yield rose from 2.40% to 2.96%. Compare that with the longer-run real rate implied by the median FOMC projection, after subtracting the 2% inflation target. It's 1.40%, still a wide gap. But a year ago it was 1.00%. Fed officials have raised their own estimate of where real rates settle by 40 basis points, so the gap widened by only 16.[^rstar] Part of that gap is compensation for duration risk: buying a long bond means taking losses if future rates turn out higher than expected. Market pricing leaves room for an AI investment boom, even if yields alone can't tell us how much of the rise belongs to data centers.

## What about the federal deficit?

Before blaming everything on U.S. deficits, check what happened abroad. November is the latest month with data for all four countries, and over the prior year the U.S. 10-year rose 88 basis points, while Japan's rose 84, the UK's 70, and Germany's 64. Watching only Treasuries makes it easy to miss how global this move has been.

{{chart rates/rates-international}}

Still, deficits can push yields up in two ways. Higher spending or tax cuts boost demand and keep the Fed tighter. Duration supply matters too: financing deficits with 10-year notes puts interest-rate risk on private investors for years, whereas financing with 3-month bills carries much less of that risk, so buyers can ask for extra yield on the long end. (Treasury did say in November that it expects to keep coupon auction sizes steady for the next several quarters.[^treasury])

{{chart rates/rates-term-premium}}

How much extra yield did investors actually require? Compare ACM and Kim-Wright over the exact same dates, December 16, 2025 through December 11, 2026: ACM's 10-year term premium fell 19 basis points, while Kim-Wright's rose 28. (DKW, through November 30, has it up 20.) The two models disagree even on the direction of the term-premium move, and neither can isolate how much came from Treasury supply.[^models]

My read is that a higher expected path for short rates accounts for most of the past year's move. All three models put it above half, though they're far apart on how far above. None of them can tell me how much is the Fed's own choice and how much is the Fed responding to the economy. The real test comes when the near-term Fed outlook softens. If the two-year yield comes back down and long-term real yields stay up, the case for looking beyond this tightening cycle gets much stronger, though that alone wouldn't tell us whether it's AI, deficits, or TIPS liquidity.

[^treasury]: [U.S. Treasury, November 2026 quarterly refunding statement](https://home.treasury.gov/news/press-releases/sb0678).

[^fomc]: Federal Reserve, FOMC statements of [September 16](https://www.federalreserve.gov/newsevents/pressreleases/monetary20260916a.htm) and [December 9, 2026](https://www.federalreserve.gov/newsevents/pressreleases/monetary20261209a.htm).

[^rstar]: The two lines aren't strictly comparable. TIPS are indexed to the CPI, while the Fed's 2% target is for PCE inflation, which usually runs a bit lower.

[^models]: [ACM](https://www.newyorkfed.org/research/data_indicators/term-premia-tabs) uses Treasury yields to estimate expected short rates and the term premium. [Kim-Wright](https://www.federalreserve.gov/data/three-factor-nominal-term-structure-model.htm) also uses survey forecasts. In the waterfall, the first-five-years and next-five-years breakdown approximates forwards from five- and ten-year yields. The [DKW model](https://www.federalreserve.gov/econres/notes/feds-notes/tips-from-tips-update-and-discussions-20190521.html) separates expected real short rates, expected inflation, the premiums investors require for real-rate and inflation risk, and a liquidity premium in TIPS.
