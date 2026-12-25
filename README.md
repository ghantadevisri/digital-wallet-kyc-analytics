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
- [ ] Week 5: Retention, cohorts and segmentation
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

## Documentation

- `docs/data_dictionary.md`: what each column means
- `docs/data_model.md`: tables, relationships and cleaning decisions
- `sql/`: SQL scripts, run in order (01 create tables, 02 clean app events, 03 keys and indexes, 04 funnel metrics)
