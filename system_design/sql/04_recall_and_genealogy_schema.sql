-- =====================================================================
-- MODULE: TRACEABILITY read model (system design only)
-- Run AFTER the core schema (sql/01_schema.sql), on the same database.
--
-- Note for the system design (service split): in this single test database the
-- links to other services' tables are real foreign keys, so we can test
-- them. In the deployed system each service keeps only the id, and the
-- owner service is told about it by an event (see system design document, Part 1).
-- =====================================================================
-- recall_event, quarantine_action and recall_notice are part of the core
-- schema now (sql/01_schema.sql). This file only adds genealogy_link.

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
