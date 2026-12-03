---
title: What Is Going on with Interest Rates?
answer: It looks more like an increase in real rates than inflation, which points to demand, growth, and government debt.
---
10-year Treasuries are now at 5.06%, up 27 basis points over the past three months and 97 basis points over the past year. Real yields drove more than 100% of that move. Inflation compensation fell, credit spreads stayed tight, and term premiums remain elevated in level (+0.66% to +0.87%) without blowing out over the past year. Here's a quick summary:

{{chart rates/rates-scorecard}}

It's worth looking at how much rates have increased since the beginning of 2025 in the two graphics below. First, we can see Treasury yields by their maturities. We have the last updated one, and then you can click to compare it to earlier. In the second window below, it'll take the same difference between the two and run through four methodologies to decompose the changes between the ten-year Treasury in a waterfall graphic. You can get details on those methods in a footnote here.[^decomp]

{{chart rates/rates-curve}}

{{chart rates/rates-waterfall}}

That's a lot of information. In order to unpack it, let's walk through five theories of what could be the driver.

## Theory 1: The Fed

The Fed has been tightening a lot since the beginning of 2025. this higher policy path leads into a higher level of rates, and we can see the 2-year has risen faster than the 10-year: the 2-year rising 130 basis points compared to 97. The ACM expected short rate accounts for a significant amount of the move. 

 the implicit federal funds future rate shows people are expecting more hikes going into the winter months.

{{chart rates/rates-fed-path}}

## Theory 2: Inflation is back

It is definitely the case that inflation has picked up since 2025, especially following the war with Iran. however, when we're looking at the impact here, we want to split out whether or not longer-term inflation is showing up in the bond market. We can do this by looking at 5y5y forward breakevens to see whether or not inflation is becoming more embedded in financial markets.

so far, we haven't seen that. The Fed's keeping credibility here in terms of inflation coming down in the longer term.

{{chart rates/rates-breakevens}}

## Theory 3: Recession?

Since we want this page to be looking at all potential outcomes, we also need to look to see if there are recession indicators in the current rates environment.  when short rates are higher than longer-term rates, the yield curve is said to have inverted, and it often is a recession warning. Not all the time, of course, as it wasn't the case during peak inflation as it fell in 2022-2023.

Right now, we don't see that here. 

{{chart rates/rates-slope}}

## Theory 4: r*

Another story could just be a demand and growth one. There's significant spending from AI infrastructure buildout and capital is in high demand. If so, that could raise a neutral real rate (r*). Looking at the 5y5y forward real yield, which removes the next 5 years of what's happening in the business cycle, and that has climbed to slightly above 3%. That is significantly higher than what the FOMC believes is longer-term r*.

{{chart rates/rates-rstar}}

Meanwhile, the stock market still is booming, even with interest rates quite high, which points to stronger capital demand.

## Theory 5: Deficits

The last explanation in play is large government deficits, which remain remarkably high given a full-employment environment, and requires private investors to absorb more duration. To test this we look at two Fed models (ACM, Kim-Wright) to measure term premium, with methodology details in a footnote.[^models]

Both models, while being negative for a long period of time, are now in positive territory. The only one is picking up in recent months. 

{{chart rates/rates-term-premium}}

And to have this here as something automated so I can watch it, here's a comparison between 10-year yields and the U.S. dollar moves.

{{chart rates/rates-yield-dollar}}

## Conclusion

What can we conclude as of this last update? Treasuries are a real rate story with break-evens, flat, even with the high inflation of this past year, and there are many indications of strong capital demand. For right now, the bond market's pricing strong demand, resiliency, and an expensive economy.

[^decomp]: **How each decomposition is measured:** *4-step: Horizon × Real/Inflation* compares nominal Treasuries against inflation-protected TIPS at 5 and 10 years, splitting the 10-year move into the first five years (0–5y) and the five years after that (5y5y) for both real rates and inflation compensation ([Federal Reserve H.15](https://www.federalreserve.gov/releases/h15/)). *2-step: Real + Breakeven* subtracts the 10-year TIPS real yield from the 10-year nominal yield. *ACM* and *Kim-Wright* separate expected short-term rates from term premiums using yield-curve models ([NY Fed ACM](https://www.newyorkfed.org/research/data_indicators/term_premia.html); [Fed Board Kim-Wright](https://www.federalreserve.gov/data/nominal-yield-curve.htm)). *DKW 4-step* is a monthly-updated Federal Reserve Board staff model combining nominal Treasuries, TIPS, and inflation surveys to isolate expected real short rates, real term premium, expected inflation, and inflation risk premium ([Fed Board DKW model](https://www.federalreserve.gov/econres/notes/feds-notes/tips-from-tips-update-and-discussions-20190521.html)).

[^models]: **What the ACM and Kim-Wright models do:** Term premiums cannot be observed directly, so Federal Reserve economists infer them from the yield curve. The New York Fed's [ACM model](https://www.newyorkfed.org/research/data_indicators/term_premia.html) extracts five statistical factors purely from daily Treasury prices, making it fast-moving and sensitive to market swings. The Federal Reserve Board's [Kim-Wright model](https://www.federalreserve.gov/data/nominal-yield-curve.htm) uses three yield-curve factors anchored with Blue Chip professional forecasts of future short-term rates, which keeps its estimates smoother. The two often differ on levels by 20 to 50 basis points, but generally agree on direction.
