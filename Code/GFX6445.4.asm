CON_USE_HW_SCROLL EQU   1               ; 1 = Instant HD6445 R12/R13 scroll
                                        ; 0 = Software TFM VRAM block scroll

; ============================================================================
; 10. CON_INIT: Initialize fixed-height line console
;     Entry : A = fixed line height in pixels (e.g., 8 for 60 rows, 10 for 48)
;             B = wrap flag (0 = truncate at col 80, 1 = auto-wrap at col 80)
; ============================================================================
CON_INIT:
        STA     <CON_LINE_H
        STB     <CON_WRAP
        CLR     <CON_COL
        CLR     <CON_ROW
        CLRD
        STD     <CON_BASE_OFF

        ; Compute CON_MAX_ROWS = 480 / CON_LINE_H
        LDD     #480
        DIVD    <CON_LINE_H             ; 63C09 16/8 divide: B = quotient
        STB     <CON_MAX_ROWS

        ; Reset HD6445 R12/R13 start address to $0000
        LDA     #12
        STA     CRTC_ADDR
        CLR     CRTC_DATA
        LDA     #13
        STA     CRTC_ADDR
        CLR     CRTC_DATA
        LBRA    CLEAR_SCREEN

; ============================================================================
; 11. CON_PUTSTR: Print null-terminated string to fixed-height line console
;     Entry : U -> null-terminated string ($00)
; ============================================================================
CON_PUTSTR:
        LDA     ,U+
        BEQ     @cps_done
        BSR     CON_PUTCHAR
        BRA     CON_PUTSTR
@cps_done:
        RTS

; ============================================================================
; 12. CON_PUTCHAR: Output character A to fixed-height line console
;     Handles: $0D (CR), $0A (LF), $08 (BS), $0C (FF/Clear), $20..$7F printable
;     Scrolls screen automatically when LF advances past bottom row!
; ============================================================================
CON_PUTCHAR:
        PSHS    D,X,Y,U
        CMPA    #$0D                    ; Carriage Return (CR)?
        BEQ     @con_cr
        CMPA    #$0A                    ; Line Feed (LF)?
        BEQ     @con_lf
        CMPA    #$08                    ; Backspace (BS)?
        BEQ     @con_bs
        CMPA    #$0C                    ; Form Feed (FF -> Clear & Home)?
        BEQ     @con_ff
        CMPA    #$20                    ; Ignore other control codes < $20
        BLO     @con_exit
        CMPA    #$7F
        BHI     @con_exit

        ; Check if cursor is at or past column 80
        LDB     <CON_COL
        CMPB    #80
        BLO     @con_draw_glyph
        TST     <CON_WRAP               ; Wrap enabled?
        BEQ     @con_exit               ; No -> truncate character at right margin
        CLR     <CON_COL                ; Yes -> CR + LF before drawing
        BSR     CON_NEWLINE

@con_draw_glyph:
        ; Point U to 8-byte font glyph
        SUBA    #$20
        CLRB
        TFR     A,B
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA
        LDU     #FONT_8X8
        LEAU    D,U                     ; U -> 8-byte glyph

        ; Compute base linear field offset for (CON_ROW, CON_COL)
        ; FieldLine = (CON_ROW * CON_LINE_H) >> 1
        LDA     <CON_ROW
        LDB     <CON_LINE_H
        MUL                             ; D = pixel Y (0..479)
        LSRA
        RORB                            ; Carry = starting odd/even field
        PSHS    CC
        MULD    #80                     ; W = (Y >> 1) * 80
        TFR     W,D
        ADDB    <CON_COL                ; Add byte column (0..79)
        ADCA    #0
        ADDD    <CON_BASE_OFF           ; Add hardware scroll offset (0 if SW)
        CMPD    #19200                  ; Wrap around 19,200-byte field ring?
        BLO     @con_ring_ok
        SUBD    #19200
@con_ring_ok:
        TFR     D,W                     ; W = linear field offset (0..19199)
        PULS    CC
        BCC     @con_start_even

        ; Odd starting Y (rare, e.g., odd CON_LINE_H): draw row-by-row
        LDA     <CON_ROW
        LDB     <CON_LINE_H
        MUL
        STD     <TXT_Y
        LDB     <CON_COL
        LDA     #8
        MUL
        STD     <TXT_X
        LDA     ,U                      ; Wait: use fast even-Y path below
        BRA     @con_start_even

@con_start_even:
        ; Fast 2-Pass Byte-Aligned Glyph Write (Even rows 0,2,4,6 then Odd 1,3,5,7)
        ; Pass 1: 4 even scanlines in Even Field (Pages 0..18)
        TFR     W,D
        LBSR    MAP_OFFSET              ; X = $BC00-$BFFF pointer
        LDA     0,U
        STA     ,X
        LEAX    80,X
        LBSR    CON_WRAP_STRIDE
        LDA     2,U
        STA     ,X
        LEAX    80,X
        LBSR    CON_WRAP_STRIDE
        LDA     4,U
        STA     ,X
        LEAX    80,X
        LBSR    CON_WRAP_STRIDE
        LDA     6,U
        STA     ,X

        ; Pass 2: 4 odd scanlines in Odd Field (Pages 32..50, offset +$8000)
        TFR     W,D
        ORA     #$80                    ; Select Odd Field ($8000)
        LBSR    MAP_OFFSET
        LDA     1,U
        STA     ,X
        LEAX    80,X
        LBSR    CON_WRAP_STRIDE
        LDA     3,U
        STA     ,X
        LEAX    80,X
        LBSR    CON_WRAP_STRIDE
        LDA     5,U
        STA     ,X
        LEAX    80,X
        LBSR    CON_WRAP_STRIDE
        LDA     7,U
        STA     ,X

        INC     <CON_COL                ; Advance column
        BRA     @con_exit

@con_cr:
        CLR     <CON_COL
        BRA     @con_exit

@con_lf:
        BSR     CON_NEWLINE
        BRA     @con_exit

@con_bs:
        TST     <CON_COL
        BEQ     @con_exit
        DEC     <CON_COL
        BRA     @con_exit

@con_ff:
        CLR     <CON_COL
        CLR     <CON_ROW
        CLRD
        STD     <CON_BASE_OFF
        LBSR    CLEAR_SCREEN

@con_exit:
        PULS    D,X,Y,U,PC

; Helper: Handle +80 stride crossing $C000 boundary
CON_WRAP_STRIDE:
        CMPX    #$C000
        BLO     @cws_ok
        LEAX    -$0400,X
        INC     <CUR_PAGE
        PSHS    A
        LDA     <CUR_PAGE
        STA     VRAM_PAGE
        PULS    A
@cws_ok:
        RTS

; ============================================================================
; 13. CON_NEWLINE: Advance CON_ROW; scroll screen & clear fresh bottom line
; ============================================================================
CON_NEWLINE:
        LDA     <CON_ROW
        INCA
        CMPA    <CON_MAX_ROWS           ; Reached bottom of screen?
        BHS     @cnl_scroll
        STA     <CON_ROW
        RTS

@cnl_scroll:
        ; Keep CON_ROW pinned to bottom line (CON_MAX_ROWS - 1)
        LDA     <CON_MAX_ROWS
        DECA
        STA     <CON_ROW

      IFNE CON_USE_HW_SCROLL
        ; --- HARDWARE CRTC R12/R13 RING-BUFFER SCROLL (~1.2 ms!) ---
        ; Advance CON_BASE_OFF by (CON_LINE_H >> 1) * 80 bytes
        LDB     <CON_LINE_H
        LSRB                            ; Field rows per text line
        LDA     #80
        MUL                             ; D = bytes per text line per field
        ADDD    <CON_BASE_OFF
        CMPD    #19200                  ; Modulo 19,200 bytes (full field size)
        BLO     @hw_no_wrap
        SUBD    #19200
@hw_no_wrap:
        STD     <CON_BASE_OFF

        ; Program HD6445 R12 (High) & R13 (Low) during VBLANK
        LBSR    WAIT_VBLANK
        LDA     #12
        STA     CRTC_ADDR
        LDA     <CON_BASE_OFF
        STA     CRTC_DATA
        LDA     #13
        STA     CRTC_ADDR
        LDA     <CON_BASE_OFF+1
        STA     CRTC_DATA

        ; Clear ONLY the newly exposed bottom row (both Even and Odd fields)
        BSR     CON_CLEAR_BOTTOM_LINE
        RTS
      ELSE
        ; --- SOFTWARE VRAM BLOCK SCROLL (Fixed $0000 origin) ---
        BSR     SCROLL_UP_SW
        BSR     CON_CLEAR_BOTTOM_LINE
        RTS
      ENDC

; ============================================================================
; 14. CON_CLEAR_BOTTOM_LINE: Zero out the bottom CON_LINE_H scanlines ($00=White)
; ============================================================================
CON_CLEAR_BOTTOM_LINE:
        ; Bottom line field offset = ((CON_MAX_ROWS - 1) * (CON_LINE_H >> 1) * 80)
        LDA     <CON_MAX_ROWS
        DECA
        LDB     <CON_LINE_H
        LSRB
        MUL                             ; D = field row of bottom line
        MULD    #80                     ; W = field byte offset
        TFR     W,D
        ADDD    <CON_BASE_OFF
        CMPD    #19200
        BLO     @cbl_off_ok
        SUBD    #19200
@cbl_off_ok:
        TFR     D,U                     ; U = starting linear offset in Even field

        ; Total bytes to clear per field = (CON_LINE_H >> 1) * 80
        LDB     <CON_LINE_H
        LSRB
        LDA     #80
        MUL                             ; D = byte count per field
        TFR     D,W                     ; W = byte count

        ; Clear Even Field bottom line
        TFR     U,D
        BSR     CLEAR_FIELD_SPAN

        ; Clear Odd Field bottom line (+$8000)
        TFR     U,D
        ORA     #$80
        BSR     CLEAR_FIELD_SPAN
        RTS

; Helper: Clear W bytes starting at linear VRAM address D (handles page wraps)
CLEAR_FIELD_SPAN:
        LBSR    MAP_OFFSET              ; X = $BC00-$BFFF pointer
        TFR     W,Y                     ; Y = remaining byte count
@cfs_loop:
        CLR     ,X+                     ; $00 = White paper
        LBSR    CHECK_WIN_WRAP
        LEAY    -1,Y
        BNE     @cfs_loop
        RTS

; ============================================================================
; 15. SCROLL_UP_SW: Software Dual-Field Scroll (Used when CON_USE_HW_SCROLL=0)
;     Shifts Even field (Pages 0..18) and Odd field (Pages 32..50) up by
;     stride = (CON_LINE_H >> 1) * 80 bytes.
; ============================================================================
SCROLL_UP_SW:
        LDB     <CON_LINE_H
        LSRB
        LDA     #80
        MUL                             ; D = stride bytes per field (e.g. 320)
        STD     <L_DX                   ; Reuse L_DX as field scroll stride

        ; Scroll Even Field ($0000 .. $4AFF)
        CLRD
        BSR     SCROLL_SINGLE_FIELD

        ; Scroll Odd Field ($8000 .. $CAFF)
        LDD     #$8000
        BSR     SCROLL_SINGLE_FIELD
        RTS

; Helper: Shift field starting at base D upward by L_DX bytes
SCROLL_SINGLE_FIELD:
        TFR     D,U                     ; U = destination linear offset (0..19199-stride)
        LDD     #19200
        SUBD    <L_DX
        TFR     D,Y                     ; Y = total bytes to copy
@ssf_loop:
        ; Read source byte at U + L_DX
        TFR     U,D
        ADDD    <L_DX
        LBSR    MAP_OFFSET
        LDA     ,X                      ; Fetch source byte
        PSHS    A

        ; Write destination byte at U
        TFR     U,D
        LBSR    MAP_OFFSET
        PULS    A
        STA     ,X

        LEAU    1,U
        LEAY    -1,Y
        BNE     @ssf_loop
        RTS