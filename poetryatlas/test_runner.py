import unittest
from decimal import Decimal
from types import SimpleNamespace
from poetryatlas.storage import connect, import_poems, pending
from poetryatlas.runner import run, split_batches

class RunnerTests(unittest.TestCase):
    def test_budget_and_resume(self):
        db=connect(":memory:")
        self.addCleanup(db.close)
        import_poems(db,[{"dynasty":"唐","author":"李白","title":str(i),"content":"举头望明月"} for i in range(5)])
        args=SimpleNamespace(workers=2,max_calls=10,batch=2,chars=10000,price=Decimal(".05"),daily=Decimal(".10"),model="test",base="",key="",max_tokens=1000,timeout=1,interval=0)
        def fake(base,model,key,rows,max_tokens,timeout):
            return [dict(id=r["id"],translation="望月",summary="望月",emotions=[],themes=[],scenes=[],imagery=[],modern_examples=[],quotes=["望明月"]) for r in rows]
        self.assertEqual(run(db,args,fake),(2,4))
        self.assertEqual(len(pending(db,10)),1)
        self.assertEqual(run(db,args,fake),(0,0))
        args.daily=Decimal(".15")
        self.assertEqual(run(db,args,fake),(1,1))
    def test_split(self):
        rows=[{"content":"a"*10} for _ in range(5)]
        self.assertEqual([len(x) for x in split_batches(rows,3,20)],[2,2,1])
    def test_failed_not_repeated(self):
        db=connect(":memory:")
        self.addCleanup(db.close)
        import_poems(db,[{"dynasty":"唐","author":"李白","title":"静夜思","content":"举头望明月"}])
        args=SimpleNamespace(workers=2,max_calls=10,batch=2,chars=10000,price=Decimal(".05"),daily=Decimal("1"),model="test",base="",key="",max_tokens=1000,timeout=1,interval=0)
        def fail(*args): raise TimeoutError()
        self.assertEqual(run(db,args,fail),(1,0))
        self.assertEqual(len(pending(db,10)),1)
        self.assertEqual(db.execute("SELECT status FROM request_ledger").fetchone()[0],"failed")

if __name__=="__main__": unittest.main()
