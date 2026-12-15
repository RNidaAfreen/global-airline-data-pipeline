
# Suggested incremental Git commits

Use real commits as you build; do not create fake historical commits or claim work happened earlier.

1. `chore: initialize SkyPoints assessment project`
2. `feat: add source workbook profiling and normalization`
3. `feat: add BigQuery raw and staging schemas`
4. `feat: derive age and stale member attributes`
5. `feat: add latest member snapshot and country merges`
6. `feat: flatten partner redemption JSON`
7. `test: add parsing and derived-field unit tests`
8. `docs: document assumptions, data quality and demo flow`

Before submission, run tests, inspect generated CSVs, verify SQL against the target BigQuery environment if available, and update this file/README with the actual results.
