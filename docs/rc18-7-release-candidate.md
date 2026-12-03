# 诗境 PoetryAtlas RC18.7 发布候选说明

- 目标版本：2.0.0-rc.18.7（Android build 64）
- 开发分支：poetryatlas-v2.0-rc16
- 此文档是发布候选记录，不代表已公开发布正式版。

## 本轮功能

- 30篇原创学习范文，10个主题，每主题3种文体，均超过1000汉字；63处登记诗词引用。
- 204组语言训练，覆盖开篇、结尾、段落表达、诗词融入、专项仿写、修改训练及范文细读。
- 人物与典故素材、组合论证、跨主题诗词迁移、审题立意及选材。
- 写作提纲带入编辑器并随作文历史版本保存；个人备份兼容旧版无提纲记录。
- 本地学习活动统计及基于练习覆盖率的推荐，不消耗AI额度。
- 阅读字号、行距、筛选重置、快速保存及窄屏布局优化。

## 已有自动化验收证据

- https://github.com/xing9133/chinese--/actions/runs/47054986690 ：Flutter analyze、flutter test、debug APK构建和上传成功。
- https://github.com/xing9133/chinese--/actions/runs/47055006490 ：Android模拟器原生向量检索、作文流程、SQLite迁移、备份恢复集成测试成功。
- 上述结果基于版本号更新前的源码。build 64 仍须重新完成构建。
- 真实BGE-M3、DeepSeek联网调用及语义质量、真实手机覆盖安装尚未验收；原创作文仍待教师审阅。

## 正式签名候选构建

在 Actions → PoetryAtlas Android APK → Run workflow 中，选择 poetryatlas-v2.0-rc16，勾选 signed_release。仅在仓库所有者已经安全配置 POETRYATLAS_KEYSTORE_BASE64、POETRYATLAS_STORE_PASSWORD、POETRYATLAS_KEY_PASSWORD、POETRYATLAS_KEY_ALIAS 时执行。不将密钥写入源码或聊天。工作流生成 PoetryAtlas-signed-release-candidate（APK、SHA256SUMS.txt、signature.txt），不自动公开发布。

签名证书必须与手机旧版本一致，才能尝试覆盖安装；新旧构建号必须满足Android升级条件。若旧版使用临时调试签名，正式签名通常不能覆盖。先导出个人备份，并独立验证可恢复性；API配置需另行记录（备份不包含密钥）。不要为了安装直接卸载旧版本。

## 发布门槛

1. build 64 测试和打包成功。
2. 所有者正式签名候选构建成功，核对签名证书与既有安装包。
3. 真机验证升级及恢复；核查实际联网调用。
4. 发布者核对 APK、SHA256SUMS.txt 与签名文件，再创建 GitHub Release。现有应用更新检查只识别非预发布的 poetryatlas-vX.Y.Z-buildN 标签；RC18.7候选应保持预发布状态，不伪装为稳定版本。稳定版可在验收后采用 poetryatlas-v2.0.0-build64（前提是构建号仍对应实际发布包）。
