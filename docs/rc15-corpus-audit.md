# RC15 — 诗词语料分层与明清覆盖审计

## 结论摘要

- **不缩减现有343,333条全量语料**。完整数据库继续作为长尾检索和作品查证底座。
- 当前基础数据清单明确覆盖唐诗、宋诗、宋词、五代词、元曲、纳兰性德等，但没有独立的明代诗词数据集；清代主要通过纳兰性德和《幽梦影》等有限合集覆盖。
- 当前主题精选系统对明清作品的覆盖更弱：基础摘句库127条，其中清代1条、明代0条；内置扩展包240条，朝代分布为唐146、宋80、南北朝3、汉6、晋4、战国1，明清均为0。
- 因此RC15应补强的是**主题精选和写作素材层**，不是盲目把数十万首明清作品全部塞进手机。

## 1. 现有上游语料核查

当前基础语料来自 `palemoky/chinese-poetry`。v0.8.0发布说明统计为343,333首作品、13,646位作者、11个朝代。

项目的 `loader/datas.json` 数据集清单包含：
- 全唐诗、全宋诗；
- 全宋词；
- 五代《花间集》《南唐二主词》；
- 元曲；
- 纳兰性德诗集；
- 《幽梦影》；
- 诗经、楚辞、论语、孟子等其他经典。

清单没有独立的明代诗词合集，也没有完整的清代诗词总集。李清照、晏殊属于宋代词人，已在全宋词数据中；纳兰性德属于清代，已有专门作品集，但不能据此认为清代词作已完整收录。

参考：
- https://github.com/palemoky/chinese-poetry-api/releases/tag/v0.8.0
- https://github.com/palemoky/chinese-poetry/blob/27094080669241a97ab04aabcdc061b16c4326ca/loader/datas.json
- https://github.com/palemoky/chinese-poetry/tree/27094080669241a97ab04aabcdc061b16c4326ca/宋词

## 2. 当前主题精选库核查

以RC14代码和内置资源为准：

| 资源 | 记录数 | 明代 | 清代 |
|---|---:|---:|---:|
| `mobile/lib/scenes.dart` 基础精选 | 127 | 0 | 1 |
| `mobile/assets/scenes_expansion.json` 内置扩展 | 240 | 0 | 0 |
| **合计** | **367** | **0** | **1** |

因此，主题推荐和作文素材中明清文学的可见度明显不足。这里的367条是主题摘句资源，不等于全量SQLite数据库的作品数。

## 3. 明清补充数据源候选

### 候选A：Cohenjikan/shiyun-corpus

这是目前发现的结构最适合做来源审计的候选。其README和REPORT声明：
- 总记录970,326条；
- 公开层763,547条，隔离层206,779条；
- 明代252,694条，清代107,791条（这是报告中的朝代总量，不代表全部均为词，也不代表全部都可直接公开）；
- 每条记录包含来源文件和许可字段；
- 公开层标记为PD，现代/在册作者等许可不明确或受限内容隔离在`data/_restricted/`。

重要限制：代码仓库采用MIT许可，不代表所有诗词文本均为MIT。文本必须按记录中的`provenance.license`处理。RC15只把它作为候选语料和校勘线索；不整库复制，不摄取restricted层。即使标为PD，也要抽查原始出处和作者年代。

参考：
- https://github.com/Cohenjikan/shiyun-corpus
- https://github.com/Cohenjikan/shiyun-corpus/blob/main/SOURCES.md
- https://github.com/Cohenjikan/shiyun-corpus/blob/main/REPORT.md

### 候选B：snowtraces/poetry-source

该项目覆盖三国至明清的诗、词、曲，可用于作者、题名和朝代交叉核对。但README对数据来源的说明较概括，暂未发现足以替代逐条出处核验的统一provenance/许可信息。因此只作为交叉检索参考，不直接批量导入。

参考：https://github.com/snowtraces/poetry-source

## 4. RC15数据分层决策

| 层级 | 内容 | 用途 | 处理方式 |
|---|---|---|---|
| A：主题精选层 | 教材名篇、名家代表作、经过出处核验的明清摘句 | 150主题、智能寻诗解释、作文引用 | 人工审核，优先展示 |
| B：现有扩展层 | 当前343,333条全量数据库 | 常规搜索、作者作品查询 | 原样保留 |
| C：长尾原始层 | 冷门作品、低置信度或来源信息不足的记录 | 兜底检索 | 保留原文，明确来源/置信度，不默认进入作文素材 |

**不得因建立A层而删除B/C层。** A层只改变推荐优先级，不改变原始语料。

## 5. 明清精选补充的第一批范围

先做100–150条经核验的明清作品摘句，覆盖约30–50个主题，而不是追求数量。重点作者候选包括：

- 明代：高启、于谦、唐寅、杨慎、王世贞、陈子龙、夏完淳等；
- 清代：纳兰性德、郑燮、袁枚、龚自珍、黄景仁、顾炎武、王士祯等。

以上只是候选作者名单，不代表其所有作品自动纳入。每一首必须逐条确认作者、朝代、题名、正文、体裁和版本。

### 每条补充记录的最低字段

```json
{
  "id": "stable-id",
  "dynasty": "明或清",
  "genre": "shi或ci或qu",
  "author": "作者",
  "title": "作品题名",
  "quote": "连续、逐字核验的原文摘句",
  "source_work": "总集或别集名称",
  "source_edition": "版本/出版信息",
  "source_location": "卷次、页码或稳定数字化出处",
  "license": "PD",
  "verification": "two-source-checked"
}
```

没有可靠出处的条目不进入A层；不得用AI补写缺失诗句或自行拼接不同段落。

## 6. RC15代码改造建议

1. 扩展`ClassicExcerpt`，为新摘句增加可选的来源、版本、许可和核验状态字段，保持旧构造方式兼容。
2. 扩展Scene Pack格式：兼容旧版v1；新增v2时，对明清新增记录强制要求provenance字段。
3. 在摘句详情中显示作者、朝代、作品、出处和核验状态。
4. 将明清补充包作为独立JSON资源，仍遵循现有5MB上限和离线读取机制；不把大体量新语料直接写入应用主数据库。
5. 为每条新摘句建立主题关联，并增加去重、出处字段、PD许可和正文完整性测试。
6. 完成后再评估是否把高质量明清作品纳入BGE-M3向量库；不在本阶段盲目扩大向量库体积。

## 7. RC15验收标准

- 现有343,333条原始数据库不减少；
- 旧Scene Pack v1仍能正常加载；
- 新Scene Pack v2缺失出处或许可字段时拒绝导入；
- 首批100–150条明清摘句全部有可追溯出处；
- 明代和清代主题摘句不再为0/1条；
- 全部新记录通过作者、题名、原文、朝代、重复项及许可检查；
- 离线阅读、收藏、复制、主题跳转和旧数据恢复不回归。

---
*本审计是RC15的实施基线。数量来自所引用仓库的发布说明/构建报告及RC14实际资源统计；候选语料的许可和版本仍须逐条核验，不能把上游仓库的整体许可等同于文本许可。*

## RC15 implementation checkpoint

The upstream type_id ranges 10–39, 50–59 and 70–79 define the explicit poetry/ci/qu/Shijing/Chuci scope; 99 and null stay available in all-corpus mode. Anthology bitmask >0 defines the initial core subset, not a claim of human-reviewed quality. Balanced mode reserves up to one quarter of native candidates for anthology-marked poems within a single full scan. The real build audit records actual scope counts, dynasty and selected author counts. V1 legacy packs remain readable; new v2 provenance is a declaration rather than an independent verification by the app. Backups preserve optional source metadata. The 100–150 Ming-Qing supplement and a larger audited core are still pending; no unverified text is bundled.
