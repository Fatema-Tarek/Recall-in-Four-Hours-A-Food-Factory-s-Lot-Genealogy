-- 01_schema.sql : DDL for all modules. Create order matters (FK dependencies).
-- Order: M1 + M2 first, then M3, then M4 + M5.

-- ===== M1: Suppliers and ingredient lots =====
-- TODO supplier, ingredient, ingredient_lot

-- ===== M2: Recipes and allergens =====
-- TODO allergen, recipe, recipe_version, recipe_ingredient, ingredient_allergen

-- ===== M3: Production =====
-- TODO production_batch, batch_lot_usage, batch_rework, pack

-- ===== M4: Distribution =====
-- TODO distributor, pallet, pallet_pack, shipment, shipment_pallet

-- ===== M5: Recall and quarantine =====
-- TODO recall_event, quarantine_action
