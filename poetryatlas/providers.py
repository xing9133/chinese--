"""Explicit read-only model discovery; no chat generation."""
import argparse
import json
import os
import urllib.request
from urllib.parse import urlsplit

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None

def endpoint(base,path):
    url=urlsplit(base)
    if not url.hostname or url.username or url.password or url.query or url.fragment:
        raise ValueError("invalid base URL")
    if url.scheme!="https" and not (url.scheme=="http" and url.hostname in ("localhost","127.0.0.1","::1")):
        raise ValueError("use HTTPS for remote providers")
    return base.rstrip("/")+"/"+path.lstrip("/")

def model_list(base,key,timeout=30):
    req=urllib.request.Request(endpoint(base,"models"),headers={"Authorization":"Bearer "+key,"Accept":"application/json"})
    with urllib.request.build_opener(NoRedirect()).open(req,timeout=timeout) as response:
        data=response.read(4*1024*1024+1)
    if len(data)>4*1024*1024: raise ValueError("models response too large")
    result=json.loads(data)
    if not isinstance(result.get("data"),list): raise ValueError("unexpected models response")
    return sorted({r["id"] for r in result["data"] if isinstance(r,dict) and isinstance(r.get("id"),str)})

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--execute",action="store_true",help="Send one GET /models request to configured provider")
    a=p.parse_args()
    if not a.execute:
        print("Dry run; no network request."); return
    models=model_list(os.environ["POETRY_API_BASE"],os.environ["POETRY_API_KEY"])
    print(json.dumps({"models":models,"configured_model_listed":os.environ.get("POETRY_API_MODEL") in models},ensure_ascii=False,indent=2))

if __name__=="__main__": main()
