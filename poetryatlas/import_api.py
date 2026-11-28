"""Import from upstream REST API, preserving original content and cursor pagination."""
import argparse
import json
import urllib.parse
import urllib.request
from .storage import connect, import_poems

def as_text(value):
    if isinstance(value,str): return value
    if isinstance(value,dict) and isinstance(value.get("name"),str): return value["name"]
    if isinstance(value,list) and all(isinstance(x,str) for x in value): return "\n".join(value)
    raise ValueError("unrecognized upstream field")

def convert(row):
    return {k:as_text(row[k]) for k in ("dynasty","author","title","content")}

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",default="poetryatlas.db")
    p.add_argument("--base",default="http://localhost:1279")
    p.add_argument("--page-size",type=int,default=50)
    p.add_argument("--max-pages",type=int,default=0)
    p.add_argument("--after",default="")
    a=p.parse_args()
    if a.page_size<1 or a.max_pages<0: p.error("invalid page limits")
    db=connect(a.db)
    cursor=a.after; pages=0; total=0
    try:
        while not a.max_pages or pages<a.max_pages:
            params={"page_size":a.page_size,"lang":"zh-Hans"}
            if cursor: params["after"]=cursor
            with urllib.request.urlopen(a.base.rstrip("/")+"/api/v1/poems?"+urllib.parse.urlencode(params),timeout=60) as res:
                obj=json.load(res)
            rows=obj.get("data")
            if isinstance(rows,dict): rows=rows.get("items") or rows.get("poems")
            if not isinstance(rows,list): raise ValueError("unexpected upstream response; inspect API schema")
            pagination=obj.get("pagination")
            if not isinstance(pagination,dict): raise ValueError("missing pagination")
            nxt=pagination.get("next_cursor")
            if nxt and (not isinstance(nxt,str) or nxt==cursor): raise ValueError("invalid next cursor")
            total+=import_poems(db,map(convert,rows)); pages+=1
            print("pages",pages,"new poems",total,"next cursor",nxt,flush=True)
            if not nxt: break
            cursor=nxt
    finally: db.close()

if __name__=="__main__": main()
