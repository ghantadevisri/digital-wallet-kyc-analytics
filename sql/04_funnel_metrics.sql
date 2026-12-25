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


-- ============================================================
-- EXTRA FUNNEL METRICS (Steps 11 to 15)
-- Step 10 above is the only query that runs. Steps 11 to 15 are
-- switched off with --. To run one, select its lines and press
-- Ctrl + / in pgAdmin to remove the --, then run it.
-- ============================================================


-- ------------------------------------------------------------
-- STEP 11: Which KYC statuses and rejection reasons exist?
-- rows_count  = rows in kyc_events
-- users_count = different users (a user can have 2 rows)
-- RESULT (kyc_status, rejection_reason, rows_count, users_count):
--   APPROVED -                        10,173 | 10,173
--   PENDING  -                         2,368 |  2,368
--   REJECTED Blurry document           1,254 |  1,210
--   REJECTED Name mismatch               945 |    922
--   REJECTED Selfie mismatch             768 |    757
--   REJECTED Invalid document number     516 |    516
--   REJECTED Expired document            505 |    505
--   REJECTED Address proof missing       263 |    259
-- CONCLUSION: rows add up to 16,792 (matches kyc_events). There are
-- 4,251 rejected rows. Blurry document is the biggest reason (about
-- 30% of rejected rows). For 4 reasons rows are higher than users:
-- 82 users were rejected twice for the same reason.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT
--     kyc_status,
--     rejection_reason,
--     COUNT(*)                AS rows_count,
--     COUNT(DISTINCT user_id) AS users_count
-- FROM wallet.kyc_events
-- GROUP BY kyc_status, rejection_reason
-- ORDER BY kyc_status, rows_count DESC;


-- ------------------------------------------------------------
-- STEP 12: For users whose FIRST KYC attempt was REJECTED: how many
-- per rejection reason, and how many were APPROVED on a later attempt?
-- RESULT (rejection_reason, rejected_users, later_approved, pct_recovered):
--   Blurry document           1,148 | 292 | 25.4
--   Name mismatch               878 | 210 | 23.9
--   Selfie mismatch             693 | 156 | 22.5
--   Invalid document number     477 |   0 |  0.0
--   Expired document            461 |   0 |  0.0
--   Address proof missing       238 |  43 | 18.1
-- CONCLUSION: 3,895 users were rejected on their first attempt and
-- 701 of them (18.0%) were approved later. Users rejected for an
-- invalid or expired document were never approved (0% recovery),
-- 938 users in total. This supports a recommendation to check the
-- document type and expiry date before the user submits it.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH ranked AS (
--     SELECT
--         user_id,
--         kyc_status,
--         rejection_reason,
--         ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY kyc_started_at) AS attempt_no
--     FROM wallet.kyc_events
-- ),
-- first_rejected AS (
--     SELECT user_id, rejection_reason
--     FROM ranked
--     WHERE attempt_no = 1 AND kyc_status = 'REJECTED'
-- ),
-- approved AS (
--     SELECT DISTINCT user_id
--     FROM wallet.kyc_events
--     WHERE kyc_status = 'APPROVED'
-- )
-- SELECT
--     f.rejection_reason,
--     COUNT(*)         AS rejected_users,
--     COUNT(a.user_id) AS later_approved,
--     ROUND(100.0 * COUNT(a.user_id) / COUNT(*), 1) AS pct_recovered
-- FROM first_rejected AS f
-- LEFT JOIN approved AS a ON a.user_id = f.user_id
-- GROUP BY f.rejection_reason
-- ORDER BY rejected_users DESC;


-- ------------------------------------------------------------
-- STEP 13: Days from sign-up to the FIRST KYC attempt.
-- days = date of first KYC attempt minus sign-up date.
-- negative_days should be 0 (an attempt cannot come before sign-up).
-- RESULT (users, min_days, median_days, avg_days, max_days, negative_days):
--   15,735 | 0 | 0.0 | 1.2 | 72 | 0
-- CONCLUSION: the typical user starts KYC on the same day as
-- sign-up (median 0). A few late starters (up to 72 days) pull the
-- average above the median, so the median is the fairer number.
-- No negative days.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH first_attempt AS (
--     SELECT user_id, MIN(kyc_started_at) AS first_started_at
--     FROM wallet.kyc_events
--     GROUP BY user_id
-- ),
-- gaps AS (
--     SELECT
--         f.user_id,
--         (f.first_started_at::date - u.signup_date::date) AS days
--     FROM first_attempt AS f
--     JOIN wallet.users AS u ON u.user_id = f.user_id
-- )
-- SELECT
--     COUNT(*)                                                  AS users,
--     MIN(days)                                                 AS min_days,
--     ROUND((percentile_cont(0.5) WITHIN GROUP (ORDER BY days))::numeric, 1) AS median_days,
--     ROUND(AVG(days), 1)                                       AS avg_days,
--     MAX(days)                                                 AS max_days,
--     COUNT(*) FILTER (WHERE days < 0)                          AS negative_days
-- FROM gaps;


-- ------------------------------------------------------------
-- STEP 14: Days from the FIRST KYC attempt to KYC approval.
-- Only APPROVED rows are used. The 86 rows flagged has_date_issue = 1
-- (completed date before started date) are left out on purpose.
-- Users who retried after a rejection include the retry time.
-- RESULT (users, min_days, median_days, avg_days, max_days, negative_days):
--   10,122 | 0 | 1.0 | 1.5 | 134 | 0
-- CONCLUSION: a typical approval takes about 1 day (median 1.0).
-- 10,122 is 51 fewer than the 10,173 approved users: those 51
-- approved rows had the date problem and are left out of this
-- calculation only (they are still counted in the funnel).
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH first_attempt AS (
--     SELECT user_id, MIN(kyc_started_at) AS first_started_at
--     FROM wallet.kyc_events
--     GROUP BY user_id
-- ),
-- approved AS (
--     SELECT user_id, kyc_completed_at
--     FROM wallet.kyc_events
--     WHERE kyc_status = 'APPROVED'
--       AND has_date_issue = 0
-- ),
-- gaps AS (
--     SELECT
--         a.user_id,
--         (a.kyc_completed_at::date - f.first_started_at::date) AS days
--     FROM approved AS a
--     JOIN first_attempt AS f ON f.user_id = a.user_id
-- )
-- SELECT
--     COUNT(*)                                                  AS users,
--     MIN(days)                                                 AS min_days,
--     ROUND((percentile_cont(0.5) WITHIN GROUP (ORDER BY days))::numeric, 1) AS median_days,
--     ROUND(AVG(days), 1)                                       AS avg_days,
--     MAX(days)                                                 AS max_days,
--     COUNT(*) FILTER (WHERE days < 0)                          AS negative_days
-- FROM gaps;


-- ------------------------------------------------------------
-- STEP 15: Days from KYC approval to the FIRST successful transaction.
-- Approved users: same as Step 14 (has_date_issue = 1 rows left out).
-- Transactions: only clean successful ones (status = SUCCESS and
-- has_amount_issue = 0), same rule as the funnel in Step 10.
-- negative_days = users whose first transaction is BEFORE approval.
-- RESULT (users, min_days, median_days, avg_days, max_days, negative_days):
--   7,705 | 0 | 2.0 | 3.7 | 223 | 0
-- CONCLUSION: a typical user makes the first transaction about 2
-- days after approval (median 2.0). Nobody transacted before being
-- approved. 7,705 is 42 fewer than the 7,747 first-transaction users:
-- those 42 users have an approval row with the date problem and are
-- left out of this calculation only.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH approved AS (
--     SELECT user_id, kyc_completed_at
--     FROM wallet.kyc_events
--     WHERE kyc_status = 'APPROVED'
--       AND has_date_issue = 0
-- ),
-- first_txn AS (
--     SELECT user_id, MIN(transaction_date) AS first_txn_at
--     FROM wallet.transactions
--     WHERE status = 'SUCCESS'
--       AND has_amount_issue = 0
--     GROUP BY user_id
-- ),
-- gaps AS (
--     SELECT
--         a.user_id,
--         (t.first_txn_at::date - a.kyc_completed_at::date) AS days
--     FROM approved AS a
--     JOIN first_txn AS t ON t.user_id = a.user_id
-- )
-- SELECT
--     COUNT(*)                                                  AS users,
--     MIN(days)                                                 AS min_days,
--     ROUND((percentile_cont(0.5) WITHIN GROUP (ORDER BY days))::numeric, 1) AS median_days,
--     ROUND(AVG(days), 1)                                       AS avg_days,
--     MAX(days)                                                 AS max_days,
--     COUNT(*) FILTER (WHERE days < 0)                          AS negative_days
-- FROM gaps;
