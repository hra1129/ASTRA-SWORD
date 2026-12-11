; =============================================================================
;	ASTRA SWORD (provisional title) - bank 2 data (ASCII8).
;	Mapped at 0x8000-0x9FFF by writing bank number 2 to 0x7000.
;	All data here is original.
;
;	VER 1.2: the rectangle tables are gone. Bank 2 now holds
;	the background tile tables used by the tile painter and
;	the column physics (see gen_tiles.py / gen_maps.py):
;	  0x8000  "RPG1" signature
;	  0x8004  tile_attr: 256 bytes, bit0 = solid (terrain)
;	  0x8104  tile_flat: 256 bytes, 0xFF = patterned tile
;	          (drawn with HMMM), otherwise the HMMV palette
;	          index of a flat tile (SCREEN 8 / EPAL=1).
;	  0x8204  pal_data: 768 bytes, the 256-entry EPAL
;	          palette (R, G, B triples), uploaded at boot.
;	The tile graphics live in banks 4/5 and the maps in
;	banks 6/7, assembled by build_rom.py from the
;	generator output.
; =============================================================================

		org			0x8000

		defb		"RPG1"			; signature (structural verification)

		include		"tile_tables.inc"
		include		"palette.inc"
