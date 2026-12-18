-- 1) Row counts: check that all M4 data was loaded
-- Expected: 5, 6, 15, 15, 16, 47
SELECT (SELECT count(*) FROM distributor) AS distributors,
       (SELECT count(*) FROM shop) AS shops,
       (SELECT count(*) FROM pallet) AS pallets,
       (SELECT count(*) FROM shipment) AS shipments,
       (SELECT count(*) FROM shipment_pallet) AS shipment_pallets,
       (SELECT count(*) FROM pallet_pack) AS pallet_packs;

-- 2) Pallets holding packs from more than one batch
-- Expected: PL-02 and PL-13
SELECT pl.pallet_code, string_agg(DISTINCT b.batch_code, ', ') AS batches
FROM pallet_pack pp
JOIN pallet pl USING (pallet_id)
JOIN pack p USING (pack_id)
JOIN production_batch b USING (production_batch_id)
WHERE pp.removed_date IS NULL
GROUP BY pl.pallet_code
HAVING count(DISTINCT b.batch_code) > 1
ORDER BY 1;

-- 3) Pallets split across more than one shipment
-- Expected: PL-04 and PL-07
SELECT pl.pallet_code, count(*) AS shipments
FROM shipment_pallet sp
JOIN pallet pl USING (pallet_id)
GROUP BY pl.pallet_code
HAVING count(*) > 1
ORDER BY 1;

-- 4) Re-palletizing: history of a pack that was moved
-- Expected: PL-12 then PL-13
SELECT p.pack_code, pl.pallet_code, pp.packed_date, pp.removed_date
FROM pallet_pack pp
JOIN pack p USING (pack_id)
JOIN pallet pl USING (pallet_id)
WHERE p.pack_code = 'P-B-012-03'
ORDER BY pp.packed_date;

-- 5) Packs on a pallet but not shipped yet
-- Expected: 3 packs on PL-15
SELECT p.pack_code, pl.pallet_code
FROM pallet_pack pp
JOIN pack p USING (pack_id)
JOIN pallet pl USING (pallet_id)
WHERE pp.shipment_id IS NULL AND pp.removed_date IS NULL
ORDER BY 1;

-- 6) Distributors with no shipments
-- Expected: Sinai Distributors
SELECT d.distributor_name
FROM distributor d
LEFT JOIN shipment s USING (distributor_id)
WHERE s.shipment_id IS NULL;

-- Constraint tests: each statement below MUST fail with an ERROR

-- 7) A pack cannot be on two pallets at the same time
INSERT INTO pallet_pack VALUES (15, 1, '2026-09-02', NULL, NULL);

-- 8) A pack cannot be shipped before it was put on the pallet
UPDATE pallet_pack SET shipment_id = 1 WHERE pallet_id = 15;

-- 9) A pack cannot leave on a shipment that does not carry its pallet
UPDATE pallet_pack SET shipment_id = 2 WHERE pallet_id = 1;