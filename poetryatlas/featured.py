"""Build reproducible, explicitly unreviewed candidate exports or reviewed scene packs."""
import argparse
import hashlib
import json
import re
import sqlite3
from pathlib import Path
from collections import Counter, defaultdict
from .curate import candidates, normalize

def baseline(root):
    source=(root/"mobile/lib/scenes.dart").read_text(encoding="utf-8")
    pack=json.loads((root/"mobile/assets/scenes_expansion.json").read_text(encoding="utf-8"))
    records={}
    for m in re.finditer(r"'([^']+)':ClassicExcerpt\('([^']+)','([^']+)','([^']+)','([^']+)'\)",source):
        ident,dynasty,author,title,quote=m.groups()
        records[ident]=dict(id=ident,dynasty=dynasty,author=author,title=title,quote=quote)
    topics={m[1]:set(re.findall(r"'([^']+)'",m[2])) for m in re.finditer(r"Scene\('([^']+)',\[(.*?)\]\)",source)}
    for group in pack.get("groups",[]):
        for topic in group["topics"]: topics[topic]=set()
    for row in pack["records"]:
        records[row["id"]]=row
        for topic in row["topics"]: topics[topic].add(row["id"])
    for row in pack.get("links",[]):
        for topic in row["topics"]: topics[topic].add(row["id"])
    if not records or not topics or any(not ids<=records.keys() for ids in topics.values()):
        raise ValueError("invalid bundled catalog")
    return records,topics

def identity(row):
    return (row["author"].strip(),row["title"].strip(),normalize(row["quote"]))

def compile_pack(db, rows, records, topics, pack_id):
    """Only explicit boolean approval is accepted. Reuse existing IDs on collision."""
    known={identity(row):ident for ident,row in records.items()}
    new={}
    links=defaultdict(set)
    originals={}
    seen=set()
    for row in rows:
        if row.get("approved") is not True: continue
        topic=row["topic"]
        if topic not in topics: raise ValueError("unknown topic")
        original=db.execute("SELECT id,dynasty,author,title,content FROM source WHERE id=?",(row["source_id"],)).fetchone()
        if original is None: raise ValueError("missing source")
        poem=dict(zip(("id","dynasty","author","title","content"),original))
        if any(row[k]!=poem[k] for k in ("dynasty","author","title")): raise ValueError("metadata mismatch")
        quote=row["quote"]
        if not isinstance(quote,str) or not 4<=len(normalize(quote))<=120 or quote not in poem["content"]: raise ValueError("invalid source quote")
        if any(not poem[k].strip() or len(poem[k])>cap for k,cap in (("dynasty",40),("author",100),("title",250))): raise ValueError("metadata length")
        if len(quote)>500: raise ValueError("quote too long")
        key=identity(row)
        ident=known.get(key)
        if ident is None:
            ident="featured_"+hashlib.sha256(json.dumps(key,ensure_ascii=False,separators=(",",":")).encode()).hexdigest()[:32]
            if ident in records or ident in new: raise ValueError("ID collision")
            known[key]=ident
            new[ident]=dict(id=ident,author=row["author"],title=row["title"],dynasty=row["dynasty"],quote=quote,topics=[])
        if ident in topics[topic] or (topic,ident) in seen: continue
        seen.add((topic,ident))
        originals[poem["id"]]=poem
        if ident in new: new[ident]["topics"].append(topic)
        else: links[ident].add(topic)
    # Partition by topic to respect Android's per-record association and 5 MiB limits.
    # One pack is sufficient for <= 6000 candidates unless many links attach to one ID.
    if any(len(r["topics"])>100 for r in new.values()) or any(len(t)>100 for t in links.values()):
        raise ValueError("more than 100 associations for an excerpt; split review by topic")
    pack=dict(format="poetryatlas-scene-pack",version=1,id=pack_id,records=list(new.values()),links=[dict(id=i,topics=sorted(t)) for i,t in sorted(links.items())])
    if len(new)>10000 or len(links)>10000 or len(json.dumps(pack,ensure_ascii=False).encode())>5*1024*1024:
        raise ValueError("pack exceeds Android limit; split review")
    return pack,originals,seen

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",required=True)
    p.add_argument("--output",required=True)
    p.add_argument("--limit",type=int,default=40)
    p.add_argument("--reviewed")
    p.add_argument("--pack-id",default="featured-001")
    a=p.parse_args()
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,100}",a.pack_id): p.error("invalid pack id")
    root=Path(__file__).resolve().parent.parent
    records,topics=baseline(root)
    rules=json.loads((root/"poetryatlas/scene_rules.json").read_text(encoding="utf-8"))
    if set(rules)!=set(topics): raise ValueError("topic rules mismatch")
    out=Path(a.output)
    out.mkdir(parents=True,exist_ok=False)
    db=sqlite3.connect(Path(a.db).resolve().as_uri()+"?mode=ro",uri=True)
    try:
        if a.reviewed:
            rows=json.loads(Path(a.reviewed).read_text(encoding="utf-8"))
            pack,originals,links=compile_pack(db,rows,records,topics,a.pack_id)
            if not links: raise ValueError("no new approved associations")
            (out/"featured-scenes.json").write_text(json.dumps(pack,ensure_ascii=False,indent=2),encoding="utf-8")
            with (out/"featured-originals.jsonl").open("w",encoding="utf-8") as f:
                for ident in sorted(originals): f.write(json.dumps(originals[ident],ensure_ascii=False)+"\n")
            summary=dict(mode="reviewed",new_excerpts=len(pack["records"]),new_associations=len(links),original_records=len(originals))
        else:
            rows=candidates(db,rules,a.limit)
            (out/"candidates.json").write_text(json.dumps(rows,ensure_ascii=False,indent=2),encoding="utf-8")
            counts=Counter(r["topic"] for r in rows)
            summary=dict(mode="unreviewed",topics=len(topics),candidate_associations=len(rows),distinct_source_records=len({r["source_id"] for r in rows}),approved=0,by_topic={t:counts[t] for t in topics})
        (out/"manifest.json").write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding="utf-8")
        print(json.dumps(summary,ensure_ascii=False))
    finally: db.close()

if __name__=="__main__": main()
