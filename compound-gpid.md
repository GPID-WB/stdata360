---
project-name: "stdata360"
team: "DECDG / GPID -- World Bank"
created: "2026-12-01"
last-reviewed: "2026-12-01"
---

# stdata360

## Objective

stdata360 lets Stata users download Data360 data. It calls a separate Python package, under development in parallel, that handles requests to the Data360 API.

## Key Deliverables

- A Stata package that downloads Data360 data through the separate Python package.

## Constraints

- Only the separate Python package contacts the Data360 API. The Stata package must call Python and must not connect to the API itself.

## Current Focus

Verify that Stata calls Python correctly and retrieves the expected Data360 data. Use the examples in `temp/` with the preliminary Python package while that package is still in development.
