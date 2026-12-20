# Feature checklist

Stable IDs follow the original inventory in order. Related requests stay separate for traceability. H denotes hardware-dependent work. Check a box only after implementation and verification.

## Scanner and device management

- [ ] 001 Discover scanners
- [ ] 002 Select scanner
- [ ] 003 Live connection indicator
- [ ] 004 Online, offline and busy status
- [ ] 005 Reconnect after power cycle
- [ ] 006 Automatic busy retry
- [ ] 007 Diagnostics and troubleshooting
- [ ] 008 Wi-Fi and network scanners
- [ ] 009 Remember preferred scanner
- [ ] 010 Show supported capabilities
- [ ] 011 Model and driver details
- [ ] 012 Refresh devices
- [ ] 013 Native scanner settings window
- [ ] 014 Other manufacturers
- [ ] 015 Hardware scan button integration (H)
- [ ] 016 Automatic document feeder selection (H)
- [ ] 017 Automatic duplex (H)
- [ ] 018 Jam and feeder detection (H)
- [ ] 019 Multifeed detection (H)

## Modes and presets

- [ ] 020 Detect document type
- [x] 021 Detect colour
- [ ] 022 Detect paper size
- [ ] 023 Custom named scan profiles
- [ ] 024 Remember per-profile settings
- [ ] 025 Receipt mode
- [ ] 026 ID card mode
- [x] 027 Manual duplex mode
- [x] 028 Book mode
- [ ] 029 Invoice mode
- [ ] 030 Passport mode
- [ ] 031 Business card mode
- [ ] 032 Handwritten notes mode
- [ ] 033 Newspaper and magazine mode
- [ ] 034 Old photo restoration mode
- [ ] 035 High compression mode
- [ ] 036 Archival quality mode
- [ ] 037 Quick low-resolution mode
- [ ] 038 Custom DPI
- [ ] 039 Custom paper dimensions
- [ ] 040 More paper and photo sizes
- [ ] 041 Portrait and landscape
- [ ] 042 One-click favourites
- [ ] 043 Import and export profiles
- [ ] 044 High bit depth capture (H)

## Preview and scan area

- [ ] 045 Preview before final scan
- [ ] 046 Fast low-resolution preview
- [ ] 047 Pre-scan area selection
- [x] 048 Document edge detection
- [x] 049 Auto crop
- [x] 050 Detect multiple photos
- [x] 051 Save detected photos separately
- [ ] 052 Zoom in and out
- [ ] 053 Fit to window
- [ ] 054 Actual size
- [ ] 055 Pan enlarged pages
- [ ] 056 Magnifier
- [ ] 057 Crop handles
- [ ] 058 Rulers
- [ ] 059 Alignment grid
- [ ] 060 Exact crop dimensions
- [ ] 061 Independent regions
- [ ] 062 Remember selection
- [x] 063 Before and after preview
- [ ] 064 Full screen preview

## Image enhancement

- [ ] 065 Automatic deskew
- [ ] 066 Automatic rotation
- [ ] 067 Upside-down detection
- [x] 068 Auto brightness
- [x] 069 Auto contrast
- [ ] 070 Auto white background
- [x] 071 Remove grey backgrounds
- [ ] 072 Shadow removal
- [ ] 073 Faded text enhancement
- [x] 074 Sharpen blurry text
- [x] 075 Noise reduction
- [ ] 076 Black border removal
- [x] 077 Blank detection
- [x] 078 Automatic blank removal
- [ ] 079 Show-through reduction
- [x] 080 Adjustable monochrome threshold
- [x] 081 Adaptive threshold
- [x] 082 Text enhancement
- [ ] 083 Punch hole removal
- [x] 084 Dust and speckle removal
- [ ] 085 Staple and edge mark cleanup
- [ ] 086 Remove background colours
- [ ] 087 Perspective correction
- [ ] 088 Book page flattening
- [ ] 089 Spine shadow removal
- [ ] 090 Descreen magazines
- [ ] 091 Moiré reduction
- [x] 092 Colour dropout
- [ ] 093 Selective colour enhancement
- [ ] 094 Adaptive sharpening
- [ ] 095 Clipped edge detection
- [ ] 096 Poor quality warnings
- [x] 097 Duplicate page detection
- [x] 098 Original versus enhanced comparison
- [x] 099 Apply corrections to all pages

## Page management

- [x] 100 Thumbnail sidebar
- [x] 101 Drag to reorder
- [x] 102 Multiple selection
- [x] 103 Select all pages
- [x] 104 Insert at position
- [x] 105 Duplicate pages
- [x] 106 Undo and redo edits
- [x] 107 Recover deleted pages
- [x] 108 Combine PDFs
- [x] 109 Import images
- [x] 110 Import PDFs
- [ ] 111 Append to existing PDF
- [ ] 112 Split PDF at selected pages
- [x] 113 Extract selected pages
- [x] 114 Save selection only
- [ ] 115 Move between documents
- [x] 116 Reverse order
- [x] 117 Rotate multiple pages
- [x] 118 Crop multiple pages
- [x] 119 Remove blank pages in bulk
- [x] 120 Odd and even sorting
- [x] 121 Interleave fronts and backs
- [x] 122 Reverse backs automatically
- [x] 123 Insert blank pages
- [ ] 124 Page numbering
- [x] 125 Page range selection
- [ ] 126 Multiple open documents
- [ ] 127 Side-by-side comparison
- [x] 128 Split book spreads
- [ ] 129 Document tabs

## Batch scanning

- [ ] 130 Change sheet popup
- [ ] 131 Audible completion
- [ ] 132 Automatic countdown
- [ ] 133 Adjustable delay
- [ ] 134 Hands-free repeat scans
- [ ] 135 Stop at requested count
- [ ] 136 Save automatically at completion
- [ ] 137 Pause and resume batch
- [ ] 138 Hardware progress percentage (H)
- [ ] 139 Estimated remaining time
- [ ] 140 Scan queue
- [ ] 141 Batch process existing documents
- [ ] 142 Split every N pages
- [ ] 143 Blank separators
- [ ] 144 Barcode separators
- [ ] 145 QR separators
- [ ] 146 Barcode filenames
- [ ] 147 Watched folders
- [ ] 148 Command-line automation
- [ ] 149 Shortcuts integration
- [ ] 150 AppleScript
- [ ] 151 Scheduled processing
- [ ] 152 Launch app after saving

## OCR

- [ ] 153 Language selector
- [ ] 154 Simultaneous languages
- [ ] 155 Show recognised text
- [ ] 156 Copy text
- [ ] 157 Search pages
- [ ] 158 Correct recognition errors
- [ ] 159 TXT export
- [ ] 160 Word export
- [ ] 161 Excel export
- [ ] 162 CSV data export
- [ ] 163 Preserve formatting
- [ ] 164 Table and column detection
- [ ] 165 Heading and paragraph recognition
- [ ] 166 Region OCR
- [ ] 167 Confidence indicators
- [ ] 168 Highlight uncertain words
- [x] 169 OCR existing PDFs
- [x] 170 OCR existing images
- [ ] 171 Handwriting mode
- [ ] 172 Language auto-detection controls
- [ ] 173 Recognise barcodes
- [ ] 174 Recognise QR codes
- [ ] 175 Extract emails
- [ ] 176 Extract phone numbers
- [ ] 177 Extract websites
- [ ] 178 Extract dates and monetary values
- [ ] 179 Translate
- [x] 180 Repeat OCR without rescanning

## PDF

- [ ] 181 Password protection
- [ ] 182 Encryption
- [ ] 183 PDF/A
- [ ] 184 Compression presets
- [ ] 185 File size target
- [ ] 186 Estimated size
- [ ] 187 Email optimisation
- [ ] 188 Print optimisation
- [ ] 189 Edit metadata
- [ ] 190 Title, author and keywords
- [ ] 191 Bookmarks
- [ ] 192 Automatic contents
- [ ] 193 Headers and footers
- [ ] 194 Page numbers
- [ ] 195 Watermarks
- [ ] 196 Timestamps
- [ ] 197 Custom stamps
- [ ] 198 Highlight
- [ ] 199 Annotations
- [ ] 200 Freehand drawing
- [ ] 201 Text boxes
- [ ] 202 Signatures
- [ ] 203 Fill forms
- [ ] 204 Permanent redaction
- [ ] 205 Strip metadata
- [ ] 206 Certificate signing
- [ ] 207 Permission controls
- [ ] 208 Open in Preview after save
- [ ] 209 Direct printing

## Export

- [ ] 210 DOCX
- [ ] 211 TXT
- [ ] 212 RTF
- [ ] 213 XLSX
- [ ] 214 CSV
- [ ] 215 HEIC
- [ ] 216 WebP
- [ ] 217 BMP
- [ ] 218 Multipage TIFF
- [ ] 219 PDF/A
- [ ] 220 HTML
- [ ] 221 Markdown
- [ ] 222 EPUB
- [ ] 223 Raw scanner data (H)
- [ ] 224 Multiple formats at once
- [ ] 225 Output dimensions
- [ ] 226 Change output DPI
- [ ] 227 Lossless PDF compression
- [ ] 228 Save original and enhanced copies
- [x] 229 Copy image to clipboard

## Destinations

- [ ] 230 Email
- [ ] 231 Photocopy mode
- [x] 232 Scan to clipboard
- [ ] 233 macOS Share menu
- [ ] 234 AirDrop
- [ ] 235 Google Drive integration
- [ ] 236 OneDrive integration
- [ ] 237 Dropbox integration
- [ ] 238 iCloud Drive shortcut
- [ ] 239 Network folder shortcuts
- [ ] 240 NAS profiles
- [ ] 241 Multiple destinations
- [ ] 242 Remember destination across launches
- [ ] 243 Favourite folders
- [ ] 244 Recent folders
- [ ] 245 Custom filename templates
- [ ] 246 Automatic sequence numbers
- [ ] 247 Date folders
- [ ] 248 Document-based filenames
- [ ] 249 OCR-based naming
- [ ] 250 Save and open
- [ ] 251 After-save preferences
- [ ] 252 Send to installed apps

## Library

- [ ] 253 Scan history
- [ ] 254 Recent scans
- [ ] 255 Searchable library
- [ ] 256 Document thumbnails
- [ ] 257 Reopen previous documents
- [ ] 258 History by date
- [ ] 259 Categories
- [ ] 260 Tags
- [ ] 261 Favourites
- [ ] 262 Smart folders
- [ ] 263 Full-text search
- [ ] 264 Duplicate files
- [ ] 265 Version history
- [ ] 266 Notes
- [ ] 267 Trash and restore
- [ ] 268 Archive old files
- [ ] 269 Automatic filing rules
- [ ] 270 Storage usage
- [ ] 271 Backup and restore

## Intelligent processing

- [ ] 272 Invoice detection
- [ ] 273 Receipt detection
- [ ] 274 Letter detection
- [ ] 275 Bank statement detection
- [ ] 276 ID detection
- [ ] 277 Supplier names
- [ ] 278 Invoice numbers
- [ ] 279 Invoice dates
- [ ] 280 Due dates
- [ ] 281 Totals and GST
- [ ] 282 Australian ABNs
- [ ] 283 Expense categorisation
- [ ] 284 Receipt spreadsheet export
- [ ] 285 Business cards to Contacts
- [ ] 286 Suggest names
- [ ] 287 Suggest filing locations
- [ ] 288 Summaries
- [ ] 289 Document Q&A
- [ ] 290 Sensitive data detection
- [ ] 291 Suggest redactions
- [ ] 292 Duplicate invoices

## Special originals

- [ ] 293 ID sides on one page
- [ ] 294 Medicare card sides on one page
- [ ] 295 Oversize sections
- [ ] 296 Automatic stitching
- [ ] 297 A3 via A4 sections
- [ ] 298 Long receipts in sections
- [x] 299 Book splitting
- [ ] 300 Curvature correction
- [x] 301 Multiple receipts
- [x] 302 Multiple business cards
- [x] 303 Multiple photos
- [ ] 304 Enlarge small originals
- [ ] 305 Contact sheets
- [ ] 306 Front and back side by side

## Photography

- [ ] 307 Restore faded colours
- [x] 308 White balance
- [x] 309 Colour temperature
- [x] 310 Saturation
- [x] 311 Hue
- [x] 312 Exposure
- [x] 313 Gamma
- [x] 314 Highlights and shadows
- [x] 315 RGB channels
- [ ] 316 Histogram
- [ ] 317 Levels and curves
- [x] 318 Black and white point selection
- [x] 319 Sharpening
- [ ] 320 Red-eye removal
- [ ] 321 Scratch reduction
- [x] 322 Photo restoration filters
- [ ] 323 ICC profiles
- [ ] 324 Colour calibration
- [x] 325 Negative conversion
- [ ] 326 Infrared cleaning (H)
- [ ] 327 Film and slide acquisition (H)
- [ ] 328 Hardware multi-exposure (H)

## Interface

- [ ] 329 Original app icon
- [ ] 330 Labelled toolbar
- [ ] 331 Collapsible sidebar
- [x] 332 Thumbnail navigation
- [ ] 333 Preferences window
- [ ] 334 Advanced settings
- [ ] 335 Simple and advanced modes
- [ ] 336 Shortcut customisation
- [ ] 337 Additional shortcuts
- [x] 338 Context menus
- [ ] 339 Drop file import
- [ ] 340 Quick Look
- [ ] 341 Completion notifications
- [ ] 342 Sounds and alerts
- [ ] 343 Detailed status
- [ ] 344 Live file size
- [ ] 345 Live dimensions
- [ ] 346 Connection troubleshooting screen
- [ ] 347 Help
- [ ] 348 First-run setup
- [ ] 349 Customisable toolbar
- [ ] 350 Menu bar shortcut
- [ ] 351 Dock actions
- [ ] 352 Accessible keyboard navigation
- [ ] 353 Localisation

## Reliability

- [x] 354 Session autosave
- [x] 355 Crash recovery
- [x] 356 Reboot recovery
- [x] 357 Resume interrupted sessions
- [ ] 358 Retry scanner errors
- [ ] 359 USB disconnect recovery
- [ ] 360 Busy troubleshooting
- [ ] 361 Timeout controls
- [ ] 362 Background OCR queue
- [ ] 363 Pause and cancel OCR
- [ ] 364 Low-memory mode
- [ ] 365 Concurrency limits
- [ ] 366 Free space check
- [ ] 367 Abandoned temporary file cleanup
- [ ] 368 Verify saves before original cleanup
- [ ] 369 Protect partial batches
- [ ] 370 Actionable errors
- [ ] 371 Diagnostic logs
- [ ] 372 Version information
- [ ] 373 Software updates
- [ ] 374 Settings backup and restore
- [ ] 375 Privacy settings

