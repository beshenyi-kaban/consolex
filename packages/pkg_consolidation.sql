CREATE OR REPLACE PACKAGE pkg_consolidation AS
  -- Consolidation engine.
  --
  -- Walks the ownership graph from the topmost parent down and applies
  -- the appropriate consolidation method per subsidiary:
  --
  --   * effective ownership > 50  -> full consolidation (line by line),
  --                                  with non-controlling interest (NCI)
  --                                  for the minority share of equity
  --                                  and net income.
  --   * 20 <= effective <= 50     -> equity method (single-line, share
  --                                  of net income only).
  --   * < 20                      -> cost method (no pickup, dividends
  --                                  recognised as income only).
  --
  -- Effective ownership is the product of the direct ownership chain
  -- from the consolidating parent down to the investee.

  PROCEDURE consolidate(p_period_id IN NUMBER,
                        p_scenario  IN VARCHAR2,
                        p_top_entity_id IN NUMBER);

  FUNCTION effective_ownership(p_top_entity_id IN NUMBER,
                               p_investee_id   IN NUMBER,
                               p_as_of         IN DATE) RETURN NUMBER;
END pkg_consolidation;
/

CREATE OR REPLACE PACKAGE BODY pkg_consolidation AS

  -- Effective ownership pct (0 - 100).
  -- Walks all paths and sums in case of multiple chains (cross-holdings).
  FUNCTION effective_ownership(p_top_entity_id IN NUMBER,
                               p_investee_id   IN NUMBER,
                               p_as_of         IN DATE) RETURN NUMBER
  IS
    v_pct NUMBER := 0;
  BEGIN
    -- Recursive walk via CONNECT BY. The product of pct_owned along
    -- a path gives the effective ownership for that chain; multiple
    -- chains are summed.
    SELECT NVL(SUM(path_pct), 0)
      INTO v_pct
      FROM ( SELECT CONNECT_BY_ROOT parent_entity_id AS root_id,
                    child_entity_id,
                    pct_owned * PRIOR pct_owned AS path_pct
               FROM ownership
              WHERE p_as_of BETWEEN effective_from AND NVL(effective_to, DATE '9999-12-31')
              CONNECT BY NOCYCLE PRIOR child_entity_id = parent_entity_id
              START WITH parent_entity_id = p_top_entity_id )
     WHERE child_entity_id = p_investee_id
       AND root_id         = p_top_entity_id;
    RETURN NVL(v_pct, 0);
  END effective_ownership;

  PROCEDURE consolidate(p_period_id IN NUMBER,
                        p_scenario  IN VARCHAR2,
                        p_top_entity_id IN NUMBER)
  IS
    v_period_end DATE;
    v_pct        NUMBER;
    v_nci_acct   account.account_id%TYPE;
    v_method     VARCHAR2(10);
  BEGIN
    pkg_period.assert_postable(p_period_id);

    SELECT period_end INTO v_period_end FROM period WHERE period_id = p_period_id;

    SELECT account_id INTO v_nci_acct FROM account WHERE account_code = '34000';

    DELETE FROM consol_tb
      WHERE period_id   = p_period_id
        AND scenario_id = p_scenario;

    -- Roll the parent in at 100%.
    INSERT INTO consol_tb(period_id, scenario_id, entity_id, account_id,
                          amount_rpt, nci_rpt)
    SELECT period_id, scenario_id, entity_id, account_id,
           SUM(amount_rpt), 0
      FROM translated_tb
     WHERE period_id   = p_period_id
       AND scenario_id = p_scenario
       AND entity_id   = p_top_entity_id
     GROUP BY period_id, scenario_id, entity_id, account_id;

    -- Walk subsidiaries.
    FOR sub IN ( SELECT DISTINCT entity_id
                   FROM translated_tb
                  WHERE period_id   = p_period_id
                    AND scenario_id = p_scenario
                    AND entity_id  != p_top_entity_id )
    LOOP
      v_pct := effective_ownership(p_top_entity_id, sub.entity_id, v_period_end);

      IF v_pct > 50 THEN
        v_method := 'FULL';
      ELSIF v_pct BETWEEN 20 AND 50 THEN
        v_method := 'EQUITY';
      ELSE
        v_method := 'COST';
      END IF;

      IF v_method = 'FULL' THEN
        -- Bring in 100% of every line; NCI is the minority slice of
        -- equity and net income, captured separately on consol_tb.
        INSERT INTO consol_tb(period_id, scenario_id, entity_id, account_id,
                              amount_rpt, nci_rpt)
        SELECT t.period_id, t.scenario_id, t.entity_id, t.account_id,
               SUM(t.amount_rpt),
               SUM(t.amount_rpt) * (1 - v_pct / 100)
          FROM translated_tb t
          JOIN account       a ON a.account_id = t.account_id
         WHERE t.period_id   = p_period_id
           AND t.scenario_id = p_scenario
           AND t.entity_id   = sub.entity_id
         GROUP BY t.period_id, t.scenario_id, t.entity_id, t.account_id;

      ELSIF v_method = 'EQUITY' THEN
        -- Equity-method: single-line share of net income, posted to
        -- the parent against account 71500 (Equity in earnings of
        -- affiliates).
        INSERT INTO consol_tb(period_id, scenario_id, entity_id, account_id,
                              amount_rpt, nci_rpt)
        SELECT p_period_id, p_scenario, p_top_entity_id,
               (SELECT account_id FROM account WHERE account_code = '71500'),
               SUM(t.amount_rpt) * v_pct,
               0
          FROM translated_tb t
          JOIN account       a ON a.account_id = t.account_id
         WHERE t.period_id   = p_period_id
           AND t.scenario_id = p_scenario
           AND t.entity_id   = sub.entity_id
           AND a.acct_type IN ('R','X');

      END IF;

      pkg_audit.log('pkg_consolidation','PICKUP',
                    'sub='||sub.entity_id||' method='||v_method||
                    ' pct='||v_pct);
    END LOOP;

    -- Apply IC eliminations on top.
    INSERT INTO consol_tb(period_id, scenario_id, entity_id, account_id,
                          amount_rpt, nci_rpt)
    SELECT period_id, scenario_id, entity_id, account_id,
           -SUM(amount_rpt), 0
      FROM ic_elim
     WHERE period_id   = p_period_id
       AND scenario_id = p_scenario
       AND match_status = 'MATCHED'
     GROUP BY period_id, scenario_id, entity_id, account_id;

    COMMIT;
  END consolidate;

END pkg_consolidation;
/

GRANT EXECUTE ON pkg_consolidation TO PUBLIC;
