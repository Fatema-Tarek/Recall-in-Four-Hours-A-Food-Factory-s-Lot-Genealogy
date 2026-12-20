# Sources
Anything from a tool, book or classmate goes here. The person listed must be able to explain it.

| What | Source | Used in | Who can explain it |
|---|---|---|---|
| Drafted the recipes and allergens DDL, sample data, Q3, the allergens-per-pack query, normalization walk-through, E-R diagram and entity definitions | Claude (AI assistant), from the assignment guide and the project study notes | sql/*, docs/normalization.md, docs/recipes_allergens_solution.md, docs/er/recipes_allergens_ERD.* | Fatema |
| Drafted the distribution DDL, sample data, module notes and two problem-log entries; removed the duplicated load block | Claude (AI assistant) | sql/*, docs/M4_distribution_solution.md, docs/problems_log.md | M4 (add name) |
| Merged the module scripts into 01_schema / 02_load_data / 03_queries, moved recall and quarantine into the core, rewrote the traces on the core tables, wrote docs/solution.md and the full E-R diagram (docs/er/Full_Food_Factory_ERD.*) | Claude (AI assistant), from the members' module files | sql/*, output/*, docs/solution.md, docs/er/Full_Food_Factory_ERD.*, docs/problems_log.md (9-12) | Whole team (add names) |
| Recursive queries (`WITH RECURSIVE`), exclusion constraints, `num_nonnulls` | PostgreSQL 16 documentation, postgresql.org/docs/16 | sql/01_schema.sql, sql/03_queries.sql | Whole team |
| Fixed the bonus design document: matched it to the merged core schema and query numbers, redrew the recall sequence diagram (normal trace outside the alt box, fallback 4a-4d inside, distributor acknowledgement as messages) and shortened the document to 8 pages | Claude (AI assistant) | system_design/System_Design.docx/.pdf, system_design/diagrams/05_recall_sequence.* | Whole team (add names) |
