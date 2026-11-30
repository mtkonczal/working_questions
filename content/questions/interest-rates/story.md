---
title: What Is Going on with Interest Rates?
answer: The 10-year Treasury yield barely moved over the past month, but underneath it real rates rose while inflation compensation fell.
---
*Where on the Treasury curve are rates moving, what accounts for the move, and how much of it reaches homebuyers?*

## What we’re watching

From October 16 to November 16, 2026, the 10-year Treasury yield rose just 3 basis points, to 5.12%. That small net change concealed two larger moves. The real yield rose 18 basis points, while inflation compensation fell 15. One basis point is one hundredth of a percentage point.

## Which maturities moved?

Choose two trading days to compare the curves. Switch to the change in basis points to see where the move was largest. The maturities are equally spaced so the short end is easy to read.

{{chart rates/rates-curve}}

## What Fed path are markets pricing?

On November 17, futures implied an effective federal funds rate of 4.14% after the December 9 meeting and 4.54% after the April 28 meeting. Compare October 29 with November 17: the December rate moved up about 6 basis points, but April moved up 15. More of the repricing came further out.

{{chart rates/rates-fed-path}}

```theory How a futures price becomes a meeting rate
A 30-day fed funds contract priced at F implies a calendar-month average effective rate of **100 − F**, in percent. If a month has D days and a decision after day d takes effect the next day, its average is **[(d × old rate) + ((D − d) × new rate)] / D**.

Solving gives **new rate = [D × (100 − F) − d × old rate] / (D − d)**. December and March use that calculation with the preceding meeting-free month's implied rate. February and May have no scheduled decisions, so their contracts give the post-January and post-April rates directly. This assumes a constant effective rate between scheduled decisions. Futures embed risk premiums and market conventions, so the path is a price-implied average across possible outcomes. [Fed meeting calendar](https://www.federalreserve.gov/monetarypolicy/fomccalendars.htm) · [CME fed funds futures](https://www.cmegroup.com/markets/interest-rates/stirs/30-day-federal-fund.html)
```

## Did the curve steepen or flatten?

On November 16, the 10-year yielded 29 basis points more than the 2-year. A widening gap can mean short rates fell faster or long rates rose faster. The curve comparison distinguishes those episodes. Both the outlook for Fed policy and the compensation investors require to hold longer bonds can affect the slope.

{{chart rates/rates-slope}}

## Did real rates rise, or did inflation compensation rise?

An inflation-protected Treasury pays a real yield. Subtracting it from the nominal yield at the same maturity gives breakeven inflation. Breakevens reflect expected inflation, inflation risk premiums and differences in liquidity. This split accounts for the change in the nominal yield. Separating policy expectations from term premiums requires a model.

{{chart rates/rates-components}}

## Did other markets amplify the move in rates?

Over the week ending November 13, the 10-year yield rose 29 basis points. Investment-grade corporate spreads narrowed 4 basis points and the S&P 500 rose 2.5%. A stronger dollar added pressure for some borrowers. The Treasury selloff and equity rally point in different directions for financing conditions.

{{chart rates/rates-conditions}}

```theory How to read four markets in different units
For yields and spreads quoted in percent, the weekly change in basis points is **100 × (this week − last week)**. For equity and dollar indexes the percent change is **100 × (this week / last week − 1)**. Each week uses the last trading day observed in all four series. The corporate series is an option-adjusted spread. The equity series is a price index, and an increase in the broad dollar index means appreciation.

A financial conditions index would assign weights reflecting how each move affects activity. Here each panel retains its own units and scale. Adding the four numbers would have no economic interpretation.
```

## Did mortgage rates follow Treasuries?

In the week reported November 12, the average 30-year fixed mortgage rate was 7.11%, about 222 basis points above the 10-year Treasury benchmark. When mortgage rates move, the first question is how much came from the benchmark itself.

{{chart rates/rates-mortgage}}

## Where does the mortgage spread go?

Follow the loan from the borrower to the bond investor. The yield on a newly issued, conventional 30-year agency mortgage-backed security trading near par (the *current-coupon yield*) divides the spread into two pieces.

- **Borrower rate less current-coupon yield.** This primary-secondary spread covers servicing, guaranty fees, origination and hedging costs, and lender margins. It can widen when lenders have limited capacity to process applications.
- **Current-coupon yield less Treasury yield.** This secondary spread reflects what investors demand to own mortgage bonds. Borrowers can refinance when rates fall, returning principal just when reinvestment yields are low. When rates rise, refinancing slows and investors hold the old loans longer. Interest-rate volatility and demand for mortgage bonds can therefore move this spread.

In October 2023, Fannie Mae reported a 7.8% mortgage rate, a 4.8% Treasury yield and a 173-basis-point secondary spread. Of the roughly 300 basis points between borrowers and Treasuries, about 127 were between borrowers and the mortgage bond, and 173 were between the bond and Treasuries. The first figure is a residual calculated from rounded rates. [Fannie Mae’s mortgage-rate decomposition](https://www.fanniemae.com/research-and-insights/publications/housing-insights/rate-30-year-mortgage)

The chart tracks the total weekly spread. Splitting the November 12 reading of 222 basis points requires a current-coupon yield averaged over the same survey window.

{{chart rates/rates-mortgage-components show-title}}

{{chart rates/rates-spread}}

## What does the rate mean for a monthly payment?

At 7.11%, a new 30-year mortgage cost about $673 a month for every $100,000 borrowed in the November 12 survey. The same rate on a $400,000 balance means about $2,691 a month. Holding principal fixed isolates the effect of rates from changes in home prices or down payments.

{{chart rates/rates-payment}}

```theory The fixed-payment mortgage formula
Let L be the original principal, m the annual mortgage rate in decimal form divided by 12, and N = 360. The present value of the monthly payments A equals the loan: **L = A × [1 − (1 + m)⁻ᴺ] / m**. Rearranging gives **A = L × m / [1 − (1 + m)⁻ᴺ]**.

This is scheduled principal and interest on a fully amortizing fixed-rate loan. Taxes, insurance, mortgage insurance, points and fees are outside the calculation.
```

## How this works

The Treasury charts use daily constant-maturity yields on dates with observations for all six nominal maturities and the 10-year real yield. The mortgage benchmark averages available 10-year yields from the prior Thursday through the day before publication. Freddie Mac’s weekly series covers conventional conforming purchase mortgages and changed survey methodology in November 2022. All rates are unadjusted. The saved history starts in January 2022.

[Federal Reserve H.15 interest rates](https://www.federalreserve.gov/releases/h15/) · [Freddie Mac mortgage survey methodology](https://www.freddiemac.com/research/insight/20221103-freddie-macs-newly-enhanced-mortgage-rate-survey)

## Blanchard’s question: is r greater than g?

In the four quarters ending September 2026, nominal GDP grew 5.87%. Treasury’s interest rate on outstanding marketable debt averaged 3.40% over the same year. On this backward-looking comparison, **r − g was −2.47 percentage points**. Growth helped dilute the inherited debt relative to national income. A sufficiently large primary deficit can still raise the debt ratio.

{{chart rates/rates-rg}}

```theory Why r minus g matters for the debt ratio
Let b be debt divided by GDP, s the primary surplus divided by current GDP, r the effective nominal interest rate on inherited debt, and g nominal GDP growth. Ignoring stock-flow adjustments, the budget identity is **bₜ = [(1 + rₜ)/(1 + gₜ)] × bₜ₋₁ − sₜ**.

Subtract last year's ratio: **Δbₜ = [(rₜ − gₜ)/(1 + gₜ)] × bₜ₋₁ − sₜ**. At a debt ratio of 100% and the rates above, the interest-growth term alone would reduce the ratio by about 2.33 percentage points of GDP. A primary deficit of the same size would offset it.

Both rates here are nominal. Treasury’s trailing mean of 12 month-end interest rates on marketable debt approximates the cost of the outstanding stock. The exact budget identity uses interest accrued on the corresponding opening debt stock. New borrowing costs feed through as debt rolls over. Blanchard’s longer-run question also depends on future growth, financing costs and risk; a favorable realized gap in one year cannot establish that rolling over debt is costless. [Blanchard, *Public Debt and Low Interest Rates*](https://doi.org/10.1257/aer.109.4.1197) · [Treasury average interest rates](https://fiscaldata.treasury.gov/datasets/average-interest-rates-treasury-securities/)
```
