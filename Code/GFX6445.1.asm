; ============================================================================
; Additional Lookup Tables for Fast HLINE Edge Masking
; ============================================================================
; Left-edge masks: keeps bits from (X0 & 7) through bit 0 (rightmost pixel)
HLINE_LMASK:
        FCB     $FF,$7F,$3F,$1F,$0F,$07,$03,$01

; Right-edge masks: keeps bits from bit 7 (leftmost pixel) through (X1 & 7)
HLINE_RMASK:
        FCB     $80,$C0,$E0,$F0,$F8,$FC,$FE,$FF

; ============================================================================
; 3. LINE: Automatic Dispatcher + All-Octant Bresenham Line Algorithm
;    Entry : GX0, GY0, GX1, GY1 populated
;    Exit  : Line drawn in current DRAW_MODE (0=Black, 1=White, 2=XOR)
; ============================================================================
LINE:
        LDD     <GY0
        CMPD    <GY1                    ; Horizontal line (GY0 == GY1)?
        LBEQ    HLINE                   ; Yes -> fast byte-blasting HLINE!

        LDD     <GX0
        CMPD    <GX1                    ; Vertical line (GX0 == GX1)?
        LBEQ    VLINE                   ; Yes -> fast stride-80 VLINE!

        ; --- Diagonal Line: All-Octant Bresenham ---
        LDD     <GX1
        SUBD    <GX0
        BGE     @dx_pos
        COMA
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
        LDD     <GY1
        SUBD    <GY0
        BGE     @dy_pos
        STD     <L_DY
        LDD     #-1
        STD     <L_SY
        BRA     @init_err
@dy_pos:
        COMA
        COMB
        ADDD    #1
        STD     <L_DY
        LDD     #1
        STD     <L_SY

@init_err:
        LDD     <L_DX
        ADDD    <L_DY
        STD     <L_ERR

@line_loop:
        LDD     <GX0
        LDY     <GY0
        LBSR    PLOT

        LDD     <GX0
        CMPD    <GX1
        BNE     @step_line
        LDD     <GY0
        CMPD    <GY1
        BEQ     @line_done

@step_line:
        LDD     <L_ERR
        ASLB
        ROLA
        TFR     D,W

        CMPW    <L_DY
        BLT     @check_dx
        LDD     <L_ERR
        ADDD    <L_DY
        STD     <L_ERR
        LDD     <GX0
        ADDD    <L_SX
        STD     <GX0

@check_dx:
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
; 3A. HLINE: Fast Byte-Blasting Horizontal Line from (GX0, GY0) to (GX1, GY0)
;     Entry : GX0, GX1 (0..639), GY0 (0..479), DRAW_MODE (0=Blk, 1=Wht, 2=XOR)
;     Exit  : Horizontal span drawn at maximum VRAM throughput
; ============================================================================
HLINE:
        ; Bounds check Y
        LDY     <GY0
        CMPY    #480
        LBHS    @hl_done

        ; Ensure GX0 <= GX1 (swap if GX0 > GX1)
        LDD     <GX0
        CMPD    <GX1
        BLE     @hl_ordered
        LDX     <GX1
        STX     <GX0
        STD     <GX1
@hl_ordered:
        ; Clip X endpoints to [0, 639]
        LDD     <GX0
        BPL     @hl_x0_ok
        CLRD                            ; Clamp negative X0 to 0
        STD     <GX0
@hl_x0_ok:
        CMPD    #640
        LBHS    @hl_done                ; Entirely off right edge
        LDD     <GX1
        BMI     @hl_done                ; Entirely off left edge
        CMPD    #640
        BLO     @hl_x1_ok
        LDD     #639                    ; Clamp X1 > 639 to 639
        STD     <GX1
@hl_x1_ok:

        ; Compute starting byte address for (GX0, GY0)
        TFR     Y,D                     ; D = GY0
        LSRA
        RORB                            ; Carry = odd/even scanline
        PSHS    CC
        MULD    #80                     ; W = (GY0 >> 1) * 80
        TFR     W,U                     ; U = row base offset

        LDD     <GX0
        LSRA
        RORB
        LSRB
        LSRB                            ; B = start_col (GX0 >> 3, 0..79)
        TFR     B,E                     ; Save start_col in 63C09 E register
        LEAU    B,U                     ; U = linear byte offset

        PULS    CC
        BCC     @hl_even
        TFR     U,D
        ORA     #$80                    ; Odd scanline bank ($8000)
        BRA     @hl_map
@hl_even:
        TFR     U,D
@hl_map:
        LBSR    MAP_OFFSET              ; X = $BC00-$BFFF pointer to start byte

        ; Compute end_col = GX1 >> 3 (0..79) in F register
        LDD     <GX1
        LSRA
        RORB
        LSRB
        LSRB                            ; B = end_col
        TFR     B,F                     ; F = end_col

        ; Build Left Mask in A and Right Mask in B
        LDU     #HLINE_LMASK
        LDA     <GX0+1
        ANDA    #$07
        LDA     A,U                     ; A = left edge mask

        LDU     #HLINE_RMASK
        LDB     <GX1+1
        ANDB    #$07
        LDB     B,U                     ; B = right edge mask

        ; Check if start and end fall inside the SAME byte (E == F)
        CMPE    F
        BNE     @hl_multi_byte

        ; --- Single-Byte Horizontal Span ---
        PSHS    B
        ANDA    ,S+                     ; A = combined mask (LMASK & RMASK)
        BSR     APPLY_BYTE_MASK         ; Update ,X with mask in A
        RTS

        ; --- Multi-Byte Horizontal Span ---
@hl_multi_byte:
        PSHS    B                       ; Save right-edge mask on stack
        BSR     APPLY_BYTE_MASK         ; Apply left-edge mask (A) to first byte
        LEAX    1,X                     ; Advance to next byte
        BSR     CHECK_WIN_WRAP          ; Handle $C000 -> $BC00 page crossing

        ; Calculate full middle byte count: (end_col - start_col - 1)
        TFR     F,B
        SUBR    E,B                     ; B = end_col - start_col (>= 1)
        DECB                            ; B = number of full middle bytes
        BEQ     @hl_right_edge          ; Zero middle bytes -> go straight to right

        ; Blast full middle bytes ($FF for Black, $00 for White, EOR #$FF for XOR)
        LDA     <DRAW_MODE
        BEQ     @hl_mid_black
        DECA
        BEQ     @hl_mid_white

        ; Middle bytes: Mode 2 (XOR)
@hl_mid_xor:
        LDA     #$FF
        EORA    ,X
        STA     ,X+
        BSR     CHECK_WIN_WRAP
        DECB
        BNE     @hl_mid_xor
        BRA     @hl_right_edge

        ; Middle bytes: Mode 0 (Black Ink = $FF)
@hl_mid_black:
        LDA     #$FF
@hl_blk_loop:
        STA     ,X+
        BSR     CHECK_WIN_WRAP
        DECB
        BNE     @hl_blk_loop
        BRA     @hl_right_edge

        ; Middle bytes: Mode 1 (White Erase = $00)
@hl_mid_white:
        CLRA
@hl_wht_loop:
        STA     ,X+
        BSR     CHECK_WIN_WRAP
        DECB
        BNE     @hl_wht_loop

@hl_right_edge:
        PULS    A                       ; Pop right-edge mask into A
        BSR     APPLY_BYTE_MASK         ; Apply right-edge mask to final byte
@hl_done:
        RTS

; ============================================================================
; 3B. VLINE: Fast Stride-80 Vertical Line from (GX0, GY0) to (GX0, GY1)
;     Exploits dual-field layout: walks even scanlines (+80 stride) then
;     odd scanlines (+80 stride) so MAP_OFFSET is called at most TWICE!
; ============================================================================
VLINE:
        ; Bounds check X
        LDD     <GX0
        CMPD    #640
        LBHS    @vl_done

        ; Ensure GY0 <= GY1 (swap if GY0 > GY1)
        LDD     <GY0
        CMPD    <GY1
        BLE     @vl_ordered
        LDX     <GY1
        STX     <GY0
        STD     <GY1
@vl_ordered:
        ; Clip Y endpoints to [0, 479]
        LDD     <GY0
        BPL     @vl_y0_ok
        CLRD
        STD     <GY0
@vl_y0_ok:
        CMPD    #480
        LBHS    @vl_done
        LDD     <GY1
        BMI     @vl_done
        CMPD    #480
        BLO     @vl_y1_ok
        LDD     #479
        STD     <GY1
@vl_y1_ok:

        ; Total pixel height = GY1 - GY0 + 1
        LDD     <GY1
        SUBD    <GY0
        ADDD    #1                      ; D = total scanlines to draw (1..480)
        TFR     D,W                     ; W = total height

        ; Precompute pixel bit mask in E register
        LDU     #BIT_MASK_TBL
        LDA     <GX0+1
        ANDA    #$07
        LDA     A,U
        TFR     A,E                     ; E = constant pixel bit mask ($80..$01)

        ; Pass 1: Draw starting field (starts at GY0; step = 2 scanlines = +80 bytes)
        ; Count for Pass 1 = (total_height + 1) >> 1
        TFR     W,D
        ADDD    #1
        LSRA
        RORB                            ; D = Pass 1 iteration count
        BEQ     @vl_pass2
        LDY     <GY0
        BSR     VLINE_FIELD_PASS

@vl_pass2:
        ; Pass 2: Draw opposite field (starts at GY0 + 1; step = 2 scanlines = +80 bytes)
        ; Count for Pass 2 = total_height >> 1
        TFR     W,D
        LSRA
        RORB                            ; D = Pass 2 iteration count
        BEQ     @vl_done
        LDY     <GY0
        LEAY    1,Y                     ; Start 1 scanline down (opposite field)
        BSR     VLINE_FIELD_PASS

@vl_done:
        RTS

; Helper: Walk D pixels vertically in a single field (+80 bytes/step)
; Entry : D = pixel count (> 0), Y = starting scanline, E = pixel bit mask
VLINE_FIELD_PASS:
        PSHS    D,W                     ; Save pixel count (0,S) and W
        ; Compute initial byte offset for (GX0, Y)
        TFR     Y,D
        LSRA
        RORB                            ; Carry = field (0=Even, 1=Odd)
        PSHS    CC
        MULD    #80                     ; W = (Y >> 1) * 80
        TFR     W,U

        LDD     <GX0
        LSRA
        RORB
        LSRB
        LSRB                            ; B = GX0 >> 3
        LEAU    B,U                     ; U = linear offset

        PULS    CC
        BCC     @vfp_even
        TFR     U,D
        ORA     #$80                    ; Odd field ($8000)
        BRA     @vfp_map
@vfp_even:
        TFR     U,D
@vfp_map:
        LBSR    MAP_OFFSET              ; X = $BC00-$BFFF VRAM pointer
        PULS    Y                       ; Y = loop counter (saved D)

@vfp_loop:
        TFR     E,A                     ; Reload pixel bit mask into A
        BSR     APPLY_BYTE_MASK         ; Plot pixel at ,X using DRAW_MODE
        LEAX    80,X                    ; Advance down 2 scanlines (+80 bytes)
        CMPX    #$C000                  ; Crossed top of 1 KB VRAM window?
        BLO     @vfp_next
        LEAX    -$0400,X                ; Wrap pointer back into $BC00-$BFFF
        INC     <CUR_PAGE               ; Advance hardware 1 KB page
        LDA     <CUR_PAGE
        STA     VRAM_PAGE
@vfp_next:
        LEAY    -1,Y
        BNE     @vfp_loop
        PULS    W,PC

; ============================================================================
; Shared Helpers: APPLY_BYTE_MASK & CHECK_WIN_WRAP
; ============================================================================
; APPLY_BYTE_MASK: Modify byte at ,X using mask in A per DRAW_MODE
; Preserves B, X, U, W
APPLY_BYTE_MASK:
        PSHS    B
        LDB     <DRAW_MODE
        BEQ     @abm_black
        DECB
        BEQ     @abm_white
        ; Mode 2: XOR
        EORA    ,X
        STA     ,X
        PULS    B,PC
@abm_black:
        ORA     ,X                      ; Set masked bits = 1 (Black ink)
        STA     ,X
        PULS    B,PC
@abm_white:
        COMA                            ; Clear masked bits = 0 (White paper)
        ANDA    ,X
        STA     ,X
        PULS    B,PC

; CHECK_WIN_WRAP: If X == $C000 after post-increment, wrap to $BC00 & bump page
CHECK_WIN_WRAP:
        CMPX    #$C000
        BLO     @cww_ok
        LDX     #$BC00
        INC     <CUR_PAGE
        PSHS    A
        LDA     <CUR_PAGE
        STA     VRAM_PAGE
        PULS    A
@cww_ok:
        RTS