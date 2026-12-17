3.0 MHz CPU Read/Write Collision with MRDY Stretch:
Tick        |--T0---|--T2---|--T4---|--T6---|--T0---|--T2---|--T4---|--T6---|
Phase       |<-- Phase A -->|<-- Phase B -->|<-- Phase A -->|<-- Phase B -->|
ECB_E       ________|-----------------------------------------------|_______
            (Stretched automatically when VRAM_SEL=1 and MUX_SEL=0)
~ECB_MRDY   ________|-----------------------|_______________________________
            (Pulled Low during Phase A; released at T4 rising edge)
~WE_SRAM    ----------------------------------------|_______|---------------
            (Clean 79.4ns write pulse during T5..T6; E falls safely at T7)