# Member 1 – Entity Definitions
## Suppliers and Ingredient Lots
### Information Modeling Project

---

## 1. Business Overview

The food factory purchases raw ingredients such as flour, nuts, and chocolate from different suppliers.

Each ingredient lot must be tracked to identify its supplier, ingredient type, manufacturing date, expiry date, and received quantities.

The system must also record every receipt transaction because the same ingredient lot may arrive in multiple deliveries on different dates and quantities.

Every ingredient lot must have at least one recorded receipt.

This information helps the factory track ingredient inventory and trace raw materials used in production.

---

## 2. Entity Identification

The main entities managed by Member 1 are:

1. SUPPLIER
2. INGREDIENT
3. INGREDIENT_LOT
4. LOT_RECEIPT

---

## 3. Entity Definitions and Attributes

### 3.1 SUPPLIER

**Definition:**

A supplier is a company or person that provides raw ingredients to the food factory.

Each supplier is uniquely identified by a supplier ID.

A supplier can be registered in the system before providing any ingredient lots.

**Attributes:**

| Attribute | Description | Data Type |
|---|---|---|
| supplier_id | Unique supplier identifier | INTEGER |
| supplier_name | Supplier's name | VARCHAR(100) |
| phone | Supplier's phone number | VARCHAR(30) |
| email | Supplier's email address | VARCHAR(254) |
| address | Supplier's address | TEXT |

**Primary Key:** supplier_id

---

### 3.2 INGREDIENT

**Definition:**

An ingredient is a raw material used by the factory to produce food products, such as flour, chocolate, nuts, sugar, and butter.

Each ingredient is uniquely identified by an ingredient ID.

Ingredient quantities are initially measured in kilograms (kg).

**Attributes:**

| Attribute | Description | Data Type |
|---|---|---|
| ingredient_id | Unique ingredient identifier | INTEGER |
| ingredient_name | Name of the ingredient | VARCHAR(100) |
| unit_of_measure | Measurement unit used for the ingredient | VARCHAR(20) |

**Primary Key:** ingredient_id

---

### 3.3 INGREDIENT_LOT

**Definition:**

An ingredient lot represents a specific original production lot of an ingredient received from a supplier.

Each lot is assigned a unique internal lot ID by the factory.

The supplier's original lot code is also stored because different suppliers may use the same lot code.

Every ingredient lot must be associated with exactly one supplier and one ingredient.

Manufacturing and expiry dates are mandatory and must be recorded for every ingredient lot.

**Attributes:**

| Attribute | Description | Data Type |
|---|---|---|
| lot_id | Unique internal lot identifier | INTEGER |
| supplier_id | Supplier who provided the lot | INTEGER |
| ingredient_id | Ingredient associated with the lot | INTEGER |
| supplier_lot_code | Original lot code assigned by the supplier | VARCHAR(100) |
| manufacturing_date | Manufacturing date of the lot (mandatory) | DATE NOT NULL |
| expiry_date | Expiry date of the lot (mandatory) | DATE NOT NULL |

**Primary Key:** lot_id

**Foreign Keys:**
- supplier_id references SUPPLIER(supplier_id).
- ingredient_id references INGREDIENT(ingredient_id).

**Business Constraints:**
- manufacturing_date cannot be NULL.
- expiry_date cannot be NULL.
- expiry_date must be greater than or equal to manufacturing_date.

---

### 3.4 LOT_RECEIPT

**Definition:**

A lot receipt represents one delivery transaction in which the factory receives a quantity of an ingredient lot.

The same ingredient lot may have multiple receipt records if it arrives in different deliveries on different dates.

Every ingredient lot must have at least one receipt record.

Each receipt is uniquely identified by a receipt ID.

**Attributes:**

| Attribute | Description | Data Type |
|---|---|---|
| receipt_id | Unique receipt identifier | INTEGER |
| lot_id | Ingredient lot being received | INTEGER |
| receipt_date | Date of the receipt (mandatory) | DATE NOT NULL |
| received_quantity | Quantity received in this delivery | DECIMAL |

**Primary Key:** receipt_id

**Foreign Key:**
- lot_id references INGREDIENT_LOT(lot_id).

**Business Constraints:**
- receipt_date cannot be NULL.
- received_quantity must be greater than zero.
- Every receipt must belong to exactly one ingredient lot.
- Every ingredient lot must have at least one receipt.

---

## 4. Relationships Between Entities

### 4.1 SUPPLIER – INGREDIENT_LOT

**Relationship:** One-to-Many (1:M)

- Each supplier may provide zero or more ingredient lots (0..M).
- Each ingredient lot must come from exactly one supplier (1..1).

### 4.2 INGREDIENT – INGREDIENT_LOT

**Relationship:** One-to-Many (1:M)

- Each ingredient may have zero or more ingredient lots (0..M).
- Each ingredient lot must represent exactly one ingredient (1..1).

### 4.3 INGREDIENT_LOT – LOT_RECEIPT

**Relationship:** One-to-Many (1:M)

- Each ingredient lot must have one or more receipt records (1..M).
- Each receipt must belong to exactly one ingredient lot (1..1).

---

## 5. Primary Keys and Foreign Keys

| Entity | Primary Key | Foreign Keys |
|---|---|---|
| SUPPLIER | supplier_id | None |
| INGREDIENT | ingredient_id | None |
| INGREDIENT_LOT | lot_id | supplier_id, ingredient_id |
| LOT_RECEIPT | receipt_id | lot_id |

---

## 6. Important Design Decisions

### Decision 1: Internal Lot ID

The factory uses an internal lot ID instead of relying only on the supplier's lot code.

**Reason:**

Different suppliers may use the same supplier lot code. Therefore, the factory needs a unique internal identifier for every ingredient lot.

### Decision 2: Separate LOT_RECEIPT Entity

Receipt information is stored in a separate entity instead of storing one receipt date and quantity directly in INGREDIENT_LOT.

**Reason:**

The same original ingredient lot may arrive through multiple deliveries on different dates and in different quantities. A separate receipt record is created for each delivery.

### Decision 3: Supplier Registration

A supplier can be registered in the system before supplying any ingredient lots.

**Reason:**

The factory may need to store supplier information before the first delivery.

### Decision 4: Mandatory Lot Dates

Manufacturing and expiry dates are mandatory for every ingredient lot.

**Reason:**

The factory needs these dates to monitor ingredient freshness, check expiry periods, and support food safety and inventory control.

The expiry date must not be earlier than the manufacturing date.

### Decision 5: Mandatory Lot Receipts

Every ingredient lot must have at least one receipt record.

**Reason:**

The factory must maintain a record of when each ingredient lot was received and the quantity delivered. A lot cannot be considered received without a recorded receipt transaction.

**How the database enforces it:**

A foreign key only makes every receipt point to an existing lot; it cannot make a lot have a receipt, because the lot is inserted first. So `sql/01_schema.sql` uses two deferred constraint triggers that run at COMMIT: `trg_lot_has_receipt` (a new lot must have a receipt by the end of the transaction) and `trg_lot_last_receipt` (the last receipt of a lot cannot be deleted or moved to another lot). The lot and its first receipt are therefore inserted in one transaction (`BEGIN; ... COMMIT;`), as in `sql/02_load_data.sql`. Tests T11 and T12 in `sql/03_queries.sql` prove it.

---

## 7. Assumptions

1. Each ingredient lot belongs to exactly one supplier.
2. Each ingredient lot represents exactly one ingredient type.
3. Different suppliers may use the same supplier lot code.
4. The factory assigns a unique internal lot ID to each ingredient lot.
5. The same original ingredient lot may arrive through multiple deliveries.
6. Each delivery is recorded separately with its own receipt date and received quantity.
7. Every ingredient lot must have at least one receipt record.
8. Ingredient quantities are initially measured in kilograms (kg).
9. Suppliers may be registered before their first delivery.
10. Manufacturing and expiry dates are mandatory for every ingredient lot.
11. The expiry date must be equal to or later than the manufacturing date.
12. Every receipt must have a receipt date and a positive received quantity.

---

