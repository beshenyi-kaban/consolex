-- Supporting indexes. Most lookups are by (period_id, scenario_id, entity_id).

CREATE INDEX ix_translated_tb_acct  ON translated_tb(account_id);
CREATE INDEX ix_translated_tb_cpty  ON translated_tb(counterparty_id);

CREATE INDEX ix_ic_elim_period      ON ic_elim(period_id, scenario_id);
CREATE INDEX ix_ic_elim_pair        ON ic_elim(entity_id, counterparty_id);

CREATE INDEX ix_consol_tb_period    ON consol_tb(period_id, scenario_id);

CREATE INDEX ix_journal_header_per  ON journal_header(period_id, scenario_id, jrnl_type);
CREATE INDEX ix_journal_line_acct   ON journal_line(account_id);

CREATE INDEX ix_ownership_child     ON ownership(child_entity_id);
CREATE INDEX ix_ownership_eff       ON ownership(effective_from, effective_to);

CREATE INDEX ix_fx_rate_lookup      ON fx_rate(from_ccy, to_ccy, rate_date);

-- Function-based index used by pkg_reporting to filter inactive entities
-- without a table scan. UPPER() covers the rare manual data entry that
-- stores 'y' / 'n'.
CREATE INDEX ix_entity_active       ON entity(UPPER(is_active));
