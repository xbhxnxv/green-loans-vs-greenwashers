# sql_outputs

CSV results of the ten SQL analyses (`sql/01_*.sql` to `sql/10_*.sql`), one file per labelled query.
They are produced by `python/export_sql_outputs.py` from a PostgreSQL database loaded with `data/*.csv`.
The loan book is **synthetic**; GDS scores are **real** (dissertation). Amounts are GBP.
Rebuild: load the database (see `docs/phase3_database_guide.md`), then run `python python/export_sql_outputs.py`.
Check: `python python/crosscheck_sql_vs_pandas.py` recomputes the key numbers independently with pandas.
