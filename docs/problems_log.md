# Problems Faced Log
At least 5 real problems. For each: what went wrong, why, how we fixed it, and what we learned.
Problems 1-6 are from production (M3), 7-8 from distribution (M4), 9-12 from merging the modules, 13 from the rework-cycle check.


## Problem 1: A batch can use many lots and a lot can feed many batches
- What went wrong: The first draft had `lot_id` on production_batch. It could not show lot 1 feeding three batches, or B-003 using two flour lots.
- Why: Many-to-many relationship put into a single column.
- How we fixed it: Junction table batch_lot_usage with primary key (batch, lot) and the quantity on the link.
- What we learned: If the quantity belongs to the pair, it needs its own table.

## Problem 2: Rework needs more than one parent
- What went wrong: A `reworked_from_batch_id` column on the batch allows one source only, but B-007 feeds two batches, and a chain needs batches that are both source and target.
- Why: Rework is many-to-many between batches, not an attribute.
- How we fixed it: Table batch_rework(source, target, quantity, date), with a CHECK against self-rework.
- What we learned: A self-referencing many-to-many also becomes a junction table.

## Problem 3: Kilograms and grams mixed in usage
- What went wrong: M2's recipe uses 500 g of hazelnuts; a plain `quantity_used` would add 5000 and 4 together.
- Why: No unit stored, and lot quantities are in kg.
- How we fixed it: `unit` column (kg or g); the over-consumption check and the queries divide g by 1000.
- What we learned: Store the unit with every quantity.

## Problem 4: Rules a CHECK constraint cannot enforce
- What went wrong: Nothing stopped a batch from using more flour than was received, a lot that is not in the recipe, or a v1 recipe after its end date.
- Why: CHECK can only look at its own row.
- How we fixed it: Three BEFORE triggers (batch date inside version dates; ingredient in recipe, not expired, not over-consumed; rework dates in order). We tested each with a bad insert that must fail.
- What we learned: Test the rejections as well as the good data.

## Problem 5: PL/pgSQL syntax error in the stock check
- What went wrong: `IF used + CASE ... END > received THEN` gave "syntax error at end of input" when creating the trigger function.
- Why: PL/pgSQL does not accept a CASE expression inside the IF condition like this.
- How we fixed it: Calculate the converted amount into a variable first, then compare.
- What we learned: Keep trigger logic in small steps with variables.

## Problem 6: Batch ids did not follow batch codes
- What went wrong: Rows from INSERT ... SELECT with joins got ids in a different order than B-001...B-015, so M2's Q8 draft output pointed at the wrong batches.
- Why: SQL does not promise an order without ORDER BY.
- How we fixed it: ORDER BY batch_code in the batch and pack inserts.
- What we learned: Generated ids depend on insert order, so sort the load script.

## Problem 7: Load script failed on a fresh database
- What went wrong: 02_load_data.sql stopped with a duplicate key error on batch_code B-001.
- Why: The whole production block had been pasted into the file twice.
- How we fixed it: Removed the second copy and re-ran all scripts on a fresh database.
- What we learned: Run the full scripts on a fresh database before every merge.

## Problem 8: A split pallet lost which packs went where
- What went wrong: With only shipment_pallet, a pallet sent in two shipments made both look like they had every pack.
- Why: The link was at pallet level, but the split happens at pack level.
- How we fixed it: pallet_pack.shipment_id with a composite foreign key to shipment_pallet.
- What we learned: Traceability is only as precise as the level where the link is stored.

## Problem 9: Each module had its own schema file, so no single script built the database
- What went wrong: The core tables were spread over four files (`01_schema.sql` with 9 tables, `m3_schema_section.sql`, `01_schema_M4 (1).sql`, and the recall tables in `system_design/sql/`). Nobody could rebuild the whole database in one step, and two files had copies of the same tables.
- Why: Each member worked in their own file and the files were never merged.
- How we fixed it: One `sql/01_schema.sql` (22 tables, areas 1-5), one `sql/02_load_data.sql` and one `sql/03_queries.sql`. Old partial files were deleted. All three run on an empty database with `ON_ERROR_STOP`; the log is in `output/01_load_log.txt`.
- What we learned: Agree on one file per step early, and re-run the full chain on a fresh database after every merge.

## Problem 10: Recall and quarantine existed only in the bonus design
- What went wrong: The story asks for "quarantine or recall actions with their dates", but `recall_event` and `quarantine_action` were only in `system_design/sql/`. The bonus is graded only if the core is complete, so this put both at risk.
- Why: The tables were written while designing the Recall & Quality service and never moved back.
- How we fixed it: Moved `recall_event`, `quarantine_action` and `recall_notice` (with the status trigger) into area 5 of `01_schema.sql`, and their sample data into `02_load_data.sql`. `system_design/sql/` now only adds `genealogy_link`. Added Q6-Q8 (recall status, goods shipped while in quarantine, quarantine register).
- What we learned: The core must answer the whole story on its own; the design may add a read model, not core facts.

## Problem 11: The traces existed only on the read-model copy, and Q8 ran on stub tables
- What went wrong: Forward and backward trace were written only on `genealogy_link` (bonus), and the allergens-per-pack query used stub tables with guessed names. Rework total per batch had a saved output but no SQL file.
- Why: Each query was written before the tables it needed existed.
- How we fixed it: Rewrote all of them on the core tables with recursive CTEs that follow rework chains (Q1, Q2, Q4, Q10) and deleted the stub file.
- What we learned: A query is not done until it runs on the real schema and its output is saved.

## Problem 12: The forward trace missed pallets a pack had left
- What went wrong: Pack P-B-012-03 was moved from PL-12 to PL-13. A trace that looks only at the current pallet hides that the pack once sat on PL-12.
- Why: `pallet_pack` keeps history with `removed_date`; filtering `removed_date IS NULL` throws history away.
- How we fixed it: Q1 keeps every pallet the pack was on and shows `still_on_this_pallet`; Q11 (mixed pallets now) is the one that filters on current rows.
- What we learned: In a recall, "was ever there" matters more than "is there now".

## Problem 13: A rework cycle on the same day was accepted
- What went wrong: The rework trigger only checked `source_date <= rework_date <= target_date`. Two batches produced on the same day could be linked both ways (A→B and B→A), so the dough logically flows in a circle. The recursive traces still terminate because they use UNION, not UNION ALL, but the stored data would be wrong.
- Why: A rule that compares two dates cannot see a path through other rows. A cycle closes through rows the trigger never looks at.
- How we fixed it: `check_rework_dates` now also walks `batch_rework` with a recursive CTE, starting from the new target, and refuses the row when it can already reach the new source. Self-rework stays with the CHECK `chk_rework_not_self`, and an UPDATE ignores the row being changed so it does not block itself. Test T10 (two batches on the same day, linked both ways) was added to PART D and must print PASS.
- What we learned: Date ordering stops the obvious cycles, but "no cycles" is a property of the whole graph, so it has to be checked as a graph and not row by row.

## Problem 14: "Every lot must have a receipt" was written down but not enforced
- What went wrong: Interview Q4 and the M1 notes say every ingredient lot must have at least one receipt, but the database accepted a lot with no receipt, and the last receipt of a lot could be deleted. The sample data was correct only because the load script was written carefully.
- Why: A foreign key works in one direction only: it makes every receipt point to an existing lot, but it cannot make a lot have a receipt. The check cannot run when the lot is inserted, because the lot always comes before its first receipt.
- How we fixed it: `check_lot_has_receipt` with two deferred constraint triggers (`trg_lot_has_receipt` on `ingredient_lot`, `trg_lot_last_receipt` on `lot_receipt` for DELETE and for moving a receipt to another lot). They run at COMMIT, so `02_load_data.sql` now loads lots and receipts between BEGIN and COMMIT. Tests T11 (lot without a receipt) and T12 (deleting the only receipt of lot 2) were added to PART D and must print PASS.
- What we learned: Every "must have one or more" on the parent side is a rule the foreign key does not give for free; it needs a deferred check, or it stays a promise in the documentation.
