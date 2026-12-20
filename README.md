# ParrisScan

A native Mac scanning app written in SwiftUI and Objective-C. The original version targets a Canon MG3000-series USB flatbed. It uses ImageCaptureCore, Core Image, Vision OCR and Core Graphics.

On macOS Ventura with Xcode Command Line Tools, run `./build.sh` and open `build/ParrisScan.app`. The build is locally signed and uses a separate bundle identifier from Scan to Desktop. It does not install drivers. Install the matching scanner driver before scanning. Avoid using two apps with the same scanner at once.

Choose the format, paper size and resolution. Place a sheet face down, scan and review each page, then save. Searchable PDF uses on-device OCR. Desktop is the default output folder.

See the [numbered feature checklist](CHECKLIST.md). Unchecked items are planned work. Features requiring specialised hardware depend on the scanner and driver.
