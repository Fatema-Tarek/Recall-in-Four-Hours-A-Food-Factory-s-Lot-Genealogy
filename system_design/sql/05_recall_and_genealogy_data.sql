-- =====================================================================
-- Sample data for RECALL AND QUALITY + TRACEABILITY
-- Run AFTER 04_recall_and_genealogy_schema.sql (and the core data load).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Recalls. Both start as OPENED and are moved forward one step at a
--    time, so the status trigger is exercised by the load itself.
--    Recall 1: flour lot 1 (FL-001, Alpha Foods) - still waiting for one distributor.
--    Recall 2: hazelnut lot 14 - finished and closed.
-- ---------------------------------------------------------------------
INSERT INTO recall_event (lot_id, reason, opened_date) VALUES
    (1,  'Foreign material found in supplier lot FL-001', '2026-02-20'),
    (14, 'Supplier warning: aflatoxin above limit',        '2026-03-02');

-- Quarantine: lot 1 placed AFTER its goods had shipped, released after inspection;
-- batch B-013 held after a metal-detector alarm, but a pack from it still shipped;
-- pallet PL-15 is still in the warehouse and still held.
INSERT INTO quarantine_action
    (recall_id, lot_id, production_batch_id, pack_id, pallet_id, reason, placed_date, released_date)
VALUES
    (1, 1, NULL, NULL, NULL, 'Recall of supplier lot FL-001', DATE '2026-02-20', DATE '2026-03-02');

INSERT INTO quarantine_action (production_batch_id, reason, placed_date, released_date)
SELECT b.production_batch_id, 'Metal detector alarm on dough line', DATE '2026-08-04', DATE '2026-08-20'
FROM production_batch b WHERE b.batch_code = 'B-013';

INSERT INTO quarantine_action (pallet_id, reason, placed_date)
SELECT p.pallet_id, 'Damaged wrapping, waiting for inspection', DATE '2026-09-05'
FROM pallet p WHERE p.pallet_code = 'PL-15';

-- Recall 1: trace is done, three distributors are told by SMS, two confirm.
UPDATE recall_event SET status = 'TRACED' WHERE recall_id = 1;
INSERT INTO recall_notice (recall_id, distributor_id, channel, delivery_status, attempts, sent_at, acknowledged_at)
SELECT 1, d.distributor_id, 'SMS', x.st, x.att, x.sent::timestamp, x.ack::timestamp
FROM (VALUES
    ('Nile Distribution', 'ACKNOWLEDGED', 1, '2026-02-20 10:05', '2026-02-20 10:40'),
    ('Delta Trade',       'ACKNOWLEDGED', 1, '2026-02-20 10:05', '2026-02-20 11:15'),
    ('Upper Egypt Foods', 'SENT',         2, '2026-02-20 10:20', NULL)   -- first try failed, second worked
) AS x(dist, st, att, sent, ack)
JOIN distributor d ON d.distributor_name = x.dist;
UPDATE recall_event SET status = 'NOTIFIED' WHERE recall_id = 1;

-- Recall 2: every distributor confirmed, so it can be closed.
UPDATE recall_event SET status = 'TRACED' WHERE recall_id = 2;
INSERT INTO recall_notice (recall_id, distributor_id, channel, delivery_status, attempts, sent_at, acknowledged_at)
SELECT 2, d.distributor_id, 'EMAIL', 'ACKNOWLEDGED', 1, TIMESTAMP '2026-03-02 09:30', TIMESTAMP '2026-03-02 13:00'
FROM distributor d
WHERE d.distributor_name IN ('Nile Distribution', 'Delta Trade', 'Upper Egypt Foods');
UPDATE recall_event SET status = 'NOTIFIED' WHERE recall_id = 2;
UPDATE recall_event SET status = 'CLOSED', closed_date = DATE '2026-03-10' WHERE recall_id = 2;


-- ---------------------------------------------------------------------
-- 2. genealogy_link: replay of the events that Traceability would have
--    received. In the running system these rows come from the broker;
--    here we build them from the core tables so the two can be compared
--    (see 06_system_design_queries.sql). Every row gets an event id.
-- ---------------------------------------------------------------------

-- LotConsumed: lot -> batch
INSERT INTO genealogy_link (parent_type, parent_id, child_type, child_id, quantity, unit, link_date, source_event_id)
SELECT 'LOT', u.lot_id, 'BATCH', u.production_batch_id, u.quantity_used, u.unit, b.production_date, gen_random_uuid()
FROM batch_lot_usage u
JOIN production_batch b ON b.production_batch_id = u.production_batch_id;

-- BatchReworked: batch -> batch
INSERT INTO genealogy_link (parent_type, parent_id, child_type, child_id, quantity, unit, link_date, source_event_id)
SELECT 'BATCH', r.source_batch_id, 'BATCH', r.target_batch_id, r.rework_quantity, 'kg', r.rework_date, gen_random_uuid()
FROM batch_rework r;

-- PackProduced: batch -> pack
INSERT INTO genealogy_link (parent_type, parent_id, child_type, child_id, link_date, source_event_id)
SELECT 'BATCH', p.production_batch_id, 'PACK', p.pack_id, b.production_date, gen_random_uuid()
FROM pack p
JOIN production_batch b ON b.production_batch_id = p.production_batch_id;

-- PackPalletized: pack -> pallet (history kept, so a moved pack has two rows)
INSERT INTO genealogy_link (parent_type, parent_id, child_type, child_id, link_date, source_event_id)
SELECT 'PACK', pp.pack_id, 'PALLET', pp.pallet_id, pp.packed_date, gen_random_uuid()
FROM pallet_pack pp;

-- PalletShipped: pack -> shipment. One event per (shipment, pallet); it lists the packs
-- that left, so all its rows share one source_event_id.
INSERT INTO genealogy_link
    (parent_type, parent_id, child_type, child_id, link_date,
     shop_id, distributor_id, distributor_name, distributor_phone, source_event_id)
SELECT 'PACK', pp.pack_id, 'SHIPMENT', pp.shipment_id, s.ship_date,
       s.shop_id, d.distributor_id, d.distributor_name, d.phone, ev.event_id
FROM pallet_pack pp
JOIN shipment s    ON s.shipment_id = pp.shipment_id
JOIN distributor d ON d.distributor_id = s.distributor_id
JOIN (SELECT shipment_id, pallet_id, gen_random_uuid() AS event_id
      FROM shipment_pallet) ev
  ON ev.shipment_id = pp.shipment_id AND ev.pallet_id = pp.pallet_id;
