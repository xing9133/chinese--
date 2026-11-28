"""On-demand literary notes with durable cache and original-text protection."""
import argparse
import json
import os
import urllib.request
from .providers import endpoint, NoRedirect
from .storage import connect, validate
from .share import poem
from .cli import BatchResult
from .seek import verified_quote
from .search import refresh_one

VERSION="appreciation-v1"
DEEP_FIELDS=("background","appreciation","techniques","life_insight","uncertainties")

def init(db):
    db.execute("""CREATE TABLE IF NOT EXISTS appreciation_cache(
        seq INTEGER PRIMARY KEY, poem_id TEXT NOT NULL REFERENCES source(id),
        payload TEXT NOT NULL, model TEXT NOT NULL, prompt_version TEXT NOT NULL,
        usage TEXT, created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)""")
    db.execute("CREATE INDEX IF NOT EXISTS appreciation_poem ON appreciation_cache(poem_id,seq DESC)")
    db.execute("""CREATE TABLE IF NOT EXISTS appreciation_inflight(
        poem_id TEXT PRIMARY KEY REFERENCES source(id), started_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)""")
    db.execute("""CREATE TABLE IF NOT EXISTS appreciation_invalidation(
        poem_id TEXT PRIMARY KEY REFERENCES source(id), through_seq INTEGER NOT NULL)""")
    db.commit()

def cached(db,ident):
    init(db)
    base=db.execute("SELECT payload,model,prompt_version,review_status FROM enrichment WHERE id=?",(ident,)).fetchone()
    deep=db.execute("SELECT payload,model,prompt_version,usage,created_at FROM appreciation_cache WHERE poem_id=? AND seq>COALESCE((SELECT through_seq FROM appreciation_invalidation WHERE poem_id=?),0) ORDER BY seq DESC LIMIT 1",(ident,ident)).fetchone()
    return {"basic":dict(payload=json.loads(base[0]),model=base[1],version=base[2],review_status=base[3]) if base and base[3]!="rejected" else None,
        "deep":dict(payload=json.loads(deep[0]),model=deep[1],version=deep[2],usage=json.loads(deep[3]) if deep[3] else None,created_at=deep[4],review_status="unreviewed") if deep and base and base[3]!="rejected" else None,
        "rejected":bool(base and base[3]=="rejected")}

def request_notes(provider,row,timeout=120):
    base,model,key=provider
    prompt="""你是古典文学助教。只依据给定原文进行分析，历史背景、作者意图或典故不确定时明确说明，不虚构文献或引文。
输出一个JSON对象：id 与输入一致；translation 现代汉语释义，summary 摘要；
emotions、themes、scenes、imagery、modern_examples、quotes 是字符串数组，quotes 必须是原文连续摘句；
background 背景，appreciation 赏析，techniques 写作手法，life_insight 现代启发，uncertainties 不确定性说明，均为字符串。
将现代启发和历史事实区分，不把推测当作事实。不要Markdown。"""
    body=json.dumps({"model":model,"messages":[{"role":"system","content":prompt},{"role":"user","content":json.dumps(row,ensure_ascii=False)}],"max_tokens":2500},ensure_ascii=False).encode()
    req=urllib.request.Request(endpoint(base,"chat/completions"),data=body,headers={"Authorization":"Bearer "+key,"Content-Type":"application/json"})
    with urllib.request.build_opener(NoRedirect()).open(req,timeout=timeout) as response:
        raw=response.read(2*1024*1024+1)
    if len(raw)>2*1024*1024: raise ValueError("response too large")
    obj=json.loads(raw); choice=obj["choices"][0]
    if choice.get("finish_reason")=="length": raise ValueError("truncated response")
    return json.loads(choice["message"]["content"]),BatchResult([],obj.get("usage")).usage

def clean_notes(item,row):
    if not isinstance(item,dict): raise ValueError("invalid notes")
    item=dict(item)
    if not isinstance(item.get("quotes"),list): raise ValueError("invalid quotes")
    # Normalize model punctuation to exact corpus text before normal validation.
    quotes=[verified_quote(q,row["content"]) for q in item["quotes"]]
    if any(q is None for q in quotes): raise ValueError("quote not in corpus")
    item["quotes"]=quotes
    basic=validate(item,row)
    deep={}
    for field in DEEP_FIELDS:
        value=item.get(field)
        if not isinstance(value,str) or not value.strip() or len(value)>6000:
            raise ValueError("invalid "+field)
        deep[field]=value
    return basic,deep

def appreciate(db,ident,execute=False,refresh=False,provider=None,call=request_notes):
    row=poem(db,ident)
    current=cached(db,ident)
    result=lambda status,called=False,usage=None: dict(poem=row,**cached(db,ident),status=status,api_called=called,request_usage=usage)
    if current["rejected"]: return result("review_required")
    if current["deep"] and not refresh: return result("cache_hit")
    if not execute: return result("confirmation_required")
    if not provider: raise ValueError("provider required")
    if len(row["content"])>12000: raise ValueError("poem too long for one request")
    # Cross-process claim. A crash leaves a visible claim; clear only after checking no request is running.
    with db:
        cur=db.execute("INSERT OR IGNORE INTO appreciation_inflight(poem_id) VALUES(?)",(ident,))
    if not cur.rowcount: return result("in_progress")
    try:
        current=cached(db,ident)
        if current["rejected"]: return result("review_required")
        if current["deep"] and not refresh: return result("cache_hit")
        item,usage=call(provider,row)
        basic,deep=clean_notes(item,row)
        usage=BatchResult([],usage).usage
        with db:
            # Never replace reviewed or previously saved basic enrichment.
            db.execute("INSERT OR IGNORE INTO enrichment(id,payload,model,prompt_version) VALUES(?,?,?,?)",(ident,json.dumps(basic,ensure_ascii=False),provider[1],VERSION))
            status=db.execute("SELECT review_status FROM enrichment WHERE id=?",(ident,)).fetchone()[0]
            if status!="rejected":
                db.execute("INSERT INTO appreciation_cache(poem_id,payload,model,prompt_version,usage) VALUES(?,?,?,?,?)",(ident,json.dumps(deep,ensure_ascii=False),provider[1],VERSION,json.dumps(usage)))
                refresh_one(db,ident)
        return result("review_required" if status=="rejected" else "generated",True,usage)
    finally:
        with db: db.execute("DELETE FROM appreciation_inflight WHERE poem_id=?",(ident,))

def main():
    p=argparse.ArgumentParser()
    p.add_argument("id")
    p.add_argument("--db",default="poetryatlas.db")
    p.add_argument("--execute",action="store_true")
    p.add_argument("--refresh",action="store_true")
    a=p.parse_args()
    provider=None
    if a.execute:
        provider=tuple(os.environ[k] for k in ("POETRY_API_BASE","POETRY_API_MODEL","POETRY_API_KEY"))
    db=connect(a.db)
    try: print(json.dumps(appreciate(db,a.id,a.execute,a.refresh,provider),ensure_ascii=False,indent=2))
    finally: db.close()

if __name__=="__main__": main()
