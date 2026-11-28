import unittest
from poetryatlas.storage import connect, import_poems, pending, save
from poetryatlas.search import rebuild, search

class SearchTests(unittest.TestCase):
    def test_enriched_and_original(self):
        db=connect(":memory:")
        self.addCleanup(db.close)
        import_poems(db,[
            dict(dynasty="唐",author="李白",title="静夜思",content="举头望明月，低头思故乡。"),
            dict(dynasty="唐",author="柳宗元",title="江雪",content="孤舟蓑笠翁，独钓寒江雪。")])
        row=next(r for r in pending(db,10) if r["title"]=="静夜思")
        save(db,dict(id=row["id"],translation="望月思乡",summary="乡愁",emotions=["思念"],themes=["思乡"],scenes=["异地工作"],imagery=["明月"],modern_examples=["出差想念家人"],quotes=["低头思故乡"]),row,"test","v1")
        self.assertEqual(rebuild(db),2)
        self.assertEqual(search(db,"出差想念家人")[0]["title"],"静夜思")
        self.assertEqual(search(db,"孤舟寒江雪")[0]["title"],"江雪")
        self.assertEqual(search(db,"!!!"),[])
        with db:
            db.execute("UPDATE enrichment SET review_status='rejected'")
        rebuild(db)
        self.assertEqual(search(db,"出差想念家人"),[])

if __name__=="__main__": unittest.main()
