# ติดตั้ง EggBuddy บน iPhone (ฟรี ไม่ต้องมี Mac)

ใช้โปรแกรม **Sideloadly** บนคอม **Windows** ติดตั้งไฟล์ `EggBuddy.ipa` ลง iPhone ด้วย Apple ID ฟรี

> ⚠️ เวอร์ชันทดสอบ: แอปใช้ได้ **7 วัน** แล้วต้องติดตั้งซ้ำ (ข้อมูลในแอปยังอยู่ถ้าติดตั้งทับ)

## ต้องมี
- iPhone (iOS 15.5 ขึ้นไป) + สาย USB
- คอม Windows
- Apple ID (แนะนำใช้ Apple ID สำรอง เพราะต้องพิมพ์ใน Sideloadly)
- ไฟล์ `EggBuddy.ipa` (ขอจากเจ้าของโปรเจกต์)

## ขั้นตอน (ทำครั้งแรกประมาณ 15 นาที)

1. **ลง iTunes และ iCloud เวอร์ชันจากเว็บ Apple** (ไม่ใช่จาก Microsoft Store)
   - iTunes: https://www.apple.com/itunes/ → *Windows* → เลือกเวอร์ชัน 64-bit จากเว็บ
   - iCloud for Windows: https://support.apple.com/en-us/103232
2. **ลง Sideloadly**: https://sideloadly.io → Download for Windows → ติดตั้ง
3. **เสียบ iPhone กับคอม** → ที่ iPhone กด **Trust (เชื่อถือ)** → ใส่รหัสเครื่อง
4. **เปิด Sideloadly**
   - ลากไฟล์ `EggBuddy.ipa` ใส่ช่องรูป IPA ด้านซ้าย
   - ช่อง *Apple account* ใส่ Apple ID
   - ช่อง *iDevice* ต้องเห็นชื่อ iPhone
   - กด **Start** → ใส่รหัส Apple ID → ถ้ามีรหัส 6 หลักเด้งที่ iPhone ให้ใส่ใน Sideloadly
   - รอจนขึ้น **Done**
5. **ที่ iPhone: เชื่อถือผู้พัฒนา**
   Settings → General → **VPN & Device Management** → แตะชื่อ Apple ID ของคุณ → **Trust**
6. **iOS 16 ขึ้นไป: เปิด Developer Mode**
   Settings → Privacy & Security → **Developer Mode** → เปิด → เครื่องจะรีสตาร์ท → กด **Turn On**
7. **เปิดแอป EggBuddy** → **New account** → ตั้งชื่อ/รหัสเอง

ครบ 7 วัน: เปิด Sideloadly แล้วทำข้อ 4 ซ้ำ (ไม่ต้องทำข้อ 5–6 อีก)

## ทดสอบอะไร
ดู [TESTING.md](TESTING.md) ข้อ 4–6 (ใช้ได้เหมือน Android)
- **กล้อง ESP32-CAM:** iPhone ต้องอยู่ Wi-Fi เดียวกับกล้อง ครั้งแรก iOS จะถามสิทธิ์ *Local Network* → กด **Allow**
- **หุ่น ESP32 (Bluetooth):** กด Find my robot → iOS ถามสิทธิ์ Bluetooth → **Allow**
- **Vision:** iOS ถามสิทธิ์กล้อง → **Allow**

## ถ้าติดปัญหา
| อาการ | ลอง |
|---|---|
| Sideloadly ไม่เห็น iPhone | ใช้ iTunes เวอร์ชันจากเว็บ Apple, เปลี่ยนสาย/ช่อง USB, กด Trust ที่ iPhone |
| "Your maximum App ID limit has been reached" | Apple ID ฟรีสร้างได้ 10 แอปต่อสัปดาห์: รอ 7 วัน หรือใช้ Apple ID อื่น |
| เปิดแอปแล้วขึ้น "Untrusted Developer" | ทำข้อ 5 |
| เปิดแอปไม่ได้หลังผ่านไป 7 วัน | ติดตั้งซ้ำด้วย Sideloadly |
| แอปเด้งปิด / มีอะไรแปลก | ถ่ายหน้าจอหรืออัดคลิปส่งเจ้าของโปรเจกต์ — iPhone ยังไม่เคยมีใครลอง คุณคือคนแรก 🙂 |
