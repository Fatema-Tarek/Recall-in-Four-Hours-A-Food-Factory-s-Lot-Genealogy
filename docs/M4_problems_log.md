# Problems Faced Log  (owner: M3, everyone contributes as it happens)
Minimum 5 real problems; aim for 6+. An unsolved problem is fine if you explain why.

## Problem N: <title>
- Date / who:
- What went wrong:
- Why:
- How we fixed it:
- What we learned:


## Problem 1: A batch can use many lots and a lot can feed many batches
- Date / who: <date> / M3
- What went wrong: The first draft had `lot_id` on production_batch. It could not show lot 1 feeding three batches, or B-003 using two flour lots.
- Why: Many-to-many relationship put into a single column.
- How we fixed it: Junction table batch_lot_usage with primary key (batch, lot) and the quantity on the link.
- What we learned: If the quantity belongs to the pair, it needs its own table.

## Problem 2: Rework needs more than one parent
- Date / who: <date> / M3
- What went wrong: A `reworked_from_batch_id` column on the batch allows one source only, but B-007 feeds two batches, and a chain needs batches that are both source and target.
- Why: Rework is many-to-many between batches, not an attribute.
- How we fixed it: Table batch_rework(source, target, quantity, date), with a CHECK against self-rework.
- What we learned: A self-referencing many-to-many also becomes a junction table.

## Problem 3: Kilograms and grams mixed in usage
- Date / who: <date> / M3
- What went wrong: M2's recipe uses 500 g of hazelnuts; a plain `quantity_used` would add 5000 and 4 together.
- Why: No unit stored, and lot quantities are in kg.
- How we fixed it: `unit` column (kg or g); the over-consumption check and the queries divide g by 1000.
- What we learned: Store the unit with every quantity.

## Problem 4: Rules a CHECK constraint cannot enforce
- Date / who: <date> / M3
- What went wrong: Nothing stopped a batch from using more flour than was received, a lot that is not in the recipe, or a v1 recipe after its end date.
- Why: CHECK can only look at its own row.
- How we fixed it: Three BEFORE triggers (batch date inside version dates; ingredient in recipe, not expired, not over-consumed; rework dates in order). We tested each with a bad insert that must fail.
- What we learned: Test the rejections as well as the good data.

## Problem 5: PL/pgSQL syntax error in the stock check
- Date / who: <date> / M3
- What went wrong: `IF used + CASE ... END > received THEN` gave "syntax error at end of input" when creating the trigger function.
- Why: PL/pgSQL does not accept a CASE expression inside the IF condition like this.
- How we fixed it: Calculate the converted amount into a variable first, then compare.
- What we learned: Keep trigger logic in small steps with variables.

## Problem 6: Batch ids did not follow batch codes
- Date / who: <date> / M3
- What went wrong: Rows from INSERT ... SELECT with joins got ids in a different order than B-001...B-015, so M2's Q8 draft output pointed at the wrong batches.
- Why: SQL does not promise an order without ORDER BY.
- How we fixed it: ORDER BY batch_code in the batch and pack inserts.
- What we learned: Generated ids depend on insert order, so sort the load script.

## Open limitation (not solved, say why)
A rework cycle on the same day (A→B and B→A, both dated the same day) passes the date rule. The data never does this and recursive queries should use UNION, not UNION ALL, to stay safe.

## Problem 7: Load script failed on a fresh database
- Date / who: <date> / M4
- What went wrong: 02_load_data.sql stopped with a duplicate key error on batch_code B-001.
- Why: The whole production block had been pasted into the file twice.
- How we fixed it: Removed the second copy and re-ran all scripts on a fresh database.
- What we learned: Run the full scripts on a fresh database before every merge.

## Problem 8: A split pallet lost which packs went where
- Date / who: <date> / M4
- What went wrong: With only shipment_pallet, a pallet sent in two shipments made both look like they had every pack.
- Why: The link was at pallet level, but the split happens at pack level.
- How we fixed it: pallet_pack.shipment_id with a composite foreign key to shipment_pallet.
- What we learned: Traceability is only as precise as the level where the link is stored.
