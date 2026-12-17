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

## Manifest
