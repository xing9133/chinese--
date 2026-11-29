"""Retrieve review-only gap candidates with actual precomputed document vectors.
No cloud API, no generated verse, no claim of excerpt-level embedding or approval.
"""
import argparse
import hashlib
import json
import sqlite3
from pathlib import Path
import numpy as np
from .featured import baseline, review_html
from .preset import build, SENTENCE, preset_score
from .curate import normalize
from .storage import fingerprint

GAPS=("宽容待人","面对流言","坚持初心")

def normalized_vector(blob):
    v=np.frombuffer(blob,dtype=np.int8).astype(np.float32)
    if v.size!=1024: raise ValueError("wrong vector dimensions")
    norm=np.linalg.norm(v)
    if not norm: raise ValueError("zero vector")
    return v/norm

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--corpus",required=True);p.add_argument("--vectors",required=True)
    p.add_argument("--output",required=True)
    a=p.parse_args()
    root=Path(__file__).resolve().parent.parent
    records,topics=baseline(root)
    rules=json.loads((root/"mobile/assets/scene_rules.json").read_text(encoding="utf-8"))
    with sqlite3.connect(Path(a.corpus).resolve().as_uri()+"?mode=ro",uri=True) as db, sqlite3.connect(Path(a.vectors).resolve().as_uri()+"?mode=ro",uri=True) as v:
        # Use the actual current preset to exclude previously selected works.
        preset=build(db,root)
        originals={x["id"]:x for x in preset["originals"]}
        excluded={t:{(records[i]["author"],records[i]["title"]) for i in topics[t]} for t in GAPS}
        for row in preset["records"]:
            t=row["topic"]
            if t in excluded:
                poem=originals[row["source_id"]]
                excluded[t].add((poem["author"],poem["title"]))
        meta=dict(v.execute("SELECT key,value FROM meta"))
        anchors={}
        for t in GAPS:
            found={}
            for ident in sorted(topics[t]):
                rec=records[ident]
                for pid,raw in db.execute("SELECT p.id,p.content FROM poems_zh_hans p JOIN authors_zh_hans a ON a.id=p.author_id WHERE p.title=? AND a.name=? ORDER BY p.id",(rec["title"],rec["author"])):
                    if normalize(rec["quote"]) not in normalize("".join(json.loads(raw))):continue
                    item=v.execute("SELECT vector FROM vectors WHERE id=?",(pid,)).fetchone()
                    if item:found[pid]=normalized_vector(item[0])
            if found:
                centroid=np.mean(list(found.values()),axis=0)
                if np.linalg.norm(centroid)>0: anchors[t]=(centroid/np.linalg.norm(centroid),len(found))
        if not anchors:raise ValueError("No verified seed works for gap topics")
        keys=list(anchors)
        matrix=np.stack([anchors[t][0] for t in keys])
        best={t:[] for t in keys}
        import heapq
        cur=v.execute("SELECT id,vector FROM vectors ORDER BY id")
        while batch:=cur.fetchmany(4096):
            data=np.stack([normalized_vector(blob) for _,blob in batch])
            sims=data@matrix.T
            for j,t in enumerate(keys):
                heap=best[t]
                for i,(pid,_) in enumerate(batch):
                    entry=(float(sims[i,j]),-pid)
                    if len(heap)<600:heapq.heappush(heap,entry)
                    elif entry>heap[0]:heapq.heapreplace(heap,entry)
        output=[];summary={}
        for t in GAPS:
            if t not in anchors:
                summary[t]={"anchor_count":0,"candidates":0,"reason":"no verified seed vectors"};continue
            known=set(excluded[t]);quotes=set()
            rows=[]
            for sim,negid in sorted(best[t],reverse=True):
                pid=-negid
                item=db.execute("SELECT p.title,p.content,p.anthology,a.name,d.name FROM poems_zh_hans p LEFT JOIN authors_zh_hans a ON a.id=p.author_id LEFT JOIN dynasties_zh_hans d ON d.id=p.dynasty_id WHERE p.id=?",(pid,)).fetchone()
                if not item:continue
                title,raw,classic,author,dynasty=item
                if not all(isinstance(s,str) and s.strip() for s in (title,author,dynasty)):continue
                if (author,title) in known:continue
                body="\n".join(json.loads(raw))
                if len(body)>500000:continue
                # Rank whole poems by centroid; use explicit lexical clues only to propose a review excerpt.
                possible=[]
                for m in SENTENCE.finditer(body):
                    q=m.group().strip()
                    if len(q)>500 or not 4<=len(normalize(q))<=120:continue
                    score=preset_score(q,title,rules[t],bool(classic))
                    if score:possible.append((score,q))
                if not possible:continue
                score,quote=max(possible,key=lambda x:x[0])
                if normalize(quote) in quotes:continue
                known.add((author,title));quotes.add(normalize(quote))
                poem=dict(title=title,author=author,dynasty=dynasty,content=body)
                rows.append(dict(topic=t,source_id=fingerprint(poem),upstream_id=pid,title=title,author=author,dynasty=dynasty,quote=quote,score=score,document_similarity=round(sim,6),matched_terms=[w for w in rules[t] if w in quote],full_text=body,approved=False))
                if len(rows)>=100:break
            output.extend(rows)
            summary[t]={"anchor_count":anchors[t][1],"candidates":len(rows),"existing":preset["coverage"][t]["total"],"approved":0}
        out=Path(a.output);out.mkdir(parents=True,exist_ok=True)
        (out/"review.html").write_text(review_html(output),encoding="utf-8")
        (out/"candidates.json").write_text(json.dumps(output,ensure_ascii=False,indent=2),encoding="utf-8")
        report={"mode":"document_centroid_review_only","fingerprint":meta["fingerprint"],"topics":summary,"approved":0}
        (out/"summary.json").write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf-8")
        print(json.dumps(report,ensure_ascii=False))

if __name__=="__main__":main()
