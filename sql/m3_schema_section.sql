-- =====================================================
-- MODULE: PRODUCTION (M3)
-- Paste at the end of sql/01_schema.sql (after M1 and M2 tables).
-- Tables: production_batch, batch_lot_usage, batch_rework, pack
-- =====================================================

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

-- Rule: dough can only move forward in time (stops most rework cycles).
CREATE FUNCTION check_rework_dates() RETURNS trigger AS $$
DECLARE
    s_date DATE;
    t_date DATE;
BEGIN
    SELECT production_date INTO s_date FROM production_batch WHERE production_batch_id = NEW.source_batch_id;
    SELECT production_date INTO t_date FROM production_batch WHERE production_batch_id = NEW.target_batch_id;
    IF NOT (s_date <= NEW.rework_date AND NEW.rework_date <= t_date) THEN
        RAISE EXCEPTION 'Rework date % must be between source batch date % and target batch date %',
            NEW.rework_date, s_date, t_date;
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
