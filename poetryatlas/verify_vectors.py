"""Audit the actual pinned upstream vector/corpus pair without a model API."""
import argparse
import hashlib
import json
import sqlite3
import struct
from pathlib import Path

def audit(corpus, vectors):
    with sqlite3.connect(Path(corpus).resolve().as_uri()+"?mode=ro",uri=True) as p, sqlite3.connect(Path(vectors).resolve().as_uri()+"?mode=ro",uri=True) as v:
        meta=dict(v.execute("SELECT key,value FROM meta"))
        expected={"format_version":"1","text_version":"1","dims":"1024","quantization":"int8","complete":"1"}
        for key,value in expected.items():
            if meta.get(key)!=value: raise ValueError(f"Unexpected vector metadata {key}: {meta.get(key)}")
        if v.execute("PRAGMA quick_check(1)").fetchone()!=("ok",): raise ValueError("Vector integrity check failed")
        from itertools import zip_longest
        p_rows=p.execute("SELECT p.id,p.title,COALESCE(a.name,''),p.content FROM poems_zh_hans p LEFT JOIN authors_zh_hans a ON a.id=p.author_id ORDER BY p.id")
        v_rows=v.execute("SELECT id,text_hash,length(vector) FROM vectors ORDER BY id")
        digest=hashlib.sha256()
        n=0
        for poem,vec in zip_longest(p_rows,v_rows):
            if poem is None or vec is None or poem[0]!=vec[0]: raise ValueError("Corpus ID mismatch")
            ident,title,author,body=poem
            text=(title+"\n"+author+"\n"+"".join(json.loads(body)))[:1500]
            h=hashlib.sha256(text.encode()).digest()[:16]
            if vec[1]!=h or vec[2]!=1024: raise ValueError(f"Text hash or dimensions mismatch at {ident}")
            digest.update(struct.pack(">Q",ident));digest.update(h);n+=1
        if n!=int(meta["poem_count"]) or digest.hexdigest()!=meta["fingerprint"]: raise ValueError("Corpus fingerprint mismatch")
        # Check signed int8 dot-product and stored nonzero vectors on deterministic sample IDs.
        samples=[]
        for ident,blob in v.execute("SELECT id,vector FROM vectors ORDER BY id LIMIT 8"):
            signed=struct.unpack("1024b",blob)
            norm=sum(x*x for x in signed)
            if norm==0: raise ValueError("Zero vector")
            samples.append({"id":ident,"self_dot":norm})
        return {"mode":"actual_release_audit","count":n,"model":meta["model"],"fingerprint":digest.hexdigest(),"samples":samples}

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--corpus",required=True);p.add_argument("--vectors",required=True);p.add_argument("--output",required=True)
    a=p.parse_args()
    result=audit(a.corpus,a.vectors)
    Path(a.output).write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding="utf-8")
    print(json.dumps(result,ensure_ascii=False))
