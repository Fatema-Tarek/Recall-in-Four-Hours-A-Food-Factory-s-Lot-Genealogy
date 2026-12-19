# System design

Deliverable: `System_Design.docx` (PDF copy: `System_Design.pdf`): 6 parts plus a section 7 with the assumptions.

| Part | Where |
|---|---|
| 1 Services and table ownership |  section 1 |
| 2 Architecture diagram |  section 2; `Food_Factory_Architecture (2).drawio` (+ `.png`) |
| 3 Communication (forward trace) |  section 3; `diagrams/03_forward_trace_copy.drawio` |
| 4 Design patterns |  section 4; `diagrams/04_design_patterns.drawio` (6 pages, one per pattern; PNGs beside it) |
| 5 Critical flow |  section 5; `diagrams/05_recall_sequence.drawio` |
| 6 Security |  section 6 |
| 7 Assumptions |  section 7 |


All diagrams are draw.io files; the `.png` files are exports.

## Supporting SQL (tested, kept inside the system design folder)

The system design uses four tables that are not in the core DDL yet (`recall_event` with a `status` column, `quarantine_action`, `recall_notice`, `genealogy_link`). The DDL, sample data and tests are in `sql/`. Run them after the core schema and data:

```bash
psql -v ON_ERROR_STOP=1 mydb -f "sql/01_schema_M4 (1).sql"
psql -v ON_ERROR_STOP=1 mydb -f "sql/01_load_data_M4 (2).sql"
psql -v ON_ERROR_STOP=1 mydb -f system_design/sql/04_recall_and_genealogy_schema.sql
psql -v ON_ERROR_STOP=1 mydb -f system_design/sql/05_recall_and_genealogy_data.sql
psql mydb -f system_design/sql/06_system_design_queries.sql      # F1 to F7 must print PASS, query C returns 0 rows
```

`sql/system_design_queries_output.txt` is the saved result. `diagrams/Recall_ERD.drawio` shows the four tables.
