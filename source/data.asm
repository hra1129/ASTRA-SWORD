; =============================================================================
;	ASTRA SWORD (provisional title) - bank 2 data (ASCII8).
;	Mapped at 0x8000-0x9FFF by writing bank number 2 to 0x7000.
;	All data here is original.
;
;	M7: the background rectangle tables are per area. A pointer
;	directory at 0x8004 (right after the signature) holds one
;	address per area: 0 = town, 1 = field, 2 = cave, 3 = tower.
;	The game reads the directory entry of the current area into
;	WK_RECTPTR and draw_slice renders from there.
; =============================================================================

		org			0x8000

		defb		"RPG1"			; signature (structural verification)

rect_dir::
		defw		town_rects, field_rects, cave_rects, tower_rects

; -----------------------------------------------------------------------------
;	Background rectangle tables (one per area).
;	Record: flag(0 = rect, 0xFF = end),
;	        DX, DY, NX, NY (defw, little endian), color byte, ARG=0, CMD=0xC0.
;	        DX is an AREA-LOCAL world coordinate; the renderer clips
;	        each record against the slice being drawn and translates
;	        it to screen coordinates. DY/NX/NY are plain screen values.
;	        The color byte is stored nibble-expanded (color | color<<4),
;	        because HMMV writes R#44 as a full byte in GRAPHIC 4.
;	Records are drawn in table order: backdrop first, then terrain,
;	then details that sit on the terrain.
; -----------------------------------------------------------------------------

; === Area 0: town (256 dots). Sky, sun, ground, the three buildings. ===
town_rects::
		; sky bands
		defb		0
		defw		0, 0, 256, 100
		defb		0x55, 0, 0xC0
		defb		0
		defw		0, 100, 256, 112
		defb		0x44, 0, 0xC0
		; sun
		defb		0
		defw		200, 16, 24, 24
		defb		0xEE, 0, 0xC0	; color 14
		; ground: soil (color 2) + grass strip (color 3), top 168
		defb		0
		defw		0, 168, 256, 44
		defb		0x22, 0, 0xC0
		defb		0
		defw		0, 168, 256, 6
		defb		0x33, 0, 0xC0
		; building A body
		defb		0
		defw		16, 88, 48, 80
		defb		0x99, 0, 0xC0	; color 9
		; building A roof
		defb		0
		defw		12, 80, 56, 8
		defb		0x77, 0, 0xC0	; color 7
		; building A door
		defb		0
		defw		34, 140, 12, 28
		defb		0x88, 0, 0xC0	; color 8
		; building B body
		defb		0
		defw		88, 104, 40, 64
		defb		0x99, 0, 0xC0
		; building B roof
		defb		0
		defw		84, 96, 48, 8
		defb		0x77, 0, 0xC0
		; building C body
		defb		0
		defw		160, 96, 56, 72
		defb		0x88, 0, 0xC0
		; building C roof
		defb		0
		defw		156, 88, 64, 8
		defb		0x77, 0, 0xC0
		; windows (color 14)
		defb		0
		defw		28, 104, 8, 12
		defb		0xEE, 0, 0xC0
		defb		0
		defw		44, 104, 8, 12
		defb		0xEE, 0, 0xC0
		defb		0
		defw		28, 128, 8, 12
		defb		0xEE, 0, 0xC0
		defb		0
		defw		100, 120, 8, 12
		defb		0xEE, 0, 0xC0
		defb		0
		defw		112, 120, 8, 12
		defb		0xEE, 0, 0xC0
		defb		0
		defw		176, 112, 8, 12
		defb		0xEE, 0, 0xC0
		defb		0
		defw		192, 112, 8, 12
		defb		0xEE, 0, 0xC0
		defb		0
		defw		176, 136, 8, 12
		defb		0xEE, 0, 0xC0
		; weapon-shop stall between A and B (M9): awning over
		; the gap, a hanging sign, and the counter the keeper
		; stands behind (the keeper himself is a sprite)
		defb		0
		defw		64, 132, 24, 6
		defb		0xAA, 0, 0xC0	; color 10 (red)
		defb		0
		defw		82, 138, 4, 10
		defb		0xEE, 0, 0xC0	; color 14 (sign)
		defb		0
		defw		66, 156, 20, 12
		defb		0x88, 0, 0xC0	; color 8 (counter)
		defb		0xFF

; === Area 1: field (1536 dots). The M3.1 field (old world 256-1279)
; === shifted to local 0-1023, extended east to the cave mouth. =======
field_rects::
		; sky, upper band (color 5), six 256-dot chunks
		defb		0
		defw		0, 0, 256, 100
		defb		0x55, 0, 0xC0
		defb		0
		defw		256, 0, 256, 100
		defb		0x55, 0, 0xC0
		defb		0
		defw		512, 0, 256, 100
		defb		0x55, 0, 0xC0
		defb		0
		defw		768, 0, 256, 100
		defb		0x55, 0, 0xC0
		defb		0
		defw		1024, 0, 256, 100
		defb		0x55, 0, 0xC0
		defb		0
		defw		1280, 0, 256, 100
		defb		0x55, 0, 0xC0
		; sky, lower band (color 4)
		defb		0
		defw		0, 100, 256, 112
		defb		0x44, 0, 0xC0
		defb		0
		defw		256, 100, 256, 112
		defb		0x44, 0, 0xC0
		defb		0
		defw		512, 100, 256, 112
		defb		0x44, 0, 0xC0
		defb		0
		defw		768, 100, 256, 112
		defb		0x44, 0, 0xC0
		defb		0
		defw		1024, 100, 256, 112
		defb		0x44, 0, 0xC0
		defb		0
		defw		1280, 100, 256, 112
		defb		0x44, 0, 0xC0
		; clouds (color 6)
		defb		0
		defw		164, 30, 40, 10
		defb		0x66, 0, 0xC0
		defb		0
		defw		172, 22, 24, 8
		defb		0x66, 0, 0xC0
		defb		0
		defw		504, 44, 48, 10
		defb		0x66, 0, 0xC0
		defb		0
		defw		794, 26, 40, 10
		defb		0x66, 0, 0xC0
		defb		0
		defw		802, 18, 24, 8
		defb		0x66, 0, 0xC0
		defb		0
		defw		1250, 30, 40, 10
		defb		0x66, 0, 0xC0
		defb		0
		defw		1258, 22, 24, 8
		defb		0x66, 0, 0xC0
		; distant hill silhouettes (color 13)
		defb		0
		defw		214, 108, 150, 32
		defb		0xDD, 0, 0xC0
		defb		0
		defw		644, 100, 170, 36
		defb		0xDD, 0, 0xC0
		defb		0
		defw		1150, 104, 160, 40
		defb		0xDD, 0, 0xC0
		; terrain: soil (color 2) + grass strip (color 3) per segment,
		; matching seg_field in main.asm
		; 0-191, top 168
		defb		0
		defw		0, 168, 192, 44
		defb		0x22, 0, 0xC0
		defb		0
		defw		0, 168, 192, 6
		defb		0x33, 0, 0xC0
		; 192-239, top 160
		defb		0
		defw		192, 160, 48, 52
		defb		0x22, 0, 0xC0
		defb		0
		defw		192, 160, 48, 6
		defb		0x33, 0, 0xC0
		; 240-287, top 152
		defb		0
		defw		240, 152, 48, 60
		defb		0x22, 0, 0xC0
		defb		0
		defw		240, 152, 48, 6
		defb		0x33, 0, 0xC0
		; 288-335, top 144
		defb		0
		defw		288, 144, 48, 68
		defb		0x22, 0, 0xC0
		defb		0
		defw		288, 144, 48, 6
		defb		0x33, 0, 0xC0
		; 336-415, top 136 (hill 1 plateau)
		defb		0
		defw		336, 136, 80, 76
		defb		0x22, 0, 0xC0
		defb		0
		defw		336, 136, 80, 6
		defb		0x33, 0, 0xC0
		; 416-447, top 144
		defb		0
		defw		416, 144, 32, 68
		defb		0x22, 0, 0xC0
		defb		0
		defw		416, 144, 32, 6
		defb		0x33, 0, 0xC0
		; 448-479, top 152
		defb		0
		defw		448, 152, 32, 60
		defb		0x22, 0, 0xC0
		defb		0
		defw		448, 152, 32, 6
		defb		0x33, 0, 0xC0
		; 480-511, top 160
		defb		0
		defw		480, 160, 32, 52
		defb		0x22, 0, 0xC0
		defb		0
		defw		480, 160, 32, 6
		defb		0x33, 0, 0xC0
		; 512-575, top 168 (valley floor)
		defb		0
		defw		512, 168, 64, 44
		defb		0x22, 0, 0xC0
		defb		0
		defw		512, 168, 64, 6
		defb		0x33, 0, 0xC0
		; 576-607, top 160
		defb		0
		defw		576, 160, 32, 52
		defb		0x22, 0, 0xC0
		defb		0
		defw		576, 160, 32, 6
		defb		0x33, 0, 0xC0
		; 608-639, top 152
		defb		0
		defw		608, 152, 32, 60
		defb		0x22, 0, 0xC0
		defb		0
		defw		608, 152, 32, 6
		defb		0x33, 0, 0xC0
		; 640-767, top 128 (hill 2, 24-dot step at 640)
		defb		0
		defw		640, 128, 128, 84
		defb		0x22, 0, 0xC0
		defb		0
		defw		640, 128, 128, 6
		defb		0x33, 0, 0xC0
		; 768-799, top 136
		defb		0
		defw		768, 136, 32, 76
		defb		0x22, 0, 0xC0
		defb		0
		defw		768, 136, 32, 6
		defb		0x33, 0, 0xC0
		; 800-831, top 144
		defb		0
		defw		800, 144, 32, 68
		defb		0x22, 0, 0xC0
		defb		0
		defw		800, 144, 32, 6
		defb		0x33, 0, 0xC0
		; 832-863, top 152
		defb		0
		defw		832, 152, 32, 60
		defb		0x22, 0, 0xC0
		defb		0
		defw		832, 152, 32, 6
		defb		0x33, 0, 0xC0
		; 864-895, top 160
		defb		0
		defw		864, 160, 32, 52
		defb		0x22, 0, 0xC0
		defb		0
		defw		864, 160, 32, 6
		defb		0x33, 0, 0xC0
		; 896-1087, top 168 (east plain)
		defb		0
		defw		896, 168, 192, 44
		defb		0x22, 0, 0xC0
		defb		0
		defw		896, 168, 192, 6
		defb		0x33, 0, 0xC0
		; 1088-1135, top 160
		defb		0
		defw		1088, 160, 48, 52
		defb		0x22, 0, 0xC0
		defb		0
		defw		1088, 160, 48, 6
		defb		0x33, 0, 0xC0
		; 1136-1183, top 152
		defb		0
		defw		1136, 152, 48, 60
		defb		0x22, 0, 0xC0
		defb		0
		defw		1136, 152, 48, 6
		defb		0x33, 0, 0xC0
		; 1184-1231, top 144
		defb		0
		defw		1184, 144, 48, 68
		defb		0x22, 0, 0xC0
		defb		0
		defw		1184, 144, 48, 6
		defb		0x33, 0, 0xC0
		; 1232-1279, top 152
		defb		0
		defw		1232, 152, 48, 60
		defb		0x22, 0, 0xC0
		defb		0
		defw		1232, 152, 48, 6
		defb		0x33, 0, 0xC0
		; 1280-1327, top 160
		defb		0
		defw		1280, 160, 48, 52
		defb		0x22, 0, 0xC0
		defb		0
		defw		1280, 160, 48, 6
		defb		0x33, 0, 0xC0
		; 1328-1407, top 168 (second valley)
		defb		0
		defw		1328, 168, 80, 44
		defb		0x22, 0, 0xC0
		defb		0
		defw		1328, 168, 80, 6
		defb		0x33, 0, 0xC0
		; 1408-1455, top 160
		defb		0
		defw		1408, 160, 48, 52
		defb		0x22, 0, 0xC0
		defb		0
		defw		1408, 160, 48, 6
		defb		0x33, 0, 0xC0
		; 1456-1487, top 152
		defb		0
		defw		1456, 152, 32, 60
		defb		0x22, 0, 0xC0
		defb		0
		defw		1456, 152, 32, 6
		defb		0x33, 0, 0xC0
		; 1488-1511, top 160
		defb		0
		defw		1488, 160, 24, 52
		defb		0x22, 0, 0xC0
		defb		0
		defw		1488, 160, 24, 6
		defb		0x33, 0, 0xC0
		; 1512-1535, top 168 (cave mouth flat)
		defb		0
		defw		1512, 168, 24, 44
		defb		0x22, 0, 0xC0
		defb		0
		defw		1512, 168, 24, 6
		defb		0x33, 0, 0xC0
		; trees: trunk (color 8) + leaves (color 3)
		defb		0
		defw		52, 150, 6, 18
		defb		0x88, 0, 0xC0
		defb		0
		defw		44, 134, 22, 16
		defb		0x33, 0, 0xC0
		defb		0
		defw		370, 118, 6, 18
		defb		0x88, 0, 0xC0
		defb		0
		defw		362, 102, 22, 16
		defb		0x33, 0, 0xC0
		defb		0
		defw		550, 150, 6, 18
		defb		0x88, 0, 0xC0
		defb		0
		defw		542, 134, 22, 16
		defb		0x33, 0, 0xC0
		defb		0
		defw		908, 150, 6, 18
		defb		0x88, 0, 0xC0
		defb		0
		defw		900, 134, 22, 16
		defb		0x33, 0, 0xC0
		defb		0
		defw		1006, 150, 6, 18
		defb		0x88, 0, 0xC0
		defb		0
		defw		998, 134, 22, 16
		defb		0x33, 0, 0xC0
		defb		0
		defw		1246, 126, 6, 18
		defb		0x88, 0, 0xC0
		defb		0
		defw		1238, 110, 22, 16
		defb		0x33, 0, 0xC0
		; rocks (color 13)
		defb		0
		defw		164, 160, 14, 8
		defb		0xDD, 0, 0xC0
		defb		0
		defw		724, 120, 14, 8
		defb		0xDD, 0, 0xC0
		defb		0
		defw		404, 128, 12, 8
		defb		0xDD, 0, 0xC0
		defb		0
		defw		1350, 160, 14, 8
		defb		0xDD, 0, 0xC0
		; flowers
		defb		0
		defw		94, 162, 4, 4
		defb		0xEE, 0, 0xC0	; color 14
		defb		0
		defw		444, 138, 4, 4
		defb		0xAA, 0, 0xC0	; color 10
		defb		0
		defw		944, 162, 4, 4
		defb		0xEE, 0, 0xC0
		defb		0
		defw		1200, 138, 4, 4
		defb		0xAA, 0, 0xC0
		defb		0xFF

; === Area 2: Wind Cave (1024 dots). Black dark, rock ceiling with
; === stalactites, rock floor matching seg_cave, crystals. ============
cave_rects::
		; darkness (color 1), four chunks x two bands
		defb		0
		defw		0, 0, 256, 106
		defb		0x11, 0, 0xC0
		defb		0
		defw		256, 0, 256, 106
		defb		0x11, 0, 0xC0
		defb		0
		defw		512, 0, 256, 106
		defb		0x11, 0, 0xC0
		defb		0
		defw		768, 0, 256, 106
		defb		0x11, 0, 0xC0
		defb		0
		defw		0, 106, 256, 106
		defb		0x11, 0, 0xC0
		defb		0
		defw		256, 106, 256, 106
		defb		0x11, 0, 0xC0
		defb		0
		defw		512, 106, 256, 106
		defb		0x11, 0, 0xC0
		defb		0
		defw		768, 106, 256, 106
		defb		0x11, 0, 0xC0
		; rock ceiling band (color 8)
		defb		0
		defw		0, 0, 256, 18
		defb		0x88, 0, 0xC0
		defb		0
		defw		256, 0, 256, 18
		defb		0x88, 0, 0xC0
		defb		0
		defw		512, 0, 256, 18
		defb		0x88, 0, 0xC0
		defb		0
		defw		768, 0, 256, 18
		defb		0x88, 0, 0xC0
		; stalactites (color 13)
		defb		0
		defw		60, 18, 10, 22
		defb		0xDD, 0, 0xC0
		defb		0
		defw		210, 18, 8, 16
		defb		0xDD, 0, 0xC0
		defb		0
		defw		350, 18, 12, 28
		defb		0xDD, 0, 0xC0
		defb		0
		defw		520, 18, 9, 18
		defb		0xDD, 0, 0xC0
		defb		0
		defw		700, 18, 11, 24
		defb		0xDD, 0, 0xC0
		defb		0
		defw		880, 18, 8, 15
		defb		0xDD, 0, 0xC0
		defb		0
		defw		960, 18, 10, 20
		defb		0xDD, 0, 0xC0
		; terrain: rock body (color 8) + rock strip (color 13)
		; per segment, matching seg_cave in main.asm
		; 0-159, top 168
		defb		0
		defw		0, 168, 160, 44
		defb		0x88, 0, 0xC0
		defb		0
		defw		0, 168, 160, 6
		defb		0xDD, 0, 0xC0
		; 160-223, top 160
		defb		0
		defw		160, 160, 64, 52
		defb		0x88, 0, 0xC0
		defb		0
		defw		160, 160, 64, 6
		defb		0xDD, 0, 0xC0
		; 224-287, top 152
		defb		0
		defw		224, 152, 64, 60
		defb		0x88, 0, 0xC0
		defb		0
		defw		224, 152, 64, 6
		defb		0xDD, 0, 0xC0
		; 288-351, top 144
		defb		0
		defw		288, 144, 64, 68
		defb		0x88, 0, 0xC0
		defb		0
		defw		288, 144, 64, 6
		defb		0xDD, 0, 0xC0
		; 352-415, top 152
		defb		0
		defw		352, 152, 64, 60
		defb		0x88, 0, 0xC0
		defb		0
		defw		352, 152, 64, 6
		defb		0xDD, 0, 0xC0
		; 416-479, top 160
		defb		0
		defw		416, 160, 64, 52
		defb		0x88, 0, 0xC0
		defb		0
		defw		416, 160, 64, 6
		defb		0xDD, 0, 0xC0
		; 480-607, top 168 (cave valley)
		defb		0
		defw		480, 168, 128, 44
		defb		0x88, 0, 0xC0
		defb		0
		defw		480, 168, 128, 6
		defb		0xDD, 0, 0xC0
		; 608-671, top 152 (16-dot step up at 608: jump)
		defb		0
		defw		608, 152, 64, 60
		defb		0x88, 0, 0xC0
		defb		0
		defw		608, 152, 64, 6
		defb		0xDD, 0, 0xC0
		; 672-735, top 136 (16-dot step up at 672: jump)
		defb		0
		defw		672, 136, 64, 76
		defb		0x88, 0, 0xC0
		defb		0
		defw		672, 136, 64, 6
		defb		0xDD, 0, 0xC0
		; 736-799, top 152
		defb		0
		defw		736, 152, 64, 60
		defb		0x88, 0, 0xC0
		defb		0
		defw		736, 152, 64, 6
		defb		0xDD, 0, 0xC0
		; 800-863, top 160
		defb		0
		defw		800, 160, 64, 52
		defb		0x88, 0, 0xC0
		defb		0
		defw		800, 160, 64, 6
		defb		0xDD, 0, 0xC0
		; 864-1023, top 168 (exit flat)
		defb		0
		defw		864, 168, 160, 44
		defb		0x88, 0, 0xC0
		defb		0
		defw		864, 168, 160, 6
		defb		0xDD, 0, 0xC0
		; stalagmites (color 13)
		defb		0
		defw		120, 152, 10, 16
		defb		0xDD, 0, 0xC0
		defb		0
		defw		520, 154, 8, 14
		defb		0xDD, 0, 0xC0
		defb		0
		defw		700, 122, 9, 14
		defb		0xDD, 0, 0xC0
		defb		0
		defw		940, 156, 10, 12
		defb		0xDD, 0, 0xC0
		; crystals
		defb		0
		defw		300, 136, 6, 8
		defb		0xEE, 0, 0xC0	; color 14
		defb		0
		defw		640, 144, 6, 8
		defb		0xEE, 0, 0xC0
		defb		0
		defw		760, 146, 6, 6
		defb		0xAA, 0, 0xC0	; color 10
		defb		0xFF

; === Area 3: Twilight Tower (768 dots). Stone interior, windows,
; === pillars, boss door at the east end (the boss itself is M8). ====
tower_rects::
		; wall (color 8), three chunks x two bands
		defb		0
		defw		0, 0, 256, 106
		defb		0x88, 0, 0xC0
		defb		0
		defw		256, 0, 256, 106
		defb		0x88, 0, 0xC0
		defb		0
		defw		512, 0, 256, 106
		defb		0x88, 0, 0xC0
		defb		0
		defw		0, 106, 256, 106
		defb		0x88, 0, 0xC0
		defb		0
		defw		256, 106, 256, 106
		defb		0x88, 0, 0xC0
		defb		0
		defw		512, 106, 256, 106
		defb		0x88, 0, 0xC0
		; beams (color 13)
		defb		0
		defw		0, 60, 256, 6
		defb		0xDD, 0, 0xC0
		defb		0
		defw		256, 60, 256, 6
		defb		0xDD, 0, 0xC0
		defb		0
		defw		512, 60, 256, 6
		defb		0xDD, 0, 0xC0
		defb		0
		defw		0, 120, 256, 6
		defb		0xDD, 0, 0xC0
		defb		0
		defw		256, 120, 256, 6
		defb		0xDD, 0, 0xC0
		defb		0
		defw		512, 120, 256, 6
		defb		0xDD, 0, 0xC0
		; windows, evening light (color 14)
		defb		0
		defw		60, 24, 20, 30
		defb		0xEE, 0, 0xC0
		defb		0
		defw		300, 24, 20, 30
		defb		0xEE, 0, 0xC0
		defb		0
		defw		540, 24, 20, 30
		defb		0xEE, 0, 0xC0
		; pillars (color 13)
		defb		0
		defw		150, 66, 16, 102
		defb		0xDD, 0, 0xC0
		defb		0
		defw		390, 66, 16, 102
		defb		0xDD, 0, 0xC0
		defb		0
		defw		630, 66, 16, 102
		defb		0xDD, 0, 0xC0
		; terrain: stone body (color 13) + light strip (color 15)
		; per segment, matching seg_tower in main.asm
		; 0-255, top 168
		defb		0
		defw		0, 168, 256, 44
		defb		0xDD, 0, 0xC0
		defb		0
		defw		0, 168, 256, 6
		defb		0xFF, 0, 0xC0
		; 256-319, top 160
		defb		0
		defw		256, 160, 64, 52
		defb		0xDD, 0, 0xC0
		defb		0
		defw		256, 160, 64, 6
		defb		0xFF, 0, 0xC0
		; 320-383, top 152
		defb		0
		defw		320, 152, 64, 60
		defb		0xDD, 0, 0xC0
		defb		0
		defw		320, 152, 64, 6
		defb		0xFF, 0, 0xC0
		; 384-447, top 144
		defb		0
		defw		384, 144, 64, 68
		defb		0xDD, 0, 0xC0
		defb		0
		defw		384, 144, 64, 6
		defb		0xFF, 0, 0xC0
		; 448-511, top 152
		defb		0
		defw		448, 152, 64, 60
		defb		0xDD, 0, 0xC0
		defb		0
		defw		448, 152, 64, 6
		defb		0xFF, 0, 0xC0
		; 512-575, top 160
		defb		0
		defw		512, 160, 64, 52
		defb		0xDD, 0, 0xC0
		defb		0
		defw		512, 160, 64, 6
		defb		0xFF, 0, 0xC0
		; 576-767, top 168 (boss door flat)
		defb		0
		defw		576, 168, 192, 44
		defb		0xDD, 0, 0xC0
		defb		0
		defw		576, 168, 192, 6
		defb		0xFF, 0, 0xC0
		; boss door: frame (color 7) + dark door (color 1)
		defb		0
		defw		716, 100, 44, 68
		defb		0x77, 0, 0xC0
		defb		0
		defw		722, 106, 32, 62
		defb		0x11, 0, 0xC0
		defb		0xFF
