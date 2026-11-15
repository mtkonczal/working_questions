# Review prototype design context

The maintained site identity is documented in ../../DESIGN.md. This prototype is a temporary six-direction exploration, not a new production design system. See README.md for rationale and behavioral scope.

The canonical runtime palette and font tokens for these studies are in style.css. The default variables reproduce Blue paper; each body[data-design] selector changes only its provisional theme. Shared chart, select, button and status components consume those variables. No production tokens are edited.

Native platform selects, visible focus, open groups without decorative cards, and chart-first reading order are common to all six studies. No motion, gradients, decorative pills, item lists or invented statistics. Global scrollbar colors and states are defined in style.css.

Chart Desk is the selected base for the follow-up studies. Its navy control strip and white chart surface are shared by all three hybrid variants. The user requested Signal's oversized type while keeping the site's families: Bodoni Moda display, Libre Caslon Text prose, Jost controls and figures. `body.desk-hybrid` and the three `desk-*` selectors in style.css implement that decision. Choosing the exact type hierarchy remains a review decision.
