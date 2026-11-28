import unittest
from decimal import Decimal
from types import SimpleNamespace
from poetryatlas.storage import connect, import_poems, pending
from poetryatlas.runner import run
from poetryatlas.cli import BatchResult

class BillingTests(unittest.TestCase):
    def setup_data(self):
        db=connect(":memory:")
        self.addCleanup(db.close)
        import_poems(db,[dict(dynasty="唐",author="李白",title=str(i),content="举头望明月") for i in range(3)])
        args=SimpleNamespace(workers=1,max_calls=3,batch=1,chars=10000,price=Decimal(".1"),daily=Decimal(".2"),model="test",base="",key="",max_tokens=1000,timeout=1,interval=0,rates=(Decimal("1"),Decimal("2")))
        return db,args
    def response(self,rows,usage):
        return BatchResult([dict(id=r["id"],translation="望月",summary="望月",emotions=[],themes=[],scenes=[],imagery=[],modern_examples=[],quotes=["望明月"]) for r in rows],usage)
    def test_settlement(self):
        db,args=self.setup_data()
        def fake(base,model,key,rows,max_tokens,timeout):
            return self.response(rows,{"prompt_tokens":1000,"completion_tokens":500})
        self.assertEqual(run(db,args,fake),(3,3))
        self.assertEqual(sum(Decimal(r[0]) for r in db.execute("SELECT cost FROM request_ledger")),Decimal(".006"))
    def test_missing_usage_halts(self):
        db,args=self.setup_data()
        def fake(base,model,key,rows,max_tokens,timeout):
            return self.response(rows,None)
        self.assertEqual(run(db,args,fake),(1,1))
        self.assertEqual(len(pending(db,10)),2)
        self.assertEqual(db.execute("SELECT settlement FROM request_billing").fetchone()[0],"unknown_reserved")

if __name__=="__main__": unittest.main()
