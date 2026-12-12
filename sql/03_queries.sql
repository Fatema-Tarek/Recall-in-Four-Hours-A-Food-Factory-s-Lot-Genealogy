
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

