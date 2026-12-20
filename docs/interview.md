# Client Interview
## Information Modeling Project
### Recall in Four Hours: A Food Factory's Lot Genealogy

**Note:** The assumptions below are proposed business rules for the initial database design. They are not confirmed client answers.

---

### Q1. Lot Splitting and Mixing

**Question:** Can one ingredient lot be used in multiple production batches? Can one production batch use multiple lots of the same ingredient?

**Assumption:** Yes. One ingredient lot can be divided and used in multiple production batches. One production batch can also use multiple ingredient lots of the same ingredient. The quantity taken from each lot must be recorded.

---

### Q2. Lot Identification

**Question:** Can different suppliers use the same supplier lot code? How does the factory uniquely identify each ingredient lot?

**Assumption:** Yes. Different suppliers may use the same supplier lot code. The factory assigns a unique internal lot ID to each ingredient lot and stores the supplier's original lot code separately.

---

### Q3. Suppliers and Ingredients

**Question:** Can one supplier supply multiple ingredients? Can one ingredient be supplied by multiple suppliers? Can a supplier be registered before supplying any ingredient lots?

**Assumption:** Yes. One supplier can supply multiple ingredients, and one ingredient can be supplied by multiple suppliers. A supplier may be registered without having supplied any ingredient lots yet. However, every ingredient lot must be linked to exactly one supplier and one ingredient.

---

### Q4. Ingredient Lot Receipts

**Question:** Can the same ingredient lot arrive through multiple deliveries on different dates? Can an ingredient lot be registered without a receipt record?

**Assumption:** Yes. If multiple deliveries belong to the same original supplier lot, they are recorded under the same internal lot ID. Each delivery must have a separate receipt record containing its receipt date and received quantity. Every ingredient lot must have at least one receipt record. A new original production lot must receive a new internal lot ID, even if it comes from the same supplier.

---

### Q5. Quantity Measurement and Inventory

**Question:** Which measurement units are used for ingredient quantities? Can production consume more than the available quantity of an ingredient lot?

**Assumption:** Ingredient quantities are recorded in kilograms (kg); a recipe line or batch usage line may be entered in grams (g), and the database converts g to kg when it checks stock. The system does not allow the factory to record consumption greater than the available quantity of an ingredient lot. Every receipt and consumption operation must have a positive quantity.

---

### Q6. Recipe Versions

**Question:** Does each production batch use one specific recipe version? What happens when a recipe changes?

**Assumption:** Each production batch uses one specific recipe version. When a recipe changes, a new version is created, while previous versions are retained for historical tracking.

---

### Q7. Rework

**Question:** Can leftover dough from one production batch be reused in a later production batch? Can rework from one batch be used in multiple later batches?

**Assumption:** Yes. Leftover dough from an earlier production batch can be reused in one or more later batches. The source batch, destination batch, reused quantity, and date are recorded.

---

### Q8. Packs and Pallets

**Question:** Can one pack contain products from multiple production batches? Can one pallet contain packs from different production batches?

**Assumption:** Each pack belongs to one production batch only. A pallet may contain packs from different production batches. The system must maintain the relationship between packs and their original production batches.

---

### Q9. Pallet Splitting and Shipment History

**Question:** Can the contents of one pallet be split across multiple shipments? Can packs be moved from one pallet to another?

**Assumption:** Yes. The contents of one pallet may be divided among multiple shipments. Packs may also be transferred to another pallet. The system records the shipped items, quantities, dates, and destinations.

---

### Q10. Distributors and Shops

**Question:** Can one distributor supply multiple shops? Can a shop receive products from different distributors? Does the factory need to track products at the shop level?

**Assumption:** Yes. One distributor may supply multiple shops, and one shop may receive products from multiple distributors. Deliveries to shops are recorded to help identify which shops received affected products during a recall.

---

### Q11. Quarantine and Recall

**Question:** Which items can be quarantined or recalled? Can a quarantine be released later?

**Assumption:** Ingredient lots, production batches, packs, and pallets can be quarantined. A quarantine may be released after inspection and approval. Recall events identify affected finished products that have already been distributed. All actions and their dates are recorded.

---

### Q12. Manufacturing, Production, and Expiry Dates

**Question:** Which dates must be recorded for ingredient lots, production batches, and finished packs? Can any of these dates be left empty?

**Assumption:** Every ingredient lot must have a manufacturing date and an expiry date. Both dates are mandatory and cannot be NULL. The expiry date must be equal to or later than the manufacturing date. Every production batch must have a production date. Finished packs must have a best-before date when applicable.

---

### Q13. Allergens

**Question:** Are allergens associated with ingredients, recipe versions, or individual ingredient lots? Can reworked dough introduce additional allergens?

**Assumption:** Allergens are primarily associated with ingredients. Recipe allergens are determined by the ingredients used in each recipe version. Reworked dough carries allergens from its original production batches. Lot-specific cross-contamination is outside the initial project scope.

---

### Q14. Factory Scope and Audit History

**Question:** Does the system need to support multiple factories, production lines, and operators? Does the factory need to maintain an audit history of important operations?

**Assumption:** The initial system supports one factory. Important operations and their dates are recorded. Multiple factories, production lines, and detailed operator tracking are outside the initial scope unless required later.

---
