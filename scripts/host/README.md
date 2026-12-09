# scripts/host — โปรแกรม bridge (คีย์บอร์ด/จอย → บอร์ด)

`bridge.py` ทำให้โน้ตบุ๊กเป็น "ตัวแปลงจอย" อ่านปุ่มที่กดบนคีย์บอร์ดหรือจอย แล้วส่ง 2 byte (ปุ่มหลัก + ปุ่ม UP / HARD) ผ่านสาย micro-USB เส้นเดิม (UART 115200) ไปให้ FPGA
และเล่นเสียงของเกม (SFX + เพลง) ตามสถานะที่ FPGA ส่งกลับมาทางสายเดียวกัน (`sound.py`)
**ไม่มี logic ของเกมอยู่ในโปรแกรมนี้** ทุกอย่างตัดสินบน FPGA สเปกเต็มอยู่ที่ [docs/input-controller.md](../../docs/input-controller.md)
เจ้าของ: Korat

## ติดตั้ง (ทำครั้งเดียว, Windows)
1. ติดตั้ง Python 3.10 ขึ้นไปจาก python.org (ติ๊ก "Add python.exe to PATH")
2. เปิด PowerShell หรือ Terminal ที่โฟลเดอร์ repo แล้วพิมพ์:
   ```
   py -m pip install pygame pyserial
   ```

## วิธีรัน
```
py scripts/host/bridge.py              # หาพอร์ตของบอร์ดเอง
py scripts/host/bridge.py --port COM5  # ระบุพอร์ตเอง (ดูเลขใน Device Manager → Ports)
py scripts/host/bridge.py --dry-run    # ไม่ต่อบอร์ด: พิมพ์ byte ที่จะส่งออกมาให้ดู
py scripts/host/bridge.py --list-pad   # ดูเลขปุ่ม/แกนของจอย ไว้แก้ PADMAP
```
- **ทางลัด (#113):** ดับเบิลคลิก `scripts/host/run_bridge.py` (หรือ `py scripts/host/run_bridge.py`) = เปิด bridge พร้อมเพลง ถ้ามีไฟล์
  `normal.mp3` (เพลงตอนเล่นปกติ) และ `chaos.mp3` (เพลงตอน CHAOS) ในโฟลเดอร์ `%USERPROFILE%\Music\CHAOTETRIS_MUSIC`
  (ไม่มีไฟล์ไหน ก็เปิดต่อแบบไม่มีเพลงนั้น) · ใส่ option อื่นต่อท้ายได้ เช่น `py scripts/host/run_bridge.py --port COM5`
  · ถ้า bridge ปิดเพราะ error หน้าต่างจะค้างไว้ให้อ่านข้อความ (กด Enter เพื่อปิด) · ถ้าดับเบิลคลิกแล้วเปิด editor แทน ให้คลิกขวา → Open with → Python
- จะมีหน้าต่างเล็กขึ้นมา บอกพอร์ต สถานะ (Connected / Disconnected / DRY-RUN) ช่อง 8 ช่องที่ติดเมื่อกด (รวม UP และ HARD) และชื่อจอยที่เจอ
- **ถ้าใช้คีย์บอร์ด ต้องคลิกหน้าต่างนี้ก่อน** เพราะคีย์บอร์ดจะทำงานเฉพาะตอนหน้าต่างนี้ถูกเลือกอยู่ ส่วนจอยใช้ได้แม้ไปคลิกหน้าต่างอื่น
- ถ้าเปลี่ยนไปคลิกหน้าต่างอื่น โปรแกรมจะปล่อยทุกปุ่มของคีย์บอร์ดเอง ตัวต่อจะได้ไม่วิ่งค้าง
- ออก: กด **Esc** หรือปิดหน้าต่าง โปรแกรมจะส่ง `0x80 0xC0` (ปล่อยทุกปุ่ม) ก่อนปิดเสมอ
- ถ้าสายหลุด หน้าต่างจะขึ้น Disconnected และลองต่อใหม่ทุก 1 วินาทีเอง ไม่ต้องปิดโปรแกรม

## เสียง (SFX + เพลง)
```
py scripts/host/bridge.py --sfx-dir "C:\Users\ASUS\Downloads" ^
   --music-normal "C:\path\to\normal.mp3" --music-chaos "C:\path\to\chaos.mp3"
py scripts/host/bridge.py --dry-run --sound-demo [option ด้านบน]   # ไม่ต่อบอร์ด: เล่นเกมปลอม ~45 วินาที ไว้ฟังระดับเสียง
py scripts/host/test_sound.py                                      # unit test ไม่ต้องมีบอร์ด/ลำโพง
```
- เสียงทั้งหมดโดย **xbun**
- SFX อยู่ที่ `media/sfx/` (ค่าเริ่มต้น) ชื่อไฟล์: `line_lock`, `tetris_lineclear1`..`4`, `bomb_hissing`, `bomb_explode`, `freeze`, `level_up`, `game_over`, `tetris_pause`, `tetris_select_resume`, `main_menu_hover` (.mp3/.ogg/.wav) ไฟล์ไหนไม่มีก็ข้ามเสียงนั้น
- ตอนโหลด bridge ตัดความเงียบหัว/ท้ายไฟล์ ปรับระดับตามตาราง และ game_over ถูกปรับให้ดังคงที่ทั้งเสียง (ไฟล์เดิมดังขึ้น 8 dB ช่วงท้าย)
- เพลงไม่อยู่ใน repo ให้ใส่ path เอง ถ้าไม่ใส่ก็ไม่มีเพลง
- ความดังหลักตั้งจากเกม: SETTINGS → SFX 0–5 และ MUSIC 0–5 (บอร์ดส่งค่ามาทุก 75 ms) bridge คูณ effect ด้วย SFX/5 และเพลงด้วย MUSIC/5 (0 = เงียบ, ค่าเริ่มต้น 3 = 60%) · เปลี่ยน MUSIC ในเมนู = ได้ยินเพลงปกติ 3 วินาทีที่ระดับใหม่ · หน้าต่าง bridge แสดง `Volume from board: SFX k/5  MUSIC k/5` · บอร์ดรุ่นก่อน #113 ไม่ส่งค่านี้ จะดังเต็ม
- ปรับรวมหน้างาน: `--sfx-volume 0.8` / `--music-volume 0.5` (0..1, คูณซ้อนกับ SFX / MUSIC) ปิดเสียง: `--no-sound`
- หน้าต่าง bridge บรรทัดล่างบอก event ล่าสุดและเวลาจาก byte เข้าถึงสั่งเล่น

| เหตุการณ์ | เสียง | ความดัง (RMS dBFS) | เพลงลดลง |
|---|---|---|---|
| ระเบิดแตก | bomb_explode | −14 | 50% 1 s |
| game over | game_over (ดังคงที่) | −20 | เพลงหยุด |
| clear combo ≥ 4 / 3 | tetris_lineclear4 / 3 | −16 / −18 | 50% / 60% 0.8 s |
| level up (ตามหลัง clear 150 ms) | level_up | −18 | 50% 1.5 s |
| clear combo 2 / 1 | tetris_lineclear2 / 1 | −20 / −21 | — |
| กด FREEZE (หยุดพร้อม FREEZE) | freeze | −22 | 70% ตลอด |
| บังคับระเบิด (วนจนแตก) | bomb_hissing | −24 | 70% ตลอด |
| lock ไม่มีแถวหาย | line_lock | −26 | — |
| SW15 pause / resume | tetris_pause / tetris_select_resume | −22 / −20 | ทุกเสียงหยุดชั่วคราว |
| เลื่อน / ยืนยันตัวเลือกในเมนู (รอชิ้นเมนู) | main_menu_hover / tetris_select_resume | −26 / −20 | — |
| เพลงปกติ / CHAOS | --music-normal / --music-chaos | −28 / −24 | — |

- เพลง: ก่อน CHAOS 3 วินาที เพลงปกติค่อย ๆ เบาจนเงียบ → เพลง CHAOS → วินาทีสุดท้ายของ CHAOS เบาลง → เพลงปกติเล่นต่อจากจุดเดิม ดังขึ้นใน 1 วินาที · pause หยุดทุกเสียงชั่วคราว · game over / เมนู หยุดเพลง
- **ดีเลย์:** ใช้ลำโพง/หูฟังแบบสาย (Bluetooth ช้า 100–200 ms) และตั้ง **Latency Timer ของพอร์ต FTDI เป็น 1 ms**: Device Manager → Ports → USB Serial Port (COMx) → Properties → Port Settings → Advanced → Latency Timer (ค่าเดิม 16 ms ทำให้ byte มาช้าได้ถึง 16 ms)

## ปุ่ม
| Action | คีย์บอร์ด (หลัก) | คีย์บอร์ด (สำรอง) | จอย (Xbox / PlayStation) |
|---|---|---|---|
| เลื่อนซ้าย | ← | A | D-pad ← หรือ stick ซ้ายเอียงซ้าย |
| เลื่อนขวา | → | D | D-pad → หรือ stick ซ้ายเอียงขวา |
| หมุน | ↑ / Enter | W | A (✕) เท่านั้น |
| เลื่อนขึ้นในเมนู (#113) | ↑ | W | D-pad ↑ (ตอนเล่นไม่มีผล) |
| เลือกในเมนู | Enter | Space | A (✕) |
| ตกเร็ว (soft drop) | ↓ | S | D-pad ↓ หรือ stick ซ้ายเอียงลง |
| ทิ้งลงทันที (hard drop, #113) | Space | — | B (○) |
| BOMB | B | Q | X (□) |
| FREEZE | F | E | Y (△) |
| ออก | Esc | — | — |

- คีย์บอร์ดกับจอยใช้พร้อมกันได้ (โปรแกรม OR ให้)
- ในเมนู ↑ / D-pad ↑ / BTNU เลื่อนขึ้น, ↓ / D-pad ↓ / BTND เลื่อนลง, Enter / Space / A / BTNC กดสั้น = เลือก (ตอนเล่น Space = hard drop · B ของจอยไม่เลือกเมนู) (↑ คีย์บอร์ดส่งทั้งหมุนและ UP: ในเมนู UP ชนะ จึงเลื่อนอย่างเดียว)
- ต้องเอียง stick เกินครึ่งจึงนับ (deadzone 0.5)
- อยากเปลี่ยนปุ่ม ให้แก้ตาราง `KEYMAP` / `PADMAP` ด้านบนของ `bridge.py`
- จอยแต่ละยี่ห้อเลขปุ่มไม่เหมือนกัน ให้รัน `--list-pad` กดปุ่มดูเลข แล้วแก้ `PADMAP["buttons"]`

## เช็กว่าใช้ได้
1. `--dry-run`: กด ← ต้องเห็น `send 0x81  LEFT` และกด ← + ↓ ต้องเห็น `0x89`
2. ต่อบอร์ดที่โหลด bitstream แล้ว: หน้าต่างขึ้น Connected และ **LED15 บนบอร์ดติด**
3. ปิดโปรแกรมขณะกดค้าง: LED15 ดับภายใน ¼ วินาที และตัวต่อหยุดเอง (FPGA timeout 250 ms)

## ปัญหาที่พบบ่อย
| อาการ | วิธีแก้ |
|---|---|
| `No board port found - use --port COMx` | เปิด Device Manager → Ports (COM & LPT) ดูเลข COM ของ "USB Serial Port" แล้วใช้ `--port COMx` |
| `Several ports - use --port` | บอร์ดมีหลายพอร์ต ให้ลองทีละพอร์ตด้วย `--port` แล้วดูว่าพอร์ตไหนทำให้ LED15 ติด |
| `cannot open COMx` (Access denied) | มีโปรแกรมอื่นเปิดพอร์ตอยู่ เช่น serial monitor ให้ปิดก่อน (Vivado Hardware Manager ใช้ JTAG จึงไม่ชนกัน) |
| กดคีย์บอร์ดแล้วไม่มีอะไรขึ้น | คลิกหน้าต่าง bridge ก่อน |
| `ModuleNotFoundError: pygame` | `py -m pip install pygame pyserial` |

## วันเดโม
- ติดตั้ง Python, pygame, pyserial บนเครื่องที่จะใช้จริงไว้ล่วงหน้า แล้วซ้อมถอดสายดูสักครั้ง
- ถ้า bridge หรือจอยมีปัญหา ให้เล่นด้วยปุ่มบนบอร์ดต่อได้ทันที (BTNL/R/U/D/C) เพราะปุ่มบอร์ดใช้ได้เสมอ
