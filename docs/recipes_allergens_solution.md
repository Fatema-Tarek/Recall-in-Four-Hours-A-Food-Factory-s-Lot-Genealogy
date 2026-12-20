# Recipes and Allergens – Entity Definitions
## Recipes and Allergens
### Information Modeling Project

---

## 1. Business Overview

The factory makes biscuits from recipes. A recipe changes over time (for example, nuts are added), so every change creates a new recipe version and the old versions are kept. Each version lists the ingredients and quantities needed for one standard production batch.

Allergens belong to ingredients. The allergens of a recipe version are not stored on the recipe: they are found through the ingredients of that version. This lets the factory say, for any batch, which allergens it can contain, and which version introduced an allergen.

This module depends on INGREDIENT (owned by M1). Production batches (M3) point to a recipe version of this module.

---

## 2. Entity Identification

1. RECIPE
2. RECIPE_VERSION
3. RECIPE_INGREDIENT
4. ALLERGEN
5. INGREDIENT_ALLERGEN

INGREDIENT is referenced, not owned.

---

## 3. Entity Definitions and Attributes

### 3.1 RECIPE

**Definition:** A recipe is the named formula for one biscuit product, such as "Chocolate Biscuit". It is the same recipe across all its changes over time. Each recipe is identified by a recipe ID, and two recipes cannot have the same name.

| Attribute | Description | Data Type |
|---|---|---|
| recipe_id | Unique recipe identifier | INTEGER |
| recipe_name | Name of the recipe (unique) | VARCHAR(100) |
| description | Free-text description | TEXT |

**Primary Key:** recipe_id

### 3.2 RECIPE_VERSION

**Definition:** A recipe version is one specific state of a recipe: a fixed list of ingredients and quantities that is valid from an effective date. A version is identified by a version ID; within one recipe, versions are also numbered 1, 2, 3, and a number is never reused. Old versions are never changed or deleted, so an old batch always points to the exact formula used. Example: Chocolate Biscuit version 2, effective 2026-04-01.

| Attribute | Description | Data Type |
|---|---|---|
| version_id | Unique version identifier | INTEGER |
| recipe_id | Recipe the version belongs to | INTEGER |
| version_number | Number of the version inside its recipe | INTEGER |
| effective_from | Date the version becomes active (mandatory) | DATE NOT NULL |
| effective_to | Date the version ends; NULL means current | DATE |

**Primary Key:** version_id
**Foreign Key:** recipe_id references RECIPE(recipe_id)
**Alternate (candidate) key:** (recipe_id, version_number)
**Business constraints:** version_number > 0; effective_to is NULL or not earlier than effective_from; versions of one recipe cannot overlap in time (exclusion constraint).

### 3.3 RECIPE_INGREDIENT

**Definition:** A recipe ingredient is one line of a recipe version: the quantity of one ingredient needed for that version. A line is identified by its version and its ingredient, so one ingredient appears at most once per version. It is the intersection of RECIPE_VERSION and INGREDIENT. Example: Chocolate Biscuit version 2 needs 1 kg of Hazelnuts.

| Attribute | Description | Data Type |
|---|---|---|
| version_id | Recipe version | INTEGER |
| ingredient_id | Ingredient (owned by M1) | INTEGER |
| quantity | Amount needed (must be > 0) | DECIMAL(10,3) |
| unit | Unit of the quantity: kg or g | VARCHAR(20) |

**Primary Key:** (version_id, ingredient_id)
**Foreign Keys:** version_id references RECIPE_VERSION; ingredient_id references INGREDIENT (M1).

### 3.4 ALLERGEN

**Definition:** An allergen is a substance that the factory declares because it can cause allergic reactions, such as Gluten, Milk, Nuts, Soy or Peanuts. An allergen can be registered before any ingredient contains it. Each allergen has an allergen ID and a unique name.

| Attribute | Description | Data Type |
|---|---|---|
| allergen_id | Unique allergen identifier | INTEGER |
| allergen_name | Name of the allergen (unique) | VARCHAR(50) |

**Primary Key:** allergen_id

### 3.5 INGREDIENT_ALLERGEN

**Definition:** An ingredient allergen states that one ingredient contains one allergen. It is the intersection of INGREDIENT and ALLERGEN. Example: Cocoa Powder contains Soy. An ingredient with no row here has no declared allergen.

| Attribute | Description | Data Type |
|---|---|---|
| ingredient_id | Ingredient (owned by M1) | INTEGER |
| allergen_id | Allergen | INTEGER |

**Primary Key:** (ingredient_id, allergen_id)
**Foreign Keys:** ingredient_id references INGREDIENT (M1); allergen_id references ALLERGEN.

---

## 4. Relationships (two sentences each)

| Relationship | Sentences | Type |
|---|---|---|
| Recipe – Recipe Version | Each Recipe must have one or more Recipe Versions. Each Recipe Version must belong to one Recipe. | One-to-many, dependent (nontransferable) |
| Recipe Version – Recipe Ingredient | Each Recipe Version must list one or more Recipe Ingredients. Each Recipe Ingredient must belong to one Recipe Version. | One-to-many, dependent |
| Ingredient – Recipe Ingredient | Each Ingredient may be used in zero or more Recipe Ingredients. Each Recipe Ingredient must use one Ingredient. | One-to-many |
| Ingredient – Ingredient Allergen | Each Ingredient may contain zero or more Ingredient Allergens. Each Ingredient Allergen must belong to one Ingredient. | One-to-many |
| Allergen – Ingredient Allergen | Each Allergen may be contained in zero or more Ingredient Allergens. Each Ingredient Allergen must refer to one Allergen. | One-to-many |

Resolved many-to-many relationships:

- Recipe Version – Ingredient: Each Recipe Version must use one or more Ingredients. Each Ingredient may be used in zero or more Recipe Versions. (intersection: RECIPE_INGREDIENT, carries quantity and unit)
- Ingredient – Allergen: Each Ingredient may contain zero or more Allergens. Each Allergen may be contained in zero or more Ingredients. (intersection: INGREDIENT_ALLERGEN)

Relationship owned by another member (for M3): Each Production Batch must follow one Recipe Version. Each Recipe Version may be used by zero or more Production Batches. M3's `production_batch` holds `version_id` as a foreign key to `recipe_version(version_id)`.

Note: "must have one or more" cannot be enforced by a plain foreign key (the parent row has to exist first). Version → Ingredient is enforced by a deferred constraint trigger (checked at COMMIT, so a version and its lines are inserted in one transaction). Recipe → Version is left to the loading procedure, as with "every lot must have a receipt" in M1.

---

## 5. Primary Keys and Foreign Keys

| Entity | Primary Key | Foreign Keys |
|---|---|---|
| RECIPE | recipe_id | None |
| RECIPE_VERSION | version_id | recipe_id |
| RECIPE_INGREDIENT | (version_id, ingredient_id) | version_id, ingredient_id (M1) |
| ALLERGEN | allergen_id | None |
| INGREDIENT_ALLERGEN | (ingredient_id, allergen_id) | ingredient_id (M1), allergen_id |

All foreign keys use `ON DELETE RESTRICT`: recipe history and allergen links are never deleted silently.

---

## 6. Important Design Decisions

| Decision | Alternative rejected | Why |
|---|---|---|
| Separate RECIPE_VERSION table | Put version columns and ingredient lists in RECIPE | A batch must point to the exact formula used (interview Q6). Overwriting a recipe would lose which batches contained nuts. |
| RECIPE_INGREDIENT as intersection with quantity and unit | Ingredient list in one text column | Atomic values (1NF); queries by ingredient and allergen need rows. |
| `unit` stored on the recipe line | Use only INGREDIENT.unit_of_measure from M1 | A line may be written in g (500 g of hazelnuts) while the ingredient is stocked in kg. The unit describes this quantity, so it is not fixed by ingredient_id alone. Mass-balance queries must convert g to kg. |
| Allergens as rows (ALLERGEN + INGREDIENT_ALLERGEN) | Columns `has_nuts`, `has_milk` on INGREDIENT | A new allergen is a new row, not a new column (stability and flexibility). |
| Allergens attached to the ingredient only (interview Q13) | Store allergens on RECIPE_VERSION too | Storing them twice would allow a conflict (nonredundancy). Version allergens are derived through RECIPE_INGREDIENT. |
| Effective dates on the version | Batches decide the version by date | The batch stores `version_id` directly, so the version is never guessed. The dates are for planning and reporting. |
| `effective_from` mandatory, `effective_to` nullable | Both mandatory | The current version has no end date yet. |
| Surrogate keys `recipe_id`, `version_id` | Natural key (recipe name + version number) | Short single-column foreign key for M3; the natural key is kept as UNIQUE. |
| ON DELETE RESTRICT everywhere | CASCADE on lines and links | History and allergen links must not disappear by accident. |

---

## 7. Assumptions (see `interview.md` Q6, Q13, Q5, Q7)

1. A recipe change always creates a new version; old versions are kept (Q6).
2. Each production batch uses exactly one recipe version (Q6).
3. One ingredient appears at most once in a recipe version.
4. Allergens belong to ingredients; recipe version allergens are derived from the ingredients of that version (Q13).
5. Lot-specific cross-contamination is out of scope (Q13).
6. Allergens inherited through reworked dough come from the source batches' recipe versions, found through the rework links of M3 (Q7, Q13). This is needed for Q10 (allergens per pack).
7. Quantities are in kg, with g allowed on a recipe line (Q5 and the "kg and g" case in the README).
8. Versions of one recipe must not overlap in time. This is enforced by the exclusion constraint `ex_version_no_overlap` (needs the `btree_gist` extension).
9. An ingredient with no row in INGREDIENT_ALLERGEN has no allergen (for example Sugar).

---

## 8. Teach-back

### Answers to the preparation questions

1. **Why recipe_version instead of storing everything in recipe?** A recipe changes, but past batches must keep their old formula. Versions let a batch point to the exact one.
2. **Why recipe_ingredient?** A version has many ingredients and an ingredient is used in many versions (many-to-many). The intersection table also holds quantity and unit, which belong to the pair.
3. **What is many-to-many?** Both sides can have many partners. It is resolved with an intersection table that has one foreign key to each side.
4. **Why ingredient_allergen?** One ingredient can have several allergens and one allergen can be in several ingredients.
5. **1NF / 2NF / 3NF?** 1NF: one value per cell, no repeating groups. 2NF: every column depends on the whole key. 3NF: every column depends on nothing but the key.
6. **How can a recipe change affect allergen traceability?** Adding Hazelnuts in version 2 adds Nuts to that version only. Batches of version 1 and version 3 do not contain Nuts; batches of version 2 do.
7. **Why preserve old versions?** A recall or complaint about an old batch must be answered with the formula used on that day, not today's formula.

### Quiz for the other members

1. Which table must a production batch reference to know its recipe? (recipe_version)
2. Chocolate Biscuit has versions 1, 2, 3. Which of them contain Nuts? (only version 2)
3. Why does Q3 use DISTINCT? (a version with two milk-containing ingredients would appear twice)
4. Sugar has no allergen. Is there a row for it in ingredient_allergen? (no)
5. Why is ON DELETE RESTRICT used? (to protect history)
6. A new allergen "Sesame" is needed. What changes in the database? (one new row in `allergen`, no new column)
