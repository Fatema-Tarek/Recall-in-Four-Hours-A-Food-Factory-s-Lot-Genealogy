-- =====================================================================
-- 03_queries.sql  -  queries that prove the model works
-- psql version (use 03_queries_pgadmin.sql in pgAdmin). Run after 01_schema.sql and 02_load_data.sql.
--   pgAdmin: select one query (from WITH/SELECT to its ;) and press F5.
-- Values you can change for a demo are marked  <-- PARAM
--
-- PART A  The four queries required for Idea 1          (Q1 - Q4)
-- PART B  Recall, quarantine and traceability checks    (Q5 - Q9)
-- PART C  Supporting queries                            (Q10 - Q12)
-- PART D  Constraint tests: bad data must be refused    (T1 - T12)
-- =====================================================================



\echo
\echo ########## PART A: REQUIRED QUERIES ##########
\echo ================ Q1  FORWARD TRACE: pallets containing flour from lot L ================
-- Lot -> batches that used it -> every batch its dough was reworked into
-- (recursive, so rework of rework is followed) -> packs -> pallets.
-- Pallets a pack was later moved off are kept: the pack was on them,
-- so they must be checked too (see still_on_this_pallet).
-- Expected for lot 4 (FL-003): PL-06, PL-07, PL-08, PL-09 (B-008/B-009 via rework
-- from B-007), PL-10, PL-12 and PL-13 (pack P-B-012-03 moved PL-12 -> PL-13).
WITH RECURSIVE affected_batch AS (
    SELECT u.production_batch_id, 0 AS rework_depth
    FROM batch_lot_usage u
    JOIN ingredient_lot l ON l.lot_id = u.lot_id
    JOIN ingredient i     ON i.ingredient_id = l.ingredient_id
    WHERE u.lot_id = 4                          -- <-- PARAM lot L
      AND i.ingredient_name = 'Flour'
    UNION
    SELECT r.target_batch_id, ab.rework_depth + 1
    FROM affected_batch ab
    JOIN batch_rework r ON r.source_batch_id = ab.production_batch_id
)
SELECT p.pallet_code,
       b.batch_code,
       MIN(ab.rework_depth) AS reached_via_rework_steps,
       BOOL_OR(pp.removed_date IS NULL) AS still_on_this_pallet
FROM affected_batch ab
JOIN production_batch b ON b.production_batch_id = ab.production_batch_id
JOIN pack pk            ON pk.production_batch_id = ab.production_batch_id
JOIN pallet_pack pp     ON pp.pack_id = pk.pack_id
JOIN pallet p           ON p.pallet_id = pp.pallet_id
GROUP BY p.pallet_code, b.batch_code
ORDER BY p.pallet_code, b.batch_code;

\echo
\echo ================ Q2  BACKWARD TRACE: all lots that went into pack P ================
-- Expected for P-B-003-01: lots 1, 3, 5, 11 directly, and lot 14 (hazelnuts)
-- only through rework B-001 -> B-002 -> B-003.
-- Pack -> its batch -> every earlier batch reworked into it (recursive) -> lots.
WITH RECURSIVE source_batch AS (
    SELECT pk.production_batch_id, 0 AS rework_depth
    FROM pack pk
    WHERE pk.pack_code = 'P-B-003-01'           -- <-- PARAM pack P
    UNION
    SELECT r.source_batch_id, sb.rework_depth + 1
    FROM source_batch sb
    JOIN batch_rework r ON r.target_batch_id = sb.production_batch_id
)
SELECT l.lot_id,
       l.supplier_lot_code,
       i.ingredient_name,
       s.supplier_name,
       b.batch_code AS used_in_batch,
       CASE WHEN sb.rework_depth = 0 THEN 'direct'
            ELSE 'via rework (' || sb.rework_depth || ' step)' END AS how
FROM source_batch sb
JOIN production_batch b ON b.production_batch_id = sb.production_batch_id
JOIN batch_lot_usage u  ON u.production_batch_id = sb.production_batch_id
JOIN ingredient_lot l   ON l.lot_id = u.lot_id
JOIN ingredient i       ON i.ingredient_id = l.ingredient_id
JOIN supplier s         ON s.supplier_id = l.supplier_id
ORDER BY sb.rework_depth, i.ingredient_name, l.lot_id;

\echo
\echo ================ Q3  Recipes that use a given allergen, per version ================
-- DISTINCT: one version can hold two ingredients with the same allergen
-- (Cocoa Powder and Milk Powder both carry Milk).
-- Expected for Nuts: Chocolate Biscuit v2 only (v1 had none) and Hazelnut Biscuit v1.
SELECT DISTINCT r.recipe_name, rv.version_number, rv.effective_from, rv.effective_to,
       a.allergen_name
FROM recipe r
JOIN recipe_version rv      ON rv.recipe_id = r.recipe_id
JOIN recipe_ingredient ri   ON ri.version_id = rv.version_id
JOIN ingredient_allergen ia ON ia.ingredient_id = ri.ingredient_id
JOIN allergen a             ON a.allergen_id = ia.allergen_id
WHERE a.allergen_name = 'Nuts'                  -- <-- PARAM allergen
ORDER BY r.recipe_name, rv.version_number;

\echo
\echo ================ Q4  Total rework quantity per batch (in and out) ================
-- rework_in  = dough this batch received from earlier batches
-- rework_out = dough this batch gave to later batches
-- LEFT JOINs keep batches with no rework (shown as 0).
SELECT b.batch_code,
       b.production_date,
       COALESCE(rin.qty, 0)  AS rework_in_kg,
       COALESCE(rout.qty, 0) AS rework_out_kg
FROM production_batch b
LEFT JOIN (SELECT target_batch_id, SUM(rework_quantity) AS qty
           FROM batch_rework GROUP BY target_batch_id) rin
       ON rin.target_batch_id = b.production_batch_id
LEFT JOIN (SELECT source_batch_id, SUM(rework_quantity) AS qty
           FROM batch_rework GROUP BY source_batch_id) rout
       ON rout.source_batch_id = b.production_batch_id
ORDER BY b.production_date, b.batch_code;


\echo
\echo ########## PART B: RECALL, QUARANTINE AND TRACEABILITY ##########
\echo ================ Q5  RECALL REPORT for lot L: distributors, shops, shipments ================
-- Everything a contaminated lot reached, for the four-hour answer.
-- Expected for lot 4: 8 shipments to 4 distributors.
WITH RECURSIVE affected_batch AS (
    SELECT production_batch_id FROM batch_lot_usage WHERE lot_id = 4   -- <-- PARAM lot L
    UNION
    SELECT r.target_batch_id
    FROM affected_batch ab JOIN batch_rework r ON r.source_batch_id = ab.production_batch_id
)
SELECT d.distributor_name,
       COALESCE(sh.shop_name, '(distributor stock)') AS shop,
       s.shipment_code,
       s.ship_date,
       COUNT(DISTINCT pp.pack_id) AS packs_affected
FROM affected_batch ab
JOIN pack pk         ON pk.production_batch_id = ab.production_batch_id
JOIN pallet_pack pp  ON pp.pack_id = pk.pack_id AND pp.shipment_id IS NOT NULL
JOIN shipment s      ON s.shipment_id = pp.shipment_id
JOIN distributor d   ON d.distributor_id = s.distributor_id
LEFT JOIN shop sh    ON sh.shop_id = s.shop_id
GROUP BY d.distributor_name, sh.shop_name, s.shipment_code, s.ship_date
ORDER BY s.ship_date;

\echo
\echo ================ Q6  Recall status: distributors to notify and their notice state ================
-- Distributors are found from the core genealogy of the recalled lot,
-- then matched with recall_notice. NOT NOTIFIED would be a gap.
-- Expected for recall 1 (lot 1): Delta Trade ACKNOWLEDGED,
-- Nile Distribution ACKNOWLEDGED, Upper Egypt Foods SENT (2 attempts).
WITH RECURSIVE affected_batch AS (
    SELECT u.production_batch_id
    FROM recall_event re JOIN batch_lot_usage u ON u.lot_id = re.lot_id
    WHERE re.recall_id = 1                      -- <-- PARAM recall
    UNION
    SELECT r.target_batch_id
    FROM affected_batch ab JOIN batch_rework r ON r.source_batch_id = ab.production_batch_id
),
affected_distributor AS (
    SELECT DISTINCT d.distributor_id, d.distributor_name, d.phone
    FROM affected_batch ab
    JOIN pack pk        ON pk.production_batch_id = ab.production_batch_id
    JOIN pallet_pack pp ON pp.pack_id = pk.pack_id AND pp.shipment_id IS NOT NULL
    JOIN shipment s     ON s.shipment_id = pp.shipment_id
    JOIN distributor d  ON d.distributor_id = s.distributor_id
)
SELECT ad.distributor_name, ad.phone,
       COALESCE(n.channel, '-') AS channel,
       COALESCE(n.delivery_status, 'NOT NOTIFIED') AS notice_status,
       n.attempts, n.sent_at, n.acknowledged_at
FROM affected_distributor ad
LEFT JOIN recall_notice n ON n.distributor_id = ad.distributor_id AND n.recall_id = 1
ORDER BY ad.distributor_name;

\echo
\echo ================ Q7  Goods that SHIPPED WHILE IN QUARANTINE ================
-- A quarantine on a lot or batch covers every pack made from it, also through
-- rework; on a pallet it covers the packs that sat on it.
-- Expected: 6 rows, all quarantine 2 (batch B-013, held 4 Aug - 20 Aug):
-- 3 packs of B-013 in SH-014 and 3 packs of B-014 (reworked dough) in SH-015.
-- Lot 1 (quarantined after its goods had left) and PL-15 (never shipped) give no rows.
WITH RECURSIVE q_batches(quarantine_id, batch_id) AS (
    SELECT quarantine_id, production_batch_id
    FROM quarantine_action WHERE production_batch_id IS NOT NULL
    UNION
    SELECT q.quarantine_id, u.production_batch_id
    FROM quarantine_action q JOIN batch_lot_usage u ON u.lot_id = q.lot_id
    UNION
    SELECT qb.quarantine_id, r.target_batch_id
    FROM q_batches qb JOIN batch_rework r ON r.source_batch_id = qb.batch_id
),
q_packs(quarantine_id, pack_id) AS (
    SELECT qb.quarantine_id, p.pack_id
    FROM q_batches qb JOIN pack p ON p.production_batch_id = qb.batch_id
    UNION
    SELECT quarantine_id, pack_id FROM quarantine_action WHERE pack_id IS NOT NULL
    UNION
    SELECT q.quarantine_id, pp.pack_id
    FROM quarantine_action q JOIN pallet_pack pp ON pp.pallet_id = q.pallet_id
)
SELECT q.quarantine_id, q.placed_date, q.released_date,
       pk.pack_code, s.shipment_code, s.ship_date
FROM quarantine_action q
JOIN q_packs qp     ON qp.quarantine_id = q.quarantine_id
JOIN pack pk        ON pk.pack_id = qp.pack_id
JOIN pallet_pack pp ON pp.pack_id = pk.pack_id AND pp.shipment_id IS NOT NULL
JOIN shipment s     ON s.shipment_id = pp.shipment_id
WHERE s.ship_date > q.placed_date
  AND (q.released_date IS NULL OR s.ship_date < q.released_date)
ORDER BY q.quarantine_id, s.ship_date, pk.pack_code;

\echo
\echo ================ Q8  Quarantine register: what is held, and since when ================
SELECT q.quarantine_id,
       CASE WHEN q.lot_id IS NOT NULL THEN 'LOT ' || l.supplier_lot_code
            WHEN q.production_batch_id IS NOT NULL THEN 'BATCH ' || b.batch_code
            WHEN q.pack_id IS NOT NULL THEN 'PACK ' || pk.pack_code
            ELSE 'PALLET ' || p.pallet_code END AS held_item,
       q.reason, q.placed_date,
       COALESCE(q.released_date::text, 'still held') AS released,
       COALESCE('recall ' || q.recall_id, '-') AS linked_recall
FROM quarantine_action q
LEFT JOIN ingredient_lot l    ON l.lot_id = q.lot_id
LEFT JOIN production_batch b  ON b.production_batch_id = q.production_batch_id
LEFT JOIN pack pk             ON pk.pack_id = q.pack_id
LEFT JOIN pallet p            ON p.pallet_id = q.pallet_id
ORDER BY q.placed_date;

\echo
\echo ================ Q9  Mass balance per lot: received vs used vs remaining (kg) ================
-- Every kg received must be used or still in stock; g are converted to kg.
-- Expected: MP-002 never used; no lot has negative remaining.
SELECT l.lot_id, l.supplier_lot_code, i.ingredient_name,
       COALESCE(rc.received, 0)                         AS received_kg,
       ROUND(COALESCE(us.used, 0), 3)                  AS used_kg,
       ROUND(COALESCE(rc.received, 0) - COALESCE(us.used, 0), 3) AS remaining_kg,
       CASE WHEN us.used IS NULL THEN 'never used' ELSE '' END AS note
FROM ingredient_lot l
JOIN ingredient i ON i.ingredient_id = l.ingredient_id
LEFT JOIN (SELECT lot_id, SUM(received_quantity) AS received
           FROM lot_receipt GROUP BY lot_id) rc ON rc.lot_id = l.lot_id
LEFT JOIN (SELECT lot_id,
                  SUM(CASE unit WHEN 'g' THEN quantity_used / 1000 ELSE quantity_used END) AS used
           FROM batch_lot_usage GROUP BY lot_id) us ON us.lot_id = l.lot_id
ORDER BY l.lot_id;


\echo
\echo ########## PART C: SUPPORTING QUERIES PER AREA ##########
\echo ================ Q10 Allergens per pack, own recipe + inherited through rework ================
-- Expected: packs of B-002, B-003 inherit Nuts from B-001 dough; B-009 inherits
-- Nuts and Soy from B-007; B-015 inherits Nuts from B-014.
WITH RECURSIVE pack_batch AS (
    SELECT pk.pack_id, pk.pack_code, pk.production_batch_id, 0 AS depth
    FROM pack pk
    UNION
    SELECT pb.pack_id, pb.pack_code, r.source_batch_id, pb.depth + 1
    FROM pack_batch pb JOIN batch_rework r ON r.target_batch_id = pb.production_batch_id
),
pack_allergen AS (
    SELECT pb.pack_id, pb.pack_code, a.allergen_name, MIN(pb.depth) AS depth
    FROM pack_batch pb
    JOIN production_batch b     ON b.production_batch_id = pb.production_batch_id
    JOIN recipe_ingredient ri   ON ri.version_id = b.version_id
    JOIN ingredient_allergen ia ON ia.ingredient_id = ri.ingredient_id
    JOIN allergen a             ON a.allergen_id = ia.allergen_id
    GROUP BY pb.pack_id, pb.pack_code, a.allergen_name
)
-- One row per pack: own allergens and the ones that came in with reworked dough.
SELECT pack_code,
       STRING_AGG(allergen_name, ', ' ORDER BY allergen_name) FILTER (WHERE depth = 0) AS own_recipe,
       STRING_AGG(allergen_name, ', ' ORDER BY allergen_name) FILTER (WHERE depth > 0) AS inherited_via_rework
FROM pack_allergen
GROUP BY pack_id, pack_code
ORDER BY pack_id;

\echo
\echo ================ Q11 Mixed pallets: packs from more than one batch on a pallet now ================
SELECT p.pallet_code,
       COUNT(DISTINCT pk.production_batch_id) AS batches,
       STRING_AGG(DISTINCT b.batch_code, ', ') AS batch_codes
FROM pallet p
JOIN pallet_pack pp     ON pp.pallet_id = p.pallet_id AND pp.removed_date IS NULL
JOIN pack pk            ON pk.pack_id = pp.pack_id
JOIN production_batch b ON b.production_batch_id = pk.production_batch_id
-- Expected: PL-02 (B-001, B-002) and PL-13 (B-012, B-013)
GROUP BY p.pallet_code
HAVING COUNT(DISTINCT pk.production_batch_id) > 1
ORDER BY p.pallet_code;

\echo
\echo ================ Q12 Top supplier by number of affected pallets ================
-- Top supplier by number of affected pallets: for every supplier, the pallets that
-- hold any pack made (directly or through rework chains) from one of its lots.
WITH RECURSIVE affected_batch(lot_id, production_batch_id) AS (
    SELECT lot_id, production_batch_id FROM batch_lot_usage
    UNION
    SELECT ab.lot_id, r.target_batch_id
    FROM affected_batch ab JOIN batch_rework r ON r.source_batch_id = ab.production_batch_id
)
SELECT s.supplier_name,
       COUNT(DISTINCT pp.pallet_id) AS affected_pallets
FROM affected_batch ab
JOIN ingredient_lot l ON l.lot_id = ab.lot_id
JOIN supplier s       ON s.supplier_id = l.supplier_id
JOIN pack pk          ON pk.production_batch_id = ab.production_batch_id
JOIN pallet_pack pp   ON pp.pack_id = pk.pack_id
GROUP BY s.supplier_name
ORDER BY affected_pallets DESC, s.supplier_name;


\echo
\echo ########## PART D: CONSTRAINT TESTS (every test must print PASS) ##########
-- Each bad statement runs in its own sub-transaction, so nothing is left behind.
DO $$
DECLARE refused boolean;
BEGIN
    refused := false;
    BEGIN INSERT INTO pallet_pack VALUES (15, 1, '2026-09-02', NULL, NULL);
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T1 pack on two pallets at once: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T1'; END IF;

    refused := false;
    BEGIN UPDATE pallet_pack SET shipment_id = 1 WHERE pallet_id = 15;
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T2 shipped before put on pallet: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T2'; END IF;

    refused := false;
    BEGIN UPDATE pallet_pack SET shipment_id = 2 WHERE pallet_id = 1;
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T3 pack on a shipment that does not carry its pallet: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T3'; END IF;

    refused := false;
    BEGIN INSERT INTO batch_rework (source_batch_id, target_batch_id, rework_quantity, rework_date)
          VALUES (3, 3, 1, DATE '2026-02-05');
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T4 batch reworked into itself: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T4'; END IF;

    refused := false;
    BEGIN INSERT INTO batch_rework (source_batch_id, target_batch_id, rework_quantity, rework_date)
          VALUES (3, 1, 1, DATE '2026-02-05');
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T5 rework into an earlier batch: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T5'; END IF;

    refused := false;
    BEGIN INSERT INTO batch_lot_usage (production_batch_id, lot_id, quantity_used, unit)
          VALUES (1, 4, 1000, 'kg');
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T6 lot used beyond what was received: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T6'; END IF;

    refused := false;
    BEGIN UPDATE recall_event SET status = 'TRACED', closed_date = NULL WHERE recall_id = 2;
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T7 closed recall reopened: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T7'; END IF;

    refused := false;
    BEGIN UPDATE recall_event SET status = 'CLOSED', closed_date = DATE '2026-03-05' WHERE recall_id = 1;
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T8 recall closed before every distributor confirmed: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T8'; END IF;

    refused := false;
    BEGIN INSERT INTO quarantine_action (lot_id, pallet_id, reason, placed_date)
          VALUES (1, 1, 'two targets', DATE '2026-04-01');
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T9 quarantine with two targets: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T9'; END IF;

    -- T10: two batches produced on the same day, dough recorded both ways (A -> B and B -> A).
    -- The date rule allows it (the dates are equal), so the cycle check must refuse it.
    -- The two test batches are thrown away again at the end of this block.
    BEGIN
        refused := false;
        INSERT INTO production_batch (batch_code, version_id, production_date)
        SELECT 'T10-A', version_id, DATE '2026-09-15' FROM production_batch WHERE batch_code = 'B-015';
        INSERT INTO production_batch (batch_code, version_id, production_date)
        SELECT 'T10-B', version_id, DATE '2026-09-15' FROM production_batch WHERE batch_code = 'B-015';

        INSERT INTO batch_rework (source_batch_id, target_batch_id, rework_quantity, rework_date)
        SELECT a.production_batch_id, b.production_batch_id, 1, DATE '2026-09-15'
        FROM production_batch a, production_batch b
        WHERE a.batch_code = 'T10-A' AND b.batch_code = 'T10-B';

        BEGIN
            INSERT INTO batch_rework (source_batch_id, target_batch_id, rework_quantity, rework_date)
            SELECT b.production_batch_id, a.production_batch_id, 1, DATE '2026-09-15'
            FROM production_batch a, production_batch b
            WHERE a.batch_code = 'T10-A' AND b.batch_code = 'T10-B';
        EXCEPTION WHEN others THEN
            refused := true;
            RAISE NOTICE 'PASS T10 rework cycle on the same day: %', SQLERRM;
        END;

        IF NOT refused THEN RAISE EXCEPTION 'FAIL T10'; END IF;
        RAISE EXCEPTION 'T10 rollback';        -- drop the two test batches again
    EXCEPTION WHEN others THEN
        IF SQLERRM <> 'T10 rollback' THEN RAISE; END IF;
    END;

    -- T11: a lot registered without any receipt (interview Q4).
    -- The check is deferred to COMMIT, so the test asks for it now with SET CONSTRAINTS.
    refused := false;
    BEGIN
        INSERT INTO ingredient_lot (supplier_id, ingredient_id, supplier_lot_code, manufacturing_date, expiry_date)
        VALUES (1, 1, 'T11-NO-RECEIPT', DATE '2026-09-01', DATE '2027-09-01');
        SET CONSTRAINTS trg_lot_has_receipt IMMEDIATE;
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T11 lot without a receipt: %', SQLERRM; END;
    SET CONSTRAINTS trg_lot_has_receipt DEFERRED;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T11'; END IF;

    -- T12: deleting the only receipt of a lot (lot 2 has exactly one).
    refused := false;
    BEGIN
        DELETE FROM lot_receipt WHERE lot_id = 2;
        SET CONSTRAINTS trg_lot_last_receipt IMMEDIATE;
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS T12 last receipt of a lot deleted: %', SQLERRM; END;
    SET CONSTRAINTS trg_lot_last_receipt DEFERRED;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL T12'; END IF;
END $$;
