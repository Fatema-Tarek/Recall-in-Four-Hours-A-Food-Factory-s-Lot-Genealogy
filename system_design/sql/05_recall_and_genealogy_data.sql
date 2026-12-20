-- =====================================================================
-- Sample data for the TRACEABILITY read model (genealogy_link).
-- Run AFTER sql/01_schema.sql, sql/02_load_data.sql and 04_recall_and_genealogy_schema.sql.
-- (Recall and quarantine sample data moved to sql/02_load_data.sql.)
-- =====================================================================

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
