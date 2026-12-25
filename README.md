# Digital Wallet KYC Funnel & Retention Analytics

A portfolio project that analyses a digital wallet's customer journey:
sign-up -> KYC started -> KYC approved -> first successful transaction -> repeat transaction.

**Note:** the data is synthetic (made by `scripts/generate_data.py`, seed 42). The value of this project is the method, not real-world findings.

**Tools:** Python (data generation and cleaning), Excel (data-quality report), PostgreSQL (analysis), Power BI or Tableau (dashboard).

## Project status

- [x] Week 1: Setup and data generation
- [x] Week 2: Data cleaning (Python/pandas) and data-quality report
- [x] Week 3: SQL data model (PostgreSQL)
- [x] Week 4: Funnel metrics
- [x] Week 5: Retention, cohorts and segmentation
- [ ] Week 6: Dashboard
- [ ] Week 7: Insight report

## Funnel results (Week 4)

Query: `sql/04_funnel_metrics.sql` (Step 10 is the full funnel table).

| Stage | Users | % of previous stage | % of registered |
|---|---|---|---|
| Registered | 20,000 | | 100.0 |
| KYC started | 15,735 | 78.7 | 78.7 |
| KYC approved | 10,173 | 64.7 | 50.9 |
| First successful transaction | 7,747 | 76.2 | 38.7 |
| Repeat transaction within 30 days | 6,000 | 77.4 | 30.0 |

How each stage is defined:

- **KYC started:** distinct users in `kyc_events`. A user can have two rows (a rejected attempt, then a retry), so users are counted, not rows.
- **KYC approved:** distinct users with at least one `APPROVED` row.
- **First successful transaction:** users with at least one transaction with status `SUCCESS` and a non-zero amount.
- **Repeat transaction:** users whose second clean successful transaction is within 30 days of their first.

Checks done:

- Stages 1 to 4 match the generator's ground truth exactly.
- The funnel is nested: all 7,747 transacting users are also KYC approved.
- The last stage is 6,000, not the ground truth of 6,001. The difference is the 25 zero-value payments (status `SUCCESS`, amount 0), which are excluded on purpose because no money moved. Keeping them gives 6,001.
- The weakest step is KYC started to KYC approved (64.7%). The data is synthetic, so this shows the method, not a real-world finding.

Steps 11 to 15 of the same file add KYC rejection reasons, how many rejected users are approved on a retry, and the days between funnel stages.

## Retention, cohorts and segmentation (Week 5)

Query: `sql/05_retention_cohorts.sql` (Step 3 is the cohort table; Steps 5 to 8 split the funnel and retention by segment).

Definitions:

- **Cohort:** users who signed up in the same month (18 cohorts, January 2025 to June 2026).
- **Active in month N:** at least one clean successful transaction (status `SUCCESS`, non-zero amount) in the Nth month after the sign-up month. Month 0 is the sign-up month.
- All percentages are of **all registered users** in the cohort or segment.

Retention curve, all cohorts together (a cohort is only counted for a month that has already happened, so later months rest on fewer cohorts):

| Month after sign-up | Users active (%) |
|---|---|
| 0 | 30.7 |
| 1 | 28.9 |
| 2 | 18.8 |
| 3 | 13.0 |
| 4 | 9.1 |
| 6 | 4.5 |
| 12 | 0.6 |

By acquisition channel:

| Channel | Registered | KYC started (%) | First transaction (%) | Active in month 3 (%) |
|---|---|---|---|---|
| Organic | 5,568 | 81.4 | 41.0 | 14.0 |
| Paid Social | 4,433 | 70.7 | 29.5 | 7.4 |
| Google Ads | 3,582 | 78.3 | 38.6 | 13.1 |
| Referral | 2,815 | 84.8 | 46.5 | 19.6 |
| Influencer | 1,984 | 72.2 | 34.6 | 12.2 |
| Offline Agent | 1,618 | 89.2 | 48.1 | 14.6 |

By device type:

| Device | Registered | KYC started (%) | First transaction (%) | Active in month 3 (%) |
|---|---|---|---|---|
| Android | 13,316 | 77.7 | 37.6 | 12.9 |
| iOS | 5,654 | 82.7 | 42.7 | 13.8 |
| Web | 1,030 | 69.5 | 31.7 | 10.0 |

What the numbers show:

- Retention falls steeply after month 1 and is close to zero after about a year. All 18 cohorts look alike, with no clear trend over time.
- Acquisition channel makes the biggest difference. Paid Social is weakest on the funnel and on retention, and brings 22% of all users. Offline Agent is strongest on the funnel and Referral keeps users best.
- The channel gap comes mostly from users who never start KYC (70.7% to 89.2% start), not from the approval rate (61.7% to 69.7%).
- iOS does better than Android and Web is weakest. Age (except the small 55+ group) and city make much smaller differences.
- The data is synthetic, so these patterns show the method, not real-world findings.

## Documentation

- `docs/data_dictionary.md`: what each column means
- `docs/data_model.md`: tables, relationships and cleaning decisions
- `sql/`: SQL scripts, run in order (01 create tables, 02 clean app events, 03 keys and indexes, 04 funnel metrics, 05 retention and cohorts)
