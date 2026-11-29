"""Build an install-ready, source-verified machine-selected preset from upstream SQLite.
Never modifies upstream or marks machine selection as human reviewed."""
import argparse
import hashlib
import json
import re
import sqlite3
from collections import Counter
from pathlib import Path
from .featured import baseline, identity
from .curate import normalize
from .storage import fingerprint
from .auto_featured import rank_score
import heapq

def preset_score(quote, title, words, classic=False):
    """Reward explicit title corroboration, never title-only matches."""
    base = rank_score({"quote": quote, "matched_terms": words}, classic)
    if not base:
        return 0
    matched = {word for word in words if len(word) >= 2 and word in quote}
    return min(100, base + 4) if any(word in title for word in matched) else base

# Only topics with measured gaps in V1.4 receive supplementary context candidates.
CONTEXT_TOPICS = frozenset([
  "面对流言",
  "宽容待人",
  "独善其身",
  "思念父母",
  "远行启程",
  "等待时机",
  "清晨闻鸟",
  "坚持初心",
  "共情与关怀",
  "开心",
  "自省反思",
  "人生遗憾",
  "期待",
  "遭遇挫折",
  "不争不抢",
  "得失随缘",
  "坚定信念",
  "保持本心",
  "山间花木",
  "不舍",
  "知足常乐",
  "受到委屈",
  "事业有成",
  "感伤",
  "山间访友",
  "品茶"
])
SENTENCE = re.compile(r"[^。！？；\n]+[。！？；]?")

def context_candidates(body, title, words, classic=False):
    """Adjacent original sentences with independent matched terms.
    No generated text, no single-word or title-only fallback.
    """
    previous = None
    for m in SENTENCE.finditer(body):
        text = m.group().strip()
        terms = {w for w in words if len(w) >= 2 and w in text}
        if previous and terms:
            old, old_terms = previous
            # Distinct, non-nested terms in adjacent sentences; don't count a
            # longer word and its substring as two independent clues.
            if any(x not in y and y not in x for x in old_terms for y in terms):
                quote = body[old.start():m.end()].strip()
                if len(quote) <= 500 and len(normalize(quote)) <= 120:
                    score = preset_score(quote, title, words, classic)
                    if score:
                        yield score, quote
        previous = (m, terms)

def choose_priority(rows, originals, baseline_records, target=1500, per_topic=15):
    """Choose globally distinct priority excerpts from verified existing rows.
    Not a new association, not human approval, not a change to the preset threshold.
    Round-robin topics, prefer concise complete excerpts and high scores.
    """
    seen={normalize(r["quote"]) for r in baseline_records.values()}
    groups={}
    def order(r):
        q=r["quote"]
        n=len(normalize(q))
        return (-int(8<=n<=40 and q.endswith(("。","！","？"))),-r["score"],abs(n-14),r["source_id"])
    for r in rows:
        p=originals[r["source_id"]]
        q=r["quote"]
        if q not in p["content"] or not 8<=len(normalize(q))<=60 or any(c in q for c in "□�"):
            continue
        groups.setdefault(r["topic"],[]).append(r)
    for items in groups.values():items.sort(key=order)
    positions={t:0 for t in groups}
    counts=Counter()
    authors={}
    selected=set()
    while len(selected)<target:
        changed=False
        for t,items in groups.items():
            if counts[t]>=per_topic:continue
            while positions[t]<len(items):
                r=items[positions[t]];positions[t]+=1
                q=normalize(r["quote"])
                author=originals[r["source_id"]]["author"]
                used=authors.setdefault(t,Counter())
                if q in seen or used[author]>=3:continue
                seen.add(q);used[author]+=1;counts[t]+=1
                selected.add((t,r["source_id"]))
                changed=True
                break
            if len(selected)>=target:break
        if not changed:break
    return selected,dict(counts)

def build(db, root, limit=50, threshold=65):
    records, topics = baseline(root)
    rules = json.loads((root / "mobile/assets/scene_rules.json").read_text(encoding="utf-8"))
    if set(rules) != set(topics):
        raise ValueError("topic mismatch")
    output = []
    originals = {}
    counts = {}
    for topic, words in rules.items():
        words = sorted({w for w in words if len(w) >= 2})
        known = {(records[i]["author"], records[i]["title"]) for i in topics[topic]}
        quota = max(0, limit - len(known))
        authors = Counter()
        pool = []
        context_pool = []
        if quota and words:
            clause = " OR ".join("instr(p.content,?)>0" for _ in words)
            sql = ("SELECT p.id,p.title,p.content,p.anthology,a.name,d.name FROM poems_zh_hans p "
                   "LEFT JOIN authors_zh_hans a ON a.id=p.author_id "
                   "LEFT JOIN dynasties_zh_hans d ON d.id=p.dynasty_id WHERE " + clause)
            for upstream_id,title,raw,classic,author,dynasty in db.execute(sql, words):
                if not all(isinstance(v,str) and v.strip() for v in (title,author,dynasty)):
                    continue
                if (author,title) in known or len(title)>250 or len(author)>100 or len(dynasty)>40:
                    continue
                try:
                    parts=json.loads(raw)
                except (ValueError,TypeError):
                    continue
                if not isinstance(parts,list) or not parts or not all(isinstance(v,str) for v in parts):
                    continue
                body="\n".join(parts)
                if len(body)>500000: continue
                best=None
                for m in SENTENCE.finditer(body):
                    quote=m.group().strip()
                    if len(quote)>500: continue
                    score=preset_score(quote,title,words,bool(classic))
                    if score>=threshold and (best is None or score>best[0]):
                        best=(score,quote)
                supplementary = None
                if best is None and topic in CONTEXT_TOPICS:
                    supplementary = max((item for item in context_candidates(body,title,words,bool(classic)) if item[0]>=threshold),default=None,key=lambda item:item[0])
                if best is None and supplementary is None: continue
                poem=dict(title=title,author=author,dynasty=dynasty,content=body)
                ident=fingerprint(poem)
                row=dict(poem,id=ident)
                chosen = best if best is not None else supplementary
                destination = pool if best is not None else context_pool
                item=(chosen[0],upstream_id,chosen[1],row)
                if len(destination)<limit*12: heapq.heappush(destination,item)
                elif item[:2]>destination[0][:2]: heapq.heapreplace(destination,item)
        selected=0
        quotes={normalize(records[i]["quote"]) for i in topics[topic]}
        ranked = sorted(pool,key=lambda x:(-x[0],x[1])) + sorted(context_pool,key=lambda x:(-x[0],x[1]))
        for score,_,quote,poem in ranked:
            key=(poem["author"],poem["title"])
            if key in known or normalize(quote) in quotes or authors[key[0]]>=max(3,limit//5):
                continue
            known.add(key); quotes.add(normalize(quote)); authors[key[0]]+=1
            originals[poem["id"]]=poem
            output.append(dict(topic=topic,source_id=poem["id"],quote=quote,score=score))
            selected+=1
            if selected>=quota: break
        counts[topic]=dict(existing=len(known)-selected,added=selected,total=len(known),target=limit)
        print(topic,counts[topic],flush=True)
    # Fixed source-ID/quote allowlist after AI contextual review of the actual
    # vector-audit candidate artifact. Not human approval; preserve lexical scores.
    # Never lower the global automatic threshold or pad gaps with unrelated works.
    supplements=json.loads((root/"poetryatlas/gap_context_review.json").read_text(encoding="utf-8"))
    gap_added=Counter()
    used={t:{(records[i]["author"],records[i]["title"]) for i in topics[t]} for t in topics}
    quotes={t:{normalize(records[i]["quote"]) for i in topics[t]} for t in topics}
    for r in output:
        poem=originals[r["source_id"]]
        used[r["topic"]].add((poem["author"],poem["title"]))
        quotes[r["topic"]].add(normalize(r["quote"]))
    # Real release supplements are only used at standard production settings;
    # callers using custom quotas or fixtures retain the original build behavior.
    if limit==50 and threshold==65:
        for t,pid,q,score in supplements["records"]:
            if counts[t]["total"]>=limit:continue
            item=db.execute("SELECT p.title,p.content,a.name,d.name FROM poems_zh_hans p LEFT JOIN authors_zh_hans a ON a.id=p.author_id LEFT JOIN dynasties_zh_hans d ON d.id=p.dynasty_id WHERE p.id=?",(pid,)).fetchone()
            if item is None:continue
            title,raw,author,dynasty=item
            if not all(isinstance(x,str) and x.strip() for x in (title,author,dynasty)):continue
            parts=json.loads(raw)
            if not isinstance(parts,list) or not all(isinstance(x,str) for x in parts):continue
            body="\n".join(parts)
            if q not in body or len(q)>500 or len(body)>500000 or normalize(q) in quotes[t] or (author,title) in used[t]:continue
            poem=dict(title=title,author=author,dynasty=dynasty,content=body)
            ident=fingerprint(poem)
            originals[ident]=dict(poem,id=ident)
            output.append(dict(topic=t,source_id=ident,quote=q,score=score,selection="ai_context_review"))
            used[t].add((author,title));quotes[t].add(normalize(q))
            counts[t]["added"]+=1;counts[t]["total"]+=1;gap_added[t]+=1
    print("AI context-reviewed gap additions:",json.dumps(dict(gap_added),ensure_ascii=False),flush=True)
    selected,priority_by_topic=choose_priority(output,originals,records)
    for r in output:
        r["priority"]=int((r["topic"],r["source_id"]) in selected)
    return dict(format="poetryatlas-bundled-preset",version=1,mode="automatic_unreviewed",
                records=output,originals=list(originals.values()),coverage=counts,
                priority={"mode":"automatic_unreviewed","target":1500,"distinct":len(selected),"by_topic":priority_by_topic})

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",required=True)
    p.add_argument("--output",required=True)
    p.add_argument("--limit",type=int,default=50)
    p.add_argument("--threshold",type=int,default=65)
    a=p.parse_args()
    if not 1<=a.limit<=50 or not 50<=a.threshold<=100: p.error("invalid parameters")
    root=Path(__file__).resolve().parent.parent
    with sqlite3.connect(Path(a.db).resolve().as_uri()+"?mode=ro",uri=True) as db:
        result=build(db,root,a.limit,a.threshold)
    if not result["records"]: raise ValueError("no qualifying preset records")
    raw=json.dumps(result,ensure_ascii=False,separators=(",",":"))
    if len(raw.encode())>30*1024*1024: raise ValueError("preset exceeds 30 MiB")
    Path(a.output).write_text(raw,encoding="utf-8")
    print(json.dumps({"added":len(result["records"]),"distinct_originals":len(result["originals"]),
                      "topics_at_target":sum(x["total"]>=a.limit for x in result["coverage"].values()),
                      "priority":result["priority"],
                      "sha256":hashlib.sha256(raw.encode()).hexdigest()},ensure_ascii=False))

if __name__=="__main__": main()
