# HappyBar — วิธีติดตั้งและใช้งาน (สำหรับผู้ใช้ทั่วไป)

> HappyBar คือแอปเล็ก ๆ บน Mac ที่ "อยู่บน notch" (รอยบากด้านบนจอ) รวม Media Controls, File Shelf, Clipboard History, Recent Downloads และ AirDrop ไว้ที่เดียว
>
> **รองรับ:** macOS 14.0 (Sonoma) ขึ้นไป — ทั้ง Apple Silicon (M1/M2/M3/M4) และ Intel

---

## ✅ ก่อนติดตั้ง — เช็กให้พร้อม

1. **Mac ของคุณเป็น macOS 14 ขึ้นไปหรือไม่?**
   - กด  (Apple) มุมซ้ายบน → **About This Mac** → ดู "macOS"
   - ถ้าเป็น macOS 13 หรือต่ำกว่า → ต้องอัปเดต macOS ก่อน
2. **มี Xcode Command Line Tools หรือไม่?** (จำเป็นสำหรับ build)
   - เปิด **Terminal** (กด `Cmd + Space` พิมพ์ "Terminal" แล้ว Enter)
   - พิมพ์คำสั่งนี้ แล้วกด Enter:
     ```
     xcode-select -p
     ```
   - ถ้าขึ้น path เช่น `/Library/Developer/CommandLineTools` → พร้อมแล้ว ข้ามขั้นตอนถัดไป
   - ถ้าขึ้น "command not found" หรือ error → รัน:
     ```
     xcode-select --install
     ```
     แล้วกด "Install" ในหน้าต่างที่เด้งขึ้น (รอ download ประมาณ 5–10 นาที)

---

## 📥 วิธีติดตั้ง (3 ขั้นตอน)

### ขั้นตอนที่ 1 — ดาวน์โหลดโปรเจค

เปิด **Terminal** แล้วพิมพ์ทีละบรรทัด (กด Enter หลังแต่ละบรรทัด):

```bash
cd ~/Downloads
git clone https://github.com/dompsk/Happybar.git
cd Happybar
```

> 💡 ถ้าไม่มี `git` ให้ติดตั้งก่อน: `brew install git` (ต้องมี Homebrew) หรือดาวน์โหลด zip จาก GitHub แล้วแตกไฟล์

### ขั้นตอนที่ 2 — Build + ติดตั้ง

ใน Terminal (ยังอยู่ในโฟลเดอร์ Happybar) พิมพ์:

```bash
bash Scripts/install.sh
```

สคริปต์จะ:
- Build แอปแบบ Release (ใช้เวลาประมาณ 1–3 นาที)
- ติดตั้งไปที่ `/Applications/Happybar.app` อัตโนมัติ

### ขั้นตอนที่ 3 — เปิดใช้งาน

```bash
open /Applications/Happybar.app
```

หรือเปิดจาก **Finder → Applications → Happybar**

> 🎉 ครั้งแรกที่เปิด อาจมีข้อความ "ไม่สามารถเปิดได้เพราะไม่ได้รับอนุญาตจาก Apple" → ไปที่ **System Settings → Privacy & Security → คลิก "Open Anyway"** แล้วเปิดใหม่

---

## 🎯 วิธีใช้งาน

### การเปิด/ปิด Notch
- **Hover** เมาส์ไปที่ notch (รอยบากด้านบนจอ) → notch จะขยายออก
- **คลิก** ที่ notch ก็ได้
- กด **Pin (📌)** เพื่อตรึง notch ให้เปิดค้างไว้ขณะทำงาน
- กด **Esc** เพื่อปิด

### แท็บต่าง ๆ (กด ⌥ + ตัวเลข)
| ปุ่ม | แท็บ | ทำอะไร |
|------|------|--------|
| `⌥ 1` | YouTube & Media | ควบคุมเพลง/วิดีโอ (Play/Pause, Next/Prev, progress bar) + Audio Visualizer |
| `⌥ 2` | Recent Downloads | ดูไฟล์ดาวน์โหลดล่าสุดพร้อม thumbnail (ลากออกได้) |
| `⌥ 3` | File Shelf | ลากไฟล์มา stash ไว้ แล้วลากออกได้ทุกเมื่อ |
| `⌥ 4` | Clipboard History | ดู 20 snippets ที่คัดลอกล่าสุด คลิกเพื่อคัดลอกใหม่ |
| `⌥ 5` | AirDrop | ลากไฟล์ลง notch เพื่อส่ง AirDrop ทันที |

### คีย์ลัดทั้งหมด
| การกระทำ | คีย์ลัด |
|----------|---------|
| เปิด/ปิด Notch | `⌥ Space` |
| YouTube & Media | `⌥ 1` |
| Recent Downloads | `⌥ 2` |
| File Shelf | `⌥ 3` |
| Clipboard History | `⌥ 4` |
| AirDrop | `⌥ 5` |
| เปิด Settings | `⌘ ,` |
| ปิด Notch | `Esc` |

### ⚙️ Settings (⌘ ,)
- **Launch at Login** — เปิด HappyBar อัตโนมัติเมื่อล็อกอิน
- **Hover/Close timing** — ปรับเวลา hover/close
- **Visualizer theme** — เปลี่ยนธีม Audio Visualizer
- **Menu Bar controls** — แสดง/ซ่อนไอคอนบน Menu Bar

---

## 🔐 ตั้งค่า Permissions (สำคัญ!)

ถ้าคีย์ลัด global (`⌥ Space`, `⌥1–5`) **ไม่ทำงาน** จากแอปอื่น:

1. ไปที่ **System Settings → Privacy & Security → Accessibility**
2. คลิก **+** แล้วเลือก `/Applications/Happybar.app`
3. เปิดสวิตช์ให้ HappyBar
4. รีสตาร์ท HappyBar

> HappyBar ใช้ Accessibility เฉพาะสำหรับ global hotkeys — ไม่ดักข้อมูลส่วนตัว

### 🔏 ลายเซ็นเสถียร (Stable Signature) — สำหรับนักพัฒนา

การ rebuild/install ปกติ (`Scripts/install.sh`) ใช้ลายเซ็น ad-hoc ที่เปลี่ยนทุกครั้ง ทำให้ macOS รีเซ็ตสิทธิ์ Accessibility ทุกครั้ง ถ้าต้องการให้สิทธิ์คงอยู่ระหว่าง rebuild ให้ใช้:

```bash
bash Scripts/sign-local.sh --install
```

สคริปต์จะ build + install + ad-hoc sign ด้วย identifier คงที่ (`com.dompsk.happybar`) ทำให้สิทธิ์ Accessibility คงอยู่ (ต้องอนุญาตครั้งแรกเท่านั้น)

---

## 🗑️ วิธีถอนการติดตั้ง

```bash
killall Happybar 2>/dev/null || true
rm -rf /Applications/Happybar.app
```

หรือลาก Happybar.app จาก Applications ไปถังขยะ

---

## ❓ แก้ปัญหาที่พบบ่อย (Troubleshooting)

| ปัญหา | วิธีแก้ |
|-------|---------|
| "command not found: git" | ติดตั้ง Git: `brew install git` หรือดาวน์โหลดจาก https://git-scm.com |
| "xcode-select: command not found" | รัน `xcode-select --install` แล้วรอติดตั้ง |
| Build ล้มเหลว | ตรวจสอบ macOS ≥ 14 และ Xcode CLT ติดตั้งแล้ว |
| Notch ไม่แสดง | ตรวจสอบว่า Mac มี notch (MacBook Pro 14"/16" หรือ MacBook Air M2+) — ถ้าไม่มี notch อาจไม่แสดง |
| คีย์ลัดไม่ทำงาน | ให้สิทธิ์ Accessibility ตามหัวข้อ 🔐 |
| แอปเปิดไม่ได้ (Gatekeeper) | System Settings → Privacy & Security → Open Anyway |
| YouTube Live Activity ไม่อัปเดต | รีสตาร์ท HappyBar; ตรวจสอบว่า Safari/Chrome กำลังเล่น YouTube |

---

## 📂 โครงสร้างไฟล์ (สำหรับผู้พัฒนา)

```
Happybar/
├── Package.swift          # Swift Package Manager manifest
├── Sources/               # โค้ด Swift/SwiftUI
├── Resources/             # รูป preview.jpg ฯลฯ
├── Scripts/install.sh     # build + install script
└── docs/                  # เอกสารเพิ่มเติม
```

---

## 📞 ติดต่อ / รายงานบั๊ก
- GitHub Issues: https://github.com/dompsk/Happybar/issues
- เพจ Facebook: https://www.facebook.com/profile.php?id=61597016243799

---

_เอกสารนี้สร้างสำหรับผู้ใช้ทั่วไป — ไม่ต้องมีความรู้ programming ก็ติดตั้งได้_ 🙏
path: /Users/dompsk/Project-Exp/Happybar/INSTALLATION.md