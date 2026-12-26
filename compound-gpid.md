---
project-name: "stdata360"
team: "DECDG / GPID -- World Bank"
created: "2026-12-01"
last-reviewed: "2026-12-26"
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

Step 4 of the roadmap is pilot version 0.6.0 (ClickUp 1gar0bkq2jm). Start with an agency in `stdata360 datasets`, look up a dataset's columns and codes in `stdata360 describe`, then use those codes in `stdata360 get`. The listings go to Results and can also be copied to a frame. Follow `.cg-docs/plans/2026-12-25-list-datasets-and-codes.md`.
