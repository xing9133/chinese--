import unittest
from poetryatlas.storage import connect, import_poems, pending, save
from poetryatlas.review import records, change
from poetryatlas.providers import endpoint
from poetryatlas.cli import BatchResult

class QualityTests(unittest.TestCase):
    def test_audit_requeue(self):
        db=connect(":memory:")
        self.addCleanup(db.close)
        import_poems(db,[dict(dynasty="唐",author="李白",title="静夜思",content="举头望明月，低头思故乡。")])
        row=pending(db,1)[0]
        item=dict(id=row["id"],translation="望月思乡",summary="思乡",emotions=["思念"],themes=[],scenes=[],imagery=[],modern_examples=[],quotes=["低头思故乡"])
        save(db,item,row,"test","v1")
        change(db,row["id"],"approved")
        self.assertEqual(len(list(records(db,"approved"))),1)
        with self.assertRaises(ValueError):
            change(db,row["id"],"edit",dict(item,quotes=["不存在"]))
        self.assertEqual(len(list(records(db,"approved"))),1)
        change(db,row["id"],"edit",dict(item,summary="月夜思乡"))
        self.assertEqual(list(records(db))[0]["payload"]["summary"],"月夜思乡")
        change(db,row["id"],"requeue")
        self.assertEqual(len(pending(db,1)),1)
        self.assertEqual(db.execute("SELECT COUNT(*) FROM review_history").fetchone()[0],3)
    def test_endpoint(self):
        self.assertEqual(endpoint("https://example.com/v1","models"),"https://example.com/v1/models")
        self.assertEqual(endpoint("http://localhost:11434/v1","models"),"http://localhost:11434/v1/models")
        for url in ("http://example.com","https://user:pass@example.com","https://example.com?q=1"):
            with self.assertRaises(ValueError): endpoint(url,"models")
    def test_usage(self):
        self.assertEqual(BatchResult([],None).usage,{})
        self.assertEqual(BatchResult([],{"prompt_tokens":100,"completion_tokens":20,"total_tokens":120}).usage["total_tokens"],120)
        self.assertEqual(BatchResult([],{"prompt_tokens":-1,"total_tokens":"12"}).usage,{})

if __name__=="__main__": unittest.main()
