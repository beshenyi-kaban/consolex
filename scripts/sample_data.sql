-- Four-entity group:
--   1 US Parent (USD)
--   2 UK Sub    (GBP)  100% owned
--   3 DE Sub    (EUR)   80% owned by parent
--   4 JP Assoc  (JPY)   30% owned by UK sub  (equity-method investee)

PROMPT loading entities ...

INSERT INTO entity VALUES (1, 'USP',  'US Parent Corp',     'USD', NULL, 'US', 'Y', SYSTIMESTAMP);
INSERT INTO entity VALUES (2, 'UKL',  'UK Holdings Ltd',    'GBP', 1,    'GB', 'Y', SYSTIMESTAMP);
INSERT INTO entity VALUES (3, 'DEH',  'DE Industries GmbH', 'EUR', 1,    'DE', 'Y', SYSTIMESTAMP);
INSERT INTO entity VALUES (4, 'JPA',  'Tokyo Trading KK',   'JPY', 2,    'JP', 'Y', SYSTIMESTAMP);

INSERT INTO ownership VALUES (1, 2, DATE '2010-01-01', NULL, 100.0000, 100);
INSERT INTO ownership VALUES (1, 3, DATE '2012-06-30', NULL,  80.0000,  80);
INSERT INTO ownership VALUES (2, 4, DATE '2018-04-01', NULL,  30.0000,  30);

PROMPT loading chart of accounts ...

INSERT INTO account VALUES (10000, '10000', 'Cash',                       'A', 'Y', 'N');
INSERT INTO account VALUES (12000, '12000', 'Accounts receivable',        'A', 'Y', 'N');
INSERT INTO account VALUES (12500, '12500', 'IC receivable',              'A', 'Y', 'Y');
INSERT INTO account VALUES (15000, '15000', 'Inventory',                  'A', 'N', 'N');
INSERT INTO account VALUES (17000, '17000', 'PP&E',                       'A', 'N', 'N');
INSERT INTO account VALUES (21000, '21000', 'Accounts payable',           'L', 'Y', 'N');
INSERT INTO account VALUES (22500, '22500', 'IC payable',                 'L', 'Y', 'Y');
INSERT INTO account VALUES (31000, '31000', 'Common stock',               'E', 'N', 'N');
INSERT INTO account VALUES (32000, '32000', 'Retained earnings',          'E', 'N', 'N');
INSERT INTO account VALUES (34000, '34000', 'Non-controlling interest',   'E', 'N', 'N');
INSERT INTO account VALUES (39000, '39000', 'CTA',                        'E', 'N', 'N');
INSERT INTO account VALUES (41000, '41000', 'Revenue',                    'R', 'Y', 'N');
INSERT INTO account VALUES (41500, '41500', 'IC revenue',                 'R', 'Y', 'Y');
INSERT INTO account VALUES (51000, '51000', 'COGS',                       'X', 'Y', 'N');
INSERT INTO account VALUES (51500, '51500', 'IC COGS',                    'X', 'Y', 'Y');
INSERT INTO account VALUES (61000, '61000', 'Operating expenses',         'X', 'Y', 'N');
INSERT INTO account VALUES (71500, '71500', 'Equity in earnings of affiliates', 'R', 'N', 'N');
INSERT INTO account VALUES (79900, '79900', 'FX/rounding diff',           'X', 'Y', 'N');

PROMPT loading periods ...

INSERT INTO period VALUES (202501, DATE '2025-01-01', DATE '2025-01-31', 2025, 'OPEN', NULL, NULL);
INSERT INTO period VALUES (202502, DATE '2025-02-01', DATE '2025-02-28', 2025, 'OPEN', NULL, NULL);
INSERT INTO period VALUES (202503, DATE '2025-03-01', DATE '2025-03-31', 2025, 'OPEN', NULL, NULL);

PROMPT loading FX rates ...

-- USD pairs - SPOT (closing)
INSERT INTO fx_rate VALUES ('GBP','USD', DATE '2025-03-31', 'SPOT', 1.29400000);
INSERT INTO fx_rate VALUES ('EUR','USD', DATE '2025-03-31', 'SPOT', 1.08200000);
INSERT INTO fx_rate VALUES ('JPY','USD', DATE '2025-03-31', 'SPOT', 0.00665000);
-- AVG (period average)
INSERT INTO fx_rate VALUES ('GBP','USD', DATE '2025-03-31', 'AVG',  1.27900000);
INSERT INTO fx_rate VALUES ('EUR','USD', DATE '2025-03-31', 'AVG',  1.07500000);
INSERT INTO fx_rate VALUES ('JPY','USD', DATE '2025-03-31', 'AVG',  0.00671000);
-- HIST (acquisition / book inception)
INSERT INTO fx_rate VALUES ('GBP','USD', DATE '2010-01-01', 'HIST', 1.61500000);
INSERT INTO fx_rate VALUES ('EUR','USD', DATE '2012-06-30', 'HIST', 1.25700000);
INSERT INTO fx_rate VALUES ('JPY','USD', DATE '2018-04-01', 'HIST', 0.00940000);

PROMPT loading staging trial balances ...

-- US Parent (functional USD) - balanced
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 10000, NULL,    250000, SYSTIMESTAMP, 'GL_US');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 12000, NULL,    180000, SYSTIMESTAMP, 'GL_US');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 12500, 3,        45000, SYSTIMESTAMP, 'GL_US');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 17000, NULL,    600000, SYSTIMESTAMP, 'GL_US');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 21000, NULL,   -130000, SYSTIMESTAMP, 'GL_US');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 31000, NULL,   -500000, SYSTIMESTAMP, 'GL_US');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 32000, NULL,   -250000, SYSTIMESTAMP, 'GL_US');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 41000, NULL,   -420000, SYSTIMESTAMP, 'GL_US');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 51000, NULL,    220000, SYSTIMESTAMP, 'GL_US');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 1, 61000, NULL,      5000, SYSTIMESTAMP, 'GL_US');

-- UK sub (functional GBP) - balanced in GBP
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 2, 10000, NULL,     80000, SYSTIMESTAMP, 'GL_UK');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 2, 12000, NULL,     60000, SYSTIMESTAMP, 'GL_UK');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 2, 17000, NULL,    220000, SYSTIMESTAMP, 'GL_UK');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 2, 22500, 3,       -28000, SYSTIMESTAMP, 'GL_UK');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 2, 31000, NULL,   -200000, SYSTIMESTAMP, 'GL_UK');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 2, 32000, NULL,    -90000, SYSTIMESTAMP, 'GL_UK');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 2, 41000, NULL,   -150000, SYSTIMESTAMP, 'GL_UK');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 2, 51000, NULL,    100000, SYSTIMESTAMP, 'GL_UK');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 2, 61000, NULL,      8000, SYSTIMESTAMP, 'GL_UK');

-- DE sub (functional EUR)
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 3, 10000, NULL,     50000, SYSTIMESTAMP, 'GL_DE');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 3, 12500, 1,       -42000, SYSTIMESTAMP, 'GL_DE');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 3, 22500, 2,        25000, SYSTIMESTAMP, 'GL_DE');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 3, 17000, NULL,    300000, SYSTIMESTAMP, 'GL_DE');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 3, 31000, NULL,   -180000, SYSTIMESTAMP, 'GL_DE');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 3, 32000, NULL,    -64000, SYSTIMESTAMP, 'GL_DE');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 3, 41000, NULL,   -120000, SYSTIMESTAMP, 'GL_DE');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 3, 51000, NULL,     30000, SYSTIMESTAMP, 'GL_DE');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 3, 61000, NULL,      1000, SYSTIMESTAMP, 'GL_DE');

-- JP associate (equity method - we do not bring in lines, only NI pickup)
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 4, 41000, NULL, -8000000, SYSTIMESTAMP, 'GL_JP');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 4, 51000, NULL,  6500000, SYSTIMESTAMP, 'GL_JP');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 4, 61000, NULL,   400000, SYSTIMESTAMP, 'GL_JP');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 4, 10000, NULL, 11000000, SYSTIMESTAMP, 'GL_JP');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 4, 31000, NULL, -8000000, SYSTIMESTAMP, 'GL_JP');
INSERT INTO consol_staging VALUES (seq_staging_id.NEXTVAL, 202503, 'ACTUAL', 4, 32000, NULL, -1900000, SYSTIMESTAMP, 'GL_JP');

COMMIT;
