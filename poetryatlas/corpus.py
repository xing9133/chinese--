"""Import verified upstream Chinese-poetry collection formats from a local checkout.

Preserves source script and punctuation. No network, no AI, no guessed dynasty.
Only the three explicitly supported collection families are scanned.
"""
import argparse
import hashlib
import json
import os
import re
from pathlib import Path
from .storage import connect, fingerprint

FAMILIES = (
    ("全唐诗", "poet.tang", "唐", "title"),
    ("全唐诗", "poet.song", "宋", "title"),
    ("宋词", "ci.song", "宋", "rhythmic"),
)

def files(root):
    for folder, prefix, dynasty, title_key in FAMILIES:
        paths = sorted((root / folder).glob(prefix + ".*.json"),
                       key=lambda p: (len(p.name), p.name))
        for path in paths:
            if re.fullmatch(re.escape(prefix) + r"\.\d+\.json", path.name):
                yield path, dynasty, title_key

def convert(raw, dynasty, title_key):
    if not isinstance(raw, dict):
        raise ValueError("record must be object")
    author, title, paras = raw.get("author"), raw.get(title_key), raw.get("paragraphs")
    if not all(isinstance(x, str) and x.strip() for x in (author, title)):
        raise ValueError("missing author or title")
    if not isinstance(paras, list) or not paras or any(not isinstance(x, str) for x in paras):
        raise ValueError("invalid paragraphs")
    body = "\n".join(paras)
    if not body.strip():
        raise ValueError("empty original")
    return dict(dynasty=dynasty, author=author, title=title, content=body)

def import_tree(db, root, *, max_files=0, revision="unknown"):
    root = Path(root)
    if max_files < 0:
        raise ValueError("negative file limit")
    db.execute("""CREATE TABLE IF NOT EXISTS corpus_origin(
        source_id TEXT NOT NULL REFERENCES source(id),
        collection_file TEXT NOT NULL, file_sha256 TEXT NOT NULL,
        row_index INTEGER NOT NULL, upstream_id TEXT NOT NULL,
        revision TEXT NOT NULL, tags TEXT NOT NULL,
        PRIMARY KEY(collection_file,file_sha256,row_index))""")
    db.commit()
    counts = dict(files=0, rows=0, inserted=0, rejected=0, duplicates=0)
    found = False
    for path, dynasty, key in files(root):
        if max_files and counts["files"] >= max_files:
            break
        found = True
        raw_bytes = path.read_bytes()
        digest = hashlib.sha256(raw_bytes).hexdigest()
        relative = path.relative_to(root).as_posix()
        records = json.loads(raw_bytes)
        if not isinstance(records, list):
            raise ValueError(f"not an array: {relative}")
        local = dict(rows=0, inserted=0, rejected=0, duplicates=0)
        with db:
            for i, raw in enumerate(records):
                local["rows"] += 1
                try:
                    poem = convert(raw, dynasty, key)
                    ident = fingerprint(poem)
                except (ValueError, TypeError):
                    local["rejected"] += 1
                    continue
                n = db.execute("INSERT OR IGNORE INTO source(id,dynasty,author,title,content) VALUES(?,?,?,?,?)",
                               (ident, *(poem[k] for k in ("dynasty","author","title","content")))).rowcount
                local["inserted"] += n
                local["duplicates"] += 1-n
                tags = raw.get("tags", [])
                if not isinstance(tags, list): tags = []
                tags = [t for t in tags if isinstance(t, str)]
                upstream_id = raw.get("id")
                db.execute("INSERT OR IGNORE INTO corpus_origin VALUES(?,?,?,?,?,?,?)",
                           (ident, relative, digest, i, upstream_id if isinstance(upstream_id,str) else "", revision,
                            json.dumps(tags,ensure_ascii=False)))
        counts["files"] += 1
        for k,v in local.items(): counts[k] += v
        print(relative, local, flush=True)
    if not found:
        raise ValueError("no supported corpus files found")
    return counts

def export_jsonl(db, output):
    """Atomic creation; never overwrite an existing corpus export."""
    output = Path(output)
    if output.exists(): raise FileExistsError(output)
    temporary = output.with_name(output.name + ".part")
    n = 0
    with temporary.open("x",encoding="utf-8") as f:
        try:
            for row in db.execute("SELECT id,dynasty,author,title,content FROM source ORDER BY id"):
                f.write(json.dumps(dict(zip(("id","dynasty","author","title","content"),row)),ensure_ascii=False,separators=(",",":"))+"\n")
                n += 1
        except BaseException:
            # Keep incomplete file visibly marked; never publish it as a corpus.
            raise
    # Exclusive hard link prevents a concurrent export from replacing output.
    os.link(temporary, output)
    temporary.unlink()
    return n

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",required=True)
    sub=p.add_subparsers(dest="action",required=True)
    i=sub.add_parser("import"); i.add_argument("root",type=Path); i.add_argument("--max-files",type=int,default=0);i.add_argument("--revision",default="unknown")
    e=sub.add_parser("export"); e.add_argument("output")
    a=p.parse_args()
    db=connect(a.db)
    try:
        result=import_tree(db,a.root,max_files=a.max_files,revision=a.revision) if a.action=="import" else {"exported":export_jsonl(db,a.output)}
        print(json.dumps(result,ensure_ascii=False))
    finally: db.close()

if __name__=="__main__": main()
