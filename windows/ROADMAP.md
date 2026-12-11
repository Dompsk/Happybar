# Happybar for Windows — แผนพัฒนาต่อไป (Roadmap)

> เอกสารนี้คือแผนพัฒนาฝั่ง Windows แบบละเอียดต่อจากสถานะปัจจุบันใน [STATUS.md](STATUS.md)
> และคู่มือ build ใน [README.md](README.md) — อัปเดตทุกครั้งที่จบแต่ละเฟส
> (เพิ่มผลทดสอบลง STATUS.md ทุกครั้งด้วย ไม่ใช่แก้แผนอย่างเดียว)

## เป้าหมายรวม

แอป Happybar ฝั่ง Windows ที่ใช้งานได้จริงและติดตั้งได้บนเครื่องทุกแบบ:

- Windows 10 (build 19041+) และ Windows 11 ทุกเวอร์ชันย่อยที่ยัง supported
- สถาปัตยกรรม x64 และ ARM64
- จอเดียวและหลายจอ, DPI ผสม (100–200%), taskbar ทุกขอบ (ล่าง/บน/ซ้าย/ขวา) รวมถึงแบบ auto-hide
- ธีมมืด/สว่างและสี accent ของผู้ใช้, ภาษาไทย/อังกฤษตามเครื่อง
- ผู้ใช้ทั่วไปติดตั้งและอัปเดตเองได้โดยไม่ต้อง build เอง

## สถานะปัจจุบัน (baseline)

| ส่วน | สถานะ |
|---|---|
| ดีไซน์ Sparkle Toolbar (ดาวขาวดำเหนือ taskbar → แถวเครื่องมือแนวนอน → ส่วนเด้งขึ้นเหนือแถว) | เขียนโค้ดแล้ว รอ compile บน Windows |
| Tray icon, เปิดตอน login, ธีมตาม taskbar, Mini Player (WebView2), Share, ดาวน์โหลดอัปเดต | เขียนโค้ดแล้ว รอทดสอบบนเครื่องจริง |
| Services: Media (SMTC), Downloads/Captures watcher (ตรวจจับโฟลเดอร์แคปเอง), Shelf, Clipboard, Hotkeys | จากรุ่น Edge Rail — เคย build/publish x64 และทดสอบบางส่วนบน Windows 11 จริงแล้ว (ดู STATUS.md) |
| ติดตั้งเงียบ + ลงชื่อดิจิทัล, Settings UI ในแอป, Mini Player เต็มรูปแบบ | ยังไม่ทำ |

หลักสถาปัตยกรรมตอนนี้:

```
SparkleHandleWindow ──hover/click/drop──▶ PanelWindow (toolbar + sections)
        │                                       ▲
        └── TrayIconService (Shell_NotifyIcon)  │ Alt+Space / Alt+1–4 (HotkeyService)
Services: MediaService (SMTC) · DownloadsMonitor · CapturesMonitor
          ClipboardMonitor · ShelfService · TaskbarDetector · UpdateService
```

---

## เฟส 0 — Compile pass และทำให้ build ผ่าน (สำคัญสุด)

1. เปิดโปรเจกต์บน Visual Studio 2022 / `dotnet build -c Release -p:Platform=x64` บน Windows 11
2. เก็บ error รอบแรกที่มักเจอ:
   - API ของ `OverlappedPresenter` / `AppWindow.SetPresenter` และ `WindowNative.GetWindowHandle` ต่างตามเวอร์ชัน WindowsAppSDK ที่ pin ไว้
   - XAML resource keys (เช่น `AccentButtonStyle`, ToggleButton checked brushes) และ namespace ของชนิดข้อมูล Windows (`Windows.UI.Color` vs `Microsoft.UI.Colors`)
   - advisory ของ WebView2 (ต้องมี WebView2 Runtime บนเครื่อง)
   - การอ้างไฟล์ Assets ใน `Package.appxmanifest`
3. Publish แบบพกพาด้วย `publish-release.ps1` แล้วเปิด `.exe` จากโฟลเดอร์ publish ให้ติด

**เกณฑ์จบเฟส:** build ผ่าน 0 error, เปิดแอปแล้วเห็นดาวอยู่เหนือ taskbar มุมขวาล่าง และแถวเครื่องมือเด้งขึ้นเมื่อชี้

## เฟส 1 — ตรวจพฤติกรรมบนเครื่องจริง (Behavior verification)

เดินเช็กลิสต์นี้บนเครื่องจริงและบันทึกผลลง STATUS.md ทีละข้อ:

- [ ] Hover ดาว → แถวเครื่องมือโผล่, เลิกชี้ → ยุบเอง (ถ้าไม่ได้ปักหมุด)
- [ ] คลิกไอเทมในแถว → ส่วนนั้นเด้งขึ้นเหนือแถว, คลิกไอเทมเดิมซ้ำ → ยุบเหลือแถว, `Esc` ปิดหมด
- [ ] ปักหมุด (Pin) อยู่รอดแม้เมาส์ออกนอกแผง, ถอดหมุดแล้วกลับมาพับอัตโนมัติ
- [ ] `Alt+Space` สลับเปิด/ปิด, `Alt+1–4` เปิดแท็บตรง, คลิกขวาดาว → เมนู (Launch at login / Quit) ใช้ได้
- [ ] Tray: คลิกซ้ายสลับแผง, คลิกขวาเมนู Toggle/Launch at login/Quit ทำงาน, ไอคอนหายเมื่อออกจากแอป
- [ ] YouTube: ชื่อ/ปก/สถานะ/แถบเวลา/เลื่อนเวลา/ข้ามเพลง ผ่าน SMTC ได้จาก Chrome, Edge, Spotify
- [ ] Files: ค้นหาเจอ, รายการ Downloads/Screenshots/Recordings ถูกต้อง, เปิดไฟล์ได้, ลากออกข้ามแอปได้, ส่งเข้า Shelf ได้
- [ ] Shelf: เพิ่มด้วย picker และลากวาง (ทั้งบนแผงและบนดาว), เปิด/ลบรายการ, เปิดแอปใหม่แล้วยังอยู่
- [ ] Clipboard: บันทึกข้อความใหม่, คลิก copy ซ้ำ, Pause/Resume, Clear, ปิดเปิดแอปแล้วประวัติหาย (by design)
- [ ] Mini Player: เปิดจากปุ่มในแท็บ YouTube แล้ววิดีโอเล่นเต็มหน้าต่างเล็ก, ปิดแล้วกลับโฟกัส
- [ ] Updates: กดแล้วบอกเวอร์ชันล่าสุด/available ถูกต้องตามไฟล์บน GitHub

## เฟส 2 — รองรับทุกเครื่อง (Compatibility hardening)

### 2.1 ตำแหน่ง taskbar และจอภาพ

- [ ] ตรวจจับขอบ taskbar (ล่าง/บน/ซ้าย/ขวา) และ auto-hide ด้วย `SHAppBarMessage` (`TaskbarDetector` มีข้อมูลนี้แล้ว) แล้ววางดาว+แผงชิดขอบนั้น แทนการยึดขอบล่างอย่างเดียว
- [ ] หลายจอ: เลือกจอที่มี taskbar หลัก (หรือจอที่เมาส์อยู่) เป็นค่าเริ่มต้น, ย้ายอัตโนมัติเมื่อถอดจอ, ขนาดและตำแหน่งต้อง clamp อยู่ในพื้นที่ทำงานของจอนั้น
- [ ] DPI ผสมรายจอ: ทุกหน้าต่างคำนวณตำแหน่งด้วย DPI ของตัวเอง (มี `GetDpiForWindow` อยู่แล้ว) และทดสอบที่ 100/125/150/200%
- [ ] Explorer รีสตาร์ท / เปลี่ยนขนาด taskbar / สลับธีมระหว่างรัน: ฟังเหตุการณ์แล้วจัดตำแหน่ง+สีใหม่เอง

### 2.2 ธีมและความคมชัด

- [ ] สีดาว/เส้นปรับตามธีมมืด-สว่างและสี accent อัตโนมัติ (มี `TaskbarDetector` แล้ว) และทดสอบกับวอลเปเปอร์สว่างมาก
- [ ] แผงรองรับธีมมืดของ Windows (ปัจจุบันเป็นธีมสว่างตายตัว) อย่างน้อยสลับตาม `RequestedTheme` ของระบบ
- [ ] โหมด High Contrast: ไม่พึ่งสีอย่างเดียวในการสื่อสถานะ (ปักหมุด/กำลังเล่น)

### 2.3 เวอร์ชัน Windows และสถาปัตยกรรม

- [ ] Windows 10 22H2: ตรวจ WinUI/WebView2 runtime, ไอคอน taskbar แบบชิดซ้าย/กลาง
- [ ] Windows 11 22H2/23H2/24H2: widgets มุมซ้าย, taskbar alignment, acrylic material
- [ ] ARM64: publish `win-arm64`, ทดสอบ WebView2 ARM64 และ `RegisterHotKey`/tray บน Surface/VM ARM

## เฟส 3 — การติดตั้งและการอัปเดต (Distribution)

1. **แยกสายเวอร์ชันให้ชัด:** ปัจจุบันปุ่ม Updates อ่าน `VERSION` ร่วมกับฝั่ง Mac (เลขเวอร์ชันของ Mac จะดูใหม่กว่าเสมอ) — เปลี่ยนเป็นไฟล์ `windows/VERSION-WINDOWS` แยกต่างหาก หรือใช้เลขชุดเดียวกันแต่ asset แยกชื่อให้ชัด แล้วเอกสารตัดสินใจเรื่องนี้ไว้ใน STATUS.md
2. **Release pipeline:** GitHub Actions (windows-latest) build + test + publish อัตโนมัติเมื่อ tag, สร้าง asset `Happybar-Windows-{version}.zip` คู่กับของ Mac ใน Release เดียวกัน (ชื่อไม่ชนกัน)
3. **ติดตั้งทับอัตโนมัติ:** ดาวน์โหลด zip → ตรวจ HEAD/hash → แตกไฟล์ไปโฟลเดอร์พัก → สลับตัวแอปหลังออกจากโปรแกรม (แบบเดียวกับ safe-swap ของ Mac) → เปิดใหม่; ไฟล์ exe ที่ถูกเปิดอยู่ต้องปิดโปรเซสแม่แบบให้สะอาดก่อนสลับ
4. **ตัวติดตั้งสำหรับผู้ใช้ทั่วไป:** ตัดสินใจเลือกระหว่าง MSIX (ลงชื่อด้วยใบรับรองนักพัฒนา, ติดตั้ง/ถอนผ่าน Settings ได้, อัปเดตผ่าน App Installer) กับ portable zip + ลัดเข้าสำหรับผู้ใช้เทคนิค — เป้าหมายคือดับเบิลคลิกแล้วใช้ได้ ไม่ต้องเปิด Visual Studio

## เฟส 4 — ฟีเจอร์ที่ยังขาด (Feature completion)

- [ ] **Mini Player เต็มรูปแบบ:** จำตำแหน่งเวลาเล่นจาก SMTC ให้วิดีโอเริ่มต่อจากเดิม, ตรวจจับ URL ของแท็บที่กำลังเล่น (UI Automation ของ Chrome/Edge) แทนการค้นหาด้วยชื่อเพลง, ปุ่มขนาด S/M/L และปักหมุดเหมือนฝั่ง Mac
- [ ] **_settings UI ในแอป:** หน้าตั้งค่าของตัวเอง (เปิดตอน login, ตำแหน่งดาวมุมซ้าย/ขวา, เลือกโฟลเดอร์แคปเองกรณีตรวจจับอัตโนมัติพลาด, แสดง path โฟลเดอร์ที่ตรวจจับได้, เกี่ยวกับเวอร์ชัน)
- [ ] **ลากย้ายดาวเองตามขอบล่าง** แล้วจำตำแหน่งไว้ (สำหรับคนไม่ชอบมุมขวา)
- [ ] **Thumbnail จริงในหน้า Files** (ปัจจุบันเป็นแถวข้อความ): ใช้ shell thumbnail cache สำหรับภาพแคปและเฟรมแรกของวิดีโอ พร้อม cache แบบจำกัดขนาดเหมือนฝั่ง Mac
- [ ] **Battery ในแถวเครื่องมือ** ด้วย Windows Battery API (เทียบฝั่ง Mac)
- [ ] **Calendar widget** — ประเมินก่อน: Windows Calendar ไม่มี public API ที่ดี เริ่มจาก import ไฟล์ `.ics` ถ้าจะทำ
- [ ] **Single instance:** เปิดแอปซ้ำต้องไม่เกิดดาว/tray ซ้ำ (named mutex) ครั้งที่สองให้สลับแผงของตัวเดิมแทน

## เฟส 5 — คุณภาพและความเสถียร (Quality)

- **Automated tests:** สร้างโปรเจกต์ทดสอบแยกสำหรับ logic บริสุทธิ์ (`CaptureDetection`, `ClipboardHistory`, `ShelfService` แบบ temp dir, เปรียบเทียบเวอร์ชัน, การประกอบ path ของ `CaptureFolderLocator`) รันใน CI ทุก PR ที่แตะ `windows/**`
- **CI:** GitHub Actions `windows-latest` — build + test + (เฉพาะ tag) publish และอัปโหลด asset
- **Logging:** บันทึก log ลง `%LOCALAPPDATA%\Happybar\logs` แบบหมุนไฟล์ + ตัวจับ unhandled exception เขียน log และแจ้งผู้ใช้แบบไม่ค้าง
- **Accessibility:** เก็บ `AutomationProperties` ให้ครบทุกปุ่ม/แถว, ลำดับโฟกัสคีย์บอร์ดในแผง, รองรับ reduced motion ของระบบ (มีอยู่แล้ว) + ตัวสลับในแอป
- **Localization:** ย้ายสตริงทั้งหมดไปไฟล์ `.resw` (en-US เป็นหลัก, th-TH รองรับ) และตรวจรูปแบบวันที่/ขนาดไฟล์ให้ตาม locale ของเครื่อง
- **ประสิทธิภาพ:** watcher ใช้ debounce อยู่แล้ว, เพิ่ม cache thumbnail จำกัดหน่วยความจำ และวัดเวลาเปิดแอปเทียบรุ่นก่อนหน้า

## ตารางทดสอบที่ต้องผ่านก่อนประกาศว่ารองรับ

| มิติ | กรณีที่ต้องทดสอบ |
|---|---|
| OS | Windows 10 22H2, Windows 11 22H2 / 23H2 / 24H2 |
| สถาปัตยกรรม | x64, ARM64 |
| Taskbar | ขอบล่าง (ชิดซ้าย/กลาง), ขอบบน, ขอบซ้าย, ขอบขวา, auto-hide เปิด/ปิด |
| จอภาพ | จอเดียว, 2–3 จอปน DPI (100/150/200%), ถอดจอระหว่างรัน |
| ธีม | มืด/สว่าง, accent color หลายสี, วอลเปเปอร์สว่าง/มืด |
| สื่อ | Chrome, Edge, Firefox, Spotify (SMTC ต่างกัน) |

## ความเสี่ยงและแนวกัน

| ความเสี่ยง | แนวกัน |
|---|---|
| WinUI/WindowsAppSDK เปลี่ยน API ระหว่างเวอร์ชัน | pin เวอร์ชัน SDK, build ผ่าน CI ทุก PR, หลีกเลี่ยง private API ที่ไม่จำเป็น |
| WebView2 Runtime ไม่มีในเครื่อง (โดยเฉพาะ Windows 10 สะอาด) | ตรวจตอนเปิด Mini Player และเสนอติดตั้ง Evergreen bootstrapper หรือฝัง runtime ในตัวติดตั้ง |
| Explorer รีสตาร์ท/เปลี่ยนธีมทำให้ตำแหน่งเพี้ยน | ฟัง broadcast การเปลี่ยนแปลงและจัดตำแหน่งใหม่ทุกครั้ง (เฟส 2) |
| SmartScreen เตือนตัวไม่ลงชื่อ | ลงชื่อ MSIX/ใบรับรองและสะสม reputation, ช่วงแรกแจกแบบ portable พร้อมคำอธิบายใน README |
| โฟลเดอร์แคปถูกย้ายที่โดย Snipping Tool/Game Bar | ตรวจจับใหม่ทุก cycle (ทำแล้ว) + ให้ผู้ใช้เลือกโฟลเดอร์เองใน Settings (เฟส 4) |
