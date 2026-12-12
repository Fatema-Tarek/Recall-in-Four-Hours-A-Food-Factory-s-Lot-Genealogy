# Normalization

Two raw forms are walked from unnormalized (UNF) to 3NF, using the method from the study notes (Section 4 and Chapter 2). The raw forms are illustrative (no real factory sheets were provided), adapted to the ingredient names used in M1's sample data. Final table and column names match `sql/01_schema.sql`.

Memory line: every column depends on the key (1NF), the whole key (2NF), and nothing but the key (3NF). Check in order.

Method used for each form:

1. Read the business rules: they give the key and every "if I know A, I know B".
2. Clean the form: split mixed values, remove derived columns and write the rule.
3. 1NF: remove repeating groups, one level at a time. A group that is moved out becomes a new table that keeps the key of its parent as a foreign key. Nested groups need two steps.
4. List the determinants, then fix 2NF (partial dependencies), then 3NF (non-key columns that depend on another non-key column).
5. Mark foreign keys with `*`. Check that no column name appears twice by mistake.
6. Test the three problems: insertion, change, deletion.

---

## Raw form 1: Recipe production sheet

### Original sheet (as the factory gives it)

| Recipe | Description | Version | Effective From | Effective To | Status | Ingredients | Quantities |
|---|---|---|---|---|---|---|---|
| Chocolate Biscuit | Classic chocolate biscuit | 1 | 2026-01-01 | 2026-03-31 | Retired | Flour, Sugar, Cocoa Powder, Milk Powder | 5kg, 2kg, 2kg, 1kg |
| Chocolate Biscuit | Classic chocolate biscuit | 2 | 2026-04-01 | 2026-06-30 | Retired | Flour, Sugar, Cocoa Powder, Milk Powder, Hazelnuts | 5kg, 2kg, 2kg, 1kg, 1kg |

The sheet is printed with one line per version, but the business sees it as nested: one recipe has several versions, and each version has several ingredient lines.

### Step 1: business rules

- A recipe is identified by its name; the name determines the description.
- A recipe version is identified by recipe + version number; that pair determines Effective From and Effective To.
- An ingredient is identified by its ingredient ID; the ID determines the ingredient name.
- A recipe version uses an ingredient at most once; recipe version + ingredient determines quantity and unit.
- Old versions are kept, so historical batches can still be traced.

(Source: interview Q6 and Q13.)

### UNF

```
RECIPE SHEET (Recipe Name, Description, Version No, Effective From, Effective To, Status,
              {Ingredient ID, Ingredient Name, Quantity+Unit})
```

Written as nested groups, the same sheet is:

```
RECIPE SHEET (Recipe Name, Description,
              {Version No, Effective From, Effective To, Status,
               {Ingredient ID, Ingredient Name, Quantity+Unit}})
```

### Step 2: clean the form

- `Status` is derived data: it can be calculated from Effective To. Remove it and write the rule: Status = "Retired" when Effective To is in the past, otherwise "Current".
- "5kg" mixes a number and a unit. Split it into `Quantity` = 5 and `Unit` = kg.

### Step 3: 1NF (move each repeating group to a new table, one level at a time)

The groups are nested, so this takes two steps.

**First step: the outer group (versions of a recipe).** The version group leaves RECIPE SHEET and gets its own table with the recipe name as a foreign key:

```
RECIPE               (Recipe Name, Description)
RECIPE VERSION SHEET (Recipe Name*, Version No, Effective From, Effective To,
                      {Ingredient ID, Ingredient Name, Quantity, Unit})
```

**Second step: the inner group (ingredient lines of a version).** The ingredient group leaves RECIPE VERSION SHEET. Its parent key is Recipe Name + Version No:

```
RECIPE                    (Recipe Name, Description)
RECIPE VERSION            (Recipe Name*, Version No, Effective From, Effective To)
RECIPE VERSION INGREDIENT (Recipe Name*, Version No*, Ingredient ID, Ingredient Name, Quantity, Unit)
Key of RECIPE VERSION:            (Recipe Name, Version No)
Key of RECIPE VERSION INGREDIENT: (Recipe Name, Version No, Ingredient ID)
```

Data after 1NF:

| Recipe Name | Description |
|---|---|
| Chocolate Biscuit | Classic chocolate biscuit |

| Recipe Name | Version No | Effective From | Effective To |
|---|---|---|---|
| Chocolate Biscuit | 1 | 2026-01-01 | 2026-03-31 |
| Chocolate Biscuit | 2 | 2026-04-01 | 2026-06-30 |

| Recipe Name | Version No | Ingredient ID | Ingredient Name | Quantity | Unit |
|---|---|---|---|---|---|
| Chocolate Biscuit | 1 | 1 | Flour | 5 | kg |
| Chocolate Biscuit | 1 | 2 | Sugar | 2 | kg |
| Chocolate Biscuit | 1 | 3 | Cocoa Powder | 2 | kg |
| Chocolate Biscuit | 1 | 4 | Milk Powder | 1 | kg |
| Chocolate Biscuit | 2 | 1 | Flour | 5 | kg |
| ... | | | | | |

Problem still visible: "Flour" is written again in every version that uses it.

### Step 4: determinants, then 2NF

| Determinant | Determines | In which table | Problem? |
|---|---|---|---|
| Recipe Name | Description | RECIPE (key is Recipe Name) | none, whole key |
| Recipe Name + Version No | Effective From, Effective To | RECIPE VERSION (whole key) | none |
| Ingredient ID | Ingredient Name | RECIPE VERSION INGREDIENT | **partial dependency**: 1 of 3 key columns |
| Recipe Name + Version No + Ingredient ID | Quantity, Unit | RECIPE VERSION INGREDIENT (whole key) | none, stays |

Only `Ingredient Name` fails 2NF. The column and the part of the key it depends on move to a new table:

```
INGREDIENT        (Ingredient ID, Ingredient Name)
RECIPE INGREDIENT (Recipe Name*, Version No*, Ingredient ID*, Quantity, Unit)
```

### Step 4 (continued): 3NF (nothing but the key)

Check every table for a non-key column that depends on another non-key column:

- RECIPE: Description depends only on Recipe Name. OK.
- RECIPE VERSION: the dates depend only on Recipe Name + Version No. OK.
- INGREDIENT: Ingredient Name depends only on Ingredient ID. OK.
- RECIPE INGREDIENT: Quantity and Unit depend on the whole key. OK.

No transitive dependency exists in this form, so 3NF needs no further split. The one extra step is an implementation choice: the long natural keys (Recipe Name; Recipe Name + Version No) are replaced by invented identifiers `recipe_id` and `version_id` (as in M1's lot ID), and `Recipe Name` gets a UNIQUE constraint so no two recipes share a name.

### Step 5: foreign keys and column names

Foreign keys are marked with `*` in every table above. No column name appears twice by mistake: `Recipe Name` and `Version No` repeat only as foreign keys, which is intended.

### Final tables (match `sql/01_schema.sql`)

```
recipe            (recipe_id PK, recipe_name UNIQUE, description)
recipe_version    (version_id PK, recipe_id*, version_number, effective_from, effective_to)
                  UNIQUE (recipe_id, version_number)
ingredient        (ingredient_id PK, ingredient_name, unit_of_measure)       -- owned by M1
recipe_ingredient (version_id*, ingredient_id*, quantity, unit)
                  PK (version_id, ingredient_id)
```

`*` = foreign key.

### Step 6: the three problems (tested on RECIPE VERSION INGREDIENT before the 2NF split)

| Problem | Example |
|---|---|
| Insertion | An ingredient (e.g. Sugar) cannot be saved until some recipe version uses it. |
| Change | Renaming "Cocoa Powder" means editing every version line that uses it; one missed row gives two names for one ingredient. |
| Deletion | Deleting the only version line that uses Hazelnuts also deletes the fact that Hazelnuts is an ingredient. |

After the split each fact is stored once. `recipe_version` also stays as a row even when its lines change, so old batches can still point to the exact formula.

---

## Raw form 2: Ingredient allergen sheet

### Original sheet

| Ingredient ID | Ingredient | Allergens | Allergen Count |
|---|---|---|---|
| 1 | Flour | Gluten | 1 |
| 4 | Milk Powder | Milk | 1 |
| 5 | Hazelnuts | Nuts | 1 |
| 3 | Cocoa Powder | Milk, Soy | 2 |
| 2 | Sugar | (none) | 0 |

### Step 1: business rules (interview Q13)

- Allergens belong to ingredients, not to recipes; a recipe inherits allergens from its ingredients.
- An ingredient ID determines the ingredient name.
- One ingredient can have several allergens, and one allergen can be in several ingredients.
- An allergen can be registered before any ingredient has it.

### UNF

```
INGREDIENT SHEET (Ingredient ID, Ingredient Name, {Allergen Name}, Allergen Count)
```

`{Allergen Name}` is a repeating group: "Milk, Soy" sits in one cell, and Sugar has an empty list.

### Step 2: clean the form

`Allergen Count` is derived data. Remove it and write the rule: Allergen Count = number of allergen rows of the ingredient (calculated in SQL).

### Step 3: 1NF (move the repeating group to a new table)

The allergen group leaves the sheet and becomes its own table with the ingredient ID as a foreign key:

```
INGREDIENT                (Ingredient ID, Ingredient Name)
INGREDIENT ALLERGEN SHEET (Ingredient ID*, Allergen Name)
Key of INGREDIENT:                (Ingredient ID)
Key of INGREDIENT ALLERGEN SHEET: (Ingredient ID, Allergen Name)
```

| Ingredient ID | Ingredient Name |
|---|---|
| 1 | Flour |
| 2 | Sugar |
| 3 | Cocoa Powder |
| 4 | Milk Powder |
| 5 | Hazelnuts |

| Ingredient ID* | Allergen Name |
|---|---|
| 1 | Gluten |
| 3 | Milk |
| 3 | Soy |
| 4 | Milk |
| 5 | Nuts |

Sugar has no allergen, so it has no row in the second table. This is correct: it is still saved as an ingredient in the first table.

### Step 4: determinants, 2NF and 3NF

| Determinant | Determines | In which table | Problem? |
|---|---|---|---|
| Ingredient ID | Ingredient Name | INGREDIENT (whole key) | none |
| Ingredient ID + Allergen Name | nothing else | INGREDIENT ALLERGEN SHEET | none, the table has no non-key columns |

2NF: no non-key column depends on part of a key, so both tables pass. 3NF: no non-key column depends on another non-key column, so both tables pass.

One design step remains. With only the `Allergen Name` text in INGREDIENT ALLERGEN SHEET:

- an allergen that no ingredient has yet (e.g. Peanuts) cannot be stored (insertion problem);
- the same allergen name is typed in many rows, so "Nuts" and "Nut" could both appear (data quality and nonredundancy).

So allergens get their own table:

```
ALLERGEN            (Allergen ID, Allergen Name)
INGREDIENT ALLERGEN (Ingredient ID*, Allergen ID*)
```

This is not a strict 3NF violation (Allergen Name is part of a key), so we say so openly: the split is driven by the insertion problem and the nonredundancy check from Chapter 1, a design choice, not a normal-form rule.

### Step 5: foreign keys and column names

Foreign keys are marked with `*`. No column name appears twice by mistake.

### Final tables (match `sql/01_schema.sql`)

```
ingredient          (ingredient_id PK, ingredient_name, unit_of_measure)   -- owned by M1
allergen            (allergen_id PK, allergen_name UNIQUE)
ingredient_allergen (ingredient_id*, allergen_id*)
                    PK (ingredient_id, allergen_id)
```

Resulting data: Sugar exists in `ingredient` with no row in `ingredient_allergen`; Cocoa Powder has two rows; Peanuts exists in `allergen` with no ingredient yet.

### Step 6: the three problems

Tested on the single flat table the sheet would become if the group were flattened in place instead of moved out, with `Ingredient Name` repeated on each allergen row:

| Ingredient ID | Allergen Name | Ingredient Name |
|---|---|---|
| 1 | Gluten | Flour |
| 4 | Milk | Milk Powder |
| 5 | Nuts | Hazelnuts |
| 3 | Milk | Cocoa Powder |
| 3 | Soy | Cocoa Powder |

| Problem | Example |
|---|---|
| Insertion | The allergen Peanuts cannot be saved until an ingredient has it; Sugar cannot be saved at all (a key column cannot be empty). |
| Change | Renaming "Cocoa Powder" means editing two rows; one missed row gives two names for one ingredient. |
| Deletion | Removing the only ingredient with Nuts deletes the fact that Nuts is an allergen we track. |

Allergens are stored as rows, not as columns (`has_nuts`, `has_milk`): a new allergen is a new row, not a new column and not a rewrite of every program (stability and flexibility check).

---

## Summary of the two walks

| Step | Form 1 (recipe sheet) | Form 2 (allergen sheet) |
|---|---|---|
| Derived data removed | Status | Allergen Count |
| Mixed values split | "5kg" into 5 + kg | none |
| 1NF (groups moved to new tables) | Two nested groups, two steps: versions, then ingredient lines | One group: allergens |
| 2NF | Ingredient Name moved to INGREDIENT (partial dependency) | No partial dependency |
| 3NF | Verified; surrogate keys added | Verified; allergen table added as a design choice |
| Tables | recipe, recipe_version, recipe_ingredient (+ ingredient from M1) | ingredient (M1), allergen, ingredient_allergen |
