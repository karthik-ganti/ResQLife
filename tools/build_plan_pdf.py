"""Render ResQLife_Feasibility_and_Plan.md to a printable PDF.

Usage:  python tools/build_plan_pdf.py
Needs:  pip install markdown   (and Microsoft Edge, which ships with Windows)
"""
import pathlib
import subprocess
import sys

import markdown

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "ResQLife_Feasibility_and_Plan.md"
HTML = ROOT / "tools" / "_plan.html"
PDF = ROOT / "ResQLife_Feasibility_and_Plan.pdf"
EDGE = pathlib.Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe")

CSS = """
@page { size: A4; margin: 16mm 14mm 16mm 14mm; }
body { font-family: 'Segoe UI', Arial, sans-serif; font-size: 10.2pt; color: #1d2430; line-height: 1.45; }
h1 { font-size: 20pt; color: #b3261e; border-bottom: 3px solid #b3261e; padding-bottom: 4px; margin: 0 0 8px; }
h2 { font-size: 14pt; color: #b3261e; margin: 20px 0 6px; border-bottom: 1px solid #e3c4c1; padding-bottom: 2px;
     break-after: avoid; }
h3 { font-size: 11.5pt; color: #333; margin: 14px 0 4px; break-after: avoid; }
p, li { margin: 4px 0; }
table { border-collapse: collapse; width: 100%; margin: 6px 0 10px; font-size: 8.8pt; }
th { background: #b3261e; color: #fff; text-align: left; padding: 4px 6px; }
td { border: 1px solid #d9d9d9; padding: 4px 6px; vertical-align: top; }
tr:nth-child(even) td { background: #faf5f4; }
tr { break-inside: avoid; }
code { font-family: Consolas, monospace; font-size: 8.6pt; background: #f3f3f3; padding: 0 3px; border-radius: 3px; }
pre { background: #f7f7f7; border: 1px solid #ddd; padding: 8px; font-size: 7.6pt; line-height: 1.25;
      break-inside: avoid; overflow: hidden; }
pre code { background: none; padding: 0; font-size: 7.6pt; }
blockquote { margin: 8px 0; padding: 6px 10px; border-left: 4px solid #e0a800; background: #fff8e1; }
hr { border: none; border-top: 1px solid #ddd; margin: 14px 0; }
"""


def main() -> int:
    body = markdown.markdown(SRC.read_text(encoding="utf-8"), extensions=["tables", "fenced_code"])
    HTML.write_text(
        f"<!DOCTYPE html><html><head><meta charset='utf-8'><title>ResQLife Plan</title>"
        f"<style>{CSS}</style></head><body>{body}</body></html>",
        encoding="utf-8",
    )
    result = subprocess.run(
        [str(EDGE), "--headless", "--disable-gpu", "--no-pdf-header-footer",
         f"--print-to-pdf={PDF}", HTML.as_uri()],
        capture_output=True, text=True, timeout=120,
    )
    HTML.unlink(missing_ok=True)
    if not PDF.exists():
        print(result.stderr, file=sys.stderr)
        return 1
    print(f"Wrote {PDF} ({PDF.stat().st_size // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
