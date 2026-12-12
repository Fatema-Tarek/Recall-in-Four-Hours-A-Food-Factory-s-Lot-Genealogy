
-- QUERY 1: Display all ingredient lots with suppliers

SELECT
    l.lot_id,
    s.supplier_name,
    i.ingredient_name,
    l.supplier_lot_code,
    l.manufacturing_date,
    l.expiry_date
FROM ingredient_lot l
JOIN supplier s
    ON l.supplier_id = s.supplier_id
JOIN ingredient i
    ON l.ingredient_id = i.ingredient_id
ORDER BY l.lot_id;


-- QUERY 2: Total received quantity per lot

SELECT
    l.lot_id,
    l.supplier_lot_code,
    SUM(r.received_quantity) AS total_received_quantity
FROM ingredient_lot l
JOIN lot_receipt r
    ON l.lot_id = r.lot_id
GROUP BY
    l.lot_id,
    l.supplier_lot_code
ORDER BY l.lot_id;



-- QUERY 3: Lots received in multiple deliveries

SELECT
    lot_id,
    COUNT(receipt_id) AS number_of_receipts,
    SUM(received_quantity) AS total_received
FROM lot_receipt
GROUP BY lot_id
HAVING COUNT(receipt_id) > 1
ORDER BY lot_id;


-- QUERY 4: Lots expiring within the next 90 days

SELECT
    lot_id,
    supplier_lot_code,
    expiry_date
FROM ingredient_lot
WHERE expiry_date BETWEEN CURRENT_DATE
                      AND CURRENT_DATE + INTERVAL '90 days'
ORDER BY expiry_date;


-- QUERY 5: Total received quantity per ingredient

SELECT
    i.ingredient_name,
    SUM(r.received_quantity) AS total_received
FROM ingredient i
JOIN ingredient_lot l
    ON i.ingredient_id = l.ingredient_id
JOIN lot_receipt r
    ON l.lot_id = r.lot_id
GROUP BY
    i.ingredient_id,
    i.ingredient_name
ORDER BY total_received DESC;



-- =====================================================
-- Q3 (project query 3, recipes and allergens):
-- Recipes that use a given allergen, per version
-- Change 'Nuts' to test another allergen.
-- DISTINCT is needed: Chocolate Biscuit has two ingredients
-- containing Milk (Cocoa Powder, Milk Powder), which would
-- otherwise repeat the same version twice.
-- =====================================================

SELECT DISTINCT
    r.recipe_name,
    rv.version_number,
    a.allergen_name
FROM recipe r
JOIN recipe_version rv
    ON r.recipe_id = rv.recipe_id
JOIN recipe_ingredient ri
    ON rv.version_id = ri.version_id
JOIN ingredient_allergen ia
    ON ri.ingredient_id = ia.ingredient_id
JOIN allergen a
    ON ia.allergen_id = a.allergen_id
WHERE a.allergen_name = 'Nuts'
ORDER BY r.recipe_name, rv.version_number;
