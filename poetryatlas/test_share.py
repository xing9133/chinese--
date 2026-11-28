import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from poetryatlas.storage import connect, import_poems, pending
from poetryatlas.share import daily, poem, caption, render_svg
from poetryatlas.vision import seek_image, image_data

class ShareTests(unittest.TestCase):
    def setUp(self):
        self.db=connect(":memory:")
        self.addCleanup(self.db.close)
        import_poems(self.db,[dict(title="静夜思",author="李白",dynasty="唐",content="床前明月光，疑是地上霜。举头望明月，低头思故乡。")])
        self.row=poem(self.db,pending(self.db,1)[0]["id"])
    def test_daily_stable(self):
        self.assertEqual(daily(self.db,"2026-11-28"),daily(self.db,"2026-11-28"))
        self.assertEqual(daily(self.db,"2026-11-28")["title"],"静夜思")
    def test_cards_and_caption(self):
        for theme in ("ink","jade","night","paper"):
            for ratio in ("square","portrait"):
                root=ET.fromstring(render_svg(self.row,"低头思故乡",theme,ratio))
                self.assertEqual(root.attrib["width"],"1080")
                self.assertEqual(root.attrib["height"],"1080" if ratio=="square" else "1440")
        self.assertIn("低头思故乡",caption(self.row,"低头思故乡","想家"))
        with self.assertRaises(ValueError): render_svg(self.row,"不存在的诗句")
        fake=dict(self.row,title="<script>alert(1)</script>")
        root=ET.fromstring(render_svg(fake))
        self.assertFalse(any(e.tag.endswith("script") for e in root.iter()))
    def test_vision_confirmation_and_verification(self):
        def forbidden(*args): self.fail("Unexpected API request")
        self.assertFalse(seek_image(self.db,"missing.png",call=forbidden)["api_called"])
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/"fixture.png"
            # Header-only fixture: tests MIME routing, not image decoding.
            path.write_bytes(b"\x89PNG\r\n\x1a\n"+"fixture".encode())
            self.assertTrue(image_data(path).startswith("data:image/png;base64,"))
            def fake(provider,url,query,limit):
                return [dict(title="静夜思",author="李白",quote="低头思故乡",reason="思乡"),dict(title="静夜思",author="杜甫",quote="低头思故乡")],None
            result=seek_image(self.db,path,execute=True,provider=("test","test","test"),call=fake)
            self.assertEqual(len(result["results"]),1)
            self.assertEqual(len(result["unverified"]),1)

if __name__=="__main__": unittest.main()
