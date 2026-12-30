# Monochrome 640x480 Bitmap Display

Under development, not constructed and not tested - do not use.


## Introduction

A video card and associated assembly software developed using Gemini AI Chat.

This project describes a videocard for the MECB computer system,
targeting directly the MECB 63C09 CPU card. The card generates 
640x480 black-graphics-on-white-background from a frame buffer.
There is enough RAM on board to cache font bitmaps and to perform 
double buffered animation. 

The RAM is shared access between the HD6445 CRT controller 
chip and the HD6309 via interleaved memory cycles.
 
One 1k RAM page from the HD6445 memory map appears in the memory map of the CPU.
Page selection is performed under software control via the video card registers
exposed in the 256 byte IO area allocated at $C000.

## Text and graphics 

Usage is not limited to the MECB 63C09, but the graphics API exploits 
the extensions in HD63C09 instruction set.

Currently, drawing of lines, rectangles, circles and text strings is supported. 

## Hardware Development

## Software Development

## Milestones

* Warning: not functional at this time.

| Item             | Version   | Completed   |
|:-----------------|----------:|------------:|
|Component ordering| 0.00|:white_check_mark:|
|Initial design specification| 0.01|:white_check_mark:|
|Initial net list| 0.02|:white_check_mark:|
|Initial logic equations for PLD| 0.03|:white_check_mark:|
|Initial initialisation 6309 assembly| 0.04|:white_check_mark:|
|Initial 6309 assembly drawing code| 0.05|:white_check_mark:|
|Schematic drawn to validate the design & netlist. | 0.10|:white_check_mark:|
|Updated logic equations compiled. | 0.11|:white_check_mark:|
|Schematic of improved design & netlist using additional PLD to replace glue logic. | 0.00|:white_check_mark:|
|Timing diagrams. | 0.11||
|Logic equations simulated. | 0.11||
|PCB artwork. | 0.00|:white_check_mark:|
|PCB manufacture. | 0.00||
|PCB board assembly. | 0.00||
|PCB testing. | 0.00||
|Documentation of hardware. | 0.00||
|Unit testing of software. | 0.00||
|Integration testing of software. | 0.00||
|Documentation of software. | 0.00||
|Example software application. | 0.00||
|Review. | 0.00||


## Manifest
