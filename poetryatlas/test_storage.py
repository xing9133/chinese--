import unittest
from poetryatlas.storage import connect, import_poems, pending, save, fingerprint

class StorageTests(unittest.TestCase):
    def setUp(self):
        self.db=connect(":memory:")
        self.poem={"dynasty":"唐","author":"李白","title":"静夜思","content":"床前明月光，疑是地上霜。举头望明月，低头思故乡。"}
    def tearDown(self):
        self.db.close()
    def test_resume_and_dedup(self):
        self.assertEqual(import_poems(self.db,[self.poem,self.poem]),1)
        row=pending(self.db,10)[0]
        item={"id":row["id"],"translation":"月夜思乡","summary":"思乡","emotions":["思念"],"themes":["乡愁"],"scenes":["夜晚"],"imagery":["明月"],"modern_examples":["异乡想家"],"quotes":["低头思故乡"]}
        save(self.db,item,row,"test","v1")
        self.assertEqual(pending(self.db,10),[])
        self.assertEqual(fingerprint(self.poem),row["id"])
    def test_invalid_quote(self):
        import_poems(self.db,[self.poem])
        row=pending(self.db,1)[0]
        item={"id":row["id"],"translation":"释义","summary":"摘要","emotions":[],"themes":[],"scenes":[],"imagery":[],"modern_examples":[],"quotes":["不存在的句子"]}
        with self.assertRaises(ValueError):
            save(self.db,item,row,"test","v1")
        self.assertEqual(len(pending(self.db,1)),1)

if __name__=="__main__":
    unittest.main()
