# CHAOTETRIS — เตรียม Q&A (ทุกคนอ่าน) · #38

Criteria: "every member explains and answers questions with understanding" (Presentation & Q&A 10%)
กรรมการถามใครก็ได้ เรื่องโมดูลไหนก็ได้ ไม่ใช่แค่ของตัวเอง
คำตอบด้านล่างเป็นแนวสั้น ๆ ที่ตรงกับโค้ดบน main ให้อธิบายด้วยคำของตัวเอง
ถ้าต้องการรายละเอียดเพิ่ม ดูที่ `docs/INTERFACES.md` และไฟล์ `rtl/`

## ภาพรวม

1. **ทำไมไม่ใช้ MicroBlaze / CPU?**
   เกมทั้งหมดเป็นวงจร Verilog ล้วน: FSM, counter, memory ไม่มี software บนบอร์ด
   laptop ทำหน้าที่แค่ส่งปุ่มจอยและเล่นเสียง logic ของเกมอยู่บน FPGA ทั้งหมด
2. **ต่างจาก Tetris ทั่วไปตรงไหน?**
   - power-up BOMB (ลบ 3×3) และ FREEZE (หยุดตก 5 วิ) ได้ charge ทุก 5 แถว
   - CHAOS (สลับซ้าย/ขวา หรือตกเร็ว 2 เท่า) ถี่ขึ้นตาม level
   - COMBO
   - เล่นด้วยจอยผ่าน UART และเสียงที่บอร์ดสั่งให้ laptop เล่น
3. **มีกี่โมดูล แบ่งอย่างไร?**
   24 โมดูล 5 กลุ่ม:
   - input (button_control, uart_rx, host_input)
   - control / timing (timers, lfsr, piece_bag, chaos, powerup, menu)
   - game core (game_fsm, tetromino, collision, board_memory, line_clear, score_combo)
   - video (vga_sync, vga_renderer) + features (ghost, juice, clear_anim)
   - output (seven_segment, host_status, uart_tx)
4. **มี clock กี่ตัว?**
   ตัวเดียว 100 MHz ทุกอย่างที่ช้ากว่านั้นใช้ "enable pulse" กว้าง 1 clock จาก `timers`:
   - pixel 25 MHz
   - fall ตาม level
   - 1 game-second

   ไม่เอา bit ของ counter ไปทำเป็น clock เพราะจะเกิด clock skew และ timing วิเคราะห์ไม่ได้
5. **reset ทำงานอย่างไร?**
   - synchronous, active-high
   - CPU_RESET = reset ทุกอย่าง รวม high score
   - SW0 = กลับเมนู เก็บ high score ไว้

## Game core

6. **game_fsm มี state อะไรบ้าง?**
   START_MENU, SPAWN, FALL, LOCK, CLEAR, BOMB, GAME_OVER (และ RESET)
   - SPAWN แล้วชนทันที = GAME OVER
   - FALL ชนพื้นตอน tick_fall หรือกด hard drop = LOCK
   - LOCK → CLEAR → SPAWN
7. **ทำไมให้ game_fsm เป็นตัวเดียวที่เขียน board?**
   กันสองโมดูลเขียนพร้อมกัน power-up / line_clear / chaos แค่ "ขอ" (request) แล้ว FSM ตัดสินว่าจะเขียนเมื่อไร
8. **board เก็บอย่างไร?**
   10 × 20 ช่อง ช่องละ 3 bit (0 = ว่าง, 1–7 = ชนิดชิ้นเพื่อใช้เลือกสี) รวม 600 bit ใช้ register ไม่ใช่ BRAM
9. **collision เช็กอย่างไร?**
   - `tetromino` ให้ตำแหน่ง 4 ช่องของชิ้น
   - collision เช็กว่าแต่ละช่องออกนอกขอบหรือทับช่องที่มีบล็อก แล้ว OR ผลกัน
   - FSM ขยับจริงเมื่อไม่ชนเท่านั้น
   - เช็กแบบ registered 3 ขั้นเพื่อให้ timing ผ่าน
10. **หมุนติดกำแพงแล้วเป็นอย่างไร?**
    ใช้ SRS wall kick: ถ้าหมุนแล้วชน จะลองเลื่อนอีก 4 ตำแหน่งตามตาราง SRS (ชิ้น I มีตารางแยก) ถ้าชนหมดทุกตำแหน่งก็ไม่หมุน
11. **line_clear ทำงานอย่างไร?**
    - สแกนจากล่างขึ้นบน แถวเต็ม = AND ของ 10 bit
    - เจอแถวเต็มก็ขอ board_memory shift ทุกแถวด้านบนลง แล้วเช็กแถวเดิมซ้ำ
    - ใช้หลาย clock แต่ทั้งหมดเสร็จไม่ถึง 1 µs
12. **คิดคะแนนอย่างไร?**
    - 100 / 300 / 500 / 800 ต่อ 1–4 แถว บวก 50 × combo
    - level = 1 + lines / 10 (สูงสุด 15)
    - BOMB ได้ 1 คะแนนต่อช่องที่ลบ
    - คะแนนเก็บเป็น BCD 6 หลักเพื่อส่งไป 7-seg และ HUD
13. **สุ่มชิ้นอย่างไร?**
    - LFSR 16 bit (x^16 + x^14 + x^13 + x^11 + 1)
    - หรือ 7-bag (ชิ้นครบ 7 แบบก่อนสุ่มรอบใหม่) เลือกใน SETTINGS
    - LFSR เดินต่อตอนอยู่เมนู ชิ้นแรกจึงไม่ซ้ำทุกครั้ง

## Power-ups และ CHAOS

14. **BOMB ทำงานอย่างไร?**
    - ใช้ 1 charge: ชิ้นกลายเป็นระเบิด 1 ช่องที่บังคับได้
    - ตกถึงพื้นแล้วลบ 3×3 รอบจุดนั้น (ตัดส่วนที่เกินขอบ)
    - จากนั้นสแกนแถวและเกิดชิ้นเดิมใหม่
15. **FREEZE ทำงานอย่างไร?**
    - ใช้ 1 charge: หยุด tick_fall 5 game-second แต่ยังเลื่อน/หมุน/soft drop ได้
    - 2 วิสุดท้ายกระดานกะพริบ ~1.9 ครั้ง/วิ (ต่ำกว่าเกณฑ์ความปลอดภัย 3 ครั้ง/วิ)
16. **ได้ charge อย่างไร?**
    +1 ทุก 5 แถว เก็บได้สูงสุด 5 (LED0–3 แสดงจำนวน)
17. **CHAOS ทำงานอย่างไร?**
    - chaos_controller นับวินาทีเกม: รอ 30 / 25 / 20 วิตาม level 1–4 / 5–9 / 10–15 (HARD 15 / 13 / 10)
    - แล้วใช้บิตสุ่มจาก LFSR เลือก:
      - REVERSE: game_fsm สลับซ้าย/ขวา
      - FAST: timers ตกเร็ว 2 เท่า
    - นาน 5 / 6 / 7 วิ แล้วเริ่มนับรอบใหม่หลัง CHAOS จบ
18. **SW2 ทำอะไร?**
    demo timer: 1 game-second ใช้ 0.25 วิจริง (เร็ว 4 เท่า) เพื่อให้ CHAOS มาเร็วตอน demo
19. **pause ทำงานอย่างไร?**
    SW15 ปิด enable ของ timer ทุกตัว (fall, second, chaos, freeze) clock ไม่หยุด

## Input และ UART

20. **ทำไมต้อง debounce?**
    - ปุ่มกลเด้งหลายครั้งในไม่กี่ ms
    - button_control ใช้ synchronizer 2 flip-flop (กัน metastability) + ต้องนิ่ง 10 ms ถึงนับ
    - กดค้าง ซ้าย/ขวา จะรอ 200 ms แล้วซ้ำทุก 80 ms
21. **จอยต่อกับบอร์ดอย่างไร?**
    - `bridge.py` บน laptop อ่านจอยด้วย pygame แล้วส่ง 1 byte สถานะปุ่มทุก 50 ms ผ่าน USB-UART 115200 8N1
    - uart_rx รับ → host_input แปลงเป็นปุ่ม
    - ไม่มี byte เกิน 250 ms ปล่อยปุ่มทั้งหมด (กันปุ่มค้างถ้าสายหลุด)
    - LED15 = link ติด
22. **เสียงมาจากไหน?**
    - FPGA ส่ง event (lock, clear, bomb, level up, game over, เมนู) และ flags กลับทาง uart_tx (host_status)
    - laptop เล่น SFX / เพลงตามนั้น
    - SFX ทำโดย XbunGam
23. **ถ้า laptop พังวัน demo?**
    เล่นด้วยปุ่มบอร์ดได้ทันที:
    - BTNL / R เลื่อน, BTNU หมุน, BTND soft drop
    - BTNC กดสั้นสลับ BOMB / FREEZE กดค้าง 0.4 วิใช้

## VGA

24. **VGA 640×480 ทำงานอย่างไร?**
    - pixel 25 MHz, 800 × 525 clock ต่อเฟรม (รวม porch / sync) ≈ 59.5 Hz
    - H: 640 visible, 16 front porch, 96 sync, 48 back porch
    - V: 480, 10, 2, 33
    - HS / VS active-low
25. **มี frame buffer ไหม?**
    ไม่มี vga_renderer คำนวณสีสดทุกพิกเซลจาก (x, y) + สถานะเกม ผ่าน pipeline 5 clock และ register สัญญาณ sync ให้ตรงกัน
26. **ตัวหนังสือบนจอวาดอย่างไร?**
    font 5×7 ใน ROM วาดในช่อง 16 px (ขยาย 2 เท่า) และตัวใหญ่ 32 px (4 เท่า) คำนวณช่องตัวอักษรจาก x, y

## Verification และปัญหา

27. **ทดสอบอย่างไร?**
    - 24 testbench ตรวจตัวเอง (`CHECK` → TB_PASS / TB_FAIL) รันด้วย Icarus
    - CI บน GitHub ทุก PR: layout, Verilator lint, simulation, Yosys synth
    - แก้บั๊กต้องเขียน test ที่ล้มก่อน แล้วลองใส่บั๊ก (mutation) ว่า test จับได้
28. **ปัญหาที่ยากที่สุดคืออะไร?**
    - timing ไม่ผ่าน: WNS −3.917 ns, 661 endpoints ทั้งที่ CI เขียว (CI ไม่ตรวจ timing)
    - สาเหตุ: path ปุ่ม → collision → state ยาวเกิน 10 ns
    - แก้: แยก collision เป็น registered 3 ขั้น, เปลี่ยนคูณ y×10 เป็น mux, register fall limit
    - ผลได้ +0.584 ns ตอนนี้ +0.335 ns หลังเพิ่ม HUD และเพิ่ม `check_timing.py` กันพลาดซ้ำ
29. **บั๊กบนบอร์ดที่ simulation ไม่เจอ?**
    - ชิ้นหายตอนชิดกำแพงซ้าย: x เป็น unsigned 4 bit ติดลบแล้วกลายเป็น 15 → แก้เป็น signed 5 bit
    - 7-seg อ่านไม่ออก: ลำดับขา a..g กลับ
    - ภาพ VGA กระตุก: sync เป็น combinational → แก้เป็น register
30. **WNS คืออะไร?**
    Worst Negative Slack: เวลาที่เหลือของ path ที่ช้าที่สุดเทียบกับ clock period 10 ns ต้อง ≥ 0 วงจรถึงจะทำงานถูกที่ 100 MHz

## ใครตอบอะไร (เตรียมเป็นหลัก แต่ทุกคนต้องตอบได้ทุกข้อ)

| คน | เตรียมลึก |
|---|---|
| Korat | input path, UART, bridge, collision, line_clear, board_memory, menu, ghost / burst |
| Nassasi | VGA sync, renderer, HUD |
| Teerawit | game_fsm, timers, lfsr, chaos |
| Pornnapat | powerup_controller, verification |
| Pholawath | score_combo, seven_segment, tetris_top, XDC, เสียง |
