# Surprise Change Request: Impact Template  (owner: M6, Shahd Mohamed)
Fill this in BEFORE touching the database.

- New business rule:
- Entity classes that change:
- Relationships that change (and new must/may wording):
- Tables/columns/constraints that change:
- Queries affected:
- Sample data to add:
- Migration order:

---

# Rehearsed examples

## 1. Multiple factories / production lines
- New business rule: the company has several factories, each with production lines; every batch is made on one line in one factory.
- Entity classes that change: new FACTORY, new PRODUCTION_LINE; PRODUCTION_BATCH gets a line.
- Relationships: Each production line **must** belong to **exactly one** factory; each factory **may** have **one or more** lines. Each batch **must** be made on **exactly one** line; each line **may** make **one or more** batches.
- Tables/columns/constraints: new `factory`, `production_line`; `production_batch.line_id` NOT NULL FK (existing rows get a default line first).
- Queries affected: none break; Q1, Q2, Q5 can add a factory column.
- Sample data: 2 factories, 3 lines, assign the 15 batches.
- Migration order: factory, production_line, add nullable line_id, back-fill, set NOT NULL.

## 2. Cross-contamination allergen warnings
- New business rule: a line that handled an allergen can carry a "may contain" warning on the next batch.
- Entity classes that change: new junction between batch and allergen.
- Relationships: Each batch **may** have **one or more** may-contain allergens; each allergen **may** be a may-contain on **one or more** batches.
- Tables/columns: new `batch_may_contain(production_batch_id, allergen_id)`, PK on both, FKs RESTRICT.
- Queries affected: Q10 gets a third column, may_contain.
- Migration order: create the table, load rows, update Q10.

## 3. Ingredient substitutes
- New business rule: an ingredient can be replaced by an approved substitute in a recipe version.
- Entity classes that change: new INGREDIENT_SUBSTITUTE (self many-to-many on ingredient).
- Relationships: Each ingredient **may** have **one or more** substitutes; each ingredient **may** be a substitute for **one or more** ingredients.
- Tables/columns/constraints: new `ingredient_substitute(ingredient_id, substitute_id)` with CHECK different ids; trigger `check_batch_lot_usage` must accept a lot of a substitute; the substitute's allergens count in Q3 and Q10.
- Queries affected: Q3, Q9, Q10.
- Migration order: create table, change the trigger, then the queries.

## 4. Customer complaints
- New business rule: a customer complaint about one pack starts the backward trace.
- Entity classes that change: new COMPLAINT.
- Relationships: Each complaint **must** be about **exactly one** pack; each pack **may** have **one or more** complaints.
- Tables/columns: new `complaint(complaint_id, pack_id FK, complaint_date, description, status)`.
- Queries affected: Q2 can start from a complaint; a new query counts complaints per batch.
- Migration order: create table after pack; no existing table changes.

## 5. Expiry date per pack
- Already covered: `pack.best_before_date` exists (NOT NULL). Only a rule is needed (best-before after the production date) and a query for packs shipped after their best-before date.

## 6. Distributor to shop hierarchy
- New business rule: shops belong to distributors with a history.
- Entity classes that change: DISTRIBUTOR, SHOP link.
- Relationships: today a shop is linked through each shipment (a shop can have several distributors, interview Q10). A hierarchy adds a dated link.
- Tables/columns: new `distributor_shop(distributor_id, shop_id, valid_from, valid_to)`; `shipment.shop_id` stays.
- Queries affected: Q5 and Q6 can list all shops of an affected distributor.
- Migration order: create link table, fill it from existing shipments, then add the queries.
