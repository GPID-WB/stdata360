---
project-name: "stdata360"
team: "DECDG / GPID -- World Bank"
created: "2026-12-01"
last-reviewed: "2026-12-08"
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

Milestone 3 on the owner's Mac: build `stdata360 setup` and the automatic switch to its private Python, following `.cg-docs/plans/2026-12-08-stdata360-setup.md` (ClickUp 1gar0bkpcvz); default frame names and a clear message when a series has no data come next. Before next week's meeting with Tony, the py-xcore developer, review the suggestions for py-xcore (ClickUp 1gar0bkpaxa).
