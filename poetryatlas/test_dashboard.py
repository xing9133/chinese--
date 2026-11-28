import threading
import unittest
import os
from unittest.mock import patch
from poetryatlas.dashboard import configuration, Builder, page
from poetryatlas.storage import connect, import_poems
from poetryatlas.runner import run
from decimal import Decimal
from types import SimpleNamespace
from tempfile import TemporaryDirectory
from pathlib import Path

class DashboardTests(unittest.TestCase):
    def test_configuration(self):
        form={k:[v] for k,v in dict(batch="50",workers="2",calls="10",price="0.05",daily="2",tokens="8192").items()}
        with patch.dict(os.environ,{"POETRY_API_BASE":"http://localhost:11434/v1","POETRY_API_MODEL":"test","POETRY_API_KEY":"secret"}):
            self.assertEqual(configuration(form).daily,Decimal("2"))
            form["daily"]=["NaN"]
            with self.assertRaises(ValueError): configuration(form)
    def test_dashboard_counts(self):
        with TemporaryDirectory() as d:
            b=Builder(str(Path(d)/"data.db"))
            self.assertEqual(b.snapshot()[:4],(0,0,Decimal(0),Decimal(0)))
            markup=page(b)
            self.assertIn(b.token,markup)
            self.assertIn("开始 / 恢复",markup)
    def test_stop_before_request(self):
        db=connect(":memory:")
        self.addCleanup(db.close)
        import_poems(db,[dict(dynasty="唐",author="李白",title="静夜思",content="举头望明月")])
        stop=threading.Event(); stop.set()
        args=SimpleNamespace(workers=1,max_calls=1)
        def unexpected(*args): self.fail("API should not be called")
        self.assertEqual(run(db,args,unexpected,stop=stop),(0,0))

if __name__=="__main__": unittest.main()
