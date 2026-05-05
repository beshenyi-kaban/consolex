-- Top-level driver. Invoked by the close team via:
--   EXEC run_consolidation(202503, 'ACTUAL');
--
-- Steps, in order:
--   1. Validate staging (orphan accounts must be 0).
--   2. Translate every entity's TB into reporting currency.
--   3. Match and eliminate intercompany.
--   4. Walk ownership graph and post pickups + NCI.
--   5. Run post-consolidation validations.
--   6. Soft-close the period.
--
-- A failure at any step rolls the entire run back. A successful run
-- leaves the period in SOFT_CLOSE; controllership manually promotes
-- to HARD_CLOSE after sign-off.

CREATE OR REPLACE PROCEDURE run_consolidation(p_period_id IN NUMBER,
                                              p_scenario  IN VARCHAR2)
IS
  v_top_entity NUMBER;
  v_fails      NUMBER;
BEGIN
  pkg_period.assert_open(p_period_id);

  IF pkg_validation.orphan_accounts(p_period_id, p_scenario) > 0 THEN
    RAISE_APPLICATION_ERROR(-20100, 'Orphan accounts in staging — aborting');
  END IF;

  pkg_fx_translation.translate_period(p_period_id, p_scenario);

  pkg_intercompany.eliminate(p_period_id, p_scenario);

  -- The top of the ownership graph is the entity that has no
  -- effective parent for the period in question.
  SELECT entity_id INTO v_top_entity
    FROM entity
   WHERE parent_entity_id IS NULL
     AND ROWNUM = 1;

  pkg_consolidation.consolidate(p_period_id, p_scenario, v_top_entity);

  v_fails := pkg_validation.run_all(p_period_id, p_scenario);
  IF v_fails > 0 THEN
    RAISE_APPLICATION_ERROR(-20101,
      'Post-consolidation validation failed — ' || v_fails || ' issue(s)');
  END IF;

  pkg_period.soft_close(p_period_id);

  pkg_audit.log('run_consolidation','SUCCESS',
                'period='||p_period_id||' scen='||p_scenario);
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    pkg_audit.log('run_consolidation','FAIL', SUBSTR(SQLERRM, 1, 1000));
    RAISE;
END;
/

GRANT EXECUTE ON run_consolidation TO PUBLIC;
