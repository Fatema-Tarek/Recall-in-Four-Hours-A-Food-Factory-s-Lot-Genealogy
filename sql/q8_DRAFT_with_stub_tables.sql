-- =====================================================================
-- Q8 DRAFT (recipes and allergens): allergens per pack, through recipe version,
-- including allergens inherited from reworked dough.
--
-- STATUS: DRAFT. M3 (production_batch, batch_rework) and M4 (pack) are not
-- in the repo yet, so this file creates STUB tables with ASSUMED names
-- to test the logic. When M3/M4 agree their real names, rename them in
-- the Q8 query only, then move Q8 into 03_queries.sql and delete the stubs.
--
-- Assumed (rename if different):
--   production_batch (production_batch_id PK, version_id FK -> recipe_version)
--   batch_rework     (source_batch_id, target_batch_id)  -- source is reworked INTO target
--   pack             (pack_id PK, production_batch_id FK)
-- Run AFTER 01_schema.sql and 02_load_data.sql.
-- =====================================================================

-- ---------- STUB TABLES (delete when M3/M4 tables exist) ----------
CREATE TABLE production_batch (
    production_batch_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    version_id INTEGER NOT NULL REFERENCES recipe_version(version_id)
);
CREATE TABLE batch_rework (
    source_batch_id INTEGER NOT NULL REFERENCES production_batch(production_batch_id),
    target_batch_id INTEGER NOT NULL REFERENCES production_batch(production_batch_id),
    PRIMARY KEY (source_batch_id, target_batch_id)
);
CREATE TABLE pack (
    pack_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    production_batch_id INTEGER NOT NULL REFERENCES production_batch(production_batch_id)
);

-- ---------- STUB DATA (batch ids follow insert order 1..5) ----------
-- B1 Hazelnut Biscuit v1 (has Nuts)   -> reworked into B2
-- B2 Vanilla Biscuit v1 (no Nuts)     -> reworked into B3   (rework of rework)
-- B3 Vanilla Biscuit v1 (no Nuts)
-- B4 Chocolate Biscuit v1 (no Nuts, no rework)
-- B5 Chocolate Biscuit v2 (own Nuts)
INSERT INTO production_batch (version_id)
SELECT rv.version_id FROM recipe r JOIN recipe_version rv ON rv.recipe_id = r.recipe_id
WHERE r.recipe_name = 'Hazelnut Biscuit' AND rv.version_number = 1;
INSERT INTO production_batch (version_id)
SELECT rv.version_id FROM recipe r JOIN recipe_version rv ON rv.recipe_id = r.recipe_id
WHERE r.recipe_name = 'Vanilla Biscuit' AND rv.version_number = 1;
INSERT INTO production_batch (version_id)
SELECT rv.version_id FROM recipe r JOIN recipe_version rv ON rv.recipe_id = r.recipe_id
WHERE r.recipe_name = 'Vanilla Biscuit' AND rv.version_number = 1;
INSERT INTO production_batch (version_id)
SELECT rv.version_id FROM recipe r JOIN recipe_version rv ON rv.recipe_id = r.recipe_id
WHERE r.recipe_name = 'Chocolate Biscuit' AND rv.version_number = 1;
INSERT INTO production_batch (version_id)
SELECT rv.version_id FROM recipe r JOIN recipe_version rv ON rv.recipe_id = r.recipe_id
WHERE r.recipe_name = 'Chocolate Biscuit' AND rv.version_number = 2;

INSERT INTO batch_rework (source_batch_id, target_batch_id) VALUES (1,2), (2,3);
INSERT INTO pack (production_batch_id) VALUES (1),(2),(3),(4),(5);   -- packs 1..5, one per batch

-- ---------- Q8 ----------
WITH RECURSIVE batch_sources AS (
    -- the pack's own batch
    SELECT p.pack_id, p.production_batch_id AS batch_id, TRUE AS is_own_batch
    FROM pack p
    UNION
    -- batches whose dough was reworked into a batch already in the set
    SELECT s.pack_id, r.source_batch_id, FALSE
    FROM batch_sources s
    JOIN batch_rework r ON r.target_batch_id = s.batch_id
)
SELECT
    s.pack_id,
    a.allergen_name,
    CASE WHEN bool_or(s.is_own_batch) THEN 'own recipe'
         ELSE 'inherited via rework' END AS allergen_source
FROM batch_sources s
JOIN production_batch b      ON b.production_batch_id = s.batch_id
JOIN recipe_ingredient ri    ON ri.version_id = b.version_id
JOIN ingredient_allergen ia  ON ia.ingredient_id = ri.ingredient_id
JOIN allergen a              ON a.allergen_id = ia.allergen_id
GROUP BY s.pack_id, a.allergen_name
ORDER BY s.pack_id, a.allergen_name;
