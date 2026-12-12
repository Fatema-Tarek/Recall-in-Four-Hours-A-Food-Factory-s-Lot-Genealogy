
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
