"""Conservative, free lexical ranking. Scores are heuristic, not probabilities."""
from collections import Counter, defaultdict
from .curate import normalize

def rank_score(row, classic=False):
    quote=normalize(row["quote"])
    if not 4<=len(quote)<=120 or any(c in row["quote"] for c in "□�"):
        return 0
    terms={w for w in row.get("matched_terms",[]) if len(w)>=2 and w in row["quote"]}
    if not terms: return 0
    longest=max(map(len,terms))
    return min(100, 35+min(25, longest*7)+min(15, (len(terms)-1)*8)
               +(10 if classic else 0)+(8 if 8<=len(quote)<=40 else 0)
               +(7 if row["quote"].endswith(("。","！","？")) else 0))

def select_auto(db, rows, limit, threshold):
    tagged=set()
    if db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='corpus_origin'").fetchone():
        tagged={r[0] for r in db.execute("SELECT DISTINCT source_id FROM corpus_origin WHERE instr(tags,'唐诗三百首')>0 OR instr(tags,'水墨唐诗')>0")}
    groups=defaultdict(list)
    for row in rows:
        score=rank_score(row,row["source_id"] in tagged)
        if score>=threshold: groups[row["topic"]].append(dict(row,auto_score=score))
    result=[]
    for topic,items in groups.items():
        seen=set()
        authors=Counter()
        bodies=set()
        for row in sorted(items,key=lambda r:(-r["auto_score"],-r["score"],r["source_id"])):
            key=(row["author"],row["title"],normalize(row["quote"]))
            body=normalize(row["quote"])
            if key in seen or body in bodies or authors[row["author"]]>=max(3,limit//5): continue
            seen.add(key);bodies.add(body);authors[row["author"]]+=1
            result.append(row)
            if len(seen)>=limit: break
    return result
