"""Review, correct and requeue enrichments without modifying original poems."""
import argparse
import json
from pathlib import Path
from .storage import connect, validate
from .search import refresh_one

def init(db):
    db.execute("""CREATE TABLE IF NOT EXISTS review_history(
      seq INTEGER PRIMARY KEY, id TEXT NOT NULL REFERENCES source(id),
      action TEXT NOT NULL, old_payload TEXT NOT NULL, old_model TEXT NOT NULL,
      old_version TEXT NOT NULL, old_status TEXT NOT NULL,
      changed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)""")
    db.commit()

def records(db, status="unreviewed", limit=30):
    if status not in ("unreviewed","approved","rejected","all") or not 1<=limit<=500:
        raise ValueError("invalid review filter")
    sql="SELECT s.id,s.dynasty,s.author,s.title,s.content,e.payload,e.model,e.prompt_version,e.review_status FROM source s JOIN enrichment e ON s.id=e.id"
    params=[] 
    if status!="all": sql+=" WHERE e.review_status=?"; params.append(status)
    for row in db.execute(sql+" ORDER BY s.id LIMIT ?",(*params,limit)):
        yield dict(zip(("id","dynasty","author","title","content","payload","model","prompt_version","review_status"),(*row[:5],json.loads(row[5]),*row[6:])))

def change(db, ident, action, payload=None):
    if action not in ("approved","rejected","edit","requeue"):
        raise ValueError("invalid action")
    init(db)
    db.execute("BEGIN IMMEDIATE")
    try:
        if db.execute("SELECT 1 FROM sqlite_master WHERE name='appreciation_inflight'").fetchone() and db.execute("SELECT 1 FROM appreciation_inflight WHERE poem_id=?",(ident,)).fetchone():
            raise ValueError("appreciation is in progress")
        row=db.execute("SELECT s.id,s.dynasty,s.author,s.title,s.content,e.payload,e.model,e.prompt_version,e.review_status FROM source s JOIN enrichment e ON s.id=e.id WHERE s.id=?",(ident,)).fetchone()
        if row is None: raise ValueError("unknown enrichment")
        if action=="edit":
            if not isinstance(payload,dict): raise ValueError("missing payload")
            if "id" in payload and payload["id"]!=ident: raise ValueError("id mismatch")
            clean=validate(dict(payload,id=ident),dict(zip(("id","dynasty","author","title","content"),row[:5])))
        db.execute("INSERT INTO review_history(id,action,old_payload,old_model,old_version,old_status) VALUES(?,?,?,?,?,?)",(ident,action,*row[5:]))
        if action=="requeue": db.execute("DELETE FROM enrichment WHERE id=?",(ident,))
        elif action=="edit": db.execute("UPDATE enrichment SET payload=?,review_status='unreviewed' WHERE id=?",(json.dumps(clean,ensure_ascii=False),ident))
        else: db.execute("UPDATE enrichment SET review_status=? WHERE id=?",(action,ident))
        if action in ("edit","rejected","requeue") and db.execute("SELECT 1 FROM sqlite_master WHERE name='appreciation_invalidation'").fetchone():
            seq=db.execute("SELECT COALESCE(MAX(seq),0) FROM appreciation_cache WHERE poem_id=?",(ident,)).fetchone()[0]
            db.execute("INSERT INTO appreciation_invalidation VALUES(?,?) ON CONFLICT(poem_id) DO UPDATE SET through_seq=MAX(through_seq,excluded.through_seq)",(ident,seq))
        refresh_one(db,ident)
        db.commit()
    except BaseException:
        db.rollback(); raise

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",default="poetryatlas.db")
    sub=p.add_subparsers(dest="cmd",required=True)
    ls=sub.add_parser("list"); ls.add_argument("--status",default="unreviewed"); ls.add_argument("--limit",type=int,default=30)
    for name in ("approved","rejected","edit","requeue"):
        s=sub.add_parser(name); s.add_argument("id")
        if name=="edit": s.add_argument("file")
    a=p.parse_args()
    db=connect(a.db)
    try:
        if a.cmd=="list": print(json.dumps(list(records(db,a.status,a.limit)),ensure_ascii=False,indent=2))
        else: change(db,a.id,a.cmd,json.loads(Path(a.file).read_text(encoding="utf-8")) if a.cmd=="edit" else None)
    finally: db.close()

if __name__=="__main__": main()
