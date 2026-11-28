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
目前支持本地 Web GUI 与协作式停止派发；尚不支持按 Token 自动预算扣减、当地时区预算或自动指数退避。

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
新版请求日志保存服务商返回的输入和输出 Token 以及失败类型、未完成 ID。未提供的用量为 NULL；截断或网络失败可能无用量记录。按次预算仍为估算，不是实际账单。旧记录不补造用量。当前无自动重试，恢复时未完成记录可再次进入队列。
