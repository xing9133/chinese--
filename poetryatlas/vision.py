"""Opt-in image-based seeking via a vision-capable OpenAI-compatible model."""
import argparse
import base64
import json
import os
import urllib.request
from pathlib import Path
from .providers import endpoint, NoRedirect
from .seek import verify
from .storage import connect

MAX_IMAGE=5*1024*1024

def image_data(path):
    with Path(path).open("rb") as f: data=f.read(MAX_IMAGE+1)
    if not data or len(data)>MAX_IMAGE: raise ValueError("image must be at most 5 MiB")
    if data.startswith(b"\xff\xd8\xff"): mime="image/jpeg"
    elif data.startswith(b"\x89PNG\r\n\x1a\n"): mime="image/png"
    elif data[:4]==b"RIFF" and data[8:12]==b"WEBP": mime="image/webp"
    else: raise ValueError("only JPEG, PNG and WebP supported")
    return "data:"+mime+";base64,"+base64.b64encode(data).decode("ascii")

def request_vision(provider,data_url,query,limit):
    base,model,key=provider
    prompt="根据图片的景色、氛围及用户描述推荐真实古诗词。不要推断人物身份或敏感属性，不要创作伪诗。返回 JSON 对象，items 数组每项含 title、author、quote（连续原文）、reason。最多"+str(limit)+"项。"
    body=json.dumps({"model":model,"max_tokens":2500,"messages":[{"role":"system","content":prompt},{"role":"user","content":[{"type":"text","text":query or "根据图片意境寻诗"},{"type":"image_url","image_url":{"url":data_url}}]}]},ensure_ascii=False).encode()
    req=urllib.request.Request(endpoint(base,"chat/completions"),data=body,headers={"Authorization":"Bearer "+key,"Content-Type":"application/json"})
    with urllib.request.build_opener(NoRedirect()).open(req,timeout=120) as response: raw=response.read(2*1024*1024+1)
    if len(raw)>2*1024*1024: raise ValueError("response too large")
    obj=json.loads(raw); choice=obj["choices"][0]
    if choice.get("finish_reason")=="length": raise ValueError("truncated response")
    items=json.loads(choice["message"]["content"])["items"]
    if not isinstance(items,list): raise ValueError("invalid response")
    return items,obj.get("usage")

def seek_image(db,path,query="",limit=8,execute=False,provider=None,call=request_vision):
    if not isinstance(query,str) or len(query)>2000 or not 1<=limit<=20: raise ValueError("invalid parameters")
    if not execute: return {"api_called":False,"status":"confirmation_required","results":[]}
    if not provider: raise ValueError("vision provider required")
    data=image_data(path)
    items,usage=call(provider,data,query,limit)
    accepted,rejected=verify(db,items,"global",[],limit)
    return {"api_called":True,"status":"ok" if accepted else "no_verified_matches","results":accepted,"unverified":rejected,"usage":usage}

def main():
    p=argparse.ArgumentParser()
    p.add_argument("image")
    p.add_argument("--query",default="")
    p.add_argument("--db",default="poetryatlas.db")
    p.add_argument("--execute",action="store_true",help="Explicit permission to transmit image and text; may incur one API charge")
    a=p.parse_args()
    provider=None
    if a.execute:
        provider=tuple(os.environ[k] for k in ("POETRY_VISION_BASE","POETRY_VISION_MODEL","POETRY_VISION_KEY"))
    db=connect(a.db)
    try: print(json.dumps(seek_image(db,a.image,a.query,execute=a.execute,provider=provider),ensure_ascii=False,indent=2))
    finally: db.close()

if __name__=="__main__": main()
