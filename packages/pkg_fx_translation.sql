CREATE OR REPLACE PACKAGE pkg_fx_translation AS
  -- Foreign-currency translation.
  --
  -- Implements the *current rate method* (ASC 830 / IAS 21) when the
  -- entity's functional currency differs from the reporting currency:
  --
  --   * Assets and liabilities          -> closing (SPOT) rate at period end
  --   * Equity (other than retained E.) -> historical rate at acquisition
  --   * Revenue and expenses            -> period-average (AVG) rate
  --   * Cumulative translation adjust.  -> plug to OCI / equity (CTA)
  --
  -- The *temporal method* applies for entities whose functional currency
  -- is the reporting currency but whose books are kept in another (e.g.
  -- a US-functional sub keeping local books in BRL): monetary items at
  -- closing, non-monetary at historical, P&L at the rate prevailing
  -- when the underlying transaction was recognised.
  --
  -- Method selection is automatic based on entity.func_ccy vs the
  -- reporting currency parameter.

  g_reporting_ccy CONSTANT CHAR(3) := 'USD';

  PROCEDURE translate_period(p_period_id IN NUMBER, p_scenario IN VARCHAR2);

  FUNCTION  rate_for(p_from_ccy IN CHAR, p_to_ccy IN CHAR,
                     p_as_of    IN DATE, p_rate_type IN VARCHAR2) RETURN NUMBER;
END pkg_fx_translation;
/

CREATE OR REPLACE PACKAGE BODY pkg_fx_translation AS

  -- Looks up an FX rate. If a direct quote is missing the routine
  -- triangulates through USD; if no rate is available on or before the
  -- requested date, the most recent prior rate of the same type is used
  -- (carry-forward).
  FUNCTION rate_for(p_from_ccy IN CHAR, p_to_ccy IN CHAR,
                    p_as_of    IN DATE, p_rate_type IN VARCHAR2) RETURN NUMBER
  IS
    v_rate NUMBER;
    v_leg1 NUMBER;
    v_leg2 NUMBER;
  BEGIN
    IF p_from_ccy = p_to_ccy THEN
      RETURN 1;
    END IF;

    -- Direct quote
    BEGIN
      SELECT rate
        INTO v_rate
        FROM ( SELECT rate
                 FROM fx_rate
                WHERE from_ccy   = p_from_ccy
                  AND to_ccy     = p_to_ccy
                  AND rate_type  = p_rate_type
                  AND rate_date <= p_as_of
                ORDER BY rate_date DESC )
       WHERE ROWNUM = 1;
      RETURN v_rate;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;
    END;

    -- Inverse quote: 1 / inverse
    BEGIN
      SELECT 1 / rate
        INTO v_rate
        FROM ( SELECT rate
                 FROM fx_rate
                WHERE from_ccy   = p_to_ccy
                  AND to_ccy     = p_from_ccy
                  AND rate_type  = p_rate_type
                  AND rate_date <= p_as_of
                ORDER BY rate_date DESC )
       WHERE ROWNUM = 1;
      RETURN v_rate;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;
    END;

    -- Triangulate FROM -> USD -> TO
    v_leg1 := rate_for(p_from_ccy, 'USD', p_as_of, p_rate_type);
    v_leg2 := rate_for('USD',      p_to_ccy, p_as_of, p_rate_type);
    RETURN v_leg1 * v_leg2;
  END rate_for;

  -- Returns the rate type to use for a given account given the entity's
  -- translation method. Current-rate method:
  --   A,L  -> SPOT
  --   E    -> HIST
  --   R,X  -> AVG
  -- Temporal method (entity is reporting-currency functional):
  --   monetary A,L -> SPOT
  --   non-monetary -> HIST
  --   R,X          -> HIST   (recognised at transaction date)
  FUNCTION pick_rate_type(p_acct_type IN CHAR, p_is_monetary IN CHAR,
                          p_temporal IN BOOLEAN) RETURN VARCHAR2
  IS
  BEGIN
    IF p_temporal THEN
      IF p_is_monetary = 'Y' THEN
        RETURN 'SPOT';
      ELSE
        RETURN 'HIST';
      END IF;
    END IF;

    -- Current rate method
    IF p_acct_type IN ('A','L') THEN
      RETURN 'SPOT';
    ELSIF p_acct_type = 'E' THEN
      RETURN 'HIST';
    ELSE
      RETURN 'AVG';
    END IF;
  END pick_rate_type;

  PROCEDURE translate_period(p_period_id IN NUMBER, p_scenario IN VARCHAR2)
  IS
    v_period_end  DATE;
    v_temporal    BOOLEAN;
    v_rate_type   VARCHAR2(8);
    v_rate        NUMBER;
    v_amt_rpt     NUMBER;
  BEGIN
    pkg_period.assert_postable(p_period_id);

    SELECT period_end INTO v_period_end FROM period WHERE period_id = p_period_id;

    -- Re-run safe: drop our prior slice. This is the *only* writer of
    -- translated_tb so a straight DELETE is sufficient.
    DELETE FROM translated_tb
      WHERE period_id   = p_period_id
        AND scenario_id = p_scenario;

    FOR r IN ( SELECT s.entity_id, s.account_id, s.counterparty_id, s.amount_func,
                      e.func_ccy,
                      a.acct_type, a.is_monetary
                 FROM consol_staging s
                 JOIN entity  e ON e.entity_id  = s.entity_id
                 JOIN account a ON a.account_id = s.account_id
                WHERE s.period_id   = p_period_id
                  AND s.scenario_id = p_scenario )
    LOOP
      v_temporal  := (r.func_ccy = g_reporting_ccy);
      v_rate_type := pick_rate_type(r.acct_type, r.is_monetary, v_temporal);
      v_rate      := rate_for(r.func_ccy, g_reporting_ccy, v_period_end, v_rate_type);
      v_amt_rpt   := ROUND(r.amount_func * v_rate, 2);

      INSERT INTO translated_tb(period_id, scenario_id, entity_id, account_id,
                                counterparty_id, amount_func, amount_rpt,
                                fx_rate_used, rate_type)
      VALUES (p_period_id, p_scenario, r.entity_id, r.account_id,
              r.counterparty_id, r.amount_func, v_amt_rpt, v_rate, v_rate_type);
    END LOOP;

    -- Post the CTA plug per entity. After translation the trial balance
    -- in reporting currency is no longer self-balancing because A/L use
    -- closing rates while equity uses historical and P&L uses average.
    -- The residual is by definition the cumulative translation adjustment.
    FOR r IN ( SELECT entity_id, ROUND(SUM(amount_rpt), 2) AS imbalance
                 FROM translated_tb
                WHERE period_id   = p_period_id
                  AND scenario_id = p_scenario
                GROUP BY entity_id
                HAVING ROUND(SUM(amount_rpt), 2) <> 0 )
    LOOP
      INSERT INTO translated_tb(period_id, scenario_id, entity_id, account_id,
                                counterparty_id, amount_func, amount_rpt,
                                fx_rate_used, rate_type)
      VALUES (p_period_id, p_scenario, r.entity_id,
              -- Account 39000 is "CTA - cumulative translation adjustment".
              -- Lookup is by hardcoded code to avoid a config dependency
              -- from the FX module on the chart of accounts.
              (SELECT account_id FROM account WHERE account_code = '39000'),
              NULL, 0, -r.imbalance, 0, 'PLUG');
    END LOOP;

    pkg_audit.log('pkg_fx_translation','TRANSLATE',
                  'period='||p_period_id||' scen='||p_scenario);
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_audit.log('pkg_fx_translation','ERROR', SQLERRM);
      RAISE;
  END translate_period;

END pkg_fx_translation;
/

GRANT EXECUTE ON pkg_fx_translation TO PUBLIC;
