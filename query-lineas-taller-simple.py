# -*- coding: utf-8 -*-
from pathlib import Path
import pyodbc

ENV = Path(r"C:\Users\Andres\Source\Bc\Funciones\.vscode\db.local.env")
BC_APP = "437dbf0e-84ff-417a-965d-ed2bb9650972"
TASK = "366ac4b9-199a-4725-a5f2-9bead2fe08b5"
BC_MIN = "1753-01-01"
BC_MAX = "9999-12-31"


def load_env():
    env = {}
    for raw in ENV.read_text(encoding="utf-8").splitlines():
        if "=" in raw and not raw.strip().startswith("#"):
            k, v = raw.split("=", 1)
            env[k.strip()] = v.strip()
    return env


def br(n):
    return "[" + n.replace("]", "]]") + "]"


def main():
    e = load_env()
    cn = pyodbc.connect(
        "DRIVER={ODBC Driver 17 for SQL Server};"
        f"SERVER={e['SQL_SERVER']};DATABASE={e['SQL_DATABASE']};"
        f"UID={e['SQL_USER']};PWD={e['SQL_PASSWORD']};TrustServerCertificate=yes;",
        timeout=120,
    )
    cur = cn.cursor()
    cur.execute(
        """
        SELECT name FROM sys.tables
        WHERE name LIKE '%$Purchase Line$437dbf0e-84ff-417a-965d-ed2bb9650972'
          AND name NOT LIKE '%$ext' AND name NOT LIKE '%$VSIFT%'
        ORDER BY name
        """
    )
    tables = [r[0] for r in cur.fetchall()]
    ff = f"Fecha Fijación${TASK}"
    fi = f"Fecha Inclusión${TASK}"
    fr = f"Fecha Recepción${TASK}"
    env_col = f"Enviado a Taller${TASK}"
    total_hist = 0
    for tname in tables:
        company = tname.split("$Purchase Line$")[0]
        cur.execute(
            "SELECT c.name FROM sys.columns c JOIN sys.tables t ON c.object_id=t.object_id WHERE t.name=?",
            tname,
        )
        cols = {r[0] for r in cur.fetchall()}
        if env_col not in cols:
            continue
        parts = []
        for c in ("Expected Receipt Date", ff, fi):
            if c in cols:
                parts.append(
                    f"([{c}] IS NOT NULL AND ([{c}] < '{BC_MIN}' OR [{c}] > '{BC_MAX}'))"
                )
        if fr in cols:
            parts.append(
                f"([{fr}] IS NOT NULL AND [{fr}] > '1753-01-01' AND "
                f"(CONVERT(date,[{fr}]) < '{BC_MIN}' OR CONVERT(date,[{fr}]) > '{BC_MAX}'))"
            )
        if not parts:
            continue
        sql = f"""
        SELECT TOP 20 '{company}', [Document Type], RTRIM([Document No_]), [Line No_],
               [Expected Receipt Date], [{ff}], [{fi}], [{fr}]
        FROM {br(tname)}
        WHERE [{env_col}] = 1 AND ({' OR '.join(parts)})
        """
        cur.execute(sql)
        rows = cur.fetchall()
        if rows:
            print(f"\n=== INVALID {company} ({len(rows)}) ===")
            for r in rows:
                print(r)

        if fr not in cols:
            continue
        cur.execute(
            f"""
            SELECT COUNT(*) FROM {br(tname)}
            WHERE [{env_col}] = 1
              AND [{fr}] > '1753-01-01 00:00:00'
              AND CONVERT(date, [{fr}]) < CAST(GETDATE() AS date)
            """
        )
        n = cur.fetchone()[0]
        total_hist += n
    print(f"\nTotal histórico (todas empresas): {total_hist}")
    for company in ("Grepsa", "Malla Publicidad"):
        for suffix in (BC_APP, BC_APP + "$ext"):
            tname = f"{company}$Purchase Line${suffix}"
            cur.execute("SELECT 1 FROM sys.tables WHERE name=?", tname)
            if not cur.fetchone():
                continue
            cur.execute(
                "SELECT c.name FROM sys.columns c JOIN sys.tables t ON c.object_id=t.object_id "
                "WHERE t.name=? AND (c.name LIKE '%Enviado%' OR c.name LIKE '%Fecha%')",
                tname,
            )
            cols = [r[0] for r in cur.fetchall()]
            if cols:
                print(company, suffix[-8:], ":", cols[:15], "..." if len(cols) > 15 else "")
    cn.close()


if __name__ == "__main__":
    main()