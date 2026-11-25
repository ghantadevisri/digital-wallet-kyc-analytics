-- ============================================================
-- 04_funnel_metrics.sql
-- Project: Digital Wallet KYC Funnel & Retention Analytics
-- Week 4: Funnel metrics
-- Database: digital_wallet_kyc | Schema: wallet
-- This file grows step by step. Each step is one small query.
-- ============================================================


-- ------------------------------------------------------------
-- STEP 1: Can one user have more than one row in kyc_events?
-- We compare total rows with distinct users.
-- RESULT: total_rows = 16,792 | distinct_users = 15,735 | extra_rows = 1,057
-- CONCLUSION: yes, some users have several rows. So "KYC started"
-- must be counted as COUNT(DISTINCT user_id), not COUNT(*).
-- (15,735 matches the ground-truth KYC started number.)
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT
--     COUNT(*)                           AS total_rows,
--     COUNT(DISTINCT user_id)            AS distinct_users,
--     COUNT(*) - COUNT(DISTINCT user_id) AS extra_rows
-- FROM wallet.kyc_events;


-- ------------------------------------------------------------
-- STEP 2: What do the users with more than one row look like?
-- We picked the first 5 such users and showed all their rows.
-- RESULT: all 5 users had a REJECTED attempt first, then an
-- APPROVED attempt a few days later (a retry).
-- CONCLUSION: extra rows look like retries after a rejection.
-- One of the rows (U000061) had has_date_issue = 1 (completed
-- date before started date), one of the 86 flagged rows.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT *
-- FROM wallet.kyc_events
-- WHERE user_id IN (
--     SELECT user_id
--     FROM wallet.kyc_events
--     GROUP BY user_id
--     HAVING COUNT(*) > 1
--     ORDER BY user_id
--     LIMIT 5
-- )
-- ORDER BY user_id, kyc_started_at;


-- ------------------------------------------------------------
-- STEP 3: Is the retry pattern true for ALL users? For each user
-- we count attempts and how many were APPROVED, then count users
-- in each combination.
-- RESULT (attempts, approved_rows, users):
--   1, 0, 5206 | 1, 1, 9472 | 2, 0, 356 | 2, 1, 701
-- CONCLUSION: nobody has more than 2 attempts and nobody has 2
-- approved rows. Users with at least one APPROVED row =
-- 9,472 + 701 = 10,173 (matches ground truth). Users with 2
-- attempts = 356 + 701 = 1,057 (explains the extra rows).
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT
--     attempts,
--     approved_rows,
--     COUNT(*) AS users
-- FROM (
--     SELECT
--         user_id,
--         COUNT(*) AS attempts,
--         COUNT(*) FILTER (WHERE kyc_status = 'APPROVED') AS approved_rows
--     FROM wallet.kyc_events
--     GROUP BY user_id
-- ) AS per_user
-- GROUP BY attempts, approved_rows
-- ORDER BY attempts, approved_rows;


-- ------------------------------------------------------------
-- STEP 4: The first three funnel stages in one query.
-- Registered      = all rows in users (one row per user)
-- KYC started     = DISTINCT users in kyc_events
-- KYC approved    = DISTINCT users with at least one APPROVED row
-- Ground truth to compare: 20,000 | 15,735 | 10,173
-- RESULT: registered = 20,000 | kyc_started = 15,735 | kyc_approved = 10,173
-- CONCLUSION: all three match the ground truth exactly.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT
--     (SELECT COUNT(*)
--        FROM wallet.users)                                   AS registered,
--     (SELECT COUNT(DISTINCT user_id)
--        FROM wallet.kyc_events)                              AS kyc_started,
--     (SELECT COUNT(DISTINCT user_id)
--        FROM wallet.kyc_events
--       WHERE kyc_status = 'APPROVED')                        AS kyc_approved;


-- ------------------------------------------------------------
-- STEP 5: Before counting "first successful transaction", look at
-- what values the transaction status has, and how many rows have
-- the has_amount_issue flag (the 25 zero-value payments).
-- RESULT (status, has_amount_issue, txn_rows):
--   FAILED 0 5,992 | REVERSED 0 1,019 | SUCCESS 0 94,255 | SUCCESS 1 25
-- CONCLUSION: statuses are FAILED, REVERSED, SUCCESS. Only SUCCESS
-- counts as successful. The 25 zero-value payments have status
-- SUCCESS, so they must be excluded with has_amount_issue = 0.
-- Rows add up to 101,291 (matches wallet.transactions).
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT
--     status,
--     has_amount_issue,
--     COUNT(*) AS txn_rows
-- FROM wallet.transactions
-- GROUP BY status, has_amount_issue
-- ORDER BY status, has_amount_issue;


-- ------------------------------------------------------------
-- STEP 6: Users with a successful transaction, counted two ways,
-- to see what the 25 zero-value payments change.
-- with_flagged      = DISTINCT users with a SUCCESS row (flagged rows kept)
-- excluding_flagged = DISTINCT users with a SUCCESS row where
--                     has_amount_issue = 0 (flagged rows removed)
-- Ground truth to compare: 7,747
-- RESULT: with_flagged = 7,747 | excluding_flagged = 7,747
-- CONCLUSION: both match the ground truth. The 25 zero-value
-- payments belong to users who also have at least one normal
-- SUCCESS payment, so removing them does not remove any user from
-- this funnel stage. (They can still matter for first-transaction
-- dates, the 30-day repeat window and revenue.)
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT
--     COUNT(DISTINCT user_id) FILTER (WHERE status = 'SUCCESS')
--         AS with_flagged,
--     COUNT(DISTINCT user_id) FILTER (WHERE status = 'SUCCESS' AND has_amount_issue = 0)
--         AS excluding_flagged
-- FROM wallet.transactions;


-- ------------------------------------------------------------
-- STEP 7: Is the funnel properly nested? Of the users with a clean
-- successful transaction, how many are also KYC approved?
-- Ground truth to compare: 7,747 | 7,747
-- RESULT: txn_users = 7,747 | also_kyc_approved = 7,747
-- CONCLUSION: every user with a clean successful transaction is
-- also KYC approved, so the funnel is properly nested.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT
--     COUNT(*) AS txn_users,
--     COUNT(*) FILTER (WHERE k.user_id IS NOT NULL) AS also_kyc_approved
-- FROM (
--     SELECT DISTINCT user_id
--     FROM wallet.transactions
--     WHERE status = 'SUCCESS' AND has_amount_issue = 0
-- ) AS t
-- LEFT JOIN (
--     SELECT DISTINCT user_id
--     FROM wallet.kyc_events
--     WHERE kyc_status = 'APPROVED'
-- ) AS k ON t.user_id = k.user_id;


-- ------------------------------------------------------------
-- STEP 8: Repeat transaction within 30 days.
-- Only clean successful transactions are used (status = SUCCESS
-- and has_amount_issue = 0). We number each user's transactions
-- by date (rn = 1 is the first, rn = 2 is the second). A user is
-- a repeater if their 2nd transaction is within 30 days of their
-- 1st (30 days included).
-- Ground truth to compare: 7,747 | 6,001
-- RESULT: first_txn_users = 7,747 | repeat_within_30d = 6,000
-- CONCLUSION: off by 1 from the ground truth (6,001). Step 9
-- checks whether the 25 zero-value payments explain the gap.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH t AS (
--     SELECT
--         user_id,
--         transaction_date,
--         ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY transaction_date) AS rn
--     FROM wallet.transactions
--     WHERE status = 'SUCCESS' AND has_amount_issue = 0
-- )
-- SELECT
--     COUNT(*)         AS first_txn_users,
--     COUNT(s.user_id) AS repeat_within_30d
-- FROM t AS f
-- LEFT JOIN t AS s
--        ON s.user_id = f.user_id
--       AND s.rn = 2
--       AND s.transaction_date <= f.transaction_date + INTERVAL '30 days'
-- WHERE f.rn = 1;


-- ------------------------------------------------------------
-- STEP 9: Why 6,000 and not 6,001? Same query as Step 8, but the
-- 25 zero-value payments are KEPT (only status = SUCCESS).
-- If this gives 6,001, the zero-value payments explain the gap.
-- RESULT: first_txn_users = 7,747 | repeat_within_30d_with_flagged = 6,001
-- CONCLUSION: with the zero-value payments kept we get 6,001 (the
-- ground truth); with them excluded we get 6,000. So the 25
-- zero-value payments explain the 1-user difference. We keep them
-- excluded because a payment of 0 moved no money and is not a real
-- transaction. The funnel therefore shows 6,000 for the last stage.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH t AS (
--     SELECT
--         user_id,
--         transaction_date,
--         ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY transaction_date) AS rn
--     FROM wallet.transactions
--     WHERE status = 'SUCCESS'
-- )
-- SELECT
--     COUNT(*)         AS first_txn_users,
--     COUNT(s.user_id) AS repeat_within_30d_with_flagged
-- FROM t AS f
-- LEFT JOIN t AS s
--        ON s.user_id = f.user_id
--       AND s.rn = 2
--       AND s.transaction_date <= f.transaction_date + INTERVAL '30 days'
-- WHERE f.rn = 1;


-- ------------------------------------------------------------
-- STEP 10: THE FULL FUNNEL in one table. This glues together the
-- pieces checked in Steps 1 to 9.
-- stage_no 1 to 5, users per stage, % of the previous stage, and
-- % of all registered users.
-- RESULT (stage_no, stage, users, pct_of_previous_stage, pct_of_registered):
--   1 Registered                         20,000    -      100.0
--   2 KYC started                        15,735  78.7      78.7
--   3 KYC approved                       10,173  64.7      50.9
--   4 First successful transaction        7,747  76.2      38.7
--   5 Repeat transaction within 30 days   6,000  77.4      30.0
-- NOTE: Stages 1 to 4 match the generator's ground truth exactly.
-- Stage 5 is 6,000 instead of 6,001 because the 25 zero-value
-- payments (status SUCCESS, amount 0) are excluded on purpose.
-- Data is synthetic (seed 42): the value here is the method.
-- ------------------------------------------------------------
WITH reg AS (
    SELECT user_id
    FROM wallet.users
),
started AS (
    SELECT DISTINCT user_id
    FROM wallet.kyc_events
),
approved AS (
    SELECT DISTINCT user_id
    FROM wallet.kyc_events
    WHERE kyc_status = 'APPROVED'
),
txn_ranked AS (
    SELECT
        user_id,
        transaction_date,
        ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY transaction_date) AS rn
    FROM wallet.transactions
    WHERE status = 'SUCCESS' AND has_amount_issue = 0
),
first_txn AS (
    SELECT user_id
    FROM txn_ranked
    WHERE rn = 1
),
repeat_30d AS (
    SELECT f.user_id
    FROM txn_ranked AS f
    JOIN txn_ranked AS s
      ON s.user_id = f.user_id
     AND s.rn = 2
     AND s.transaction_date <= f.transaction_date + INTERVAL '30 days'
    WHERE f.rn = 1
),
stages AS (
    SELECT 1 AS stage_no, 'Registered' AS stage, COUNT(*) AS users FROM reg
    UNION ALL
    SELECT 2, 'KYC started', COUNT(*) FROM started
    UNION ALL
    SELECT 3, 'KYC approved', COUNT(*) FROM approved
    UNION ALL
    SELECT 4, 'First successful transaction', COUNT(*) FROM first_txn
    UNION ALL
    SELECT 5, 'Repeat transaction within 30 days', COUNT(*) FROM repeat_30d
)
SELECT
    stage_no,
    stage,
    users,
    ROUND(100.0 * users / LAG(users) OVER (ORDER BY stage_no), 1)         AS pct_of_previous_stage,
    ROUND(100.0 * users / FIRST_VALUE(users) OVER (ORDER BY stage_no), 1) AS pct_of_registered
FROM stages
ORDER BY stage_no;
