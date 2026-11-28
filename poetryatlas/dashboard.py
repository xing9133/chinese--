"""Local-only builder dashboard. API credentials stay in the process environment."""
import argparse
import html
import json
import os
import secrets
import threading
from decimal import Decimal
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from types import SimpleNamespace
from urllib.parse import parse_qs
from .storage import connect, pending
from .runner import ledger, run
from .manual import import_batch
from .cli import PROMPT
from .review import records, change
from .seek import seek
from .journal import save_entry, delete_entry, entries as journal_entries, profile, recommendations
from datetime import date
from .appreciation import appreciate
from .share import daily, poem as get_poem, caption as share_caption, render_svg, THEMES
from .collection import add as collect, edit as edit_collection, remove as remove_collection, entries as collection_entries

def configuration(form):
    def get(k): return form[k][0]
    a=SimpleNamespace(batch=int(get("batch")), workers=int(get("workers")),
        max_calls=int(get("calls")), price=Decimal(get("price")), daily=Decimal(get("daily")),
        chars=12000,max_tokens=int(get("tokens")),timeout=180,interval=1)
    if not (1<=a.batch<=500 and 1<=a.workers<=20 and 1<=a.max_calls<=100000 and 1<=a.max_tokens<=131072):
        raise ValueError("Invalid numeric limits")
    if not all(v.is_finite() and v>=0 for v in (a.price,a.daily)):
        raise ValueError("Invalid budget")
    a.rates=None
    if form.get("billing",["request"])[0]=="token":
        a.rates=(Decimal(get("input_rate")),Decimal(get("output_rate")))
        if a.price<=0 or not all(v.is_finite() and v>=0 for v in a.rates):
            raise ValueError("Invalid token billing")
    a.base=os.environ["POETRY_API_BASE"]
    a.model=os.environ["POETRY_API_MODEL"]
    a.key=os.environ["POETRY_API_KEY"]
    return a

class Builder:
    def __init__(self, path):
        self.path=path
        self.lock=threading.Lock()
        self.stop=threading.Event()
        self.worker=None
        self.message="就绪"
        self.token=secrets.token_urlsafe(32)
        db=connect(path); ledger(db); db.close()
    def active(self):
        return self.worker is not None and self.worker.is_alive()
    def start(self,a):
        with self.lock:
            if self.active(): raise ValueError("已有任务运行")
            self.stop.clear()
            self.message="运行中"
            def work():
                db=None
                try:
                    db=connect(self.path)
                    requests,saved=run(db,a,stop=self.stop)
                    self.message=f"任务结束：{requests} 次请求，{saved} 条有效结果"
                except Exception as exc:
                    self.message="任务异常："+type(exc).__name__
                finally:
                    if db is not None: db.close()
            self.worker=threading.Thread(target=work)
            self.worker.start()
    def snapshot(self):
        db=connect(self.path)
        try:
            n=db.execute("SELECT COUNT(*) FROM source").fetchone()[0]
            m=db.execute("SELECT COUNT(*) FROM enrichment").fetchone()[0]
            costs=list(db.execute("SELECT cost FROM request_ledger"))
            today=list(db.execute("SELECT cost FROM request_ledger WHERE day=date('now')"))
            rows=db.execute("SELECT l.id,l.day,l.status,l.poems,l.saved,l.cost,d.prompt_tokens,d.completion_tokens,d.error_kind FROM request_ledger l LEFT JOIN request_details d ON l.id=d.request_id ORDER BY l.id DESC LIMIT 20").fetchall()
            return n,m,sum((Decimal(x[0]) for x in costs),Decimal(0)),sum((Decimal(x[0]) for x in today),Decimal(0)),rows
        finally: db.close()

def page(builder):
    n,m,total,today,rows=builder.snapshot()
    esc=html.escape
    csrf='<input type="hidden" name="csrf" value="'+esc(builder.token)+'">'
    tr="".join("<tr>"+"".join("<td>"+esc(str(c))+"</td>" for c in r)+"</tr>" for r in rows)
    return f"""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>诗境 Builder</title>
<style>body{{font:16px system-ui,sans-serif;max-width:850px;margin:30px auto;padding:0 16px;background:#f5f4ef;color:#263d34}}section{{background:white;border:1px solid #ddd;border-radius:12px;padding:18px;margin:16px 0}}label{{display:inline-block;margin:8px}}input,textarea,button{{font:inherit;padding:8px}}input{{width:100px}}input[type=checkbox]{{width:auto}}button{{cursor:pointer}}textarea{{width:95%;height:120px}}table{{border-collapse:collapse;width:100%}}td,th{{text-align:left;padding:6px;border-bottom:1px solid #ddd}}progress{{width:100%}}</style>
<h1>诗境 · PoetryAtlas Builder</h1><p>本地数据库管理 · API 密钥仅通过环境变量读取</p>
<section><h2>构建进度</h2><p>已导入 {n:,} 首 · 已增强 {m:,} 首 · 待处理 {n-m:,} 首</p><progress max="{max(n,1)}" value="{m}"></progress><p>今日预估费用（UTC）：¥{today} · 累计预估：¥{total}</p><p>{esc(builder.message)} · {'运行中' if builder.active() else '空闲'}</p><a href="/">刷新状态</a></section>
<section><h2>API 批量生成</h2><p>模型：{esc(os.environ.get('POETRY_API_MODEL','未设置'))}。请先确认服务商按次价格及输出限制。</p>
<form method="post" action="/start">{csrf}
<label>每批首数 <input type="number" name="batch" min="1" max="500" value="50" required></label>
<label>并发 <input type="number" name="workers" min="1" max="20" value="2" required></label>
<label>最大调用次数 <input type="number" name="calls" min="1" value="10" required></label>
<label>计费模式 <select name="billing"><option value="request">按次</option><option value="token">按Token</option></select></label>
<label>输入元/百万Token <input type="number" name="input_rate" step="any" min="0" value="0"></label>
<label>输出元/百万Token <input type="number" name="output_rate" step="any" min="0" value="0"></label>
<label>单次价格/预留金额 <input type="number" name="price" step="any" min="0" value="0.05" required></label>
<label>每日预算 <input type="number" name="daily" step="any" min="0" value="2" required></label>
<label>最大输出 Token <input type="number" name="tokens" min="1" value="8192" required></label>
<p><label><input type="checkbox" name="confirm" required>确认启动真实 API 请求，可能产生费用</label></p><button {'disabled' if builder.active() else ''}>开始 / 恢复</button></form>
<form method="post" action="/stop">{csrf}<button {'disabled' if not builder.active() else ''}>停止派发新请求</button></form></section>
<section><h2>ChatGPT 人工模式</h2><form method="post" action="/export">{csrf}<label>导出首数 <input type="number" name="limit" min="1" max="200" value="30"></label><button>导出待处理批次</button></form>
<form method="post" action="/import">{csrf}<textarea name="data" placeholder="粘贴模型返回的 JSON" required></textarea><button>导入并校验</button></form></section>
<section><h2>诗境</h2><a href="/seek">打开本地与AI寻诗</a> · <a href="/collection">我的诗词收藏</a> · <a href="/journal">诗词日记</a> · <a href="/profile">文学偏好</a> · <a href="/daily">每日诗词</a></section>
<section><h2>人工审核</h2><a href="/review">打开待审核诗词</a></section>
<section><h2>最近请求记录</h2><table><tr><th>ID</th><th>日期</th><th>状态</th><th>请求首数</th><th>有效</th><th>预估费用</th><th>输入Token</th><th>输出Token</th><th>失败原因</th></tr>{tr}</table></section></html>"""

def review_page(builder):
    db=connect(builder.path)
    try: rows=list(records(db,"unreviewed",10))
    finally: db.close()
    esc=html.escape
    parts=['<!doctype html><meta charset="utf-8"><h1>待审核诗词（前10首）</h1><a href="/">返回</a>']
    if not rows: parts.append("<p>暂无待审核数据。</p>")
    for row in rows:
        payload=esc(json.dumps(row["payload"],ensure_ascii=False,indent=2))
        ident=esc(row["id"],quote=True)
        parts.append(f'<hr><h2>{esc(row["title"])} · {esc(row["author"])}</h2><pre style="white-space:pre-wrap">{esc(row["content"])}</pre><p>来源模型：{esc(row["model"])}</p><form method="post" action="/review"><input type="hidden" name="csrf" value="{esc(builder.token)}"><input type="hidden" name="id" value="{ident}"><textarea name="payload" rows="14" style="width:95%">{payload}</textarea><p><button name="action" value="edit">保存修改</button> <button name="action" value="approved">批准已保存版本</button> <button name="action" value="rejected">拒绝</button> <button name="action" value="requeue">归档并重新排队</button></p></form>')
    return "".join(parts)

def seek_page(builder,result=None,query=""):
    esc=html.escape
    parts=['<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>诗境 · 寻诗</title><style>body{max-width:800px;margin:25px auto;padding:16px;font:16px system-ui;color:#263d34} textarea{width:95%;height:100px} article{border-bottom:1px solid #ddd;padding:12px} pre{white-space:pre-wrap} button{padding:8px;margin:5px}</style><h1>诗境 · 智能寻诗</h1><a href="/">返回管理中心</a> · <a href="/collection">我的诗词收藏</a> · <a href="/journal">诗词日记</a> · <a href="/profile">文学偏好</a>']
    parts.append(f'<form method="post" action="/seek"><input type="hidden" name="csrf" value="{esc(builder.token)}"><p><textarea name="query" maxlength="2000" required placeholder="描述此时的场景与心情">{esc(query)}</textarea></p><p><label><input type="checkbox" name="confirm">允许将描述发送至已配置模型接口（单次可能收费，不计入构建预算）</label></p><button name="mode" value="local">本地寻诗</button><button name="mode" value="rerank">AI增强寻诗</button><button name="mode" value="global">AI全局寻诗</button></form>')
    if result is not None:
        parts.append(f'<p>模式：{esc(result["mode"])} · API调用：{"是" if result["api_called"] else "否"}</p>')
        status=result.get("status","")
        if status=="confirmation_required": parts.append("<p>请确认联网及可能产生的费用，再选择AI寻诗。</p>")
        if status=="no_candidates_try_global": parts.append("<p>没有本地候选，可以尝试AI全局寻诗。</p>")
        if not result["results"]: parts.append("<p>暂无已匹配结果。请确认已导入诗词及建立本地索引。</p>")
        for row in result["results"]:
            parts.append(f'<article><h2>{esc(row["title"])} · {esc(row["author"])}</h2><pre>{esc(row["content"])}</pre>')
            if row.get("quote"): parts.append(f'<p>匹配原句：{esc(row["quote"])}</p><p>AI推荐理由（未人工审核）：{esc(row["reason"])}</p><p>已与本地语料核对</p>')
            if row.get("enrichment"):
                parts.append(f'<p>释义（{esc(row.get("review_status") or "unreviewed")}）：{esc(row["enrichment"].get("translation",""))}</p>')
            parts.append(f'<form method="post" action="/collection"><input type="hidden" name="csrf" value="{esc(builder.token)}"><input type="hidden" name="id" value="{esc(row["id"])}"><input type="hidden" name="quote" value="{esc(row.get("quote",""))}"><button name="action" value="add">收藏这首诗</button></form>')
            parts.append(f'<p><a href="/journal?poem={esc(row["id"])}">为这首诗写日记</a></p>')
            parts.append(f'<p><a href="/share?id={esc(row["id"])}">制作诗词卡片</a></p>')
            parts.append(f'<p><a href="/appreciate?id={esc(row["id"])}">释义与深度赏析</a></p>')
            parts.append("</article>")
        if result.get("unverified"): parts.append(f'<p>有 {len(result["unverified"])} 项未通过原文核验，未作为推荐展示。</p>')
        if result.get("usage"): parts.append("<p>接口报告用量："+esc(json.dumps(result["usage"],ensure_ascii=False))+"</p>")
    return "".join(parts)+"</html>"

def collection_page(builder, query="",offset=0):
    esc=html.escape
    db=connect(builder.path)
    try: rows=collection_entries(db,query,51,offset)
    finally: db.close()
    from urllib.parse import urlencode
    parts=['<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>我的诗词收藏</title><style>body{max-width:800px;margin:24px auto;padding:16px;font:16px system-ui;color:#263d34}article{border-bottom:1px solid #ccc;padding:16px 0}pre{white-space:pre-wrap}textarea{width:95%}button{margin:6px;padding:8px}</style><h1>我的诗词收藏</h1><a href="/seek">继续寻诗</a> · <a href="/">管理中心</a><p>收藏与笔记仅存本机。不会自动保存你的寻诗心境。</p>']
    parts.append(f'<form method="get" action="/collection"><input name="q" maxlength="200" value="{esc(query)}" placeholder="搜索诗词、分类、笔记"><button>搜索</button></form>')
    if not rows: parts.append("<p>暂无收藏。</p>")
    for row in rows[:50]:
        parts.append(f'<article><h2>{esc(row["title"])} · {esc(row["author"])}</h2><pre>{esc(row["content"])}</pre><p>{esc(row["quote"])}</p><form method="post" action="/collection"><input type="hidden" name="csrf" value="{esc(builder.token)}"><input type="hidden" name="id" value="{esc(row["id"])}"><label>分类 <input name="category" maxlength="60" value="{esc(row["category"])}"></label><p><textarea name="note" maxlength="2000" rows="4" placeholder="自愿记录此刻的感悟">{esc(row["note"])}</textarea></p><button name="action" value="edit">保存笔记</button><button name="action" value="remove">移除收藏</button></form></article>')
    if offset: parts.append('<a href="/collection?'+esc(urlencode({"q":query,"offset":max(0,offset-50)}))+'">上一页</a> ')
    if len(rows)>50: parts.append('<a href="/collection?'+esc(urlencode({"q":query,"offset":offset+50}))+'">下一页</a>')
    return "".join(parts)

def journal_page(builder, poem_id="", offset=0):
    esc=html.escape
    db=connect(builder.path)
    try:
        rows=journal_entries(db,31,offset)
        linked=db.execute("SELECT title,author FROM source WHERE id=?",(poem_id,)).fetchone() if poem_id else None
        if poem_id and not linked: raise ValueError("unknown poem")
    finally: db.close()
    from urllib.parse import urlencode
    parts=['<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>诗词日记</title><style>body{font:16px system-ui;max-width:780px;margin:24px auto;padding:16px;color:#354d40;background:#f5f1e7}article,section{background:white;padding:18px;margin:14px 0;border-radius:12px}input,textarea{font:inherit;max-width:95%;box-sizing:border-box}textarea{width:100%}button{padding:8px;margin:6px}</style><h1>诗词日记</h1><p><a href="/seek">寻诗</a> · <a href="/collection">收藏</a> · <a href="/profile">文学偏好</a> · <a href="/">管理中心</a></p><p>只有主动保存的日记才会写入本机数据库，不自动上传，不进行心理分析。</p>']
    def form(row=None):
        r=row or {}
        ident=r.get("poem_id") or (poem_id if row is None else "")
        label=(r.get("poem_title") or "")+" "+(r.get("author") or "") if row else (" · ".join(linked) if linked else "")
        entry_id=str(r.get("id",""))
        delete_button='<button name="action" value="delete">删除此篇</button>' if row else ""
        return f'<form method="post" action="/journal"><input type="hidden" name="csrf" value="{esc(builder.token)}"><input type="hidden" name="entry_id" value="{esc(entry_id)}"><input type="hidden" name="poem_id" value="{esc(ident)}"><p>{esc(label)}</p><label>日期 <input type="date" name="day" required value="{esc(r.get("day",date.today().isoformat()))}"></label><p><input name="title" maxlength="120" placeholder="给今天一个标题" value="{esc(r.get("title",""))}"></p><p><textarea name="body" maxlength="10000" rows="6" placeholder="记录此刻的心情">{esc(r.get("body",""))}</textarea></p><p><input name="quote" maxlength="300" placeholder="摘句（关联作品后填写）" value="{esc(r.get("quote",""))}"></p><button name="action" value="save">保存日记</button>{delete_button}</form>'
    parts.append("<section><h2>新建日记</h2>"+form()+"</section>")
    for row in rows[:30]: parts.append("<article>"+form(row)+"</article>")
    if offset: parts.append('<a href="/journal?'+esc(urlencode({"offset":max(0,offset-30)}))+'">上一页</a> ')
    if len(rows)>30: parts.append('<a href="/journal?'+esc(urlencode({"offset":offset+30}))+'">下一页</a>')
    return "".join(parts)

def profile_page(builder):
    esc=html.escape
    db=connect(builder.path)
    try: p=profile(db); recs=recommendations(db)
    finally: db.close()
    parts=['<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><style>body{font:16px system-ui;max-width:780px;margin:24px auto;padding:16px;color:#354d40}article{border-bottom:1px solid #ddd;padding:12px}pre{white-space:pre-wrap}</style><h1>我的文学偏好</h1><a href="/collection">收藏</a> · <a href="/journal">日记</a> · <a href="/seek">寻诗</a><p>仅统计实际收藏，不推断人格或心理状态，不读取日记正文。</p>']
    parts.append(f'<p>收藏 {p["total"]} 首 · 日记 {p["journal_count"]} 篇</p>')
    for key,label in (("authors","偏好作者"),("dynasties","朝代"),("categories","自定义分类"),("approved_themes","已审核主题")):
        parts.append(f'<h2>{label}</h2>')
        if not p[key]: parts.append("<p>暂无数据</p>")
        for name,count in p[key]: parts.append(f'<p>{esc(name)} · {count} 首</p>')
    parts.append("<h2>根据收藏推荐未收藏的作品</h2>")
    if not recs: parts.append("<p>先收藏一些诗词，或导入更多作品。</p>")
    for row in recs:
        parts.append(f'<article><h3>{esc(row["title"])} · {esc(row["author"])}</h3><pre>{esc(row["content"])}</pre><p>{esc(row["reason"])}</p><form method="post" action="/collection"><input type="hidden" name="csrf" value="{esc(builder.token)}"><input type="hidden" name="id" value="{esc(row["id"])}"><button name="action" value="add">收藏</button></form></article>')
    return "".join(parts)

def share_page(builder, row, quote="", note="", theme="ink", ratio="portrait"):
    esc=html.escape
    from urllib.parse import urlencode
    svg=render_svg(row,quote,theme,ratio)
    caption=share_caption(row,quote,note)
    themes="".join(f'<option value="{name}" {"selected" if name==theme else ""}>{label}</option>' for name,label in (("ink","水墨"),("jade","青玉"),("night","夜色"),("paper","古笺")))
    ratio_options="".join(f'<option value="{name}" {"selected" if name==ratio else ""}>{label}</option>' for name,label in (("portrait","竖版"),("square","正方形")))
    return f'''<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>诗词卡片</title><style>body{{font:16px system-ui;max-width:720px;margin:24px auto;padding:16px;color:#354d40}}svg{{max-width:100%;height:auto}}textarea{{width:95%}}button{{padding:8px;margin:6px}}</style><h1>诗词卡片</h1><p><a href="/seek">寻诗</a> · <a href="/daily">每日诗词</a> · <a href="/collection">收藏</a></p><form method="post" action="/share"><input type="hidden" name="csrf" value="{esc(builder.token)}"><input type="hidden" name="id" value="{esc(row["id"])}"><label>原文摘句（留空使用首句）<textarea name="quote" maxlength="120">{esc(quote)}</textarea></label><label>个人感悟（仅用于配文）<textarea name="note" maxlength="300">{esc(note)}</textarea></label><p><select name="theme">{themes}</select> <select name="ratio">{ratio_options}</select></p><button name="action" value="preview">预览</button><button name="action" value="download">导出 SVG</button></form>{svg}<h2>朋友圈配文</h2><textarea readonly rows="6">{esc(caption)}</textarea><p>复制配文即可分享。SVG 为矢量格式，中文字体取决于设备；当前无 PNG 导出。</p></html>'''

def daily_page(builder):
    db=connect(builder.path)
    try: row=daily(db)
    finally: db.close()
    esc=html.escape
    if not row: return '<!doctype html><meta charset="utf-8"><h1>每日诗词</h1><p>请先导入真实诗词。</p><a href="/">返回</a>'
    return f'''<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><style>body{{max-width:760px;margin:24px auto;padding:16px;font:18px system-ui;color:#354d40}}pre{{white-space:pre-wrap}}</style><h1>每日诗词</h1><p>{date.today().isoformat()}</p><h2>{esc(row["title"])}</h2><p>{esc(row["dynasty"])} · {esc(row["author"])}</p><pre>{esc(row["content"])}</pre><p><a href="/share?id={esc(row["id"])}">制作卡片</a> · <a href="/appreciate?id={esc(row["id"])}">释义与赏析</a> · <a href="/journal?poem={esc(row["id"])}">写日记</a> · <a href="/seek">继续寻诗</a></p><form method="post" action="/collection"><input type="hidden" name="csrf" value="{esc(builder.token)}"><input type="hidden" name="id" value="{esc(row["id"])}"><button name="action" value="add">收藏</button></form><p><a href="/">管理中心</a></p>'''

def appreciation_page(builder,result):
    esc=html.escape
    row=result["poem"]
    parts=['<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>诗词赏析</title><style>body{font:17px system-ui;max-width:760px;margin:24px auto;padding:16px;background:#f5f1e7;color:#354d40}section{background:white;border-radius:12px;padding:18px;margin:14px 0}pre{white-space:pre-wrap}button{padding:9px;margin:8px 0}</style><h1>释义与深度赏析</h1><a href="/seek">寻诗</a> · <a href="/daily">每日诗词</a>']
    parts.append(f'<section><h2>{esc(row["title"])}</h2><p>{esc(row["dynasty"])} · {esc(row["author"])}</p><pre>{esc(row["content"])}</pre><a href="/share?id={esc(row["id"])}">制作卡片</a></section>')
    if result["status"]=="in_progress": parts.append("<p>此诗已有生成任务，稍后重新打开页面。不会重复请求。</p>")
    if result["rejected"]: parts.append("<p>此诗增强数据曾被拒绝，请先在审核中心处理。</p>")
    for group,fields in (("basic",(("translation","现代释义"),("summary","摘要"),("emotions","情绪"),("themes","主题"),("scenes","场景"),("imagery","意象"),("modern_examples","现代生活"),("quotes","原文摘句"))),("deep",(("background","创作背景"),("appreciation","文学赏析"),("techniques","写作手法"),("life_insight","现代启发"),("uncertainties","不确定性说明")))):
        data=result[group]
        if data:
            parts.append(f'<section><p>来源模型：{esc(data["model"])} · {esc(data["review_status"])}</p>')
            for key,label in fields:
                value=data["payload"].get(key,"")
                if isinstance(value,list): value="、".join(value)
                parts.append(f'<h3>{label}</h3><p style="white-space:pre-wrap">{esc(value)}</p>')
            parts.append("</section>")
    if not result["rejected"]:
        parts.append(f'<form method="post" action="/appreciate"><input type="hidden" name="csrf" value="{esc(builder.token)}"><input type="hidden" name="id" value="{esc(row["id"])}"><p><label><input type="checkbox" name="confirm" required>确认发送此诗原文给已配置模型（可能收费，独立于批量预算）</label></p><button name="action" value="generate">生成或读取已有赏析</button><button name="action" value="refresh">重新生成（可能再次收费）</button></form>')
    if result["api_called"]: parts.append("<p>本次已调用API；模型报告用量："+esc(json.dumps(result.get("request_usage"),ensure_ascii=False))+"</p>")
    elif result["deep"]: parts.append("<p>本次读取本地缓存，未调用API。</p>")
    parts.append("<p>AI赏析不等同于经学术核实的史料。</p>")
    return "".join(parts)+"</html>"

def make_handler(builder, port):
    class Handler(BaseHTTPRequestHandler):
        def log_request(self, code="-", size="-"):
            # Never include search filters or query strings in server access logs.
            self.log_message("%s %s %s", self.command, str(code), str(size))
        def valid_host(self):
            return self.headers.get("Host") in (f"127.0.0.1:{port}",f"localhost:{port}")
        def reply(self,body,status=200,kind="text/html; charset=utf-8",download=False,filename="poetryatlas-batch.txt"):
            data=body.encode("utf-8")
            self.send_response(status); self.send_header("Content-Type",kind)
            self.send_header("Content-Length",str(len(data)))
            self.send_header("Cache-Control","no-store")
            self.send_header("X-Content-Type-Options","nosniff")
            self.send_header("Content-Security-Policy","default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'")
            if download: self.send_header("Content-Disposition",'attachment; filename="'+filename+'"')
            self.end_headers(); self.wfile.write(data)
        def do_GET(self):
            if not self.valid_host(): return self.reply("Forbidden",403)
            from urllib.parse import urlsplit
            target=urlsplit(self.path)
            if target.path=="/appreciate":
                try:
                    q=parse_qs(target.query,max_num_fields=5)
                    db=connect(builder.path)
                    try: result=appreciate(db,q["id"][0])
                    finally: db.close()
                    return self.reply(appreciation_page(builder,result))
                except (KeyError,ValueError): return self.reply("Invalid poem",400)
            if target.path=="/daily": return self.reply(daily_page(builder))
            if target.path=="/share":
                try:
                    q=parse_qs(target.query,max_num_fields=5)
                    db=connect(builder.path)
                    try: row=get_poem(db,q["id"][0])
                    finally: db.close()
                    return self.reply(share_page(builder,row))
                except (KeyError,ValueError): return self.reply("Invalid poem or card",400)
            if target.path=="/profile": return self.reply(profile_page(builder))
            if target.path=="/journal":
                try:
                    q=parse_qs(target.query,max_num_fields=5)
                    return self.reply(journal_page(builder,q.get("poem",[""])[0],int(q.get("offset",["0"])[0])))
                except (ValueError,OverflowError): return self.reply("Invalid journal filter",400)
            if target.path=="/collection":
                try:
                    q=parse_qs(target.query,max_num_fields=5)
                    return self.reply(collection_page(builder,q.get("q",[""])[0],int(q.get("offset",["0"])[0])))
                except (ValueError,OverflowError): return self.reply("Invalid filter",400)
            if self.path=="/seek": return self.reply(seek_page(builder))
            if self.path=="/review": return self.reply(review_page(builder))
            if self.path!="/": return self.reply("Not found",404)
            self.reply(page(builder))
        def do_POST(self):
            if not self.valid_host(): return self.reply("Forbidden",403)
            origin=self.headers.get("Origin")
            if origin and origin!="http://"+self.headers["Host"]: return self.reply("Forbidden",403)
            try:
                length=int(self.headers.get("Content-Length","0"))
                if not 0<length<=8*1024*1024: return self.reply("Invalid request size",413)
                form=parse_qs(self.rfile.read(length).decode("utf-8"),max_num_fields=20)
                if not secrets.compare_digest(form.get("csrf",[""])[0],builder.token):
                    return self.reply("Forbidden",403)
                if self.path=="/start":
                    if form.get("confirm")!=["on"]: raise ValueError("需要确认费用")
                    builder.start(configuration(form))
                elif self.path=="/stop":
                    builder.stop.set()
                elif self.path=="/seek":
                    mode=form["mode"][0]; query=form["query"][0]
                    execute=form.get("confirm")==["on"] and mode!="local"
                    provider=tuple(os.environ[k] for k in ("POETRY_API_BASE","POETRY_API_MODEL","POETRY_API_KEY")) if execute else None
                    db=connect(builder.path)
                    try:
                        result=seek(db,query,mode,execute=execute,provider=provider)
                    except (OSError,TimeoutError) as exc:
                        return self.reply("<p>接口请求失败（可能已计费）："+html.escape(type(exc).__name__)+"</p><a href=\"/seek\">返回</a>",502)
                    finally: db.close()
                    return self.reply(seek_page(builder,result,query))
                elif self.path=="/appreciate":
                    if form.get("confirm")!=["on"]: raise ValueError("confirmation required")
                    ident=form["id"][0]; action=form["action"][0]
                    if action not in ("generate","refresh"): raise ValueError("invalid action")
                    with builder.lock:
                        if builder.active(): raise ValueError("请先停止批量生成")
                        db=connect(builder.path)
                        try:
                            result=appreciate(db,ident)
                            if action=="refresh" or (not result["deep"] and not result["rejected"]):
                                provider=tuple(os.environ[k] for k in ("POETRY_API_BASE","POETRY_API_MODEL","POETRY_API_KEY"))
                                result=appreciate(db,ident,True,action=="refresh",provider)
                        except OSError:
                            return self.reply("模型请求失败，可能已计费。已有缓存未删除。",502)
                        finally: db.close()
                    return self.reply(appreciation_page(builder,result))
                elif self.path=="/share":
                    db=connect(builder.path)
                    try: row=get_poem(db,form["id"][0])
                    finally: db.close()
                    quote=form.get("quote",[""])[0]; note=form.get("note",[""])[0]
                    theme=form["theme"][0]; ratio=form["ratio"][0]
                    if form["action"][0]=="download":
                        return self.reply(render_svg(row,quote,theme,ratio),kind="image/svg+xml; charset=utf-8",download=True,filename="poetryatlas-card.svg")
                    return self.reply(share_page(builder,row,quote,note,theme,ratio))
                elif self.path=="/journal":
                    action=form["action"][0]
                    ident=form.get("entry_id",[""])[0]
                    db=connect(builder.path)
                    try:
                        if action=="save":
                            save_entry(db,form["day"][0],form.get("title",[""])[0],form.get("body",[""])[0],form.get("poem_id",[""])[0] or None,form.get("quote",[""])[0],int(ident) if ident else None)
                        elif action=="delete" and ident: delete_entry(db,int(ident))
                        else: raise ValueError("unknown journal action")
                    finally: db.close()
                    self.send_response(303); self.send_header("Location","/journal"); self.end_headers(); return
                elif self.path=="/collection":
                    action=form["action"][0]; ident=form["id"][0]
                    db=connect(builder.path)
                    try:
                        if action=="add": collect(db,ident,form.get("quote",[""])[0])
                        elif action=="edit": edit_collection(db,ident,form.get("category",[""])[0],form.get("note",[""])[0])
                        elif action=="remove": remove_collection(db,ident)
                        else: raise ValueError("unknown action")
                    finally: db.close()
                    self.send_response(303); self.send_header("Location","/collection"); self.end_headers(); return
                elif self.path=="/review":
                    with builder.lock:
                        if builder.active(): raise ValueError("请先停止 API 任务")
                        db=connect(builder.path)
                        try:
                            action=form["action"][0]
                            change(db,form["id"][0],action,json.loads(form["payload"][0]) if action=="edit" else None)
                        finally: db.close()
                    self.send_response(303); self.send_header("Location","/review"); self.end_headers(); return
                elif self.path in ("/export","/import"):
                    with builder.lock:
                        if builder.active(): raise ValueError("请先停止 API 任务")
                        db=connect(builder.path)
                        try:
                            if self.path=="/export":
                                limit=int(form["limit"][0])
                                if not 1<=limit<=200: raise ValueError("批次数量无效")
                                return self.reply(PROMPT+"\n\n"+json.dumps(pending(db,limit),ensure_ascii=False,indent=2),kind="text/plain; charset=utf-8",download=True)
                            saved,rejected=import_batch(db,json.loads(form["data"][0]),"chatgpt-manual")
                            builder.message=f"人工导入：新增 {saved} 条，拒绝 {len(rejected)} 条"
                        finally: db.close()
                else: return self.reply("Not found",404)
                self.send_response(303); self.send_header("Location","/"); self.end_headers()
            except (ValueError,KeyError,ArithmeticError,TypeError) as exc:
                self.reply("<p>请求无效："+html.escape(type(exc).__name__)+"</p><a href='/'>返回</a>",400)
    return Handler

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--db",default="poetryatlas.db")
    p.add_argument("--port",type=int,default=8765)
    a=p.parse_args()
    if not 1<=a.port<=65535: p.error("Invalid port")
    builder=Builder(a.db)
    server=ThreadingHTTPServer(("127.0.0.1",a.port),make_handler(builder,a.port))
    print(f"http://127.0.0.1:{a.port}",flush=True)
    try: server.serve_forever()
    except KeyboardInterrupt: pass
    finally:
        builder.stop.set()
        if builder.worker: builder.worker.join()
        server.server_close()

if __name__=="__main__": main()
