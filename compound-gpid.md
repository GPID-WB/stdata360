---
project-name: "stdata360"
team: "DECDG / GPID -- World Bank"
created: "2026-12-01"
last-reviewed: "2026-12-27"
---

# stdata360

## Objective

stdata360 lets Stata users find datasets and codes and download Data360 data. It calls a separate Python package that handles requests to Data360.

## Key Deliverables

- A Stata package that lists datasets and codes and downloads Data360 data through the separate Python package.
- `stdata360 setup`: one command that prepares a private Python with the tested py-xcore, so users never set up Python themselves (Mac first, Windows in the internal test round).

## Constraints

- Only the separate Python package contacts the Data360 API. The Stata package must call Python and must not connect to the API itself.
- stdata360 never changes the user's permanent Python setting or Terminal settings. `stdata360 setup` installs only into its own folder.

## Current Focus

Step 4b of the roadmap is pilot version 0.7.0 (ClickUp 1gar0bkq4bh). List an agency's datasets with `stdata360 datasets`, then open `stdata360 choose` to pick codes and download the data. The dialog, `db stdata360`, offers the same choices. Use `describe` to look up the full lists. On a Mac, run `stdata360 setup` once after updating for faster starts. Follow `.cg-docs/plans/2026-12-26-guided-choice.md`.
