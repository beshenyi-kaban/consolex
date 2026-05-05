-- Audit trigger on journal_header. Captures every insert and reversal so
-- that the audit log carries a 1:1 mirror of journal activity even if
-- pkg_journal is bypassed via direct DML by a privileged session.

CREATE OR REPLACE TRIGGER trg_journal_audit
AFTER INSERT OR UPDATE ON journal_header
FOR EACH ROW
WHEN (NEW.journal_id IS NOT NULL)
DECLARE
  v_action VARCHAR2(20);
BEGIN
  IF INSERTING THEN
    v_action := 'INSERT';
  ELSIF UPDATING('reversed_by') AND :NEW.reversed_by IS NOT NULL THEN
    v_action := 'REVERSE';
  ELSE
    v_action := 'UPDATE';
  END IF;

  INSERT INTO audit_log(audit_id, module, action, details, db_user)
  VALUES (seq_audit_id.NEXTVAL, 'journal_header', v_action,
          'jid='   || :NEW.journal_id ||
          ' type=' || :NEW.jrnl_type  ||
          ' per='  || :NEW.period_id,
          USER);
END;
/
