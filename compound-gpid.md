---
project-name: "stdata360"
team: "DECDG / GPID -- World Bank"
created: "2026-12-01"
last-reviewed: "2026-12-24"
---

# stdata360

## Objective

stdata360 lets Stata users download Data360 data. It calls a separate Python package, under development in parallel, that handles requests to the Data360 API.

## Key Deliverables

- A Stata package that downloads Data360 data through the separate Python package.
- `stdata360 setup`: one command that prepares a private Python with the tested py-xcore, so users never set up Python themselves (Mac first, Windows in the internal test round).

## Constraints

- Only the separate Python package contacts the Data360 API. The Stata package must call Python and must not connect to the API itself.
- stdata360 never changes the user's permanent Python setting or Terminal settings. `stdata360 setup` installs only into its own folder.

## Current Focus

Step 3 of the roadmap is pilot version 0.5.0. It brings values and yearly periods into Stata as numbers (ClickUp 1gar0bkq2jj), lets users choose data by name with `filters()` (ClickUp 1gar0bkq2jk), and names the frame when `frame()` is omitted (ClickUp 1gar0bkpax5). Follow `.cg-docs/plans/2026-12-24-numbers-names-default-frames.md`.
