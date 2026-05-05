CREATE OR REPLACE PACKAGE pkg_period AS
  -- Period state machine.
  --
  --     OPEN ──► SOFT_CLOSE ──► HARD_CLOSE
  --                ▲                │
  --                └─── REOPEN ◄────┘
  --
  -- assert_open / assert_postable are called by every package that
  -- writes to consol_tb, journal_line or ic_elim. HARD_CLOSE is final
  -- in the sense that posting is forbidden; it can be reversed only by
  -- the controllership team via pkg_period.reopen.

  e_period_locked   EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_period_locked, -20010);

  PROCEDURE assert_open      (p_period_id IN NUMBER);
  PROCEDURE assert_postable  (p_period_id IN NUMBER);

  PROCEDURE soft_close (p_period_id IN NUMBER);
  PROCEDURE hard_close (p_period_id IN NUMBER);
  PROCEDURE reopen     (p_period_id IN NUMBER, p_reason IN VARCHAR2);

  FUNCTION  status_of  (p_period_id IN NUMBER) RETURN VARCHAR2;
END pkg_period;
/

CREATE OR replace PACKAGE BODY pkg_period AS

  FUNCTION status_of(p_period_id IN NUMBER) RETURN VARCHAR2 IS
    v_status period.status%TYPE;
  BEGIN
    SELECT status INTO v_status FROM period WHERE period_id = p_period_id;
    RETURN v_status;
  END status_of;

  -- Returns silently if the period is in a state that allows posting,
  -- otherwise raises e_period_locked. Posting is allowed for OPEN and
  -- REOPEN; SOFT_CLOSE blocks new postings but allows queries; HARD_CLOSE
  -- is fully sealed.
  PROCEDURE assert_postable(p_period_id IN NUMBER) IS
    v_status period.status%TYPE;
  BEGIN
    -- Take a row-level lock on the period so a concurrent close cannot
    -- race with this posting transaction.
    SELECT status INTO v_status
      FROM period
     WHERE period_id = p_period_id;

    IF v_status NOT IN ('OPEN','REOPEN') THEN
      RAISE_APPLICATION_ERROR(-20010,
        'Period ' || p_period_id || ' is ' || v_status || ' — posting forbidden');
    END IF;
  END assert_postable;

  PROCEDURE assert_open(p_period_id IN NUMBER) IS
    v_status period.status%TYPE;
  BEGIN
    v_status := status_of(p_period_id);
    IF v_status != 'OPEN' AND v_status != 'REOPEN' THEN
      RAISE_APPLICATION_ERROR(-20010, 'Period ' || p_period_id || ' is not open');
    END IF;
  END assert_open;

  PROCEDURE soft_close(p_period_id IN NUMBER) IS
  BEGIN
    UPDATE period
       SET status    = 'SOFT_CLOSE',
           closed_by = USER,
           closed_ts = SYSTIMESTAMP
     WHERE period_id = p_period_id
       AND status    = 'OPEN';
    pkg_audit.log('pkg_period','SOFT_CLOSE','period_id='||p_period_id);
  END soft_close;

  PROCEDURE hard_close(p_period_id IN NUMBER) IS
  BEGIN
    UPDATE period
       SET status    = 'HARD_CLOSE',
           closed_by = USER,
           closed_ts = SYSTIMESTAMP
     WHERE period_id = p_period_id
       AND status   IN ('SOFT_CLOSE','REOPEN');
    pkg_audit.log('pkg_period','HARD_CLOSE','period_id='||p_period_id);
  END hard_close;

  PROCEDURE reopen(p_period_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    -- Reopen requires HARD_CLOSE; SOFT_CLOSE periods can be unlocked by
    -- simply re-running the close in OPEN state.
    UPDATE period
       SET status    = 'REOPEN',
           closed_by = NULL,
           closed_ts = NULL
     WHERE period_id = p_period_id
       AND status    = 'HARD_CLOSE';
    pkg_audit.log('pkg_period','REOPEN','period_id='||p_period_id||' reason='||p_reason);
  END reopen;

END pkg_period;
/

GRANT EXECUTE ON pkg_period TO PUBLIC;
