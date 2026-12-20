# Solution Document
**Idea 1: Recall in Four Hours: A Food Factory's Lot Genealogy**

This is the main solution document. Each module also has its own file with the entity details, the relationships and the design decisions:
`member1_solution.md` (suppliers and lots), `recipes_allergens_solution.md`, `m3_production_solution.md`, `M4_distribution_solution.md`, `m5_recall_solution.md`.
One of them also carries a teach-back, with the questions the member expects and short answers: section 8 of `recipes_allergens_solution.md`.
The conceptual E-R diagram is `er/Conceptual_ERD.drawio.png`. The logical model (3NF, primary and foreign keys, all 22 tables) is `er/Full_Food_Factory_ERD.drawio.png`. Normalization is in `normalization.md`.

---

## 1. The business problem in our own words

A biscuit factory buys raw ingredients (flour, sugar, cocoa, milk powder, hazelnuts) from several suppliers. Each delivery belongs to a supplier lot. Lots are mixed into production batches by following a recipe. A recipe changes over time, so each batch follows one specific version of it. A batch is cut into retail packs. Packs are stacked on pallets, and pallets travel in shipments to distributors and sometimes on to a known shop.

The hard part is that the flow is not a straight line. One lot feeds several batches, and one batch uses several lots, even two lots of the same ingredient. Leftover dough from one batch is reworked into later batches, sometimes in a chain (B-001 → B-002 → B-003). A pallet can hold packs from two batches, a pallet can be split across two shipments, and a pack can be moved from one pallet to another.

When a supplier tells the factory that a lot is contaminated, the factory has four hours to say which packs, on which pallets, in which shipments, at which distributors and shops, contain any of it (**forward trace**). When a customer complains about one pack, the factory must say every lot that went into it, including through reworked dough (**backward trace**). The factory also has to know which allergens each pack can contain, put lots, batches, packs or pallets in quarantine, run a recall and record which distributor has been told.

Our database stores every link of this chain as a row with a quantity and a date, so both traces are a series of joins plus a recursive step for rework.

---

## 2. Assumptions and questions we asked the client

The 14 questions and the assumption we made for each are in `interview.md`. The main ones:

| # | Question (short) | Assumption we made |
|---|---|---|
| Q1 | Can one lot feed many batches, and one batch use many lots of the same ingredient? | Yes, both. The quantity taken from each lot is recorded. |
| Q2 | Can two suppliers use the same lot code? | Yes. The factory gives each lot its own internal `lot_id` and keeps the supplier's code. |
| Q4 | Can one lot arrive in several deliveries? | Yes. Each delivery is a `lot_receipt`; a lot must have at least one. |
| Q5 | Units? Can a batch use more than was received? | kg, with g allowed on a line. Using more than received is refused. |
| Q6 | Does a batch use one recipe version? | Yes. A change creates a new version; old ones are never changed. |
| Q7 | Can leftover dough go into later batches? | Yes, into one or more later batches, with quantity and date. |
| Q8 | Can a pack hold two batches? A pallet? | A pack: no. A pallet: yes. |
| Q9 | Can a pallet be split, or a pack moved? | Yes, both; history is kept. |
| Q10 | Shops? | A shipment goes to one distributor and may name one shop. |
| Q11 | What can be quarantined? | A lot, batch, pack or pallet (exactly one per action), with placed and released dates. |
| Q13 | Where do allergens belong? | To ingredients. A version's allergens come from its ingredients; reworked dough brings the source batch's allergens. |
| Q14 | Several factories, lines, operators? | One factory; lines and operators are out of scope. |

---

## 3. Entity classes

"Instance" = what makes something one row of this class. "Different from another" = what tells two rows apart (primary key, and the natural key where there is one).

### Area 1: Suppliers and lots
| Entity | An instance is... | One instance differs from another by... |
|---|---|---|
| SUPPLIER | a company that sells ingredients to the factory | `supplier_id` |
| INGREDIENT | one kind of raw material (Flour, Hazelnuts) | `ingredient_id`; name is unique |
| INGREDIENT_LOT | one original lot of one ingredient from one supplier | `lot_id` (internal). The supplier's `supplier_lot_code` is not enough: two suppliers both use FL-001 |
| LOT_RECEIPT | one delivery of part of a lot on one date | `receipt_id` |

### Area 2: Recipes and allergens
| Entity | An instance is... | One instance differs from another by... |
|---|---|---|
| RECIPE | the named formula of one biscuit product | `recipe_id`; name is unique |
| RECIPE_VERSION | one fixed state of a recipe, valid from a date | `version_id`; also (`recipe_id`, `version_number`) |
| RECIPE_INGREDIENT | one line of a version: an ingredient and its quantity | (`version_id`, `ingredient_id`) |
| ALLERGEN | a substance that must be declared (Gluten, Nuts) | `allergen_id`; name is unique |
| INGREDIENT_ALLERGEN | the fact that one ingredient contains one allergen | (`ingredient_id`, `allergen_id`) |

### Area 3: Production
| Entity | An instance is... | One instance differs from another by... |
|---|---|---|
| PRODUCTION_BATCH | one mixing run of one recipe version on one day | `production_batch_id`; `batch_code` is unique |
| BATCH_LOT_USAGE | the amount one batch took from one lot | (`production_batch_id`, `lot_id`) |
| BATCH_REWORK | leftover dough of one batch put into one later batch | (`source_batch_id`, `target_batch_id`) |
| PACK | one finished retail pack | `pack_id`; `pack_code` is unique |

### Area 4: Distribution
| Entity | An instance is... | One instance differs from another by... |
|---|---|---|
| PALLET | one physical pallet | `pallet_id`; `pallet_code` is unique |
| PALLET_PACK | a period during which one pack was on one pallet | (`pallet_id`, `pack_id`) |
| DISTRIBUTOR | a company that receives shipments | `distributor_id`; name is unique |
| SHOP | a retail outlet | `shop_id`; (name, address) is unique |
| SHIPMENT | one dispatch to one distributor on one date | `shipment_id`; `shipment_code` is unique |
| SHIPMENT_PALLET | one pallet (whole or part) carried by one shipment | (`shipment_id`, `pallet_id`) |

### Area 5: Recall and quarantine
| Entity | An instance is... | One instance differs from another by... |
|---|---|---|
| RECALL_EVENT | one recall of one contaminated supplier lot | `recall_id` |
| QUARANTINE_ACTION | one hold placed on one lot, batch, pack or pallet, maybe released later | `quarantine_id` |
| RECALL_NOTICE | one message about one recall to one distributor by one channel | `notice_id`; (`recall_id`, `distributor_id`, `channel`) is unique |

---

## 4. Relationships (two sentences each)

### Suppliers and lots
1. Each ingredient lot **must** come from **exactly one** supplier. Each supplier **may** provide **one or more** ingredient lots.
2. Each ingredient lot **must** be of **exactly one** ingredient. Each ingredient **may** have **one or more** lots.
3. Each lot receipt **must** belong to **exactly one** ingredient lot. Each ingredient lot **must** have **one or more** receipts.

### Recipes and allergens
4. Each recipe version **must** belong to **exactly one** recipe. Each recipe **must** have **one or more** versions.
5. Each recipe ingredient line **must** belong to **exactly one** recipe version. Each recipe version **must** have **one or more** lines.
6. Each recipe ingredient line **must** use **exactly one** ingredient. Each ingredient **may** be used in **one or more** lines.
   (Lines 5 and 6 resolve the many-to-many *recipe version uses ingredient*, carrying quantity and unit.)
7. Each ingredient-allergen row **must** name **exactly one** ingredient and **exactly one** allergen. Each ingredient **may** contain **one or more** allergens, and each allergen **may** be in **one or more** ingredients.

### Production
8. Each production batch **must** follow **exactly one** recipe version. Each recipe version **may** be followed by **one or more** batches.
9. Each batch-lot usage **must** be for **exactly one** batch and **exactly one** lot. Each batch **must** use **one or more** lots, and each lot **may** feed **one or more** batches.
10. Each rework record **must** have **exactly one** source batch and **exactly one** target batch. Each batch **may** give dough to **one or more** later batches, and **may** receive dough from **one or more** earlier batches.
11. Each pack **must** come from **exactly one** batch. Each batch **may** produce **one or more** packs (a waste batch, B-006, produces none).

### Distribution
12. Each pallet-pack row **must** name **exactly one** pallet and **exactly one** pack. Each pallet **may** hold **one or more** packs, and each pack **may** be on **one or more** pallets over time, but only one at a time.
13. Each shipment **must** go to **exactly one** distributor. Each distributor **may** receive **one or more** shipments.
14. Each shipment **may** be for **one** shop. Each shop **may** receive **one or more** shipments.
15. Each shipment **must** carry **one or more** pallets. Each pallet **may** travel in **one or more** shipments (split pallet).
16. Each pack on a pallet **may** leave on **exactly one** shipment, which must be one that carries that pallet. Each shipment **must** carry **one or more** packs.

### Recall and quarantine
17. Each recall **must** be about **exactly one** ingredient lot. Each lot **may** be recalled **one or more** times.
18. Each quarantine action **must** hold **exactly one** of: a lot, a batch, a pack or a pallet. Each of these **may** be held **one or more** times.
19. Each quarantine action **may** belong to **one** recall. Each recall **may** have **one or more** quarantine actions.
20. Each recall notice **must** be for **exactly one** recall and **exactly one** distributor. Each recall **may** have **one or more** notices, and each distributor **may** receive **one or more** notices.

"Must have one or more" on the parent side (3, 4, 5, 9, 15, 16) cannot be forced by a foreign key, because the parent row is inserted first. Lines 3 (a lot must have a receipt) and 5 (a version must have an ingredient line) are checked by deferred triggers at COMMIT (tests T11 and T12 for line 3); the others are guaranteed by the load script.

---

## 5. Design decisions and the alternatives we rejected

| Decision | Alternative rejected | Why |
|---|---|---|
| Internal `lot_id`, supplier code kept as a column | Supplier lot code as the key | Two suppliers both use FL-001 (lots 1 and 3). |
| `lot_receipt` table | Receipt date and quantity on the lot | One lot arrives in several deliveries. |
| Separate `recipe_version` table, never updated | Overwrite the recipe | An old batch must point to the exact formula used that day. Nuts appear only in Chocolate Biscuit v2. |
| Allergens on ingredients only; version allergens derived | Allergen list stored on the version | Storing them twice allows a contradiction. |
| Allergens as rows (`allergen`, `ingredient_allergen`) | Columns `has_nuts`, `has_milk` | A new allergen is a new row, not a new column. |
| `batch_lot_usage` junction with quantity and unit | `lot_id` column on the batch | Many-to-many, and the quantity belongs to the pair. |
| `batch_rework` self-junction (source, target, qty, date) | `reworked_from_batch_id` on the batch | One column allows one source only; B-007 feeds two batches. |
| `unit` stored with every quantity, g converted in queries | Convert everything to kg on entry | Keeps what the operator recorded; recipes list hazelnuts in g. |
| `pallet_pack` with `packed_date` and `removed_date` | Overwrite a pack's pallet | Keeps the re-palletizing history; a recall needs "was ever on". |
| `shipment_id` on `pallet_pack`, composite FK to `shipment_pallet` | Link only pallets to shipments | For a split pallet we must know which packs went in which shipment. |
| Shop linked through the shipment | `shop.distributor_id` | A shop can be served by several distributors. |
| One `quarantine_action` table with four nullable targets and a CHECK "exactly one" | Four quarantine tables | One register, one query; the CHECK stops two targets in one row. |
| Recall status as a column with a trigger that allows only OPENED → TRACED → NOTIFIED → CLOSED | Free text status | A recall cannot be closed while a distributor has not confirmed. |
| Triggers for rules that look at other tables (batch inside version dates, ingredient in recipe, lot not expired, no over-use, rework forward in time and never closing a cycle, pack shipped after palletized) | Checks only in the application | CHECK sees one row only; the database must refuse bad data on its own. |
| Traces computed with recursive CTEs on the core tables | Storing a flat "lot → pallet" table | A stored copy can drift; recursion follows rework chains of any length. (The bonus design adds a copy, `genealogy_link`, and checks it against the core.) |
| Surrogate integer keys, natural keys kept UNIQUE | Natural composite keys everywhere | Short foreign keys; codes can still be searched. |
| `ON DELETE RESTRICT` on every foreign key | `CASCADE` | Traceability history must never disappear by accident. |

---

## 6. Where everything is

| Deliverable | File |
|---|---|
| Client questions and assumptions | `docs/interview.md` |
| Conceptual E-R diagram: entities, main attributes, relationships with cardinality | `docs/er/Conceptual_ERD.drawio.png` (source `Conceptual_ERD.drawio`) |
| Logical model: 3NF tables with PK and FK, all 22 tables | `docs/er/Full_Food_Factory_ERD.drawio.png` (source `Full_Food_Factory_ERD.drawio`); module diagrams in `docs/er/` |
| Normalization of two raw forms, UNF → 3NF | `docs/normalization.md` |
| DDL with keys and constraints | `sql/01_schema.sql` |
| Sample data with awkward cases | `sql/02_load_data.sql` |
| 12 queries + 12 constraint tests | `sql/03_queries.sql` (psql), `sql/03_queries_pgadmin.sql` (pgAdmin) |
| Saved outputs | `output/01_load_log.txt`, `output/03_queries_output.txt` |
| Problems faced (13) | `docs/problems_log.md` |
| Change request template | `docs/change_request_template.md` |
| Sources | `docs/sources.md` |

The two diagrams answer two different questions. The conceptual one is the model as the client sees it: entity classes, their main attributes, and the relationships with must/may and one/one-or-more. Every many-to-many link is drawn directly there, with no junction tables: a lot is used in many batches, dough of a batch is reworked into later batches, a recipe version uses many ingredients, an ingredient carries many allergens, a pack sits on pallets over time, and a pallet travels in shipments. The junction tables that carry the quantities (`batch_lot_usage`, `batch_rework`, `recipe_ingredient`, `ingredient_allergen`, `pallet_pack`, `shipment_pallet`) are the answer to the second question, the logical model in 3NF, and they appear only in `Full_Food_Factory_ERD`.
