#!/usr/bin/env python3
"""Local SANE flatbed workflow. No daemon or network service of its own."""
import argparse
import io
import json
import os
from pathlib import Path
import queue
import re
import subprocess
import sys
import tempfile
import threading
from datetime import datetime, timezone

from PIL import Image, ImageOps
from pypdf import PdfReader, PdfWriter


def run(args, timeout=180):
    result = subprocess.run(args, capture_output=True, timeout=timeout)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors="replace").strip() or
                           f"{args[0]} exited {result.returncode}")
    return result.stdout


def devices():
    data = run(["scanimage", "--formatted-device-list=%d%n"], 45)
    return [line for line in data.decode().splitlines() if line]


def scan(device, dpi=300):
    if not device:
        raise ValueError("Select a scanner first.")
    raw = run(["scanimage", "--device-name", device, "--resolution", str(dpi),
               "--format=pnm"])
    with Image.open(io.BytesIO(raw)) as image:
        return image.convert("RGB")


def process(image, crop=None, enhance=False, mode="Colour"):
    if crop:
        x, y, right, bottom = crop
        if not (0 <= x < right <= image.width and 0 <= y < bottom <= image.height):
            raise ValueError("Crop is outside this page.")
        image = image.crop(crop)
    if enhance:
        image = ImageOps.autocontrast(image, cutoff=1)
    if mode != "Colour":
        image = ImageOps.grayscale(image)
    if mode == "Black and white":
        image = image.point(lambda v: 255 if v >= 150 else 0)
    return image


def save(pages, destination, language="eng"):
    if not pages:
        raise ValueError("Scan a page first.")
    if language and not re.fullmatch("[a-zA-Z0-9_+]+", language):
        raise ValueError("Supply installed Tesseract language codes.")
    writer = PdfWriter()
    for path, dpi in pages:
        if language:
            data = run(["tesseract", str(path), "stdout", "--dpi", str(dpi),
                        "-l", language, "pdf"])
        else:
            buf = io.BytesIO()
            with Image.open(path) as image:
                image.convert("RGB").save(buf, "PDF", resolution=dpi)
            data = buf.getvalue()
        reader = PdfReader(io.BytesIO(data))
        if len(reader.pages) != 1:
            raise ValueError("Expected one PDF page per scan.")
        writer.add_page(reader.pages[0])
    destination = Path(destination)
    with tempfile.NamedTemporaryFile(dir=destination.parent, delete=False) as tmp:
        stage = Path(tmp.name)
        try:
            writer.write(tmp)
            tmp.flush()
            os.fsync(tmp.fileno())
            if len(PdfReader(str(stage)).pages) != len(pages):
                raise ValueError("PDF verification failed.")
            os.link(stage, destination)  # Atomic publication, never replace.
        finally:
            stage.unlink(missing_ok=True)


def record(folder, destination, count):
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    entry = dict(saved=datetime.now(timezone.utc).isoformat(),
                 file=str(destination), pages=count)
    with (folder / "history.jsonl").open("a", encoding="utf8") as log:
        log.write(json.dumps(entry) + "\n")


def gui(root, workspace):
    from tkinter import ttk, filedialog, messagebox, StringVar, BooleanVar, Canvas
    from PIL import ImageTk

    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home()/".local/state")/"parrisscan"
    root.title("ParrisScan • Linux")
    bar = ttk.Frame(root, padding=8)
    bar.pack(fill="x")
    device = ttk.Combobox(bar, width=36)
    device.pack(side="left")
    status = StringVar(value="Discover scanners or enter a SANE device name.")
    dpi = StringVar(value="300")
    mode = StringVar(value="Colour")
    enhance, history, ocr = BooleanVar(), BooleanVar(), BooleanVar(value=True)
    language = StringVar(value="eng")
    pages = []
    results = queue.Queue()
    busy = False

    def poll():
        nonlocal busy
        try:
            value, error, callback = results.get_nowait()
        except queue.Empty:
            root.after(80, poll)
            return
        busy = False
        if error:
            status.set(str(error))
        else:
            callback(value)

    def task(label, work, done):
        nonlocal busy
        if busy:
            return
        busy = True
        status.set(label)

        def perform():
            try:
                results.put((work(), None, done))
            except Exception as exc:
                results.put((None, exc, done))
        threading.Thread(target=perform, daemon=True).start()
        root.after(80, poll)

    def found(names):
        device["values"] = names
        if names and device.get() not in names:
            device.set(names[0])
        status.set(f"{len(names)} scanner(s) found.")

    def button(parent, title, action):
        ttk.Button(parent, text=title, command=action).pack(side="left", padx=3)

    button(bar, "Discover", lambda: task("Searching…", devices, found))
    ttk.Combobox(bar, textvariable=dpi, values=[150, 200, 300, 600], width=5,
                 state="readonly").pack(side="left")
    ttk.Label(bar, text="dpi").pack(side="left")
    bar2 = ttk.Frame(root, padding=6)
    bar2.pack(fill="x")
    ttk.Combobox(bar2, textvariable=mode, values=["Colour", "Greyscale", "Black and white"],
                 state="readonly").pack(side="left")
    for label, var in [("Enhance", enhance), ("OCR", ocr), ("Keep history", history)]:
        ttk.Checkbutton(bar2, text=label, variable=var).pack(side="left")
    ttk.Entry(bar2, textvariable=language, width=8).pack(side="left")
    canvas = Canvas(root, width=680, height=400, bg="#243040", highlightthickness=0)
    canvas.pack()
    current = None
    origin = None

    def display(image):
        nonlocal current
        current = image
        canvas.delete("all")
        if image is not None:
            thumb = image.copy()
            thumb.thumbnail((680, 400))
            canvas.preview = ImageTk.PhotoImage(thumb)
            canvas.create_image(0, 0, image=canvas.preview, anchor="nw")

    def start(e):
        nonlocal origin
        origin = (e.x, e.y) if not busy and current is not None else None

    def drag(e):
        canvas.delete("box")
        if origin:
            canvas.create_rectangle(*origin, e.x, e.y, outline="cyan", tags="box")

    def finish(e):
        nonlocal origin
        canvas.delete("box")
        if not origin or busy or current is None:
            origin = None
            return
        x, y = origin
        origin = None
        w, h = canvas.preview.width(), canvas.preview.height()
        l, r = sorted([max(0, min(w, v)) for v in (x, e.x)])
        t, b = sorted([max(0, min(h, v)) for v in (y, e.y)])
        if r-l > 5 and b-t > 5:
            display(process(current, (round(l*current.width/w), round(t*current.height/h),
                                      round(r*current.width/w), round(b*current.height/h))))

    canvas.bind("<Button-1>", start)
    canvas.bind("<B1-Motion>", drag)
    canvas.bind("<ButtonRelease-1>", finish)

    def capture():
        if current is not None and not busy:
            if not messagebox.askyesno("Replace preview?", "Discard the unadded page?"):
                return
        name, resolution, colour, adjust = device.get(), int(dpi.get()), mode.get(), enhance.get()

        def done(image):
            display(image)
            canvas.dpi = resolution
            status.set("Drag to crop, then add the page to the PDF.")
        task("Scanning…", lambda: process(scan(name, resolution), None, adjust, colour), done)

    def add():
        if not busy and current is not None:
            path = workspace / f"{len(pages)}.png"
            current.save(path, dpi=(canvas.dpi, canvas.dpi))
            pages.append((path, canvas.dpi))
            display(None)
            status.set(f"{len(pages)} pages ready. Replace the sheet or save.")

    def export():
        if busy:
            return
        if not pages or current is not None:
            status.set("Add your preview before saving.")
            return
        target = filedialog.asksaveasfilename(defaultextension=".pdf", confirmoverwrite=False)
        if not target:
            return
        lang = language.get() if ocr.get() else None
        if lang == "":
            status.set("Enter an OCR language code.")
            return

        def done(_):
            status.set(f"Saved {len(pages)} pages to {target}")
            if history.get():
                try:
                    record(state, target, len(pages))
                except OSError:
                    status.set("PDF saved. History unavailable.")
            for path, _ in pages:
                path.unlink(missing_ok=True)
            pages.clear()
        task("Generating PDF…", lambda: save(pages, target, lang), done)

    def show_history():
        path = state/"history.jsonl"
        entries = path.read_text().splitlines()[-10:] if path.exists() else []
        messagebox.showinfo("Recent PDFs", "\n".join(json.loads(x)["file"] for x in entries)
                            or "No saved history.")

    def close():
        if busy:
            status.set("Wait for the current operation to finish.")
        elif not (pages or current is not None) or messagebox.askyesno("Quit", "Discard unsaved pages?"):
            root.destroy()

    root.protocol("WM_DELETE_WINDOW", close)
    buttons = ttk.Frame(root, padding=6)
    buttons.pack()
    for label, command in [("Scan", capture), ("Add page", add), ("Save PDF", export),
                           ("Recent PDFs", show_history)]:
        button(buttons, label, command)
    ttk.Label(root, textvariable=status, wraplength=650).pack()
    root.mainloop()


if __name__ == "__main__":
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["devices", "gui"], default="gui", nargs="?")
    if parser.parse_args().action == "devices":
        print(json.dumps(devices()))
    else:
        import tkinter
        with tempfile.TemporaryDirectory(prefix="parrisscan-") as temp:
            gui(tkinter.Tk(), Path(temp))
