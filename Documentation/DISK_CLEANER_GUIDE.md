# 🧹 DISK CLEANER - User Guide

## 📋 Overview
**DiskCleaner.ps1** adalah tool interaktif untuk membersihkan file sampah dari C drive Anda dengan fitur:
- ✅ Scan otomatis 4 kategori sampah
- ✅ Multi-select items untuk dihapus
- ✅ Dry-run preview sebelum delete
- ✅ Safety rating (Low/Medium/High risk)
- ✅ Logging lengkap setiap action
- ✅ Auto admin elevation

---

## 🚀 Quick Start

### 1. Jalankan Script
```powershell
# Cara 1: Klik kanan pada DiskCleaner.ps1 > Run with PowerShell
# Cara 2: Buka PowerShell dan ketik:
.\DiskCleaner.ps1
```

**Script akan otomatis request admin privileges.**

### 2. Menu Utama
```
[1] Scan All Categories        ← Scan semua 4 kategori
[2] Select Categories to Scan  ← Pilih kategori tertentu
[3] View Scan Results          ← Lihat hasil dan pilih delete
[4] Quick Cleanup              ← Auto-select & delete LOW risk items
[0] Exit
```

---

## 📁 4 Kategori Scan

### 1️⃣ Browser Cache (🟢 LOW RISK)
- Chrome cache & GPU cache
- Firefox cache
- Edge cache
- **Efek**: Browser akan rebuild cache di akses berikutnya
- **Ukuran tipikal**: 500 MB - 2 GB
- **Aman untuk delete**: ✅ YA

### 2️⃣ Windows Temp Files (🟢 LOW RISK)
- C:\Users\[user]\AppData\Local\Temp
- C:\Windows\Temp
- Prefetch files
- CBS Logs
- Crash dumps
- **Efek**: Tidak ada (temp files tidak perlu lagi)
- **Ukuran tipikal**: 1-3 GB
- **Aman untuk delete**: ✅ YA

### 3️⃣ Development Caches (🟢-🟡 MIXED)
- npm cache (🟢 LOW)
- pip cache (🟢 LOW)
- Maven .m2 (🟡 MEDIUM)
- Gradle caches (🟡 MEDIUM)
- dotnet temp (🟢 LOW)
- Composer cache (🟢 LOW)
- Go modules cache (🟡 MEDIUM)
- **Efek**: Dev tools rebuild cache di akses berikutnya
- **Ukuran tipikal**: 2-5 GB
- **Aman untuk delete**: ✅ YA (akan rebuild)

### 4️⃣ Application Caches (🟡-🟡 MEDIUM RISK)
- VS Code cache & extensions (🟡 MEDIUM)
- .bun folder (🟡 MEDIUM)
- .gemini folder (🟡 MEDIUM)
- Canva cache (🟡 MEDIUM)
- Zoom cache (🟡 MEDIUM)
- **Efek**: Apps perlu rebuild pada launch berikutnya
- **Ukuran tipikal**: 5-10 GB
- **Aman untuk delete**: ⚠️ MEDIUM (app akan reinstall)

---

## 🎯 Safety Rating System

```
🟢 LOW RISK
   - Browser cache, temp files, npm/pip
   - Aman dihapus kapan saja
   - App auto rebuild jika diperlukan
   - Tidak ada risiko data loss

🟡 MEDIUM RISK
   - Maven, Gradle, VS Code extensions, .bun
   - Aman dihapus tapi perlu reinstall
   - Bisa memperlambat app saat rebuild
   - Tidak ada risiko data loss
   
🔴 HIGH RISK
   - User documents, code projects, databases
   - TIDAK di-include dalam scan
   - Jangan pernah hapus tanpa backup!
```

---

## 📊 Scan Results Display

Setelah scan, Anda akan lihat tabel:

```
# | Category             | Item                      | Size    | Risk
──┼──────────────────────┼───────────────────────────┼─────────┼──────
1 | Browser Cache        | Chrome Cache              | 845 MB  | 🟢 LOW
2 | Browser Cache        | Firefox Cache             | 212 MB  | 🟢 LOW
3 | Temp Files           | Windows Temp              | 1.2 GB  | 🟢 LOW
4 | Dev Caches           | npm cache                 | 1.5 GB  | 🟢 LOW
5 | Dev Caches           | Maven .m2                 | 480 MB  | 🟡 MED
6 | App Caches           | VS Code extensions        | 1.7 GB  | 🟡 MED
7 | App Caches           | .bun folder               | 2.6 GB  | 🟡 MED
...

TOTAL SELECTED: 0 items / 0 GB
```

---

## 🎮 How to Select Items

### Manual Selection
```
Ketik nomor item yang ingin dihapus, separated by space:
> 1 3 4 7

Ini akan toggle selection untuk items 1, 3, 4, dan 7
```

### Quick Selection
```
[A] Select All Low Risk
    → Select semua items dengan risk 🟢 LOW
    → Paling aman!

[B] Select All
    → Select semua items (termasuk 🟡 MEDIUM)
    → Akan tanya confirmation untuk MEDIUM risk
```

### Clear Selection
```
[C] Clear Selection
    → Unselect semua items
```

---

## 🔍 Preview Mode (Dry-Run)

Sebelum delete untuk real, gunakan preview:

```
[P] Preview (Dry-run)
    → Tampilkan persis apa yang akan dihapus
    → TIDAK ada file yang benar-benar terhapus
    → Konfirmasi dengan "YES" atau "NO"
```

Contoh preview:
```
PREVIEW OF ITEMS TO DELETE:
  ✗ Chrome Cache
    Path: C:\Users\DELL\AppData\Local\Google\Chrome...
    Size: 0.85 GB  |  Risk: 🟢 LOW

  ✗ Firefox Cache
    Path: C:\Users\DELL\AppData\Local\Mozilla...
    Size: 0.21 GB  |  Risk: 🟢 LOW

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
TOTAL: 2 items / 1.06 GB
Status: 🟢 DRY-RUN (No files deleted yet)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Type 'YES' to proceed with actual deletion, or 'NO' to cancel:
```

---

## 🗑️ Delete Mode

Ketika sudah siap delete untuk real:

```
[D] Delete Now
    → Start actual deletion
    → Progress bar untuk setiap item
    → Log setiap action ke file
    → Show before/after disk space
```

Contoh output:
```
[1/7] Deleting: Chrome Cache...
[████████████████████] 100%
  ✓ Deleted: Chrome Cache (0.85 GB)

[2/7] Deleting: Firefox Cache...
[████████████████████] 100%
  ✓ Deleted: Firefox Cache (0.21 GB)

...

DELETION COMPLETED
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✓ Successfully deleted: 7 items
✗ Failed: 0 items

✓ Space freed: 8.5 GB
Previous: 96.5 GB used, 0.5 GB free
Now: 88.0 GB used, 9.0 GB free
```

---

## ⚡ Quick Cleanup Mode

Gunakan untuk cleanup otomatis LOW risk items:

```
Menu [4] Quick Cleanup
    → Auto-scan semua kategori
    → Auto-select semua LOW risk items
    → Delete langsung tanpa preview
    → Tepat untuk orang yang tahu apa yang mereka lakukan
```

---

## 📝 Logging

Semua action di-log ke:
```
C:\Users\[username]\DiskCleaner_Log\cleaner_YYYYMMDD.log
```

Contoh log:
```
[2026-06-14 19:30:00] [INFO] DiskCleaner started
[2026-06-14 19:30:01] [INFO] User selected: Scan All
[2026-06-14 19:30:05] [INFO] Scan completed: 7 items found
[2026-06-14 19:30:15] [INFO] User selected: Preview (Dry-run)
[2026-06-14 19:30:20] [INFO] Starting deletion of 7 items / 8.5 GB
[2026-06-14 19:30:22] [SUCCESS] DELETED: Chrome Cache - 0.85 GB
[2026-06-14 19:30:23] [SUCCESS] DELETED: Firefox Cache - 0.21 GB
[2026-06-14 19:30:35] [INFO] Deletion complete: 7 succeeded, 0 failed
```

---

## 🎯 Recommended Usage for Your System

Berdasarkan scan sebelumnya, rekomendasi untuk C drive Anda yang 99.5% penuh:

### Phase 1: URGENT (Quick wins)
```
Quick Cleanup (Menu [4])
→ Delete semua LOW risk items
→ Expect: 5-8 GB freed
→ Time: 2-3 minutes
```

### Phase 2: AGGRESSIVE (Medium risk)
```
Scan All (Menu [1])
→ Select all items (A > B)
→ Preview first (P)
→ Delete (D)
→ Expect: 10-15 GB freed
→ Time: 5-10 minutes
```

### Phase 3: CAREFUL (Manual)
```
Manual selection (Menu [3])
→ Select only items you're sure about
→ Preview before delete
→ Delete carefully
```

---

## ⚠️ FAQ & Troubleshooting

### Q: Apakah safe untuk delete semua items?
**A**: LOW risk items: ✅ YA, pasti aman. MEDIUM risk items: ⚠️ MEDIUM, aman tapi app perlu rebuild.

### Q: Apakah ini akan delete file penting saya?
**A**: Tidak! Script hanya scan:
- Browser cache
- Temp files
- Development caches
- Application caches

Tidak akan delete user documents, projects, atau data penting.

### Q: Apakah bisa di-cancel setelah delete?
**A**: Tidak bisa di-undo, tapi files dihapus ke Recycle Bin terlebih dahulu (biasanya bisa recover).

### Q: Berapa banyak space yang akan dibebaskan?
**A**: Tergantung sistem Anda, biasanya:
- LOW risk items: 5-10 GB
- Semua items: 10-20 GB

### Q: Apakah perlu restart Windows setelah cleanup?
**A**: Tidak diperlukan, tapi disarankan untuk hasil optimal.

### Q: Apakah script bisa run tanpa admin?
**A**: Tidak, script akan auto-elevate ke admin saat dijalankan.

### Q: Apakah bisa schedule cleanup otomatis?
**A**: Bisa, tapi harus setup Task Scheduler manual (diluar scope guide ini).

---

## 🔧 Advanced: Customize Script

Edit `DiskCleaner.ps1` untuk:

### Tambah path baru untuk scan
Cari function `Scan-AppCaches()` dan tambah:
```powershell
@{ Name = "New App Cache"; Path = "C:\path\to\cache"; Type = "new_app" }
```

### Change safety rating
Edit di function `Get-SafetyRating`:
```powershell
$low = @("item1", "item2", ...)
$medium = @("item3", "item4", ...)
```

### Change log folder
Ubah variable `$LogFolder`:
```powershell
$LogFolder = "C:\My\Custom\Path"
```

---

## 📞 Support

Jika ada issue:
1. Cek log file di `DiskCleaner_Log\`
2. Run script lagi dengan fresh scan
3. Gunakan dry-run untuk verifikasi
4. Hubungi support dengan log file

---

## ✅ Checklist Sebelum Delete

- [ ] Sudah backup penting data
- [ ] Sudah cek dry-run preview
- [ ] Sudah tahu risk level items
- [ ] Sudah confirm disk space yg akan dibebaskan
- [ ] Tidak sedang run aplikasi heavy
- [ ] Bisa restart Windows jika diperlukan

---

**Happy Cleaning!** 🧹

Created: 14 Juni 2026
Version: 1.0
Author: DiskCleaner Tool
