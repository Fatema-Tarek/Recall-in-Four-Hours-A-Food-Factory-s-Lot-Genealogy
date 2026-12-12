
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
