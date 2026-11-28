import json
import tempfile
import unittest
from pathlib import Path
from poetryatlas.storage import connect, import_poems, pending
from poetryatlas.manual import export_batch, import_batch
from poetryatlas.import_api import convert

class ManualTests(unittest.TestCase):
    def test_roundtrip(self):
        db=connect(":memory:")
        self.addCleanup(db.close)
        poem={"dynasty":"唐","author":"李白","title":"静夜思","content":"举头望明月，低头思故乡。"}
        import_poems(db,[poem])
        row=pending(db,1)[0]
        with tempfile.TemporaryDirectory() as directory:
            path=Path(directory)/"batch.txt"
            self.assertEqual(export_batch(db,path,1),1)
            self.assertIn(row["id"],path.read_text(encoding="utf-8"))
        item={"id":row["id"],"translation":"望月思乡","summary":"乡愁","emotions":["思念"],"themes":[],"scenes":[],"imagery":[],"modern_examples":[],"quotes":["低头思故乡"]}
        self.assertEqual(import_batch(db,{"items":[item]},"manual"),(1,[]))
        self.assertEqual(import_batch(db,{"items":[item]},"manual"),(0,[]))
        self.assertEqual(pending(db,1),[])
        invalid=dict(item,id="unknown")
        self.assertEqual(len(import_batch(db,{"items":[invalid]},"manual")[1]),1)

    def test_convert(self):
        row={"dynasty":{"name":"唐"},"author":{"name":"李白"},"title":"静夜思","content":["举头望明月","低头思故乡"]}
        self.assertEqual(convert(row)["content"],"举头望明月\n低头思故乡")

if __name__=="__main__":
    unittest.main()
