# Member 3 – Production Module
## production_batch, batch_lot_usage, batch_rework, pack

## 1. Entities
| Entity | An instance is... | Identified by... |
|---|---|---|
| PRODUCTION_BATCH | one mixing run of one recipe version on one day | `production_batch_id` (surrogate), `batch_code` (unique, factory label) |
| BATCH_LOT_USAGE | the amount taken from one ingredient lot for one batch | (`production_batch_id`, `lot_id`) |
| BATCH_REWORK | leftover dough moved from one batch into a later batch | (`source_batch_id`, `target_batch_id`) |
| PACK | one finished retail pack | `pack_id`, `pack_code` (unique) |

## 2. Relationships (two sentences each)
1. Each production batch MUST use exactly one recipe version. Each recipe version MAY be used by many production batches (or none yet).
2. Each production batch MUST take ingredients from one or more ingredient lots. Each ingredient lot MAY feed many batches (or none, e.g. lot 12).
   → many-to-many, resolved by BATCH_LOT_USAGE, which carries `quantity_used` and `unit`.
3. Each rework record MUST have exactly one source batch and exactly one target batch. A batch MAY give dough to many later batches and MAY receive dough from many earlier batches.
   → many-to-many on production_batch with itself, resolved by BATCH_REWORK (`rework_quantity`, `rework_date`).
4. Each pack MUST come from exactly one production batch. Each production batch MAY produce many packs (a waste batch produces none).

## 3. Design decisions and rejected alternatives
| Decision | Alternative rejected | Why |
|---|---|---|
| Usage in a junction table with quantity | Lot id column on production_batch | One lot feeds many batches and one batch uses many lots; a single column cannot hold that |
| Rework as its own table (source, target, quantity, date) | `reworked_from_batch_id` column on production_batch | A column allows only one source. A batch can take dough from several batches, and one batch can feed several |
| Rework stored only between batches, not as a "dough lot" entity | Separate DOUGH_LOT entity | Extra entity adds no trace information here; the quantity on the link is enough |
| `unit` column on usage (kg or g) | Convert everything to kg on entry | Matches the recipe lines (hazelnuts in g) and keeps what the operator actually recorded; queries convert |
| Triggers for date window, ingredient-in-recipe, expiry, no over-consumption | Application-side checks only | CHECK constraints cannot look at other tables; triggers keep the rules in the database |
| Cap uses receipts up to the production date | Cap uses all receipts ever | Stock that arrives after the batch could not have been used in it |
| Pack stores `best_before_date`, no separate product table | PRODUCT entity | Product = recipe; adding a table would duplicate recipe |

## 4. Assumptions (from interview.md Q1, Q5–Q8, Q12)
- Rework dough is measured in kg and its allergens come from the source batch (handled in Q8, M2).
- A rework link always goes forward in time (`source date <= rework_date <= target date`).
- One factory, one line; no operator tracking.
- Packs are all 200 g in the sample data; `pack_weight_g` is kept per pack so other sizes can be added.

## 5. 3NF check
Every non-key column depends on the whole key and nothing else:
- production_batch: batch_code, version_id, production_date depend on production_batch_id. The recipe name is not stored (reached through version_id).
- batch_lot_usage: quantity_used and unit depend on the whole pair (batch, lot).
- batch_rework: quantity and date depend on the whole pair (source, target).
- pack: batch, weight, best-before depend on pack_id.
Raw form for normalization.md (M2 owns the walk-through): one row per pack with batch date, recipe name, lot list in one cell → 1NF splits the lot list, 2NF moves batch data out of the (pack, lot) key, 3NF moves recipe name out via version_id.

## 6. Sample data covers
One lot split over 3 batches (lot 1), one batch with 2 lots of the same ingredient (B-003, flour lots 1 and 3), same ingredient from 2 suppliers (lots 1 and 3, both code FL-001), rework chains B-001→B-002→B-003 and B-013→B-014→B-015, one batch giving to two batches (B-007), nut dough into nut-free recipes, recipe v1/v2/v3 batches on each side of the change, a waste batch with 0 packs (B-006), a lot never used (lot 12), a lot used exactly to zero (lot 11), g vs kg.

## 7. Names other modules depend on
`production_batch(production_batch_id, version_id)`, `batch_rework(source_batch_id, target_batch_id)`, `pack(pack_id, production_batch_id)`. These match the stubs in `q8_DRAFT_with_stub_tables.sql`, so M2's Q8 runs on the real tables unchanged (delete the stub section). M4 uses `pack.pack_id` for `pallet_pack`.
