"""Private, local poetry collections; never retain search prompts automatically."""
from .seek import verified_quote

def init(db):
    db.execute("""CREATE TABLE IF NOT EXISTS personal_collection(
        poem_id TEXT PRIMARY KEY REFERENCES source(id),
        quote TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        saved_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)""")
    db.commit()

def add(db, ident, quote="", category="", note=""):
    if not all(isinstance(v,str) for v in (ident,quote,category,note)):
        raise ValueError("invalid collection fields")
    if len(category)>60 or len(note)>2000 or len(quote)>300:
        raise ValueError("collection fields too long")
    init(db)
    row=db.execute("SELECT content FROM source WHERE id=?",(ident,)).fetchone()
    if row is None: raise ValueError("unknown poem")
    if quote:
        quote=verified_quote(quote,row[0])
        if quote is None: raise ValueError("quote not found in source")
    with db:
        db.execute("INSERT OR IGNORE INTO personal_collection(poem_id,quote,category,note) VALUES(?,?,?,?)",
                   (ident,quote,category.strip(),note))

def edit(db,ident,category,note):
    if not isinstance(category,str) or not isinstance(note,str) or len(category)>60 or len(note)>2000:
        raise ValueError("invalid collection fields")
    init(db)
    with db:
        cur=db.execute("UPDATE personal_collection SET category=?,note=? WHERE poem_id=?",(category.strip(),note,ident))
        if cur.rowcount!=1: raise ValueError("unknown favorite")

def remove(db,ident):
    init(db)
    with db: db.execute("DELETE FROM personal_collection WHERE poem_id=?",(ident,))

def entries(db,query="",limit=100,offset=0):
    if not isinstance(query,str) or len(query)>200 or not 1<=limit<=500 or offset<0:
        raise ValueError("invalid filter")
    init(db)
    cols=("id","title","author","dynasty","content","quote","category","note","saved_at")
    rows=db.execute("""SELECT s.id,s.title,s.author,s.dynasty,s.content,c.quote,c.category,c.note,c.saved_at
        FROM personal_collection c JOIN source s ON s.id=c.poem_id
        WHERE ?='' OR instr(s.title,?)>0 OR instr(s.author,?)>0 OR instr(s.content,?)>0
          OR instr(c.category,?)>0 OR instr(c.note,?)>0
        ORDER BY c.saved_at DESC,s.id LIMIT ? OFFSET ?""",(query,query,query,query,query,query,limit,offset))
    return [dict(zip(cols,r)) for r in rows]
