-- =====================================================================
-- MODULE: RECALL AND QUALITY + TRACEABILITY   (needed by the system design)
-- Run AFTER the core schema (01_schema_M4 (1).sql), on the same database.
--
-- Note for the system design (service split): in this single test database the
-- links to other services' tables are real foreign keys, so we can test
-- them. In the deployed system each service keeps only the id, and the
-- owner service is told about it by an event (see system design document, Part 1).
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


-- Table: GENEALOGY_LINK  (owned by Traceability; a READ-ONLY COPY built from events)
-- One row = one "X went into Y" link. It is never edited by hand: rows arrive
-- from LotConsumed, BatchReworked, PackProduced, PackPalletized and PalletShipped.
--
--   LOT   -> BATCH     from LotConsumed       (quantity = amount taken from the lot)
--   BATCH -> BATCH     from BatchReworked     (quantity = rework dough)
--   BATCH -> PACK      from PackProduced
--   PACK  -> PALLET    from PackPalletized
--   PACK  -> SHIPMENT  from PalletShipped     (one row per pack, so a pallet that is
--                                              split over two shipments stays exact)
--
-- The ids are plain numbers: there is no foreign key to another service's tables.
-- The shipment rows carry a snapshot of the distributor (id, name, phone) so a
-- recall can be sent without calling Distribution. Because it is a copy built from
-- events, repeating the same facts is correct here (it is not a 3NF design table).

CREATE TABLE genealogy_link (
    link_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parent_type VARCHAR(10) NOT NULL,
    parent_id INTEGER NOT NULL,
    child_type VARCHAR(10) NOT NULL,
    child_id INTEGER NOT NULL,
    quantity DECIMAL(12, 3),
    unit VARCHAR(20),
    link_date DATE NOT NULL,
    shop_id INTEGER,
    distributor_id INTEGER,
    distributor_name VARCHAR(100),
    distributor_phone VARCHAR(30),
    source_event_id UUID NOT NULL,
    received_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT chk_link_edge
        CHECK ((parent_type, child_type) IN
               (('LOT', 'BATCH'), ('BATCH', 'BATCH'), ('BATCH', 'PACK'),
                ('PACK', 'PALLET'), ('PACK', 'SHIPMENT'))),

    CONSTRAINT chk_link_distributor_only_on_shipment
        CHECK (child_type = 'SHIPMENT' OR
               (distributor_id IS NULL AND shop_id IS NULL)),

    -- the same event can arrive twice (broker redelivery): the second copy is rejected
    CONSTRAINT uq_link_event
        UNIQUE (source_event_id, parent_type, parent_id, child_type, child_id)
);

CREATE INDEX ix_link_parent ON genealogy_link (parent_type, parent_id);
CREATE INDEX ix_link_child  ON genealogy_link (child_type, child_id);
