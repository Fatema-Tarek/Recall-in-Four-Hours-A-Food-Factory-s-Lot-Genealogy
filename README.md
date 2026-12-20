# Food Factory Lot Genealogy
 
**Recall in Four Hours: lot traceability for a food factory**
 
A relational database (E-R model normalized to 3NF, PostgreSQL) for a biscuit factory. It tracks suppliers, ingredient lots, recipes and recipe versions, production batches, packs, pallets, shipments and distributors, so that when a supplier lot is found contaminated we can answer in minutes which finished products, in which shops, are affected (forward trace) and what went into any pack a customer complained about (backward trace).
 
## The problem
 
The factory buys flour, nuts and chocolate in lots, mixes lots into production batches, splits batches into packs, and ships pallets to distributors. When one supplier's lot is found contaminated, the factory has four hours to say which finished products, in which shops, are affected. The reverse question matters just as much: what went into the pack a customer complained about?
 
This is hard because the real flow is not a straight line:
 
- Lots are merged and split: one lot feeds several batches, and one batch uses several lots.
- Leftover dough is reworked into a later batch, so contamination can travel through chains of batches.
- Recipes change over time, so the same product can have different ingredients and allergens in different versions.
- Packs from different batches can share a pallet, and one pallet can be split across shipments.
- Quarantine and recall actions happen on specific dates, sometimes after goods have already shipped.
 
## Approach
 
1. **Model the business with the E-R approach.** Identify the entity classes, the relationships between them (with must/may and one/many rules), and the difficult cases hidden in the story.
2. **Turn the model into normalized relational tables (3NF).** Many-to-many links become junction tables that carry quantities, so mass balance can be checked per lot.
3. **Make genealogy explicit.** Batch-to-lot usage and batch-to-batch rework are stored as links with quantities. Tracing in either direction is then a series of joins, or a recursive query when rework chains are involved.
4. **Version recipes.** Allergens are derived through recipe version and ingredient, and inherited through reworked dough.
5. **Record recall and quarantine as events with dates**, so we can find items shipped after their quarantine date and items released later.
6. **Prove it with data and queries.** Sample data includes awkward cases (see below), and the queries answer the traceability questions on that data.
 
### Core entities
 
| Area | Tables |
|------|--------|
| Suppliers and lots | supplier, ingredient, ingredient_lot |
| Recipes and allergens | recipe, recipe_version, recipe_ingredient, allergen, ingredient_allergen |
| Production | production_batch, batch_lot_usage, batch_rework, pack |
| Distribution | distributor, pallet, pallet_pack, shipment, shipment_pallet |
| Distribution (shops) | shop |
| Recall and quarantine | recall_event, quarantine_action, recall_notice |
 
### Queries the database answers (`sql/03_queries.sql`, 12 queries)

Required for Idea 1:
1. Forward trace: all pallets containing flour from lot L, including through rework chains
2. Backward trace: all lots that went into pack P, including via rework
3. Recipes that use a given allergen, per version
4. Total rework quantity per batch

Recall, quarantine and traceability:
5. Recall report: distributors, shops and shipments reached by a lot
6. Recall status: distributors that must be told, and the state of each notice
7. Goods that shipped while they were in quarantine
8. Quarantine register
9. Mass balance per lot: received vs used vs remaining

Supporting queries: 10. allergens per pack (own and inherited through rework); 11. mixed pallets (packs from more than one batch); 12. top supplier by number of affected pallets. Part D runs 10 constraint tests that must each print PASS.

### Difficult cases covered by the sample data
 
- One lot split across several batches, and one batch using two lots of the same ingredient
- Rework of rework (batch A into B into C)
- A recipe change that adds an allergen between versions
- Rework into a batch with a different allergen profile
- A pallet holding packs from two batches, and a pallet split across two shipments
- A lot received but never used, and a batch that produced no packs
- The same ingredient from two suppliers
- Quarantine placed after shipment and released later
- Different units (kg and g)
 
## System design

Beyond the database, we designed how the factory's database would become a real application, without writing code. The design splits the system into six services by business area (Procurement, Recipe & Allergen, Production, Distribution, Traceability, Recall & Quality), each owning its own tables and database, behind one API Gateway, with a RabbitMQ message broker for events. Its central idea is that Traceability keeps a read-only copy of the genealogy (`genealogy_link`, built from events), so a recall trace is one fast query that still works when another service is down.

The document covers the services and table ownership, the architecture diagram, how the forward trace is answered, six design patterns (API Gateway, Database per Service, Publish-Subscribe, Composite, Strategy, State), the critical recall flow and what happens when a service is down, security roles, and the assumptions. All diagrams are draw.io files, exported as .png.

Everything is in `system_design/`: start with `system_design/README.md` and `system_design/System_Design.docx`. The recall tables the design relies on (`recall_event`, `quarantine_action`, `recall_notice`) are part of the core schema; the design adds only `genealogy_link`, written and tested in `system_design/sql/`.

## Repository layout

```
food-factory-lot-genealogy/
|-- README.md
|-- docs/
|   |-- solution.md                  problem, assumptions, entities, relationships, design decisions
|   |-- interview.md                 14 client questions and assumptions
|   |-- normalization.md             two raw forms walked from UNF to 3NF
|   |-- problems_log.md              13 problems met and how they were fixed
|   |-- change_request_template.md   impact template for a new business rule
|   |-- sources.md                   tools and references used
|   |-- member1_solution.md          module detail: suppliers and lots
|   |-- recipes_allergens_solution.md  module detail: recipes and allergens
|   |-- m3_production_solution.md    module detail: production
|   |-- M4_distribution_solution.md  module detail: distribution
|   |-- m5_recall_solution.md        module detail: recall and quarantine
|   `-- er/
|       |-- Conceptual_ERD.drawio / .png          conceptual E-R diagram: entities, attributes, relationships
|       |-- Full_Food_Factory_ERD.drawio / .png   logical model, 3NF with PK/FK, all 22 tables
|       `-- *_ERD.drawio / .png      diagram per module
|-- sql/
|   |-- 01_schema.sql                DDL: 22 tables, keys, constraints, triggers
|   |-- 02_load_data.sql             sample data with the awkward cases
|   |-- 03_queries.sql               12 queries + 10 constraint tests (psql)
|   `-- 03_queries_pgadmin.sql       same queries without psql \echo lines (for pgAdmin)
|-- output/
|   |-- 01_load_log.txt              fresh-database load log
|   |-- 03_queries_output.txt        saved results of every query and test
|   `-- member_tests/                earlier per-module test runs
|-- scripts/
|   `-- load_log.sh                  runs the three SQL files on a fresh database and writes output/01_load_log.txt
`-- system_design/                   bonus: design document, diagrams, genealogy_link SQL
```

## How to run

Requires PostgreSQL 14+ (tested on 16) with the contrib package, because `sql/01_schema.sql` creates the `btree_gist` extension: on Ubuntu/Debian install `postgresql-contrib`, on macOS with Homebrew it is already included.

```bash
createdb foodfactory
psql -v ON_ERROR_STOP=1 foodfactory -f sql/01_schema.sql
psql -v ON_ERROR_STOP=1 foodfactory -f sql/02_load_data.sql
psql -v ON_ERROR_STOP=1 foodfactory -f sql/03_queries.sql > output/03_queries_output.txt 2>&1
```

Run all three scripts, in order, on a fresh database before merging changes to `main`. In pgAdmin use `sql/03_queries_pgadmin.sql` instead of `03_queries.sql`.

`scripts/load_log.sh [database-name]` does the same run on a database it creates itself, then rewrites `output/01_load_log.txt` with the date, the PostgreSQL version and the row count of every table. Run it before committing so the log is always real output.

## Team

| Name | Student ID |
|------|-----------|
| Sara Mohamed Abdelhamid | 931230133 |
| Sama Osama Mohamed Yunes | 931230144 |
| Shahd Mohamed Fouad | 931230154 |
| Fatema Tarek Ibn Ziad Mohamad | 931230210 |
| Maryam Ayman Ali Ahmed | 931230297 |
| Shahd Mamdouh Mohamed Hassan | 931250532 |

## Modules

| # | Module | Tables | Cross-cutting job | Owner |
|---|--------|--------|-------------------|-------|
| M1 | Suppliers and ingredient lots | supplier, ingredient, ingredient_lot, lot_receipt | Repo owner, interview questions, assumptions | Maryam Ayman |
| M2 | Recipes and allergens | recipe, recipe_version, recipe_ingredient, allergen, ingredient_allergen | Normalization | Fatema Tarek |
| M3 | Production | production_batch, batch_lot_usage, batch_rework, pack | Problems-faced log | Shahd Mamdouh |
| M4 | Distribution | distributor, shop, pallet, pallet_pack, shipment, shipment_pallet | Sample data and load script | Sara Mohamed |
| M5 | Recall and quarantine | recall_event, quarantine_action, recall_notice | Queries and saved outputs | Sama Osama |
| M6 | Integration | whole picture | Solution doc, E-R diagram, surprise-change prep | Shahd Mohamed |

## Conventions

- snake_case names, singular table names, `<table>_id` primary keys
- Every table has a primary key, and foreign keys and constraints are explicit
- Changes go through pull requests reviewed by someone other than the author
- Anything taken from an outside source is listed in `docs/sources.md`
