"""Local Chinese lexical search over original and enriched poetry.
This is a lexical baseline, not a vector semantic model.
Rebuild explicitly after imports or review changes.
"""
import argparse
import json
import re
import unicodedata
from .storage import connect

COLUMNS=("original","translation","scenes","emotion","theme","imagery")
WEIGHTS=(2.0,2.5,2.5,1.5,1.0,0.5)

def terms(text):
    text=unicodedata.normalize("NFKC",text).lower()
    result=[]
    for word in re.findall(r"[\u3400-\u9fff]+|[a-z0-9]+",text):
        if re.fullmatch(r"[\u3400-\u9fff]+",word):
            result.extend(word)
            result.extend(word[i:i+2] for i in range(len(word)-1))
        else: result.append(word)
    return result

def joined(*values):
    return " ".join(x for v in values for x in ([v] if isinstance(v,str) else v or []) if isinstance(x,str))

def index_fields(title,author,content,payload,status):
    p=json.loads(payload) if payload and status!="rejected" else {}
    fields=[joined(title,author,content),joined(p.get("translation"),p.get("summary")),joined(p.get("scenes"),p.get("modern_examples")),joined(p.get("emotions")),joined(p.get("themes")),joined(p.get("imagery"))]
    return tuple(" ".join(terms(x)) for x in fields)

def refresh_one(db,ident):
    """Update an existing FTS index inside the caller's transaction."""
    if not db.execute("SELECT 1 FROM sqlite_master WHERE name='atlas_fts'").fetchone(): return False
    row=db.execute("SELECT s.title,s.author,s.content,e.payload,e.review_status FROM source s LEFT JOIN enrichment e ON s.id=e.id WHERE s.id=?",(ident,)).fetchone()
    if row is None: return False
    db.execute("DELETE FROM atlas_fts WHERE id=?",(ident,))
    db.execute("INSERT INTO atlas_fts VALUES(?,?,?,?,?,?,?)",(ident,*index_fields(*row)))
    return True

def rebuild(db):
    with db:
        db.execute("BEGIN IMMEDIATE")
        db.execute("DROP TABLE IF EXISTS atlas_fts")
        db.execute("CREATE VIRTUAL TABLE atlas_fts USING fts5(id UNINDEXED, original,translation,scenes,emotion,theme,imagery)")
        rows=db.execute("SELECT s.id,s.title,s.author,s.content,e.payload,e.review_status FROM source s LEFT JOIN enrichment e ON s.id=e.id")
        count=0
        for ident,title,author,content,payload,status in rows:
            db.execute("INSERT INTO atlas_fts VALUES(?,?,?,?,?,?,?)",(ident,*index_fields(title,author,content,payload,status)))
            count+=1
    return count

def search(db,query,limit=10):
    if not 1<=limit<=100: raise ValueError("invalid result limit")
    tokens=list(dict.fromkeys(terms(query[:500])))
    if not tokens: return []
    # FTS expression only contains normalized words, not user-controlled operators.
    expression=" OR ".join('"'+t+'"' for t in tokens[:256])
    rows=db.execute("""
      SELECT s.id,s.title,s.author,s.dynasty,s.content,e.payload,e.review_status,
             bm25(atlas_fts,0,2,2.5,2.5,1.5,1,.5) AS rank
      FROM atlas_fts JOIN source s ON s.id=atlas_fts.id
      LEFT JOIN enrichment e ON e.id=s.id
      WHERE atlas_fts MATCH ? ORDER BY rank,s.id LIMIT ?
      """,(expression,limit))
    result=[]
    for ident,title,author,dynasty,content,payload,status,rank in rows:
        result.append(dict(id=ident,title=title,author=author,dynasty=dynasty,content=content,
            enrichment=json.loads(payload) if payload and status!="rejected" else None,
            review_status=status,lexical_score=-rank))
    return result

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",default="poetryatlas.db")
    sub=p.add_subparsers(dest="cmd",required=True)
    sub.add_parser("rebuild")
    q=sub.add_parser("search"); q.add_argument("query"); q.add_argument("--limit",type=int,default=10)
    a=p.parse_args()
    db=connect(a.db)
    try:
        if a.cmd=="rebuild": print("Indexed",rebuild(db))
        else: print(json.dumps(search(db,a.query,a.limit),ensure_ascii=False,indent=2))
    finally: db.close()

if __name__=="__main__": main()
