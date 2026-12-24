---
project-name: "stdata360"
team: "DECDG / GPID -- World Bank"
created: "2026-12-01"
last-reviewed: "2026-12-23"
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

Step 1 of the roadmap approved on 23 Dec 2026 (ClickUp 1gar0bkq2jg): use py-xcore 0.9.0 with its tested libraries and give clear messages for a wrong request, no data, and a service failure. Follow `.cg-docs/plans/2026-12-23-py-xcore-090-clear-messages.md`. Step 2 will run py-xcore as a separate program (ClickUp 1gar0bkq2jh).
