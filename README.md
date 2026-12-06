# Food Factory Lot Genealogy

**Information Modeling Project, Idea 1: "Recall in Four Hours"**

A relational database (E-R model normalized to 3NF, PostgreSQL) for a biscuit factory. It tracks suppliers, ingredient lots, recipes and recipe versions, production batches, packs, pallets, shipments and distributors, so that when a supplier lot is found contaminated we can answer in minutes which finished products, in which shops, are affected (forward trace) and what went into any pack a customer complained about (backward trace). It handles lot merging and splitting, rework (leftover dough re-entering a later batch), allergens, and quarantine/recall actions with dates.

## Team and modules

| # | Module | Cross-cutting job | Owner |
|---|--------|-------------------|-------|
| M1 | Suppliers and ingredient lots | Repo owner, interview questions, assumptions | TBD |
| M2 | Recipes and allergens | Normalization (2 raw forms to 3NF) | TBD |
| M3 | Production (batches, usage, rework, packs) | Problems-faced log | TBD |
| M4 | Distribution (pallets, shipments, distributors) | Sample data and load scripts | TBD |
| M5 | Recall and quarantine | Queries and saved outputs | TBD |
| M6 | Integration | Solution doc, E-R diagram, surprise-change prep | TBD |

## How to run

Requires PostgreSQL 14+.

```bash
createdb foodfactory
psql foodfactory -f sql/01_schema.sql
psql foodfactory -f sql/02_load_data.sql
psql foodfactory -f sql/03_queries.sql | tee output/queries_output.txt
```

Always run all three on a **fresh** database before merging to `main`.

## Repo layout

See `docs/` for deliverable documents, `sql/` for the runnable scripts, `output/` for saved query results.

## Workflow

- Branch per module: `m1-supplier-lots`, `m2-recipes`, `m3-production`, `m4-distribution`, `m5-recall`, `m6-integration`
- Every PR is reviewed by a different member (free cross-learning for the individual discussion)
- `main` is protected; only M6 merges docs
- Naming: snake_case, singular table names, `<table>_id` primary keys
- Cite every external source (AI, book, classmate) in `docs/sources.md` and make sure the citing member can explain it
