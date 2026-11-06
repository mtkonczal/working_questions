---
name: anti-design-slop
description: Prevent habitual AI design patterns when creating, editing, reviewing, or refactoring HTML pages, websites, landing pages, dashboards, web applications, UI components, and interactive artifacts. Apply by default to all such work, alongside other design guidance. Enforce the user's visual preferences and review rendered results. Allow exceptions only when the user explicitly requests the specific pattern.
---

# Anti-design-slop

## Governing rule

Treat the twenty patterns below as prohibited defaults. Use a prohibited pattern only when the user explicitly requests that pattern or explicitly requests reproduction of a reference that clearly contains it. Limit the exception to the requested element and task. Do not infer permission from requests for polish, personality, an editorial aesthetic, a modern interface, or a premium look. Do not grant yourself an exception because a pattern seems appropriate. Do not routinely ask the user to waive these rules; choose a compliant design.

Apply this preference when choosing new styling and when reviewing changes. Do not redesign unrelated existing screens merely to remove a pattern. Preserve functionality, semantic meaning, accessibility, visible focus indicators, essential control boundaries, data encodings, code syntax, and mathematical notation. The prohibited patterns concern decorative defaults; the functional cases identified below are outside that scope.

## Twenty prohibited defaults

1. **Decorative tags and pills.** Do not scatter capsule badges, service labels, fake status tags, or announcement pills through pages. Use plain text. Retain actual interactive filters, selected tokens, and meaningful status indicators when the task needs them; avoid capsule styling by default.

2. **Excessive italicized words.** Do not switch a word or half a heading into italic type to manufacture emphasis, especially in oversized hero text. Establish hierarchy through clear wording, size, and weight. Preserve italics required by notation, titles, quotations, or user content.

3. **Instrument Serif.** Do not select Instrument Serif as the default display face. Choose a readable typeface suited to the content without automatically substituting a near-identical high-contrast italic serif treatment. Do not interpret this as a ban on all serif typography.

4. **Negative kerning.** Do not apply negative letter-spacing or tight-tracking utilities to headings as a reflex. Start with the font's native spacing and inspect wrapping and readability.

5. **Over-the-top detailed UI.** Do not fill screens with invented metrics, tiny widgets, redundant controls, miniature charts, fake operational activity, or decorative dashboard chrome. Show the information and actions the task actually requires, with a clear primary action and readable density.

6. **Overused dividers.** Do not add a hairline after every heading, row, section, or column. Establish groups through spacing, alignment, and typography. Keep separators where needed to distinguish real table records or interactive regions, without making them a repeated decorative motif.

7. **Multiple color shades and opacities.** Do not create layers of barely distinguishable grays, low-opacity labels, and numerous near-identical accent shades. Use a small, explicit palette with readable foreground colors. Preserve color scales needed to encode real data and distinguish actual states.

8. **Containers with borders.** Do not put every paragraph, feature, statistic, or content group inside an outlined card, or nest bordered panels for visual polish. Use open layouts and whitespace. Preserve recognizable input boundaries, focus outlines, and boundaries essential to using a control.

9. **Overly detailed diagrams.** Do not invent elaborate architecture diagrams, nested control planes, or tangled connectors as product decoration. When a diagram is requested or materially explains something, show only the entities and relationships needed to answer the question. Use plain text or a table when clearer.

10. **Verbose or redundant text.** Do not repeat the same claim in an eyebrow, heading, subtitle, card body, and call to action. Remove generic marketing filler, long founder-story blocks, and unnecessary explanations. Give each text element a distinct informational purpose. Preserve necessary instructions and substantive user-provided content.

11. **Code breadcrumbs.** Do not prepend decorative labels with `//`, fake paths, terminal prompts, or programming syntax, such as `// data products`. Use ordinary language. Preserve actual code, commands, file paths, and useful navigation breadcrumbs.

12. **Decorative section numbering.** Do not prefix unrelated page sections or feature cards with `01`, `02`, Roman numerals, or chapter-like counters. Use meaningful headings. Retain numbering for actual ordered procedures, rankings, references, and sequences.

13. **Eyebrows.** Do not automatically place a small overline such as "OUR APPROACH" or "INTELLIGENCE PLATFORM" above every heading. Let the heading introduce the content. Retain an actual category or location label only when it conveys navigation or context the heading does not supply, with ordinary readable styling.

14. **Dithering.** Do not apply stippled, grainy, halftone, or dithered image treatments as a shortcut to a distinctive aesthetic. Use clean imagery or flat surfaces.

15. **ASCII images.** Do not decorate a site with ASCII globes, text-art illustrations, terminal maps, or pseudo-technical character art. Use an appropriate image, exact diagram, or no image.

16. **Squircles.** Do not default to squircle-shaped icon tiles, app-like rounded feature tiles, or exaggerated rounded containers. Prefer simple geometry and restrained corner treatment. Do not replace the pattern with a page of equally repetitive sharp-cornered cards.

17. **Excessive monospace fonts.** Do not style ordinary headings, descriptions, labels, or marketing text like a terminal. Reserve monospace for actual code and technical strings that benefit from it; use tabular numerals when numeric alignment is the real need.

18. **All-caps subtitles.** Do not apply uppercase transformations and wide tracking to subtitles, labels, overlines, or secondary headings as a default visual device. Use sentence case. Preserve genuine acronyms, identifiers, and supplied brand names.

19. **Gradient backgrounds.** Do not add gradient page backgrounds, gradient hero panels, glowing color washes, or gradient call-to-action banners as default decoration. Use solid backgrounds. Preserve gradients that encode real data or are inherent in supplied photographs.

20. **Periods in titles.** Do not append decorative periods to headings, feature titles, hero slogans, or button labels, particularly the clipped "Plans first. Acts second." style. Use straightforward headings without terminal punctuation. Preserve punctuation within quotations, abbreviations, code, and substantive prose.

## Design workflow

1. Identify the audience, actual content, key task, and primary action. Read relevant existing design context. Use any explicit user exceptions narrowly.
2. Organize the content before styling. Choose layout, readable typography, spacing, a small solid-color palette, and simple controls from the task's needs. Do not adopt a fixed replacement aesthetic such as beige editorial pages or stark brutalism.
3. Implement the interface with functional interactions and responsive behavior. Apply these rules alongside other design skills. Treat these user-specific preferences as controlling when generic styling advice recommends a prohibited default.
4. Review the implementation for all twenty patterns. Check font choices, letter-spacing, text-transform, italic spans, gradient declarations, border repetition, border-radius, opacity, decorative labels, and redundant text. Treat source searches as clues, not proof of a visual violation.
5. Render and inspect the result at desktop and narrow mobile widths when tools permit. Check the actual visual hierarchy, readable contrast, content density, wrapping, and keyboard focus. Remove prohibited decoration and inspect the changed result again. If rendering is unavailable, state that limitation rather than claiming visual verification.
6. Keep compliance work internal unless the user asks for an audit. When reporting a review, name the concrete offending element and the replacement. Never claim every AI-made design is identifiable from these heuristics.

## Source grounding

Base this preference on the supplied TikTok by @charles.unemployed, "20 AI Design Slop Indicators (In under 30 seconds)." Review covered the narration and one-second frame captures across the approximately 30 seconds of substantive video.

The examples clarify the scope: service capsules for tags; "Small studio. Wide-open thinking." for italic emphasis; "LET'S MAKE IT move." for tight tracking; a dense finance dashboard for excessive detail; repeated project-list rules for dividers; a faded sentence for color/opacity layering; outlined feature grids for containers; a nested agent architecture for diagrams; `// data products` for code labels; Roman-numeral feature columns for numbering; a small lab overline for eyebrows; an ASCII globe; rounded habit tiles; a terminal-themed hero; an uppercase coffee subtitle; a purple gradient banner; and punctuated feature slogans. The video is a source of the user's preferences, not empirical proof that a particular design was AI-generated.

## Portability

Keep this file self-contained. Require no vendor-specific tools, absolute local paths, plugin dependencies, or provider-specific runtime. The same instructions can be used as a SKILL.md in another assistant that supports Markdown skills. Installation and automatic discovery must be configured separately in each host; copying this text does not itself enable a global default.
