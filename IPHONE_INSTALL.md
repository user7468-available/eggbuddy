# ติดตั้ง EggBuddy บน iPhone

ใช้โปรแกรมฟรี **Sideloadly** บนคอม Windows ลงไฟล์ `EggBuddy.ipa` เข้า iPhone ใช้เวลาครั้งแรกประมาณ 15–20 นาที

**ต้องมี:** iPhone (iOS 15.5 ขึ้นไป), สาย USB, คอม Windows, Apple ID และไฟล์ `EggBuddy.ipa`

> แอปทดสอบแบบนี้ใช้ได้ 7 วัน แล้วต้องลงซ้ำ (ข้อมูลในแอปไม่หาย)

## 1. ลงโปรแกรมในคอม (ครั้งเดียว)

1. **iTunes** – โหลดจาก https://www.apple.com/itunes/download/win64 (ใช้ตัวจากเว็บ Apple ไม่ใช่ Microsoft Store)
2. **iCloud for Windows** – https://support.apple.com/en-us/103232 (ไม่ต้องล็อกอิน)
3. **Sideloadly** – https://sideloadly.io → Download for Windows
   ถ้า Windows เตือน "Windows protected your PC" ให้กด **More info → Run anyway**

## 2. ลงแอปเข้า iPhone

1. เสียบ iPhone กับคอม → ปลดล็อก → กด **Trust** แล้วใส่รหัสเครื่อง
2. เปิด Sideloadly → ช่อง **iDevice** ต้องเห็นชื่อ iPhone
3. ลากไฟล์ `EggBuddy.ipa` ใส่ช่องรูป IPA ทางซ้าย
4. ช่อง **Apple account** ใส่อีเมล Apple ID → กด **Start**
5. ใส่รหัส Apple ID (ถ้า iPhone เด้งรหัส 6 หลัก ให้พิมพ์ลงใน Sideloadly)
6. รอจนขึ้น **Done**

## 3. ตั้งค่า iPhone (ครั้งเดียว)

1. **Settings → General → VPN & Device Management** → กดอีเมล Apple ID → **Trust**
2. ถ้ามีเมนู **Settings → Privacy & Security → Developer Mode** ให้เปิด → เครื่องจะรีสตาร์ท → กด **Turn On**

## 4. เปิดแอป

กดไอคอน EggBuddy → **New account** → ตั้งชื่อผู้ใช้และรหัส (6 ตัวขึ้นไป)
แอปจะขอสิทธิ์กล้อง, Bluetooth และเครือข่ายในบ้านตอนใช้ครั้งแรก → กด **Allow**

## สิ่งที่อยากให้ลอง

| ทดสอบ | ทำยังไง | ผลที่ถูก |
|---|---|---|
| **กล้อง iPhone** (ไม่ต้องมีบอร์ด) | แท็บ **Vision** → Start → ยืนห่าง 2–3 ม. ให้เห็นทั้งตัว แล้วลุก-นั่ง 5 ครั้ง / ยิ้ม | ตัวเลขนับขึ้น, ขึ้นว่า Happy |
| **ESP32-CAM** | iPhone ต่อ Wi-Fi เดียวกับกล้อง → แท็บ **Robot → Robot eyes → ✎** ใส่ที่อยู่กล้อง (`http://192.168.x.x:81/stream`) → Save → **Show camera** | เห็นภาพสด + ป้าย LIVE |
| **หุ่น ESP32** | เปิดหุ่น → แท็บ **Robot → Find my robot** → กด EggBuddy → กดค้างลูกศร | หุ่นหมุน, ปล่อยนิ้วแล้วหยุด, แตะหัวหุ่นแล้วแอปขึ้นข้อความ |

เจออะไรแปลก ถ่ายหน้าจอส่งมาได้เลย (iPhone ยังไม่เคยมีใครลองจริง)

## ถ้าติดปัญหา

| อาการ | แก้ |
|---|---|
| Sideloadly ไม่เห็น iPhone | เสียบสายใหม่ / เปลี่ยนช่อง USB / ปลดล็อกแล้วกด Trust |
| error เกี่ยวกับ iTunes | ลบ iTunes แล้วลงใหม่จากลิงก์ด้านบน |
| "maximum App ID limit" | ใช้ Apple ID อื่น หรือรอ 7 วัน |
| เปิดแอปขึ้น "Untrusted Developer" | ทำขั้น 3 ข้อ 1 |
| ครบ 7 วันแล้วเปิดไม่ได้ | ทำขั้น 2 ซ้ำ |
