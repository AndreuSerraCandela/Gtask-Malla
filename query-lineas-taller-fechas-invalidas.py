# -*- coding: utf-8 -*-
"""Líneas Enviado a Taller: fechas fuera de rango BC (1753-01-01 .. 9999-12-31). Solo lectura."""
from __future__ import annotations

from datetime import date, datetime
from pathlib import Path

import pyodbc

ENV = Path(r"C:\Users\Andres\Source\Bc\Funciones\.vscode\db.local.env")
BC_APP = "437dbf0e-84ff-417a-965d-ed2bb9650972"
TASK_APP = "366ac4b9-199a-4725-a5f2-9bead2fe08b5"
BC_MIN = date(1753, 1, 1)
BC_MAX = date(9999, 12, 31)
BC_MIN_DT = datetime(1753, 1, 1, 0, 0, 0)


def load_env() -> dict[str, str]:
    env: dict[str, str] = {}
    for raw in ENV.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        env[k.strip()] = v.strip()
    return env


def br(name: str) -> str:
    return "[" + name.replace("]", "]]") + "]"


def list_companies(cur: pyodbc.Cursor) -> list[str]:
    cur.execute(
        """
        SELECT DISTINCT REPLACE(REPLACE(t.name, '$Purchase Line$437dbf0e-84ff-417a-965d-ed2bb9650972', ''), '$Purchase Line$' + ?, '')
        FROM sys.tables t
        WHERE t.name LIKE '%$Purchase Line$437dbf0e-84ff-417a-965d-ed2bb9650972'
          AND t.name NOT LIKE '%$ext'
          AND t.name NOT LIKE '%$VSIFT%'
        ORDER BY 1
        """,
        BC_APP,
    )
    rows = [r[0].strip() for r in cur.fetchall() if r[0]]
    # names are prefix before $
    companies: list[str] = []
    cur.execute(
        """
        SELECT name FROM sys.tables
        WHERE name LIKE '%$Purchase Line$437dbf0e-84ff-417a-965d-ed2bb9650972'
          AND name NOT LIKE '%$ext' AND name NOT LIKE '%$VSIFT%'
        """
    )
    for (tname,) in cur.fetchall():
        prefix = tname.split("$Purchase Line$")[0]
        companies.append(prefix)
    return sorted(set(companies))


def column_map(cur: pyodbc.Cursor, table_name: str) -> dict[str, str]:
    cur.execute(
        """
        SELECT c.name FROM sys.columns c
        JOIN sys.tables t ON c.object_id = t.object_id WHERE t.name = ?
        """,
        table_name,
    )
    return {r[0]: r[0] for r in cur.fetchall()}


def bad_date_sql(col: str) -> str:
    c = br(col)
    return (
        f"({c} IS NOT NULL AND ({c} < '{BC_MIN}' OR {c} > '{BC_MAX}'))"
    )


def bad_datetime_sql(col: str) -> str:
    c = br(col)
    return (
        f"({c} IS NOT NULL AND {c} > '{BC_MIN_DT}' AND ({c} < '{BC_MIN_DT}' OR {c} > '{BC_MAX} 23:59:59'))"
    )


def main() -> None:
    e = load_env()
    cn = pyodbc.connect(
        "DRIVER={ODBC Driver 17 for SQL Server};"
        f"SERVER={e['SQL_SERVER']};DATABASE={e['SQL_DATABASE']};"
        f"UID={e['SQL_USER']};PWD={e['SQL_PASSWORD']};TrustServerCertificate=yes;",
        timeout=120,
    )
    cur = cn.cursor()
    companies = list_companies(cur)
    print(f"empresas con Purchase Line: {len(companies)}")

    date_cols_line = [
        "Expected Receipt Date",
        "Planned Receipt Date",
        "Order Date",
        "Requested Receipt Date",
        "Promised Receipt Date",
    ]
    ext_date_cols = [
        "Fecha Fijación$366ac4b9-199a-4725-a5f2-9bead2fe08b5",
        "Fecha Inclusión$366ac4b9-199a-4725-a5f2-9bead2fe08b5",
    ]
    ext_dt_cols = [
        "Fecha Recepción$366ac4b9-199a-4725-a5f2-9bead2fe08b5",
    ]
    enviado_col = "Enviado a Taller$366ac4b9-199a-4725-a5f2-9bead2fe08b5"

    total_hits = 0
    historico_candidates = 0
    for company in companies:
        pl = f"{company}$Purchase Line${BC_APP}"
        ple = f"{company}$Purchase Line${BC_APP}$ext"
        cur.execute("SELECT 1 FROM sys.tables WHERE name = ?", pl)
        if not cur.fetchone():
            continue
        cols = column_map(cur, pl)
        ext_cols = column_map(cur, ple) if True else {}

        cur.execute("SELECT 1 FROM sys.tables WHERE name = ?", ple)
        has_ext = cur.fetchone() is not None
        if has_ext:
            ext_cols = column_map(cur, ple)

        where_parts = [f"l.{br('Enviado a Taller$366ac4b9-199a-4725-a5f2-9bead2fe08b5')} = 1"]
        if enviado_col.replace("$366ac4b9-199a-4725-a5f2-9bead2fe08b5", "") + "$366ac4b9-199a-4725-a5f2-9bead2fe08b5" not in cols:
            # ext only
            if not has_ext or enviado_col not in ext_cols:
                continue
            join_ext = "inner"
        else:
            join_ext = "left"

        bad_checks: list[str] = []
        for c in date_cols_line:
            if c in cols:
                bad_checks.append(bad_date_sql(f"l.{c}"))
        if has_ext:
            for c in ext_date_cols:
                if c in ext_cols:
                    bad_checks.append(bad_date_sql(f"x.{c}"))
            for c in ext_dt_cols:
                if c in ext_cols:
                    cbr = br(c)
                    bad_checks.append(
                        f"(x.{cbr} IS NOT NULL AND x.{cbr} > '{BC_MIN_DT}' AND "
                        f"(CONVERT(date, x.{cbr}) < '{BC_MIN}' OR CONVERT(date, x.{cbr}) > '{BC_MAX}'))"
                    )

        if not bad_checks:
            continue

        env_on_base = "Enviado a Taller$366ac4b9-199a-4725-a5f2-9bead2fe08b5" in cols
        if env_on_base:
            env_pred = f"l.{br('Enviado a Taller$366ac4b9-199a-4725-a5f2-9bead2fe08b5')} = 1"
        else:
            env_pred = f"x.{br(enviado_col)} = 1"

        sql = f"""
        SELECT TOP 50
            ? AS empresa,
            l.[Document Type], RTRIM(l.[Document No_]), l.[Line No_],
            l.[Expected Receipt Date],
            x.{br('Fecha Fijación$366ac4b9-199a-4725-a5f2-9bead2fe08b5')},
            x.{br('Fecha Inclusión$366ac4b9-199a-4725-a5f2-9bead2fe08b5')},
            x.{br('Fecha Recepción$366ac4b9-199a-4725-a5f2-9bead2fe08b5')}
        FROM {br(pl)} l
        """
        if has_ext:
            sql += f"""
        INNER JOIN {br(ple)} x
          ON x.[Document Type] = l.[Document Type]
         AND x.[Document No_] = l.[Document No_]
         AND x.[Line No_] = l.[Line No_]
         AND x.[$systemId] = l.[$systemId]
        """
        sql += f" WHERE {env_pred} AND ({' OR '.join(bad_checks)})"

        select_cols = [
            "Expected Receipt Date",
            "Fecha Fijación$366ac4b9-199a-4725-a5f2-9bead2fe08b5",
            "Fecha Inclusión$366ac4b9-199a-4725-a5f2-9bead2fe08b5",
            "Fecha Recepción$366ac4b9-199a-4725-a5f2-9bead2fe08b5",
        ]
        # simplify - only query if ext has fecha columns
        if not has_ext:
            continue
        try:
            cur.execute(sql, company)
        except pyodbc.Error as ex:
            print(f"-- error {company}: {ex}")
            continue
        rows = cur.fetchall()
        if rows:
            print(f"\n=== {company} fechas inválidas ({len(rows)}) ===")
            for r in rows:
                print(r)
                total_hits += 1

        # histórico: recepción < hoy y <> 0DT
        fr = br("Fecha Recepción$366ac4b9-199a-4725-a5f2-9bead2fe08b5")
        cur.execute(
            f"""
            SELECT COUNT(*)
            FROM {br(pl)} l
            INNER JOIN {br(ple)} x ON x.[Document Type]=l.[Document Type]
              AND x.[Document No_]=l.[Document No_] AND x.[Line No_]=l.[Line No_]
              AND x.[$systemId]=l.[$systemId]
            WHERE x.{br(enviado_col)} = 1
              AND x.{fr} > '{BC_MIN_DT}'
              AND CONVERT(date, x.{fr}) < CAST(GETDATE() AS date)
            """,
        )
        historico_candidates += cur.fetchone()[0]

    print(f"\nTotal filas con fecha inválida en SQL: {total_hits}")
    print(f"Líneas candidatas modo histórico (recepción < hoy): {historico_candidates}")

    # Order Date inválida en cabeceras de líneas enviado taller
    for company in companies:
        ph = f"{company}$Purchase Header${BC_APP}"
        pl = f"{company}$Purchase Line${BC_APP}"
        ple = f"{company}$Purchase Line${BC_APP}$ext"
        cur.execute("SELECT 1 FROM sys.tables WHERE name IN (?, ?)", ph, pl)
        if not cur.fetchone():
            continue
        cur.execute(
            f"""
            SELECT TOP 10 ? , RTRIM(h.[No_]), h.[Order Date], h.[Document Date]
            FROM {br(ph)} h
            WHERE h.[Document Type]=2 AND h.[Order Date] IS NOT NULL
              AND (h.[Order Date] < '{BC_MIN}' OR h.[Order Date] > '{BC_MAX}')
              AND EXISTS (
                SELECT 1 FROM {br(pl)} l
                INNER JOIN {br(ple)} x ON x.[Document Type]=l.[Document Type]
                  AND x.[Document No_]=l.[Document No_] AND x.[Line No_]=l.[Line No_]
                  AND x.[$systemId]=l.[$systemId]
                WHERE l.[Document Type]=h.[Document Type] AND l.[Document No_]=h.[No_]
                  AND x.{br(enviado_col)} = 1
              )
            """,
            company,
        )
        for r in cur.fetchall():
            print("header order date bad:", r)

    cn.close()


if __name__ == "__main__":
    main()