CREATE OR REPLACE PACKAGE pkg_journal AS
  -- Consolidation journal posting.
  --
  -- All consolidation packages call post_simple to write a single
  -- balanced line. Multi-line journals (e.g. NCI bookings) are written
  -- via post_pair, which guarantees a self-balancing two-line entry.
  --
  -- Reversals create a new journal_header that points back at the
  -- original via reversed_by; the original is left intact for audit.

  PROCEDURE post_simple(p_period_id  IN NUMBER,
                        p_scenario   IN VARCHAR2,
                        p_jrnl_type  IN VARCHAR2,
                        p_entity_id  IN NUMBER,
                        p_account_id IN NUMBER,
                        p_amount_rpt IN NUMBER,
                        p_memo       IN VARCHAR2);

  PROCEDURE post_pair  (p_period_id  IN NUMBER,
                        p_scenario   IN VARCHAR2,
                        p_jrnl_type  IN VARCHAR2,
                        p_entity_id  IN NUMBER,
                        p_dr_account IN NUMBER,
                        p_cr_account IN NUMBER,
                        p_amount_rpt IN NUMBER,
                        p_memo       IN VARCHAR2);

  PROCEDURE reverse    (p_journal_id IN NUMBER, p_reason IN VARCHAR2);
END pkg_journal;
/

CREATE OR REPLACE PACKAGE BODY pkg_journal AS

  PROCEDURE post_simple(p_period_id  IN NUMBER,
                        p_scenario   IN VARCHAR2,
                        p_jrnl_type  IN VARCHAR2,
                        p_entity_id  IN NUMBER,
                        p_account_id IN NUMBER,
                        p_amount_rpt IN NUMBER,
                        p_memo       IN VARCHAR2)
  IS
    v_jid NUMBER;
  BEGIN
    pkg_period.assert_postable(p_period_id);

    v_jid := seq_journal_id.NEXTVAL;
    INSERT INTO journal_header(journal_id, period_id, scenario_id, jrnl_type,
                               source_ref, created_by)
    VALUES (v_jid, p_period_id, p_scenario, p_jrnl_type, p_memo, USER);

    INSERT INTO journal_line(journal_id, line_no, entity_id, account_id,
                             amount_rpt, memo)
    VALUES (v_jid, 1, p_entity_id, p_account_id, p_amount_rpt, p_memo);
  END post_simple;

  PROCEDURE post_pair(p_period_id  IN NUMBER,
                      p_scenario   IN VARCHAR2,
                      p_jrnl_type  IN VARCHAR2,
                      p_entity_id  IN NUMBER,
                      p_dr_account IN NUMBER,
                      p_cr_account IN NUMBER,
                      p_amount_rpt IN NUMBER,
                      p_memo       IN VARCHAR2)
  IS
    v_jid NUMBER;
  BEGIN
    pkg_period.assert_postable(p_period_id);

    v_jid := seq_journal_id.NEXTVAL;
    INSERT INTO journal_header(journal_id, period_id, scenario_id, jrnl_type,
                               source_ref, created_by)
    VALUES (v_jid, p_period_id, p_scenario, p_jrnl_type, p_memo, USER);

    INSERT INTO journal_line VALUES (v_jid, 1, p_entity_id, p_dr_account,  p_amount_rpt, p_memo);
    INSERT INTO journal_line VALUES (v_jid, 2, p_entity_id, p_cr_account,  p_amount_rpt, p_memo);
  END post_pair;

  PROCEDURE reverse(p_journal_id IN NUMBER, p_reason IN VARCHAR2)
  IS
    v_orig journal_header%ROWTYPE;
    v_new  NUMBER;
  BEGIN
    SELECT * INTO v_orig FROM journal_header WHERE journal_id = p_journal_id;

    pkg_period.assert_postable(v_orig.period_id);

    v_new := seq_journal_id.NEXTVAL;
    INSERT INTO journal_header(journal_id, period_id, scenario_id, jrnl_type,
                               source_ref, created_by, reversed_by)
    VALUES (v_new, v_orig.period_id, v_orig.scenario_id, v_orig.jrnl_type,
            'REV: '||p_reason, USER, p_journal_id);

    INSERT INTO journal_line(journal_id, line_no, entity_id, account_id,
                             amount_rpt, memo)
    SELECT v_new, line_no, entity_id, account_id, amount_rpt, 'REV ' || memo
      FROM journal_line
     WHERE journal_id = p_journal_id;

    UPDATE journal_header SET reversed_by = v_new WHERE journal_id = p_journal_id;

    pkg_audit.log('pkg_journal','REVERSE',
                  'orig='||p_journal_id||' new='||v_new||' reason='||p_reason);
  END reverse;

END pkg_journal;
/

GRANT EXECUTE ON pkg_journal TO PUBLIC;
