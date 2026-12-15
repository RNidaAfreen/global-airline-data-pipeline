# Development and Submission Checklist

## Suggested Commit Structure

The following commit messages represent logical stages of development. They are suggestions for organizing changes, not a record of commits that have already been made.

1. `chore: initialize SkyPoints assessment project`
2. `feat: add source workbook profiling and normalization`
3. `feat: add BigQuery raw and staging schemas`
4. `feat: derive age and stale member attributes`
5. `feat: add latest member snapshot and country merges`
6. `feat: flatten partner redemption JSON`
7. `test: add parsing and derived-field unit tests`
8. `docs: document assumptions, data quality and demo flow`

Use actual commits as changes are completed. Do not create artificial historical commits or claim work was completed earlier than it was.

## Pre-Submission Checklist

- [x] Create the project structure and add the supplied source workbooks.
- [x] Implement Python source normalization and CSV generation.
- [x] Create BigQuery table definitions.
- [x] Add member transformation and country-specific current-state logic.
- [x] Add redemption JSON parsing and transaction processing SQL.
- [x] Add data quality validation queries.
- [x] Add Python unit tests.
- [x] Generate and inspect the local output CSV files.
- [x] Document architecture, assumptions and implementation decisions.
- [ ] Review all project files and confirm the final folder structure.
- [ ] Run the Python unit tests again before submission.
- [ ] Verify SQL scripts against a BigQuery environment, if available.
- [ ] Commit the final documentation and code updates.
- [ ] Push the project to a public GitHub or GitLab repository.
- [ ] Verify that the repository link is accessible.

## Validation Results

The local Python data preparation script was executed using the supplied India, USA and Australia workbooks.

- Accepted member records: 8
- Data quality issues identified: 4
- Rejected member records: 1
- Python unit tests: 6 passed

The BigQuery SQL scripts are prepared but have not yet been executed against a live GCP project. This should be stated clearly during the demonstration.