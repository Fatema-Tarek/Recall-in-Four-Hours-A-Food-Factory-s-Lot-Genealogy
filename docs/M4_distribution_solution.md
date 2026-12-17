# Distribution module (M4)

## 1. Entities
| Entity | An instance is... | Identified by... |
|---|---|---|
| DISTRIBUTOR | a company that receives shipments | `distributor_id`; name is unique |
| SHOP | a retail outlet that receives goods | `shop_id`; (name, address) is unique |
| PALLET | one physical pallet | `pallet_id`, `pallet_code` |
| SHIPMENT | one dispatch to one distributor on one date | `shipment_id`, `shipment_code` |
| PALLET_PACK | a period during which one pack was on one pallet | (`pallet_id`, `pack_id`) |
| SHIPMENT_PALLET | one pallet (whole or part) carried by one shipment | (`shipment_id`, `pallet_id`) |

## 2. Relationships (two sentences each)
1. Each shipment MUST go to exactly one distributor. Each distributor MAY receive many shipments.
2. Each shipment MAY be for one shop. Each shop MAY receive many shipments.
3. Each shipment MUST carry one or more pallets. Each pallet MAY travel in many shipments (split pallet).
4. Each pallet MAY hold many packs. Each pack MAY be placed on many pallets over time, but only one at a time.
5. Each palletized pack MAY leave on one shipment. Each shipment MUST carry one or more packs.

"Shipment MUST carry" (3 and 5) is not enforced by the database; the load script guarantees it.

## 3. Design decisions
| Decision | Alternative rejected | Why |
|---|---|---|
| `shipment_id` on pallet_pack, with a composite FK to shipment_pallet | Only shipment_pallet | For a split pallet we must know which packs went where, or the recall is imprecise |
| `removed_date` on pallet_pack | Overwrite the pallet of a pack | Keeps re-palletizing history |
| Shop table, linked through shipment | `shop.distributor_id` | A shop can be served by several distributors (interview Q10) |
| `shop_id` nullable on shipment | Mandatory shop | The factory may not know the final shop |
| No quantity column on shipment | Stored pack count | It can be counted from pallet_pack |

## 4. Assumptions and limits
- A shipment goes to one distributor and at most one shop.
- A pack cannot return to a pallet it was removed from, and returns from shops are out of scope.
- Date checks run when pallet_pack changes, not when a ship date or production date is edited later.

## 5. 3NF check
Every non-key column depends on the whole key and nothing else. Distributor and shop details are not copied into shipment.
