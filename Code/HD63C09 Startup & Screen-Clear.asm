; ============================================================================
; MECB HD6445CP4 640x480 Monochrome Bitmap Startup & White-Screen Clear
; Target CPU : Hitachi HD63C09 (Native Mode)
; I/O Base   : $C080-$C083
; VRAM Window: $BC00-$BFFF (64 pages x 1024 bytes = 64 KB per bank)
; ============================================================================

CRTC_ADDR       EQU     $C080           ; W: Register Index | R: Status Reg
CRTC_DATA       EQU     $C081           ; R/W: Selected CRTC Register Data
VRAM_PAGE       EQU     $C082           ; W: Bits 5..0 = 1KB Page ($00-$3F)
                                        ;    Bit 6 = VRAM_EN (1=Enable $BC00)
                                        ;    Bit 7 = BANK_A16 (0=Bank 0, 1=Bank 1)

VRAM_WIN        EQU     $BC00           ; 1 KB Paged Aperture ($BC00-$BFFF)
VRAM_WIN_SIZE   EQU     $0400           ; 1024 bytes

; Control flag masks for VRAM_PAGE ($C082 / U5 74HC574)
; Note: In v1.5 hardware, U5 D0..D5 = P0..P5, D6 = VRAM_EN, D7 = BANK_A16
VRAM_ENABLE_BIT EQU     %01000000       ; Bit 6 = 1 enables $BC00-$BFFF window
VRAM_BANK1_BIT  EQU     %10000000       ; Bit 7 = 1 selects upper 64KB bank

; ----------------------------------------------------------------------------
; VIDEO_INIT: Initialize HD63C09 native mode, program HD6445CP4, clear screen
; Entry : None
; Exit  : Display active, white background ($00), VRAM window mapped to Page 0
; Uses  : All registers
; ----------------------------------------------------------------------------
VIDEO_INIT:
        LDMD    #$01                    ; Enable HD63C09 native mode (faster!)

        ; 1. Program HD6445CP4 registers from table
        LDX     #HD6445_INIT_TBL
        LDB     #HD6445_TBL_CNT
@reg_loop:
        LDA     ,X+                     ; Fetch register index
        STA     CRTC_ADDR               ; Select HD6445 register
        LDA     ,X+                     ; Fetch register value
        STA     CRTC_DATA               ; Write register data
        DECB
        BNE     @reg_loop

        ; 2. Clear Bank 0 (all 64 pages = 64 KB) to $00 (White Background)
        BSR     CLEAR_SCREEN

        ; 3. Leave Page 0 mapped with $BC00-$BFFF window enabled
        LDA     #VRAM_ENABLE_BIT        ; Bank 0, Window ON, Page 0
        STA     VRAM_PAGE
        RTS

; ----------------------------------------------------------------------------
; CLEAR_SCREEN: Fast 63C09 block-fill of all 64 pages (64 KB) to $00 (White)
; Uses HD63C09 TFM (Transfer Memory) instruction: 3 cycles per byte!
; Total clear time @ 2 MHz = ~98 ms; @ 3 MHz = ~65 ms
; ----------------------------------------------------------------------------
CLEAR_SCREEN:
        CLRB                            ; B = current page counter (0..63)
@page_loop:
        TFR     B,A
        ORA     #VRAM_ENABLE_BIT        ; Keep $BC00 window enabled, Bank 0
        STA     VRAM_PAGE               ; Map 1 KB page into $BC00-$BFFF

        CLR     VRAM_WIN                ; Seed first byte ($BC00) = $00 (White)
        LDX     #VRAM_WIN               ; Source = $BC00
        LDY     #VRAM_WIN+1             ; Dest   = $BC01
        LDW     #VRAM_WIN_SIZE-1        ; Count  = 1023 bytes
        TFM     X+,Y+                   ; Ripple-fill entire 1 KB page with $00

        INCB
        CMPB    #64                     ; All 64 pages (0..63) cleared?
        BLO     @page_loop
        RTS

; ----------------------------------------------------------------------------
; WAIT_VBLANK: Synchronize drawing to Vertical Blanking Interval (tear-free)
; Reads HD6445 Status Register ($C080, RS=0): Bit 5 = VBLANK (1 during retrace)
; ----------------------------------------------------------------------------
WAIT_VBLANK:
        LDA     CRTC_ADDR               ; Read HD6445 status register
        BITA    #%00100000              ; Test Bit 5 (VBLANK)
        BEQ     WAIT_VBLANK             ; Loop until VBLANK begins
        RTS

; ----------------------------------------------------------------------------
; HD6445CP4 Register Initialization Table (640x480 @ 59.94 Hz)
; Format: [Register Index, Value]
; ----------------------------------------------------------------------------
HD6445_INIT_TBL:
        FCB     0,  $63                 ; R0 : Horiz Total = 100 chars - 1
        FCB     1,  $50                 ; R1 : Horiz Displayed = 80 bytes (640px)
        FCB     2,  $52                 ; R2 : HSYNC Position = 82
        FCB     3,  $2C                 ; R3 : VSYNC = 2 lines, HSYNC = 12 chars
        FCB     4,  $FF                 ; R4 : Vert Total = 256 rows - 1
        FCB     5,  $0D                 ; R5 : Vert Total Adjust = +13 lines (525)
        FCB     6,  $F0                 ; R6 : Vert Displayed = 240 rows (480px)
        FCB     7,  $F5                 ; R7 : VSYNC Position = row 245 (line 490)
        FCB     8,  $00                 ; R8 : Non-interlaced, 0 skew
        FCB     9,  $01                 ; R9 : 2 scanlines/row (RA0 = odd/even)
        FCB     10, $20                 ; R10: Cursor 1 OFF
        FCB     11, $00                 ; R11: Cursor 1 End
        FCB     12, $00                 ; R12: Start Address High = $00
        FCB     13, $00                 ; R13: Start Address Low  = $00
        FCB     14, $00                 ; R14: Cursor 1 Pos High
        FCB     15, $00                 ; R15: Cursor 1 Pos Low
        FCB     18, $FF                 ; R18: Split Screen Disabled
        FCB     19, $02                 ; R19: Mode Ctrl -> Pin 38 = MA14
        FCB     22, $20                 ; R22: Cursor 2 OFF
HD6445_TBL_CNT  EQU     (*-HD6445_INIT_TBL)/2