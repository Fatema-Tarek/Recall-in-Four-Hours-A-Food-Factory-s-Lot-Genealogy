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
 
### Core entities (draft)
 
| Area | Tables |
|------|--------|
| Suppliers and lots | supplier, ingredient, ingredient_lot |
| Recipes and allergens | recipe, recipe_version, recipe_ingredient, allergen, ingredient_allergen |
| Production | production_batch, batch_lot_usage, batch_rework, pack |
| Distribution | distributor, pallet, pallet_pack, shipment, shipment_pallet |
| Recall and quarantine | recall_event, quarantine_action |
 
### Queries the database answers
 
1. Forward trace: all pallets containing flour from lot L, including through rework chains
2. Backward trace: all lots that went into pack P, including via rework
3. Recipes that use a given allergen, per version
4. Total rework quantity per batch
5. Recall report: distributors and shipments affected by a supplier lot
6. Quarantined lots or packs that were still shipped after the quarantine date
7. Mass balance per lot: received vs consumed vs remaining
8. Allergens per pack through recipe version, including those inherited from reworked dough
 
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

Everything is in `system_design/`: start with `system_design/README.md` and `system_design/System_Design.docx`. The tables the design adds to the core schema (`recall_event`, `quarantine_action`, `recall_notice`, `genealogy_link`) are written and tested in `system_design/sql/`.

## Repository layout
 
```
food-factory-lot-genealogy/
|-- README.md
|-- docs/
|   |-- solution.md                 problem, entities, relationships, design decisions
|   |-- interview.md                client questions and assumptions
|   |-- problems_log.md             problems met and how they were fixed
|   |-- normalization.md            raw forms walked to 3NF
|   |-- change_request_template.md  impact template for new business rules
|   |-- sources.md                  references
|   `-- er/                         conceptual and logical diagrams
|-- system_design/                  system-design document, diagrams, tested SQL
|-- sql/
|   |-- 01_schema.sql               DDL with keys and constraints
|   |-- 02_load_data.sql            sample data
|   `-- 03_queries.sql              traceability queries
`-- output/                         saved query results
```
 
## How to run
 
Requires PostgreSQL 14+.
 
```bash
createdb foodfactory
psql foodfactory -f sql/01_schema.sql
psql foodfactory -f sql/02_load_data.sql
psql foodfactory -f sql/03_queries.sql | tee output/queries_output.txt
```
 
Run all three scripts, in order, on a fresh database before merging changes to `main`.
 
## Conventions
 
- snake_case names, singular table names, `<table>_id` primary keys
- Every table has a primary key, and foreign keys and constraints are explicit
- Changes go through pull requests reviewed by someone other than the author
- Anything taken from an outside source is listed in `docs/sources.md`
 
