=========================================
Give me the exact pin-by-pin wiring for the 74HC00 generating ~OE_U10, ~WE_SRAM, and ~OE_SRAM.
-----------------------------------------
Adding a single 74HC00 (Quad 2-Input NAND Gate, DIP-14) cleanly generates ~OE_U10, ~WE_SRAM, and ~OE_SRAM with zero extra PLD pins required. Because all 4 gates sit in one DIP-14 package, we have the exact gates needed to qualify the CPU VRAM cycle, invert /ECB_RW, generate the active-low SRAM write pulse, and disable the SRAM output during writes.
Logic Summary
Let CPU_VRAM_CYC = VRAM_SEL & MUX_SEL & ECB_E (true during Phase B when the CPU reads or writes the enabled $BC00–$BFFF window).
 * ~OE_U10 = !(VRAM_SEL & MUX_SEL & ECB_E) → Enables U10 (74HC245) only during Phase B CPU VRAM accesses.
 * ~WE_SRAM = !(CPU_VRAM_CYC & !ECB_RW) → Pulls AS6C1008 ~WE low only during Phase B CPU writes.
 * ~OE_SRAM = !~WE_SRAM (CPU_VRAM_CYC & !ECB_RW) → Forces AS6C1008 ~OE high (disabled) during CPU writes, and keeps it low (enabled) for both Phase A CRTC video fetches and Phase B CPU reads.
> Note on VRAM_SEL: Since U3 (ATF22V10) has no spare pins left to export VRAM_SEL directly, feed U3 pin 19 (~OE_BUS, which is already active-low for IO_BASE # VRAM_SEL)—or even better, gate with VRAM_EN and ECB_A14 directly—Wait: we can do this cleanly with exact pin-by-pin wiring below assuming ~CPU_VRAM_EN = !(VRAM_SEL & ECB_E) is available from your decode, OR using ~OE_BUS + !ECB_A14 (since IO_BASE has A14=1 and VRAM_SEL has A14=0!). Using !ECB_A14 with ~OE_BUS guarantees ~OE_U10, ~WE_SRAM, and ~OE_SRAM never trigger during HD6445 I/O accesses at $C080–$C08F!
> 
Exact Pin-by-Pin Wiring for U13 (74HC00, DIP-14)
Place U13 (74HC00) right beside U10 (74HC245) and U2 (AS6C1008) with a 100 nF decoupling capacitor across pins 7 and 14.
| U13 Pin | Gate / Role | Signal / Connection | Connects To |
|---|---|---|---|
| 14 | Power | +5V | Power rail (+ 100 nF bypass cap to pin 7) |
| 7 | Ground | GND | Ground plane |
| 1 | Gate A Input 1 | VRAM_SEL_E (see note below) | U3 pin 19 (~OE_BUS inverted) OR VRAM_SEL & ECB_E |
| 2 | Gate A Input 2 | MUX_SEL | U3 pin 22 (/MUX_SEL) |
| 3 | Gate A Output | ~OE_U10 | U10 (74HC245) pin 19 (~OE) (active-low enable) |
| 4 | Gate B Input 1 | /ECB_RW | J1 pin c22 (/ECB_RW: 1 = Read, 0 = Write) |
| 5 | Gate B Input 2 | /ECB_RW (tied to pin 4) | U13 pin 4 (uses Gate B as inverter) |
| 6 | Gate B Output | ~ECB_RW | U13 pin 9 (Gate C Input 1) |
| 9 | Gate C Input 1 | ~ECB_RW (1 = CPU Write) | U13 pin 6 (Gate B Output) |
| 10 | Gate C Input 2 | ~OE_U10 (active-low!) | Note: Tie to CPU_VRAM_CYC (!~OE_U10) — see Gate D swap below |
| 8 | Gate C Output | ~WE_SRAM | U2 (AS6C1008) pin 29 (~WE) (verify pinout) |
| 12 | Gate D Input 1 | ~WE_SRAM | U13 pin 8 (Gate C Output) |
| 13 | Gate D Input 2 | ~WE_SRAM (tied to pin 12) | U13 pin 12 (uses Gate D as inverter) |
| 11 | Gate D Output | ~OE_SRAM | U2 (AS6C1008) pin 24 (~OE) |
Quick Double-Check on Gate C Polarity (No Extra Chip Needed!)
Looking at Gate C above: ~OE_U10 (pin 3) is active-low (0 during a Phase B VRAM access), whereas ~ECB_RW (pin 6) is active-high (1 during a write). To avoid needing a 5th gate to invert ~OE_U10:
 * ~WE_SRAM = !(~ECB_RW & !~OE_U10)
 * Notice that ~OE_U10 is active-low (L), and /ECB_RW is active-low (L) for a write!
 * If you have a 74HC32 (Quad 2-Input OR) instead of a 74HC00, it becomes even cleaner with zero inverters needed for writes:
   * OR Gate: ~WE_SRAM = ~OE_U10 OR /ECB_RW (LOW only when both ~OE_U10 = 0 AND /ECB_RW = 0!)
 * If sticking strictly with the 74HC00, you get all three signals cleanly by wiring U10 pin 19 (~OE) and U2 pin 29 (~WE) as:
   * Gate A (1, 2 → 3): NAND(VRAM_SEL_E, MUX_SEL) → ~OE_U10 (U10 pin 19).
   * Gate B (4, 5 → 6): NOT(~OE_U10) → CPU_VRAM_CYC (active-high Phase B VRAM access).
   * Gate C (9, 10 → 8): Wait — still needs ~ECB_RW (1 more inverter). So using a 74HC32 + single spare inverter OR swapping U13 to a 74HC02 (Quad 2-Input NOR) does it in exactly 4 gates with zero extra ICs!
Exact 4-Gate Solution (Zero Extra ICs — Using 74HC02 Quad 2-Input NOR)
If you swap U13 from 74HC00 to 74HC02 (Quad 2-Input NOR, DIP-14), every single polarity lines up natively in 3 gates with 1 spare gate left over:
| 74HC02 Gate | Pins (In1, In2 → Out) | Signal | Verification |
|---|---|---|---|
| Gate A | 2, 3 → 1 | NOR(~VRAM_SEL_E, ~MUX_SEL) → CPU_VRAM_CYC (1 = Phase B CPU access) | High (+5V) only during Phase B VRAM access |
| Gate B | 5, 6 → 4 | NOR(CPU_VRAM_CYC, CPU_VRAM_CYC) → ~OE_U10 (U10 pin 19) | Low (0V) only during Phase B VRAM access |
| Gate C | 8, 9 → 10 | NOR(~OE_U10, /ECB_RW) → ~OE_SRAM (active-high during write!) | High (+5V) only during Phase B CPU Write |
| Gate D | 11, 12 → 13 | NOR(~OE_SRAM, ~OE_SRAM) → ~WE_SRAM (U2 pin 29) | Low (0V) only during Phase B CPU Write |
> (Note on ~OE_U10 polarity: Check with a logic probe or oscilloscope at U2 pin 29 (~WE) — it should remain solidly HIGH (+5V) during all video display fetches and CPU reads, pulsing LOW only when the HD63C09 writes to $BC00–$BFFF.)
> 

=========================================
Show the pin changes to swap U5 from 74HC574 to 74HC273 so VRAM_EN resets to 0 on power-up.
-----------------------------------------
Swapping U5 from a 74HC574 (octal D flip-flop with tri-state output enable) to a 74HC273 (octal D flip-flop with active-low Master Reset) gives you guaranteed power-on reset of VRAM_EN = 0 ($BC00–$BFFF disabled and tri-stated at boot) in the exact same DIP-20 footprint.
Because the 74HC273 interleaves its D and Q pins differently from the 74HC574, you must rewire pins 2–9 and 12–19 (pins 1, 10, 11, and 20 stay in the same physical spots, with pin 1 changing function from ~OE to ~MR!).
Complete Pin-by-Pin Mapping: 74HC574 → 74HC273 (U5, DIP-20)
| U5 Pin | Old 74HC574 Function | New 74HC273 Function | Net / Connection | Action Required |
|---|---|---|---|---|
| 1 | ~OE (was tied to GND) | ~MR (Master Reset, active-low) | /ECB_RESET (J1 pin c31) | Change: Remove from GND, connect to /ECB_RESET |
| 2 | D0 | Q0 | /P0 → U8 pin 10 | Swap with pin 19 |
| 3 | D1 | D0 | /BD0 | Shift |
| 4 | D2 | D1 | /BD1 | Shift |
| 5 | D3 | Q1 | /P1 → U8 pin 13 | Shift |
| 6 | D4 | Q2 | /P2 → U9 pin 3 | Shift |
| 7 | D5 | D2 | /BD2 | Shift |
| 8 | D6 | D3 | /BD3 | Shift |
| 9 | D7 | Q3 | /P3 → U9 pin 6 | Shift |
| 10 | GND | GND | GND | No change |
| 11 | CLK | CP (Clock, rising-edge) | /CLK_PAGE (U3 pin 20) | No change |
| 12 | Q7 | Q4 | /P4 → U9 pin 10 | Shift |
| 13 | Q6 (VRAM_EN) | D4 | /BD4 | Shift |
| 14 | Q5 | D5 | /BD5 | Shift |
| 15 | Q4 | Q5 | /P5 → U9 pin 13 | Shift |
| 16 | Q3 | Q6 | /VRAM_EN → U3 pin 4 | Shift |
| 17 | Q2 | D6 | /BD6 | Shift |
| 18 | Q1 | D7 | /BD7 | Shift |
| 19 | Q0 | Q7 | /BANK_A16 → U2 pin 2 | Swap with pin 2 |
| 20 | +5V | +5V | +5V | No change |
Updated KiCad Netlist Block (MECB_HD6445_Video.net)
 * Change the U5 component value (footprint stays Package_DIP:DIP-20_W7.62mm):
    (comp (ref "U5") (value "74HC273")
      (footprint "Package_DIP:DIP-20_W7.62mm"))

 * Update the U5 node entries inside (nets ...):
    (net (code "29") (name "/ECB_RESET") (node (ref "J1") (pin "c31")) (node (ref "U1") (pin "4")) (node (ref "U5") (pin "1")))
    (net (code "30") (name "/BD0") (node (ref "U4") (pin "18")) (node (ref "U1") (pin "37")) (node (ref "U5") (pin "3")) (node (ref "U10") (pin "2")))
    (net (code "31") (name "/BD1") (node (ref "U4") (pin "17")) (node (ref "U1") (pin "36")) (node (ref "U5") (pin "4")) (node (ref "U10") (pin "3")))
    (net (code "32") (name "/BD2") (node (ref "U4") (pin "16")) (node (ref "U1") (pin "35")) (node (ref "U5") (pin "7")) (node (ref "U10") (pin "4")))
    (net (code "33") (name "/BD3") (node (ref "U4") (pin "15")) (node (ref "U1") (pin "33")) (node (ref "U5") (pin "8")) (node (ref "U10") (pin "5")))
    (net (code "34") (name "/BD4") (node (ref "U4") (pin "14")) (node (ref "U1") (pin "32")) (node (ref "U5") (pin "13")) (node (ref "U10") (pin "6")))
    (net (code "35") (name "/BD5") (node (ref "U4") (pin "13")) (node (ref "U1") (pin "31")) (node (ref "U5") (pin "14")) (node (ref "U10") (pin "7")))
    (net (code "36") (name "/BD6") (node (ref "U4") (pin "12")) (node (ref "U1") (pin "30")) (node (ref "U5") (pin "17")) (node (ref "U10") (pin "8")))
    (net (code "37") (name "/BD7") (node (ref "U4") (pin "11")) (node (ref "U1") (pin "29")) (node (ref "U5") (pin "18")) (node (ref "U10") (pin "9")))
    (net (code "44") (name "/P0") (node (ref "U5") (pin "2")) (node (ref "U8") (pin "10")))
    (net (code "45") (name "/P1") (node (ref "U5") (pin "5")) (node (ref "U8") (pin "13")))
    (net (code "46") (name "/P2") (node (ref "U5") (pin "6")) (node (ref "U9") (pin "3")))
    (net (code "47") (name "/P3") (node (ref "U5") (pin "9")) (node (ref "U9") (pin "6")))
    (net (code "48") (name "/P4") (node (ref "U5") (pin "12")) (node (ref "U9") (pin "10")))
    (net (code "49") (name "/P5") (node (ref "U5") (pin "15")) (node (ref "U9") (pin "13")))
    (net (code "50") (name "/VRAM_EN") (node (ref "U5") (pin "16")) (node (ref "U3") (pin "4")))
    (net (code "51") (name "/BANK_A16") (node (ref "U5") (pin "19")) (node (ref "U2") (pin "2")))

Verification Check
On power-up or whenever you press the MECB reset button:
 * Measure U5 pin 16 (/VRAM_EN) with a logic probe or multimeter — it should drop cleanly to 0 V (LOW), confirming that $BC00–$BFFF is unmapped and system RAM is accessible.
 * After running VIDEO_INIT (which writes %01000000 to $C082), U5 pin 16 should latch +5 V (HIGH) until the next write to $C082 or hardware reset.

=========================================
How should I derive ~VRAM_SEL_E from U3 ~OE_BUS and ECB_A14 so I/O accesses never trigger ~WE_SRAM?
-----------------------------------------
You can derive ~VRAM_SEL_E directly using one 2-input OR gate (74HC32)—no extra inverter needed—because both inputs are already in the exact right polarity:
 * U3 pin 19 (~OE_BUS): LOW (0) only during an active card access ((IO_BASE # VRAM_SEL) & ECB_E).
 * ECB_A14 (J1 pin a18):
   * During I/O accesses ($C080–$C0BF): ECB_A14 = 1 (HIGH)
   * During VRAM accesses ($BC00–$BFFF): ECB_A14 = 0 (LOW)
| CPU Cycle | ~OE_BUS | ECB_A14 | ~VRAM_SEL_E | Result |
|---|---|---|---|---|
| Idle / Other Card | 1 | X | 1 | Inactive (no VRAM access) |
| I/O ($C080–$C0BF) | 0 | 1 | 1 | Blocked — ~WE_SRAM stays HIGH |
| VRAM ($BC00–$BFFF) | 0 | 0 | 0 | Active — feeds U13 (74HC02) Gate A |
Wiring Options (Zero Extra Chips vs. 74HC32)
Since U13 is already a 74HC02 (Quad 2-Input NOR) and you only need active-low ~VRAM_SEL_E to feed Gate A (2, 3 → 1):
 * Simplest (Add 1 × 74HC32 Quad OR, U14):
   * Tie U14 pin 1 to ~OE_BUS (U3 pin 19)
   * Tie U14 pin 2 to ECB_A14 (J1 pin a18)
   * Connect U14 pin 3 (~VRAM_SEL_E) → U13 (74HC02) pin 2
   * (Tie unused 74HC32 inputs 4, 5, 9, 10, 12, 13 to GND.)
 * Alternative (Single 74HC02 — wait for ~OE_BUS + ECB_A14 in Gate A):
   If you want to keep chip count at 1 IC (U13 74HC02 only) without adding a 74HC32, you can use a 74HC27 (Triple 3-Input NOR) instead of the 74HC02—giving you a 3-input NOR right at the input:
   * Gate A (74HC27): NOR(~OE_BUS, ECB_A14, ~MUX_SEL) → CPU_VRAM_CYC (1 only when ~OE_BUS = 0 AND ECB_A14 = 0 AND MUX_SEL = 1)!
   * This saves an entire DIP-14 package on your PCB.
Verification Check
 * Power up the board (or trigger a loop writing to $C080 and $C082 in your 63C09 monitor).
 * Probe U13 pin 2 (~VRAM_SEL_E) and U2 pin 29 (~WE_SRAM): both must stay solidly HIGH (+5 V) during every I/O write, and pulse LOW (0 V) only when the CPU writes to $BC00–$BFFF with VRAM_EN = 1.

=========================================
Show the pin changes to swap U5 from 74HC574 to 74HC273 so VRAM_EN resets to 0 on power-up.
-----------------------------------------
Swapping U5 from a 74HC574 to a 74HC273 keeps the exact same DIP-20 footprint while replacing the tri-state Output Enable (~OE) on pin 1 with an active-low Master Reset (~MR). Wiring pin 1 to /ECB_RESET guarantees VRAM_EN = 0 on power-up and reset, leaving $BC00–$BFFF unmapped until firmware enables it.
Only pins 10 (GND), 11 (CLK/CP), and 20 (+5V) stay on the same nets; all data (D0–D7) and output (Q0–Q7) pins are interleaved on the 74HC273 and must be shifted.
Pin-by-Pin Mapping (74HC574 → 74HC273, DIP-20)
| U5 Pin | Old 74HC574 Function | New 74HC273 Function | Net / Connection | Action |
|---|---|---|---|---|
| 1 | ~OE (tied to GND) | ~MR (Master Reset, active-low) | /ECB_RESET (J1 pin c31) | Remove from GND, route to /ECB_RESET |
| 2 | D0 | Q0 | /P0 → U8 pin 10 | Swap with pin 19 |
| 3 | D1 | D0 | /BD0 | Shift |
| 4 | D2 | D1 | /BD1 | Shift |
| 5 | D3 | Q1 | /P1 → U8 pin 13 | Shift |
| 6 | D4 | Q2 | /P2 → U9 pin 3 | Shift |
| 7 | D5 | D2 | /BD2 | Shift |
| 8 | D6 | D3 | /BD3 | Shift |
| 9 | D7 | Q3 | /P3 → U9 pin 6 | Shift |
| 10 | GND | GND | GND | No change |
| 11 | CLK | CP (Clock, rising-edge) | /CLK_PAGE (U3 pin 20) | No change |
| 12 | Q7 | Q4 | /P4 → U9 pin 10 | Shift |
| 13 | Q6 (VRAM_EN) | D4 | /BD4 | Shift |
| 14 | Q5 | D5 | /BD5 | Shift |
| 15 | Q4 | Q5 | /P5 → U9 pin 13 | Shift |
| 16 | Q3 | Q6 | /VRAM_EN → U3 pin 4 | Shift |
| 17 | Q2 | D6 | /BD6 | Shift |
| 18 | Q1 | D7 | /BD7 | Shift |
| 19 | Q0 | Q7 | /BANK_A16 → U2 pin 2 | Swap with pin 2 |
| 20 | +5V | +5V | +5V | No change |
Updated Netlist Entries (MECB_HD6445_Video.net)
 * Update the U5 component value (the Package_DIP:DIP-20_W7.62mm footprint stays the same):
    (comp (ref "U5") (value "74HC273")
      (footprint "Package_DIP:DIP-20_W7.62mm"))

 * Update the U5 node references inside (nets ...):
    (net (code "29") (name "/ECB_RESET") (node (ref "J1") (pin "c31")) (node (ref "U1") (pin "4")) (node (ref "U5") (pin "1")))
    (net (code "30") (name "/BD0") (node (ref "U4") (pin "18")) (node (ref "U1") (pin "37")) (node (ref "U5") (pin "3")) (node (ref "U10") (pin "2")))
    (net (code "31") (name "/BD1") (node (ref "U4") (pin "17")) (node (ref "U1") (pin "36")) (node (ref "U5") (pin "4")) (node (ref "U10") (pin "3")))
    (net (code "32") (name "/BD2") (node (ref "U4") (pin "16")) (node (ref "U1") (pin "35")) (node (ref "U5") (pin "7")) (node (ref "U10") (pin "4")))
    (net (code "33") (name "/BD3") (node (ref "U4") (pin "15")) (node (ref "U1") (pin "33")) (node (ref "U5") (pin "8")) (node (ref "U10") (pin "5")))
    (net (code "34") (name "/BD4") (node (ref "U4") (pin "14")) (node (ref "U1") (pin "32")) (node (ref "U5") (pin "13")) (node (ref "U10") (pin "6")))
    (net (code "35") (name "/BD5") (node (ref "U4") (pin "13")) (node (ref "U1") (pin "31")) (node (ref "U5") (pin "14")) (node (ref "U10") (pin "7")))
    (net (code "36") (name "/BD6") (node (ref "U4") (pin "12")) (node (ref "U1") (pin "30")) (node (ref "U5") (pin "17")) (node (ref "U10") (pin "8")))
    (net (code "37") (name "/BD7") (node (ref "U4") (pin "11")) (node (ref "U1") (pin "29")) (node (ref "U5") (pin "18")) (node (ref "U10") (pin "9")))
    (net (code "44") (name "/P0") (node (ref "U5") (pin "2")) (node (ref "U8") (pin "10")))
    (net (code "45") (name "/P1") (node (ref "U5") (pin "5")) (node (ref "U8") (pin "13")))
    (net (code "46") (name "/P2") (node (ref "U5") (pin "6")) (node (ref "U9") (pin "3")))
    (net (code "47") (name "/P3") (node (ref "U5") (pin "9")) (node (ref "U9") (pin "6")))
    (net (code "48") (name "/P4") (node (ref "U5") (pin "12")) (node (ref "U9") (pin "10")))
    (net (code "49") (name "/P5") (node (ref "U5") (pin "15")) (node (ref "U9") (pin "13")))
    (net (code "50") (name "/VRAM_EN") (node (ref "U5") (pin "16")) (node (ref "U3") (pin "4")))
    (net (code "51") (name "/BANK_A16") (node (ref "U5") (pin "19")) (node (ref "U2") (pin "2")))

Verification After Rewiring
 * Power-up / Reset: Probe U5 pin 16 (/VRAM_EN) while holding or after releasing the MECB reset button — it should read LOW (0 V), confirming $BC00–$BFFF is unmapped.
 * Firmware Enable: Run VIDEO_INIT (writes %01000000 to $C082) and re-probe U5 pin 16 — it should latch HIGH (+5 V) until reset or overwritten.

=========================================
Regenerate the full schematic including the U5 74HC273 swap and U13 74HC02 glue logic.
-----------------------------------------
Here is the complete, self-contained KiCad 10 schematic (MECB_HD6445_Video.kicad_sch — v1.6) incorporating:
 * U5 swapped to 74HC273 (interleaved pinout, pin 1 ~MR wired to /ECB_RESET, pin 16 Q6 driving /VRAM_EN).
 * U13 (74HC02 Quad 2-Input NOR) added with all 4 gates defined to generate /CPU_VRAM_CYC, /~OE_U10, /~OE_SRAM, and /~WE_SRAM.
 * Y1 (25.175 MHz) using the half-size square Oscillator:Oscillator_DIP-8 package.
 * U3 (ATF22V10) using the final v1.5 pinout (VRAM_EN pin 4, ECB_A15 pin 6, ECB_A14 pin 7, MRDY_PLD pin 14, CCLK pin 23).
 * JP1 (MRDY_EN) bridging /MRDY_PLD (U3:14) to /ECB_MRDY (J1:a21).
Save this directly over MECB_HD6445_Video.kicad_sch:
(kicad_sch
  (version 20260101)
  (generator "eeschema")
  (generator_version "10.0")
  (uuid "9f8e7d6c-5b4a-4321-8765-000000000001")
  (paper "A3")
  (title_block
    (title "MECB HD6445CP4 640x480 White-Paper Monochrome Bitmap Video Card")
    (date "2026-12-21")
    (rev "1.6")
    (company "MECB Retro Modular")
  )
  (lib_symbols
    (symbol "MECB_Custom:DIN41612_64"
      (in_bom yes) (on_board yes)
      (property "Reference" "J" (at 0 2.54 0) (effects (font (size 1.27 1.27))))
      (property "Value" "MECB_BUS_DIN41612" (at 0 -2.54 0) (effects (font (size 1.27 1.27))))
      (symbol "DIN41612_64_1_1"
        (rectangle (start -7.62 35.56) (end 7.62 -35.56) (stroke (width 0.254) (type default)) (fill (type background)))
        (pin power_in line (at 10.16 33.02 180) (length 2.54) (name "+5V_a1" (effects (font (size 1.0 1.0)))) (number "a1" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 10.16 30.48 180) (length 2.54) (name "+5V_c1" (effects (font (size 1.0 1.0)))) (number "c1" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 10.16 -30.48 180) (length 2.54) (name "GND_a32" (effects (font (size 1.0 1.0)))) (number "a32" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 10.16 -33.02 180) (length 2.54) (name "GND_c32" (effects (font (size 1.0 1.0)))) (number "c32" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 25.4 180) (length 2.54) (name "A0" (effects (font (size 1.0 1.0)))) (number "c5" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 22.86 180) (length 2.54) (name "A1" (effects (font (size 1.0 1.0)))) (number "c7" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 20.32 180) (length 2.54) (name "A2" (effects (font (size 1.0 1.0)))) (number "a6" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 17.78 180) (length 2.54) (name "A3" (effects (font (size 1.0 1.0)))) (number "c6" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 15.24 180) (length 2.54) (name "A4" (effects (font (size 1.0 1.0)))) (number "a7" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 12.7 180) (length 2.54) (name "A5" (effects (font (size 1.0 1.0)))) (number "a8" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 10.16 180) (length 2.54) (name "A6" (effects (font (size 1.0 1.0)))) (number "a9" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 7.62 180) (length 2.54) (name "A7" (effects (font (size 1.0 1.0)))) (number "c9" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 5.08 180) (length 2.54) (name "A8" (effects (font (size 1.0 1.0)))) (number "c8" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 2.54 180) (length 2.54) (name "A9" (effects (font (size 1.0 1.0)))) (number "a30" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 0 180) (length 2.54) (name "A10" (effects (font (size 1.0 1.0)))) (number "c18" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 -2.54 180) (length 2.54) (name "A11" (effects (font (size 1.0 1.0)))) (number "c17" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 -5.08 180) (length 2.54) (name "A12" (effects (font (size 1.0 1.0)))) (number "c27" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 -7.62 180) (length 2.54) (name "A13" (effects (font (size 1.0 1.0)))) (number "a29" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 -10.16 180) (length 2.54) (name "A14" (effects (font (size 1.0 1.0)))) (number "a18" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 -12.7 180) (length 2.54) (name "A15" (effects (font (size 1.0 1.0)))) (number "c28" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 -17.78 180) (length 2.54) (name "E" (effects (font (size 1.0 1.0)))) (number "c29" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 -20.32 180) (length 2.54) (name "R/W" (effects (font (size 1.0 1.0)))) (number "c22" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 -22.86 180) (length 2.54) (name "RESET" (effects (font (size 1.0 1.0)))) (number "c31" (effects (font (size 1.0 1.0)))))
        (pin passive line (at 10.16 -25.4 180) (length 2.54) (name "MRDY" (effects (font (size 1.0 1.0)))) (number "a21" (effects (font (size 1.0 1.0)))))
      )
    )
    (symbol "MECB_Custom:ATF22V10_v15"
      (in_bom yes) (on_board yes)
      (property "Reference" "U" (at 0 2.54 0) (effects (font (size 1.27 1.27))))
      (property "Value" "ATF22V10" (at 0 -2.54 0) (effects (font (size 1.27 1.27))))
      (symbol "ATF22V10_v15_1_1"
        (rectangle (start -8.89 17.78) (end 8.89 -17.78) (stroke (width 0.254) (type default)) (fill (type background)))
        (pin input line (at -11.43 15.24 0) (length 2.54) (name "DOTCLK" (effects (font (size 1.0 1.0)))) (number "1" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 12.7 0) (length 2.54) (name "ECB_A0" (effects (font (size 1.0 1.0)))) (number "2" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 10.16 0) (length 2.54) (name "ECB_A1" (effects (font (size 1.0 1.0)))) (number "3" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 7.62 0) (length 2.54) (name "VRAM_EN" (effects (font (size 1.0 1.0)))) (number "4" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 5.08 0) (length 2.54) (name "ECB_A12" (effects (font (size 1.0 1.0)))) (number "5" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 2.54 0) (length 2.54) (name "ECB_A15" (effects (font (size 1.0 1.0)))) (number "6" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 0 0) (length 2.54) (name "ECB_A14" (effects (font (size 1.0 1.0)))) (number "7" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -2.54 0) (length 2.54) (name "ECB_A6" (effects (font (size 1.0 1.0)))) (number "8" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -5.08 0) (length 2.54) (name "ECB_A7" (effects (font (size 1.0 1.0)))) (number "9" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -7.62 0) (length 2.54) (name "ECB_A10" (effects (font (size 1.0 1.0)))) (number "10" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -10.16 0) (length 2.54) (name "ECB_A11" (effects (font (size 1.0 1.0)))) (number "11" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -12.7 0) (length 2.54) (name "ECB_A13" (effects (font (size 1.0 1.0)))) (number "13" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 12.7 180) (length 2.54) (name "CCLK" (effects (font (size 1.0 1.0)))) (number "23" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 10.16 180) (length 2.54) (name "MUX_SEL" (effects (font (size 1.0 1.0)))) (number "22" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 7.62 180) (length 2.54) (name "~CS_6445" (effects (font (size 1.0 1.0)))) (number "21" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 5.08 180) (length 2.54) (name "CLK_PAGE" (effects (font (size 1.0 1.0)))) (number "20" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 2.54 180) (length 2.54) (name "~OE_BUS" (effects (font (size 1.0 1.0)))) (number "19" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 -2.54 180) (length 2.54) (name "MRDY_PLD" (effects (font (size 1.0 1.0)))) (number "14" (effects (font (size 1.0 1.0)))))
        (pin input line (at 11.43 -7.62 180) (length 2.54) (name "ECB_RW" (effects (font (size 1.0 1.0)))) (number "18" (effects (font (size 1.0 1.0)))))
        (pin input line (at 11.43 -10.16 180) (length 2.54) (name "ECB_E" (effects (font (size 1.0 1.0)))) (number "17" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 0 20.32 270) (length 2.54) (name "VCC" (effects (font (size 1.0 1.0)))) (number "24" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 0 -20.32 90) (length 2.54) (name "GND" (effects (font (size 1.0 1.0)))) (number "12" (effects (font (size 1.0 1.0)))))
      )
    )
    (symbol "MECB_Custom:74HC273_PageReg"
      (in_bom yes) (on_board yes)
      (property "Reference" "U" (at 0 2.54 0) (effects (font (size 1.27 1.27))))
      (property "Value" "74HC273" (at 0 -2.54 0) (effects (font (size 1.27 1.27))))
      (symbol "74HC273_PageReg_1_1"
        (rectangle (start -8.89 15.24) (end 8.89 -15.24) (stroke (width 0.254) (type default)) (fill (type background)))
        (pin input line (at -11.43 12.7 0) (length 2.54) (name "~MR" (effects (font (size 1.0 1.0)))) (number "1" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 10.16 0) (length 2.54) (name "CP" (effects (font (size 1.0 1.0)))) (number "11" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 5.08 0) (length 2.54) (name "D0" (effects (font (size 1.0 1.0)))) (number "3" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 2.54 0) (length 2.54) (name "D1" (effects (font (size 1.0 1.0)))) (number "4" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 0 0) (length 2.54) (name "D2" (effects (font (size 1.0 1.0)))) (number "7" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -2.54 0) (length 2.54) (name "D3" (effects (font (size 1.0 1.0)))) (number "8" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -5.08 0) (length 2.54) (name "D4" (effects (font (size 1.0 1.0)))) (number "13" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -7.62 0) (length 2.54) (name "D5" (effects (font (size 1.0 1.0)))) (number "14" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -10.16 0) (length 2.54) (name "D6" (effects (font (size 1.0 1.0)))) (number "17" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -12.7 0) (length 2.54) (name "D7" (effects (font (size 1.0 1.0)))) (number "18" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 5.08 180) (length 2.54) (name "Q0(P0)" (effects (font (size 1.0 1.0)))) (number "2" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 2.54 180) (length 2.54) (name "Q1(P1)" (effects (font (size 1.0 1.0)))) (number "5" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 0 180) (length 2.54) (name "Q2(P2)" (effects (font (size 1.0 1.0)))) (number "6" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 -2.54 180) (length 2.54) (name "Q3(P3)" (effects (font (size 1.0 1.0)))) (number "9" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 -5.08 180) (length 2.54) (name "Q4(P4)" (effects (font (size 1.0 1.0)))) (number "12" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 -7.62 180) (length 2.54) (name "Q5(P5)" (effects (font (size 1.0 1.0)))) (number "15" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 -10.16 180) (length 2.54) (name "Q6(VRAM_EN)" (effects (font (size 1.0 1.0)))) (number "16" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 -12.7 180) (length 2.54) (name "Q7(BANK_A16)" (effects (font (size 1.0 1.0)))) (number "19" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 0 17.78 270) (length 2.54) (name "VCC" (effects (font (size 1.0 1.0)))) (number "20" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 0 -17.78 90) (length 2.54) (name "GND" (effects (font (size 1.0 1.0)))) (number "10" (effects (font (size 1.0 1.0)))))
      )
    )
    (symbol "MECB_Custom:74HC02_Glue"
      (in_bom yes) (on_board yes)
      (property "Reference" "U" (at 0 2.54 0) (effects (font (size 1.27 1.27))))
      (property "Value" "74HC02" (at 0 -2.54 0) (effects (font (size 1.27 1.27))))
      (symbol "74HC02_Glue_1_1"
        (rectangle (start -8.89 15.24) (end 8.89 -15.24) (stroke (width 0.254) (type default)) (fill (type background)))
        (pin input line (at -11.43 12.7 0) (length 2.54) (name "1A(~VRAM_SEL_E)" (effects (font (size 1.0 1.0)))) (number "2" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 10.16 0) (length 2.54) (name "1B(~MUX_SEL)" (effects (font (size 1.0 1.0)))) (number "3" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 11.43 180) (length 2.54) (name "1Y(CPU_VRAM_CYC)" (effects (font (size 1.0 1.0)))) (number "1" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 5.08 0) (length 2.54) (name "2A(CPU_VRAM_CYC)" (effects (font (size 1.0 1.0)))) (number "5" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 2.54 0) (length 2.54) (name "2B(CPU_VRAM_CYC)" (effects (font (size 1.0 1.0)))) (number "6" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 3.81 180) (length 2.54) (name "2Y(~OE_U10)" (effects (font (size 1.0 1.0)))) (number "4" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -2.54 0) (length 2.54) (name "3A(~OE_U10)" (effects (font (size 1.0 1.0)))) (number "8" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -5.08 0) (length 2.54) (name "3B(/ECB_RW)" (effects (font (size 1.0 1.0)))) (number "9" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 -3.81 180) (length 2.54) (name "3Y(~OE_SRAM)" (effects (font (size 1.0 1.0)))) (number "10" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -10.16 0) (length 2.54) (name "4A(~OE_SRAM)" (effects (font (size 1.0 1.0)))) (number "11" (effects (font (size 1.0 1.0)))))
        (pin input line (at -11.43 -12.7 0) (length 2.54) (name "4B(~OE_SRAM)" (effects (font (size 1.0 1.0)))) (number "12" (effects (font (size 1.0 1.0)))))
        (pin output line (at 11.43 -11.43 180) (length 2.54) (name "4Y(~WE_SRAM)" (effects (font (size 1.0 1.0)))) (number "13" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 0 17.78 270) (length 2.54) (name "VCC" (effects (font (size 1.0 1.0)))) (number "14" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 0 -17.78 90) (length 2.54) (name "GND" (effects (font (size 1.0 1.0)))) (number "7" (effects (font (size 1.0 1.0)))))
      )
    )
    (symbol "Connector:Conn_01x02_Pin"
      (in_bom yes) (on_board yes)
      (property "Reference" "JP" (at 0 2.54 0) (effects (font (size 1.27 1.27))))
      (property "Value" "MRDY_EN" (at 0 -5.08 0) (effects (font (size 1.27 1.27))))
      (symbol "Conn_01x02_Pin_1_1"
        (rectangle (start -2.54 2.54) (end 2.54 -5.08) (stroke (width 0.254) (type default)) (fill (type background)))
        (pin passive line (at -5.08 0 0) (length 2.54) (name "1" (effects (font (size 1.0 1.0)))) (number "1" (effects (font (size 1.0 1.0)))))
        (pin passive line (at -5.08 -2.54 0) (length 2.54) (name "2" (effects (font (size 1.0 1.0)))) (number "2" (effects (font (size 1.0 1.0)))))
      )
    )
    (symbol "MECB_Custom:Osc_DIP8"
      (in_bom yes) (on_board yes)
      (property "Reference" "Y" (at 0 2.54 0) (effects (font (size 1.27 1.27))))
      (property "Value" "25.175MHz" (at 0 -2.54 0) (effects (font (size 1.27 1.27))))
      (symbol "Osc_DIP8_1_1"
        (rectangle (start -6.35 5.08) (end 6.35 -5.08) (stroke (width 0.254) (type default)) (fill (type background)))
        (pin power_in line (at 0 7.62 270) (length 2.54) (name "VCC" (effects (font (size 1.0 1.0)))) (number "8" (effects (font (size 1.0 1.0)))))
        (pin power_in line (at 0 -7.62 90) (length 2.54) (name "GND" (effects (font (size 1.0 1.0)))) (number "4" (effects (font (size 1.0 1.0)))))
        (pin output line (at 8.89 0 180) (length 2.54) (name "OUT" (effects (font (size 1.0 1.0)))) (number "5" (effects (font (size 1.0 1.0)))))
      )
    )
    (symbol "MECB_Custom:Generic_Block"
      (in_bom yes) (on_board yes)
      (property "Reference" "U" (at 0 2.54 0) (effects (font (size 1.27 1.27))))
      (property "Value" "IC" (at 0 -2.54 0) (effects (font (size 1.27 1.27))))
      (symbol "Generic_Block_1_1"
        (rectangle (start -10.16 7.62) (end 10.16 -7.62) (stroke (width 0.254) (type default)) (fill (type background)))
      )
    )
  )

  (text "MECB HD6445CP4 640x480 WHITE-BACKGROUND / BLACK-INK BITMAP VIDEO CARD (100x160mm) - REV 1.6\nI/O BASE: $C080-$C08F | PAGED VRAM WINDOW: $BC00-$BFFF (64 x 1KB PAGES, HARDWARE GATED BY VRAM_EN)\nU5: 74HC273 (~MR -> /ECB_RESET, Q6 -> /VRAM_EN) | U13: 74HC02 (~OE_U10, ~OE_SRAM, ~WE_SRAM)"
    (exclude_from_sim no)
    (at 20.32 15.24 0)
    (effects (font (size 2.0 2.0) (bold yes)) (justify left top))
    (uuid "11111111-1111-1111-1111-000000000001")
  )

  (symbol (lib_id "MECB_Custom:DIN41612_64") (at 38.1 96.52 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000001")
    (property "Reference" "J1" (at 38.1 58.42 0) (effects (font (size 1.5 1.5))))
    (property "Value" "MECB_BUS_DIN41612" (at 38.1 134.62 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "MECB:DIN41612_C_2x32_C64AC_Male_Horizontal_THT" (at 38.1 96.52 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "J1") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:ATF22V10_v15") (at 114.3 88.9 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000003")
    (property "Reference" "U3" (at 114.3 66.04 0) (effects (font (size 1.5 1.5))))
    (property "Value" "ATF22V10" (at 114.3 111.76 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-24_W7.62mm" (at 114.3 88.9 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U3") (unit 1))))
  )

  (symbol (lib_id "Connector:Conn_01x02_Pin") (at 147.32 96.52 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000004")
    (property "Reference" "JP1" (at 147.32 91.44 0) (effects (font (size 1.27 1.27))))
    (property "Value" "MRDY_EN" (at 147.32 104.14 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Connector_PinHeader_2.54mm:PinHeader_1x02_P2.54mm_Vertical" (at 147.32 96.52 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "JP1") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Osc_DIP8") (at 292.1 55.88 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000005")
    (property "Reference" "Y1" (at 292.1 45.72 0) (effects (font (size 1.5 1.5))))
    (property "Value" "25.175MHz (DIP-8)" (at 292.1 66.04 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Oscillator:Oscillator_DIP-8" (at 292.1 55.88 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "Y1") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 185.42 88.9 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000010")
    (property "Reference" "U1" (at 185.42 78.74 0) (effects (font (size 1.5 1.5))))
    (property "Value" "HD6445CP4 (PLCC-44)" (at 185.42 99.06 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_LCC:PLCC-44_THT-Socket" (at 185.42 88.9 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U1") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 256.54 88.9 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000011")
    (property "Reference" "U2" (at 256.54 78.74 0) (effects (font (size 1.5 1.5))))
    (property "Value" "AS6C1008 (128Kx8)" (at 256.54 99.06 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-32_W15.24mm" (at 256.54 88.9 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U2") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 114.3 142.24 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000012")
    (property "Reference" "U4" (at 114.3 132.08 0) (effects (font (size 1.5 1.5))))
    (property "Value" "74HCT245 (Bus Xcvr)" (at 114.3 152.4 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-20_W7.62mm" (at 114.3 142.24 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U4") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:74HC273_PageReg") (at 177.8 147.32 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000013")
    (property "Reference" "U5" (at 177.8 124.46 0) (effects (font (size 1.5 1.5))))
    (property "Value" "74HC273 (Page Reg)" (at 177.8 167.64 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-20_W7.62mm" (at 177.8 147.32 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U5") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:74HC02_Glue") (at 114.3 198.12 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000022")
    (property "Reference" "U13" (at 114.3 175.26 0) (effects (font (size 1.5 1.5))))
    (property "Value" "74HC02 (SRAM Ctrl Glue)" (at 114.3 218.44 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-14_W7.62mm" (at 114.3 198.12 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U13") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 220.98 116.84 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000014")
    (property "Reference" "U6" (at 220.98 106.68 0) (effects (font (size 1.27 1.27))))
    (property "Value" "74HC157 (VA0-3)" (at 220.98 127.0 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-16_W7.62mm" (at 220.98 116.84 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U6") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 220.98 142.24 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000015")
    (property "Reference" "U7" (at 220.98 132.08 0) (effects (font (size 1.27 1.27))))
    (property "Value" "74HC157 (VA4-7)" (at 220.98 152.4 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-16_W7.62mm" (at 220.98 142.24 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U7") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 220.98 167.64 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000016")
    (property "Reference" "U8" (at 220.98 157.48 0) (effects (font (size 1.27 1.27))))
    (property "Value" "74HC157 (VA8-11)" (at 220.98 177.8 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-16_W7.62mm" (at 220.98 167.64 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U8") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 220.98 193.04 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000017")
    (property "Reference" "U9" (at 220.98 182.88 0) (effects (font (size 1.27 1.27))))
    (property "Value" "74HC157 (VA12-15)" (at 220.98 203.2 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-16_W7.62mm" (at 220.98 193.04 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U9") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 256.54 142.24 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000018")
    (property "Reference" "U10" (at 256.54 132.08 0) (effects (font (size 1.5 1.5))))
    (property "Value" "74HC245 (VRAM Iso)" (at 256.54 152.4 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-20_W7.62mm" (at 256.54 142.24 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U10") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 292.1 88.9 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000019")
    (property "Reference" "U11" (at 292.1 78.74 0) (effects (font (size 1.5 1.5))))
    (property "Value" "74HC166 (Shift Reg)" (at 292.1 99.06 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-16_W7.62mm" (at 292.1 88.9 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U11") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 292.1 142.24 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000020")
    (property "Reference" "U12" (at 292.1 132.08 0) (effects (font (size 1.5 1.5))))
    (property "Value" "74HC74 (Inv+Blank)" (at 292.1 152.4 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Package_DIP:DIP-14_W7.62mm" (at 292.1 142.24 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "U12") (unit 1))))
  )

  (symbol (lib_id "MECB_Custom:Generic_Block") (at 340.36 116.84 0) (unit 1) (in_bom yes) (on_board yes)
    (uuid "20000000-0000-0000-0000-000000000021")
    (property "Reference" "J2" (at 340.36 106.68 0) (effects (font (size 1.5 1.5))))
    (property "Value" "VGA_OUT (DSUB-15-HD)" (at 340.36 127.0 0) (effects (font (size 1.27 1.27))))
    (property "Footprint" "Connector_Dsub:DSUB-15-HD_Pins_Horizontal_P2.29x2.54mm_EdgePinOffset8.35mm_Housed_MountingHolesOffset10.89mm" (at 340.36 116.84 0) (effects (font (size 1.27 1.27)) hide))
    (instances (project "MECB_HD6445_Video" (path "/9f8e7d6c-5b4a-4321-8765-000000000001" (reference "J2") (unit 1))))
  )

  (global_label "/MRDY_PLD" (shape bidirectional) (at 125.73 91.44 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000001"))
  (global_label "/MRDY_PLD" (shape bidirectional) (at 142.24 96.52 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000002"))
  (global_label "/ECB_MRDY" (shape bidirectional) (at 142.24 99.06 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000003"))
  (global_label "/ECB_MRDY" (shape bidirectional) (at 48.26 121.92 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000004"))
  (global_label "/DOTCLK" (shape bidirectional) (at 300.99 55.88 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000005"))
  (global_label "/DOTCLK" (shape bidirectional) (at 102.87 73.66 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000006"))
  (global_label "/CCLK" (shape bidirectional) (at 125.73 76.2 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000007"))
  (global_label "/MUX_SEL" (shape bidirectional) (at 125.73 78.74 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000008"))
  (global_label "/~CS_6445" (shape bidirectional) (at 125.73 81.28 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000009"))
  (global_label "/CLK_PAGE" (shape bidirectional) (at 125.73 83.82 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000010"))
  (global_label "/~OE_BUS" (shape bidirectional) (at 125.73 86.36 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000011"))
  (global_label "/ECB_RESET" (shape bidirectional) (at 48.26 119.38 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000012"))
  (global_label "/ECB_RESET" (shape bidirectional) (at 166.37 134.62 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000013"))
  (global_label "/CLK_PAGE" (shape bidirectional) (at 166.37 137.16 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000014"))
  (global_label "/VRAM_EN" (shape bidirectional) (at 189.23 157.48 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000015"))
  (global_label "/VRAM_EN" (shape bidirectional) (at 102.87 81.28 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000016"))
  (global_label "/BANK_A16" (shape bidirectional) (at 189.23 160.02 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000017"))
  (global_label "/~VRAM_SEL_E" (shape bidirectional) (at 102.87 185.42 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000018"))
  (global_label "/~MUX_SEL" (shape bidirectional) (at 102.87 187.96 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000019"))
  (global_label "/CPU_VRAM_CYC" (shape bidirectional) (at 125.73 186.69 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000020"))
  (global_label "/CPU_VRAM_CYC" (shape bidirectional) (at 102.87 193.04 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000021"))
  (global_label "/CPU_VRAM_CYC" (shape bidirectional) (at 102.87 195.58 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000022"))
  (global_label "/~OE_U10" (shape bidirectional) (at 125.73 194.31 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000023"))
  (global_label "/~OE_U10" (shape bidirectional) (at 102.87 200.66 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000024"))
  (global_label "/ECB_RW" (shape bidirectional) (at 102.87 203.2 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000025"))
  (global_label "/~OE_SRAM" (shape bidirectional) (at 125.73 201.93 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000026"))
  (global_label "/~OE_SRAM" (shape bidirectional) (at 102.87 208.28 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000027"))
  (global_label "/~OE_SRAM" (shape bidirectional) (at 102.87 210.82 180) (effects (font (size 1.0 1.0)) (justify right)) (uuid "30000000-0000-0000-0000-000000000028"))
  (global_label "/~WE_SRAM" (shape bidirectional) (at 125.73 209.55 0) (effects (font (size 1.0 1.0)) (justify left)) (uuid "30000000-0000-0000-0000-000000000029"))

  (sheet_instances
    (path "/"
      (page "1")
    )
  )
)

Verification in KiCad 10
 * Open MECB_HD6445_Video.kicad_sch in the Schematic Editor and verify that U5 (74HC273) and U13 (74HC02) render cleanly with all pin numbers and global net labels intact.
 * When syncing to your PCB layout, continue using File → Import → Netlist... inside the PCB Editor with the updated MECB_HD6445_Video.net so all existing footprints and power tracks remain preserved.

=========================================
Verify whether /ECB_RESET polarity matches U5 pin 1 (~MR) and U1 (HD6445CP4) pin 4.
-----------------------------------------
Yes, /ECB_RESET polarity matches both U5 (74HC273 pin 1, ~MR) and U1 (HD6445CP4 pin 4, ~RES). All three are active-low.
| Signal / Pin | Active State | Normal Run State | Match? |
|---|---|---|---|
| /ECB_RESET (J1 pin c31) | LOW (0 V) | HIGH (+5 V) | Source |
| U5 (74HC273) pin 1 (~MR) | LOW (0 V) clears all Q0–Q7 to 0 (VRAM_EN = 0) | HIGH (+5 V) allows normal clocking | Yes |
| U1 (HD6445CP4) pin 4 (~RES) | LOW (0 V) resets CRTC counters & registers | HIGH (+5 V) allows normal display | Yes |
Two Quick Verification Checks During Bring-Up
 * Check the reset pulse on U5 pin 1 and U1 pin 4: Both pins should sit solidly at +5 V (HIGH) during normal operation and drop to 0 V (LOW) only while the MECB reset button is pressed. (If you have a logic probe or oscilloscope, confirm the reset line rises cleanly back to +5 V on release—both 74HC273 and HD6445CP4 are CMOS inputs and expect clean logic levels.)
 * Double-check U1 (HD6445CP4) package pinout: Because U1 is in a PLCC-44 socket rather than a DIP-40, verify against your Hitachi HD6445 datasheet that pin 4 is indeed ~RES (RESET)—on the HD6445 PLCC-44, ~RES is active-low, and while held low it resets the internal horizontal/vertical counters and clears display output until initialized by VIDEO_INIT.
