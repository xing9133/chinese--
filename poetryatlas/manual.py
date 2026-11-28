"""Manual ChatGPT workflow, without browser automation or paid API calls."""
import argparse
import json
from pathlib import Path
from .storage import connect, pending, save
from .cli import PROMPT, VERSION

def export_batch(db, output, limit):
    if limit < 1:
        raise ValueError("limit must be positive")
    rows = pending(db, limit)
    with Path(output).open("x", encoding="utf-8") as f:
        f.write(PROMPT + "\n\n输入数据：\n" + json.dumps(rows, ensure_ascii=False, indent=2))
    return len(rows)

def import_batch(db, data, model):
    items = data["items"]
    if not isinstance(items, list):
        raise ValueError("items must be a list")
    saved, rejected = 0, []
    for item in items:
        try:
            ident = item["id"]
            if not isinstance(ident, str):
                raise ValueError("invalid id")
            row = db.execute("SELECT id,dynasty,author,title,content FROM source WHERE id=?", (ident,)).fetchone()
            if row is None:
                raise ValueError("unknown source")
            poem = dict(zip(("id","dynasty","author","title","content"), row))
            before = db.total_changes
            save(db, item, poem, model, VERSION)
            saved += db.total_changes - before
        except (ValueError, KeyError, TypeError) as exc:
            rejected.append({"item":item,"error":str(exc)})
    return saved, rejected

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--db", default="poetryatlas.db")
    sub = p.add_subparsers(dest="command",required=True)
    ex = sub.add_parser("export")
    ex.add_argument("output")
    ex.add_argument("--limit",type=int,default=30)
    im = sub.add_parser("import")
    im.add_argument("input")
    im.add_argument("--model",default="chatgpt-manual")
    im.add_argument("--rejects",required=True)
    args=p.parse_args()
    db=connect(args.db)
    try:
        if args.command=="export":
            print("Exported",export_batch(db,args.output,args.limit))
        else:
            data=json.loads(Path(args.input).read_text(encoding="utf-8"))
            with Path(args.rejects).open("x",encoding="utf-8") as f:
                saved,rejected=import_batch(db,data,args.model)
                json.dump(rejected,f,ensure_ascii=False,indent=2)
            print("Saved",saved,"Rejected",len(rejected))
    finally:
        db.close()

if __name__=="__main__":
    main()
