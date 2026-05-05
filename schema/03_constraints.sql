-- Foreign keys and referential constraints. Deferrable so that the bulk
-- loader in pkg_journal can insert header + lines in a single transaction.

ALTER TABLE entity
  ADD CONSTRAINT fk_entity_parent
  FOREIGN KEY (parent_entity_id) REFERENCES entity(entity_id);

ALTER TABLE ownership
  ADD CONSTRAINT fk_own_parent FOREIGN KEY (parent_entity_id) REFERENCES entity(entity_id);

ALTER TABLE ownership
  ADD CONSTRAINT fk_own_child  FOREIGN KEY (child_entity_id)  REFERENCES entity(entity_id);

ALTER TABLE consol_staging
  ADD CONSTRAINT fk_stg_entity  FOREIGN KEY (entity_id)  REFERENCES entity(entity_id);

ALTER TABLE consol_staging
  ADD CONSTRAINT fk_stg_account FOREIGN KEY (account_id) REFERENCES account(account_id);

ALTER TABLE consol_staging
  ADD CONSTRAINT fk_stg_period  FOREIGN KEY (period_id)  REFERENCES period(period_id);

ALTER TABLE translated_tb
  ADD CONSTRAINT fk_tt_entity  FOREIGN KEY (entity_id)  REFERENCES entity(entity_id);

ALTER TABLE translated_tb
  ADD CONSTRAINT fk_tt_account FOREIGN KEY (account_id) REFERENCES account(account_id);

ALTER TABLE ic_elim
  ADD CONSTRAINT fk_ic_entity FOREIGN KEY (entity_id) REFERENCES entity(entity_id);

ALTER TABLE consol_tb
  ADD CONSTRAINT fk_ctb_account FOREIGN KEY (account_id) REFERENCES account(account_id);

ALTER TABLE journal_line
  ADD CONSTRAINT fk_jl_header FOREIGN KEY (journal_id) REFERENCES journal_header(journal_id)
  DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE journal_line
  ADD CONSTRAINT fk_jl_account FOREIGN KEY (account_id) REFERENCES account(account_id);

ALTER TABLE journal_line
  ADD CONSTRAINT fk_jl_entity  FOREIGN KEY (entity_id)  REFERENCES entity(entity_id);
