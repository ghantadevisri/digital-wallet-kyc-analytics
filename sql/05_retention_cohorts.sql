-- ============================================================
-- 05_retention_cohorts.sql
-- Project: Digital Wallet KYC Funnel & Retention Analytics
-- Week 5: Retention, cohorts and segmentation
-- Database: digital_wallet_kyc | Schema: wallet
--
-- Definitions used in this file:
--   cohort            = users who signed up in the same month
--   retained, month N = at least one clean successful transaction
--                       (status = SUCCESS and has_amount_issue = 0)
--                       in the Nth month after the sign-up month
--                       (month 0 = the sign-up month itself)
--   all percentages are of ALL registered users in the cohort or segment
--
-- Data is synthetic (seed 42), simulated "today" = 2026-09-30.
-- The value here is the method, not real-world findings.
--
-- Step 3 (the cohort table) is the only query that runs. The other
-- steps are switched off with --. To run one, select its lines and
-- press Ctrl + / in pgAdmin to remove the --, then run it.
-- ============================================================



-- ------------------------------------------------------------
-- STEP 1: Cohort sizes (users per sign-up month).
-- RESULT: 18 cohorts, from 2025-01 to 2026-06. Sizes grow from 736
-- (2025-01) to 1,499 (2026-06). Together they add up to 20,000.
-- CONCLUSION: the cohorts add up to all registered users. The last
-- sign-ups are in 2026-06, so every cohort has at least 3 months of
-- history before the simulated today (2026-09-30).
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT
--     DATE_TRUNC('month', signup_date)::date AS signup_month,
--     COUNT(*)                               AS users
-- FROM wallet.users
-- GROUP BY DATE_TRUNC('month', signup_date)
-- ORDER BY signup_month;


-- ------------------------------------------------------------
-- STEP 2: Date range of clean successful transactions.
-- RESULT: first_date = 2025-01-02 | last_date = 2026-09-30 | txn_rows = 94,255
-- CONCLUSION: no transaction is after the simulated today, and the
-- count matches the clean successful transactions from Week 4.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- SELECT
--     MIN(transaction_date)::date AS first_date,
--     MAX(transaction_date)::date AS last_date,
--     COUNT(*)                    AS txn_rows
-- FROM wallet.transactions
-- WHERE status = 'SUCCESS'
--   AND has_amount_issue = 0;


-- ------------------------------------------------------------
-- STEP 3: Cohort retention table, months 0 to 3 (18 cohorts).
-- RESULT (ranges across the 18 cohorts, % of the cohort):
--   m0_pct 27.8 to 33.5 | m1_pct 26.7 to 31.2
--   m2_pct 15.8 to 21.9 | m3_pct 10.7 to 15.4
--   before_signup_users = 0 for every cohort
-- CONCLUSION: all cohorts look alike (about 30%, 29%, 19% and 13%),
-- with no clear improvement or decline over time. Nobody transacted
-- before their sign-up month, so the dates are consistent.
-- This is the main cohort table, so it is the only query that runs.
-- ------------------------------------------------------------
WITH cohort AS (
    SELECT
        user_id,
        DATE_TRUNC('month', signup_date)::date AS cohort_month
    FROM wallet.users
),
cohort_size AS (
    SELECT cohort_month, COUNT(*) AS cohort_users
    FROM cohort
    GROUP BY cohort_month
),
activity AS (
    SELECT DISTINCT
        c.cohort_month,
        c.user_id,
        ((EXTRACT(YEAR FROM t.transaction_date) * 12 + EXTRACT(MONTH FROM t.transaction_date))
       - (EXTRACT(YEAR FROM c.cohort_month)     * 12 + EXTRACT(MONTH FROM c.cohort_month)))::int AS month_no
    FROM cohort AS c
    JOIN wallet.transactions AS t ON t.user_id = c.user_id
    WHERE t.status = 'SUCCESS'
      AND t.has_amount_issue = 0
),
active_counts AS (
    SELECT
        cohort_month,
        COUNT(DISTINCT user_id) FILTER (WHERE month_no = 0) AS m0,
        COUNT(DISTINCT user_id) FILTER (WHERE month_no = 1) AS m1,
        COUNT(DISTINCT user_id) FILTER (WHERE month_no = 2) AS m2,
        COUNT(DISTINCT user_id) FILTER (WHERE month_no = 3) AS m3,
        COUNT(DISTINCT user_id) FILTER (WHERE month_no < 0) AS before_signup_users
    FROM activity
    GROUP BY cohort_month
)
SELECT
    s.cohort_month,
    s.cohort_users,
    ROUND(100.0 * a.m0 / s.cohort_users, 1) AS m0_pct,
    ROUND(100.0 * a.m1 / s.cohort_users, 1) AS m1_pct,
    ROUND(100.0 * a.m2 / s.cohort_users, 1) AS m2_pct,
    ROUND(100.0 * a.m3 / s.cohort_users, 1) AS m3_pct,
    a.before_signup_users
FROM cohort_size AS s
LEFT JOIN active_counts AS a ON a.cohort_month = s.cohort_month
ORDER BY s.cohort_month;


-- ------------------------------------------------------------
-- STEP 4: Overall retention curve, months 0 to 20.
-- A cohort is only counted for a month that has already happened.
-- RESULT (month_no: retention_pct, cohorts_included):
--    0: 30.7 (18) |  1: 28.9 (18) |  2: 18.8 (18) |  3: 13.0 (18)
--    4:  9.1 (17) |  5:  6.1 (16) |  6:  4.5 (15) |  7:  3.1 (14)
--    8:  2.2 (13) |  9:  1.7 (12) | 10:  1.0 (11) | 11:  0.9 (10)
--   12:  0.6 (9)  | 13:  0.4 (8)  | 14:  0.2 (7)  | 15:  0.2 (6)
--   16:  0.1 (5)  | 17:  0.1 (4)  | 18 to 20: 0.0 (3, 2, 1)
-- CONCLUSION: retention falls steeply after month 1 and is close to
-- zero after about a year. Later months rest on fewer cohorts.
-- This pattern comes from the synthetic data generator.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH cohort AS (
--     SELECT
--         user_id,
--         DATE_TRUNC('month', signup_date)::date AS cohort_month
--     FROM wallet.users
-- ),
-- cohort_size AS (
--     SELECT cohort_month, COUNT(*) AS cohort_users
--     FROM cohort
--     GROUP BY cohort_month
-- ),
-- activity AS (
--     SELECT DISTINCT
--         c.cohort_month,
--         c.user_id,
--         ((EXTRACT(YEAR FROM t.transaction_date) * 12 + EXTRACT(MONTH FROM t.transaction_date))
--        - (EXTRACT(YEAR FROM c.cohort_month)     * 12 + EXTRACT(MONTH FROM c.cohort_month)))::int AS month_no
--     FROM cohort AS c
--     JOIN wallet.transactions AS t ON t.user_id = c.user_id
--     WHERE t.status = 'SUCCESS'
--       AND t.has_amount_issue = 0
-- ),
-- active_by_month AS (
--     SELECT cohort_month, month_no, COUNT(*) AS active_users
--     FROM activity
--     GROUP BY cohort_month, month_no
-- ),
-- eligible AS (
--     SELECT s.cohort_month, s.cohort_users, m.month_no
--     FROM cohort_size AS s
--     CROSS JOIN generate_series(0, 20) AS m(month_no)
--     WHERE (s.cohort_month + m.month_no * INTERVAL '1 month')::date <= DATE '2026-09-01'
-- )
-- SELECT
--     e.month_no,
--     COUNT(*)                                   AS cohorts_included,
--     SUM(e.cohort_users)                        AS users_in_cohorts,
--     COALESCE(SUM(a.active_users), 0)           AS active_users,
--     ROUND(100.0 * COALESCE(SUM(a.active_users), 0) / SUM(e.cohort_users), 1) AS retention_pct
-- FROM eligible AS e
-- LEFT JOIN active_by_month AS a
--        ON a.cohort_month = e.cohort_month
--       AND a.month_no     = e.month_no
-- GROUP BY e.month_no
-- ORDER BY e.month_no;


-- ------------------------------------------------------------
-- STEP 5: Funnel by acquisition channel.
-- RESULT (channel, registered, started, approved, first_txn, repeat_30d, approval_rate):
--   Organic        5,568 | 81.4 | 53.1 | 41.0 | 31.5 | 65.2
--   Paid Social    4,433 | 70.7 | 43.6 | 29.5 | 22.5 | 61.7
--   Google Ads     3,582 | 78.3 | 50.0 | 38.6 | 29.3 | 63.9
--   Referral       2,815 | 84.8 | 54.8 | 46.5 | 37.9 | 64.6
--   Influencer     1,984 | 72.2 | 47.6 | 34.6 | 27.2 | 65.9
--   Offline Agent  1,618 | 89.2 | 62.2 | 48.1 | 36.7 | 69.7
-- (all columns after registered are %; the first four are % of registered)
-- CONCLUSION: channel makes a big difference. Offline Agent is best
-- and Paid Social is worst on every stage, and Paid Social is the
-- second-largest channel. The approval rate is similar across channels
-- (61.7 to 69.7), so most of the gap comes from users who never start KYC.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH reg AS (
--     SELECT user_id, acquisition_channel
--     FROM wallet.users
-- ),
-- started AS (
--     SELECT DISTINCT user_id
--     FROM wallet.kyc_events
-- ),
-- approved AS (
--     SELECT DISTINCT user_id
--     FROM wallet.kyc_events
--     WHERE kyc_status = 'APPROVED'
-- ),
-- txn_ranked AS (
--     SELECT
--         user_id,
--         transaction_date,
--         ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY transaction_date) AS rn
--     FROM wallet.transactions
--     WHERE status = 'SUCCESS' AND has_amount_issue = 0
-- ),
-- first_txn AS (
--     SELECT user_id
--     FROM txn_ranked
--     WHERE rn = 1
-- ),
-- repeat_30d AS (
--     SELECT f.user_id
--     FROM txn_ranked AS f
--     JOIN txn_ranked AS s
--       ON s.user_id = f.user_id
--      AND s.rn = 2
--      AND s.transaction_date <= f.transaction_date + INTERVAL '30 days'
--     WHERE f.rn = 1
-- )
-- SELECT
--     r.acquisition_channel,
--     COUNT(*)                                                      AS registered,
--     ROUND(100.0 * COUNT(s.user_id)  / COUNT(*), 1)                AS started_pct,
--     ROUND(100.0 * COUNT(a.user_id)  / COUNT(*), 1)                AS approved_pct,
--     ROUND(100.0 * COUNT(ft.user_id) / COUNT(*), 1)                AS first_txn_pct,
--     ROUND(100.0 * COUNT(rp.user_id) / COUNT(*), 1)                AS repeat_30d_pct,
--     ROUND(100.0 * COUNT(a.user_id)  / NULLIF(COUNT(s.user_id), 0), 1) AS approval_rate_pct
-- FROM reg AS r
-- LEFT JOIN started    AS s  ON s.user_id  = r.user_id
-- LEFT JOIN approved   AS a  ON a.user_id  = r.user_id
-- LEFT JOIN first_txn  AS ft ON ft.user_id = r.user_id
-- LEFT JOIN repeat_30d AS rp ON rp.user_id = r.user_id
-- GROUP BY r.acquisition_channel
-- ORDER BY registered DESC;


-- ------------------------------------------------------------
-- STEP 6: Funnel by device type and age band.
-- RESULT (segment, registered, started, approved, first_txn, repeat_30d, approval_rate):
--   age 25-34   7,457 | 79.9 | 51.6 | 39.8 | 30.4 | 64.6
--   age 18-24   5,539 | 77.3 | 50.5 | 38.7 | 30.4 | 65.4
--   age 35-44   3,713 | 79.2 | 51.3 | 38.7 | 30.1 | 64.7
--   age 45-54   1,995 | 79.6 | 51.5 | 39.0 | 30.2 | 64.7
--   age 55+       906 | 74.0 | 44.6 | 32.7 | 25.3 | 60.3
--   age Unknown   390 | 75.4 | 48.5 | 33.1 | 26.4 | 64.3
--   Android    13,316 | 77.7 | 49.8 | 37.6 | 29.0 | 64.1
--   iOS         5,654 | 82.7 | 54.9 | 42.7 | 33.4 | 66.4
--   Web         1,030 | 69.5 | 43.0 | 31.7 | 23.9 | 61.9
-- CONCLUSION: iOS does best and Web does worst. Ages 18 to 54 are
-- almost the same; only the small 55+ group is clearly lower.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH reg AS (
--     SELECT user_id, device_type, age_band
--     FROM wallet.users
-- ),
-- started AS (
--     SELECT DISTINCT user_id
--     FROM wallet.kyc_events
-- ),
-- approved AS (
--     SELECT DISTINCT user_id
--     FROM wallet.kyc_events
--     WHERE kyc_status = 'APPROVED'
-- ),
-- txn_ranked AS (
--     SELECT
--         user_id,
--         transaction_date,
--         ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY transaction_date) AS rn
--     FROM wallet.transactions
--     WHERE status = 'SUCCESS' AND has_amount_issue = 0
-- ),
-- first_txn AS (
--     SELECT user_id
--     FROM txn_ranked
--     WHERE rn = 1
-- ),
-- repeat_30d AS (
--     SELECT f.user_id
--     FROM txn_ranked AS f
--     JOIN txn_ranked AS s
--       ON s.user_id = f.user_id
--      AND s.rn = 2
--      AND s.transaction_date <= f.transaction_date + INTERVAL '30 days'
--     WHERE f.rn = 1
-- ),
-- flags AS (
--     SELECT
--         r.user_id,
--         r.device_type,
--         r.age_band,
--         (s.user_id  IS NOT NULL)::int AS started,
--         (a.user_id  IS NOT NULL)::int AS approved,
--         (ft.user_id IS NOT NULL)::int AS first_txn,
--         (rp.user_id IS NOT NULL)::int AS repeat_30d
--     FROM reg AS r
--     LEFT JOIN started    AS s  ON s.user_id  = r.user_id
--     LEFT JOIN approved   AS a  ON a.user_id  = r.user_id
--     LEFT JOIN first_txn  AS ft ON ft.user_id = r.user_id
--     LEFT JOIN repeat_30d AS rp ON rp.user_id = r.user_id
-- ),
-- segments AS (
--     SELECT 'device_type' AS segment_type, device_type AS segment,
--            started, approved, first_txn, repeat_30d
--     FROM flags
--     UNION ALL
--     SELECT 'age_band', age_band,
--            started, approved, first_txn, repeat_30d
--     FROM flags
-- )
-- SELECT
--     segment_type,
--     segment,
--     COUNT(*)                                                  AS registered,
--     ROUND(100.0 * SUM(started)   / COUNT(*), 1)               AS started_pct,
--     ROUND(100.0 * SUM(approved)  / COUNT(*), 1)               AS approved_pct,
--     ROUND(100.0 * SUM(first_txn) / COUNT(*), 1)               AS first_txn_pct,
--     ROUND(100.0 * SUM(repeat_30d)/ COUNT(*), 1)               AS repeat_30d_pct,
--     ROUND(100.0 * SUM(approved)  / NULLIF(SUM(started), 0), 1) AS approval_rate_pct
-- FROM segments
-- GROUP BY segment_type, segment
-- ORDER BY segment_type, registered DESC;


-- ------------------------------------------------------------
-- STEP 7: Funnel by city.
-- RESULT (city, registered, started, approved, first_txn, repeat_30d, approval_rate):
--   Delhi       3,125 | 78.8 | 51.0 | 39.7 | 30.4 | 64.7
--   Mumbai      3,087 | 78.8 | 51.1 | 39.1 | 29.9 | 64.9
--   Bengaluru   2,804 | 79.6 | 52.1 | 40.1 | 30.7 | 65.4
--   Hyderabad   1,805 | 80.8 | 50.9 | 38.8 | 30.9 | 63.0
--   Pune        1,630 | 78.8 | 53.3 | 41.5 | 32.7 | 67.6
--   Chennai     1,415 | 79.8 | 51.3 | 38.0 | 29.3 | 64.3
--   Jaipur      1,338 | 77.9 | 50.5 | 36.3 | 28.0 | 64.9
--   Lucknow     1,226 | 74.4 | 48.0 | 35.4 | 27.3 | 64.5
--   Indore      1,182 | 77.7 | 48.6 | 35.7 | 28.3 | 62.6
--   Kolkata     1,163 | 80.3 | 52.0 | 39.5 | 31.1 | 64.8
--   Ahmedabad   1,029 | 76.4 | 49.0 | 38.5 | 30.1 | 64.1
--   Unknown       196 | 73.5 | 40.8 | 32.7 | 23.5 | 55.6
-- CONCLUSION: cities are much more alike than channels or devices
-- (first transaction 35.4% to 41.5%, leaving out the tiny Unknown group).
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH reg AS (
--     SELECT user_id, city
--     FROM wallet.users
-- ),
-- started AS (
--     SELECT DISTINCT user_id
--     FROM wallet.kyc_events
-- ),
-- approved AS (
--     SELECT DISTINCT user_id
--     FROM wallet.kyc_events
--     WHERE kyc_status = 'APPROVED'
-- ),
-- txn_ranked AS (
--     SELECT
--         user_id,
--         transaction_date,
--         ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY transaction_date) AS rn
--     FROM wallet.transactions
--     WHERE status = 'SUCCESS' AND has_amount_issue = 0
-- ),
-- first_txn AS (
--     SELECT user_id
--     FROM txn_ranked
--     WHERE rn = 1
-- ),
-- repeat_30d AS (
--     SELECT f.user_id
--     FROM txn_ranked AS f
--     JOIN txn_ranked AS s
--       ON s.user_id = f.user_id
--      AND s.rn = 2
--      AND s.transaction_date <= f.transaction_date + INTERVAL '30 days'
--     WHERE f.rn = 1
-- )
-- SELECT
--     r.city,
--     COUNT(*)                                                      AS registered,
--     ROUND(100.0 * COUNT(s.user_id)  / COUNT(*), 1)                AS started_pct,
--     ROUND(100.0 * COUNT(a.user_id)  / COUNT(*), 1)                AS approved_pct,
--     ROUND(100.0 * COUNT(ft.user_id) / COUNT(*), 1)                AS first_txn_pct,
--     ROUND(100.0 * COUNT(rp.user_id) / COUNT(*), 1)                AS repeat_30d_pct,
--     ROUND(100.0 * COUNT(a.user_id)  / NULLIF(COUNT(s.user_id), 0), 1) AS approval_rate_pct
-- FROM reg AS r
-- LEFT JOIN started    AS s  ON s.user_id  = r.user_id
-- LEFT JOIN approved   AS a  ON a.user_id  = r.user_id
-- LEFT JOIN first_txn  AS ft ON ft.user_id = r.user_id
-- LEFT JOIN repeat_30d AS rp ON rp.user_id = r.user_id
-- GROUP BY r.city
-- ORDER BY registered DESC;


-- ------------------------------------------------------------
-- STEP 8: Retention by acquisition channel and device type.
-- m1, m2, m3 = % of ALL registered users active 1, 2 and 3 months
-- after their sign-up month (month 3 has happened for every cohort).
-- RESULT (segment, registered, m1_pct, m2_pct, m3_pct):
--   Organic        5,568 | 30.4 | 19.6 | 14.0
--   Paid Social    4,433 | 21.1 | 12.6 |  7.4
--   Google Ads     3,582 | 29.0 | 18.9 | 13.1
--   Referral       2,815 | 37.0 | 26.4 | 19.6
--   Influencer     1,984 | 26.1 | 17.6 | 12.2
--   Offline Agent  1,618 | 34.5 | 20.8 | 14.6
--   Android       13,316 | 28.0 | 18.3 | 12.9
--   iOS            5,654 | 32.0 | 20.5 | 13.8
--   Web            1,030 | 23.2 | 15.0 | 10.0
-- CONCLUSION: Referral keeps users best (19.6% still active in month 3)
-- and Paid Social keeps them worst (7.4%, against 13.0% overall).
-- Web has the lowest retention of the three devices.
-- This check is already done, so it is switched off with --
-- ------------------------------------------------------------
-- WITH reg AS (
--     SELECT
--         user_id,
--         acquisition_channel,
--         device_type,
--         DATE_TRUNC('month', signup_date)::date AS cohort_month
--     FROM wallet.users
-- ),
-- activity AS (
--     SELECT DISTINCT
--         r.user_id,
--         ((EXTRACT(YEAR FROM t.transaction_date) * 12 + EXTRACT(MONTH FROM t.transaction_date))
--        - (EXTRACT(YEAR FROM r.cohort_month)     * 12 + EXTRACT(MONTH FROM r.cohort_month)))::int AS month_no
--     FROM reg AS r
--     JOIN wallet.transactions AS t ON t.user_id = r.user_id
--     WHERE t.status = 'SUCCESS'
--       AND t.has_amount_issue = 0
-- ),
-- flags AS (
--     SELECT
--         r.user_id,
--         r.acquisition_channel,
--         r.device_type,
--         COALESCE(BOOL_OR(a.month_no = 1), FALSE)::int AS m1,
--         COALESCE(BOOL_OR(a.month_no = 2), FALSE)::int AS m2,
--         COALESCE(BOOL_OR(a.month_no = 3), FALSE)::int AS m3
--     FROM reg AS r
--     LEFT JOIN activity AS a ON a.user_id = r.user_id
--     GROUP BY r.user_id, r.acquisition_channel, r.device_type
-- ),
-- segments AS (
--     SELECT 'acquisition_channel' AS segment_type, acquisition_channel AS segment, m1, m2, m3
--     FROM flags
--     UNION ALL
--     SELECT 'device_type', device_type, m1, m2, m3
--     FROM flags
-- )
-- SELECT
--     segment_type,
--     segment,
--     COUNT(*)                                    AS registered,
--     ROUND(100.0 * SUM(m1) / COUNT(*), 1)        AS m1_pct,
--     ROUND(100.0 * SUM(m2) / COUNT(*), 1)        AS m2_pct,
--     ROUND(100.0 * SUM(m3) / COUNT(*), 1)        AS m3_pct
-- FROM segments
-- GROUP BY segment_type, segment
-- ORDER BY segment_type, registered DESC;


-- ============================================================
-- KEY FINDINGS (for the Week 7 insight report)
-- 1. Retention falls steeply after month 1: 28.9% in month 1, 18.8%
--    in month 2 and 13.0% in month 3, and close to 0 after a year.
-- 2. All 18 monthly cohorts look alike, with no trend over time.
-- 3. Acquisition channel makes the biggest difference. First
--    transaction ranges from 29.5% (Paid Social) to 48.1% (Offline Agent).
-- 4. Paid Social is weakest on the funnel and on retention (7.4% active
--    in month 3) and brings 22% of all users.
-- 5. The channel gap comes mostly from users who never start KYC
--    (70.7% to 89.2% start), not from the approval rate (61.7% to 69.7%).
-- 6. Referral keeps users best (19.6% active in month 3).
-- 7. iOS beats Android, and Web is weakest. Age (except 55+) and city
--    matter much less.
-- The data is synthetic: these show the method, not real findings.
-- ============================================================
