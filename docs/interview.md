# Client Interview  (owner: M1)
Rule: at least 10 questions, with an assumption written wherever the answer is unknown.

| # | Question | Assumption if unanswered |
|---|---|---|
| 1 | Can one lot be split across several batches, and can one batch use several lots of the same ingredient? | Yes to both (M:N with quantity) |
| 2 | Is lot identity the supplier lot code or an internal ID? Can two suppliers share a code? | Internal ID; (supplier, supplier_lot_code) unique |
| 3 | Does a batch use exactly one recipe version? | Yes |
| 4 | Can leftover dough be reworked into more than one later batch, or a different recipe? | Yes to both |
| 5 | Is rework capped as a percentage, and does it carry allergens? | Capped, carries allergens |
| 6 | Is a pack from exactly one batch? Can a pallet mix batches or products? | Pack: one batch. Pallet: may mix batches |
| 7 | Can a pallet be split or re-palletized, or partially shipped? | Pallet may be split across shipments |
| 8 | Does a distributor have many shops/addresses? Tracked to shop level? | Distributor has many delivery sites |
| 9 | What can be quarantined (lot, batch, pack, pallet)? Can it be released? | Any of them; can be released |
| 10 | Are expiry/best-before dates tracked, and at which level? | Per ingredient lot and per batch |
| 11 | Units of measure and conversions? | kg and g, conversion table |
| 12 | Do we record operator, line, site history? | Out of scope for v1 |
