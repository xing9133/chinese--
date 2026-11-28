import json
import tempfile
import unittest
from pathlib import Path
from poetryatlas.corpus import convert, import_tree, export_jsonl
from poetryatlas.storage import connect, fingerprint

class CorpusTests(unittest.TestCase):
    def test_import_and_export_preserve_text(self):
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory)
            (root/"全唐诗").mkdir()
            (root/"宋词").mkdir()
            tang={"author":"李白","title":"靜夜思","paragraphs":["牀前明月光，疑是地上霜。","舉頭望明月，低頭思故鄉。"],"id":"sample","tags":["唐诗三百首"]}
            song={"author":"蘇軾","title":"題西林壁","paragraphs":["橫看成嶺側成峰，遠近高低各不同。"]}
            ci={"author":"蘇軾","rhythmic":"水調歌頭","paragraphs":["明月幾時有？把酒問青天。"]}
            for name,rows in [("全唐诗/poet.tang.0.json",[tang,tang,{"invalid":True}]),("全唐诗/poet.song.0.json",[song]),("宋词/ci.song.0.json",[ci])]:
                (root/name).write_text(json.dumps(rows,ensure_ascii=False),encoding="utf-8")
            db=connect(root/"sidecar.db")
            self.addCleanup(db.close)
            result=import_tree(db,root,revision="fixture")
            self.assertEqual(result,dict(files=3,rows=5,inserted=3,rejected=1,duplicates=1))
            self.assertEqual(import_tree(db,root)["inserted"],0)
            self.assertEqual(db.execute("SELECT COUNT(*) FROM corpus_origin").fetchone()[0],4)
            output=root/"mobile.jsonl"
            self.assertEqual(export_jsonl(db,output),3)
            records=[json.loads(line) for line in output.read_text(encoding="utf-8").splitlines()]
            self.assertTrue(all(r["id"]==fingerprint(r) for r in records))
            self.assertIn(convert(tang,"唐","title")["content"],[r["content"] for r in records])
            with self.assertRaises(FileExistsError): export_jsonl(db,output)
    def test_missing_collection_and_wrong_schema(self):
        with self.assertRaises(ValueError): convert({"author":"x","title":"y","paragraphs":"z"},"唐","title")
        with tempfile.TemporaryDirectory() as directory:
            db=connect(":memory:")
            self.addCleanup(db.close)
            with self.assertRaises(ValueError): import_tree(db,Path(directory))
