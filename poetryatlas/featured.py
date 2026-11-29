"""Build reproducible, explicitly unreviewed candidate exports or reviewed scene packs."""
import argparse
import hashlib
import json
import re
import sqlite3
from pathlib import Path
from collections import Counter, defaultdict
from .curate import candidates, normalize
from .auto_featured import select_auto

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
    if len(new)>10000 or len(links)>10000 or len(json.dumps(pack,ensure_ascii=False,separators=(",",":")).encode())>5*1024*1024:
        raise ValueError("pack exceeds Android limit; split review")
    return pack,originals,seen

def review_html(rows):
    # Standalone review page; no external scripts or network requests.
    data=json.dumps(rows,ensure_ascii=False).replace("<","\\u003c").replace(">","\\u003e").replace("&","\\u0026")
    return """<!doctype html><html lang="zh"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>诗境精选审核</title>
<style>body{font:16px system-ui;max-width:1000px;margin:24px auto;padding:12px;color:#293d33}header{position:sticky;top:0;background:#f5f4eb;padding:12px}article{border-bottom:1px solid #ccc;padding:12px}button,select,input{font:inherit;margin:4px;padding:6px}small{color:#666}p{white-space:pre-wrap}</style>
<header><h2>诗境 · 候选诗词审核</h2><p>逐条核对主题与原文；默认全部未批准。关闭页面前请导出审核记录。</p><select id="topic"></select><button id="prev">上一页</button><button id="next">下一页</button><button id="save">导出 reviewed.json</button><div id="status"></div></header><main id="list"></main>
<script id="data" type="application/json">"""+data+"""</script>
<script>
const rows=JSON.parse(document.getElementById('data').textContent);
const topic=document.getElementById('topic'),list=document.getElementById('list'),status=document.getElementById('status');
let page=0;
for(const name of new Set(rows.map(r=>r.topic))){const o=document.createElement('option');o.value=name;o.textContent=name;topic.append(o)}
function render(){list.replaceChildren();const items=rows.filter(r=>r.topic===topic.value);page=Math.max(0,Math.min(page,Math.ceil(items.length/20)-1));for(const r of items.slice(page*20,page*20+20)){
const a=document.createElement('article'),h=document.createElement('strong'),p=document.createElement('p'),meta=document.createElement('small'),label=document.createElement('label'),check=document.createElement('input');
h.textContent=r.author+'《'+r.title+'》';p.textContent=r.quote;meta.textContent='关键词：'+(r.matched_terms||[]).join('、')+' · 字词评分 '+r.score+(typeof r.document_similarity==='number'?' · 整首向量相似度 '+r.document_similarity.toFixed(3):'')+(r.selection==='whole_poem_semantic_only'?' · 仅整首语义候选，未找到明确字词线索':'');check.type='checkbox';check.checked=r.approved===true;check.onchange=()=>{r.approved=check.checked;update()};label.append(check,' 批准此主题关联');const details=document.createElement('details'),summary=document.createElement('summary'),full=document.createElement('p');summary.textContent='查看完整原文';full.textContent=r.full_text||'';details.append(summary,full);a.append(h,p,meta,details,label);list.append(a)}update()}
function update(){status.textContent='第 '+(page+1)+' 页 · 已批准 '+rows.filter(r=>r.approved===true).length+' / '+rows.length}
topic.onchange=()=>{page=0;render()};document.getElementById('prev').onclick=()=>{page--;render()};document.getElementById('next').onclick=()=>{page++;render()};
document.getElementById('save').onclick=()=>{const u=URL.createObjectURL(new Blob([JSON.stringify(rows.map(({full_text,...r})=>r),null,2)],{type:'application/json'}));const a=document.createElement('a');a.href=u;a.download='reviewed.json';a.click();setTimeout(()=>URL.revokeObjectURL(u),1000)};render();
</script></html>"""

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",required=True)
    p.add_argument("--output",required=True)
    p.add_argument("--limit",type=int,default=40)
    p.add_argument("--reviewed")
    p.add_argument("--auto",action="store_true")
    p.add_argument("--threshold",type=int,default=65)
    p.add_argument("--pack-id",default="featured-001")
    a=p.parse_args()
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,100}",a.pack_id): p.error("invalid pack id")
    if not 20<=a.limit<=100 or not 50<=a.threshold<=100: p.error("invalid limit or threshold")
    if a.auto and a.reviewed: p.error("choose one mode")
    root=Path(__file__).resolve().parent.parent
    records,topics=baseline(root)
    rules=json.loads((root/"poetryatlas/scene_rules.json").read_text(encoding="utf-8"))
    if set(rules)!=set(topics): raise ValueError("topic rules mismatch")
    out=Path(a.output)
    out.mkdir(parents=True,exist_ok=False)
    db=sqlite3.connect(Path(a.db).resolve().as_uri()+"?mode=ro",uri=True)
    try:
        if a.auto:
            rows=select_auto(db,candidates(db,rules,min(200,a.limit*3)),a.limit,a.threshold)
            # Internal selection flag only; output explicitly remains machine-ranked.
            counts=Counter(r["topic"] for r in rows)
            (out/"automatic-candidates.json").write_text(json.dumps(rows,ensure_ascii=False),encoding="utf-8")
            # Separate schema prevents accidental import as human-curated material.
            results=[dict(topic=r["topic"],source_id=r["source_id"],quote=r["quote"],score=r["auto_score"]) for r in rows]
            (out/"automatic-scenes.json").write_text(json.dumps(dict(format="poetryatlas-auto-scenes",version=1,records=results),ensure_ascii=False),encoding="utf-8")
            with (out/"automatic-originals.jsonl").open("w",encoding="utf-8") as f:
                for ident in sorted({r["source_id"] for r in rows}):
                    original=db.execute("SELECT id,dynasty,author,title,content FROM source WHERE id=?",(ident,)).fetchone()
                    f.write(json.dumps(dict(zip(("id","dynasty","author","title","content"),original)),ensure_ascii=False)+"\n")
            summary=dict(mode="automatic_unreviewed",threshold=a.threshold,associations=len(rows),distinct_source_records=len({r["source_id"] for r in rows}),by_topic={t:counts[t] for t in topics})
        elif a.reviewed:
            rows=json.loads(Path(a.reviewed).read_text(encoding="utf-8"))
            pack,originals,links=compile_pack(db,rows,records,topics,a.pack_id)
            if not links: raise ValueError("no new approved associations")
            (out/"featured-scenes.json").write_text(json.dumps(pack,ensure_ascii=False,separators=(",",":")),encoding="utf-8")
            with (out/"featured-originals.jsonl").open("w",encoding="utf-8") as f:
                for ident in sorted(originals): f.write(json.dumps(originals[ident],ensure_ascii=False)+"\n")
            summary=dict(mode="reviewed",new_excerpts=len(pack["records"]),new_associations=len(links),original_records=len(originals))
        else:
            rows=candidates(db,rules,a.limit)
            (out/"candidates.json").write_text(json.dumps(rows,ensure_ascii=False,indent=2),encoding="utf-8")
            review_rows=[]
            for row in rows:
                original=db.execute("SELECT content FROM source WHERE id=?",(row["source_id"],)).fetchone()
                review_rows.append(dict(row,full_text=original[0]))
            (out/"review.html").write_text(review_html(review_rows),encoding="utf-8")
            counts=Counter(r["topic"] for r in rows)
            summary=dict(mode="unreviewed",topics=len(topics),candidate_associations=len(rows),distinct_source_records=len({r["source_id"] for r in rows}),approved=0,by_topic={t:counts[t] for t in topics})
        (out/"manifest.json").write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding="utf-8")
        print(json.dumps(summary,ensure_ascii=False))
    finally: db.close()

if __name__=="__main__": main()
