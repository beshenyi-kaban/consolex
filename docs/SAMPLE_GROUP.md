# Sample group expected output

The four-entity group in `scripts/sample_data.sql` produces a
consolidated trial balance whose total debits equal total credits in
USD (rounding tolerance 0.01) for period `202503` / scenario `ACTUAL`.

| Entity | Func ccy | Method     | Effective % |
|--------|----------|------------|-------------|
| 1 USP  | USD      | parent     | n/a         |
| 2 UKL  | GBP      | full       | 100         |
| 3 DEH  | EUR      | full       |  80         |
| 4 JPA  | JPY      | equity     |  30         |

After consolidation the IC AR/AP between USP↔DEH and UKL↔DEH should
fully eliminate to zero (within rounding) on accounts `12500` and
`22500`. Non-controlling interest at DEH is 20% of post-translation
net assets and net income.

The period-end JPY associate (Tokyo Trading KK) contributes a single
line to consolidated revenue via account `71500` (Equity in earnings
of affiliates) for 30% of its net income translated at the average
rate.

## Reproducing

```sql
@schema/01_tables.sql
@schema/02_indexes.sql
@schema/03_constraints.sql
@packages/pkg_audit.sql
@packages/pkg_period.sql
@packages/pkg_fx_translation.sql
@packages/pkg_journal.sql
@packages/pkg_intercompany.sql
@packages/pkg_consolidation.sql
@packages/pkg_validation.sql
@packages/pkg_reporting.sql
@triggers/trg_journal_audit.sql
@procs/run_consolidation.sql
@scripts/sample_data.sql

SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC run_consolidation(202503, 'ACTUAL');
EXEC pkg_reporting.print_consol_tb(202503, 'ACTUAL');
```
