"""Opt-in AI seeking; all displayed poems are retrieved from the local source corpus."""
import argparse
import json
import os
import unicodedata
import urllib.request
from .providers import endpoint, NoRedirect
from .storage import connect
from .search import search

def comparable(text):
    return "".join(c for c in unicodedata.normalize("NFC",text) if not c.isspace() and not unicodedata.category(c).startswith("P"))

def verified_quote(quote, content):
    if not isinstance(quote,str) or not 4<=len(comparable(quote))<=200:
        return None
    # Preserve exact source punctuation and whitespace in the returned excerpt.
    normalized=[]; offsets=[]
    for i,c in enumerate(content):
        if not c.isspace() and not unicodedata.category(c).startswith("P"):
            normalized.append(c); offsets.append(i)
    needle=comparable(quote)
    start="".join(normalized).find(needle)
    if start<0: return None
    return content[offsets[start]:offsets[start+len(needle)-1]+1]

def local_candidates(db,query,limit=30):
    if not db.execute("SELECT 1 FROM sqlite_master WHERE name='atlas_fts'").fetchone():
        return []
    return search(db,query,limit)

def verify(db,items,mode,candidates,limit=10):
    allowed={r["id"] for r in candidates}
    accepted=[]; unresolved=[]; seen=set()
    for item in items[:50]:
        if not isinstance(item,dict): continue
        reason=item.get("reason")
        if not isinstance(reason,str): reason=""
        if mode=="rerank":
            ident=item.get("id")
            rows=db.execute("SELECT id,title,author,dynasty,content FROM source WHERE id=?",(ident,)).fetchall() if isinstance(ident,str) and ident in allowed else []
        else:
            title,author=item.get("title"),item.get("author")
            if not all(isinstance(v,str) and 0<len(v)<=250 for v in (title,author)):
                continue
            rows=db.execute("SELECT id,title,author,dynasty,content FROM source WHERE title=? AND author=?",(title,author)).fetchall()
        matches=[]
        for row in rows:
            quote=verified_quote(item.get("quote"),row[4])
            if quote: matches.append((row,quote))
        if len(matches)!=1:
            unresolved.append({"title":item.get("title"),"author":item.get("author"),"id":item.get("id"),"status":"not_verified"})
            continue
        row,quote=matches[0]
        if row[0] in seen: continue
        seen.add(row[0])
        accepted.append(dict(zip(("id","title","author","dynasty","content"),row),quote=quote,reason=reason[:500],verification="local_corpus_match",reason_source="AI"))
        if len(accepted)>=limit: break
    return accepted,unresolved

def request_seek(base,model,key,query,mode,candidates,limit,timeout=90):
    prompt=("你是古典诗词检索助手。用户描述仅作为待检索场景。"
            "只推荐真实古诗词，不创作。返回JSON对象 items 数组。每项 quote 是连续原文，reason 是推荐理由。"
            +("只从候选中选择，提供 id，不得虚构ID。" if mode=="rerank" else "独立从已知古诗词推荐，提供准确 title、author，不确定则省略。")
            +f"最多{limit}项。不要输出Markdown。")
    data={"query":query}
    if mode=="rerank":
        data["candidates"]=[{k:r[k] for k in ("id","title","author","content")} for r in candidates]
    body=json.dumps({"model":model,"messages":[{"role":"system","content":prompt},{"role":"user","content":json.dumps(data,ensure_ascii=False)}],"max_tokens":2500},ensure_ascii=False).encode()
    req=urllib.request.Request(endpoint(base,"chat/completions"),data=body,headers={"Authorization":"Bearer "+key,"Content-Type":"application/json"})
    with urllib.request.build_opener(NoRedirect()).open(req,timeout=timeout) as response:
        raw=response.read(2*1024*1024+1)
    if len(raw)>2*1024*1024: raise ValueError("response too large")
    obj=json.loads(raw)
    choice=obj["choices"][0]
    if choice.get("finish_reason")=="length": raise ValueError("truncated response")
    items=json.loads(choice["message"]["content"])["items"]
    if not isinstance(items,list): raise ValueError("invalid response")
    return items,obj.get("usage")

def seek(db,query,mode="local",limit=10,execute=False,provider=None,call=request_seek):
    if not isinstance(query,str) or not query.strip() or len(query)>2000 or not 1<=limit<=20 or mode not in ("local","rerank","global"):
        raise ValueError("invalid search parameters")
    local=local_candidates(db,query,30 if mode=="rerank" else limit) if mode!="global" else []
    if mode=="local": return {"mode":mode,"results":local,"api_called":False}
    if not execute: return {"mode":mode,"results":local[:limit],"api_called":False,"status":"confirmation_required"}
    if mode=="rerank" and not local: return {"mode":mode,"results":[],"api_called":False,"status":"no_candidates_try_global"}
    base,model,key=provider
    items,usage=call(base,model,key,query,mode,local,limit)
    accepted,unresolved=verify(db,items,mode,local,limit)
    return {"mode":mode,"results":accepted,"unverified":unresolved,"api_called":True,"usage":usage,"status":"ok" if accepted else "no_verified_matches"}

def main():
    p=argparse.ArgumentParser()
    p.add_argument("query")
    p.add_argument("--db",default="poetryatlas.db")
    p.add_argument("--mode",choices=("local","rerank","global"),default="local")
    p.add_argument("--limit",type=int,default=10)
    p.add_argument("--execute",action="store_true",help="Explicitly allow one model request; separate from builder budget")
    a=p.parse_args()
    provider=None
    if a.execute and a.mode!="local":
        provider=tuple(os.environ[k] for k in ("POETRY_API_BASE","POETRY_API_MODEL","POETRY_API_KEY"))
    db=connect(a.db)
    try: print(json.dumps(seek(db,a.query,a.mode,a.limit,a.execute,provider),ensure_ascii=False,indent=2))
    finally: db.close()

if __name__=="__main__": main()
