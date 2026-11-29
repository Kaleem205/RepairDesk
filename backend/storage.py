import json
import sqlite3
from contextlib import contextmanager
from pathlib import Path
from uuid import uuid4

DATABASE_PATH = Path(__file__).resolve().parent.parent / "data" / "repairdesk.sqlite3"


@contextmanager
def open_database():
    DATABASE_PATH.parent.mkdir(parents=True, exist_ok=True)
    connection = sqlite3.connect(DATABASE_PATH)

    try:
        connection.execute("""
            CREATE TABLE IF NOT EXISTS analyses (
                id TEXT PRIMARY KEY,
                result_json TEXT NOT NULL
            )
        """)
        yield connection
        connection.commit()
    finally:
        connection.close()


def save_analysis(result):
    analysis_id = str(uuid4())
    saved_result = {**result, "id": analysis_id}

    with open_database() as connection:
        connection.execute(
            "INSERT INTO analyses (id, result_json) VALUES (?, ?)",
            (analysis_id, json.dumps(saved_result)),
        )

    return saved_result


def get_analysis(analysis_id):
    with open_database() as connection:
        row = connection.execute(
            "SELECT result_json FROM analyses WHERE id = ?",
            (analysis_id,),
        ).fetchone()

    return json.loads(row[0]) if row else None