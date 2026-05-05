# consolex

Oracle PL/SQL multi-entity general-ledger consolidation engine.

`consolex` posts intercompany eliminations, translates foreign-currency
ledgers to the reporting currency, and produces the consolidated trial
balance for a corporate group with arbitrary ownership chains. It is
designed to run as a month-end batch on top of an existing GL — the
source ledgers are never modified; consolidation entries are written to
a dedicated `CONSOL_LEDGER` schema keyed by `(period_id, scenario_id)`.

## Architecture

```
   source GL  ─►  CONSOL_STAGING  ─►  pkg_fx_translation  ─►  TRANSLATED_TB
                                            │
                                            ▼
                                    pkg_intercompany ─► IC_ELIMS
                                            │
                                            ▼
                                    pkg_consolidation ─► CONSOL_TB (NCI, equity pickup)
                                            │
                                            ▼
                                    pkg_reporting     ─► CFS / schedules
```

The driver `procs/run_consolidation.sql` orchestrates a period close.
Each step is idempotent at the `(period_id, scenario_id, entity_id)`
grain — re-running a step deletes its own slice before reposting. The
period lifecycle (`OPEN → SOFT_CLOSE → HARD_CLOSE → REOPEN`) is managed
by `pkg_period`; once a period is `HARD_CLOSE` no further entries can
be posted.

## Modules

| Package | Responsibility |
|---------|----------------|
| `pkg_fx_translation` | Current-rate / temporal method, CTA bookkeeping |
| `pkg_intercompany`   | Two-sided IC matching, residual sweeping |
| `pkg_consolidation`  | Ownership graph, full / proportional / equity, NCI |
| `pkg_journal`        | Consolidation-journal posting, reversal, audit |
| `pkg_period`         | Period state machine, locks |
| `pkg_validation`     | Pre/post edits, debit-credit balance, OOB checks |
| `pkg_audit`          | Append-only audit trail |
| `pkg_reporting`      | Trial balance, supporting schedules, footnote feeds |

## Running

```sql
@schema/01_tables.sql
@schema/02_indexes.sql
@schema/03_constraints.sql
@packages/pkg_audit.sql
@packages/pkg_period.sql
@packages/pkg_fx_translation.sql
@packages/pkg_intercompany.sql
@packages/pkg_consolidation.sql
@packages/pkg_journal.sql
@packages/pkg_validation.sql
@packages/pkg_reporting.sql
@triggers/trg_journal_audit.sql

EXEC consolex.run_consolidation(p_period_id => 202503, p_scenario => 'ACTUAL');
```

## Conventions

- All amounts are stored in the entity's *functional* currency on
  `CONSOL_STAGING`, and in the *reporting* currency (USD by default)
  on `TRANSLATED_TB` and downstream tables.
- Ownership percentages are stored as `NUMBER(7,4)` in the range
  `[0, 100]`. Consolidation methods follow the standard thresholds:
  `>50` full, `[20, 50]` equity, `<20` cost.
- Sign convention: debits positive, credits negative. The trial
  balance must sum to zero per entity per period.
- Time-stamped audit rows are written by `pkg_audit.log/3` from every
  state-changing entry point. Audit rows are never updated.

## Testing

`scripts/sample_data.sql` loads a small four-entity group (US parent,
UK sub, DE sub, JP minority-owned associate) over three periods so a
full close can be exercised end-to-end. See `docs/SAMPLE_GROUP.md` for
the expected consolidated TB.
