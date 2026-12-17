; ----------------------------------------------------------------------------
; Additional Direct-Page Working Variables for Rectangles
; ----------------------------------------------------------------------------
R_X0            RMB     2               ; Normalized Left X   (0..639)
R_Y0            RMB     2               ; Normalized Top Y    (0..479)
R_X1            RMB     2               ; Normalized Right X  (0..639)
R_Y1            RMB     2               ; Normalized Bottom Y (0..479)
R_LMASK         RMB     1               ; Cached left-edge byte mask
R_RMASK         RMB     1               ; Cached right-edge byte mask
R_MIDCNT        RMB     1               ; Cached full middle byte count

; ============================================================================
; 6. RECT: Outline Rectangle from (GX0, GY0) to (GX1, GY1)
;    Entry : GX0, GY0 = corner 1; GX1, GY1 = opposite corner
;    Exit  : 1-pixel border drawn in current DRAW_MODE (XOR-safe corners!)
; ============================================================================
RECT:
        BSR     NORM_RECT               ; Order R_X0 <= R_X1 and R_Y0 <= R_Y1

        ; 1. Top edge: (R_X0, R_Y0) -> (R_X1, R_Y0)
        LDD     <R_X0
        STD     <GX0
        LDD     <R_X1
        STD     <GX1
        LDD     <R_Y0
        STD     <GY0
        STD     <GY1
        LBSR    HLINE

        ; Check if height == 1 (top == bottom); if so, we're done
        LDD     <R_Y0
        CMPD    <R_Y1
        BEQ     @rect_done

        ; 2. Bottom edge: (R_X0, R_Y1) -> (R_X1, R_Y1)
        LDD     <R_X0
        STD     <GX0
        LDD     <R_X1
        STD     <GX1
        LDD     <R_Y1
        STD     <GY0
        STD     <GY1
        LBSR    HLINE

        ; Check if height == 2 (no interior rows between top and bottom)
        LDD     <R_Y1
        SUBD    <R_Y0
        CMPD    #1
        BEQ     @rect_done

        ; 3. Left edge (excluding top & bottom corners): (R_X0, R_Y0+1) -> (R_X0, R_Y1-1)
        LDD     <R_X0
        STD     <GX0
        STD     <GX1
        LDD     <R_Y0
        ADDD    #1
        STD     <GY0
        LDD     <R_Y1
        SUBD    #1
        STD     <GY1
        LBSR    VLINE

        ; Check if width == 1 (left == right); if so, skip right edge
        LDD     <R_X0
        CMPD    <R_X1
        BEQ     @rect_done

        ; 4. Right edge (excluding top & bottom corners): (R_X1, R_Y0+1) -> (R_X1, R_Y1-1)
        LDD     <R_X1
        STD     <GX0
        STD     <GX1
        LDD     <R_Y0
        ADDD    #1
        STD     <GY0
        LDD     <R_Y1
        SUBD    #1
        STD     <GY1
        LBSR    VLINE

@rect_done:
        RTS

; ============================================================================
; 7. FILLRECT: High-Speed Dual-Field Filled Rectangle (GX0,GY0)-(GX1,GY1)
;    Entry : GX0, GY0 = corner 1; GX1, GY1 = opposite corner
;    Exit  : Solid interior filled in current DRAW_MODE (0=Blk, 1=Wht, 2=XOR)
;    Speed : Uses +80 stride across even & odd fields (only 2 MULD calls!)
; ============================================================================
FILLRECT:
        BSR     NORM_RECT               ; Order R_X0 <= R_X1 and R_Y0 <= R_Y1

        ; Clip X to [0, 639]
        LDD     <R_X0
        BPL     @fr_x0_ok
        CLRD
        STD     <R_X0
@fr_x0_ok:
        CMPD    #640
        LBHS    @fr_done
        LDD     <R_X1
        BMI     @fr_done
        CMPD    #640
        BLO     @fr_x1_ok
        LDD     #639
        STD     <R_X1
@fr_x1_ok:

        ; Clip Y to [0, 479]
        LDD     <R_Y0
        BPL     @fr_y0_ok
        CLRD
        STD     <R_Y0
@fr_y0_ok:
        CMPD    #480
        LBHS    @fr_done
        LDD     <R_Y1
        BMI     @fr_done
        CMPD    #480
        BLO     @fr_y1_ok
        LDD     #479
        STD     <R_Y1
@fr_y1_ok:

        ; Precompute horizontal byte masks & middle-byte count once
        LDU     #HLINE_LMASK
        LDA     <R_X0+1
        ANDA    #$07
        LDA     A,U
        STA     <R_LMASK

        LDU     #HLINE_RMASK
        LDB     <R_X1+1
        ANDB    #$07
        LDB     B,U
        STB     <R_RMASK

        ; start_col = R_X0 >> 3, end_col = R_X1 >> 3
        LDD     <R_X0
        LSRA
        RORB
        LSRB
        LSRB
        TFR     B,E                     ; E = start_col (0..79)

        LDD     <R_X1
        LSRA
        RORB
        LSRB
        LSRB                            ; B = end_col (0..79)
        SUBR    E,B                     ; B = end_col - start_col
        BNE     @fr_multi_col

        ; Single-column rectangle: combine LMASK & RMASK into R_LMASK, R_MIDCNT = $FF
        LDA     <R_LMASK
        ANDA    <R_RMASK
        STA     <R_LMASK
        LDA     #$FF                    ; Flag for single-byte-wide fill
        STA     <R_MIDCNT
        BRA     @fr_run_passes

@fr_multi_col:
        DECB                            ; Full middle bytes = (end_col - start_col - 1)
        STB     <R_MIDCNT

@fr_run_passes:
        ; Total height = R_Y1 - R_Y0 + 1
        LDD     <R_Y1
        SUBD    <R_Y0
        ADDD    #1
        TFR     D,W                     ; W = total height

        ; Pass 1: Starting field (starts at R_Y0, count = (height + 1) >> 1)
        TFR     W,D
        ADDD    #1
        LSRA
        RORB
        BEQ     @fr_pass2
        LDY     <R_Y0
        BSR     FILLRECT_FIELD_PASS

@fr_pass2:
        ; Pass 2: Opposite field (starts at R_Y0 + 1, count = height >> 1)
        TFR     W,D
        LSRA
        RORB
        BEQ     @fr_done
        LDY     <R_Y0
        LEAY    1,Y
        BSR     FILLRECT_FIELD_PASS

@fr_done:
        RTS

; Helper: Fill D rows in a single field (+80 bytes/row stride)
; Entry : D = row count (> 0), Y = starting scanline
FILLRECT_FIELD_PASS:
        PSHS    D,W                     ; Save row count (0,S) and W
        TFR     Y,D
        LSRA
        RORB                            ; Carry = field (0=Even, 1=Odd)
        PSHS    CC
        MULD    #80                     ; W = (Y >> 1) * 80
        TFR     W,U

        LDD     <R_X0
        LSRA
        RORB
        LSRB
        LSRB                            ; B = start_col
        LEAU    B,U                     ; U = linear offset of first row's left byte

        PULS    CC
        BCC     @ffp_even
        TFR     U,D
        ORA     #$80                    ; Odd field ($8000)
        BRA     @ffp_map
@ffp_even:
        TFR     U,D
@ffp_map:
        LBSR    MAP_OFFSET              ; X = $BC00-$BFFF pointer to top-left byte
        PULS    Y                       ; Y = row counter

@ffp_row_loop:
        PSHS    X                       ; Save start-of-row VRAM pointer
        LDA     <R_MIDCNT
        CMPA    #$FF                    ; Single-byte-wide rectangle?
        BNE     @ffp_wide_row

        ; Single-byte-wide row
        LDA     <R_LMASK
        LBSR    APPLY_BYTE_MASK
        BRA     @ffp_next_row

@ffp_wide_row:
        ; 1. Left edge byte
        LDA     <R_LMASK
        LBSR    APPLY_BYTE_MASK
        LEAX    1,X
        LBSR    CHECK_WIN_WRAP

        ; 2. Full middle bytes
        LDB     <R_MIDCNT
        BEQ     @ffp_right_edge
        LDA     <DRAW_MODE
        BEQ     @ffp_mid_blk
        DECA
        BEQ     @ffp_mid_wht

@ffp_mid_xor:
        LDA     #$FF
        EORA    ,X
        STA     ,X+
        LBSR    CHECK_WIN_WRAP
        DECB
        BNE     @ffp_mid_xor
        BRA     @ffp_right_edge

@ffp_mid_blk:
        LDA     #$FF
@ffp_blk_lp:
        STA     ,X+
        LBSR    CHECK_WIN_WRAP
        DECB
        BNE     @ffp_blk_lp
        BRA     @ffp_right_edge

@ffp_mid_wht:
        CLRA
@ffp_wht_lp:
        STA     ,X+
        LBSR    CHECK_WIN_WRAP
        DECB
        BNE     @ffp_wht_lp

@ffp_right_edge:
        LDA     <R_RMASK
        LBSR    APPLY_BYTE_MASK

@ffp_next_row:
        PULS    X                       ; Restore start-of-row VRAM pointer
        ; Note: If CHECK_WIN_WRAP crossed a page mid-row, re-sync page for row start
        ; (Safe because row width <= 80 bytes: if X >= $BFB0, check wrap after +80)
        LEAX    80,X                    ; Advance down 2 scanlines (+80 bytes)
        CMPX    #$C000
        BLO     @ffp_row_ok
        LEAX    -$0400,X
        INC     <CUR_PAGE
        LDA     <CUR_PAGE
        STA     VRAM_PAGE
@ffp_row_ok:
        LEAY    -1,Y
        BNE     @ffp_row_loop
        PULS    W,PC

; ============================================================================
; Helper: NORM_RECT — Copy (GX0,GY0)-(GX1,GY1) into ordered R_X0..R_Y1
; ============================================================================
NORM_RECT:
        LDD     <GX0
        CMPD    <GX1
        BLE     @nr_x_ok
        LDX     <GX1
        STX     <R_X0
        STD     <R_X1
        BRA     @nr_check_y
@nr_x_ok:
        STD     <R_X0
        LDD     <GX1
        STD     <R_X1

@nr_check_y:
        LDD     <GY0
        CMPD    <GY1
        BLE     @nr_y_ok
        LDX     <GY1
        STX     <R_Y0
        STD     <R_Y1
        RTS
@nr_y_ok:
        STD     <R_Y0
        LDD     <GY1
        STD     <R_Y1
        RTS