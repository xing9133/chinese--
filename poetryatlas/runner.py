"""Concurrent, budgeted enrichment runner. One scheduler per database recommended."""
import argparse
import json
import os
import sqlite3
import time
from concurrent.futures import ThreadPoolExecutor
from decimal import Decimal
from .storage import connect, pending, save
from .cli import request_batch, VERSION

def split_batches(rows, size, chars):
    batch=[]; used=0
    for row in rows:
        weight=sum(len(str(v)) for v in row.values())
        if batch and (len(batch)>=size or used+weight>chars):
            yield batch
            batch=[]; used=0
        batch.append(row); used+=weight
    if batch: yield batch

def ledger(db):
    db.execute("""CREATE TABLE IF NOT EXISTS request_ledger(
        id INTEGER PRIMARY KEY, day TEXT NOT NULL DEFAULT (date('now')),
        cost TEXT NOT NULL, model TEXT NOT NULL, status TEXT NOT NULL,
        poems INTEGER NOT NULL, saved INTEGER NOT NULL DEFAULT 0)""")
    db.execute("""CREATE TABLE IF NOT EXISTS request_details(
        request_id INTEGER PRIMARY KEY REFERENCES request_ledger(id),
        prompt_tokens INTEGER, completion_tokens INTEGER, total_tokens INTEGER,
        error_kind TEXT, failed_ids TEXT NOT NULL)""")
    db.execute("""CREATE TABLE IF NOT EXISTS request_billing(
        request_id INTEGER PRIMARY KEY REFERENCES request_ledger(id),
        mode TEXT NOT NULL, reserved_cost TEXT NOT NULL, input_rate TEXT,
        output_rate TEXT, settlement TEXT NOT NULL DEFAULT 'reserved')""")
    db.commit()

def reserve(db, price, daily, model, count, rates=None):
    db.execute("BEGIN IMMEDIATE")
    try:
        spent=sum((Decimal(r[0]) for r in db.execute("SELECT cost FROM request_ledger WHERE day=date('now')")), Decimal(0))
        if spent+price>daily:
            db.rollback(); return None
        cur=db.execute("INSERT INTO request_ledger(cost,model,status,poems) VALUES(?,?,'reserved',?)",(str(price),model,count))
        ident=cur.lastrowid
        db.execute("INSERT INTO request_billing(request_id,mode,reserved_cost,input_rate,output_rate) VALUES(?,?,?,?,?)",(ident,"token" if rates else "request",str(price),str(rates[0]) if rates else None,str(rates[1]) if rates else None))
        db.commit(); return ident
    except BaseException:
        db.rollback(); raise

def run(db, args, call=request_batch, stop=None):
    stopped = lambda: stop is not None and stop.is_set()
    ledger(db)
    count=0; saved_total=0; failed=set(); halt=False
    rates=getattr(args,"rates",None)
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        while count<args.max_calls and not stopped() and not halt:
            rows=[r for r in pending(db,args.batch*args.workers+len(failed)) if r["id"] not in failed]
            if not rows: break
            jobs=[]
            for batch in split_batches(rows,args.batch,args.chars):
                if len(jobs)>=args.workers or count>=args.max_calls or stopped(): break
                ident=reserve(db,args.price,args.daily,args.model,len(batch),rates)
                if ident is None: break
                count+=1
                jobs.append((ident,batch,pool.submit(call,args.base,args.model,args.key,batch,args.max_tokens,args.timeout)))
                if args.interval:
                    if stop is None: time.sleep(args.interval)
                    else: stop.wait(args.interval)
            if not jobs: break
            for ident,batch,future in jobs:
                lookup={r["id"]:r for r in batch}; seen=set(); status="failed"; usage={}; error=None
                try:
                    items=future.result()
                    usage=getattr(items,"usage",{})
                    for item in items:
                        if not isinstance(item,dict) or not isinstance(item.get("id"),str): continue
                        key=item["id"]
                        if key not in lookup or key in seen: continue
                        try:
                            save(db,item,lookup[key],args.model,VERSION)
                            seen.add(key)
                        except ValueError: pass
                    status="complete" if len(seen)==len(batch) else "partial"
                    if status=="partial": error="missing_or_invalid_records"
                except Exception as exc:
                    status="failed"
                    error=type(exc).__name__
                    if isinstance(getattr(exc,"code",None),int): error+=":"+str(exc.code)
                # Avoid repeatedly charging for a poison batch within one run.
                failed.update(set(lookup)-seen)
                saved_total+=len(seen)
                with db:
                    db.execute("UPDATE request_ledger SET status=?,saved=? WHERE id=?",(status,len(seen),ident))
                    db.execute("INSERT INTO request_details VALUES(?,?,?,?,?,?)",(ident,usage.get("prompt_tokens"),usage.get("completion_tokens"),usage.get("total_tokens"),error,json.dumps(sorted(set(lookup)-seen))))
                    settlement="fixed_estimate"
                    if rates:
                        inp,out=usage.get("prompt_tokens"),usage.get("completion_tokens")
                        if type(inp) is int and type(out) is int and min(inp,out)>=0:
                            actual=(Decimal(inp)*rates[0]+Decimal(out)*rates[1])/Decimal(1000000)
                            db.execute("UPDATE request_ledger SET cost=? WHERE id=?",(str(actual),ident))
                            settlement="usage_estimate"
                            if actual>args.price: halt=True
                        else:
                            settlement="unknown_reserved"
                            halt=True
                    db.execute("UPDATE request_billing SET settlement=? WHERE request_id=?",(settlement,ident))
                if error in ("HTTPError:429","HTTPError:401","HTTPError:403"):
                    halt=True
                if halt: print("Safety stop: no new requests after current wave",flush=True)
                print("request",ident,status,len(seen),"/",len(batch),flush=True)
    return count,saved_total

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",default="poetryatlas.db")
    p.add_argument("--batch",type=int,default=50)
    p.add_argument("--chars",type=int,default=12000)
    p.add_argument("--workers",type=int,default=2)
    p.add_argument("--max-calls",type=int,default=10)
    p.add_argument("--max-tokens",type=int,default=8192)
    p.add_argument("--timeout",type=int,default=180)
    p.add_argument("--interval",type=float,default=1)
    p.add_argument("--price",type=Decimal,required=True,help="fixed request price or conservative per-request reservation in token mode")
    p.add_argument("--input-rate",type=Decimal,help="yuan per million input tokens")
    p.add_argument("--output-rate",type=Decimal,help="yuan per million output tokens")
    p.add_argument("--daily",type=Decimal,required=True)
    p.add_argument("--execute",action="store_true")
    a=p.parse_args()
    if not all(v.is_finite() and v>=0 for v in (a.price,a.daily)) or not 1<=a.workers<=20 or min(a.batch,a.chars,a.max_calls,a.max_tokens,a.timeout)<1 or not 0<=a.interval<=3600:
        p.error("invalid limits")
    a.rates=None
    if a.input_rate is not None or a.output_rate is not None:
        if any(v is None or not v.is_finite() or v<0 for v in (a.input_rate,a.output_rate)) or a.price<=0:
            p.error("token billing requires both rates and positive reservation")
        a.rates=(a.input_rate,a.output_rate)
    if not a.execute:
        print("Dry run; no requests. Planned reservation:",min(a.daily,a.price*a.max_calls)); return
    a.base=os.environ["POETRY_API_BASE"]; a.model=os.environ["POETRY_API_MODEL"]; a.key=os.environ["POETRY_API_KEY"]
    db=connect(a.db)
    try: print("Requests, saved:",run(db,a))
    finally: db.close()

if __name__=="__main__": main()
