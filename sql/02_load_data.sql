-- =====================================================================
-- 02_load_data.sql  -  sample data, including the awkward cases
-- Run after 01_schema.sql:  psql -d <db> -f sql/02_load_data.sql
-- =====================================================================


-- =====================================
-- 1. SUPPLIERS
-- =====================================

INSERT INTO supplier
    (supplier_name, phone, email, address)
VALUES
    ('Alpha Foods', '01011111111', 'alpha@example.com', 'Cairo'),
    ('Beta Ingredients', '01022222222', 'beta@example.com', 'Giza'),
    ('Fresh Supplies', '01033333333', 'fresh@example.com', 'Alexandria');


-- =====================================
-- 2. INGREDIENTS
-- =====================================

INSERT INTO ingredient
    (ingredient_name, unit_of_measure)
VALUES
    ('Flour', 'kg'),
    ('Sugar', 'kg'),
    ('Cocoa Powder', 'kg'),
    ('Milk Powder', 'kg'),
    ('Hazelnuts', 'kg');


-- Lots and their receipts are loaded in one transaction: the 'at least one receipt'
-- check on ingredient_lot runs at COMMIT.
BEGIN;

-- =====================================
-- 3. INGREDIENT LOTS (15 LOTS)
-- =====================================

INSERT INTO ingredient_lot
    (supplier_id, ingredient_id, supplier_lot_code,
     manufacturing_date, expiry_date)
VALUES
    (1, 1, 'FL-001', '2026-01-01', '2027-01-01'),
    (1, 1, 'FL-002', '2026-02-01', '2027-02-01'),
    (2, 1, 'FL-001', '2026-01-15', '2027-01-15'),
    (3, 1, 'FL-003', '2026-03-01', '2027-03-01'),
    (1, 2, 'SU-001', '2026-01-10', '2027-01-10'),
    (2, 2, 'SU-002', '2026-02-10', '2027-02-10'),
    (3, 2, 'SU-003', '2026-03-10', '2027-03-10'),
    (1, 3, 'CO-001', '2026-01-20', '2027-01-20'),
    (2, 3, 'CO-002', '2026-02-20', '2027-02-20'),
    (3, 3, 'CO-003', '2026-03-20', '2027-03-20'),
    (1, 4, 'MP-001', '2026-01-05', '2027-01-05'),
    (2, 4, 'MP-002', '2026-02-05', '2027-02-05'),
    (3, 4, 'MP-003', '2026-03-05', '2027-03-05'),
    (1, 5, 'HZ-001', '2026-01-25', '2027-01-25'),
    (2, 5, 'HZ-002', '2026-02-25', '2027-02-25');



-- =====================================
-- 4. LOT RECEIPTS (20 RECEIPTS)
-- =====================================

INSERT INTO lot_receipt
    (lot_id, receipt_date, received_quantity)
VALUES
    (1, '2026-01-05', 100.000),
    (1, '2026-01-08', 50.000),

    (2, '2026-02-05', 120.000),

    (3, '2026-01-20', 200.000),
    (3, '2026-01-25', 75.000),

    (4, '2026-03-05', 150.000),

    (5, '2026-01-15', 90.000),
    (5, '2026-01-18', 60.000),

    (6, '2026-02-15', 110.000),

    (7, '2026-03-15', 130.000),

    (8, '2026-01-25', 80.000),
    (8, '2026-01-28', 40.000),

    (9, '2026-02-25', 95.000),

    (10, '2026-03-25', 105.000),

    (11, '2026-01-10', 70.000),

    (12, '2026-02-10', 85.000),
    (12, '2026-02-13', 35.000),

    (13, '2026-03-10', 100.000),

    (14, '2026-01-30', 65.000),

    (15, '2026-03-01', 90.000);

COMMIT;


-- Recipes and allergens data is loaded in one transaction: the 'at least one ingredient'
-- check on recipe_version runs at COMMIT.
BEGIN;


-- =====================================
-- 5. RECIPES
-- =====================================

INSERT INTO recipe
    (recipe_name, description)
VALUES
    ('Chocolate Biscuit', 'Classic chocolate biscuit'),
    ('Vanilla Biscuit', 'Plain vanilla biscuit, no nuts or cocoa'),
    ('Hazelnut Biscuit', 'Biscuit with hazelnut pieces');


-- =====================================
-- 6. RECIPE VERSIONS (5 VERSIONS)
-- Chocolate Biscuit has 3 versions: only v2 contains nuts.
-- effective_to NULL = still the current version.
-- =====================================

INSERT INTO recipe_version
    (recipe_id, version_number, effective_from, effective_to)
SELECT r.recipe_id, v.version_number, v.effective_from::date, v.effective_to::date
FROM (VALUES
    ('Chocolate Biscuit', 1, '2026-01-01', '2026-03-31'),
    ('Chocolate Biscuit', 2, '2026-04-01', '2026-06-30'),
    ('Chocolate Biscuit', 3, '2026-07-01', NULL),
    ('Vanilla Biscuit',   1, '2026-01-01', NULL),
    ('Hazelnut Biscuit',  1, '2026-02-01', NULL)
) AS v(recipe_name, version_number, effective_from, effective_to)
JOIN recipe r ON r.recipe_name = v.recipe_name;


-- =====================================
-- 7. ALLERGENS (5 ALLERGENS)
-- Peanuts is linked to no ingredient yet (allergen without ingredient).
-- =====================================

INSERT INTO allergen
    (allergen_name)
VALUES
    ('Gluten'),
    ('Milk'),
    ('Nuts'),
    ('Soy'),
    ('Peanuts');


-- =====================================
-- 8. INGREDIENT ALLERGENS (5 LINKS)
-- Cocoa Powder has two allergens; Sugar has none.
-- =====================================

INSERT INTO ingredient_allergen
    (ingredient_id, allergen_id)
SELECT i.ingredient_id, a.allergen_id
FROM (VALUES
    ('Flour',        'Gluten'),
    ('Milk Powder',  'Milk'),
    ('Hazelnuts',    'Nuts'),
    ('Cocoa Powder', 'Milk'),
    ('Cocoa Powder', 'Soy')
) AS x(ingredient_name, allergen_name)
JOIN ingredient i ON i.ingredient_name = x.ingredient_name
JOIN allergen a   ON a.allergen_name = x.allergen_name;


-- =====================================
-- 9. RECIPE INGREDIENTS (19 LINES)
-- Hazelnut Biscuit uses 500 g (not kg) of hazelnuts.
-- =====================================

INSERT INTO recipe_ingredient
    (version_id, ingredient_id, quantity, unit)
SELECT rv.version_id, i.ingredient_id, x.quantity, x.unit
FROM (VALUES
    ('Chocolate Biscuit', 1, 'Flour',        5.000, 'kg'),
    ('Chocolate Biscuit', 1, 'Sugar',        2.000, 'kg'),
    ('Chocolate Biscuit', 1, 'Cocoa Powder', 2.000, 'kg'),
    ('Chocolate Biscuit', 1, 'Milk Powder',  1.000, 'kg'),

    ('Chocolate Biscuit', 2, 'Flour',        5.000, 'kg'),
    ('Chocolate Biscuit', 2, 'Sugar',        2.000, 'kg'),
    ('Chocolate Biscuit', 2, 'Cocoa Powder', 2.000, 'kg'),
    ('Chocolate Biscuit', 2, 'Milk Powder',  1.000, 'kg'),
    ('Chocolate Biscuit', 2, 'Hazelnuts',    1.000, 'kg'),

    ('Chocolate Biscuit', 3, 'Flour',        5.000, 'kg'),
    ('Chocolate Biscuit', 3, 'Sugar',        2.000, 'kg'),
    ('Chocolate Biscuit', 3, 'Cocoa Powder', 2.500, 'kg'),
    ('Chocolate Biscuit', 3, 'Milk Powder',  1.000, 'kg'),

    ('Vanilla Biscuit',   1, 'Flour',        5.000, 'kg'),
    ('Vanilla Biscuit',   1, 'Sugar',        2.000, 'kg'),
    ('Vanilla Biscuit',   1, 'Milk Powder',  1.500, 'kg'),

    ('Hazelnut Biscuit',  1, 'Flour',        5.000, 'kg'),
    ('Hazelnut Biscuit',  1, 'Sugar',        2.000, 'kg'),
    ('Hazelnut Biscuit',  1, 'Hazelnuts',  500.000, 'g')
) AS x(recipe_name, version_number, ingredient_name, quantity, unit)
JOIN recipe r          ON r.recipe_name = x.recipe_name
JOIN recipe_version rv ON rv.recipe_id = r.recipe_id
                      AND rv.version_number = x.version_number
JOIN ingredient i      ON i.ingredient_name = x.ingredient_name;

COMMIT;


-- 15 production batches (versions looked up by recipe name + version number)
INSERT INTO production_batch (batch_code, version_id, production_date)
SELECT x.batch_code, rv.version_id, x.production_date::date
FROM (VALUES
    ('B-001', 'Hazelnut Biscuit',  1, '2026-02-02'),  -- A: has nuts, reworked into B-002
    ('B-002', 'Vanilla Biscuit',   1, '2026-02-03'),  -- B: gets nut dough, reworked into B-003
    ('B-003', 'Vanilla Biscuit',   1, '2026-02-05'),  -- C: end of chain A -> B -> C; uses 2 flour lots
    ('B-004', 'Chocolate Biscuit', 1, '2026-02-10'),  -- v1, no nuts
    ('B-005', 'Chocolate Biscuit', 1, '2026-03-10'),  -- v1, last batches before the change
    ('B-006', 'Chocolate Biscuit', 1, '2026-03-20'),  -- waste batch, 0 packs
    ('B-007', 'Chocolate Biscuit', 2, '2026-04-02'),  -- v2, nuts added; reworked into two batches
    ('B-008', 'Chocolate Biscuit', 2, '2026-04-15'),
    ('B-009', 'Vanilla Biscuit',   1, '2026-04-20'),  -- gets nut dough from B-007
    ('B-010', 'Chocolate Biscuit', 3, '2026-07-06'),  -- v3, nuts removed again
    ('B-011', 'Chocolate Biscuit', 3, '2026-07-15'),
    ('B-012', 'Vanilla Biscuit',   1, '2026-07-20'),
    ('B-013', 'Hazelnut Biscuit',  1, '2026-08-03'),  -- second chain: B-013 -> B-014 -> B-015
    ('B-014', 'Hazelnut Biscuit',  1, '2026-08-10'),
    ('B-015', 'Chocolate Biscuit', 3, '2026-09-01')   -- nut dough into a nut-free recipe
) AS x(batch_code, recipe_name, version_number, production_date)
JOIN recipe r          ON r.recipe_name = x.recipe_name
JOIN recipe_version rv ON rv.recipe_id = r.recipe_id AND rv.version_number = x.version_number
ORDER BY x.batch_code;   -- ids follow batch codes: B-001 = 1 ... B-015 = 15


-- Lot usage. Lot ids follow the M1 insert order:
-- flour 1,2 (Alpha), 3 (Beta, same code FL-001 as lot 1), 4 (Fresh); sugar 5-7; cocoa 8-10;
-- milk powder 11-13; hazelnuts 14-15.
-- Lot 1 is split over B-001/002/003; B-003 uses two flour lots; lot 12 is never used;
-- lot 11 is used up exactly; hazelnuts are sometimes given in g.
INSERT INTO batch_lot_usage (production_batch_id, lot_id, quantity_used, unit)
SELECT b.production_batch_id, x.lot_id, x.quantity_used, x.unit
FROM (VALUES
    ('B-001',  1, 50.000, 'kg'), ('B-001',  5, 20.000, 'kg'), ('B-001', 14, 5000.000, 'g'),
    ('B-002',  1, 50.000, 'kg'), ('B-002',  5, 20.000, 'kg'), ('B-002', 11, 15.000, 'kg'),
    ('B-003',  1, 30.000, 'kg'), ('B-003',  3, 20.000, 'kg'), ('B-003',  5, 20.000, 'kg'), ('B-003', 11, 15.000, 'kg'),
    ('B-004',  2, 50.000, 'kg'), ('B-004',  5, 20.000, 'kg'), ('B-004',  8, 20.000, 'kg'), ('B-004', 11, 10.000, 'kg'),
    ('B-005',  4, 50.000, 'kg'), ('B-005',  6, 20.000, 'kg'), ('B-005',  8, 20.000, 'kg'), ('B-005', 11, 10.000, 'kg'),
    ('B-006',  3, 60.000, 'kg'), ('B-006',  6, 20.000, 'kg'), ('B-006',  8, 20.000, 'kg'), ('B-006', 11, 10.000, 'kg'),
    ('B-007',  4, 50.000, 'kg'), ('B-007',  7, 20.000, 'kg'), ('B-007',  9, 20.000, 'kg'), ('B-007', 11, 10.000, 'kg'), ('B-007', 15, 10.000, 'kg'),
    ('B-008',  3, 50.000, 'kg'), ('B-008',  7, 20.000, 'kg'), ('B-008',  9, 20.000, 'kg'), ('B-008', 13, 10.000, 'kg'), ('B-008', 15, 10.000, 'kg'),
    ('B-009',  2, 40.000, 'kg'), ('B-009',  7, 20.000, 'kg'), ('B-009', 13, 15.000, 'kg'),
    ('B-010',  4, 40.000, 'kg'), ('B-010',  7, 20.000, 'kg'), ('B-010', 10, 25.000, 'kg'), ('B-010', 13, 10.000, 'kg'),
    ('B-011',  2, 20.000, 'kg'), ('B-011',  7, 20.000, 'kg'), ('B-011', 10, 25.000, 'kg'), ('B-011', 13, 10.000, 'kg'),
    ('B-012',  4, 10.000, 'kg'), ('B-012',  7, 20.000, 'kg'), ('B-012', 13, 15.000, 'kg'),
    ('B-013',  3, 30.000, 'kg'), ('B-013',  6, 20.000, 'kg'), ('B-013', 15, 4000.000, 'g'),
    ('B-014',  3, 30.000, 'kg'), ('B-014',  6, 20.000, 'kg'), ('B-014', 15, 4.000, 'kg'),
    ('B-015',  3, 50.000, 'kg'), ('B-015',  6, 20.000, 'kg'), ('B-015', 10, 25.000, 'kg'), ('B-015', 13, 10.000, 'kg')
) AS x(batch_code, lot_id, quantity_used, unit)
JOIN production_batch b ON b.batch_code = x.batch_code;


-- Rework (kg of leftover dough). Rework date = production date of the target batch.
-- B-007 goes into two later batches; chains B-001 -> B-002 -> B-003 and B-013 -> B-014 -> B-015.
INSERT INTO batch_rework (source_batch_id, target_batch_id, rework_quantity, rework_date)
SELECT s.production_batch_id, t.production_batch_id, x.qty, t.production_date
FROM (VALUES
    ('B-001', 'B-002', 8.000),
    ('B-002', 'B-003', 5.000),
    ('B-007', 'B-008', 6.000),
    ('B-007', 'B-009', 4.000),
    ('B-013', 'B-014', 3.000),
    ('B-014', 'B-015', 2.000)
) AS x(src, tgt, qty)
JOIN production_batch s ON s.batch_code = x.src
JOIN production_batch t ON t.batch_code = x.tgt;


-- Packs: 200 g packs, 12 months best-before. B-006 (waste) gets none.
INSERT INTO pack (production_batch_id, pack_code, pack_weight_g, best_before_date)
SELECT b.production_batch_id,
       'P-' || b.batch_code || '-' || LPAD(n::text, 2, '0'),
       200,
       b.production_date + INTERVAL '12 months'
FROM (VALUES
    ('B-001', 4), ('B-002', 4), ('B-003', 3), ('B-004', 4), ('B-005', 3),
    ('B-007', 4), ('B-008', 3), ('B-009', 3), ('B-010', 3), ('B-011', 3),
    ('B-012', 3), ('B-013', 3), ('B-014', 3), ('B-015', 3)
) AS c(batch_code, packs)
JOIN production_batch b ON b.batch_code = c.batch_code
CROSS JOIN LATERAL generate_series(1, c.packs) AS n
ORDER BY b.batch_code, n;


-- =====================================
-- DISTRIBUTION (M4)
-- =====================================
BEGIN;

-- Sinai Distributors has no shipments yet.
INSERT INTO distributor (distributor_name, phone, address)
VALUES
    ('Nile Distribution',   '01101111111', 'Cairo'),
    ('Delta Trade',         '01102222222', 'Tanta'),
    ('Upper Egypt Foods',   '01103333333', 'Assiut'),
    ('Red Sea Supply',      '01104444444', 'Hurghada'),
    ('Sinai Distributors',  '01105555555', 'El Arish');

INSERT INTO shop (shop_name, address)
VALUES
    ('City Market',   'Nasr City, Cairo'),
    ('Green Grocer',  'Maadi, Cairo'),
    ('Delta Mart',    'Tanta'),
    ('Nile Corner',   'Assiut'),
    ('Sea Shop',      'Hurghada'),
    ('Family Store',  'Mansoura');

-- 15 pallets
INSERT INTO pallet (pallet_code)
SELECT 'PL-' || LPAD(n::text, 2, '0') FROM generate_series(1, 15) AS n ORDER BY n;

-- 15 shipments. City Market is served by two distributors; two shipments have no known shop.
INSERT INTO shipment (shipment_code, distributor_id, shop_id, ship_date)
SELECT x.code, d.distributor_id, s.shop_id, x.ship_date::date
FROM (VALUES
    ('SH-001', 'Nile Distribution', 'City Market',  '2026-02-04'),
    ('SH-002', 'Delta Trade',       'Delta Mart',   '2026-02-06'),
    ('SH-003', 'Nile Distribution', 'Green Grocer', '2026-02-08'),
    ('SH-004', 'Upper Egypt Foods', 'Nile Corner',  '2026-02-12'),
    ('SH-005', 'Delta Trade',       'Family Store', '2026-02-14'),
    ('SH-006', 'Red Sea Supply',    'Sea Shop',     '2026-03-15'),
    ('SH-007', 'Nile Distribution', 'City Market',  '2026-04-05'),
    ('SH-008', 'Delta Trade',       'City Market',  '2026-04-09'),
    ('SH-009', 'Upper Egypt Foods', NULL,           '2026-04-18'),
    ('SH-010', 'Red Sea Supply',    'Sea Shop',     '2026-04-24'),
    ('SH-011', 'Nile Distribution', 'Green Grocer', '2026-07-09'),
    ('SH-012', 'Delta Trade',       'Delta Mart',   '2026-07-18'),
    ('SH-013', 'Upper Egypt Foods', 'Nile Corner',  '2026-07-23'),
    ('SH-014', 'Delta Trade',       NULL,           '2026-08-06'),
    ('SH-015', 'Nile Distribution', 'City Market',  '2026-08-13')
) AS x(code, distributor_name, shop_name, ship_date)
JOIN distributor d ON d.distributor_name = x.distributor_name
LEFT JOIN shop s   ON s.shop_name = x.shop_name
ORDER BY x.code;

-- PL-03 and PL-04 travel together in SH-004; PL-04 and PL-07 are split over two shipments.
-- PL-15 is still in the warehouse.
INSERT INTO shipment_pallet (shipment_id, pallet_id)
SELECT s.shipment_id, p.pallet_id
FROM (VALUES
    ('SH-001','PL-01'), ('SH-002','PL-02'), ('SH-003','PL-04'), ('SH-004','PL-03'),
    ('SH-004','PL-04'), ('SH-005','PL-05'), ('SH-006','PL-06'), ('SH-007','PL-07'),
    ('SH-008','PL-07'), ('SH-009','PL-08'), ('SH-010','PL-09'), ('SH-011','PL-10'),
    ('SH-012','PL-11'), ('SH-013','PL-12'), ('SH-014','PL-13'), ('SH-015','PL-14')
) AS x(shipment_code, pallet_code)
JOIN shipment s ON s.shipment_code = x.shipment_code
JOIN pallet p   ON p.pallet_code = x.pallet_code;

-- Packs on pallets. PL-02 and PL-13 mix two batches.
-- P-B-012-03 was moved from PL-12 to PL-13 before PL-12 was shipped.
INSERT INTO pallet_pack (pallet_id, pack_id, packed_date, removed_date, shipment_id)
SELECT pl.pallet_id, pk.pack_id, x.packed::date, x.removed::date, s.shipment_id
FROM (VALUES
    ('PL-01','P-B-001-01','2026-02-02',NULL,'SH-001'),
    ('PL-01','P-B-001-02','2026-02-02',NULL,'SH-001'),
    ('PL-01','P-B-001-03','2026-02-02',NULL,'SH-001'),
    ('PL-02','P-B-001-04','2026-02-03',NULL,'SH-002'),
    ('PL-02','P-B-002-01','2026-02-03',NULL,'SH-002'),
    ('PL-02','P-B-002-02','2026-02-03',NULL,'SH-002'),
    ('PL-03','P-B-002-03','2026-02-03',NULL,'SH-004'),
    ('PL-03','P-B-002-04','2026-02-03',NULL,'SH-004'),
    ('PL-04','P-B-003-01','2026-02-05',NULL,'SH-003'),
    ('PL-04','P-B-003-02','2026-02-05',NULL,'SH-003'),
    ('PL-04','P-B-003-03','2026-02-05',NULL,'SH-004'),
    ('PL-05','P-B-004-01','2026-02-10',NULL,'SH-005'),
    ('PL-05','P-B-004-02','2026-02-10',NULL,'SH-005'),
    ('PL-05','P-B-004-03','2026-02-10',NULL,'SH-005'),
    ('PL-05','P-B-004-04','2026-02-10',NULL,'SH-005'),
    ('PL-06','P-B-005-01','2026-03-10',NULL,'SH-006'),
    ('PL-06','P-B-005-02','2026-03-10',NULL,'SH-006'),
    ('PL-06','P-B-005-03','2026-03-10',NULL,'SH-006'),
    ('PL-07','P-B-007-01','2026-04-02',NULL,'SH-007'),
    ('PL-07','P-B-007-02','2026-04-02',NULL,'SH-007'),
    ('PL-07','P-B-007-03','2026-04-02',NULL,'SH-008'),
    ('PL-07','P-B-007-04','2026-04-02',NULL,'SH-008'),
    ('PL-08','P-B-008-01','2026-04-15',NULL,'SH-009'),
    ('PL-08','P-B-008-02','2026-04-15',NULL,'SH-009'),
    ('PL-08','P-B-008-03','2026-04-15',NULL,'SH-009'),
    ('PL-09','P-B-009-01','2026-04-20',NULL,'SH-010'),
    ('PL-09','P-B-009-02','2026-04-20',NULL,'SH-010'),
    ('PL-09','P-B-009-03','2026-04-20',NULL,'SH-010'),
    ('PL-10','P-B-010-01','2026-07-06',NULL,'SH-011'),
    ('PL-10','P-B-010-02','2026-07-06',NULL,'SH-011'),
    ('PL-10','P-B-010-03','2026-07-06',NULL,'SH-011'),
    ('PL-11','P-B-011-01','2026-07-15',NULL,'SH-012'),
    ('PL-11','P-B-011-02','2026-07-15',NULL,'SH-012'),
    ('PL-11','P-B-011-03','2026-07-15',NULL,'SH-012'),
    ('PL-12','P-B-012-01','2026-07-20',NULL,'SH-013'),
    ('PL-12','P-B-012-02','2026-07-20',NULL,'SH-013'),
    ('PL-12','P-B-012-03','2026-07-20','2026-07-22',NULL),
    ('PL-13','P-B-012-03','2026-07-22',NULL,'SH-014'),
    ('PL-13','P-B-013-01','2026-08-03',NULL,'SH-014'),
    ('PL-13','P-B-013-02','2026-08-03',NULL,'SH-014'),
    ('PL-13','P-B-013-03','2026-08-03',NULL,'SH-014'),
    ('PL-14','P-B-014-01','2026-08-10',NULL,'SH-015'),
    ('PL-14','P-B-014-02','2026-08-10',NULL,'SH-015'),
    ('PL-14','P-B-014-03','2026-08-10',NULL,'SH-015'),
    ('PL-15','P-B-015-01','2026-09-01',NULL,NULL),
    ('PL-15','P-B-015-02','2026-09-01',NULL,NULL),
    ('PL-15','P-B-015-03','2026-09-01',NULL,NULL)
) AS x(pallet_code, pack_code, packed, removed, shipment_code)
JOIN pallet pl       ON pl.pallet_code = x.pallet_code
JOIN pack pk         ON pk.pack_code = x.pack_code
LEFT JOIN shipment s ON s.shipment_code = x.shipment_code;

COMMIT;


-- =====================================================================
-- RECALL AND QUARANTINE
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


