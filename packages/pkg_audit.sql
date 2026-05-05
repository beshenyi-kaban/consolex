CREATE OR REPLACE PACKAGE pkg_audit AS
  -- Append-only audit trail. All state-changing entry points must call
  -- pkg_audit.log/3 with a free-form details string. Audit rows are
  -- never updated and never deleted by the application.
  PROCEDURE log(p_module IN VARCHAR2, p_action IN VARCHAR2, p_details IN VARCHAR2);
END pkg_audit;
/

CREATE OR REPLACE PACKAGE BODY pkg_audit AS

  PROCEDURE log(p_module IN VARCHAR2, p_action IN VARCHAR2, p_details IN VARCHAR2)
  IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    INSERT INTO audit_log(audit_id, os_user, db_user, module, action, details)
    VALUES (seq_audit_id.NEXTVAL,
            SYS_CONTEXT('USERENV','OS_USER'),
            USER,
            p_module,
            p_action,
            SUBSTR(p_details, 1, 2000));
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      -- Audit failures must not abort the calling transaction. Operations
      -- has standing instructions to grep the alert log for ORA- traces.
      NULL;
  END log;

END pkg_audit;
/

GRANT EXECUTE ON pkg_audit TO PUBLIC;
