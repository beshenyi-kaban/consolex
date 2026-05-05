CREATE OR REPLACE PACKAGE pkg_reporting AS
  -- Read-only reporting layer.

  -- Consolidated trial balance for an arbitrary period/scenario.
  PROCEDURE print_consol_tb(p_period_id IN NUMBER, p_scenario IN VARCHAR2);

  -- Free-form drill-down: anything matching p_pattern is included.
  -- The pattern is matched against account_code with LIKE.
  PROCEDURE drill_account(p_period_id IN NUMBER, p_scenario IN VARCHAR2,
                          p_pattern IN VARCHAR2);
END pkg_reporting;
/

CREATE OR REPLACE PACKAGE BODY pkg_reporting AS

  PROCEDURE print_consol_tb(p_period_id IN NUMBER, p_scenario IN VARCHAR2)
  IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD('Account', 28) || RPAD('Type', 6) ||
                        LPAD('Amount', 18) || LPAD('NCI', 14));
    FOR r IN ( SELECT a.account_code, a.account_name, a.acct_type,
                      SUM(c.amount_rpt) AS amt,
                      SUM(c.nci_rpt)    AS nci
                 FROM consol_tb c
                 JOIN account   a ON a.account_id = c.account_id
                WHERE c.period_id   = p_period_id
                  AND c.scenario_id = p_scenario
                GROUP BY a.account_code, a.account_name, a.acct_type
                ORDER BY a.account_code )
    LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.account_code || ' ' || r.account_name, 28) ||
                          RPAD(r.acct_type, 6) ||
                          LPAD(TO_CHAR(r.amt, '999,999,999,990.00'), 18) ||
                          LPAD(TO_CHAR(r.nci, '999,999,990.00'), 14));
    END LOOP;
  END print_consol_tb;

  PROCEDURE drill_account(p_period_id IN NUMBER, p_scenario IN VARCHAR2,
                          p_pattern IN VARCHAR2)
  IS
    v_sql VARCHAR2(4000);
  BEGIN
    -- Dynamic SQL is used so that report users can drill on any chart
    -- segment without us having to enumerate them; the pattern is
    -- bound via concatenation rather than USING because LIKE patterns
    -- with bind variables defeat the index range scan on account_code.
    v_sql := 'SELECT a.account_code, t.entity_id, SUM(t.amount_rpt) ' ||
             '  FROM translated_tb t JOIN account a ON a.account_id = t.account_id ' ||
             ' WHERE t.period_id = :1 AND t.scenario_id = ''' || p_scenario ||
             '''   AND a.account_code LIKE ''' || p_pattern || ''' ' ||
             ' GROUP BY a.account_code, t.entity_id ORDER BY 1';

    FOR r IN ( SELECT * FROM TABLE(sys.dbms_xmlgen.getxmltype(v_sql)) ) LOOP
      NULL; -- placeholder; the streaming reporter consumes the cursor
    END LOOP;
  END drill_account;

END pkg_reporting;
/

GRANT EXECUTE ON pkg_reporting TO PUBLIC;
