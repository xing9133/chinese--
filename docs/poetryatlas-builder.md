# PoetryAtlas Builder 使用指南

Python 3.10+，无需第三方 Python 包。在仓库根目录运行。

## 导入
先按上游 README 启动 Go 服务（获取数据子模块及数据库）。
先小规模验证响应结构：
```sh
python -m poetryatlas.import_api --max-pages 2
python -m poetryatlas.cli status
```
确认导入字段正确后，取消 max-pages 限制。也可用 cli import 导入 JSONL，每行包含 dynasty、author、title、content。不要把 API 密钥或本地数据库提交至公开仓库。

## 免费人工模式
```sh
python -m poetryatlas.manual export batch.txt --limit 30
python -m poetryatlas.manual import response.json --rejects rejects.json
```
将 batch.txt 内容交给 ChatGPT，保存返回的 JSON 为 response.json。导出和拒绝记录路径必须是新文件。

## 并发 API 模式
在本地环境变量中配置 POETRY_API_BASE（包含 /v1）、POETRY_API_MODEL、POETRY_API_KEY。使用可信服务商。
```sh
python -m poetryatlas.runner --batch 50 --workers 2 --price 0.05 --daily 2 --max-calls 40
```
上述命令仅试运行。确认价格、模型输出上限和服务商规则后，添加 --execute 才发出请求。
--chars 是输入字符数近似限制，不是 tokenizer 精确计数；超长单首仍独立处理。
每日预算按 UTC 日期计算，费用是固定按次估计，失败或不确定请求也保留预留金额。不是供应商账单。仅运行一个调度器实例，不与旧 cli generate 同时运行（旧入口不共享账本）。
失败诗词不会在同一轮反复请求；下次运行可重新处理。没有自动后台运行。
目前支持本地 Web GUI 与协作式停止派发；尚不支持当地时区预算或自动指数退避。按 Token 计费可使用新 runner 或网页入口。

## 测试
```sh
python -m unittest discover -s poetryatlas -p 'test_*.py' -v
```
测试使用内存 SQLite 与模拟模型响应，不调用付费 API。真实 API、全量导入及上游 Go 集成须另行验证。

## 本地 Web 管理界面

```sh
python -m poetryatlas.dashboard --db poetryatlas.db --port 8765
```
浏览器访问 http://127.0.0.1:8765 。先用上述导入工具导入诗词，再启动管理界面。模型地址、名称与密钥由本机环境变量提供。启动真实请求需要勾选确认；停止后已派发请求仍会返回并保存。恢复时继续处理未完成诗词。不要同时运行 CLI 生成器或多个管理实例。页面手动刷新，当前仅提供按次预估账本，不是供应商真实账单；人工模式导入只显示拒绝数量，详细拒绝记录请使用 CLI。不要将服务暴露至公网。

CI 配置：.github/workflows/poetryatlas-tests.yml，触发 push、PR 或手动运行。不使用真实模型接口。Fork 仓库可能需要在 Actions 页面启用工作流。实际测试结果以 Actions 日志为准。

## 模型检测与质量审核

```sh
python -m poetryatlas.providers --execute
python -m poetryatlas.review list --status unreviewed
```
模型检测只调用 GET /models，需服务商支持；不生成文本。远程地址要求 HTTPS，本机 Ollama 允许 HTTP，禁止 HTTP 重定向以保护密钥。
管理界面 /review 提供前十条待审核记录；修改后仍为待审核，批准需单独操作；重新排队会归档旧结果并保留原文。CLI 支持 approved/rejected/edit/requeue。运行生成期间不要用 CLI 修改审核状态。
新版请求日志保存服务商返回的输入和输出 Token 以及失败类型、未完成 ID。未提供的用量为 NULL；截断或网络失败可能无用量记录。按次及按 Token 预算仍为估算，不是实际账单。旧记录不补造用量。当前无自动重试，恢复时未完成记录可再次进入队列。

## Token 计费与安全停止

```sh
python -m poetryatlas.runner --price 0.10 --daily 2 --input-rate 1 --output-rate 2 --workers 1
```
输入/输出费率单位为元/百万 Token；此模式 --price 为每次请求的保守预留金额，不是固定价格。默认试运行，添加 --execute 才调用接口。根据已返回的用量结算预估费用，缺失用量保留预留并停止新请求。若单次实际估算超过预留，或遇到 429/401/403，停止后续批次，但并发中已发出的请求仍可能收费。请根据供应商规则选择足够高的预留；此机制不保证实际账单上限，不处理缓存、阶梯价、额外推理费用。先用并发1试验。无自动付费重试；排查后手动恢复。

## Stage 4 本地多字段词法检索基线

```sh
python -m poetryatlas.search rebuild
python -m poetryatlas.search search '出差想念家人' --limit 10
```
使用 SQLite FTS5 与中文单字、双字词项，对原文、释义、现代场景、情绪、主题、意象加权。未增强诗词仍可按原文检索；拒绝的增强数据不参与重建。导入及审核修改后必须重建索引；运行生成任务期间不要重建。此为词法检索，不是 BGE 向量检索。后续需接入上游语义召回与增强向量索引。局部验证：storage.py、search.py、test_search.py 的 Git blob SHA 与仓库对应版本一致，Python unittest 执行 1 项综合测试通过（两首真实诗词节选，手写测试标签），不是全量准确率验证。


## AI 寻诗（可选联网）

管理界面新增 /seek 页面。默认本地检索，不调用模型。AI 增强寻诗对最多 30 条词法候选重新筛选；无候选时不调用模型，提示改用 AI 全局寻诗。AI 全局寻诗不受本地候选约束，使用大模型提出诗名、作者及连续原句，再到完整已导入的 source 表中核验。只有唯一匹配的作品作为正式推荐，返回原始数据库文本；未核验项不展示为可信诗词。原文核验并不保证文学解释准确，推荐理由仍属于 AI 生成。当前采用精确标题和作者以及忽略标点、空白的诗句匹配，异体字、简繁、别名或未收录作品可能被拒绝。

```sh
python -m poetryatlas.seek '独在异乡想家'
python -m poetryatlas.seek '经历挫折仍然乐观' --mode rerank
python -m poetryatlas.seek '经历挫折仍然乐观' --mode global --execute
```

第二条未传 --execute 不会发送 API 请求；第三条显式允许一次调用。网页必须勾选联网及费用确认。使用现有 POETRY_API_BASE、POETRY_API_MODEL、POETRY_API_KEY。每次 AI 查询最多请求一次，最大输出 2500 Token，无自动重试，交互寻诗费用不进入 Builder 批量生成预算。不要刷新已提交的 POST 页面以免浏览器重复提交。查询会发送给配置的模型服务商，避免包含私人信息。未导入语料不能完成全局核验。本地模式目前仍为 FTS5 词法检索；BGE-M3 联合向量召回未接入该页面。test_seek.py 为模拟响应单元测试，尚待运行验收。

## 轻量产品验证与私人诗集

不必先生成全量释义即可使用 AI 全局寻诗与原文核验。建议优先验证真实用户场景、推荐质量及收藏使用价值，再决定是否投入全量语义增强。批量构建工具保留但不默认启动。

/seek 的结果可收藏到 /collection。收藏以原诗 ID 去重，保存已核验摘句、用户主动填写的分类及笔记；支持查询、编辑和删除，删除收藏不删除原始诗词。寻诗描述不自动写入收藏库。收藏库为本机 SQLite，未加密；浏览器可能保留搜索历史，不要提交数据库或个人笔记到公开 GitHub。联网 AI 查询仍会将描述发送给配置的服务商。此阶段不提供跨设备同步、移动端或完整语义向量融合。


## 每日诗词、朋友圈配文和古风卡片（Stage 6）
启动 `python -m poetryatlas.dashboard` 后访问 /daily；在寻诗结果中点击制作诗词卡片。支持水墨、青玉、夜色、古笺配色，正方形 1080×1080 或竖版 1080×1440 SVG。摘句须与数据库原文核对；个人感悟仅用于可复制的配文，不自动生成、不保存。SVG 依赖系统中文字体，尚不支持 PNG 导出或直接分享到微信。每日诗词按设备日期固定一首，优先已审核作品；不宣称名篇筛选或季节匹配。无诗词时提示先导入。

## 以图寻诗（CLI 初版）
```sh
python -m poetryatlas.vision photo.jpg
python -m poetryatlas.vision photo.jpg --query '秋天江边的落日' --execute
```
第一条只提示需要确认，不读取图片或联网。第二条发送一次图文请求，需明确配置 POETRY_VISION_BASE、POETRY_VISION_MODEL、POETRY_VISION_KEY；模型必须支持 OpenAI-compatible image_url 多模态输入，普通文本模型不一定支持。JPEG、PNG、WebP 最大 5 MiB，当前仅校验文件头及大小，不解码或去除 EXIF。发送前应使用无敏感人物和位置元数据的图片；原图会交给配置的供应商，可能产生费用，不纳入批量构建预算。结果沿用本地诗名、作者、原句核验，不展示无法核验的作品。不自动保存图片或描述，不自动重试。网页上传和安卓相册入口待开发。

新增 test_share.py 包含每日诗词稳定性、四主题两比例 SVG 解析及文本转义、图片调用确认和模拟核验测试。尚未执行仓库完整测试。


## 按需释义与深度赏析
从 /seek 或 /daily 打开释义与赏析页面。GET 页面只读缓存，不发模型请求。首次生成需勾选明确费用确认；一次请求最多输出 2500 Token，生成基础增强及深度赏析。后续直接读本地缓存，无需再次请求。主动刷新会追加新的深度赏析版本，但不覆盖已有基础增强或审核状态；基础增强修改、拒绝、重新排队由审核中心管理，并使旧赏析失效（保留历史）。新基础增强及审核变更会增量刷新已经建立的 FTS5 索引；首次仍需 search rebuild。全量导入或批量生成后仍应重建索引。FTS 单条更新目前可能扫描索引，性能须实测。

```sh
python -m poetryatlas.appreciation POEM_ID
python -m poetryatlas.appreciation POEM_ID --execute
python -m poetryatlas.appreciation POEM_ID --execute --refresh
```
使用现有 POETRY_API_BASE、POETRY_API_MODEL、POETRY_API_KEY；未显式允许时不请求。不同模型不自动触发刷新。费用暂独立于批量构建预算，返回用量仅为服务商报告。普通生成有缓存即返回；显式刷新可能再次计费。不要刷新已提交的付费 POST 页面。AI 历史背景与文学解释未经人工审核，原文核验不等于事实核验。跨进程请求标记防止同诗同时生成，进程崩溃后可能留下标记；确认没有任何同诗请求运行时，才可通过 SQLite 手动清理 appreciation_inflight 对应记录。CLI 不应与批量生成并行使用。test_appreciation.py 新增四项单元测试，尚待完整运行验收。无需预先生成全部诗词的释义。
