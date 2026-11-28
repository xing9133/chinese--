"""PoetryAtlas sidecar storage; Python 3.10+, standard library only."""
import hashlib
import json
import sqlite3
import unicodedata

FIELDS = ("translation", "summary", "emotions", "themes", "scenes", "imagery", "modern_examples", "quotes")
LIST_FIELDS = FIELDS[2:]

def normalize(value):
    if not isinstance(value, str):
        raise ValueError("source fields must be strings")
    return " ".join(unicodedata.normalize("NFC", value).split())

def fingerprint(poem):
    values = [normalize(poem[k]) for k in ("dynasty", "author", "title", "content")]
    if not values[-1]:
        raise ValueError("empty poem")
    return hashlib.sha256(json.dumps(values, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()

def connect(path):
    db = sqlite3.connect(path, timeout=30)
    db.execute("PRAGMA foreign_keys=ON")
    db.execute("PRAGMA journal_mode=WAL")
    db.executescript("""
    CREATE TABLE IF NOT EXISTS source (
      id TEXT PRIMARY KEY, dynasty TEXT NOT NULL, author TEXT NOT NULL,
      title TEXT NOT NULL, content TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS source_title_author ON source(title,author);
    CREATE TABLE IF NOT EXISTS enrichment (
      id TEXT PRIMARY KEY REFERENCES source(id), payload TEXT NOT NULL,
      model TEXT NOT NULL, prompt_version TEXT NOT NULL,
      review_status TEXT NOT NULL DEFAULT 'unreviewed',
      created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    );
    """)
    return db

def import_poems(db, rows):
    count = 0
    with db:
        for poem in rows:
            key = fingerprint(poem)
            cur = db.execute("INSERT OR IGNORE INTO source VALUES (?,?,?,?,?)",
                (key, *(poem[k] for k in ("dynasty", "author", "title", "content"))))
            count += cur.rowcount
    return count

def pending(db, limit):
    return [dict(zip(("id","dynasty","author","title","content"), row))
            for row in db.execute("SELECT s.* FROM source s LEFT JOIN enrichment e ON s.id=e.id WHERE e.id IS NULL ORDER BY s.id LIMIT ?", (limit,))]

def validate(item, poem):
    if not isinstance(item, dict) or item.get("id") != poem["id"]:
        raise ValueError("invalid id")
    for field in FIELDS[:2]:
        if not isinstance(item.get(field), str) or not item[field].strip():
            raise ValueError("invalid "+field)
    for field in LIST_FIELDS:
        if not isinstance(item.get(field), list) or any(not isinstance(v,str) or not v.strip() for v in item[field]):
            raise ValueError("invalid "+field)
    if any(normalize(q) not in normalize(poem["content"]) for q in item["quotes"]):
        raise ValueError("quote not present in source")
    return {k:item[k] for k in FIELDS}

def save(db, item, poem, model, version):
    data = validate(item, poem)
    with db:
        db.execute("INSERT OR IGNORE INTO enrichment(id,payload,model,prompt_version) VALUES(?,?,?,?)",
                   (poem["id"],json.dumps(data,ensure_ascii=False),model,version))
