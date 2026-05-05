-- consolex: core tables
--
-- All amounts NUMBER(20,2). Ownership percentages NUMBER(7,4) in [0,100].
-- Period IDs are YYYYMM integers.
--
-- The schema is intentionally normalized; denormalised reporting views live
-- in pkg_reporting.

PROMPT Creating entity master ...

CREATE TABLE entity (
  entity_id        NUMBER(10)    NOT NULL,
  entity_code      VARCHAR2(20)  NOT NULL,
  entity_name      VARCHAR2(120) NOT NULL,
  func_ccy         CHAR(3)       NOT NULL,
  parent_entity_id NUMBER(10),
  country_iso      CHAR(2)       NOT NULL,
  is_active        CHAR(1) DEFAULT 'Y' NOT NULL,
  created_ts       TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_entity PRIMARY KEY (entity_id)
);

CREATE UNIQUE INDEX uq_entity_code ON entity(entity_code);

PROMPT Creating ownership table ...

-- Direct ownership edges. Indirect ownership is computed by
-- pkg_consolidation.effective_ownership using a recursive CTE.
CREATE TABLE ownership (
  parent_entity_id NUMBER(10) NOT NULL,
  child_entity_id  NUMBER(10) NOT NULL,
  effective_from   DATE       NOT NULL,
  effective_to     DATE,
  pct_owned        NUMBER(7,4) NOT NULL,
  voting_pct       NUMBER(7,4),
  CONSTRAINT pk_ownership PRIMARY KEY (parent_entity_id, child_entity_id, effective_from),
  CONSTRAINT ck_pct_owned  CHECK (pct_owned BETWEEN 0 AND 100)
);

PROMPT Creating chart of accounts ...

CREATE TABLE account (
  account_id     NUMBER(10)    NOT NULL,
  account_code   VARCHAR2(20)  NOT NULL,
  account_name   VARCHAR2(200) NOT NULL,
  -- A=Asset L=Liability E=Equity R=Revenue X=Expense
  acct_type      CHAR(1)       NOT NULL,
  is_monetary    CHAR(1)       NOT NULL,
  is_intercompany CHAR(1) DEFAULT 'N' NOT NULL,
  CONSTRAINT pk_account PRIMARY KEY (account_id),
  CONSTRAINT ck_acct_type CHECK (acct_type IN ('A','L','E','R','X'))
);

CREATE UNIQUE INDEX uq_account_code ON account(account_code);

PROMPT Creating period table ...

CREATE TABLE period (
  period_id      NUMBER(6)    NOT NULL,
  period_start   DATE         NOT NULL,
  period_end     DATE         NOT NULL,
  fiscal_year    NUMBER(4)    NOT NULL,
  status         VARCHAR2(20) DEFAULT 'OPEN' NOT NULL,
  closed_by      VARCHAR2(60),
  closed_ts      TIMESTAMP,
  CONSTRAINT pk_period PRIMARY KEY (period_id),
  CONSTRAINT ck_period_status CHECK (status IN ('OPEN','SOFT_CLOSE','HARD_CLOSE','REOPEN'))
);

PROMPT Creating FX rates ...

-- One row per (from_ccy, to_ccy, rate_date, rate_type).
-- rate_type: SPOT (closing), AVG (period average), HIST (historical).
CREATE TABLE fx_rate (
  from_ccy   CHAR(3)     NOT NULL,
  to_ccy     CHAR(3)     NOT NULL,
  rate_date  DATE        NOT NULL,
  rate_type  VARCHAR2(8) NOT NULL,
  rate       NUMBER(18,8) NOT NULL,
  CONSTRAINT pk_fx_rate PRIMARY KEY (from_ccy, to_ccy, rate_date, rate_type),
  CONSTRAINT ck_rate_type CHECK (rate_type IN ('SPOT','AVG','HIST'))
);

PROMPT Creating staging trial balance ...

-- Posted by upstream feeds in the entity's functional currency.
CREATE TABLE consol_staging (
  staging_id     NUMBER(15)   NOT NULL,
  period_id      NUMBER(6)    NOT NULL,
  scenario_id    VARCHAR2(20) NOT NULL,
  entity_id      NUMBER(10)   NOT NULL,
  account_id     NUMBER(10)   NOT NULL,
  counterparty_id NUMBER(10),         -- entity_id of IC counterparty, if any
  amount_func    NUMBER(20,2) NOT NULL,
  loaded_ts      TIMESTAMP DEFAULT SYSTIMESTAMP,
  source_system  VARCHAR2(40),
  CONSTRAINT pk_consol_staging PRIMARY KEY (staging_id)
);

CREATE INDEX ix_staging_period ON consol_staging(period_id, entity_id);

PROMPT Creating translated TB ...

CREATE TABLE translated_tb (
  period_id    NUMBER(6)    NOT NULL,
  scenario_id  VARCHAR2(20) NOT NULL,
  entity_id    NUMBER(10)   NOT NULL,
  account_id   NUMBER(10)   NOT NULL,
  counterparty_id NUMBER(10),
  amount_func  NUMBER(20,2) NOT NULL,
  amount_rpt   NUMBER(20,2) NOT NULL,
  fx_rate_used NUMBER(18,8) NOT NULL,
  rate_type    VARCHAR2(8)  NOT NULL,
  CONSTRAINT pk_translated_tb PRIMARY KEY (period_id, scenario_id, entity_id, account_id, counterparty_id)
);

PROMPT Creating IC eliminations ...

CREATE TABLE ic_elim (
  elim_id        NUMBER(15) NOT NULL,
  period_id      NUMBER(6)  NOT NULL,
  scenario_id    VARCHAR2(20) NOT NULL,
  entity_id      NUMBER(10) NOT NULL,
  counterparty_id NUMBER(10) NOT NULL,
  account_id     NUMBER(10) NOT NULL,
  amount_rpt     NUMBER(20,2) NOT NULL,
  match_status   VARCHAR2(15) NOT NULL,
  residual_rpt   NUMBER(20,2),
  CONSTRAINT pk_ic_elim PRIMARY KEY (elim_id),
  CONSTRAINT ck_match_status CHECK (match_status IN ('MATCHED','RESIDUAL','UNMATCHED'))
);

PROMPT Creating consolidated TB ...

CREATE TABLE consol_tb (
  period_id    NUMBER(6)    NOT NULL,
  scenario_id  VARCHAR2(20) NOT NULL,
  entity_id    NUMBER(10)   NOT NULL,
  account_id   NUMBER(10)   NOT NULL,
  amount_rpt   NUMBER(20,2) NOT NULL,
  nci_rpt      NUMBER(20,2) DEFAULT 0,
  CONSTRAINT pk_consol_tb PRIMARY KEY (period_id, scenario_id, entity_id, account_id)
);

PROMPT Creating journal & audit ...

CREATE SEQUENCE seq_journal_id START WITH 1 INCREMENT BY 1 CACHE 200;

CREATE TABLE journal_header (
  journal_id   NUMBER(15)   NOT NULL,
  period_id    NUMBER(6)    NOT NULL,
  scenario_id  VARCHAR2(20) NOT NULL,
  jrnl_type    VARCHAR2(20) NOT NULL,  -- TRANSLATE / IC_ELIM / NCI / EQUITY_PICKUP / MANUAL
  source_ref   VARCHAR2(60),
  created_by   VARCHAR2(60) NOT NULL,
  created_ts   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  reversed_by  NUMBER(15),
  CONSTRAINT pk_journal_header PRIMARY KEY (journal_id)
);

CREATE TABLE journal_line (
  journal_id   NUMBER(15)   NOT NULL,
  line_no      NUMBER(5)    NOT NULL,
  entity_id    NUMBER(10)   NOT NULL,
  account_id   NUMBER(10)   NOT NULL,
  amount_rpt   NUMBER(20,2) NOT NULL,  -- signed: + debit, - credit
  memo         VARCHAR2(240),
  CONSTRAINT pk_journal_line PRIMARY KEY (journal_id, line_no)
);

CREATE TABLE audit_log (
  audit_id     NUMBER(15) NOT NULL,
  ts           TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  os_user      VARCHAR2(60),
  db_user      VARCHAR2(60),
  module       VARCHAR2(60),
  action       VARCHAR2(60),
  details      VARCHAR2(2000),
  CONSTRAINT pk_audit_log PRIMARY KEY (audit_id)
);

CREATE SEQUENCE seq_audit_id START WITH 1 INCREMENT BY 1 CACHE 100;
CREATE SEQUENCE seq_staging_id START WITH 1 INCREMENT BY 1 CACHE 1000;
CREATE SEQUENCE seq_elim_id    START WITH 1 INCREMENT BY 1 CACHE 200;
