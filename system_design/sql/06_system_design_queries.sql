-- =====================================================================
-- Queries and tests for the system design (Traceability, Recall & Quality)
-- Run after 04_ and 05_. Expected results are written above each query.
-- =====================================================================

-- ---------------------------------------------------------------------
-- A) FORWARD TRACE from one lot, answered ONLY from genealogy_link
--    (this is what Traceability runs for GET /trace/forward?lot=L).
--    Change 1 to test another lot.
--    UNION (not UNION ALL) so a repeated node can never loop.
-- Expected for lot 1: 3 distributors, 4 shipments (SH-001 to SH-004), 11 packs;
--   same answer as the core-table report in output/m4_q5_output.txt
-- ---------------------------------------------------------------------
WITH RECURSIVE walk(node_type, node_id) AS (
    SELECT 'LOT'::varchar(10), 1
    UNION
    SELECT g.child_type, g.child_id
    FROM walk w
    JOIN genealogy_link g
      ON g.parent_type = w.node_type AND g.parent_id = w.node_id
)
SELECT g.distributor_name,
       g.distributor_phone,
       sh.shipment_code,
       sh.ship_date,
       count(*) AS affected_packs
FROM walk w
JOIN genealogy_link g
  ON g.parent_type = 'PACK' AND g.parent_id = w.node_id AND g.child_type = 'SHIPMENT'
JOIN shipment sh ON sh.shipment_id = g.child_id          -- only for the printed code and date
WHERE w.node_type = 'PACK'
GROUP BY g.distributor_name, g.distributor_phone, sh.shipment_code, sh.ship_date
ORDER BY g.distributor_name, sh.shipment_code;

-- A2) The pallets that held those packs (same walk, other end of the chain)
WITH RECURSIVE walk(node_type, node_id) AS (
    SELECT 'LOT'::varchar(10), 1
    UNION
    SELECT g.child_type, g.child_id
    FROM walk w
    JOIN genealogy_link g
      ON g.parent_type = w.node_type AND g.parent_id = w.node_id
)
SELECT pl.pallet_code
FROM walk w
JOIN pallet pl ON pl.pallet_id = w.node_id
WHERE w.node_type = 'PALLET'
ORDER BY pl.pallet_code;

-- ---------------------------------------------------------------------
-- B) BACKWARD TRACE from one pack, from genealogy_link only
-- Expected for pack P-B-003-01: lots 1, 3, 5, 11, 14
-- (B-003 itself uses 1, 3, 5, 11; rework brings in B-002 and B-001, which add lot 14)
-- ---------------------------------------------------------------------
WITH RECURSIVE walk(node_type, node_id) AS (
    SELECT 'PACK'::varchar(10), pack_id FROM pack WHERE pack_code = 'P-B-003-01'
    UNION
    SELECT g.parent_type, g.parent_id
    FROM walk w
    JOIN genealogy_link g
      ON g.child_type = w.node_type AND g.child_id = w.node_id
)
SELECT w.node_id AS lot_id, l.supplier_lot_code, i.ingredient_name
FROM walk w
JOIN ingredient_lot l ON l.lot_id = w.node_id
JOIN ingredient i     ON i.ingredient_id = l.ingredient_id
WHERE w.node_type = 'LOT'
ORDER BY w.node_id;

-- ---------------------------------------------------------------------
-- C) PROOF that the copy equals the core tables, for EVERY lot.
--    Left side: joins over the core tables. Right side: genealogy_link.
--    Both queries below MUST return 0 rows.
-- ---------------------------------------------------------------------
WITH RECURSIVE
core_batches(lot_id, batch_id) AS (
    SELECT lot_id, production_batch_id FROM batch_lot_usage
    UNION
    SELECT c.lot_id, r.target_batch_id
    FROM core_batches c JOIN batch_rework r ON r.source_batch_id = c.batch_id
),
core_set AS (
    SELECT lot_id, 'BATCH' AS t, batch_id AS id FROM core_batches
    UNION
    SELECT c.lot_id, 'PACK', p.pack_id
    FROM core_batches c JOIN pack p ON p.production_batch_id = c.batch_id
    UNION
    SELECT c.lot_id, 'PALLET', pp.pallet_id
    FROM core_batches c JOIN pack p ON p.production_batch_id = c.batch_id
    JOIN pallet_pack pp ON pp.pack_id = p.pack_id
    UNION
    SELECT c.lot_id, 'SHIPMENT', pp.shipment_id
    FROM core_batches c JOIN pack p ON p.production_batch_id = c.batch_id
    JOIN pallet_pack pp ON pp.pack_id = p.pack_id
    WHERE pp.shipment_id IS NOT NULL
),
copy_walk(lot_id, t, id) AS (
    SELECT parent_id, child_type::text, child_id
    FROM genealogy_link WHERE parent_type = 'LOT'
    UNION
    SELECT w.lot_id, g.child_type::text, g.child_id
    FROM copy_walk w
    JOIN genealogy_link g ON g.parent_type = w.t AND g.parent_id = w.id
)
SELECT 'in core, missing in copy' AS problem, * FROM (SELECT * FROM core_set EXCEPT SELECT * FROM copy_walk) a
UNION ALL
SELECT 'in copy, missing in core', * FROM (SELECT * FROM copy_walk EXCEPT SELECT * FROM core_set) b;

-- ---------------------------------------------------------------------
-- D) Recall report for recall 1: distributors found by the trace, and the
--    state of the notice to each of them.
-- Expected: Delta Trade ACKNOWLEDGED, Nile Distribution ACKNOWLEDGED,
--           Upper Egypt Foods SENT (2 attempts)
-- ---------------------------------------------------------------------
WITH RECURSIVE walk(node_type, node_id) AS (
    SELECT 'LOT'::varchar(10), lot_id FROM recall_event WHERE recall_id = 1
    UNION
    SELECT g.child_type, g.child_id
    FROM walk w
    JOIN genealogy_link g ON g.parent_type = w.node_type AND g.parent_id = w.node_id
),
affected AS (
    SELECT DISTINCT g.distributor_id, g.distributor_name
    FROM walk w
    JOIN genealogy_link g
      ON g.parent_type = 'PACK' AND g.parent_id = w.node_id AND g.child_type = 'SHIPMENT'
    WHERE w.node_type = 'PACK'
)
SELECT a.distributor_name,
       COALESCE(n.delivery_status, 'NOT NOTIFIED') AS notice_status,
       n.attempts
FROM affected a
LEFT JOIN recall_notice n ON n.distributor_id = a.distributor_id AND n.recall_id = 1
ORDER BY a.distributor_name;

-- ---------------------------------------------------------------------
-- E) Project query 6: goods that SHIPPED WHILE they were in quarantine
--    (shipped after the placed date and before any release).
--    Quarantine on a lot or batch covers every pack made from it, also
--    through rework; on a pallet it covers the packs that sat on it.
-- Expected: 6 rows, all for quarantine 2 (batch B-013 held 4 Aug to 20 Aug):
--           3 packs of B-013 in SH-014 (6 Aug) and 3 packs of B-014 (reworked dough
--           from B-013) in SH-015 (13 Aug). Lot 1 (placed after its goods left) and
--           pallet PL-15 (never shipped) give no rows.
-- ---------------------------------------------------------------------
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

-- ---------------------------------------------------------------------
-- F) Rejection tests. Every block must print PASS (the bad statement is refused).
--    Each test runs in its own sub-transaction, so nothing is left behind.
-- ---------------------------------------------------------------------
DO $$
DECLARE refused boolean;
BEGIN
    -- F1: a closed recall cannot be reopened
    refused := false;
    BEGIN
        UPDATE recall_event SET status = 'TRACED', closed_date = NULL WHERE recall_id = 2;
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS F1: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL F1: closed recall was reopened'; END IF;

    -- F2: cannot close while a distributor has not confirmed (recall 1)
    refused := false;
    BEGIN
        UPDATE recall_event SET status = 'CLOSED', closed_date = DATE '2026-03-05' WHERE recall_id = 1;
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS F2: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL F2: closed with an open notice'; END IF;

    -- F3: cannot notify before tracing (a new recall jumps OPENED -> NOTIFIED)
    refused := false;
    BEGIN
        INSERT INTO recall_event (lot_id, reason, opened_date) VALUES (2, 'test', DATE '2026-04-01');
        UPDATE recall_event SET status = 'NOTIFIED' WHERE reason = 'test';
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS F3: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL F3: OPENED -> NOTIFIED allowed'; END IF;

    -- F4: a quarantine must name exactly one target
    refused := false;
    BEGIN
        INSERT INTO quarantine_action (lot_id, pallet_id, reason, placed_date)
        VALUES (1, 1, 'two targets', DATE '2026-04-01');
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS F4: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL F4: two targets accepted'; END IF;

    -- F5: the same event delivered twice is refused (broker redelivery)
    refused := false;
    BEGIN
        INSERT INTO genealogy_link (parent_type, parent_id, child_type, child_id, link_date, source_event_id)
        SELECT parent_type, parent_id, child_type, child_id, link_date, source_event_id
        FROM genealogy_link WHERE link_id = 1;
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS F5: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL F5: duplicate event accepted'; END IF;

    -- F6: a link that skips a step (lot straight to pallet) is refused
    refused := false;
    BEGIN
        INSERT INTO genealogy_link (parent_type, parent_id, child_type, child_id, link_date, source_event_id)
        VALUES ('LOT', 1, 'PALLET', 1, DATE '2026-02-01', gen_random_uuid());
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS F6: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL F6: LOT -> PALLET accepted'; END IF;

    -- F7: a notice cannot be confirmed without having been sent
    refused := false;
    BEGIN
        INSERT INTO recall_notice (recall_id, distributor_id, channel, delivery_status, acknowledged_at)
        VALUES (1, 4, 'SMS', 'ACKNOWLEDGED', now());
    EXCEPTION WHEN others THEN refused := true; RAISE NOTICE 'PASS F7: %', SQLERRM; END;
    IF NOT refused THEN RAISE EXCEPTION 'FAIL F7: confirmation without sending'; END IF;
END $$;

-- G) Redelivery done the safe way: the same event again is simply ignored.
-- Expected: INSERT 0 0
INSERT INTO genealogy_link (parent_type, parent_id, child_type, child_id, link_date, source_event_id)
SELECT parent_type, parent_id, child_type, child_id, link_date, source_event_id
FROM genealogy_link WHERE link_id = 1
ON CONFLICT ON CONSTRAINT uq_link_event DO NOTHING;
