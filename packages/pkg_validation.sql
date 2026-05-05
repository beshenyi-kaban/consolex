CREATE OR REPLACE PACKAGE pkg_validation AS
  -- Pre- and post-consolidation edits. Returns the count of failures;
  -- the controllership team treats > 0 as a hard stop.

  FUNCTION trial_balance_zero (p_period_id IN NUMBER, p_scenario IN VARCHAR2) RETURN NUMBER;
  FUNCTION ic_unmatched_count (p_period_id IN NUMBER, p_scenario IN VARCHAR2) RETURN NUMBER;
  FUNCTION orphan_accounts    (p_period_id IN NUMBER, p_scenario IN VARCHAR2) RETURN NUMBER;
  FUNCTION run_all            (p_period_id IN NUMBER, p_scenario IN VARCHAR2) RETURN NUMBER;
END pkg_validation;
/

CREATE OR REPLACE PACKAGE BODY pkg_validation AS

  -- Returns the number of entities whose translated TB does not net to zero
  -- in the reporting currency. Tolerance: 0.01 USD per entity (rounding).
  FUNCTION trial_balance_zero(p_period_id IN NUMBER, p_scenario IN VARCHAR2) RETURN NUMBER
  IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM ( SELECT entity_id, SUM(amount_rpt) AS net
               FROM translated_tb
              WHERE period_id   = p_period_id
                AND scenario_id = p_scenario
              GROUP BY entity_id )
     WHERE ABS(net) > 0.01;
    RETURN v_cnt;
  END trial_balance_zero;

  FUNCTION ic_unmatched_count(p_period_id IN NUMBER, p_scenario IN VARCHAR2) RETURN NUMBER
  IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM ic_elim
     WHERE period_id   = p_period_id
       AND scenario_id = p_scenario
       AND match_status = 'UNMATCHED';
    RETURN v_cnt;
  END ic_unmatched_count;

  -- Accounts that appear in staging but are missing from the chart of
  -- accounts. With FK constraints in place this should always be 0;
  -- the check exists for the rare DBA-level data load that bypasses
  -- the application path.
  FUNCTION orphan_accounts(p_period_id IN NUMBER, p_scenario IN VARCHAR2) RETURN NUMBER
  IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt
      FROM consol_staging s
     WHERE s.period_id   = p_period_id
       AND s.scenario_id = p_scenario
       AND NOT EXISTS (SELECT 1 FROM account a WHERE a.account_id = s.account_id);
    RETURN v_cnt;
  END orphan_accounts;

  FUNCTION run_all(p_period_id IN NUMBER, p_scenario IN VARCHAR2) RETURN NUMBER
  IS
    v_total NUMBER := 0;
  BEGIN
    v_total := v_total + trial_balance_zero(p_period_id, p_scenario);
    v_total := v_total + ic_unmatched_count(p_period_id, p_scenario);
    v_total := v_total + orphan_accounts   (p_period_id, p_scenario);
    pkg_audit.log('pkg_validation','RUN_ALL',
                  'period='||p_period_id||' scen='||p_scenario||' fails='||v_total);
    RETURN v_total;
  END run_all;

END pkg_validation;
/

GRANT EXECUTE ON pkg_validation TO PUBLIC;
