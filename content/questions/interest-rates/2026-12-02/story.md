---
title: What Is Going on with Interest Rates?
answer: It's a move in the real curve—led by Fed repricing and a 3% long-run real rate—not an inflation scare yet, with term premiums sitting on a higher plateau.
---

## Spoiler: the scorecard

Before walking through the charts, here is the short read as of December 1, 2026. The 10-year Treasury sits at 5.06%, up 27 basis points over the past three months and 97 basis points over the past year. Real yields drove more than 100% of that move. Inflation compensation fell, credit spreads stayed tight, and term premiums remain elevated in level (+0.66% to +0.87%) without blowing out over the past year.

{{chart rates/rates-scorecard}}

## First, what actually moved?

Start with the shape of the move across maturities. Use the quick window buttons (`1m`, `3m`, `YTD`, `1y`) or pick any two trading days in the `From` and `To` dropdowns below, and switch to `Change (bp)` to see where the curve moved most.

**These next two graphics are tied together.** Whenever you change the `From` or `To` date—or click a preset window—in the yield curve immediately below, the 10-year waterfall bridge underneath updates automatically to match that exact window.

{{chart rates/rates-curve}}

Over the past three months (September 1 to December 1, 2026), the 10-year yield climbed 27 basis points, from 4.79% to 5.06%. The bridge below walks from the starting rate to the ending rate step by step. In the default four-step view, near-term real yields (0–5y) added 25 basis points and long-run real yields (5y5y) added 19, while near-term and long-run inflation compensation subtracted 8 and 9 basis points. Use the `Decomposition` dropdown to switch to the two-step Fisher split, NY Fed ACM, Fed Board Kim-Wright, or the four-step Fed Board DKW model.

{{chart rates/rates-waterfall}}

```theory Why the four-step daily bridge adds up exactly
By definition, the 5-year, 5-year forward rate satisfies **y₅y₅y = 2 × y₁₀ − y₅**, so the 10-year yield is the exact average of the spot 5-year yield and the 5y5y forward rate. Splitting both into TIPS real yields and breakeven inflation gives four additive pieces that sum to the exact daily change in the 10-year Treasury: **Δy₁₀ = ½ Δr₅ + (Δr₁₀ − ½ Δr₅) + ½ Δb₅ + (Δb₁₀ − ½ Δb₅)**.

The first two bars separate near-term real rates (0–5y, dominated by the Fed cycle) from long-run real rates (5y5y, reflecting r* and real term premiums). The last two separate near-term inflation pricing from long-run inflation credibility. Switching to ACM, Kim-Wright, or DKW uses Federal Reserve term-structure models to split expected short rates from term premiums directly.
```

## Theory 1: "It's the Fed."

The simplest explanation is monetary policy: markets keep pushing out rate cuts or pricing a higher policy path. If that's doing the work, the 2-year yield leads the selloff and the curve flattens. That is a big part of what happened. Over the past year, the 2-year rose 130 basis points to 4.84%—faster than the 10-year's 97-basis-point climb—and ACM's expected short rate accounted for 84 basis points of the 10-year move.

On December 1, federal funds futures implied an effective rate of 4.16% after the December 9 meeting and 4.59% after the April 28 meeting. Back on September 1, traders priced April at 4.22%. The market isn't just delaying cuts; it has priced a higher path through spring.

{{chart rates/rates-fed-path}}

## Theory 2: "Inflation is coming back."

Tariffs, energy swings, and sticky services prices give investors plenty of reasons to worry about inflation. The bond market's test splits horizons: a jump in 5-year breakevens flags near-term price pressure, while the **5y5y forward breakeven** tests whether the Fed is losing long-run credibility.

So far, inflation fear is not what is pushing yields up. Over the past three months, 10-year breakeven inflation fell 17 basis points to 2.18%. The 5y5y forward breakeven sits at 2.16%—right inside the ~2.2%–2.3% CPI range consistent with the Fed's 2% PCE target.

{{chart rates/rates-breakevens}}

## Theory 3: "Is the bond market signaling a recession?"

An inverted yield curve—short rates sitting above the 10-year—is macroeconomics' most watched recession warning (Estrella and Mishkin 1998). Two nuances matter when reading it. First, the curve stayed deeply inverted through 2022–2024 without a downturn, largely because markets priced Fed cuts from falling inflation rather than a slump. Second, recessions historically arrive *after* the curve un-inverts via a **bull steepener** (2-year yields plunging ahead of emergency cuts), not a **bear flattener** or **bear steepener**.

Right now the curve is upward-sloping: on December 1, the 10-year yielded 22 basis points more than the 2-year and 74 basis points more than the 3-month bill. Corporate credit backs up that read: investment-grade spreads sit at 95 basis points and high-yield spreads at 351—neither looks like recession pricing. Use the window buttons below to compare the current cycle against the 2001, 2008, and 2020 inversions.

{{chart rates/rates-slope}}

## Theory 4: "Growth, AI capex, and a higher neutral rate (r*)."

The more optimistic story says capital is simply in heavier demand: resilient growth, AI infrastructure buildouts, and energy investment have raised the neutral real rate. Two tests belong together here. First, the **5y5y forward real yield**—which strips out the next five years of business-cycle noise—has climbed to 3.07%. That is nearly two full percentage points above the FOMC's median longer-run real dot (1.20%, from a 3.2% nominal median minus the 2% inflation target).

Second, risk assets haven't cracked under 5% Treasuries: the S&P 500 is up 8.7% over the past year alongside tight investment-grade credit spreads. Rising long-run real rates paired with firm equities point to stronger capital demand, not financial stress.

{{chart rates/rates-rstar}}

## Theory 5: "Deficits, supply, and term-premium risk."

The competing explanation for a 3% long-run real yield is sovereign supply: heavy Treasury issuance and quantitative tightening force private investors to absorb more duration, pushing up the **term premium**. Because term premiums aren't directly observable, showing both benchmark Federal Reserve models keeps us honest. On December 1, the NY Fed's ACM model put the 10-year term premium at +0.66 percentage points; the Fed Board's Kim-Wright model put it at +0.87 (as of November 27). Both confirm we are in a positive term-premium regime after a decade near zero—even though neither model shows a fresh term-premium blowout over the past twelve months (+2 bps on ACM).

{{chart rates/rates-term-premium}}

Comparing U.S. yields to Europe or Japan doesn't cleanly isolate U.S. fiscal risk when major economies are running large deficits everywhere. A sharper test is how the **broad U.S. dollar moves when 10-year yields rise**. Stronger U.S. growth or a hawkish Fed usually lifts yields and the dollar together; U.S.-specific fiscal or institutional stress pushes yields up while the dollar falls (the lower-right quadrant below). Over the past 53 weeks, only 12 weeks landed in that stress quadrant, and the overall weekly relationship remains mildly positive.

{{chart rates/rates-yield-dollar}}

## How this works

Daily Treasury nominal yields (`DGS3MO`–`DGS30`), TIPS real yields (`DFII5`, `DFII10`), and breakevens (`T5YIE`, `T10YIE`, `T5YIFR`) come from the Federal Reserve H.15 release via FRED. Term-structure decompositions use the New York Fed's daily ACM model, the Federal Reserve Board's Kim-Wright model (`THREEFY10`, `THREEFYTP10`), and the Fed staff's monthly-updated D'Amico–Kim–Wei (`DKW_updates.csv`) dataset. Fed funds futures come from CBOT 30-day contracts via Yahoo Finance. Corporate credit spreads (ICE BofA IG and HY OAS), the S&P 500, the broad dollar index (`DTWEXBGS`), and the FOMC longer-run median (`FEDTARMDLR`) come from FRED. All rates are unadjusted.

[Federal Reserve H.15](https://www.federalreserve.gov/releases/h15/) · [NY Fed ACM Term Premia](https://www.newyorkfed.org/research/data_indicators/term_premia.html) · [Fed Board DKW Model](https://www.federalreserve.gov/econres/notes/feds-notes/tips-from-tips-update-and-discussions-20190521.html)
