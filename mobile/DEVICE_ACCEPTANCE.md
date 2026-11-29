# Device acceptance gates (RC4)
 
Three distinct evidence levels:
 
1. Real upstream release audit: 343333 vectors, corpus IDs and hashes matched in CI (no cloud API).
2. Android emulator smoke: test-only four-row synthetic fixture exercises actual Kotlin MethodChannel, Zstandard decompression, signed byte dot product, top-k/ties, corpus hash mismatch, invalid archive, zero query, and native package version. No fixture is shipped as user content. This is not full-scale device performance or model quality evidence.
3. Physical Android acceptance: owner runs actual downloaded full corpus and vector archive, model compatibility check, five-case benchmark, and verifies existing data survives a signed upgrade.
 
## Physical device checklist
 
- Install RC APK on a test device. Note current build, device RAM and free disk.
- First start: confirm progress screen completes; open Home, Library, reading settings, collections and journal. Relaunch and note initialization time.
- Download full corpus, cancel partway, resume and verify exact count. Download matching vector archive; verify count 343333.
- Configure a personally owned SiliconFlow key in BGE-M3 settings; no key is sent to the repository. Run the 1024-dimension probe and then three-document compatibility test. Record actual cosine scores, not predicted values.
- Run one five-question benchmark batch. Copy JSON results; record rank metrics and timings. Try a natural-language query and exact poem title independently.
- Optionally configure DeepSeek, rerank, and confirm original texts remain unchanged.
- Create a favorite and journal, make a personal backup, verify restoration on a separate test install before any uninstall. Keep custom content-pack files separately.
- Build signed release candidate with owner key and test same-signature higher-build upgrade. Debug-to-release migration may require backup/restore.
- Do not publish a stable release or claim full compatibility before the above checks.
 
RC4 adds a separate emulator workflow. Its result must be checked independently of APK compilation. No paid model requests are issued in CI.

## RC13 additional acceptance

- On a physical phone, repeat exactly the same natural-language query twice within the same session. Record the first and repeat timings separately. Verify cache indicator, identical verified candidate IDs and zero extra embedding request when the cloud cache also hits. A rank cache hit still rechecks originals and executes lexical fusion; no cold-scan acceleration is claimed.
- Use one-click guided search, record embedding, vector/original, lexical, fusion and text-model times. Copy a recommended excerpt and verify exact source text and attribution. If the text provider fails, initial verified results must remain. CI does not exercise live paid services.
