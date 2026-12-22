"""Consulta solo lectura: Id GTask de Daniel Vallejo (API + BC UsuariosGtask)."""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

import pyodbc
import requests

INFORMES_ENV = Path(r"C:\Users\Andres\Source\Python\InformesPy\.env")
DB_ENV = Path(r"C:\Users\Andres\Source\Python\AgenteBc\db.local.env")

SEARCH = ("daniel", "vallejo")


def load_env(path: Path) -> None:
    if not path.is_file():
        return
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))


def matches(name_parts: list[str], *fields: str) -> bool:
    blob = " ".join((f or "") for f in fields).casefold()
    return all(p in blob for p in name_parts)


def gtask_api_search() -> list[dict]:
    load_env(INFORMES_ENV)
    base = os.environ.get("GTASK_API_URL", "https://gtasks-api.deploy.malla.es").rstrip("/")
    user = os.environ.get("GTASK_USERNAME", "")
    pwd = os.environ.get("GTASK_PASSWORD", "")
    if not user or not pwd:
        return [{"error": "Faltan GTASK_USERNAME/GTASK_PASSWORD en InformesPy/.env"}]
    s = requests.Session()
    r = s.post(
        f"{base}/user/login",
        json={"username": user, "password": pwd},
        timeout=30,
    )
    if r.status_code >= 400:
        return [{"error": f"Login GTask HTTP {r.status_code}"}]
    payload = r.json()
    token = payload.get("token") or payload.get("access_token")
    if not token:
        return [{"error": "GTask no devolvió token"}]
    r2 = s.get(
        f"{base}/users",
        headers={"Authorization": f"Bearer {token}", "Accept": "application/json"},
        timeout=120,
    )
    if r2.status_code >= 400:
        return [{"error": f"GET /users HTTP {r2.status_code}"}]
    body = r2.json() if r2.content else []
    if isinstance(body, dict):
        items = body.get("users") or body.get("items") or body.get("value") or []
    else:
        items = body
    hits = []
    for item in items or []:
        if not isinstance(item, dict):
            continue
        name = str(item.get("name") or item.get("nombre") or "")
        surname = str(item.get("surname") or item.get("apellidos") or item.get("apellido") or "")
        full = f"{name} {surname}".strip()
        username = str(item.get("username") or item.get("user") or "")
        email = str(item.get("email") or "")
        if matches(list(SEARCH), full, username, email, name, surname):
            hits.append(
                {
                    "source": "gtask_api",
                    "id": str(item.get("id") or item.get("_id") or ""),
                    "name": full or name,
                    "username": username,
                    "email": email,
                    "deleted": item.get("deleted"),
                }
            )
    return hits


def bc_usuarios_gtask_search() -> list[dict]:
    load_env(DB_ENV)
    server = os.environ.get("SQL_SERVER", "192.168.10.190")
    db = os.environ.get("SQL_DATABASE", "Malla2009")
    sql_user = os.environ.get("SQL_USER", "")
    sql_pwd = os.environ.get("SQL_PASSWORD", "")
    company = os.environ.get("BC_COMPANY", "Malla Publicidad")
    if not sql_user or not sql_pwd:
        return [{"error": "Faltan SQL_USER/SQL_PASSWORD en AgenteBc/db.local.env"}]
    cn = pyodbc.connect(
        f"DRIVER={{ODBC Driver 17 for SQL Server}};SERVER={server};DATABASE={db};"
        f"UID={sql_user};PWD={sql_pwd};TrustServerCertificate=yes",
        timeout=60,
    )
    cur = cn.cursor()
    pattern = f"{company}$UsuariosGtask"
    cur.execute(
        "SELECT name FROM sys.tables WHERE name LIKE ? ORDER BY name",
        (pattern,),
    )
    tables = [r[0] for r in cur.fetchall()]
    if not tables:
        return [{"error": f"No hay tabla {pattern}"}]
    main = tables[0]
    cur.execute(
        "SELECT c.name FROM sys.columns c "
        "JOIN sys.tables t ON t.object_id = c.object_id WHERE t.name = ?",
        (main,),
    )
    cols = {r[0] for r in cur.fetchall()}

    def pick(*candidates: str) -> str | None:
        for c in candidates:
            if c in cols:
                return c
        return None

    c_id = pick("Id Gtask", "Id_Gtask")
    c_nombre = pick("Nombre")
    c_apellido = pick("Apellido")
    c_email = pick("Email")
    if not c_id:
        return [{"error": f"Sin columna Id Gtask en {main}", "cols": sorted(cols)}]

    sel = [f"[{c_id}] AS id_gtask"]
    if c_nombre:
        sel.append(f"[{c_nombre}] AS nombre")
    if c_apellido:
        sel.append(f"[{c_apellido}] AS apellido")
    if c_email:
        sel.append(f"[{c_email}] AS email")
    where_parts = []
    params: list[str] = []
    for term in SEARCH:
        sub = []
        if c_nombre:
            sub.append(f"[{c_nombre}] LIKE ?")
            params.append(f"%{term}%")
        if c_apellido:
            sub.append(f"[{c_apellido}] LIKE ?")
            params.append(f"%{term}%")
        if sub:
            where_parts.append("(" + " OR ".join(sub) + ")")
    where_sql = " AND ".join(where_parts) if where_parts else "1=0"
    sql = f"SELECT {', '.join(sel)} FROM [{main}] WHERE {where_sql}"
    cur.execute(sql, params)
    hits = []
    for row in cur.fetchall():
        d = dict(zip([c.split(" AS ")[-1] for c in sel], row))
        hits.append({"source": "bc_usuarios_gtask", **d})
    cn.close()
    return hits


def main() -> int:
    api_hits = gtask_api_search()
    bc_hits = bc_usuarios_gtask_search()
    out = {"search": "Daniel Vallejo", "gtask_api": api_hits, "bc": bc_hits}
    print(json.dumps(out, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())