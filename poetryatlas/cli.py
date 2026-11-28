"""Import source JSONL, build enrichments through an explicitly enabled API."""
import argparse
import json
import os
import sys
import urllib.request
from decimal import Decimal
from .storage import connect, import_poems, pending, save
from .providers import endpoint, NoRedirect

VERSION = "v1"
PROMPT = """你是古典文学数据编辑。逐条处理输入诗词，不修改原文，不虚构典故。
返回 JSON 对象 {"items":[...]}。每条保留 id，translation 为现代汉语释义，
summary 为简短摘要，emotions、themes、scenes、imagery、modern_examples、
quotes 均为字符串数组。modern_examples 是适用现代生活描述；quotes 必须逐字
来自输入原文。无法确定时说明不确定，标签不强行推断。不要输出 Markdown。"""

class BatchResult(list):
    def __init__(self, items, usage):
        super().__init__(items)
        self.usage = {k:v for k,v in (usage or {}).items() if k in ("prompt_tokens","completion_tokens","total_tokens") and type(v) is int and v>=0} if isinstance(usage,dict) else {}

def request_batch(base, model, key, rows, max_tokens, timeout):
    body = json.dumps({"model":model,"messages":[{"role":"system","content":PROMPT},
        {"role":"user","content":json.dumps(rows,ensure_ascii=False)}],
        "max_tokens":max_tokens},ensure_ascii=False).encode()
    req = urllib.request.Request(endpoint(base,"chat/completions"), data=body,
        headers={"Authorization":"Bearer "+key,"Content-Type":"application/json"})
    with urllib.request.build_opener(NoRedirect()).open(req,timeout=timeout) as response:
        result=json.load(response)
    choice=result["choices"][0]
    if choice.get("finish_reason") == "length":
        raise ValueError("truncated output")
    items=json.loads(choice["message"]["content"])["items"]
    if not isinstance(items,list):
        raise ValueError("items must be an array")
    return BatchResult(items,result.get("usage"))

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",default="poetryatlas.db")
    sub=p.add_subparsers(dest="command",required=True)
    imp=sub.add_parser("import"); imp.add_argument("jsonl")
    sub.add_parser("status")
    run=sub.add_parser("generate")
    run.add_argument("--batch",type=int,default=20)
    run.add_argument("--max-calls",type=int,default=1)
    run.add_argument("--price",type=Decimal,required=True)
    run.add_argument("--budget",type=Decimal,required=True)
    run.add_argument("--max-tokens",type=int,default=8192)
    run.add_argument("--timeout",type=int,default=180)
    run.add_argument("--execute",action="store_true")
    args=p.parse_args()
    db=connect(args.db)
    if args.command=="import":
        with open(args.jsonl,encoding="utf-8") as f:
            print("Imported",import_poems(db,(json.loads(line) for line in f if line.strip())))
    elif args.command=="status":
        for table in ("source","enrichment"):
            print(table,db.execute("SELECT COUNT(*) FROM "+table).fetchone()[0])
    else:
        if not args.price.is_finite() or not args.budget.is_finite() or args.price<0 or args.budget<0 or min(args.batch,args.max_calls,args.max_tokens,args.timeout)<1:
            p.error("invalid budget or limits")
        if not args.execute:
            print("Dry run: no API calls. Maximum estimated cost:",args.price*args.max_calls)
            return
        base=os.environ["POETRY_API_BASE"]; model=os.environ["POETRY_API_MODEL"]; key=os.environ["POETRY_API_KEY"]
        for i in range(args.max_calls):
            if args.price*(i+1)>args.budget: break
            rows=pending(db,args.batch)
            if not rows: break
            try:
                items=request_batch(base,model,key,rows,args.max_tokens,args.timeout)
                by_id={r["id"]:r for r in rows}
                seen=set()
                for item in items:
                    if not isinstance(item,dict) or not isinstance(item.get("id"),str): continue
                    ident=item["id"]
                    if ident not in by_id or ident in seen: continue
                    try:
                        save(db,item,by_id[ident],model,VERSION)
                        seen.add(ident)
                    except ValueError as exc:
                        print("Invalid record:",ident,str(exc),file=sys.stderr)
                print("Saved",len(seen),"of",len(rows))
                if not seen: break
            except Exception as exc:
                print("Request failed:",type(exc).__name__,file=sys.stderr)
                break
        print("Run ended; pending rows remain available for next run.")
    db.close()

if __name__=="__main__":
    main()
