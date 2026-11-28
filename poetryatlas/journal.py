"""Private local journal and transparent, collection-based literary preferences."""
import json
from datetime import date
from collections import Counter
from .collection import init as init_collection
from .seek import verified_quote

def init(db):
    init_collection(db)
    db.execute("""CREATE TABLE IF NOT EXISTS poetry_journal(
       id INTEGER PRIMARY KEY, day TEXT NOT NULL,
       title TEXT NOT NULL, body TEXT NOT NULL,
       poem_id TEXT REFERENCES source(id), quote TEXT NOT NULL DEFAULT '',
       updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)""")
    db.execute("CREATE INDEX IF NOT EXISTS journal_day ON poetry_journal(day DESC,id DESC)")
    db.commit()

def save_entry(db,day,title,body,poem_id=None,quote="",entry_id=None):
    if not all(isinstance(v,str) for v in (day,title,body,quote)):
        raise ValueError("invalid journal fields")
    if date.fromisoformat(day).isoformat()!=day or len(title)>120 or len(body)>10000 or len(quote)>300:
        raise ValueError("invalid date or field length")
    if not title.strip() and not body.strip() and not poem_id:
        raise ValueError("empty entry")
    init(db)
    with db:
        if poem_id:
            row=db.execute("SELECT content FROM source WHERE id=?",(poem_id,)).fetchone()
            if row is None: raise ValueError("unknown poem")
            if quote:
                quote=verified_quote(quote,row[0])
                if quote is None: raise ValueError("quote not in source")
        elif quote: raise ValueError("quote requires linked poem")
        if entry_id is None:
            cur=db.execute("INSERT INTO poetry_journal(day,title,body,poem_id,quote) VALUES(?,?,?,?,?)",(day,title.strip(),body,poem_id or None,quote))
            return cur.lastrowid
        cur=db.execute("UPDATE poetry_journal SET day=?,title=?,body=?,poem_id=?,quote=?,updated_at=CURRENT_TIMESTAMP WHERE id=?",(day,title.strip(),body,poem_id or None,quote,entry_id))
        if cur.rowcount!=1: raise ValueError("unknown entry")
        return entry_id

def delete_entry(db,entry_id):
    init(db)
    with db:
        db.execute("DELETE FROM poetry_journal WHERE id=?",(entry_id,))

def entries(db,limit=30,offset=0):
    if not 1<=limit<=100 or not 0<=offset<=10000000: raise ValueError("invalid pagination")
    init(db)
    cols=("id","day","title","body","poem_id","quote","poem_title","author")
    return [dict(zip(cols,r)) for r in db.execute("""SELECT j.id,j.day,j.title,j.body,j.poem_id,j.quote,s.title,s.author
    FROM poetry_journal j LEFT JOIN source s ON s.id=j.poem_id
    ORDER BY j.day DESC,j.id DESC LIMIT ? OFFSET ?""",(limit,offset))]

def profile(db):
    init(db)
    authors=Counter(); dynasties=Counter(); categories=Counter(); themes=Counter()
    total=0
    for author,dynasty,category,payload,status in db.execute("""SELECT s.author,s.dynasty,c.category,e.payload,e.review_status
       FROM personal_collection c JOIN source s ON s.id=c.poem_id
       LEFT JOIN enrichment e ON s.id=e.id"""):
        total+=1
        if author: authors[author]+=1
        if dynasty: dynasties[dynasty]+=1
        if category: categories[category]+=1
        if payload and status=="approved":
            p=json.loads(payload)
            themes.update(set(t for t in p.get("themes",[]) if isinstance(t,str) and t))
    return dict(total=total,authors=authors.most_common(10),dynasties=dynasties.most_common(10),
                categories=categories.most_common(10),approved_themes=themes.most_common(10),
                journal_count=db.execute("SELECT COUNT(*) FROM poetry_journal").fetchone()[0])

def recommendations(db,limit=10):
    if not 1<=limit<=50: raise ValueError("invalid limit")
    p=profile(db)
    authors=[name for name,_ in p["authors"][:5]]
    if not authors: return []
    marks=",".join("?" for _ in authors)
    rows=db.execute(f"""SELECT s.id,s.title,s.author,s.dynasty,s.content
         FROM source s WHERE s.author IN ({marks})
         AND NOT EXISTS(SELECT 1 FROM personal_collection c WHERE c.poem_id=s.id)
         ORDER BY s.id LIMIT ?""",(*authors,limit*10)).fetchall()
    # Round robin among preferred authors; no psychological inference.
    groups={a:[] for a in authors}
    for r in rows: groups[r[2]].append(r)
    result=[]
    while len(result)<limit and any(groups.values()):
        for author in authors:
            if groups[author] and len(result)<limit:
                r=groups[author].pop(0)
                result.append(dict(zip(("id","title","author","dynasty","content"),r),reason="你收藏过这位作者的作品"))
    return result
