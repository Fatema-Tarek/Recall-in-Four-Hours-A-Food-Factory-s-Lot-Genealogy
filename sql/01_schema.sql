-- =====================================================================
-- 01_schema.sql  -  Recall in Four Hours: Food Factory Lot Genealogy
-- The complete core schema (PostgreSQL 14+), in 3NF.
-- Run on an empty database:  psql -d <db> -f sql/01_schema.sql
--
-- Areas:
--   1. Suppliers and lots      supplier, ingredient, ingredient_lot, lot_receipt
--   2. Recipes and allergens   recipe, recipe_version, recipe_ingredient,
--                              allergen, ingredient_allergen
--   3. Production              production_batch, batch_lot_usage, batch_rework, pack
--   4. Distribution            pallet, pallet_pack, distributor, shop,
--                              shipment, shipment_pallet
--   5. Recall and quarantine   recall_event, quarantine_action, recall_notice
-- =====================================================================


CREATE TABLE supplier (
    supplier_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supplier_name VARCHAR(100) NOT NULL,
    phone VARCHAR(30),
    email VARCHAR(254),
    address TEXT
);


CREATE TABLE ingredient (
    ingredient_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ingredient_name VARCHAR(100) NOT NULL UNIQUE,
    unit_of_measure VARCHAR(20) NOT NULL
);



-- Table 3: INGREDIENT_LOT

CREATE TABLE ingredient_lot (
    lot_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supplier_id INTEGER NOT NULL,
    ingredient_id INTEGER NOT NULL,
    supplier_lot_code VARCHAR(100) NOT NULL,
    manufacturing_date DATE NOT NULL,
    expiry_date DATE NOT NULL,

    CONSTRAINT fk_lot_supplier
        FOREIGN KEY (supplier_id)
        REFERENCES supplier(supplier_id),

    CONSTRAINT fk_lot_ingredient
        FOREIGN KEY (ingredient_id)
        REFERENCES ingredient(ingredient_id),

    CONSTRAINT chk_lot_dates
		CHECK (
    		expiry_date >= manufacturing_date
		)
);


-- Table 4: LOT_RECEIPT

CREATE TABLE lot_receipt (
    receipt_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    lot_id INTEGER NOT NULL,
    receipt_date DATE NOT NULL,
    received_quantity DECIMAL(12, 3) NOT NULL,

    CONSTRAINT fk_receipt_lot
        FOREIGN KEY (lot_id)
        REFERENCES ingredient_lot(lot_id),

    CONSTRAINT chk_received_quantity
        CHECK (received_quantity > 0)
);


-- Rule (interview Q4): every ingredient lot must have at least one receipt.
-- A foreign key cannot force this, because the lot is inserted before its first
-- receipt. So the check is deferred to COMMIT: insert the lot and its receipt(s)
-- in one transaction (BEGIN; ...; COMMIT;). A second trigger stops anyone from
-- deleting (or moving away) the last receipt of a lot.

CREATE FUNCTION check_lot_has_receipt() RETURNS trigger AS $$
DECLARE
    v_lot INTEGER;
BEGIN
    IF TG_TABLE_NAME = 'ingredient_lot' THEN
        v_lot := NEW.lot_id;
    ELSE
        v_lot := OLD.lot_id;
    END IF;

    IF EXISTS (SELECT 1 FROM ingredient_lot WHERE lot_id = v_lot)
       AND NOT EXISTS (SELECT 1 FROM lot_receipt WHERE lot_id = v_lot) THEN
        RAISE EXCEPTION 'Ingredient lot % must have at least one receipt', v_lot;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE CONSTRAINT TRIGGER trg_lot_has_receipt
    AFTER INSERT ON ingredient_lot
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION check_lot_has_receipt();

CREATE CONSTRAINT TRIGGER trg_lot_last_receipt
    AFTER DELETE OR UPDATE OF lot_id ON lot_receipt
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION check_lot_has_receipt();


-- =====================================================
-- MODULE: RECIPES AND ALLERGENS
-- (references ingredient, which is owned by M1)
-- =====================================================

-- btree_gist lets the exclusion constraint below mix = and && (no overlapping versions)
CREATE EXTENSION IF NOT EXISTS btree_gist;


-- Table 5: RECIPE

CREATE TABLE recipe (
    recipe_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    recipe_name VARCHAR(100) NOT NULL UNIQUE,
    description TEXT
);


-- Table 6: RECIPE_VERSION

CREATE TABLE recipe_version (
    version_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    recipe_id INTEGER NOT NULL,
    version_number INTEGER NOT NULL,
    effective_from DATE NOT NULL,
    effective_to DATE,

    CONSTRAINT fk_version_recipe
        FOREIGN KEY (recipe_id)
        REFERENCES recipe(recipe_id)
        ON DELETE RESTRICT,

    CONSTRAINT uq_recipe_version_number
        UNIQUE (recipe_id, version_number),

    CONSTRAINT chk_version_number
        CHECK (version_number > 0),

    CONSTRAINT chk_version_dates
        CHECK (effective_to IS NULL OR effective_to >= effective_from),

    -- versions of the same recipe must not overlap in time (NULL end = open-ended)
    CONSTRAINT ex_version_no_overlap
        EXCLUDE USING gist (
            recipe_id WITH =,
            daterange(effective_from, effective_to, '[]') WITH &&
        )
);


-- Table 7: ALLERGEN

CREATE TABLE allergen (
    allergen_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    allergen_name VARCHAR(50) NOT NULL UNIQUE
);


-- Table 8: RECIPE_INGREDIENT (junction: recipe_version <-> ingredient)

CREATE TABLE recipe_ingredient (
    version_id INTEGER NOT NULL,
    ingredient_id INTEGER NOT NULL,
    quantity DECIMAL(10, 3) NOT NULL,
    unit VARCHAR(20) NOT NULL,

    CONSTRAINT pk_recipe_ingredient
        PRIMARY KEY (version_id, ingredient_id),

    CONSTRAINT fk_recipe_ingredient_version
        FOREIGN KEY (version_id)
        REFERENCES recipe_version(version_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_recipe_ingredient_ingredient
        FOREIGN KEY (ingredient_id)
        REFERENCES ingredient(ingredient_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_recipe_ingredient_quantity
        CHECK (quantity > 0),

    CONSTRAINT chk_recipe_ingredient_unit
        CHECK (unit IN ('kg', 'g'))
);


-- Table 9: INGREDIENT_ALLERGEN (junction: ingredient <-> allergen)

CREATE TABLE ingredient_allergen (
    ingredient_id INTEGER NOT NULL,
    allergen_id INTEGER NOT NULL,

    CONSTRAINT pk_ingredient_allergen
        PRIMARY KEY (ingredient_id, allergen_id),

    CONSTRAINT fk_ingredient_allergen_ingredient
        FOREIGN KEY (ingredient_id)
        REFERENCES ingredient(ingredient_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_ingredient_allergen_allergen
        FOREIGN KEY (allergen_id)
        REFERENCES allergen(allergen_id)
        ON DELETE RESTRICT
);


-- Rule: every recipe version must have at least one ingredient line.
-- Checked at COMMIT (deferred), so a version and its lines can be inserted
-- in the same transaction (BEGIN; ...; COMMIT;).

CREATE FUNCTION check_version_has_ingredient() RETURNS trigger AS $$
DECLARE
    v_id INTEGER;
BEGIN
    IF TG_TABLE_NAME = 'recipe_version' THEN
        v_id := NEW.version_id;
    ELSE
        v_id := OLD.version_id;
    END IF;

    IF EXISTS (SELECT 1 FROM recipe_version WHERE version_id = v_id)
       AND NOT EXISTS (SELECT 1 FROM recipe_ingredient WHERE version_id = v_id) THEN
        RAISE EXCEPTION 'Recipe version % must have at least one ingredient', v_id;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE CONSTRAINT TRIGGER trg_version_has_ingredient
    AFTER INSERT ON recipe_version
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION check_version_has_ingredient();

CREATE CONSTRAINT TRIGGER trg_ingredient_line_delete
    AFTER DELETE ON recipe_ingredient
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION check_version_has_ingredient();

-- Table: PRODUCTION_BATCH (one batch = one recipe version on one day)

CREATE TABLE production_batch (
    production_batch_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    batch_code VARCHAR(30) NOT NULL UNIQUE,
    version_id INTEGER NOT NULL,
    production_date DATE NOT NULL,

    CONSTRAINT fk_batch_version
        FOREIGN KEY (version_id)
        REFERENCES recipe_version(version_id)
        ON DELETE RESTRICT
);

-- Rule: the production date must fall inside the recipe version's validity period.
CREATE FUNCTION check_batch_date_in_version() RETURNS trigger AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM recipe_version rv
        WHERE rv.version_id = NEW.version_id
          AND NEW.production_date >= rv.effective_from
          AND (rv.effective_to IS NULL OR NEW.production_date <= rv.effective_to)
    ) THEN
        RAISE EXCEPTION 'Batch % on % is outside the validity period of recipe version %',
            NEW.batch_code, NEW.production_date, NEW.version_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_batch_date_in_version
    BEFORE INSERT OR UPDATE ON production_batch
    FOR EACH ROW EXECUTE FUNCTION check_batch_date_in_version();


-- Table: BATCH_LOT_USAGE (junction: production_batch <-> ingredient_lot, carries the quantity)

CREATE TABLE batch_lot_usage (
    production_batch_id INTEGER NOT NULL,
    lot_id INTEGER NOT NULL,
    quantity_used DECIMAL(12, 3) NOT NULL,
    unit VARCHAR(20) NOT NULL DEFAULT 'kg',

    CONSTRAINT pk_batch_lot_usage
        PRIMARY KEY (production_batch_id, lot_id),

    CONSTRAINT fk_usage_batch
        FOREIGN KEY (production_batch_id)
        REFERENCES production_batch(production_batch_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_usage_lot
        FOREIGN KEY (lot_id)
        REFERENCES ingredient_lot(lot_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_usage_quantity CHECK (quantity_used > 0),
    CONSTRAINT chk_usage_unit CHECK (unit IN ('kg', 'g'))
);

-- Rules on every usage line:
--  1. the lot's ingredient must be an ingredient of the batch's recipe version
--  2. the lot must be received and not expired on the production date
--  3. total consumed from the lot must not exceed what was received up to that date
CREATE FUNCTION check_batch_lot_usage() RETURNS trigger AS $$
DECLARE
    v_date      DATE;
    v_version   INTEGER;
    v_ingredient INTEGER;
    v_expiry    DATE;
    v_received  DECIMAL;
    v_used      DECIMAL;
    v_new_kg    DECIMAL;
BEGIN
    SELECT production_date, version_id INTO v_date, v_version
    FROM production_batch WHERE production_batch_id = NEW.production_batch_id;

    SELECT ingredient_id, expiry_date INTO v_ingredient, v_expiry
    FROM ingredient_lot WHERE lot_id = NEW.lot_id;

    IF NOT EXISTS (SELECT 1 FROM recipe_ingredient
                   WHERE version_id = v_version AND ingredient_id = v_ingredient) THEN
        RAISE EXCEPTION 'Lot % is not an ingredient of the recipe version of batch %',
            NEW.lot_id, NEW.production_batch_id;
    END IF;

    IF v_date > v_expiry THEN
        RAISE EXCEPTION 'Lot % was expired (%) on the production date %', NEW.lot_id, v_expiry, v_date;
    END IF;

    SELECT COALESCE(SUM(received_quantity), 0) INTO v_received
    FROM lot_receipt WHERE lot_id = NEW.lot_id AND receipt_date <= v_date;

    -- everything already used from this lot by other usage lines, converted to kg
    SELECT COALESCE(SUM(CASE u.unit WHEN 'g' THEN u.quantity_used / 1000 ELSE u.quantity_used END), 0)
    INTO v_used
    FROM batch_lot_usage u
    WHERE u.lot_id = NEW.lot_id
      AND NOT (u.production_batch_id = NEW.production_batch_id);

    v_new_kg := CASE NEW.unit WHEN 'g' THEN NEW.quantity_used / 1000 ELSE NEW.quantity_used END;

    IF v_used + v_new_kg > v_received THEN
        RAISE EXCEPTION 'Lot %: usage would exceed the quantity received by %', NEW.lot_id, v_date;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_batch_lot_usage
    BEFORE INSERT OR UPDATE ON batch_lot_usage
    FOR EACH ROW EXECUTE FUNCTION check_batch_lot_usage();


-- Table: BATCH_REWORK (leftover dough of source batch goes into target batch)

CREATE TABLE batch_rework (
    source_batch_id INTEGER NOT NULL,
    target_batch_id INTEGER NOT NULL,
    rework_quantity DECIMAL(12, 3) NOT NULL,
    rework_date DATE NOT NULL,

    CONSTRAINT pk_batch_rework
        PRIMARY KEY (source_batch_id, target_batch_id),

    CONSTRAINT fk_rework_source
        FOREIGN KEY (source_batch_id)
        REFERENCES production_batch(production_batch_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_rework_target
        FOREIGN KEY (target_batch_id)
        REFERENCES production_batch(production_batch_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_rework_quantity CHECK (rework_quantity > 0),
    CONSTRAINT chk_rework_not_self CHECK (source_batch_id <> target_batch_id)
);

-- Rule: dough can only move forward in time, and the links may never form a cycle.
-- The date rule alone stops most cycles, but two batches produced on the same day
-- could be linked both ways (A -> B and B -> A). The recursive traces still
-- terminate (they use UNION, not UNION ALL), but the data would be wrong, so the
-- trigger also looks for a path that already leads from the new target back to
-- the new source. Self-rework is refused earlier by chk_rework_not_self.
CREATE FUNCTION check_rework_dates() RETURNS trigger AS $$
DECLARE
    s_date DATE;
    t_date DATE;
    v_skip_source INTEGER;   -- on UPDATE: the row being changed, so it does not block itself
    v_skip_target INTEGER;
    v_cycle BOOLEAN;
BEGIN
    SELECT production_date INTO s_date FROM production_batch WHERE production_batch_id = NEW.source_batch_id;
    SELECT production_date INTO t_date FROM production_batch WHERE production_batch_id = NEW.target_batch_id;
    IF NOT (s_date <= NEW.rework_date AND NEW.rework_date <= t_date) THEN
        RAISE EXCEPTION 'Rework date % must be between source batch date % and target batch date %',
            NEW.rework_date, s_date, t_date;
    END IF;

    IF NEW.source_batch_id <> NEW.target_batch_id THEN
        IF TG_OP = 'UPDATE' THEN
            v_skip_source := OLD.source_batch_id;
            v_skip_target := OLD.target_batch_id;
        END IF;

        -- everything the new target batch can already reach through rework
        WITH RECURSIVE reachable(batch_id) AS (
            SELECT NEW.target_batch_id
            UNION
            SELECT r.target_batch_id
            FROM reachable rc
            JOIN batch_rework r ON r.source_batch_id = rc.batch_id
            WHERE v_skip_source IS NULL
               OR NOT (r.source_batch_id = v_skip_source AND r.target_batch_id = v_skip_target)
        )
        SELECT EXISTS (SELECT 1 FROM reachable WHERE batch_id = NEW.source_batch_id)
        INTO v_cycle;

        IF v_cycle THEN
            RAISE EXCEPTION 'Rework % -> % is refused: batch % can already reach batch % through rework',
                NEW.source_batch_id, NEW.target_batch_id, NEW.target_batch_id, NEW.source_batch_id;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_rework_dates
    BEFORE INSERT OR UPDATE ON batch_rework
    FOR EACH ROW EXECUTE FUNCTION check_rework_dates();


-- Table: PACK (each pack comes from exactly one batch)

CREATE TABLE pack (
    pack_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    production_batch_id INTEGER NOT NULL,
    pack_code VARCHAR(40) NOT NULL UNIQUE,
    pack_weight_g INTEGER NOT NULL,
    best_before_date DATE NOT NULL,

    CONSTRAINT fk_pack_batch
        FOREIGN KEY (production_batch_id)
        REFERENCES production_batch(production_batch_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_pack_weight CHECK (pack_weight_g > 0)
);


-- =====================================================
-- MODULE: DISTRIBUTION (M4)
-- (references pack, which is owned by M3)
-- =====================================================

CREATE TABLE distributor (
    distributor_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    distributor_name VARCHAR(100) NOT NULL UNIQUE,
    phone VARCHAR(30) NOT NULL,        -- needed to reach them during a recall
    address TEXT
);

-- A shop may be served by several distributors (interview Q10),
-- so the shop has no distributor_id; the link is made by each shipment.
CREATE TABLE shop (
    shop_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shop_name VARCHAR(100) NOT NULL,
    address TEXT NOT NULL,
    CONSTRAINT uq_shop UNIQUE (shop_name, address)
);

CREATE TABLE pallet (
    pallet_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    pallet_code VARCHAR(30) NOT NULL UNIQUE
);

CREATE TABLE shipment (
    shipment_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shipment_code VARCHAR(30) NOT NULL UNIQUE,
    distributor_id INTEGER NOT NULL REFERENCES distributor(distributor_id) ON DELETE RESTRICT,
    shop_id INTEGER REFERENCES shop(shop_id) ON DELETE RESTRICT,  -- NULL = shop not known
    ship_date DATE NOT NULL
);

CREATE TABLE shipment_pallet (
    shipment_id INTEGER NOT NULL REFERENCES shipment(shipment_id) ON DELETE RESTRICT,
    pallet_id INTEGER NOT NULL REFERENCES pallet(pallet_id) ON DELETE RESTRICT,
    CONSTRAINT pk_shipment_pallet PRIMARY KEY (shipment_id, pallet_id)
);

-- History of which pack was on which pallet.
-- removed_date: the pack was moved off this pallet (re-palletizing).
-- shipment_id : the shipment this pack left on (NULL = not shipped from this pallet);
--               this is what lets one pallet be split across shipments.
CREATE TABLE pallet_pack (
    pallet_id INTEGER NOT NULL REFERENCES pallet(pallet_id) ON DELETE RESTRICT,
    pack_id INTEGER NOT NULL REFERENCES pack(pack_id) ON DELETE RESTRICT,
    packed_date DATE NOT NULL,
    removed_date DATE,
    shipment_id INTEGER,
    CONSTRAINT pk_pallet_pack PRIMARY KEY (pallet_id, pack_id),
    CONSTRAINT fk_pallet_pack_shipment FOREIGN KEY (shipment_id, pallet_id)
        REFERENCES shipment_pallet(shipment_id, pallet_id) ON DELETE RESTRICT,
    CONSTRAINT chk_removed_date CHECK (removed_date IS NULL OR removed_date >= packed_date),
    CONSTRAINT chk_removed_not_shipped CHECK (removed_date IS NULL OR shipment_id IS NULL)
);

-- A pack is on at most one pallet at a time (so it can also be shipped only once).
CREATE UNIQUE INDEX uq_pack_current_pallet ON pallet_pack (pack_id) WHERE removed_date IS NULL;

-- Rule: production date <= packed_date <= ship date.
CREATE FUNCTION check_pallet_pack_dates() RETURNS trigger AS $$
DECLARE
    v_produced DATE;
    v_shipped  DATE;
BEGIN
    SELECT b.production_date INTO v_produced
    FROM pack p JOIN production_batch b ON b.production_batch_id = p.production_batch_id
    WHERE p.pack_id = NEW.pack_id;

    IF NEW.packed_date < v_produced THEN
        RAISE EXCEPTION 'Pack % cannot be palletized before it was produced (%)', NEW.pack_id, v_produced;
    END IF;

    IF NEW.shipment_id IS NOT NULL THEN
        SELECT ship_date INTO v_shipped FROM shipment WHERE shipment_id = NEW.shipment_id;
        IF v_shipped < NEW.packed_date THEN
            RAISE EXCEPTION 'Pack % cannot be shipped (%) before it was palletized', NEW.pack_id, v_shipped;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_pallet_pack_dates
    BEFORE INSERT OR UPDATE ON pallet_pack
    FOR EACH ROW EXECUTE FUNCTION check_pallet_pack_dates();


-- =====================================================================
-- 5. RECALL AND QUARANTINE (dates of every action are kept)
-- =====================================================================

-- Table: RECALL_EVENT (one recall of one contaminated supplier lot)
-- status follows the State pattern: OPENED -> TRACED -> NOTIFIED -> CLOSED

CREATE TABLE recall_event (
    recall_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    lot_id INTEGER NOT NULL,
    reason TEXT NOT NULL,
    opened_date DATE NOT NULL,
    closed_date DATE,
    status VARCHAR(10) NOT NULL DEFAULT 'OPENED',

    CONSTRAINT fk_recall_lot
        FOREIGN KEY (lot_id)
        REFERENCES ingredient_lot(lot_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_recall_status
        CHECK (status IN ('OPENED', 'TRACED', 'NOTIFIED', 'CLOSED')),

    -- a recall has a closing date exactly when it is CLOSED
    CONSTRAINT chk_recall_closed
        CHECK ((status = 'CLOSED') = (closed_date IS NOT NULL)),

    CONSTRAINT chk_recall_dates
        CHECK (closed_date IS NULL OR closed_date >= opened_date)
);


-- Table: QUARANTINE_ACTION (a lot, batch, pack or pallet is held, later maybe released)
-- Exactly one of the four target columns is filled (interview Q11).

CREATE TABLE quarantine_action (
    quarantine_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    recall_id INTEGER,                      -- NULL = quarantine without a recall
    lot_id INTEGER,
    production_batch_id INTEGER,
    pack_id INTEGER,
    pallet_id INTEGER,
    reason TEXT NOT NULL,
    placed_date DATE NOT NULL,
    released_date DATE,                     -- NULL = still held

    CONSTRAINT fk_quarantine_recall
        FOREIGN KEY (recall_id) REFERENCES recall_event(recall_id) ON DELETE RESTRICT,
    CONSTRAINT fk_quarantine_lot
        FOREIGN KEY (lot_id) REFERENCES ingredient_lot(lot_id) ON DELETE RESTRICT,
    CONSTRAINT fk_quarantine_batch
        FOREIGN KEY (production_batch_id) REFERENCES production_batch(production_batch_id) ON DELETE RESTRICT,
    CONSTRAINT fk_quarantine_pack
        FOREIGN KEY (pack_id) REFERENCES pack(pack_id) ON DELETE RESTRICT,
    CONSTRAINT fk_quarantine_pallet
        FOREIGN KEY (pallet_id) REFERENCES pallet(pallet_id) ON DELETE RESTRICT,

    CONSTRAINT chk_quarantine_one_target
        CHECK (num_nonnulls(lot_id, production_batch_id, pack_id, pallet_id) = 1),

    CONSTRAINT chk_quarantine_dates
        CHECK (released_date IS NULL OR released_date >= placed_date)
);


-- Table: RECALL_NOTICE (which distributor was told, by which channel, and when)
-- The row is saved as PENDING before anything is sent, so a provider outage
-- never loses the fact that a distributor still has to be told.

CREATE TABLE recall_notice (
    notice_id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    recall_id INTEGER NOT NULL,
    distributor_id INTEGER NOT NULL,
    channel VARCHAR(10) NOT NULL,
    delivery_status VARCHAR(15) NOT NULL DEFAULT 'PENDING',
    attempts SMALLINT NOT NULL DEFAULT 0,
    sent_at TIMESTAMP,
    acknowledged_at TIMESTAMP,

    CONSTRAINT fk_notice_recall
        FOREIGN KEY (recall_id) REFERENCES recall_event(recall_id) ON DELETE RESTRICT,
    CONSTRAINT fk_notice_distributor
        FOREIGN KEY (distributor_id) REFERENCES distributor(distributor_id) ON DELETE RESTRICT,

    CONSTRAINT uq_notice UNIQUE (recall_id, distributor_id, channel),

    CONSTRAINT chk_notice_channel
        CHECK (channel IN ('SMS', 'EMAIL')),
    CONSTRAINT chk_notice_status
        CHECK (delivery_status IN ('PENDING', 'SENT', 'FAILED', 'ACKNOWLEDGED')),
    CONSTRAINT chk_notice_attempts
        CHECK (attempts >= 0),
    CONSTRAINT chk_notice_sent
        CHECK ((delivery_status IN ('SENT', 'ACKNOWLEDGED')) = (sent_at IS NOT NULL)),
    CONSTRAINT chk_notice_ack
        CHECK ((delivery_status = 'ACKNOWLEDGED') = (acknowledged_at IS NOT NULL)),
    CONSTRAINT chk_notice_ack_after_sent
        CHECK (acknowledged_at IS NULL OR acknowledged_at >= sent_at)
);


-- Rule (State pattern in the database): a recall moves only one step forward.
--   OPENED -> TRACED -> NOTIFIED -> CLOSED
--   NOTIFIED needs at least one notice; CLOSED needs every notice acknowledged.
CREATE FUNCTION check_recall_status_change() RETURNS trigger AS $$
BEGIN
    IF NEW.status = OLD.status THEN
        RETURN NEW;
    END IF;

    IF NOT ((OLD.status, NEW.status) IN
            (('OPENED', 'TRACED'), ('TRACED', 'NOTIFIED'), ('NOTIFIED', 'CLOSED'))) THEN
        RAISE EXCEPTION 'Recall %: cannot go from % to %', OLD.recall_id, OLD.status, NEW.status;
    END IF;

    IF NEW.status = 'NOTIFIED'
       AND NOT EXISTS (SELECT 1 FROM recall_notice WHERE recall_id = NEW.recall_id) THEN
        RAISE EXCEPTION 'Recall %: no distributor has a notice yet', NEW.recall_id;
    END IF;

    IF NEW.status = 'CLOSED'
       AND EXISTS (SELECT 1 FROM recall_notice
                   WHERE recall_id = NEW.recall_id AND delivery_status <> 'ACKNOWLEDGED') THEN
        RAISE EXCEPTION 'Recall %: a distributor has not confirmed yet', NEW.recall_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_recall_status_change
    BEFORE UPDATE OF status ON recall_event
    FOR EACH ROW EXECUTE FUNCTION check_recall_status_change();


