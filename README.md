# ParrisScan

A native Mac scanning app written in SwiftUI and Objective-C. The original version targeted a Canon MG3000-series USB flatbed. It uses ImageCaptureCore, Core Image, Vision OCR and Core Graphics.

On macOS Ventura with Xcode Command Line Tools, run `./build.sh` and open `build/ParrisScan.app`. The build is locally signed and uses a separate bundle identifier from Scan to Desktop. It does not install drivers. Install the matching scanner driver before scanning. Avoid using two apps with the same scanner at once.

Choose the format, paper size and resolution. Place a sheet face down, scan and review each page, then save. Searchable PDF uses on-device OCR. Desktop is the default output folder.

See the [numbered feature checklist](CHECKLIST.md). Unchecked items are planned work. Features requiring specialised hardware depend on the scanner and driver.

Run `build/ParrisScan.app/Contents/MacOS/Scan --verify` after building to exercise synthetic pages without opening the scanner. Use one instance at a time. Recovery data including original page images stays in ~/Library/Application Support/ParrisScan/Current until normal exit or document reset. A crash leaves the last autosave for the next launch.

Import converts PDF pages to images. Forms, signatures, links and existing text layers are not preserved. Enable OCR to add a new text layer. Manual duplex expects all fronts followed by all backs. Choose reverse backs if scanned in reverse order. Page commands are in the Pages menu.

Adjust shows a comparison with the original. Enhance can extract rectangles as pages. Review these before using separate-file export. Colour and blank detection sample a 100 × 100 preview and duplicates use coarse luminance. These are heuristics. Inspect faint originals before discarding anything. Use Pages → Undo page change if needed.

Read text runs Vision locally on the current crop or all pages. Language choices also affect PDF recognition. Corrections affect text exports only. Word and HTML contain text without page layout. Fields CSV contains rule-based suggestions for English-language documents. Check every field, especially dates, amounts and identifiers. OCR review and barcode results are transient.

Batch & area lets you request a resolution and millimetre dimensions within the flatbed limits. Driver support varies. Profiles store DPI, paper preset, colour, format, OCR and quality. Custom area overrides the paper setting. The timed mode requires a fixed page count. Choose a delay long enough to safely change pages. Automatic save is off by default. Batch state tests simulate timer setup and stopping without starting the scanner.

Output controls include PDFKit password protection (up to 32 printable ASCII bytes), page marks, bookmarks, splitting and after-save actions. Passwords apply to exported PDFs only. Session files, OCR text and images are not encrypted by this option. Avoid additional JPEG compression preserves the rendered pixels. The capture helper itself receives JPEG data, so this is not raw capture. Custom output width changes image dimensions. Output DPI controls physical size. Output is staged and reread before publication. A failed batch may leave earlier verified files in place.

ImageCaptureCore discovery lists USB and remote devices advertised by macOS. Selection uses the device UUID with a name fallback. Only the chosen device receives a session request. Busy retry is limited to one pre-capture attempt. Reconnection and non-Canon devices still need hardware tests. The synthetic suite tests selection and removal using fake records.

History is opt-in. It keeps paths, file fingerprints, timestamps, sizes and notes in a local JSON catalogue. Search PDF text reads available unlocked documents on demand. Smart collections include Today and Duplicates. Trash, restore and archive apply to records only. Clearing history leaves files alone. Output offers macOS sharing, email composition and AirDrop pickers. Printing presents a dialog for the first output file. Mounted network folders can be saved as favourites. No sharing or printing is performed by tests.

Pages → Combine uses selection order in the document, or all pages if only one is selected. Crop both sides before making an ID sheet. A3 and receipt layouts place non-overlapping sections next to one another without automatic seam alignment. The composite is inserted first and can be saved separately. Zoom shows pixel dimensions and a histogram. Select another page for comparison.

## Local batch processing

Run `build/ParrisScan.app/Contents/MacOS/Scan --job job.json` from Terminal or a Shortcuts Run Shell Script action. It reads files, never starts hardware and prints output paths as JSON. An AppleScript wrapper is included in `tools/RunJob.applescript`. Pass the absolute job and app paths to osascript. Only run jobs you trust.

```json
{
  "sources": ["/absolute/path/input.pdf"],
  "output": "/absolute/path/results",
  "name": "Packet",
  "formats": ["pdf","png"],
  "ocr": true,
  "split": "blank",
  "chunk": 0,
  "originals": true,
  "autoEnhance": true
}
```

Omit split to keep every page. Blank, barcode and QR separators are discarded from output, including any other content on that page. Use dedicated separator sheets. Set split to `barcode` or `qr` with `barcodeNames` true to use sanitised codes in names. Check results before deleting originals. Originals means PNG copies of rendered input pages. Supported formats are pdf, jpeg, png, tiff, multipage-tiff, heic and bmp.

## Intel Mac development build

[Download the 0.3 Intel Mac build](Downloads/ParrisScan-x86_64.zip). Locally signed and unnotarized. macOS may require building from source. Leave any running scan to finish and save before opening this build. Use `./package.sh` after building to verify an extracted copy against synthetic fixtures. The current checklist records implemented code with mixed test coverage. A check is not a certification of real-device or UI behaviour. See the hardware test below.

Preview requests 100 dpi. Select regions, then click Scan final with the original still in place. The scanner acquires the chosen paper area, then applies normalised crops in software. Uncropped images are retained in the local working session. Region mode bypasses timed repeats. The USB MG3060 passed proof testing.

Enhance → Mark up provides freehand marks, drawn signatures, text, highlighting and opaque masks. Apply renders a flattened copy. Original files and undo snapshots still exist. These are visual editing tools, not a certified redaction tool or digital signing workflow.

## Hardware test

Only when the scanner is idle, run `build/ParrisScan.app/Contents/MacOS/Scan --hardware-test MG3000`. This makes three physical scans on the first matching model and removes the temporary test directory after normal completion. The USB MG3060 returned a 827 × 1169 A4 preview, a 1324 × 1872 crop at 200 dpi and 1748 × 2480 A5 at 300 dpi. The two final images exported as a two-page PDF. Driver progress reported percentages. No test scan is in this repository.

New tab keeps a document in the same recovery workspace. Moving between tabs clears page undo history and resets output overrides, including passwords. Split before selected pages creates new tabs. Append to PDF always writes a new unprotected copy and refuses encrypted sources. Save individual tabs before quitting.

## 0.3 checkpoint

Use Estimate size to render an estimate locally. Pause, resume and cancellation during export take effect at page boundaries. Each export stages and verifies files before publishing any. A failure during final moves may leave already published files. Command-line jobs with multiple groups or formats commit each export independently. Recovery prunes abandoned page files only inside the working directory after reading a valid session.

To resume development, use CHECKLIST.md for outstanding items. Build and run the synthetic test suite before packaging. Hardware tests require an idle scanner. The Desktop copy of Scan to Desktop is independent from this repository.

## JoshOS Linux backend

Launch `python3 linux/parrisscan.py` on a Linux desktop or pass `devices` for a JSON array of local and network names reported by SANE. Requires Python 3.9+, Pillow including ImageTk, Tk, pypdf, sane-utils, sane-airscan, Tesseract and language packs (default eng). On Debian use python3-pil, python3-pil.imagetk and python3-tk. If python3-pypdf is unavailable use a virtual environment with system site packages and pypdf >=5,<7. No macOS frameworks are required.

Use Discover, select the device, set colour and dpi, Scan, drag to crop and Add page. Repeat before Save PDF. Choose an unused filename on a local filesystem that supports hard links. OCR processes pages locally. Input pages stay in a private temporary directory until successful save or normal exit. A crash can leave temporary files. Saved PDF permissions are owner-only. Optional history stores paths, timestamps and page counts locally under XDG_STATE_HOME/parrisscan (default ~/.local/state/parrisscan). Delete history.jsonl to clear it. No cloud upload.

Test with `python3 linux/test_linux.py -v`. The Linux workflow supplies the virtual SANE test backend, Tesseract and a virtual display. Canon MG3060 Linux support still needs verification against a real device reported by the pixma or compatible SANE backend. The Mac scan tests do not verify Linux drivers.
