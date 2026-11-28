"""Offline share cards and daily poetry from the imported corpus."""
import hashlib
import html
import re
import textwrap
from datetime import date
from .seek import verified_quote

THEMES={
    "ink":("#f3efe3","#293c35","#a13b36"),
    "jade":("#e0ebe3","#284d40","#95733d"),
    "night":("#182d39","#edf1e7","#c5a577"),
    "paper":("#fffaf0","#46372b","#a55439"),
}

def poem(db,ident):
    row=db.execute("SELECT id,title,author,dynasty,content FROM source WHERE id=?",(ident,)).fetchone()
    if row is None: raise ValueError("unknown poem")
    return dict(zip(("id","title","author","dynasty","content"),row))

def excerpt(row,quote=""):
    if quote:
        exact=verified_quote(quote,row["content"])
        if exact is None: raise ValueError("quote not in corpus")
        return exact
    # Choose consecutive original lines without generating or rewriting any poetry.
    original=row["content"].strip()
    parts=re.findall(r"[^。！？；\n]+[。！？；]?",original)
    if parts:
        choice=parts[0].strip()
        if len(choice)<=60: return choice
    return original[:60]

def daily(db,day=None):
    day=day or date.today().isoformat()
    if date.fromisoformat(day).isoformat()!=day: raise ValueError("invalid day")
    db.execute("""CREATE TABLE IF NOT EXISTS daily_poem(
        day TEXT PRIMARY KEY, poem_id TEXT NOT NULL REFERENCES source(id))""")
    db.commit()
    existing=db.execute("SELECT poem_id FROM daily_poem WHERE day=?",(day,)).fetchone()
    if existing: return poem(db,existing[0])
    # Prefer approved records when present; otherwise explore imported originals.
    approved="SELECT s.id FROM source s JOIN enrichment e ON e.id=s.id WHERE e.review_status='approved'"
    count=db.execute("SELECT COUNT(*) FROM ("+approved+")").fetchone()[0]
    sql=approved
    if not count:
        sql="SELECT id FROM source"
        count=db.execute("SELECT COUNT(*) FROM source").fetchone()[0]
    if not count: return None
    offset=int.from_bytes(hashlib.sha256(day.encode()).digest()[:8],"big")%count
    ident=db.execute(sql+" ORDER BY 1 LIMIT 1 OFFSET ?",(offset,)).fetchone()[0]
    with db:
        db.execute("INSERT OR IGNORE INTO daily_poem VALUES(?,?)",(day,ident))
    return poem(db,db.execute("SELECT poem_id FROM daily_poem WHERE day=?",(day,)).fetchone()[0])

def caption(row,quote="",note=""):
    if not isinstance(note,str) or len(note)>300: raise ValueError("invalid caption note")
    return (note.strip()+"\n\n" if note.strip() else "")+excerpt(row,quote)+"\n——"+row["dynasty"]+" · "+row["author"]+"《"+row["title"]+"》"

def render_svg(row,quote="",theme="ink",ratio="portrait"):
    if theme not in THEMES or ratio not in ("portrait","square"):
        raise ValueError("invalid card style")
    bg,fg,accent=THEMES[theme]
    width,height=1080,1440 if ratio=="portrait" else 1080
    text=excerpt(row,quote)
    if len(text)>120: raise ValueError("card excerpt too long")
    lines=[]
    for line in text.splitlines():
        lines.extend(textwrap.wrap(line,12,break_long_words=True,break_on_hyphens=False))
    if len(lines)>12: raise ValueError("card excerpt too long")
    top,bottom=245,height-300
    step=min(76,(bottom-top)/max(1,len(lines)-1))
    font=min(54,step*.74)
    y=(top+bottom-(len(lines)-1)*step)/2
    esc=html.escape
    def label(x,y,value,size,fill,anchor="middle"):
        # User/corpus text is escaped and cannot inject SVG elements.
        clean="".join(c for c in value if ord(c)>=32 or c in "\t\n\r")
        return f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-family="Noto Serif CJK SC, Songti SC, SimSun, serif" font-size="{size}" fill="{fill}">{esc(clean)}</text>'
    out=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
         f'<rect width="{width}" height="{height}" fill="{bg}"/>',
         f'<rect x="46" y="46" width="{width-92}" height="{height-92}" rx="6" fill="none" stroke="{accent}" stroke-width="2"/>',
         f'<circle cx="910" cy="185" r="55" fill="{accent}" opacity=".2"/>',
         f'<path d="M50 {height-170} L230 {height-300} L410 {height-185} L620 {height-340} L1030 {height-150} V{height-50} H50 Z" fill="{fg}" opacity=".08"/>',
         label(540,150,"诗 境",32,accent)]
    for i,line in enumerate(lines): out.append(label(540,y+i*step,line,font,fg))
    attribution=row["dynasty"]+" · "+row["author"]+"《"+row["title"]+"》"
    for i,line in enumerate(textwrap.wrap(attribution,25)):
        if i>=3: raise ValueError("attribution too long for card")
        out.append(label(540,height-220+i*38,line,28,fg))
    out.append(label(540,height-85,"POETRYATLAS",19,accent))
    return "".join(out)+"</svg>"
