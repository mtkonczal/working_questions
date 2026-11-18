/* The case for and against every option, one sentence each. Shared by the dropdown studies and Mr. Capital Share's tour.
   Claims are attributed where they come from a paper; everything else is accounting. Keep each under ~30 words. */
window.LS_ARGS = {
  scope: {
    total: { pro: 'Counts everyone who works, so it answers the distribution question directly.', con: 'Forces every choice below: the self-employed, housing, government.' },
    corporate: { pro: 'No self-employed income to split and no imputed rent; Karabarbounis’s other preferred measure.', con: 'Covers only half to three-fifths of GDP, and that slice grew, so composition moves the line.' },
    nonfin: { pro: 'Drops banks, whose output is mostly margins and fees and hard to measure. A standard measure in macro work.', con: 'Smaller still, and it drops a sector where a lot of very high pay goes.' }
  },
  props: {
    share: { pro: 'Assumes the self-employed use labor like everyone else, so nobody has to guess their wage. Karabarbounis’s pick.', con: 'Proprietors drop out entirely, so the shrinking of family farms and shops cannot move the line.' },
    wage: { pro: 'The BLS method: credit each self-employed worker with the average employee’s pay.', con: 'Values 1948 farm hours at factory pay, which pushes the early level very high and makes the fall look steepest.' },
    capital: { pro: 'The old, simple convention: only paychecks count as labor.', con: 'A plumber’s income is mostly her work, not her van. It also makes the 1940s look low.' },
    half: { pro: 'Splits the difference. A common rule of thumb in quick estimates.', con: 'Arbitrary: the right split surely differs between a farm and a law partnership.' },
    most: { pro: 'Smith, Yagan, Zidar and Zwick (2019) find about three-quarters of top pass-through profit is a return to the owner’s own skill.', con: 'Their estimate is for top earners in recent tax data, not 1948 farmers.' },
    labor: { pro: 'Treats self-employment as work, which most of it is.', con: 'Ignores the van, the farm and the shop entirely. An upper bound.' }
  },
  taxes: {
    split: { pro: 'Sales and property taxes go to neither workers nor owners, so leave them out of the pie.', con: 'Someone ends up bearing the tax; splitting it evenly is a convenient guess.' },
    capital: { pro: 'Simplest: labor’s share of everything produced.', con: 'A sales-tax hike would show up as a fall in labor’s share.' }
  },
  housing: {
    in: { pro: 'A house is capital earning a return; owning a home is owning capital. Karabarbounis keeps it.', con: 'Most of it is rent homeowners pay themselves, imputed and measured with error.' },
    out: { pro: 'Rognlie (2015) finds housing drives most of the long rise in the net capital share. Take it out to see business.', con: 'Rising home values are part of how capital’s slice really grew.' }
  },
  govt: {
    in: { pro: 'Government is the largest employer; its payroll is part of how income is divided.', con: 'By convention government books no profit, so its labor share is set by accounting rules.' },
    out: { pro: 'To study business decisions and technology, look only at the private sector.', con: 'Government’s size swung hugely in the 1940s, so taking it out reshapes the early years.' }
  },
  dep: {
    gross: { pro: 'Worn-out machines use real resources, and firms decide on gross output. Karabarbounis prefers gross.', con: 'Fast-wearing computers and software inflate capital’s gross slice without making owners richer.' },
    net: { pro: 'Nobody can spend depreciation; net income is what is actually divided (Rognlie 2015; Bridgman 2018).', con: 'Depreciation is estimated, not observed, so the net share carries more measurement error.' }
  },
  ipp: {
    capitalized: { pro: 'Software and R&D are used for years, like machines. BEA has counted them as investment since 1999 and 2013.', con: 'Much of it is employees’ own work; capitalizing it turns a labor cost into capital income.' },
    expensed: { pro: 'Koh, Santaeulàlia-Llopis and Zheng (2020) attribute much of the long-run decline to capitalizing intellectual property.', con: 'Treating software like paper clips hides capital the economy really built.' }
  },
  income: {
    gdp: { pro: 'The standard denominator, measured from spending.', con: 'The wages on top come from the income side, so the statistical discrepancy creeps in.' },
    gdi: { pro: 'Numerator and denominator from the same income accounts.', con: 'In practice it barely matters here: the two differ only by the statistical discrepancy.' }
  },
  from: {
    1929: { pro: 'The start of the national accounts.', con: 'Depression and war make the 1930s and 1940s swing wildly. Solow (1958) doubted the share was ever constant.' },
    1948: { pro: 'Postwar, and where the CPS and quarterly accounts begin.', con: 'A few odd late-1940s readings can make the decline look like a round trip.' },
    1980: { pro: 'Before the long slide; where most decline stories start.', con: 'A high point for some measures, which exaggerates the fall.' },
    2000: { pro: 'Where nearly every measure turns down.', con: 'A short window that starts at the dot-com peak.' }
  }
};
// Short labels for dropdown rows.
window.LS_SHORT = { scope: 'Whose income', props: 'Self-employed income', taxes: 'Sales and property taxes', housing: 'Housing', govt: 'Government',
  dep: 'Depreciation', ipp: 'Software and R&D', income: 'Measure of the economy', from: 'Start year' };
