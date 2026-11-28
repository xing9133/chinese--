"""Offline candidate selection for scene editors; never auto-publish matches."""
import argparse
import hashlib
import heapq
import json
import re
import sqlite3
import unicodedata
from pathlib import Path

KEYWORDS={
    "思念故乡":["故乡","故园","乡关","乡愁","归心","故国"],
    "思念父母":["慈母","父母","爷娘","双亲","庭闱"],
    "思念子女":["儿女","小儿","稚子","吾儿"],
    "友情":["故人","知己","相逢","故交","旧友"],
    "离别":["送别","别离","离愁","离人","阳关"],
    "相思":["相思","相忆","相望","思君"],
    "独处":["独坐","独酌","独眠","独钓"],
    "品茶":["新茶","煎茶","茶烟","茶瓯","茗"],
    "读书":["读书","书卷","灯火","书斋"],
    "田园生活":["田园","桑麻","柴门","耕田","农家"],
    "春日":["春风","春水","春色","春雨","芳草"],
    "夏日":["荷花","莲叶","蝉鸣","长夏","清暑"],
    "秋日":["秋风","秋雨","秋色","落木","霜叶"],
    "冬日":["寒冬","冬日","岁寒","寒梅","风雪"],
    "落日":["夕阳","落日","斜阳","残阳"],
    "明月":["明月","月明","月色","月光"],
    "雪景":["飞雪","白雪","积雪","风雪","雪花"],
    "雨景":["夜雨","春雨","细雨","暮雨"],
    "春节":["元日","除夜","守岁","屠苏","新岁"],
    "元宵":["元夕","上元","观灯","灯火"],
    "清明":["清明","寒食","扫墓"],
    "端午":["端午","重五","竞渡","龙舟"],
    "七夕":["七夕","乞巧","牵牛","织女"],
    "中秋":["中秋","八月十五","中秋月"],
    "重阳":["重阳","九日","茱萸","登高"],
    "怀念故人":["故人","旧游","悼亡","人何处"],
    "岁月流逝":["白发","流年","岁月","年年","光阴"],
    "感恩":["报恩","寸草","恩","三春晖"],
    "家国情怀":["忧国","报国","山河","故国"],
    "新年展望":["新年","新岁","元日","岁首"],
}

def normalize(s):
    return "".join(c for c in unicodedata.normalize("NFC",s) if not c.isspace() and not unicodedata.category(c).startswith("P"))

def candidates(db,rules,limit):
    """Bounded results per topic, with a single excerpt per source work."""
    result=[]
    if not 1<=limit<=200:
        raise ValueError("invalid candidate limit")
    for topic,words in rules.items():
        if not isinstance(topic,str) or not topic.strip() or not isinstance(words,list) or not words or len(words)>30 or any(not isinstance(w,str) or not w or len(w)>30 for w in words):
            raise ValueError("invalid keywords")
        words=list(dict.fromkeys(words))
        clauses=" OR ".join("instr(content,?)>0 OR instr(title,?)>0" for _ in words)
        args=[w for w in words for _ in range(2)]
        rows=db.execute("SELECT id,dynasty,author,title,content FROM source WHERE "+clauses+" ORDER BY id",args)
        # Retain a bounded ranked pool; longer matched phrases receive more weight.
        pool=[]
        for ident,dynasty,author,title,content in rows:
            if not dynasty or not author or not title: continue
            segments=re.finditer(r"[^。！？；\n]+[。！？；]?",content)
            options=[]
            for match in segments:
                quote=match.group().strip()
                if not 4<=len(quote)<=120: continue
                matched=[w for w in words if w in quote]
                if matched: options.append((sum(len(w)**2 for w in matched),quote,matched))
            if not options: continue
            score,quote,matched=max(options,key=lambda x:x[0])
            score+=sum(len(w) for w in words if w in title)
            row=dict(topic=topic,source_id=ident,dynasty=dynasty,author=author,title=title,quote=quote,score=score,matched_terms=matched,approved=False)
            item=(score,ident,row)
            if len(pool)<limit*8: heapq.heappush(pool,item)
            elif item[:2]>pool[0][:2]: heapq.heapreplace(pool,item)
        seen=set()
        authors={}
        # Prefer diverse authors; if necessary fill remaining slots without author cap.
        ranked=sorted(pool,key=lambda x:(-x[0],x[1]))
        for capped in (True,False):
            for _,_,row in ranked:
                key=(row["author"],row["title"],normalize(row["quote"]))
                if key in seen or (capped and authors.get(row["author"],0)>=3): continue
                seen.add(key)
                authors[row["author"]]=authors.get(row["author"],0)+1
                result.append(row)
                if len(seen)>=limit: break
            if len(seen)>=limit: break
    return result

def build_pack(db,reviewed,pack_id):
    records={}
    for item in reviewed:
        if item.get("approved") is not True: continue
        row=db.execute("SELECT dynasty,author,title,content FROM source WHERE id=?",(item["source_id"],)).fetchone()
        if row is None or tuple(item[k] for k in ("dynasty","author","title"))!=row[:3]: raise ValueError("metadata mismatch")
        quote=item["quote"]
        if not isinstance(quote,str) or not 4<=len(quote)<=120 or quote not in row[3]: raise ValueError("quote not in source")
        key=hashlib.sha256(json.dumps([*row[:3],normalize(quote)],ensure_ascii=False,separators=(",",":")).encode()).hexdigest()[:32]
        ident="reviewed_"+key
        if ident not in records: records[ident]=dict(id=ident,dynasty=row[0],author=row[1],title=row[2],quote=quote,topics=[])
        if item["topic"] not in records[ident]["topics"]: records[ident]["topics"].append(item["topic"])
    return dict(format="poetryatlas-scene-pack",version=1,id=pack_id,records=list(records.values()),links=[])

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",default="poetryatlas.db")
    sub=p.add_subparsers(dest="action",required=True)
    scan=sub.add_parser("scan");scan.add_argument("output");scan.add_argument("--rules");scan.add_argument("--limit",type=int,default=40)
    build=sub.add_parser("build");build.add_argument("reviewed");build.add_argument("output");build.add_argument("--pack-id",required=True);build.add_argument("--originals",help="also export approved full texts as mobile JSONL")
    a=p.parse_args()
    db=sqlite3.connect(Path(a.db).resolve().as_uri()+"?mode=ro",uri=True)
    try:
        if a.action=="scan":
            if not 1<=a.limit<=200: p.error("limit 1..200")
            rules=json.loads((Path(a.rules) if a.rules else Path(__file__).with_name('scene_rules.json')).read_text(encoding="utf-8"))
            result=candidates(db,rules,a.limit)
        else:
            if not re.fullmatch(r"[A-Za-z0-9_-]{1,100}",a.pack_id): p.error("invalid pack ID")
            reviewed=json.loads(Path(a.reviewed).read_text(encoding="utf-8"))
            result=build_pack(db,reviewed,a.pack_id)
            if a.originals:
                if Path(a.output).exists(): raise FileExistsError(a.output)
                with open(a.originals,'x',encoding='utf-8') as f:
                    for ident in sorted({r['source_id'] for r in reviewed if r.get('approved') is True}):
                        row=db.execute('SELECT id,dynasty,author,title,content FROM source WHERE id=?',(ident,)).fetchone()
                        f.write(json.dumps(dict(zip(('id','dynasty','author','title','content'),row)),ensure_ascii=False)+'\\n')
        with open(a.output,"x",encoding="utf-8") as f: json.dump(result,f,ensure_ascii=False,indent=2)
    finally: db.close()

if __name__=="__main__": main()
