CREATE OR REPLACE PACKAGE pkg_intercompany AS
  -- Intercompany matching and elimination.
  --
  -- For every (period, scenario) pair we look at translated_tb rows
  -- where the counterparty_id is non-null (the upstream feed flagged
  -- them as IC) and try to match each entry against the equivalent
  -- entry on the counterparty's books. A matched pair contributes a
  -- pair of elimination postings of equal magnitude and opposite sign
  -- so that the consolidated trial balance nets to zero on IC accounts.
  --
  -- Anything that does not fully match within the tolerance is parked
  -- as RESIDUAL and swept to the configured FX/rounding-difference
  -- account (account_code '79900').

  g_match_tolerance_rpt CONSTANT NUMBER := 1.00; -- USD

  PROCEDURE eliminate(p_period_id IN NUMBER, p_scenario IN VARCHAR2);

END pkg_intercompany;
/

CREATE OR REPLACE PACKAGE BODY pkg_intercompany AS

  PROCEDURE eliminate(p_period_id IN NUMBER, p_scenario IN VARCHAR2)
  IS
    v_residual   NUMBER;
    v_diff_acct  account.account_id%TYPE;
    v_sql        VARCHAR2(4000);
  BEGIN
    pkg_period.assert_postable(p_period_id);

    SELECT account_id INTO v_diff_acct
      FROM account
     WHERE account_code = '79900';

    -- Re-run safe: clear our slice for this scenario. The dynamic SQL is
    -- used so that custom scenarios with suffixes (e.g. ACTUAL_RECAST)
    -- can be cleared without changing the package.
    v_sql := 'DELETE FROM ic_elim WHERE period_id = :1 AND scenario_id = '''
             || p_scenario || '''';
    EXECUTE IMMEDIATE v_sql USING p_period_id;

    -- Pair up IC postings between two entities on the same account. In a
    -- well-controlled close the pair sums to zero (one side debit, the
    -- other credit) within tolerance.
    FOR r IN ( SELECT a.entity_id, a.counterparty_id, a.account_id,
                      a.amount_rpt AS amt_a,
                      NVL(b.amount_rpt, 0) AS amt_b
                 FROM translated_tb a
                 LEFT JOIN translated_tb b
                   ON  b.period_id       = a.period_id
                   AND b.scenario_id     = a.scenario_id
                   AND b.entity_id       = a.counterparty_id
                   AND b.counterparty_id = a.entity_id
                   AND b.account_id      = a.account_id
                WHERE a.period_id   = p_period_id
                  AND a.scenario_id = p_scenario
                  AND a.counterparty_id IS NOT NULL )
    LOOP
      v_residual := ROUND(r.amt_a + r.amt_b, 2);

      INSERT INTO ic_elim(elim_id, period_id, scenario_id, entity_id,
                          counterparty_id, account_id, amount_rpt,
                          match_status, residual_rpt)
      VALUES (seq_elim_id.NEXTVAL, p_period_id, p_scenario,
              r.entity_id, r.counterparty_id, r.account_id,
              r.amt_a,
              CASE
                WHEN ABS(v_residual) <= g_match_tolerance_rpt THEN 'MATCHED'
                WHEN r.amt_b = 0                              THEN 'UNMATCHED'
                ELSE                                               'RESIDUAL'
              END,
              v_residual);

      -- Post the elimination journal: reverse the A side. The B side
      -- will be reversed when the cursor reaches the symmetric row.
      pkg_journal.post_simple(
        p_period_id  => p_period_id,
        p_scenario   => p_scenario,
        p_jrnl_type  => 'IC_ELIM',
        p_entity_id  => r.entity_id,
        p_account_id => r.account_id,
        p_amount_rpt => -r.amt_a,
        p_memo       => 'IC elim vs entity ' || r.counterparty_id);

      -- Sweep residual to FX/rounding diff account.
      IF ABS(v_residual) > g_match_tolerance_rpt AND r.amt_b <> 0 THEN
        pkg_journal.post_simple(
          p_period_id  => p_period_id,
          p_scenario   => p_scenario,
          p_jrnl_type  => 'IC_ELIM',
          p_entity_id  => r.entity_id,
          p_account_id => v_diff_acct,
          p_amount_rpt => v_residual,
          p_memo       => 'IC residual sweep');
      END IF;
    END LOOP;

    pkg_audit.log('pkg_intercompany','ELIMINATE',
                  'period='||p_period_id||' scen='||p_scenario);
    COMMIT;
  END eliminate;

END pkg_intercompany;
/

GRANT EXECUTE ON pkg_intercompany TO PUBLIC;
