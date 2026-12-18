# -*- coding: utf-8 -*-
"""Enviado a Taller + fechas (tabla $ext). Solo lectura."""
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
        """
    )
    env_col = f"Enviado a Taller${TASK}"
    ff = f"Fecha Fijación${TASK}"
    fi = f"Fecha Inclusión${TASK}"
    fr = f"Fecha Recepción${TASK}"
    total_env = 0
    total_hist = 0
    for (tbase,) in cur.fetchall():
        company = tbase.split("$Purchase Line$")[0]
        text = f"{company}$Purchase Line${BC_APP}$ext"
        cur.execute("SELECT 1 FROM sys.tables WHERE name=?", text)
        if not cur.fetchone():
            continue
        join = f"""
        FROM {br(tbase)} l
        INNER JOIN {br(text)} x
          ON x.[Document Type]=l.[Document Type]
         AND x.[Document No_]=l.[Document No_]
         AND x.[Line No_]=l.[Line No_]
        WHERE x.{br(env_col)} = 1
          AND l.{br('Line No_')} <> 0
          AND ISNULL(l.{br('Description')}, '') <> ''
        """
        cur.execute(f"SELECT COUNT(*) {join}")
        n = cur.fetchone()[0]
        total_env += n
        cur.execute(
            f"""
            SELECT COUNT(*) {join}
              AND TRY_CONVERT(datetime, x.{br(fr)}) > '1753-01-01 00:00:00'
              AND TRY_CONVERT(date, x.{br(fr)}) < CAST(GETDATE() AS date)
            """
        )
        h = cur.fetchone()[0]
        total_hist += h

        cur.execute(
            f"""
            SELECT TOP 20 '{company}', RTRIM(l.[Document No_]), l.[Line No_],
                   l.[Expected Receipt Date], x.{br(ff)}, x.{br(fi)}, x.{br(fr)}
            {join}
              AND (
                (x.{br(fr)} IS NOT NULL AND TRY_CONVERT(datetime, x.{br(fr)}) IS NULL)
                OR (TRY_CONVERT(date, x.{br(ff)}) IS NULL AND x.{br(ff)} IS NOT NULL AND x.{br(ff)} <> '1753-01-01')
                OR (TRY_CONVERT(date, x.{br(fi)}) IS NULL AND x.{br(fi)} IS NOT NULL AND x.{br(fi)} <> '1753-01-01')
                OR (TRY_CONVERT(date, l.{br('Expected Receipt Date')}) IS NULL
                    AND l.{br('Expected Receipt Date')} IS NOT NULL
                    AND l.{br('Expected Receipt Date')} <> '1753-01-01')
                OR TRY_CONVERT(date, x.{br(ff)}) < '{BC_MIN}'
                OR TRY_CONVERT(date, x.{br(ff)}) > '{BC_MAX}'
                OR TRY_CONVERT(date, x.{br(fi)}) < '{BC_MIN}'
                OR TRY_CONVERT(date, x.{br(fi)}) > '{BC_MAX}'
                OR TRY_CONVERT(date, x.{br(fr)}) < '{BC_MIN}'
                OR TRY_CONVERT(date, x.{br(fr)}) > '{BC_MAX}'
              )
            """
        )
        rows = cur.fetchall()
        if rows:
            print(f"\n=== fechas problemáticas {company} ===")
            for r in rows:
                print(r)

    print(f"\nTotal líneas enviado a taller: {total_env}")
    print(f"Total histórico (recepción fecha < hoy): {total_hist}")
    cn.close()


if __name__ == "__main__":
    main()