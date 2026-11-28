"""Export only canonical source poems for mobile import, never journals or credentials."""
import argparse
import json
import sqlite3
from pathlib import Path

def export_source(db,out):
    count=0
    for row in db.execute("SELECT id,title,author,dynasty,content FROM source ORDER BY id"):
        out.write(json.dumps(dict(zip(("id","title","author","dynasty","content"),row)),ensure_ascii=False)+"\n")
        count+=1
    return count

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",default="poetryatlas.db")
    p.add_argument("output")
    a=p.parse_args()
    db=sqlite3.connect(Path(a.db).resolve().as_uri()+"?mode=ro",uri=True)
    try:
        with open(a.output,"x",encoding="utf-8") as f:
            print("Exported:",export_source(db,f))
    finally: db.close()

if __name__=="__main__": main()
