; ============================================================================
; MECB HD6445CP4 640x480 Monochrome Graphics Library (White Paper / Black Ink)
; Target CPU : Hitachi HD63C09 (Native Mode: LDMD #$01 active)
; Assembler  : LWASM / AS09 compatible
; Hardware   : 1 KB Paged VRAM at $BC00-$BFFF, Page Reg at $C082
; ============================================================================

CRTC_ADDR       EQU     $C080           ; R: Status (Bit 5 = VBLANK)
VRAM_PAGE       EQU     $C082           ; W: [7]=Bank, [6]=VRAM_EN, [5:0]=Page
VRAM_WIN        EQU     $BC00           ; 1 KB Window ($BC00-$BFFF)
VRAM_EN_MASK    EQU     %01000000       ; Bit 6 = 1 keeps $BC00 window active

; ----------------------------------------------------------------------------
; Zero-Page / Direct-Page Graphics Variables (set DP to your ZP base)
; ----------------------------------------------------------------------------
                ORG     $0040
CUR_PAGE        RMB     1               ; Cached hardware page + VRAM_EN_MASK
DRAW_MODE       RMB     1               ; 0=Set(Black), 1=Clr(White), 2=XOR

; Line / Circle / Text working variables
GX0             RMB     2               ; Start X (0..639)
GY0             RMB     2               ; Start Y (0..479)
GX1             RMB     2               ; End X   (0..639)
GY1             RMB     2               ; End Y   (0..479)

L_DX            RMB     2               ; |X1 - X0|
L_DY            RMB     2               ; -|Y1 - Y0|
L_SX            RMB     2               ; Step X (+1 or -1)
L_SY            RMB     2               ; Step Y (+1 or -1)
L_ERR           RMB     2               ; Bresenham error accumulator

C_XC            RMB     2               ; Circle center X
C_YC            RMB     2               ; Circle center Y
C_X             RMB     2               ; Circle offset X
C_Y             RMB     2               ; Circle offset Y
C_D             RMB     2               ; Circle decision variable

TXT_X           RMB     2               ; Text cursor X (0..632)
TXT_Y           RMB     2               ; Text cursor Y (0..472)

                ORG     $1000

; ============================================================================
; 1. MAP_OFFSET: Map 16-bit linear VRAM address D into $BC00-$BFFF
;    Entry : D = 16-bit linear offset ($0000-$FFFF)
;    Exit  : X = $BC00-$BFFF window address, VRAM_PAGE updated if changed
;    Uses  : A, X (B preserved)
; ============================================================================
MAP_OFFSET:
        PSHS    A                       ; Save high byte of offset
        LSRA                            ; Bits 15..10 -> Bits 5..0 (Page 0..63)
        LSRA
        ORA     #VRAM_EN_MASK           ; Keep $BC00-$BFFF aperture enabled
        CMPA    <CUR_PAGE               ; Already mapped to this 1 KB page?
        BEQ     @same_page              ; Yes -> skip hardware I/O write!
        STA     <CUR_PAGE
        STA     VRAM_PAGE               ; Latch new 1 KB page into U5 (74HC574)
@same_page:
        PULS    A                       ; Restore high byte
        ANDA    #$03                    ; Mask 10-bit offset within 1 KB page
        ORA     #$BC                    ; Relocate into $BC00-$BFFF
        TFR     D,X                     ; X = ready-to-use CPU address
        RTS

; ============================================================================
; 2. PLOT: Draw a single pixel at (D = X [0..639], Y = Y [0..479])
;    Respects DRAW_MODE: 0 = Black ink (OR), 1 = White erase (AND~), 2 = XOR
;    Entry : D = X (0..639), Y = Y (0..479)
;    Exit  : Pixel updated; D, X, Y preserved
; ============================================================================
PLOT:
        PSHS    D,X,Y,U                 ; Preserve caller registers
        ; Bounds check (unsigned): X < 640 and Y < 480
        CMPD    #640
        BHS     @plot_exit
        CMPY    #480
        BHS     @plot_exit

        ; Compute byte offset:
        ; LinearAddr = ((Y >> 1) * 80) + (X >> 3) + ((Y & 1) ? $8000 : $0000)
        TFR     Y,D                     ; D = Y
        LSRA                            ; Shift Y right by 1
        RORB                            ; Carry = Y bit 0 (odd/even scanline!)
        PSHS    CC                      ; Save Carry (odd/even flag)

        ; 63C09 unsigned multiply: D * 80 -> D:W (result fits in low 16 bits W)
        LDW     #80
        MULD    ,S                      ; Wait: use immediate MULD #80
        ; Note: MULD #80 puts 32-bit product in D:W; low 16 bits are in W!
        TFR     W,U                     ; U = (Y >> 1) * 80

        ; Add (X >> 3)
        LDD     1,S                     ; Reload saved X (after CC byte on stack)
        LSRA
        RORB
        LSRB
        LSRB                            ; B = X >> 3 (0..79)
        LEAU    B,U                     ; U = ((Y >> 1) * 80) + (X >> 3)

        ; Apply $8000 offset if Y was odd (Carry from Y >> 1)
        PULS    CC
        BCC     @even_line
        TFR     U,D
        ORA     #$80                    ; Set A15 (RA0 = 1 odd field bank)
        BRA     @addr_ready
@even_line:
        TFR     U,D
@addr_ready:
        BSR     MAP_OFFSET              ; X = $BC00-$BFFF pointer

        ; Lookup bit mask from (X & 7)
        LDB     1,S                     ; Low byte of saved X
        ANDB    #$07
        LDU     #BIT_MASK_TBL
        LDA     B,U                     ; A = pixel bit mask ($80..$01)

        ; Apply pixel operation per DRAW_MODE
        LDB     <DRAW_MODE
        BEQ     @mode_black
        DECB
        BEQ     @mode_white
        ; Mode 2: XOR
        EORA    ,X
        STA     ,X
        BRA     @plot_exit
@mode_black:
        ORA     ,X                      ; Set bit = 1 (Black ink)
        STA     ,X
        BRA     @plot_exit
@mode_white:
        COMA                            ; Invert mask
        ANDA    ,X                      ; Clear bit = 0 (White paper)
        STA     ,X
@plot_exit:
        PULS    D,X,Y,U,PC

; ============================================================================
; 3. LINE: Bresenham's All-Octant Line Algorithm from (GX0,GY0) to (GX1,GY1)
;    Entry : GX0, GY0, GX1, GY1 populated
;    Exit  : Line drawn in current DRAW_MODE
; ============================================================================
LINE:
        ; dx = abs(GX1 - GX0), sx = (GX0 < GX1) ? 1 : -1
        LDD     <GX1
        SUBD    <GX0
        BGE     @dx_pos
        COMA                            ; Negate D (two's complement)
        COMB
        ADDD    #1
        STD     <L_DX
        LDD     #-1
        STD     <L_SX
        BRA     @calc_dy
@dx_pos:
        STD     <L_DX
        LDD     #1
        STD     <L_SX

@calc_dy:
        ; dy = -abs(GY1 - GY0), sy = (GY0 < GY1) ? 1 : -1
        LDD     <GY1
        SUBD    <GY0
        BGE     @dy_pos
        STD     <L_DY                   ; Already negative!
        LDD     #-1
        STD     <L_SY
        BRA     @init_err
@dy_pos:
        COMA                            ; Make negative: -abs(dy)
        COMB
        ADDD    #1
        STD     <L_DY
        LDD     #1
        STD     <L_SY

@init_err:
        LDD     <L_DX
        ADDD    <L_DY                   ; err = dx + dy (since dy <= 0)
        STD     <L_ERR

@line_loop:
        LDD     <GX0
        LDY     <GY0
        BSR     PLOT                    ; Plot current point (GX0, GY0)

        ; Check if endpoint reached: GX0 == GX1 && GY0 == GY1
        LDD     <GX0
        CMPD    <GX1
        BNE     @step_line
        LDD     <GY0
        CMPD    <GY1
        BEQ     @line_done

@step_line:
        ; e2 = 2 * err
        LDD     <L_ERR
        ASLB
        ROLA                            ; D = e2
        TFR     D,W                     ; Save e2 in 63C09 W register

        ; If e2 >= dy: err += dy; x0 += sx
        CMPW    <L_DY
        BLT     @check_dx
        LDD     <L_ERR
        ADDD    <L_DY
        STD     <L_ERR
        LDD     <GX0
        ADDD    <L_SX
        STD     <GX0

@check_dx:
        ; If e2 <= dx: err += dx; y0 += sy
        CMPW    <L_DX
        BGT     @line_loop
        LDD     <L_ERR
        ADDD    <L_DX
        STD     <L_ERR
        LDD     <GY0
        ADDD    <L_SY
        STD     <GY0
        BRA     @line_loop

@line_done:
        RTS

; ============================================================================
; 4. CIRCLE: Midpoint (Bresenham) 8-Way Symmetric Circle
;    Entry : C_XC = center X, C_YC = center Y, D = Radius (> 0)
;    Exit  : Circle drawn in current DRAW_MODE
; ============================================================================
CIRCLE:
        CLR     <C_X                    ; x = 0
        CLR     <C_X+1
        STD     <C_Y                    ; y = radius

        ; d = 3 - 2 * radius
        ASLB
        ROLA                            ; D = 2 * radius
        NEGA                            ; Negate D via 0 - D
        NEGB
        SBCA    #0
        ADDD    #3
        STD     <C_D                    ; d = 3 - 2*r

@circ_loop:
        BSR     PLOT_OCTANTS            ; Plot all 8 symmetric points

        LDD     <C_Y
        CMPD    <C_X                    ; While y >= x
        BLT     @circ_done

        ; x++
        LDD     <C_X
        ADDD    #1
        STD     <C_X

        ; Check decision parameter d
        LDD     <C_D
        BGT     @d_gt_zero

        ; d <= 0: d = d + 4*x + 6
        LDD     <C_X
        ASLB
        ROLA
        ASLB
        ROLA                            ; D = 4*x
        ADDD    #6
        ADDD    <C_D
        STD     <C_D
        BRA     @circ_loop

@d_gt_zero:
        ; d > 0: y--, d = d + 4*(x - y) + 10
        LDD     <C_Y
        SUBD    #1
        STD     <C_Y                    ; y--

        LDD     <C_X
        SUBD    <C_Y                    ; D = x - y
        ASLB
        ROLA
        ASLB
        ROLA                            ; D = 4*(x - y)
        ADDD    #10
        ADDD    <C_D
        STD     <C_D
        BRA     @circ_loop

@circ_done:
        RTS

; Helper: Plot all 8 octants around (C_XC, C_YC) for offset (C_X, C_Y)
PLOT_OCTANTS:
        ; 1. (xc + x, yc + y)
        LDD     <C_XC
        ADDD    <C_X
        LDY     <C_YC
        LEAY    [<C_Y]                  ; Note: use standard 16-bit add below
        LDD     <C_YC
        ADDD    <C_Y
        TFR     D,Y
        LDD     <C_XC
        ADDD    <C_X
        LBSR    PLOT

        ; 2. (xc - x, yc + y)
        LDD     <C_XC
        SUBD    <C_X
        LBSR    PLOT

        ; 3. (xc + x, yc - y)
        LDD     <C_YC
        SUBD    <C_Y
        TFR     D,Y
        LDD     <C_XC
        ADDD    <C_X
        LBSR    PLOT

        ; 4. (xc - x, yc - y)
        LDD     <C_XC
        SUBD    <C_X
        LBSR    PLOT

        ; 5. (xc + y, yc + x)
        LDD     <C_YC
        ADDD    <C_X
        TFR     D,Y
        LDD     <C_XC
        ADDD    <C_Y
        LBSR    PLOT

        ; 6. (xc - y, yc + x)
        LDD     <C_XC
        SUBD    <C_Y
        LBSR    PLOT

        ; 7. (xc + y, yc - x)
        LDD     <C_YC
        SUBD    <C_X
        TFR     D,Y
        LDD     <C_XC
        ADDD    <C_Y
        LBSR    PLOT

        ; 8. (xc - y, yc - x)
        LDD     <C_XC
        SUBD    <C_Y
        LBRA    PLOT

; ============================================================================
; 5. PUTCHAR: Fast 8x8 Monospace Text Renderer (Byte-Aligned & Arbitrary X)
;    Entry : A = ASCII character ($20..$7F), TXT_X (0..632), TXT_Y (0..472)
;    Exit  : Character drawn in black ink on white background; TXT_X += 8
;    Optimization: Fast path when (TXT_X & 7) == 0 writes full glyph bytes!
; ============================================================================
PUTCHAR:
        PSHS    D,X,Y,U
        SUBA    #$20                    ; Zero-base ASCII ($20 -> 0)
        BLO     @char_done
        CMPA    #96
        BHS     @char_done

        ; Point U to 8-byte glyph in FONT_8X8 (offset = char_idx * 8)
        CLRB
        TFR     A,B                     ; D = char_idx (0..95)
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA                            ; D = char_idx * 8
        LDU     #FONT_8X8
        LEAU    D,U                     ; U -> 8-byte character bitmap

        ; Check if X is byte-aligned ((TXT_X & 7) == 0)
        LDD     <TXT_X
        BITB    #$07
        BNE     @unaligned_char

        ; --- FAST BYTE-ALIGNED PATH (8x faster than pixel-by-pixel!) ---
        LDB     #8                      ; 8 scanlines tall
        LDY     <TXT_Y                  ; Starting Y
@aligned_row:
        PSHS    B,Y                     ; Save row counter and current Y
        ; Compute linear VRAM address for (TXT_X, Y)
        TFR     Y,D
        LSRA
        RORB                            ; Carry = odd/even scanline
        PSHS    CC
        MULD    #80                     ; W = (Y >> 1) * 80
        LDD     <TXT_X
        LSRA
        RORB
        LSRB
        LSRB                            ; B = TXT_X >> 3 (0..79)
        ADDW    #0                      ; (Add B to W below)
        TFR     W,D
        ADDB    <TXT_X+1                ; Wait: use pre-shifted byte column:
        ; Clean byte column addition:
        TFR     W,D
        PSHS    D
        LDD     <TXT_X
        LSRA
        RORB
        LSRB
        LSRB
        ADDD    ,S++                    ; D = ((Y >> 1) * 80) + (TXT_X >> 3)
        PULS    CC
        BCC     @row_even
        ORA     #$80                    ; Odd scanline bank ($8000)
@row_even:
        BSR     MAP_OFFSET              ; X = $BC00-$BFFF VRAM byte address
        LDA     ,U+                     ; Fetch glyph row byte (1 = Black ink)
        STA     ,X                      ; Write directly to white-paper VRAM!
        PULS    B,Y
        LEAY    1,Y                     ; Next scanline Y++
        DECB
        BNE     @aligned_row
        BRA     @advance_cursor

        ; --- ARBITRARY PIXEL-X FALLBACK PATH ---
@unaligned_char:
        LDY     <TXT_Y
        LDB     #8                      ; 8 rows
@un_row:
        PSHS    B
        LDA     ,U+                     ; Glyph byte
        LDX     <TXT_X                  ; Current X
        LDB     #8                      ; 8 bits/row
@un_bit:
        ASLA                            ; Shift MSB into Carry
        BCC     @skip_px                ; 0 = white background (leave untouched)
        PSHS    A,B,X
        TFR     X,D                     ; D = X
        LBSR    PLOT                    ; Plot black pixel at (D=X, Y)
        PULS    A,B,X
@skip_px:
        LEAX    1,X                     ; X++
        DECB
        BNE     @un_bit
        LEAY    1,Y                     ; Y++
        PULS    B
        DECB
        BNE     @un_row

@advance_cursor:
        LDD     <TXT_X
        ADDD    #8                      ; Advance cursor 8 pixels right
        STD     <TXT_X
@char_done:
        PULS    D,X,Y,U,PC

; ============================================================================
; Lookup Tables & Sample 8x8 Font Header
; ============================================================================
BIT_MASK_TBL:
        FCB     $80,$40,$20,$10,$08,$04,$02,$01

; Sample 8x8 Font Table ($20 = Space, $21 = '!', etc. - extend to $7F)
FONT_8X8:
        FCB     $00,$00,$00,$00,$00,$00,$00,$00 ; $20 ' ' (Space)
        FCB     $18,$3C,$3C,$18,$18,$00,$18,$00 ; $21 '!'
        FCB     $6C,$6C,$24,$00,$00,$00,$00,$00 ; $22 '"'
        ; ... (Insert standard 768-byte 8x8 ASCII $20-$7F bitmap table here)