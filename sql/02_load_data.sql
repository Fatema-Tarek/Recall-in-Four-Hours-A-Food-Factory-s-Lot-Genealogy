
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
