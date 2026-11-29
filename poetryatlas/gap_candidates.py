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
        auto_seeds={t:{} for t in GAPS}
        for row in preset['records']:
            if row['topic'] in auto_seeds:
                poem=originals[row['source_id']]
                auto_seeds[row['topic']][(poem['author'],poem['title'])]=poem['content']
        for t in GAPS:
            found={}
            for ident in sorted(topics[t]):
                rec=records[ident]
                for pid,raw in db.execute("SELECT p.id,p.content FROM poems_zh_hans p JOIN authors_zh_hans a ON a.id=p.author_id WHERE p.title=? AND a.name=? ORDER BY p.id",(rec["title"],rec["author"])):
                    if normalize(rec["quote"]) not in normalize("".join(json.loads(raw))):continue
                    item=v.execute("SELECT vector FROM vectors WHERE id=?",(pid,)).fetchone()
                    if item:found[pid]=normalized_vector(item[0])
            auto={}
            for (author,title),body in auto_seeds[t].items():
                for pid,raw in db.execute("SELECT p.id,p.content FROM poems_zh_hans p JOIN authors_zh_hans a ON a.id=p.author_id WHERE p.title=? AND a.name=? ORDER BY p.id",(title,author)):
                    if "\n".join(json.loads(raw))!=body:continue
                    item=v.execute("SELECT vector FROM vectors WHERE id=?",(pid,)).fetchone()
                    if item and pid not in found:auto[pid]=normalized_vector(item[0])
                    break
            # Keep baseline and automatic seeds separate; do not label either as new human approval.
            vectors=[]
            for group in (found,auto):
                if group:
                    centroid=np.mean(list(group.values()),axis=0)
                    norm=np.linalg.norm(centroid)
                    if norm>0:vectors.append(centroid/norm)
            # Individual baseline anchors avoid averaging away distinct meanings.
            vectors.extend(list(found.values())[:16])
            if vectors:anchors[t]=(vectors,len(found),len(auto))
        if not anchors:raise ValueError("No verified seed works for gap topics")
        keys=list(anchors)
        all_vectors=[];slices={}
        for t in keys:
            start=len(all_vectors);all_vectors.extend(anchors[t][0]);slices[t]=slice(start,len(all_vectors))
        matrix=np.stack(all_vectors)
        best={t:[] for t in keys}
        caps={t:12000 if t=="宽容待人" else 4000 for t in keys}
        import heapq
        cur=v.execute("SELECT id,vector FROM vectors ORDER BY id")
        while batch:=cur.fetchmany(4096):
            data=np.stack([normalized_vector(blob) for _,blob in batch])
            sims=data@matrix.T
            for t in keys:
                heap=best[t]
                scores=sims[:,slices[t]].max(axis=1)
                for i,(pid,_) in enumerate(batch):
                    entry=(float(scores[i]),-pid)
                    if len(heap)<caps[t]:heapq.heappush(heap,entry)
                    elif entry>heap[0]:heapq.heapreplace(heap,entry)
        output=[];summary={}
        for t in GAPS:
            if t not in anchors:
                summary[t]={"anchor_count":0,"candidates":0,"reason":"no verified seed vectors"};continue
            known=set(excluded[t]);quotes=set()
            rows=[];semantic_only=[]
            # Extra review clues, not new automatically accepted preset rules.
            review_terms={"宽容待人":["恕己","责己","责人","容过","赦过","宥过","恕过","释怨","忘怨","释嫌","前嫌","不念恶","无宿怨","成人之美","不以人过","与人无争","宽其","宽大","仁厚","厚德","推己","反求诸己","大度","容纳","相容","忍让","原谅","恕其","勿责","不责","莫怨","莫责","待人","人非圣贤","人孰无过"],"面对流言":[],"坚持初心":[]}
            words=sorted(set(rules[t]+review_terms[t]))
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
                    score=preset_score(q,title,words,bool(classic))
                    if score:possible.append((score,q))
                # Only tolerance gets a small semantic-only review queue. Show the entire
                # short original, never select an unrelated sentence or call it an approved excerpt.
                if not possible:
                    if t!="宽容待人" or len(semantic_only)>=60 or not 8<=len(normalize(body))<=120 or len(body)>500 or any(c in body for c in "□�"):continue
                    score,quote=0,body
                else:score,quote=max(possible,key=lambda x:x[0])
                if normalize(quote) in quotes:continue
                known.add((author,title));quotes.add(normalize(quote))
                poem=dict(title=title,author=author,dynasty=dynasty,content=body)
                candidate=dict(topic=t,source_id=fingerprint(poem),upstream_id=pid,title=title,author=author,dynasty=dynasty,quote=quote,score=score,document_similarity=round(sim,6),matched_terms=[w for w in words if len(w)>=2 and w in quote],full_text=body,approved=False,selection="lexical_clue" if score else "whole_poem_semantic_only")
                if score:rows.append(candidate)
                else:semantic_only.append(candidate)
                if len(rows)>=100:break
            output.extend(rows+semantic_only)
            summary[t]={"baseline_anchors":anchors[t][1],"automatic_anchors":anchors[t][2],"scan_top":caps[t],"lexical_candidates":len(rows),"semantic_only":len(semantic_only),"candidates":len(rows)+len(semantic_only),"existing":preset["coverage"][t]["total"],"approved":0}
        out=Path(a.output);out.mkdir(parents=True,exist_ok=True)
        (out/"review.html").write_text(review_html(output),encoding="utf-8")
        (out/"candidates.json").write_text(json.dumps(output,ensure_ascii=False,indent=2),encoding="utf-8")
        report={"mode":"multi_anchor_document_review_only","fingerprint":meta["fingerprint"],"topics":summary,"approved":0}
        (out/"summary.json").write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf-8")
        print(json.dumps(report,ensure_ascii=False))

if __name__=="__main__":main()
