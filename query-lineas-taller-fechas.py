"""Solo lectura: líneas compra enviadas a taller con fechas sospechosas."""
from __future__ import annotations

import sys
from pathlib import Path

# AgenteBc
sys.path.insert(0, r"C:\Users\Andres\Source\Python\AgenteBc\src")
from agentebc.sql_reader import SqlReadOnlyClient  # noqa: E402


def load_conn() -> str:
    env: dict[str, str] = {}
    for p in (
        Path(r"C:\Users\Andres\Source\Python\AgenteBc\db.local.env"),
        Path(r"C:\Users\Andres\Source\Python\AgenteBc\.env"),
    ):
        if not p.exists():
            continue
        for line in p.read_text(encoding="utf-8", errors="replace").splitlines():
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            env[k.strip()] = v.strip().strip('"').strip("'")
    for key in (
        "SQL_CONNECTION_STRING",
        "BC_SQL_CONNECTION_STRING",
        "MALLA_SQL_CONNECTION_STRING",
    ):
        if env.get(key):
            return env[key]
    raise SystemExit(f"No SQL connection string; keys={sorted(env)[:20]}")


def main() -> None:
    client = SqlReadOnlyClient(load_conn())

    tables = client.query(
        """
        SELECT TABLE_SCHEMA, TABLE_NAME
        FROM INFORMATION_SCHEMA.TABLES
        WHERE TABLE_NAME LIKE '%Purchase Line%'
        ORDER BY TABLE_NAME
        """,
        max_rows=50,
    )
    print("=== Tables Purchase Line ===")
    for t in tables:
        print(f"{t['TABLE_SCHEMA']}.{t['TABLE_NAME']}")

    # Extension Task Malla on Purchase Line (typical BC on-prem naming)
    ext_candidates = [t for t in tables if "ext" in t["TABLE_NAME"].lower()]
    print("\n=== Extension tables ===")
    for t in ext_candidates:
        print(t["TABLE_NAME"])

    # Find column for Enviado a Taller / dates in extension tables
    for t in ext_candidates:
        name = t["TABLE_NAME"]
        cols = client.query(
            """
            SELECT COLUMN_NAME, DATA_TYPE
            FROM INFORMATION_SCHEMA.COLUMNS
            WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ?
            ORDER BY ORDINAL_POSITION
            """,
            (t["TABLE_SCHEMA"], name),
            max_rows=200,
        )
        interesting = [
            c
            for c in cols
            if any(
                x in c["COLUMN_NAME"].lower()
                for x in ("enviado", "fecha", "recep", "fijac", "inclus")
            )
        ]
        if interesting:
            print(f"\n--- {name} interesting cols ---")
            for c in interesting:
                print(f"  {c['COLUMN_NAME']} ({c['DATA_TYPE']})")


if __name__ == "__main__":
    main()