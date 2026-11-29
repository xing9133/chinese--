# PoetryAtlas BGE-M3 deployment (V1.5 RC)
 
This optional deployment reuses the upstream Go server and the v0.8.0 released vector database. Android's local corpus is pinned to the same release. It is **not** an on-device embedding model. Do not use an unrelated 1024-dimensional model just because the dimension matches.
 
## Host setup
 
1. Install Docker with Compose and Ollama on the host, then run `ollama pull bge-m3`. Ensure Ollama is running. Verify locally using `curl http://localhost:11434/v1/models` and an actual embedding request. Windows PowerShell users can use curl.exe.
2. The container must reach the host's Ollama endpoint. Docker Desktop normally resolves host.docker.internal; Linux uses the host-gateway alias. If the Ollama listener is loopback-only and cannot be reached, configure a Docker-reachable bind address and firewall to allow ONLY the necessary Docker network. Do not expose port 11434 publicly.
3. Copy deploy/poetryatlas-semantic.env.example to deploy/.env locally. For an optional compatible remote embedding provider, set its HTTPS /v1 endpoint, exact BGE-M3 model identifier, and its own key. No key is necessary for local Ollama. Do not commit deploy/.env.
4. From the repository root:
 
```sh
docker compose --env-file deploy/.env -f deploy/poetryatlas-semantic.compose.yml up -d --build
docker compose --env-file deploy/.env -f deploy/poetryatlas-semantic.compose.yml logs -f poetry-semantic
```
 
First boot downloads and checks the matching database and vector archive via upstream startup.sh. Reserve several GB disk space and adequate RAM. The server's vector loader validates corpus fingerprint and query dimensionality. If the embedding model starts late, semantic queries can initially fail.
 
## Verify on the host before exposing anything
 
```sh
curl --fail http://127.0.0.1:1279/api/v1/health
curl --fail --get http://127.0.0.1:1279/api/v1/poems/semantic --data-urlencode 'q=人生遭遇挫折仍要坚持理想' --data-urlencode 'lang=zh-Hans' --data-urlencode 'limit=5'
```
 
Health alone checks SQLite, not semantic readiness. A 503 indicates semantic search disabled; 502 indicates embedding unavailable. Check logs for the loaded vector index and model; test multiple paraphrases with no exact query wording. A 200 alone does not prove literary quality or model identity.
 
## Connect Android privately
 
The API listens on host loopback only. Use a trusted HTTPS reverse proxy or private Tailscale HTTPS service restricted to authorized clients, forwarding to 127.0.0.1:1279. Do not open the embedding API or unauthenticated poetry API directly to the public internet. Android requires HTTPS, not plain LAN HTTP. In 自由寻诗 → 语义服务设置 enter the HTTPS root, save, then test the fixed query. Install the matching full corpus for wider local verification. Configure DeepSeek separately for optional AI reranking. No keys are embedded in the APK.
 
This compose configuration is source preparation, not proof of deployment. Docker, Ollama, real embedding responses, HTTPS routing and Android connectivity must be tested on your host.
