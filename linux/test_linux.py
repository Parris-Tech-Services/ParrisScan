import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image, ImageDraw, ImageFont
from pypdf import PdfReader
import parrisscan as ps


class Backend(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.img = self.root/"a.png"
        Image.new("RGB", (600, 300), "white").save(self.img)
        self.pdf = self.root/"result.pdf"

    def test_pages(self):
        ps.save([(self.img, 300)]*2, self.pdf, None)
        doc = PdfReader(str(self.pdf))
        self.assertEqual(len(doc.pages), 2)
        self.assertEqual(doc.pages[0].mediabox.width, 144)
        self.assertEqual(self.pdf.stat().st_mode & 0o077, 0)
        with self.assertRaises(FileExistsError):
            ps.save([(self.img, 300)], self.pdf, None)
        self.assertEqual(len(PdfReader(str(self.pdf)).pages), 2)
        ps.record(self.root/"state", self.pdf, 2)
        self.assertEqual((self.root/"state").stat().st_mode & 0o777, 0o700)

    def test_device(self):
        with patch.object(ps, "run", return_value=b"pixma:MG3000\nairscan:e0:Example\n"):
            self.assertEqual(ps.devices(), ["pixma:MG3000","airscan:e0:Example"])
        with patch.object(ps, "run", return_value=b"P5\n2 2\n255\n1234"):
            frame = ps.scan("test:0")
            self.assertEqual(ps.process(frame, (0,0,1,2), True, "Greyscale").size,(1,2))
            with self.assertRaises(ValueError):
                ps.process(frame, (1,1,3,3))
        with patch.object(ps,"run", side_effect=RuntimeError("device busy")):
            with self.assertRaises(RuntimeError):
                ps.save([(self.img,300)], self.pdf)
            self.assertFalse(self.pdf.exists())

    @unittest.skipUnless(os.getenv("LINUX_FIXTURES") == "1", "Linux toolchain required")
    def test_real_linux_tools(self):
        self.assertIn("test:0", ps.devices())
        self.assertGreater(ps.scan("test:0", 100).width, 100)
        pages = []
        for label in ["FIRST", "SECOND"]:
            im = Image.new("RGB", (1500, 600), "white")
            ImageDraw.Draw(im).text((100,200), label+" DOCUMENT", fill="black",
                                    font=ImageFont.truetype("DejaVuSans.ttf",100))
            path = self.root/(label+".png")
            im.save(path)
            pages.append((path, 300))
        ps.save(pages,self.pdf)
        reader=PdfReader(str(self.pdf))
        self.assertIn("FIRST",reader.pages[0].extract_text())
        self.assertIn("SECOND",reader.pages[1].extract_text())
        import tkinter
        root=tkinter.Tk()
        root.after(300,root.destroy)
        ps.gui(root,self.root)


if __name__ == "__main__":
    unittest.main()
