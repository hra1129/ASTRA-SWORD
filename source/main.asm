; =============================================================================
;	ASTRA SWORD (provisional title) - original side-view action RPG
;	Milestone 9: the weapon shop, the enemy HP system and
;	the balance pass (SPEC2 section 4) -- a stall shop
;	between buildings A and B sells sword upgrades (the
;	blade colour follows the level) and Life Herbs, enemies
;	gain per-type HP with a hit-flash / no-rehit window,
;	and VALG's HP is finalised at 20 (see PROGRESS.md for
;	the economy arithmetic: 280 G on one pass through the
;	areas, 780 G with the boss, against 1800 G of goods --
;	everything is buyable only with revisit farming, and
;	nothing can soft-lock).
;	Milestone 8: the boss fight and the ending (SPEC2) --
;	VALG the Shadow Eater King waits behind the door at the
;	top of the Twilight Tower: a 32x32 sprite (four mode 3
;	tiles) with its own state machine (walk / wind-up / slash
;	/ rest, a leap that lands shockwaves, a faster phase 2
;	below half HP), its own BGM song, a sealed arena, and the
;	dawn ending screen (WK_STATE = 2) after game_clear.
;	M8 also fixes the mode 3 pattern-sheet addressing in
;	write_tile (pattern number = PY*16 + PX) and moves the
;	flappy / dashhorn tiles into the free PY=15 band
;	(patterns 240 / 241); see PROGRESS.md for the latent
;	M7 bug this repairs.
;	Milestone 7: area system (SPEC2) -- the single world is
;	generalised into four areas (town 256 / field 1536 / cave
;	1024 / tower 768), each with its own rectangle table (bank 2
;	directory), segment table, enemy placement and BGM song;
;	walking off an area edge switches to the neighbour area.
;	Two new enemy types join the M4 patrol type: the flying
;	Flappy (sine-wave flight) and the Dashhorn (wind-up charge).
;	On top of the M6 base (SPEC v2 framework: title screen,
;	game-over choice window, SRAM save / load), the M5 base
;	(town NPC / inn, message window, PSG sound effects, OPLL
;	BGM), the M4 base (sword attack, HP / gold, sprite HUD)
;	and the M3.1 base (world coordinates, camera, hardware
;	horizontal scroll (SP2 two-page ring), terrain, building
;	body/roof boxes).
;	ASCII8 mapper: this file is assembled for 0x4000-0x7FFF and split
;	into bank 0 (0x4000-0x5FFF) and bank 1 (0x6000-0x7FFF) at build time.
;	All graphics, names and data in this project are original.
;
;	Scroll method (see SPEC section 3): R#25 SP2 = 1 makes VRAM
;	pages 0+1 a 512-dot ring buffer for the horizontal hardware
;	scroll (R#26/R#27). Re-measurement on the fork (M3.1) showed
;	multi-page scrolling is only active while R#2 selects an odd
;	page, so R#2 stays at page 1; the ring order is page 0 then
;	page 1. The camera moves in 1-dot steps (no quantization);
;	64-dot chunks of the world are drawn into the ring ahead of
;	the window from the world rectangle table (HMMV). Sprites do
;	not follow hardware scroll (measured), so the sprite X is
;	worldX - camX. The fork's renderer applies the R#27 fine bits
;	as a +f dot image shift instead of a window offset, so the
;	register value written is s = cam512 + 2 * ((-cam512) mod 8),
;	which makes the effective displacement exactly -cam on the
;	fork (evidence in PROGRESS.md). On a pure window-semantics
;	VDP the correct value would be s = cam512; see SPEC section 3.
; =============================================================================

		include		"msx.asm"
		include		"map_layout.inc"	; VER 1.2: tile map layout (gen_maps.py)
		include		"data_tables.inc"	; VER 1.4: bank-2 data addresses (from data.sym)
		include		"pic_tables.inc"	; VER 1.6: picture banks / title palette indices (gen_pictures.py)

; -----------------------------------------------------------------------------
;	Work area (page 3 RAM). zma's SPACE emits bytes into the file,
;	so RAM addresses are defined as constants instead.
; -----------------------------------------------------------------------------
WK_PLAYER_X		:= 0xC000		; player world X, low byte
WK_PLAYER_XH	:= 0xC001		; player world X, high byte
WK_PLAYER_Y		:= 0xC002		; sprite attribute Y (top line - 1)
WK_PLAYER_VY	:= 0xC003		; signed byte
WK_ON_GROUND	:= 0xC004		; 1 = supported (terrain, ground or a roof top)
WK_FACING		:= 0xC005		; 0 = right, 1 = left (drives RVX)
WK_KEYS			:= 0xC006		; SNSMAT row 8 snapshot (move routines clobber C)
WK_TMP_TOP		:= 0xC007		; scratch: top in the landing test
WK_CAMX			:= 0xC008		; camera X (world), low byte
WK_CAMXH		:= 0xC009		; camera X, high byte
WK_RING_FROM	:= 0xC00A		; ring holds world X from here (u16)
WK_RING_TO		:= 0xC00C		; ring holds world X up to here (u16)
WK_NEED			:= 0xC00E		; scratch: needed ring edge (u16)
WK_FRAME		:= 0xC012		; frame counter (debug/verification)
WK_CAND			:= 0xC014		; candidate world X in move routines (u16)

; M4: combat and status
WK_HP			:= 0xC050		; player HP (0..HP_MAX)
WK_GOLD			:= 0xC052		; gold (u16, 0..9999)
WK_ATK_T		:= 0xC054		; attack frames remaining (sword hitbox active)
WK_INV_T		:= 0xC055		; invincibility frames remaining after a hit
WK_KEYS5		:= 0xC056		; SNSMAT row 5 snapshot (bit5 = X key)
WK_DIG			:= 0xC058		; HUD digits: HP tens/ones, gold 1000/100/10/1

; M5: NPC / message state
WK_MSG			:= 0xC05E		; 1 = inn message window is open
WK_KEYS_PREV	:= 0xC05F		; previous frame SNSMAT row 8 (edge detect)
WK_KEYS5_PREV	:= 0xC094		; previous frame SNSMAT row 5 (edge detect)

; M5: sound state (PSG sound effects + OPLL BGM sequencer)
WK_SE_ID		:= 0xC130		; active sound effect id (0 = none)
WK_SE_PTR		:= 0xC131		; SE frame data pointer (u16)
WK_BGM_SONG		:= 0xC133		; current BGM song (0 = town, 1 = field)
WK_BGM_PEND		:= 0xC134		; song to switch to at loop end (0xFF = none)
WK_BGM_DIV		:= 0xC135		; frames counted toward the next step
WK_BGM_STEP		:= 0xC136		; current step inside the song loop
WK_BGM_LEN		:= 0xC137		; steps per loop of the current song
WK_BGM_TEMPO	:= 0xC138		; frames per step of the current song
WK_BGM_PTRM		:= 0xC139		; melody data pointer (u16)
WK_BGM_PTRB		:= 0xC13B		; bass data pointer (u16)
WK_BGM_PTRP		:= 0xC13D		; pad data pointer (u16)
WK_BGM_HI		:= 0xC13F		; per-channel F-hi/block shadow (3 bytes)
WK_SND_CH		:= 0xC142		; scratch: BGM channel being processed

; M5: message window scratch
WK_MSG_Y		:= 0xC143		; row being written
WK_MSG_RING		:= 0xC144		; ring write cursor (u16)
WK_MSG_CNT		:= 0xC146		; bytes left in the current run
WK_MSG_SRC		:= 0xC147		; run source pointer (u16)
WK_MSG_SEG		:= 0xC149		; current segment length / scratch
WK_MSG_EBYTE	:= 0xC14A		; left edge byte value (camera-parity dependent)
WK_MSG_ROW		:= 0xC14B		; glyph row inside msg_build_text_row
WK_MSG_OFF		:= 0xC14C		; text dot offset inside the first buffer byte
WK_MSG_GLYPH	:= 0xC14D		; glyph row bits being plotted
WK_MSG_CI		:= 0xC14E		; character index inside msg_build_text_row
WK_MSG_TPTR		:= 0xC14F		; message text pointer (u16)
WK_MSG_POS		:= 0xC151		; dot position inside msg_build_text_row
WK_MSG_LAST		:= 0xC153		; last chunk to redraw in msg_restore (u16)
WK_MSG_EBYTE2	:= 0xC155		; right edge byte value
WK_MSG_TROW		:= 0xC156		; text row counter inside msg_draw
WK_SE_MIX		:= 0xC157		; mixer value of the active effect (rewritten
								; every frame: BIOS GTTRIG also writes R7)
WK_MSGBUF		:= 0xC600		; message/title row buffer (256 bytes,
								; SCREEN 8: one byte per dot; moved
								; out of the crowded C1xx block)

; M6: game framework / SRAM save state
WK_MSG_MODE		:= 0xC010		; message window mode (0 = inn, 1 = game over)
WK_INHIBIT		:= 0xC011		; 1 = title/respawn confirm press not yet released
WK_MSG_TEXT		:= 0xC208		; current message window text pointer (u16)
WK_SAVE_CLEAR	:= 0xC20A		; clear flag of the save found at the title
WK_TXT_BG		:= 0xC20B		; title text row background byte
WK_STORY		:= 0xC20C		; VER 1.6: story flags (bit0 = challenger heard, bit1 = Bane Orb held); saved at +13
WK_MSG_CHAIN	:= 0xC20D		; VER 1.6: message chain pointer (u16, 0 = none)
WK_TXT_TRANS	:= 0xC20F		; VER 1.6: tt_text transparent mode (1 = keep the picture under the glyphs)
WK_TXT_COL		:= 0xC096		; title text color nibble
WK_TXT_SCALE	:= 0xC013		; title text scale (1 or 2)
WK_STICK_PREV	:= 0xC097		; previous GTSTCK value (bit7 = trigger A was down)
WK_STATE		:= 0xC158		; 0 = title screen, 1 = in game
WK_TSEL			:= 0xC159		; title cursor (0 = NEW GAME, 1 = CONTINUE)
WK_SAVE_OK		:= 0xC15A		; 1 = a valid save record exists
WK_SRAM_OK		:= 0xC15B		; 1 = cartridge SRAM answered the boot probe
WK_HPMAX		:= 0xC15C		; current maximum HP (HP_MAX at a new game)
WK_SWORD_LV		:= 0xC15D		; sword level (0 = Lv1 .. 3 = Lv4)
WK_FLAGS		:= 0xC15E		; progress flags (SPEC2 section 5)
WK_CLEAR		:= 0xC15F		; 1 = the game has been cleared
WK_SAVBUF		:= 0xC1E8		; save record staging buffer (32 bytes)

; VER 1.4: exploration state (SPEC2 section 13). The RNG is
; a 16-bit LFSR (polynomial 0xB400) seeded from WK_FRAME at
; start_game and stirred at every load_area, so a fresh
; power-on never replays the same flappy pattern; a test
; harness may poke WK_RNG with a known value to make the
; sequence deterministic from that point on.
WK_RNG			:= 0xC160		; LFSR state (u16)
WK_CHEST_OPEN	:= 0xC162		; chest opened bitmask (save record +12)
WK_CH_IDX		:= 0xC163		; chest index of this area (0xFF = none)
WK_CH_X			:= 0xC164		; its world X (u16)
WK_CH_TOP		:= 0xC166		; its ground top
WK_CH_OPEN		:= 0xC16A		; its opened flag (mask value, 0 = shut)
WK_DASH_TRG		:= 0xC167		; dash trigger distance of the kind
								; being updated (dash_move parameter)
WK_DASH_SPD		:= 0xC168		; dash charge speed (same)
WK_WARP			:= 0xC169		; pending warp (warp_table index + 1)
WK_CHEST_STR	:= 0xC170		; composed chest message text (24 bytes)
WK_FLAP_BASE	:= 0xC3A0		; flappy base ranges: 8 slots x (min, max)

; VER 1.5: feel / presentation state (SPEC2 section 14).
WK_KB_T			:= 0xC16B		; knockback frames remaining after a hit
WK_KB_DIR		:= 0xC16C		; knockback direction (0 = right, 1 = left,
								; same convention as WK_FACING)
WK_DMG_X		:= 0xC16D		; world X anchor of the damage source
								; (u16; set by every apply_damage caller)
WK_WARP_ANIM	:= 0xC16F		; field-path warp animation frames left
								; (0 = not animating)
WK_WARP_KEY		:= 0xC093		; key of the pending warp (0 = UP / away,
								; 1 = DOWN / toward); set by try_warp
WK_WARP_MG		:= 0xC396		; player magnification during the warp
								; animation (mode 3 MGX / MGY value)
WK_ANIM_PH		:= 0xC395		; last background-animation phase key
WK_ANIM_COL		:= 0xC397		; VER 1.5.1: animator sweep cursor (0xFF = idle)
WK_ANIM_BUD		:= 0xC398		; VER 1.5.1: animator columns left this frame
WK_ANIM_END		:= 0xC39A		; last ring column of the animator scan
WK_ANIM_TMP		:= 0xC39B		; animator / warp-emit scratch byte
; VER 1.5.2: distributed ring painter state (SPEC2 section 16).
; The painter extends the ring one column at a time, a few
; cells per frame, instead of VER 1.5.1's 64-dot chunk bursts.
WK_PNT_RC		:= 0xC03A		; right-edge column being painted
								; (0xFF = none)
WK_PNT_RR		:= 0xC03B		; its next row (paints bottom-up:
								; 26 down to 0)
WK_PNT_LC		:= 0xC03C		; left-edge column being painted
								; (0xFF = none)
WK_PNT_LR		:= 0xC03D		; its next row (paints top-down:
								; 0 up to 26)
WK_PNT_BUD		:= 0xC03E		; painter cells left this frame
WK_ANIM_TGT		:= 0xC800		; per-tile animation targets (256 bytes:
WK_ANIM_COLS	:= 0xCA00		; VER 1.5.2: this area's animated
								; columns, ascending (<= 192 bytes)
WK_ANIM_NCOLS	:= 0xCAC0		; VER 1.5.2: animated column count
WK_ANIM_IDX		:= 0xCAC1		; VER 1.5.2: sweep index into
								; WK_ANIM_COLS (0xFF = parked)
WK_ANIM_FIRST	:= 0xCAC2		; VER 1.5.2: ring first column (frame)
WK_ANIM_LAST	:= 0xCAC3		; VER 1.5.2: ring last column (frame)
								; 0 = static, else the tile to copy
								; over cells showing the index tile;
								; at phase 0 the target is the base
								; tile itself, which restores it)

WK_SHOP_ITEM	:= 0xC070		; M9: shop cursor (0 = sword, 1 = herb)
WK_SHOP_DENY	:= 0xC071		; M9: 1 = the "NOT ENOUGH GOLD." line is up
WK_TINT			:= 0xC072		; M9: sword tint target colour
WK_TINT_PAT		:= 0xC073		; M9: pattern number being tint-written

; VER 1.2: tile map state and the generalised boss state.
WK_MAPBANK		:= 0xC074		; ROM bank of the current area's tile map
WK_MAPPTR		:= 0xC075		; map address in the 0x8000 window (u16)
WK_COLS			:= 0xC077		; area width in tile columns
WK_COLIDX		:= 0xC091		; scratch: column index in terrain queries
WK_BOSS_KIND	:= 0xC078		; 0 = VALG (mid-boss), 1 = NULGARDE (final)
WK_ARENA_MIN	:= 0xC079		; player seal while the boss fight runs (u16)
WK_ARENA_MAX	:= 0xC07B		; (u16)
WK_AMIN15		:= 0xC092		; WK_ARENA_MIN - 15 (wave despawn bound, u16)
WK_BMIN_X		:= 0xC07D		; boss body clamp (u16)
WK_BMAX_X		:= 0xC07F		; (u16)
WK_BOSS_PH2		:= 0xC081		; phase 2 at or below this HP
WK_BOSS_GOLDW	:= 0xC082		; gold paid by this boss (u16)
WK_BOSS_SPD1	:= 0xC084		; walk / drift speeds, phase 1 / 2
WK_BOSS_SPD2	:= 0xC085
WK_BOSS_WU1		:= 0xC086		; wind-up frames, phase 1 / 2
WK_BOSS_WU2		:= 0xC087
WK_BOSS_RS1		:= 0xC088		; rest frames, phase 1 / 2
WK_BOSS_RS2		:= 0xC089
WK_BOSS_LR1		:= 0xC08A		; landing rest frames, phase 1 / 2
WK_BOSS_LR2		:= 0xC08B
WK_BOSS_ALT		:= 0xC08C		; NULGARDE: leap / cast alternation toggle
WK_WAVEA_Y		:= 0xC08D		; per-slot projectile attribute Y
WK_WAVEB_Y		:= 0xC08E
WK_WAVEA_T		:= 0xC08F		; per-slot projectile pattern (wave / bolt)
WK_WAVEB_T		:= 0xC090
WK_COLBUF		:= 0xC37A		; one map column, 27 cells (VER 1.2)
WK_COLTOP		:= 0xC400		; per-column first-solid top (192 bytes)
WK_STAGE		:= 0xC500		; staged sprite tile from bank 3 (128 bytes)
SPRT_BANK		:= 3			; ROM bank of the VER 1.2 sprite tiles

; M7: area system state. The current area's descriptor (see
; area_table) is expanded into these variables by load_area;
; every former WORLD_W / CAM_MAX constant use reads them.
WK_AREA			:= 0xC016		; current area id (0 town, 1 field,
								; 2 cave, 3 tower)
WK_WORLD_W		:= 0xC017		; area width in dots (u16)
WK_WMAX_X		:= 0xC019		; WK_WORLD_W - 16 (u16)
WK_CAM_MAX		:= 0xC01B		; WK_WORLD_W - 256 (u16, 0 if narrower)
WK_RECTPTR		:= 0xC01D		; area rect table pointer (bank 2)
WK_SEGPTR		:= 0xC099		; area segment table pointer
WK_EXIT			:= 0xC06D		; pending area exit (0 none, 1 east, 2 west)
WK_EN_COUNT		:= 0xC06E		; living placement count of this area
WK_BGM_DESIRED	:= 0xC06F		; song the current area wants (bgm_update)

; M4: enemy state, ENEMY_MAX records of 16 bytes (M7 layout):
; +0 X (u16), +2 attribute Y, +3 type (0 moco, 1 flappy,
; 2 dashhorn; VER 1.4: 3 guardian, 4 elder flappy, 5 strong
; dashhorn), +4 min X (u16), +6 max X (u16), +8 ground top,
; +9 aux1 (flappy: base Y; dashhorn: state), +10 aux2 (flappy:
; phase; dashhorn: timer), +11 dir (0 = right, 1 = left),
; +12 HP, +13 hit-flash / brief invincibility timer (M9),
; +14 alive (0/1), +15 flappy turnaround countdown (VER 1.4)
WK_EN_STATE		:= 0xC210
WK_EN_I			:= 0xC098		; enemy loop index / init scratch

WK_SATBUF		:= 0xCB00		; mode 3 attribute build buffer (29 planes x 8;
								; VER 1.6: moved from 0xC290 -- 27 planes ended at
								; 0xC368 = WK_BOSS_ACT, so planes 27/28 had no room)

; M8: boss fight state, right after the SAT build buffer.
WK_BOSS_ACT		:= 0xC368		; 0 dormant, 1 fighting, 2 dying
WK_BOSS_X		:= 0xC369		; boss world X (u16, left edge of the 32-dot body)
WK_BOSS_Y		:= 0xC36B		; boss attribute Y (top); grounded = BOSS_TOP_Y
WK_BOSS_VY		:= 0xC36C		; signed vertical speed while airborne
WK_BOSS_HP		:= 0xC36D		; boss hit points
WK_BOSS_STATE	:= 0xC36E		; 0 walk, 1 wind-up, 2 swing, 3 rest, 4 airborne
WK_BOSS_T		:= 0xC36F		; state timer (walk: frames since state entry)
WK_BOSS_DIR		:= 0xC370		; facing: 0 = right, 1 = left
WK_BOSS_INV		:= 0xC371		; frames of post-hit invincibility (blink)
WK_BOSS_JT		:= 0xC372		; frames until the next leap is allowed
WK_BOSS_PEND	:= 0xC373		; 1 = the fight starts when the door text closes
WK_WAVEA_X		:= 0xC374		; shockwave A world X (u16; 0xFFFF = inactive)
WK_WAVEA_DIR	:= 0xC376		; 0 = right, 1 = left
WK_WAVEB_X		:= 0xC377		; shockwave B world X (u16; 0xFFFF = inactive)
WK_WAVEB_DIR	:= 0xC379		; 0 = right, 1 = left

; slice drawing scratch
WK_SL_X0		:= 0xC020		; slice world start X (u16)
WK_SL_W			:= 0xC022		; slice width (u16)
WK_SL_CAM		:= 0xC024		; camera of the window the slice belongs to (u16)
WK_SL_PAGE		:= 0xC026		; target page (0/1)
WK_TBLPTR		:= 0xC028		; world rect table pointer (u16)
WK_R_RX			:= 0xC02A		; rect world X (u16)
WK_R_RW			:= 0xC02C		; rect width (u16)
WK_R_RY			:= 0xC02E		; rect Y
WK_R_RH			:= 0xC02F		; rect height
WK_R_COL		:= 0xC030		; rect color byte
WK_IX0			:= 0xC032		; clipped world start (u16)
WK_IX1			:= 0xC034		; clipped world end (u16)
WK_T1			:= 0xC036		; scratch u16
WK_T2			:= 0xC038		; scratch u16
WK_CMDBUF		:= 0xC040		; VDP command parameter block (16 bytes)

; terrain query scratch
WK_Q_X			:= 0xC060		; query range start X (u16)
WK_Q_TBL		:= 0xC062		; segment table pointer (u16)
WK_Q_TOP		:= 0xC064		; result: min top
WK_Q_SEGTOP		:= 0xC065		; current segment top
WK_Q_SEGSTART	:= 0xC066		; current segment start (u16)
WK_Q_SEGEND		:= 0xC068		; current segment end (u16)
WK_Q_FEET		:= 0xC06A		; feet line for support test
WK_Q_OLD		:= 0xC06B		; feet before move (landing test)
WK_Q_NEW		:= 0xC06C		; feet after move (landing test)

; -----------------------------------------------------------------------------
;	Constants
; -----------------------------------------------------------------------------
GROUND_Y		:= 152			; attribute Y when standing on the ground
GROUND_FEET		:= 168			; feet line (Y + 16) on the ground
PLAYER_SPEED	:= 2
JUMP_VY			:= -13
GRAVITY			:= 1
MAX_FALL_VY		:= 12

WORLD_W			:= 1280			; M6 world width (only the msg_restore
								; fallback and comments refer to it now;
								; M7 code reads WK_WORLD_W instead)
STEP_SNAP		:= 8			; grounded steps of at most this height are walked up
RING_LOOKAHEAD	:= 96			; ring is drawn this far past the window edges

; M7: areas (see area_table / SPEC2 section 2). VER 1.2 adds
; the fifth area (the black corridor) and replaces the bank-2
; rectangle directory with the tile tables. VER 1.4 adds the
; five branch / side areas (ids 5-9, maps in bank 8).
AREA_COUNT		:= 10
TILE_ATTR_ADDR	:= 0x8004		; bank 2: tile attribute table (bit0 = solid)
TILE_FLAT_ADDR	:= 0x8104		; bank 2: tile flat-colour table
TILEGFX_BANK	:= 4			; ROM bank of the background tile sheet
MAP_ROWS		:= 27			; tile rows per map column (216 lines)
ANIM_COL_BUDGET	:= 8			; VER 1.5.1: animator columns per frame
ANIM_FIRST_BUDGET := 3		; VER 1.5.2: listed columns on the phase-
								; change frame itself (the rest of the
								; pass follows at ANIM_COL_BUDGET): keeps
								; the phase frame inside one sync on Z80
PAINT_CELL_BUDGET	:= 9		; VER 1.5.2: ring painter cells per frame
								; (27 cells = one column every 3 frames
								; = 2.67 dots/frame at full budget, above
								; the player's 2 dots/frame walk speed)

; M4 constants
HP_MAX			:= 16			; player HP (also the start value)
DMG_PER_HIT		:= 2			; HP lost per enemy contact
ATK_FRAMES		:= 14			; sword swing length in frames
INV_FRAMES		:= 60			; invincibility after a hit (1 second)
; VER 1.5 constants
KB_FRAMES		:= 6			; knockback length in frames
KB_SPEED		:= 2			; knockback speed: try_move calls per
								; frame (2 dots each = 4 dots/frame)
WARP_ANIM_FRAMES := 30			; field-path warp animation length
PATH_WARP_FIRST	:= 7			; WK_WARP value of the first field-path
								; entry (warp_table entries 0-5 are the
								; cave doors, 6-9 the field paths)
GOLD_MAX		:= 9999
ENEMY_MAX		:= 8			; enemy slots (planes 2-9); per-area
								; counts live in the placement tables
ENEMY_SPEED		:= 1			; dots per frame (patrol / flight)
DASH_SPEED		:= 4			; dashhorn charge speed, dots per frame
DASH_TRIGGER	:= 96			; dashhorn trigger distance (dots)
DASH_WINDUP		:= 30			; dashhorn wind-up frames
DASH_REST		:= 45			; dashhorn rest frames after a charge
HIDE_Y			:= 212			; attr Y below the display (NOT the 216
								; terminator: planes after a 216 are not
								; displayed at all, see V9968.TXT)

; M5 constants
NPC_X			:= 136			; innkeeper world X (town, between B and C)
NPC_TILE		:= 15			; pattern PX15
INN_PRICE		:= 10			; gold charged for a full heal at the inn
MSG_BOX_Y		:= 182			; message window top line
MSG_BOX_H		:= 30			; message window height (lines 182-211)
MSG_TXT_Y		:= 193			; message text top line
MSG_TXT_X		:= 20			; message text left edge (screen dots)

; M5 sound effect ids (see the se_table data)
SE_JUMP			:= 1
SE_SWING		:= 2
SE_KILL			:= 3			; enemy killed; doubles as the coin jingle
SE_DAMAGE		:= 4
SE_HEAL			:= 5
SE_DENIED		:= 6
SE_TALK			:= 7
SE_ROAR			:= 8			; M8: the boss's roar (door speech / death)
SE_BHIT			:= 9			; M8: a sword hit landing on the boss
SE_CLANG		:= 10			; VER 1.6: the Bane gate clang (no orb)

; M8 constants: the boss fight (SPEC2 section 3)
WALK_TILE_A		:= 250			; VER 1.2: player walk frames A / B
WALK_TILE_B		:= 251
MOCO_TILE_B		:= 252			; VER 1.2: enemy second frames
DASH_TILE_B		:= 253
FLAPPY_TILE_B	:= 254
BOLT_TILE		:= 255			; VER 1.2: NULGARDE's abyss bolt
; VER 1.4 sprite patterns (staged from bank 3 like the other
; VER 1.2+ tiles; see init_sprites)
CHEST_TILE		:= 16			; treasure chest, closed
CHEST_OPEN_TILE	:= 17			; treasure chest, open
GUARD_TILE		:= 18			; the branch guardian (kind 3)
GUARD_TILE_B	:= 19
ELDER_TILE		:= 20			; elder flappy (kind 4)
ELDER_TILE_B	:= 21
SDASH_TILE		:= 22			; strong dashhorn (kind 5)
SDASH_TILE_B	:= 23
STAL_TILE		:= 24			; falling stalactite (kind 6)
; VER 1.6 sprite patterns (staged from bank 3, offsets
; 2432-3072; see init_sprites) and the story event spots
CHAL_TILE		:= 25			; the dying challenger
CHAL_DOWN_TILE	:= 26			; the challenger, fallen
GLOW_TILE		:= 27			; the Bane Orb light, frame A
GLOW_TILE_B		:= 28			; the Bane Orb light, frame B
BANE_TILE		:= 29			; the Bane Orb (HUD icon)
CHAL_X			:= 344			; challenger world X (area 5, crystal cave)
CHAL_TOP		:= 168			; challenger ground top (area 5)
GLOW_X			:= 464			; orb light world X (area 6, underground lake)
GLOW_TOP		:= 176			; orb light ground top (area 6)
STAL_WOBBLE_T	:= 40			; stalactite telegraph frames
STAL_TRIGGER	:= 24			; stalactite trigger distance (dots)
GUARD_TRIGGER	:= 128			; guardian dash trigger distance
GUARD_SPEED		:= 5			; guardian charge speed
CHEST_COUNT		:= 5			; entries in chest_table
FINAL_DOOR_MIN_X	:= 448		; player X range facing the final door
FINAL_DOOR_MAX_X	:= 496
BOSS_TILE_TL	:= 242			; boss tiles live in the PY=15 band
BOSS_TILE_TR	:= 243
BOSS_TILE_BL	:= 244
BOSS_TILE_BR	:= 245
WAVE_TILE		:= 246			; shockwave
SLASH_TILE		:= 247			; boss slash arc
ORB_TILE		:= 248			; the Astra Orb (ending screen)
BOSS_HP_MAX		:= 20			; FINAL boss HP (M9 balance pass):
								; sword Lv1-4 need 20 / 10 / 7 / 4 hits.
								; The expected level at the tower is
								; Lv2 (the field alone pays its 100 G)
								; to Lv3 (one full pass pays 280 G),
								; i.e. 10 / 7 hits, inside the SPEC2
								; section 3 guide of 7-20; Lv1's 20 is
								; the guide's top edge (a no-upgrade
								; challenge clear) and Lv4's 4 is the
								; reward for the full 1200 G line.
BOSS_PHASE2_HP	:= 10			; phase 2 at or below this HP (half)
BOSS_GOLD		:= 500			; gold for defeating the boss (SPEC2 4)
BOSS_TOP_Y		:= 136			; attribute Y of the grounded boss
BOSS_SPAWN_X	:= 608			; boss world X at the fight start
BOSS_MIN_X		:= 584			; boss body clamp inside the arena
BOSS_MAX_X		:= 720
ARENA_MIN_X		:= 576			; player clamp while the fight runs
ARENA_MAX_X		:= 752
DOOR_MIN_X		:= 704			; player X range that faces the boss door
DOOR_MAX_X		:= 752
BOSS_WALK_SPAN	:= 150			; walk frames before a leap is considered
BOSS_LEAP_GAP	:= 240			; frames between leaps
BOSS_JUMP_VY	:= -11			; leap initial vertical speed
BOSS_WINDUP1	:= 24			; wind-up frames, phase 1 (phase 2: 16)
BOSS_SWING_T	:= 12			; slash frames
BOSS_REST1		:= 30			; rest frames, phase 1 (phase 2: 20)
BOSS_LAND_REST1	:= 36			; rest after a leap landing (phase 2: 24)
BOSS_HIT_INV	:= 20			; boss invincibility frames after a sword hit
BOSS_DYING_T	:= 120			; death sequence length in frames
WAVE_SPEED		:= 3			; shockwave dots per frame
WAVE_Y			:= 152			; shockwave attribute Y (ground-hugging)

; M9 constants: the weapon shop and the enemy HP system
; (SPEC2 section 4). The shop is an open-air stall between
; buildings A and B: the town's three buildings already span
; the 256-dot width, and the keeper NPC is placed like the
; innkeeper (who also stands between two buildings).
SHOP_X			:= 72			; shopkeeper world X (stall at x64-88)
SHOP_TILE		:= 249			; shopkeeper pattern (PY15 band, free)
HERB_PRICE		:= 150			; gold for one Life Herb
HERB_HP_UP		:= 4			; max HP gained per herb
HPMAX_LIMIT		:= 32			; absolute max HP (four herbs from 16)
ENEMY_FLASH_T	:= 16			; enemy hit-flash / no-rehit frames
						; (must exceed the 14-frame swing, or
						; one swing could hit twice at its tail)

PSG_ADR			:= 0xA0			; PSG register select
PSG_WR			:= 0xA1			; PSG register write
OPLL_ADR		:= 0x7C			; YM2413 (OPLL) register select
OPLL_WR			:= 0x7D			; YM2413 register write
GTSTCK			:= 0x00D5		; BIOS: read joystick direction (not in msx.asm)

; M6 constants: SRAM save (SPEC2 section 5). The save record lives
; at SRAM offset 0 and is reached through the 0xA000-0xBFFF window
; only: writing SRAM_SEL (0x40, the bit just above the ROM bank
; selection bits of a 512 KiB ROM) to the 0x7800 bank register
; maps SRAM page 0 there, and writing the normal bank number (3)
; maps ROM bank 3 back. This is the one window whose read AND
; write behaviour was verified identical on the openMSX fork,
; official openMSX 22.0 and (per the user's CPLD note) the real
; Simple Mega Flash cartridge; see PROGRESS.md (M6 SRAM probe).
SRAM_SEL		:= 0x40			; bank register value that selects SRAM
SRAM_BANK3		:= 3			; normal bank mapped at 0xA000-0xBFFF
SRAM_BASE		:= 0xA000		; window base while SRAM is selected
SRAM_SCRATCH	:= 0xA1F0		; SRAM offset 0x01F0: boot probe scratch byte
SAVE_VER		:= 2			; save record format version (VER 1.2:
							; v1 records no longer validate, so a
							; VER 1.1 save simply hides CONTINUE)
SWORD_LV_MAX	:= 3			; highest sword level value (Lv4)

VDP_PORT4		:= 0x9C			; interrupt clear / LockExtReg port

; SCREEN 8 (VER 1.2 G7 layout, VRAM 256 KiB): the mode 3
; attribute table lives at 0x30000 and the pattern sheet at
; 0x28000. vram_write_addr takes the low 16 bits in HL and
; bits 17-16 in A, so the constants below are the low halves;
; SAT3_HI / SPT3_HI are the matching A values.
VRAM_SAT3		:= 0x0000		; low half of 0x30000 (R#5/R#11)
VRAM_SPT3		:= 0x8000		; low half of 0x28000 (R#6)
SAT3_HI			:= 3			; 0x30000 >> 16
SPT3_HI			:= 2			; 0x28000 >> 16
; VER 1.2.1: the SAT is written twice, at 0x30000 and at
; 0x30180, and R#5 = 0x03 makes the register base 0x30180.
; VER 1.2 put the register base at 0x30000 (R#5 = 0x00) and
; the in-game HUD vanished on BlueMSX+ (the user's report):
; planes 0-15 showed, planes 16-63 did not. Mode 3
; attribute fetch does not read the table linearly from
; the register base on every implementation: the plane
; number's high bits reach the fetch address only where
; the base's own bits 7-8 are set (VER 1.1's base 0x7680
; had both bits set in effect -- R#5 = 0xED -- which is
; why it worked). Measured on BlueMSX+ v3.2.0-pre-alpha
; (2026-12-12): base 0x30000 (bits 7-8 = 0) and 0x30080
; (bit 7 only) both lose planes 16+, base 0x30180 (bits
; 7-8 = 3) renders all 27 planes. With base 0x30180 the
; window model reads planes 0-31 linearly from 0x30000,
; and the second copy at 0x30180 serves implementations
; that fetch linearly from the register base (the fork's
; physical-VRAM audit reads both copies). Both copies are
; kept identical at every upload. On the fork both bases
; worked; the dual write keeps every known fetch model
; correct.
VRAM_SAT3B		:= 0x0180		; low half of 0x30180 (second copy)
; (VER 1.5: the palette address is no longer a constant --
; the animation tables now sit between tile_flat and
; pal_data in bank 2, so the palette is referenced by its
; data.sym symbol, like msg_font.)

		org			0x4000
		rom_header	entry_point

; -----------------------------------------------------------------------------
;	Entry point
; -----------------------------------------------------------------------------
entry_point::
		ld			sp, [himem]

		; The BIOS selects the cartridge slot in page 1 for INIT;
		; page 2 must be switched to the same slot by the cartridge
		; itself before any banked data there can be read.
		call		enable_page2_slot

		; ASCII8 mapper init: one bank register per 8 KiB page
		ld			a, 0
		ld			[0x6000], a		; bank 0 -> 0x4000-0x5FFF
		ld			a, 1
		ld			[0x6800], a		; bank 1 -> 0x6000-0x7FFF
		ld			a, 2
		ld			[0x7000], a		; bank 2 -> 0x8000-0x9FFF
		ld			a, 3
		ld			[0x7800], a		; bank 3 -> 0xA000-0xBFFF

		; Release the V9968 extended-register lock: at reset
		; LockExtReg = 1 and writes to R#20/R#21 are ignored.
		; Writing bit7 = 0 to Port#4 unlocks them (bits 2-0 = 0
		; clear no interrupt factor). On a V9958 this port does
		; not exist and the write is simply ignored.
		xor			a, a
		out			[VDP_PORT4], a

		call		init_screen

		; VER 1.2: upload the background tile sheet to VRAM
		; page 2 (the maps are read from ROM banks 5/6 later,
		; per area, by load_area / draw_column).
		call		upload_tile_sheet

		; M6: sprites and sound are initialised once at boot;
		; the per-run state (player, enemies, camera, ring) is
		; set up by start_game when the player leaves the title
		; screen. Interrupts are disabled from here on (the game
		; polls everything; see init_screen), which also makes
		; the SRAM accesses below and in the game safe: no
		; interrupt handler can run while the SRAM window is
		; mapped, and no game code executes from page 2, so the
		; bank state is always restored before any page-2 read.
		call		init_sprites
		call		init_sound		; M5: PSG effects + OPLL BGM

		di
		call		sram_probe		; M6: is cartridge SRAM present?
		ld			hl, msg_text
		ld			[WK_MSG_TEXT], hl	; default window text (inn line)
		xor			a, a
		ld			[WK_FRAME], a
		call		goto_title		; M6: validate the save, draw the title

main_loop:
		; Frame pipeline (M3.1 follow-up): the scroll registers
		; are applied first, from the camera value computed last
		; frame, so the write always lands inside the blanking
		; interval no matter how long the game logic takes.
		; update_sprite likewise uses that same (displayed)
		; camera; update_camera then computes the next camera
		; and maintains the ring. The camera therefore trails
		; the player by one frame -- a constant few dots at
		; most, with sprite and background always consistent.
		; M5: the sound sequencers run every frame (also while
		; the inn message is open, so the BGM never stops).
		; While the message is open the player / enemy updates
		; are replaced by the message input handler: gameplay
		; freezes, but sprites, camera maintenance and sound
		; keep running. update_sound runs AFTER the player /
		; enemy updates on purpose: the BIOS GTTRIG calls in
		; update_player rewrite the PSG mixer register (R7),
		; so the effect sequencer must write it later in the
		; frame for the mixer's noise/tone enables to hold.
		; M6: on the title screen (WK_STATE = 0) the game
		; updates are replaced by update_title; the sound
		; sequencers keep running (title BGM = the town theme).
		call		wait_vblank
		call		apply_scroll
		call		wait_cmd		; VER 1.5.2: collect the previous
								; frame's last VDP command (issue
								; waits at entry now, so one may
								; still be running; it had the whole
								; vblank wait to finish)
		ld			a, [WK_STATE]
		cp			a, 2
		jr			z, main_ending	; M8: the ending screen
		or			a, a
		jr			z, main_title
		ld			a, [WK_MSG]
		or			a, a
		jr			nz, main_msg
		; M8: a door speech that just closed starts the fight
		ld			a, [WK_BOSS_PEND]
		or			a, a
		call		nz, boss_start
		; M8: while the boss dies, only the boss updates
		; (the player and the enemies freeze for the sequence)
		ld			a, [WK_BOSS_ACT]
		cp			a, 2
		jr			z, main_boss_only
		; VER 1.5: during the field-path warp animation the
		; world freezes and only the animation advances
		ld			a, [WK_WARP_ANIM]
		or			a, a
		jr			nz, main_warp_anim
		call		update_player
		call		update_enemies
		call		update_boss
		jr			main_sound
	main_boss_only:
		call		update_boss
		jr			main_sound
	main_warp_anim:
		call		update_warp_anim
		jr			main_sound
	main_ending:
		call		update_ending
		jr			main_sound
	main_msg:
		call		update_msg_input
		jr			main_sound
	main_title:
		call		update_title
	main_sound:
		call		update_sound
		ld			a, [WK_STATE]
		cp			a, 1
		jr			nz, main_frame	; title / ending: own sprites, no camera
		call		update_sprite
		call		update_camera
		call		paint_step		; VER 1.5.2: distributed ring painter
		call		update_tile_anim	; VER 1.5: background animation
	main_frame:
		ld			a, [WK_FRAME]
		inc			a
		ld			[WK_FRAME], a
		jr			main_loop

; -----------------------------------------------------------------------------
;	Select this cartridge's primary slot in page 2 as well, by copying
;	the page 1 slot bits of the primary slot register to page 2.
;	Assumes the cartridge slot is not expanded (true for the cartridge
;	slots of FS-A1ST/GT and most MSX machines).
; -----------------------------------------------------------------------------
		scope		sc_enable_page2_slot
enable_page2_slot::
		call		RSLREG
		ld			c, a
		and			a, 0x0C			; page 1 slot bits
		add			a, a
		add			a, a			; -> page 2 slot bit positions
		ld			b, a
		ld			a, c
		and			a, 0xCF			; clear page 2 slot bits
		or			a, b
		call		WSLREG
		ret
		endscope

; -----------------------------------------------------------------------------
;	VDP register write.
;	in)  A = value, B = register number
;	out) A is destroyed (A = register | 0x80 on return). Reload A every call.
; -----------------------------------------------------------------------------
		scope		sc_vdp_wreg
vdp_wreg::
		out			[IO_VDP_PORT1], a
		ld			a, b
		or			a, 0x80
		out			[IO_VDP_PORT1], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Set VRAM write address (18 bits, SCREEN 8 / 256 KiB VRAM).
;	R#14 holds A17-A14: bits 17-16 arrive in A, bits 15-14 are
;	H bits 7-6.
;	in)  HL = address bits 15-0, A = address bits 17-16
; -----------------------------------------------------------------------------
		scope		sc_vram_write_addr
vram_write_addr::
		ld			c, a			; C = bits 17-16 (clobber-safe)
		ld			a, h
		rlca
		rlca
		and			a, 0x03			; A15-A14 (H bits 7-6)
		ld			b, a
		ld			a, c
		add			a, a
		add			a, a			; bits 17-16 -> R#14 bits 3-2
		or			a, b
		ld			b, 14
		call		vdp_wreg
		ld			a, l
		out			[IO_VDP_PORT1], a
		ld			a, h
		and			a, 0x3F
		or			a, 0x40
		out			[IO_VDP_PORT1], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Wait until the running VDP command finishes (poll CE in S#2).
;	R#15 is restored to 0 afterwards. Interrupts stay disabled
;	(this variant never enables them; the main loop runs with DI).
; -----------------------------------------------------------------------------
		scope		sc_wait_cmd
wait_cmd::
		ld			a, 2
		ld			b, 15
		call		vdp_wreg
	polling_loop:
		in			a, [IO_VDP_PORT1]
		and			a, 0x01
		jr			nz, polling_loop
		xor			a, a
		ld			b, 15
		call		vdp_wreg
		ret
		endscope

; -----------------------------------------------------------------------------
;	Screen setup: SCREEN 5 via BIOS, then V9968 sprite mode 3.
;	The extended-register sequence follows spr3_demo.asm: after
;	CHGMOD, set R#21 (V58 = 0, fixed bits -> 0x3A), R#20 (SP3 = 1),
;	and the sprite table bases explicitly (R#5 / R#11 / R#6),
;	because BIOS defaults differ between implementations.
;	On a V9958, R#20/R#21 do not exist and the writes are ignored;
;	the game then runs without a visible player sprite.
; -----------------------------------------------------------------------------
		scope		sc_init_screen
init_screen::
		ld			a, 8
		call		CHGMOD			; SCREEN 8 (Graphic 7)

		; This game polls the VDP and never services interrupts.
		; Disable the VDP interrupt (R#1 bit5, IE): the BIOS IRQ
		; handler touches the VDP status select (R#15), which can
		; corrupt a wait_cmd poll that straddles a frame boundary.
		ld			a, [RG1SAV]
		and			a, 0xDF
		ld			[RG1SAV], a
		ld			b, 1
		call		vdp_wreg

		; Extended mode: R#21 bit0 (V58) = 0 (also selects the
		; 256 KiB VRAM mode). Bits 7-1 are fixed
		; (0 0 1 1 1 0 1), so the value written is 0x3A.
		ld			a, 0x3A
		ld			b, 21
		call		vdp_wreg

		; R#20: bit3 (SP3) = 1 (sprite mode 3), bit4 (EPAL) = 1
		; (256-colour palette; sprite mode 3 then reads palette
		; group 0 = entries 0-15 via PS = 0, and Graphic 7 dots
		; are palette indices 0-255). S16 (bit7) is meaningless
		; in mode 3 and stays 0.
		ld			a, 0x18
		ld			b, 20
		call		vdp_wreg

		; Sprite table bases (G7 layout): attribute table at
		; 0x30000 with register base 0x30180 (R#5 = 0x03,
		; R#11 = 0x06; see the VRAM_SAT3 comment for why the
		; base is offset by 0x180 and the table is written
		; twice), pattern sheet at 0x28000 (R#6 = 0x50).
		ld			a, 3			; R#5: SAT base low (0x30180)
		ld			b, 5
		call		vdp_wreg
		ld			a, 6			; R#11: SAT base high
		ld			b, 11
		call		vdp_wreg
		ld			a, 0x50			; R#6: pattern base 0x28000
		ld			b, 6
		call		vdp_wreg

		; Hardware horizontal scroll over two pages: R#25 bit0
		; (SP2) = 1 selects the 512-dot ring (pages 0+1). Bit1
		; (MSK) = 1 masks the leftmost 8 dots with the backdrop
		; color, hiding the ragged left edge that horizontal
		; scrolling exposes there (M3.1 follow-up, user feedback;
		; the visible world effectively starts 8 dots in).
		; Bit7 (SPS) stays 0, as before.
		ld			a, 0x03
		ld			b, 25
		call		vdp_wreg
		; Display page base: R#2 = 0x3F, the same value VER 1.1
		; used in G4. In bitmap modes the low bits of R#2 are
		; not address bits (the 64 KiB page is selected by bit6
		; = A17 = 0 -> pages 0x00000/0x10000 under SP2), and
		; the all-ones low bits are what the fork renderer's
		; line-address derivation requires: with R#2 = 0x20 the
		; fork fetched only VRAM lines 0-7 (a uniform sky) even
		; though VRAM held the correct picture -- measured
		; 2026-12-12, see PROGRESS.md. (The G7 probe's uniform
		; fills could not detect this; non-uniform content
		; could.) On the book's addressing both values name
		; page 0, so 0x3F is safe on hardware as well.
		ld			a, 0x3F
		ld			[RG2SAV], a
		ld			b, 2
		call		vdp_wreg
		; Scroll offset 0.
		xor			a, a
		ld			b, 26
		call		vdp_wreg
		xor			a, a
		ld			b, 27
		call		vdp_wreg
		; Backdrop (R#7): the book says EPAL makes this a
		; palette number, but the fork renders it as a raw
		; GRB332 byte (measured: 17 -> magenta). Index 1 is
		; the one value that is dark under both readings
		; (palette 1 = black; GRB332 0x01 = deep blue), so
		; every area uses it; load_area re-points it per area
		; from backdrop_table. The MSK band shows this.
		ld			a, 1
		ld			b, 7
		call		vdp_wreg

		; Palette: the full 256-entry EPAL palette (pal_data,
		; bank 2). Entries 16-255 are undefined at reset, so
		; all are written.
		ld			hl, pal_data
		call		upload_palette
		ret
		endscope

; -----------------------------------------------------------------------------
;	Upload a 256-entry EPAL palette. In) HL = the palette
;	(768 bytes of R, G, B triples, 5 bits per component).
;	R#16 is pointed at entry 0; the pointer auto-increments
;	per entry. Shared by init_screen (the game palette),
;	load_picture (each picture's own palette) and start_game
;	(restoring the game palette after a picture screen).
; -----------------------------------------------------------------------------
		scope		sc_upload_palette
upload_palette::
		xor			a, a
		ld			b, 16
		call		vdp_wreg
		ld			b, 3			; 3 chunks of 256 bytes
	up_pal:
		push		bc
		ld			bc, (0 << 8) | IO_VDP_PORT2	; B = 0 -> 256 bytes
		otir
		pop			bc
		djnz		up_pal
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.6: load a full-screen picture (the title / ending
;	bitmaps built by gen_pictures.py) into VRAM page 0 and
;	switch to its palette. In) A = the first ASCII8 bank of
;	the picture data (55,040 bytes = 6 full banks + 6,784
;	bytes of a seventh): +0 the 768-byte palette, +768 the
;	54,272 bitmap bytes (256 x 212, one index per dot).
;	The banks are paged through the 0x8000 window in turn;
;	bank 2 (BGM / SE / texts) is restored at the end. The
;	caller blanks the display first (blank_display).
; -----------------------------------------------------------------------------
		scope		sc_load_picture
load_picture::
		ld			[WK_T1], a		; current picture bank
		ld			[0x7000], a
		ld			hl, 0x8000
		call		upload_palette	; HL -> 0x8300 afterwards
		ld			hl, 0x8300		; the bitmap follows the palette
		ld			[WK_T2], hl		; source pointer
		xor			a, a
		ld			[WK_T1 + 1], a	; VRAM chunk index (0..211)
	lp_chunk:
		ld			a, [WK_T1 + 1]
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl			; HL = chunk * 256
		xor			a, a			; page 0 (bits 17-16 = 0)
		call		vram_write_addr
		ld			hl, [WK_T2]
		ld			bc, (0 << 8) | IO_VDP_PORT0	; B = 0 -> 256 bytes
		otir
		ld			hl, [WK_T2]
		ld			de, 256
		add			hl, de
		ld			[WK_T2], hl
		ld			a, h
		cp			a, 0xA0			; the window's end reached?
		jr			nz, lp_next
		ld			a, [WK_T1]		; next picture bank
		inc			a
		ld			[WK_T1], a
		ld			[0x7000], a
		ld			hl, 0x8000
		ld			[WK_T2], hl
	lp_next:
		ld			a, [WK_T1 + 1]
		inc			a
		ld			[WK_T1 + 1], a
		cp			a, 212
		jr			nz, lp_chunk
		ld			a, 2
		ld			[0x7000], a		; restore the data bank
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.2: the background is built from 8x8 tiles. The tile
;	sheet (256 tiles, gen_tiles.py) lives on VRAM page 2
;	(lines 512-575); upload_tile_sheet copies it there from
;	ROM bank 4 at boot. Each area's map is column-major, 27
;	cells per column, one byte per cell (the tile id). The
;	ring machinery is unchanged: draw_chunk keeps its VER 1.1
;	contract (HL = 64-aligned chunk start world X) but paints
;	the chunk's eight columns from the map -- each column is
;	fetched from the map bank into WK_COLBUF, then painted
;	cell by cell: flat-coloured tiles as vertical HMMV runs
;	(consecutive identical cells merge into one command),
;	patterned tiles as single-cell HMMM copies from the sheet.
; -----------------------------------------------------------------------------

; Upload the tile sheet: ROM banks 4/5 -> VRAM 0x20000
; (16 KiB, one byte per dot). The VRAM address is set
; explicitly for each 8 KiB half (0x20000, then 0x24000).
		scope		sc_upload_tile_sheet
upload_tile_sheet::
		ld			a, TILEGFX_BANK
		ld			[WK_TINT], a	; current sheet bank (boot scratch)
	uts_half:
		ld			a, [WK_TINT]
		ld			[0x7000], a		; tile graphics in the window
		ld			a, 8
		ld			b, 14
		call		vdp_wreg		; R#14 = 8: VRAM base 0x20000
		xor			a, a
		out			[IO_VDP_PORT1], a	; address low byte = 0
		ld			a, [WK_TINT]
		sub			a, TILEGFX_BANK	; half index (0 / 1)
		add			a, a
		add			a, a
		add			a, a
		add			a, a
		add			a, a			; * 32: half 1 -> +0x2000
		or			a, 0x40
		out			[IO_VDP_PORT1], a	; address high, write mode
		ld			hl, 0x8000
		ld			d, 32			; 32 blocks of 256 bytes = 8 KiB
	uts_loop:
		push		de
		ld			bc, (0 << 8) | IO_VDP_PORT0	; B = 0 -> 256 bytes
		otir
		pop			de
		dec			d
		jr			nz, uts_loop
		ld			a, [WK_TINT]
		inc			a
		ld			[WK_TINT], a
		cp			a, TILEGFX_BANK + 2
		jr			nz, uts_half
		ld			a, 2
		ld			[0x7000], a		; restore the data bank
		ret
		endscope

; -----------------------------------------------------------------------------
;	Draw one 64-dot chunk of the world into the 512-dot ring.
;	in)  HL = chunk start world X (multiple of 64)
;	A 64-aligned chunk never crosses a 256-dot ring page
;	boundary, so the whole chunk lands in one VRAM page:
;	ring position p = chunk mod 512, page = p / 256,
;	DX = p mod 256 (then +8 per column).
; -----------------------------------------------------------------------------
		scope		sc_draw_chunk
draw_chunk::
		ld			[WK_SL_X0], hl
		ld			a, h
		and			a, 0x01
		ld			[WK_SL_PAGE], a
		ld			a, l
		ld			[WK_T2], a		; ring DX of the first column
		srl			h
		rr			l
		srl			h
		rr			l
		srl			h
		rr			l				; HL = chunk / 8 = first column
		ld			a, l
		ld			[WK_COLIDX], a
		ld			a, 8
		ld			[WK_SL_W], a	; columns left in this chunk
	dc_loop:
		call		draw_column
		ld			a, [WK_COLIDX]
		inc			a
		ld			[WK_COLIDX], a
		ld			a, [WK_T2]
		add			a, 8
		ld			[WK_T2], a
		ld			a, [WK_SL_W]
		dec			a
		ld			[WK_SL_W], a
		jr			nz, dc_loop
		ret
		endscope

; -----------------------------------------------------------------------------
;	Fetch one map column into WK_COLBUF.
;	in)  WK_COLIDX = map column. Clobbers A, BC, DE, HL.
;	The map bank is switched into the page-2 window for the
;	copy and bank 2 is restored, as the rest of the engine
;	expects it there. Shared by draw_column and the VER 1.5
;	background animator.
; -----------------------------------------------------------------------------
		scope		sc_fetch_column
fetch_column::
		ld			a, [WK_COLIDX]
		ld			l, a
		ld			h, 0
		ld			e, l
		ld			d, h			; DE = column
		add			hl, hl
		add			hl, de			; HL = column * 3
		push		hl
		add			hl, hl
		add			hl, hl
		add			hl, hl			; HL = column * 24
		pop			de
		add			hl, de			; HL = column * 27
		ld			de, [WK_MAPPTR]
		add			hl, de			; HL = the column's map address
		ld			a, [WK_MAPBANK]
		ld			[0x7000], a
		ld			de, WK_COLBUF
		ld			bc, MAP_ROWS
		ldir
		ld			a, 2
		ld			[0x7000], a		; data bank back in the window
		ret
		endscope

; -----------------------------------------------------------------------------
;	Copy one tile cell from the sheet into the ring (HMMM).
;	in)  WK_R_COL = tile id, WK_T2 = ring DX (byte),
;	     WK_SL_PAGE = ring page (0/1), WK_R_RY = row.
;	Clobbers A, BC, HL and WK_CMDBUF. Shared by draw_column
;	and the VER 1.5 background animator.
; -----------------------------------------------------------------------------
		scope		sc_copy_tile_cell
copy_tile_cell::
		; VER 1.5.2: command issue waits at ENTRY (here and
		; at the two HMMV sites), not after the OTIR: the
		; caller's CPU work between two cells (fetch_column,
		; the target scan, the painter bookkeeping) then
		; overlaps the previous cell's HMMM execution
		; instead of spinning in wait_cmd after every cell.
		; The frame's last command is collected by the
		; wait_cmd at the top of the main loop.
		call		wait_cmd
		; HMMM one cell from the sheet (R#32..):
		; SX = (tile & 31) * 8, SY = 512 + (tile >> 5) * 8
		ld			hl, WK_CMDBUF
		ld			a, [WK_R_COL]
		and			a, 0x1F
		add			a, a
		add			a, a
		add			a, a
		ld			[hl], a			; SX low
		inc			hl
		xor			a, a
		ld			[hl], a			; SX high
		inc			hl
		ld			a, [WK_R_COL]
		and			a, 0xE0
		rrca
		rrca					; (tile >> 5) * 8 (block bits 7-5
								; shifted onto bits 5-3)
		ld			[hl], a			; SY low
		inc			hl
		ld			a, 2
		ld			[hl], a			; SY high (page 2 -> +512)
		inc			hl
		ld			a, [WK_T2]
		ld			[hl], a			; DX low
		inc			hl
		xor			a, a
		ld			[hl], a			; DX high
		inc			hl
		ld			a, [WK_R_RY]
		add			a, a
		add			a, a
		add			a, a
		ld			[hl], a			; DY low = row * 8
		inc			hl
		ld			a, [WK_SL_PAGE]
		ld			[hl], a			; DY high = page
		inc			hl
		ld			a, 8
		ld			[hl], a			; NX low
		inc			hl
		xor			a, a
		ld			[hl], a			; NX high
		inc			hl
		ld			a, 8
		ld			[hl], a			; NY low
		inc			hl
		xor			a, a
		ld			[hl], a			; NY high
		inc			hl
		ld			[hl], a			; (CMR unused)
		inc			hl
		ld			[hl], a			; ARG = 0
		inc			hl
		ld			a, 0x90
		ld			[hl], a			; CMD = HMMM
		ld			a, 32
		ld			b, 17
		call		vdp_wreg		; R#17 = 32 (auto-increment)
		ld			hl, WK_CMDBUF
		ld			bc, (15 << 8) | IO_VDP_PORT3
		otir
		ret
		endscope

; -----------------------------------------------------------------------------
;	Paint one map column into the ring.
;	in)  WK_COLIDX = map column, WK_T2 = ring DX (byte),
;	     WK_SL_PAGE = ring page (0/1). DY = row * 8 (+256 on
;	     page 1). Scratch: WK_T1 (cell cursor), WK_R_RY (row),
;	     WK_R_COL (tile id), WK_R_RH (flat colour).
; -----------------------------------------------------------------------------
		scope		sc_draw_column
draw_column::
		call		fetch_column
		; --- paint the cells, row 0 at the top ---
		ld			hl, WK_COLBUF
		ld			[WK_T1], hl		; cell cursor
		xor			a, a
		ld			[WK_R_RY], a	; row
	dcol_row:
		ld			hl, [WK_T1]
		ld			a, [hl]
		ld			[WK_R_COL], a	; tile id
		ld			e, a
		ld			d, 0
		ld			hl, TILE_FLAT_ADDR
		add			hl, de
		ld			a, [hl]			; flat colour or 0xFF
		cp			a, 0xFF
		jp			z, dcol_pat
		ld			[WK_R_RH], a	; flat colour byte
		; count the run of identical cells below this one
		ld			hl, [WK_T1]
		ld			b, 1			; run length
	dcol_run:
		ld			a, [WK_R_RY]
		add			a, b
		cp			a, MAP_ROWS
		jr			nc, dcol_flat	; the run reaches the bottom
		ld			e, b
		ld			d, 0
		push		hl
		add			hl, de
		ld			a, [hl]
		pop			hl
		ld			c, a
		ld			a, [WK_R_COL]
		cp			a, c
		jr			nz, dcol_flat
		inc			b
		jr			dcol_run
	dcol_flat:
		; HMMV block (R#36..): DX, DY, NX = 8, NY = run * 8
		ld			hl, WK_CMDBUF
		ld			a, [WK_T2]
		ld			[hl], a			; DX low
		inc			hl
		xor			a, a
		ld			[hl], a			; DX high
		inc			hl
		ld			a, [WK_R_RY]
		add			a, a
		add			a, a
		add			a, a
		ld			[hl], a			; DY low = row * 8
		inc			hl
		ld			a, [WK_SL_PAGE]
		ld			[hl], a			; DY high = page
		inc			hl
		ld			a, 8
		ld			[hl], a			; NX low
		inc			hl
		xor			a, a
		ld			[hl], a			; NX high
		inc			hl
		ld			a, b
		add			a, a
		add			a, a
		add			a, a
		ld			[hl], a			; NY low = run * 8
		inc			hl
		xor			a, a
		ld			[hl], a			; NY high
		inc			hl
		ld			a, [WK_R_RH]
		ld			[hl], a			; colour
		inc			hl
		xor			a, a
		ld			[hl], a			; ARG = 0
		inc			hl
		ld			a, 0xC0
		ld			[hl], a			; CMD = HMMV
		push		bc				; keep the run length in B
		call		wait_cmd		; VER 1.5.2: wait at entry (see copy_tile_cell)
		ld			a, 36
		ld			b, 17
		call		vdp_wreg		; R#17 = 36 (auto-increment)
		ld			hl, WK_CMDBUF
		ld			bc, (11 << 8) | IO_VDP_PORT3
		otir
		; (no trailing wait: VER 1.5.2, see above)
		pop			bc				; B = run length again
		; advance the cell cursor and the row by the run
		ld			e, b
		ld			d, 0
		ld			hl, [WK_T1]
		add			hl, de
		ld			[WK_T1], hl
		ld			a, [WK_R_RY]
		add			a, b
		ld			[WK_R_RY], a
		cp			a, MAP_ROWS
		jp			nz, dcol_row
		ret
	dcol_pat:
		call		copy_tile_cell
		; advance one cell
		ld			hl, [WK_T1]
		inc			hl
		ld			[WK_T1], hl
		ld			a, [WK_R_RY]
		inc			a
		ld			[WK_R_RY], a
		cp			a, MAP_ROWS
		jp			nz, dcol_row
		ret
		endscope


; -----------------------------------------------------------------------------
;	VER 1.5: background tile animation. The maps hold the
;	base tiles only; when the animation phase advances, the
;	phase variant of every animated tile is re-copied over
;	the matching cells of the scroll ring's valid range, so
;	water flows, waterfalls fall and the tree canopies sway
;	while the world is on screen. Two families (bank 2
;	tables from gen_tiles.py): the fast family (water
;	surface / waterfall) steps every 8 frames through 4
;	phases, the slow family (leaves / flowers) every 16
;	frames through 2. WK_ANIM_TGT[tile] is rebuilt on every
;	phase change: 0 = static, else the variant tile id.
;	The scan runs after update_camera, so cells the camera
;	maintenance just painted in base form are corrected in
;	the same frame; a cell copy is a single 8x8 HMMM, far
;	too small to tear visibly, and it lands on at most a
;	few dozen cells once per 8 frames.
; -----------------------------------------------------------------------------
		scope		sc_anim_rebuild
anim_rebuild::
		ld			hl, WK_ANIM_TGT
		ld			de, WK_ANIM_TGT + 1
		ld			bc, 255
		xor			a, a
		ld			[hl], a
		ldir
		; fast family: entries of (base, p1, p2, p3)
		ld			hl, anim_fast_table
		ld			[WK_T2], hl
	arb_f:
		ld			hl, [WK_T2]
		ld			a, [hl]
		cp			a, 0xFF
		jr			z, arb_s
		ld			e, a			; E = base tile
		ld			a, [WK_ANIM_PH]
		and			a, 0x03		; fast phase
		ld			c, a
		ld			b, 0
		add			hl, bc		; HL = &entry[phase]
		ld			a, [hl]		; variant (the base itself at phase 0:
						; storing it makes the copy pass
						; restore the base pattern)
	arb_f_set:
		ld			l, e
		ld			h, 0
		ld			de, WK_ANIM_TGT
		add			hl, de
		ld			[hl], a
		ld			hl, [WK_T2]
		ld			de, 4
		add			hl, de
		ld			[WK_T2], hl
		jr			arb_f
	arb_s:
		; slow family: entries of (base, p1)
		ld			hl, anim_slow_table
		ld			[WK_T2], hl
	arb_s_loop:
		ld			hl, [WK_T2]
		ld			a, [hl]
		cp			a, 0xFF
		ret			z
		ld			e, a			; E = base tile
		inc			hl
		ld			c, [hl]		; C = phase-1 variant
		ld			a, [WK_ANIM_PH]
		and			a, 0x02		; slow phase bit (VER 1.5.1: the
						; phase key is (FRAME >> 3) & 7, whose
						; bit 1 toggles every 16 frames)
		jr			nz, arb_s_on
		ld			a, e		; phase 0: the base tile itself
						; (the copy pass restores it)
		jr			arb_s_set
	arb_s_on:
		ld			a, c
	arb_s_set:
		ld			l, e
		ld			h, 0
		ld			de, WK_ANIM_TGT
		add			hl, de
		ld			[hl], a
		ld			hl, [WK_T2]
		inc			hl
		inc			hl
		ld			[WK_T2], hl
		jr			arb_s_loop
		endscope

		scope		sc_update_tile_anim
update_tile_anim::
		; VER 1.5.1: the phase sweep is DISTRIBUTED over
		; the phase period. VER 1.5 re-copied every animated
		; cell of the whole ring on the single phase-change
		; frame; measured on the emulator, that frame cost
		; about 6 VDP frames in the pond / waterfall area
		; and the game fell to about 2/3 speed there -- the
		; hitch reported from real play. A phase change now
		; only rebuilds the target table and restarts a
		; sweep cursor; each frame then re-copies at most
		; ANIM_COL_BUDGET columns, so a full 64-column ring
		; sweep completes inside the 8-frame fast period
		; and no single frame carries the whole cost.
		; Phase key = (WK_FRAME >> 3) & 7: bits 0-1 are
		; the fast phase, bit 1 doubles as the slow phase
		; bit (16-frame period; anim_rebuild tests bit 1).
		ld			a, [WK_FRAME]
		rrca
		rrca
		rrca
		and			a, 0x07		; A = phase key
		ld			b, a
		ld			hl, WK_ANIM_PH
		ld			a, [hl]
		cp			a, b
		jr			z, uta_sweep	; no change: continue the sweep
		ld			[hl], b
		call		anim_rebuild
		; VER 1.5.2: restart the sweep at the head of the
		; area's animated-column list (precomputed by
		; gen_maps.py, copied in by load_area). Entries
		; the ring are skipped for free by the sweep.
		xor			a, a
		ld			[WK_ANIM_IDX], a
		ld			a, ANIM_FIRST_BUDGET
		ld			[WK_ANIM_BUD], a
		jr			uta_range
	uta_sweep:
		ld			a, ANIM_COL_BUDGET
		ld			[WK_ANIM_BUD], a
	uta_range:
		; the ring's current range in columns, once per
		; frame (FROM/TO cannot move during the sweep:
		; only the painter moves them, and it runs earlier)
		ld			hl, [WK_RING_FROM]
		call		x_to_col
		ld			[WK_ANIM_FIRST], a
		ld			hl, [WK_RING_TO]
		dec			hl
		call		x_to_col
		ld			[WK_ANIM_LAST], a
	uta_col:
		; VER 1.5.2: the sweep walks the area's animated-
		; column LIST, not every ring column. Up to VER
		; 1.5.1 it fetched and scanned all 64 ring columns
		; per pass although only a handful contain animated
		; tiles; the ablation build (sweep disabled) ran
		; at ratio 1.00 everywhere, i.e. this scanning was
		; effectively the whole frame overrun (SPEC2 16).
		ld			a, [WK_ANIM_IDX]
		cp			a, 0xFF
		jp			z, uta_done	; parked (jp: uta_done is out of jr range)
		ld			b, a
		ld			a, [WK_ANIM_NCOLS]
		cp			a, b
		jr			z, uta_park	; pass complete
		ld			h, 0xCA		; WK_ANIM_COLS is page-aligned
		ld			l, b		; HL = &WK_ANIM_COLS[index]
		ld			a, [hl]		; A = the next animated column
		ld			b, a
		ld			a, [WK_ANIM_FIRST]
		cp			a, b
		jr			z, uta_check2
		jr			nc, uta_next_free	; west of the ring: skip, no budget
	uta_check2:
		ld			a, [WK_ANIM_LAST]
		cp			a, b
		jr			c, uta_park	; east of the ring: pass done
		; never stamp a column whose ring slot the painter
		; is refilling for the column 64 away (VER 1.5.2,
		; the race found by the round-trip audit)
		ld			a, [WK_PNT_LC]
		cp			a, 0xFF
		jr			z, uta_skp_r
		add			a, 64
		cp			a, b
		jr			z, uta_skip
	uta_skp_r:
		ld			a, [WK_PNT_RC]
		cp			a, 0xFF
		jr			z, uta_skp_go
		sub			a, 64
		cp			a, b
		jr			z, uta_skip
	uta_skp_go:
		ld			a, b
		ld			[WK_ANIM_COL], a
		ld			[WK_COLIDX], a
		call		fetch_column
		call		col_ring_pos
		ld			hl, WK_COLBUF
		ld			[WK_T1], hl
		xor			a, a
		ld			[WK_R_RY], a
	uta_row:
		ld			a, [hl]		; HL walks WK_COLBUF
		inc			hl
		push		hl
		ld			e, a
		ld			d, 0
		ld			hl, WK_ANIM_TGT
		add			hl, de
		ld			a, [hl]
		pop			hl
		or			a, a
		jr			z, uta_next
		ld			[WK_R_COL], a
		push		hl
		call		copy_tile_cell
		pop			hl
	uta_next:
		ld			a, [WK_R_RY]
		inc			a
		ld			[WK_R_RY], a
		cp			a, MAP_ROWS
		jr			nz, uta_row
	uta_advance:
		ld			hl, WK_ANIM_IDX
		inc			[hl]		; to the next listed column
		ld			hl, WK_ANIM_BUD
		dec			[hl]
		jp			nz, uta_col
		ret					; budget spent: resume next frame
	uta_next_free:
		ld			hl, WK_ANIM_IDX
		inc			[hl]
		jp			uta_col
	uta_skip:
		jr			uta_advance
	uta_park:
		ld			a, 0xFF
		ld			[WK_ANIM_IDX], a
	uta_done:
		ld			a, 0xFF
		ld			[WK_ANIM_COL], a	; park the cursor: idle
		ret
		endscope

; -----------------------------------------------------------------------------
;	Apply the hardware scroll registers from WK_CAMX.
;	Called at the top of the main loop, immediately after
;	wait_vblank, BEFORE any game logic: the write therefore
;	always lands inside the vertical blanking interval, no
;	matter how long the rest of the frame takes. (Writing
;	R#26/R#27 during active display changes the offset
;	mid-frame and tears the picture -- the offset differs
;	above and below the current scan line. This was the
;	cause of the split sun in the M3.1 play video: the write
;	used to happen after the ring chunk draws, which can take
;	most of a frame while scrolling. M3.1 follow-up.)
;	WK_CAMX here is the camera computed by update_camera in
;	the previous frame; update_sprite in this frame uses the
;	same value, so sprite and background always agree.
;	Measured fork renderer model (M3.1, PROGRESS.md): the
;	coarse part (R#26) moves the background by -(s & ~7)
;	dots relative to the sprites, but the fine part (R#27)
;	shifts the background image by +(s & 7) dots, so the
;	effective displacement is -(s & ~7) + (s & 7). Writing
;	s = cam512 + 2f with f = (-cam512) mod 8 makes the
;	displacement exactly -cam512 on the fork. (On a pure
;	window-semantics VDP, s = cam512 would be correct;
;	see SPEC section 3.)
; -----------------------------------------------------------------------------
		scope		sc_apply_scroll
apply_scroll::
		ld			hl, [WK_CAMX]
		ld			a, l
		and			a, 0x07
		ld			e, a			; E = cam512 & 7 (camX & 0x1FF & 7)
		ld			a, 8
		sub			a, e
		and			a, 0x07			; A = f = (-cam512) mod 8
		add			a, a			; A = 2f
		ld			e, a
		ld			d, 0
		add			hl, de			; HL = camX + 2f
		ld			a, l
		and			a, 0x07
		ld			e, a			; E = s & 7 (R#27 value)
		srl			h				; HL >>= 3
		rr			l
		srl			h
		rr			l
		srl			h
		rr			l
		ld			a, l
		and			a, 0x3F			; R#26 = (s >> 3) & 0x3F
		ld			b, 26
		call		vdp_wreg		; destroys A; reload below
		ld			a, e
		ld			b, 27
		call		vdp_wreg
		ret
		endscope

; -----------------------------------------------------------------------------
;	Camera update and ring maintenance.
;	The camera follows the player (target = worldX - 128, clamped
;	to 0..CAM_MAX) and is stored to WK_CAMX; apply_scroll writes
;	it to the hardware at the top of the next frame (see the
;	main loop pipeline). The ring extension only draws chunks
;	outside the visible window (RING_LOOKAHEAD dots ahead on
;	both sides), so it may safely run during display.
;	The ring must always hold the window [camX, camX + 256).
;	WK_RING_FROM / WK_RING_TO track the world interval the ring
;	currently holds (length at most 512). Chunks are drawn ahead
;	of the window on both sides (RING_LOOKAHEAD dots). A chunk
;	drawn at the right edge overwrites ring positions that held
;	world X 512 lower; those are always at least 96 dots left of
;	the window, so visible content is never clobbered (and the
;	mirror argument holds on the left edge).
; -----------------------------------------------------------------------------
		scope		sc_update_camera
update_camera::
		; target camera = clamp(worldX - 128, 0, WK_CAM_MAX)
		ld			hl, [WK_PLAYER_X]
		ld			de, 128
		or			a, a
		sbc			hl, de
		jr			nc, tgt_pos
		ld			hl, 0
		jr			tgt_done
	tgt_pos:
		push		hl
		ld			de, [WK_CAM_MAX]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, tgt_done
		jr			z, tgt_done
		ld			hl, [WK_CAM_MAX]
	tgt_done:
		ld			[WK_CAMX], hl

		; (The scroll registers themselves are written by
		; apply_scroll at the top of the NEXT frame, from the
		; WK_CAMX stored here -- see the main loop pipeline.)

		; VER 1.5.2: the ring is no longer extended here.
		; paint_step (called right after update_camera in
		; the main loop) grows it a few cells per frame --
		; see SPEC2 section 16.
		ret
		endscope

; -----------------------------------------------------------------------------
;	World X in HL to a map column: A = HL >> 3 (low byte).
;	Clobbers HL.
; -----------------------------------------------------------------------------
		scope		sc_x_to_col
x_to_col::
		srl			h
		rr			l
		srl			h
		rr			l
		srl			h
		rr			l
		ld			a, l
		ret
		endscope

; -----------------------------------------------------------------------------
;	Ring position of the map column in WK_COLIDX:
;	WK_SL_PAGE = (col >> 5) & 1, WK_T2 = (col & 31) * 8 (DX).
;	Clobbers A.
; -----------------------------------------------------------------------------
		scope		sc_col_ring_pos
col_ring_pos::
		ld			a, [WK_COLIDX]
		and			a, 0x20
		rrca
		rrca
		rrca
		rrca
		rrca				; page = (col >> 5) & 1
		ld			[WK_SL_PAGE], a
		ld			a, [WK_COLIDX]
		and			a, 0x1F
		add			a, a
		add			a, a
		add			a, a		; DX = (col & 31) * 8
		ld			[WK_T2], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.5.2: distributed ring painter (SPEC2 section 16).
;
;	Up to VER 1.5.1 the ring was extended in 64-dot chunks:
;	when the camera crossed a chunk boundary, update_camera
;	drew 8 columns x up to 27 cells in ONE frame -- several
;	hundred VDP commands in a burst, then nothing for the
;	next 31 frames. On the reference emulator that burst
;	frame (and the animator's phase frames) regularly
;	overran the vertical sync: the periodic hitch in
;	horizontal scrolling.
;
;	The painter instead keeps one column in flight at each
;	ring edge and paints at most PAINT_CELL_BUDGET cells per
;	frame, spread over the frames the column spends inside
;	the 96-dot lookahead (at least 24 frames even at
;	knockback speed; a column needs 27 cells, i.e. 3 frames
;	at full budget). Following the layout suggested from
;	real play, the left edge paints top-down and the right
;	edge bottom-up. Every cell is one HMMM from the tile
;	sheet: the sheet pattern of a flat-coloured tile is a
;	solid fill of its flat colour (verified for all 30 flat
;	tiles), so a plain copy is pixel-identical to
;	draw_column's HMMV runs, at a uniform per-cell cost.
;
;	Invariants: WK_RING_FROM / WK_RING_TO only move when a
;	column COMPLETES (TO += 8 / FROM -= 8, with the far edge
;	following past 512), so the animator sweep and every
;	other reader keep seeing whole columns only. A painter
;	whose column stops being the ring's next column (the
;	far edge jumped) drops it and restarts cleanly, so a
;	stale column can never be stamped over a reassigned
;	ring slot -- the same discipline the VER 1.5.2 sweep
;	revalidation applies (SPEC2 section 16).
; -----------------------------------------------------------------------------
		scope		sc_paint_step
paint_step::
		ld			a, PAINT_CELL_BUDGET
		ld			[WK_PNT_BUD], a
	; ---------- right edge (bottom-up) ----------
	ps_right:
		ld			a, [WK_PNT_RC]
		cp			a, 0xFF
		jr			nz, ps_r_paint
		; NEED_R = min(camX + 256 + RING_LOOKAHEAD, WORLD_W)
		ld			hl, [WK_CAMX]
		ld			de, 256 + RING_LOOKAHEAD
		add			hl, de
		ld			de, [WK_WORLD_W]
		or			a, a
		sbc			hl, de
		jr			c, ps_r_need
		jr			z, ps_r_need
		ld			hl, [WK_WORLD_W]
		jr			ps_r_have
	ps_r_need:
		ld			hl, [WK_CAMX]
		ld			de, 256 + RING_LOOKAHEAD
		add			hl, de
	ps_r_have:
		ld			[WK_NEED], hl
		ld			hl, [WK_RING_TO]
		ld			de, [WK_NEED]
		or			a, a
		sbc			hl, de
		jp			nc, ps_left		; TO >= NEED_R: no work
		ld			hl, [WK_RING_TO]
		call		x_to_col
		ld			[WK_PNT_RC], a
		ld			a, MAP_ROWS - 1
		ld			[WK_PNT_RR], a
	ps_r_paint:
		; the column must still sit exactly at TO
		ld			a, [WK_PNT_RC]
		ld			[WK_COLIDX], a
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl		; HL = column * 8
		ld			de, [WK_RING_TO]
		or			a, a
		sbc			hl, de
		jr			nz, ps_r_drop
		call		fetch_column
		call		col_ring_pos
	ps_r_cell:
		ld			a, [WK_PNT_BUD]
		or			a, a
		ret			z			; budget spent (shared budget:
								; the frame's painting is done)
		dec			a
		ld			[WK_PNT_BUD], a
		ld			a, [WK_PNT_RR]
		ld			[WK_R_RY], a
		ld			l, a
		ld			h, 0
		ld			de, WK_COLBUF
		add			hl, de
		ld			a, [hl]
		ld			[WK_R_COL], a
		call		copy_tile_cell
		ld			a, [WK_PNT_RR]
		dec			a
		ld			[WK_PNT_RR], a
		cp			a, 0xFF
		jr			nz, ps_r_cell
		; the column is complete: it joins the ring
		ld			a, 0xFF
		ld			[WK_PNT_RC], a
		ld			hl, [WK_RING_TO]
		ld			de, 8
		add			hl, de
		ld			[WK_RING_TO], hl
		ld			de, [WK_RING_FROM]
		or			a, a
		sbc			hl, de
		ld			de, 512
		or			a, a
		sbc			hl, de
		jp			c, ps_right
		jp			z, ps_right
		ld			hl, [WK_RING_TO]
		ld			de, 512
		or			a, a
		sbc			hl, de
		ld			[WK_RING_FROM], hl
		jp			ps_right
	ps_r_drop:
		ld			a, 0xFF
		ld			[WK_PNT_RC], a
	; ---------- left edge (top-down) ----------
	ps_left:
		ld			a, [WK_PNT_LC]
		cp			a, 0xFF
		jr			nz, ps_l_paint
		; NEED_L = (camX > RING_LOOKAHEAD) ?
		;          camX - RING_LOOKAHEAD : 0
		ld			hl, [WK_CAMX]
		ld			de, RING_LOOKAHEAD + 1
		or			a, a
		sbc			hl, de
		jr			c, ps_l_zero
		ld			hl, [WK_CAMX]
		ld			de, RING_LOOKAHEAD
		or			a, a
		sbc			hl, de
		jr			ps_l_have
	ps_l_zero:
		ld			hl, 0
	ps_l_have:
		ld			[WK_NEED], hl
		ld			hl, [WK_RING_FROM]
		ld			de, [WK_NEED]
		or			a, a
		sbc			hl, de
		jp			z, ps_done		; FROM == NEED_L
		jp			c, ps_done		; FROM < NEED_L (safety)
		ld			hl, [WK_RING_FROM]
		call		x_to_col
		dec			a
		ld			[WK_PNT_LC], a
		xor			a, a
		ld			[WK_PNT_LR], a
	ps_l_paint:
		; the column must still sit exactly west of FROM
		ld			a, [WK_PNT_LC]
		ld			[WK_COLIDX], a
		inc			a
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl		; HL = (column + 1) * 8
		ld			de, [WK_RING_FROM]
		or			a, a
		sbc			hl, de
		jr			nz, ps_l_drop
		call		fetch_column
		call		col_ring_pos
	ps_l_cell:
		ld			a, [WK_PNT_BUD]
		or			a, a
		ret			z
		dec			a
		ld			[WK_PNT_BUD], a
		ld			a, [WK_PNT_LR]
		ld			[WK_R_RY], a
		ld			l, a
		ld			h, 0
		ld			de, WK_COLBUF
		add			hl, de
		ld			a, [hl]
		ld			[WK_R_COL], a
		call		copy_tile_cell
		ld			a, [WK_PNT_LR]
		inc			a
		ld			[WK_PNT_LR], a
		cp			a, MAP_ROWS
		jr			nz, ps_l_cell
		; the column is complete: it joins the ring
		ld			a, 0xFF
		ld			[WK_PNT_LC], a
		ld			hl, [WK_RING_FROM]
		ld			de, 8
		or			a, a
		sbc			hl, de
		ld			[WK_RING_FROM], hl
		ld			hl, [WK_RING_TO]
		ld			de, [WK_RING_FROM]
		or			a, a
		sbc			hl, de
		ld			de, 512
		or			a, a
		sbc			hl, de
		jp			c, ps_left
		jp			z, ps_left
		ld			hl, [WK_RING_FROM]
		ld			de, 512
		add			hl, de
		ld			[WK_RING_TO], hl
		jp			ps_left
	ps_l_drop:
		ld			a, 0xFF
		ld			[WK_PNT_LC], a
	ps_done:
		ret
		endscope


; -----------------------------------------------------------------------------
;	Sprite mode 3 setup.
;	Pattern sheet: a Graphic 4 bitmap layout from the pattern base.
;	Tile (PX=0, PY=0) sits at the sheet head; each of its 16 rows is
;	8 bytes at a 128-byte stride. One 16x16 tile = 128 bytes total.
;	The +7 attribute byte is PY (upper nibble) / PX (lower nibble),
;	and the pattern number is PY*16 + PX: the sheet address of a
;	tile row is base + PY*2048 + row*128 + PX*8 (V9968 Technical
;	Data Book 6.5.2). Tiles live in two bands only: PY = 0
;	(patterns 0-15) and PY = 15 (patterns 240-255, VRAM
;	0xF000-0xF7FF) -- the rows in between belong to the scroll
;	ring's page-1 bitmap (the ring draws up to 0xEA00).
;	  PY0:  PX0 player, PX1 sword, PX2 moco, PX3 heart, PX4 coin,
;	        PX5-PX14 digits 0-9 (expanded from the font at init),
;	        PX15 innkeeper.
;	  PY15: 240 flappy, 241 dashhorn (moved here in M8; M7 put
;	        them at PX16/PX17 with a linear address formula, which
;	        overwrote the player / sword tiles and read the ring
;	        bitmap instead -- see PROGRESS.md), 242-245 boss,
;	        246 shockwave, 247 slash, 248 orb.
;	Planes: 0 = player, 1 = sword, 2-9 = enemies, 10-13 = boss,
;	14 = slash, 15-16 = shockwaves, 17-24 = HUD, 25 = NPC,
;	26 = terminator (Y = 216). Individual planes are hidden with
;	Y = HIDE_Y (212), never with 216: 216 terminates the plane
;	scan and would hide every plane after it.
; -----------------------------------------------------------------------------
		scope		sc_write_tile
write_tile::
		; in) HL = tile data (16 rows x 8 bytes),
		;     A = pattern number (PY*16 + PX)
		ld			[WK_T1], hl		; save the data pointer
		ld			c, a			; C = pattern number
		and			a, 0xF0			; PY * 16
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl			; (PY*16) * 128 = PY * 2048
		ld			a, c
		and			a, 0x0F			; PX
		add			a, a
		add			a, a
		add			a, a			; PX * 8
		ld			e, a
		ld			d, 0
		add			hl, de
		ld			de, VRAM_SPT3
		add			hl, de
		ex			de, hl			; DE = sheet address of row 0
		ld			hl, [WK_T1]
		ld			b, 16
	wt_loop:
		push		bc
		push		hl
		ld			h, d
		ld			l, e
		ld			a, SPT3_HI
		call		vram_write_addr
		pop			hl
		push		bc
		ld			bc, (8 << 8) | IO_VDP_PORT0
		otir
		pop			bc
		; DE += 128 (next sheet line)
		push		hl
		ld			h, d
		ld			l, e
		ld			bc, 128
		add			hl, bc
		ex			de, hl
		pop			hl
		pop			bc
		djnz		wt_loop
		ret
		endscope

; -----------------------------------------------------------------------------
;	Expand the 1-bit digit font into tiles PX5-PX14 of the sheet.
;	Each font byte (8 dots, bit7 = leftmost) becomes the left half
;	of a tile row in color 6 (white); the right half stays 0.
; -----------------------------------------------------------------------------
		scope		sc_write_digit_tiles
write_digit_tiles::
		ld			hl, digit_font
		ld			[WK_T1], hl		; font pointer (walks sequentially)
		xor			a, a
		ld			[WK_EN_I], a	; digit index (init-time reuse)
	wdt_digit:
		; DE = sheet address of tile (5 + digit), row 0
		ld			a, [WK_EN_I]
		add			a, 5
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl
		ld			de, VRAM_SPT3
		add			hl, de
		ex			de, hl
		ld			b, 16			; 16 rows
	wdt_row:
		push		bc
		push		de
		; expand one font byte into WK_CMDBUF (8 bytes)
		ld			hl, [WK_T1]
		ld			a, [hl]
		inc			hl
		ld			[WK_T1], hl
		ld			hl, WK_CMDBUF
		ld			c, a
		ld			b, 4
	wdt_exp:
		xor			a, a
		rl			c
		jr			nc, wdt_e0
		ld			a, 0x60			; left dot of the pair: color 6
	wdt_e0:
		rl			c
		jr			nc, wdt_e1
		or			a, 0x06			; right dot of the pair
	wdt_e1:
		ld			[hl], a
		inc			hl
		djnz		wdt_exp
		ld			b, 4
		xor			a, a
	wdt_z:
		ld			[hl], a
		inc			hl
		djnz		wdt_z
		; write the expanded row to the sheet
		pop			de
		push		de
		ld			h, d
		ld			l, e
		ld			a, SPT3_HI
		call		vram_write_addr
		ld			hl, WK_CMDBUF
		ld			bc, (8 << 8) | IO_VDP_PORT0
		otir
		pop			de
		; DE += 128 (next sheet line)
		ld			h, d
		ld			l, e
		ld			bc, 128
		add			hl, bc
		ex			de, hl
		pop			bc
		djnz		wdt_row
		ld			a, [WK_EN_I]
		inc			a
		ld			[WK_EN_I], a
		cp			a, 10
		jr			nz, wdt_digit
		ret
		endscope

		scope		sc_init_sprites
init_sprites::
		ld			hl, player_tile
		xor			a, a			; PX0
		call		write_tile
		ld			hl, sword_tile
		ld			a, 1			; PX1
		call		write_tile
		ld			hl, enemy_tile
		ld			a, 2			; PX2
		call		write_tile
		ld			hl, heart_tile
		ld			a, 3			; PX3
		call		write_tile
		ld			hl, coin_tile
		ld			a, 4			; PX4
		call		write_tile
		ld			hl, innkeeper_tile
		ld			a, 15			; PX15 (M5)
		call		write_tile
		ld			hl, shopkeeper_tile
		ld			a, SHOP_TILE	; 249, PY15 band (M9)
		call		write_tile
		ld			hl, flappy_tile
		ld			a, 240			; PY15 PX0 (M8: moved, see write_tile)
		call		write_tile
		ld			hl, dash_tile
		ld			a, 241			; PY15 PX1 (M8: moved)
		call		write_tile
		ld			hl, boss_tl_tile
		ld			a, BOSS_TILE_TL
		call		write_tile
		ld			hl, boss_tr_tile
		ld			a, BOSS_TILE_TR
		call		write_tile
		ld			hl, boss_bl_tile
		ld			a, BOSS_TILE_BL
		call		write_tile
		ld			hl, boss_br_tile
		ld			a, BOSS_TILE_BR
		call		write_tile
		ld			hl, tile_wave
		ld			a, WAVE_TILE
		call		write_tile
		ld			hl, tile_slash
		ld			a, SLASH_TILE
		call		write_tile
		ld			hl, tile_orb
		ld			a, ORB_TILE
		call		write_tile
		; VER 1.2: walk / second frames and the abyss bolt
		; are staged in from ROM bank 3 (page 1 is full)
		ld			hl, 512
		ld			a, WALK_TILE_A
		call		stage_tile
		ld			hl, 640
		ld			a, WALK_TILE_B
		call		stage_tile
		ld			hl, 768
		ld			a, MOCO_TILE_B
		call		stage_tile
		ld			hl, 896
		ld			a, DASH_TILE_B
		call		stage_tile
		ld			hl, 1024
		ld			a, FLAPPY_TILE_B
		call		stage_tile
		ld			hl, 1152
		ld			a, BOLT_TILE
		call		stage_tile
		; VER 1.4 tiles (bank 3 offsets 1280-2432)
		ld			hl, 1280
		ld			a, CHEST_TILE
		call		stage_tile
		ld			hl, 1408
		ld			a, CHEST_OPEN_TILE
		call		stage_tile
		ld			hl, 1536
		ld			a, GUARD_TILE
		call		stage_tile
		ld			hl, 1664
		ld			a, GUARD_TILE_B
		call		stage_tile
		ld			hl, 1792
		ld			a, ELDER_TILE
		call		stage_tile
		ld			hl, 1920
		ld			a, ELDER_TILE_B
		call		stage_tile
		ld			hl, 2048
		ld			a, SDASH_TILE
		call		stage_tile
		ld			hl, 2176
		ld			a, SDASH_TILE_B
		call		stage_tile
		ld			hl, 2304
		ld			a, STAL_TILE
		call		stage_tile
		; VER 1.6 tiles (bank 3 offsets 2432-3072)
		ld			hl, 2432
		ld			a, CHAL_TILE
		call		stage_tile
		ld			hl, 2560
		ld			a, CHAL_DOWN_TILE
		call		stage_tile
		ld			hl, 2688
		ld			a, GLOW_TILE
		call		stage_tile
		ld			hl, 2816
		ld			a, GLOW_TILE_B
		call		stage_tile
		ld			hl, 2944
		ld			a, BANE_TILE
		call		stage_tile
		call		write_digit_tiles

		; All 29 planes start as terminators (Y = 216);
		; update_sprite rewrites every plane on the first frame.
		; (VER 1.2.1: both SAT copies, 0x30000 and 0x30180.)
		ld			hl, VRAM_SAT3
		ld			a, SAT3_HI
		call		vram_write_addr
		ld			b, 29
		call		ai_fill
		ld			hl, VRAM_SAT3B
		ld			a, SAT3_HI
		call		vram_write_addr
		ld			b, 29
		call		ai_fill
		ret
	ai_fill:
		push		bc
		ld			a, 216
		out			[IO_VDP_PORT0], a
		xor			a, a
		ld			b, 7
	ai_zero:
		out			[IO_VDP_PORT0], a
		djnz		ai_zero
		pop			bc
		djnz		ai_fill
		ret
		endscope

; -----------------------------------------------------------------------------
;	Stage one 128-byte tile from ROM bank 3 into RAM and
;	write it to the pattern sheet.
;	in) HL = offset inside bank 3, A = pattern number.
; -----------------------------------------------------------------------------
		scope		sc_stage_tile
stage_tile::
		ld			[WK_TINT_PAT], a
		ld			de, 0x8000
		add			hl, de
		ld			a, SPRT_BANK
		ld			[0x7000], a
		ld			de, WK_STAGE
		ld			bc, 128
		ldir
		ld			a, 2
		ld			[0x7000], a		; data bank back in the window
		ld			hl, WK_STAGE
		ld			a, [WK_TINT_PAT]
		jp			write_tile
		endscope

; -----------------------------------------------------------------------------
;	Stage one tile from ROM bank 3 and write it with the
;	sword tint applied (the walk frames hold the sword).
;	in) HL = offset inside bank 3, A = pattern number.
; -----------------------------------------------------------------------------
		scope		sc_stage_tint_tile
stage_tint_tile::
		ld			[WK_TINT_PAT], a
		ld			de, 0x8000
		add			hl, de
		ld			a, SPRT_BANK
		ld			[0x7000], a
		ld			de, WK_STAGE
		ld			bc, 128
		ldir
		ld			a, 2
		ld			[0x7000], a
		ld			hl, WK_STAGE
		ld			a, [WK_TINT_PAT]
		jp			tint_tile
		endscope

; -----------------------------------------------------------------------------
;	Sword tint (M9): the blade colour follows the sword
;	level -- Lv1 gray (13, the colour the tiles are drawn
;	in), Lv2 light gray (15), Lv3 white (6), Lv4 gold (14).
;	Both the swing tile (PX1) and the sword in the player's
;	hand (PX0 -- its blade dots are the only colour-13
;	dots in that tile) are rewritten with colour 13
;	replaced by the level's colour. Called at every run
;	start (start_game) and after a sword purchase.
; -----------------------------------------------------------------------------
sword_tint_table::
		defb		13, 15, 6, 14

		scope		sc_apply_sword_tint
apply_sword_tint::
		ld			a, [WK_SWORD_LV]
		ld			e, a
		ld			d, 0
		ld			hl, sword_tint_table
		add			hl, de
		ld			a, [hl]
		ld			[WK_TINT], a
		ld			hl, player_tile
		xor			a, a			; PX0
		call		tint_tile
		ld			hl, 512
		ld			a, WALK_TILE_A	; VER 1.2: the walk frames hold
		call		stage_tint_tile	; the sword too (bank 3 data)
		ld			hl, 640
		ld			a, WALK_TILE_B
		call		stage_tint_tile
		ld			hl, sword_tile
		ld			a, 1			; PX1
		jp			tint_tile
		endscope

; -----------------------------------------------------------------------------
;	Copy one tile into WK_SATBUF with colour 13 replaced by
;	WK_TINT, then write it to the pattern sheet.
;	in) HL = tile data, A = pattern number. WK_SATBUF is
;	safe scratch here: update_sprite rebuilds it every
;	frame, and every caller runs before the next rebuild.
; -----------------------------------------------------------------------------
		scope		sc_tint_tile
tint_tile::
		ld			[WK_TINT_PAT], a
		ld			de, WK_SATBUF
		ld			b, 128
	tt_loop:
		push		bc
		ld			a, [hl]
		inc			hl
		call		tint_byte
		ld			[de], a
		inc			de
		pop			bc
		djnz		tt_loop
		ld			hl, WK_SATBUF
		ld			a, [WK_TINT_PAT]
		jp			write_tile
		endscope

; -----------------------------------------------------------------------------
;	Replace colour 13 by WK_TINT in both nibbles of A.
;	in/out) A = byte. Destroys B and C.
; -----------------------------------------------------------------------------
		scope		sc_tint_byte
tint_byte::
		ld			b, a			; B = the original byte
		and			a, 0xF0
		cp			a, 0xD0
		jr			nz, tb_hi_keep
		ld			a, [WK_TINT]
		add			a, a
		add			a, a
		add			a, a
		add			a, a			; A = tint colour << 4
		jr			tb_hi_set
	tb_hi_keep:
		ld			a, b
		and			a, 0xF0
	tb_hi_set:
		ld			c, a			; C = the new high nibble
		ld			a, b
		and			a, 0x0F
		cp			a, 0x0D
		jr			nz, tb_lo_keep
		ld			a, [WK_TINT]
		jr			tb_lo_set
	tb_lo_keep:
		ld			a, b
		and			a, 0x0F
	tb_lo_set:
		or			a, c
		ret
		endscope

; -----------------------------------------------------------------------------
;	Wait for the next frame boundary (poll FI in Port#4).
;	FI is the frame-interrupt factor: Port#4 bit0 reads 1 while
;	the factor is pending, and writing bit0 = 1 clears it (the
;	same write has bit7 = 0, which keeps LockExtReg released).
;	The wait first polls until FI reads 1 -- if the previous
;	frame's work overran a boundary, that boundary is still
;	pending and the wait returns at once, so an overrun costs
;	only the frame it overran -- and then clears FI, so the
;	next wait targets the following boundary. Each main-loop
;	iteration therefore consumes exactly one frame boundary:
;	the game updates once per frame and its speed is locked
;	to the VDP frame rate (60 Hz), independent of CPU speed
;	(design principle, SPEC section 2).
;	Port#4 is used instead of S#0 so the wait never touches R#15
;	(no clash with wait_cmd's status-register selection) and
;	never needs the interrupt system: IE stays disabled (see
;	init_screen). On the fork, Port#4 bit0 mirrors S#0's F flag
;	(VDP.cc readIO case 4); the real V9968 semantics are those
;	of V9968.TXT [Port#4]. The main loop applies the scroll
;	registers immediately after this wait (see apply_scroll),
;	so the write lands inside the blanking interval and the
;	display never tears (M3.1 follow-up, user feedback).
; -----------------------------------------------------------------------------
		scope		sc_wait_vblank
wait_vblank::
	wait_fi:
		in			a, [VDP_PORT4]
		and			a, 0x01
		jr			z, wait_fi
		ld			a, 0x01			; clear FI (bit7=0: stay unlocked)
		out			[VDP_PORT4], a
		ret
		endscope

; VER 1.2: the VER 1.1 building collision boxes are gone.
; The town's buildings are non-solid background tiles
; now (see gen_maps.py); the player walks in front of
; them, as the user directed.

; -----------------------------------------------------------------------------
;	Area descriptors (M7; VER 1.2 layout). One record per area:
;	  +0 width (u16), +2 enemy table, +4 BGM song id,
;	  +5 tile map bank, +6 tile map offset inside the bank.
;	load_area expands a descriptor into WK_WORLD_W /
;	WK_WMAX_X / WK_CAM_MAX / WK_MAPBANK / WK_MAPPTR /
;	WK_BGM_DESIRED, builds the column-top table from the
;	map and (re)populates the enemies.
;	Design rule: every area starts and ends on a top-168 flat,
;	so an area transition can always place the player grounded
;	at Y = GROUND_Y on the far side. The tower's east edge is
;	a wall: area 4 (the black corridor) is entered through
;	the tower's black door only. VER 1.5.1: edge exits exist
;	only on the main chain (east 0->1->2->3, west 1->2->3->4
;	in reverse, plus the corridor's west edge back to the
;	tower). The branch / side areas (5-9) have NO edge exits:
;	they are entered and left by their door / path warps
;	only. (Before 1.5.1 their west edges exited into area-1
;	-- a different area -- and stranded the player.)
; -----------------------------------------------------------------------------
; Backdrop palette index per area (R#7): sky high for the
; outdoor areas, cave darkness, tower wall, the void.
backdrop_table::
		defb		1, 1, 1, 1, 1, 1, 1, 1, 1, 1

area_table::
		defw		256, en_town
		defb		0, MAP_TOWN_BANK
		defw		MAP_TOWN_OFFS
		defw		1536, en_field
		defb		1, MAP_FIELD_BANK
		defw		MAP_FIELD_OFFS
		defw		1024, en_cave
		defb		2, MAP_CAVE_BANK
		defw		MAP_CAVE_OFFS
		defw		768, en_tower
		defb		3, MAP_TOWER_BANK
		defw		MAP_TOWER_OFFS
		defw		512, en_final
		defb		3, MAP_FINAL_BANK
		defw		MAP_FINAL_OFFS
		; VER 1.4: the cave branches and field side paths
		; (SPEC2 section 13). Their songs follow their parent
		; areas: the cave song for the branches, the field
		; song for the side paths.
		defw		512, en_cavea
		defb		2, MAP_CAVEA_BANK
		defw		MAP_CAVEA_OFFS
		defw		640, en_caveb
		defb		2, MAP_CAVEB_BANK
		defw		MAP_CAVEB_OFFS
		defw		512, en_cavec
		defb		2, MAP_CAVEC_BANK
		defw		MAP_CAVEC_OFFS
		defw		352, en_hill
		defb		1, MAP_HILL_BANK
		defw		MAP_HILL_OFFS
		defw		352, en_valley
		defb		1, MAP_VALLEY_BANK
		defw		MAP_VALLEY_OFFS

; -----------------------------------------------------------------------------
;	Enemy placement tables (M7), one per area. Format: count
;	byte, then count records of 14 bytes in the RAM record
;	layout (see WK_EN_STATE): X (u16), attribute Y, type,
;	min X (u16), max X (u16), ground top, aux1, aux2, dir, HP,
;	reserved. init_enemies copies a record and sets alive = 1.
;	For ground types the attribute Y is top - 16 and never
;	changes; for the flappy, aux1 is the flight centre Y
;	(base Y) and aux2 the sine phase. The HP byte mirrors
;	enemy_hp_table (M9); init_enemies loads HP from the
;	per-type table, which is authoritative.
; -----------------------------------------------------------------------------
en_town::
		defb		0

en_field::
		defb		8
		; #0 moco, entrance plain (top 168)
		defw		104
		defb		152, 0
		defw		44, 164
		defb		168, 0, 0, 1, 2, 0
		; #1 moco, hill 1 plateau (top 136)
		defw		364
		defb		120, 0
		defw		344, 384
		defb		136, 0, 0, 0, 2, 0
		; #2 moco, valley floor (top 168)
		defw		532
		defb		152, 0
		defw		520, 544
		defb		168, 0, 0, 1, 2, 0
		; #3 moco, hill 2 plateau (top 128)
		defw		704
		defb		112, 0
		defw		664, 744
		defb		128, 0, 0, 0, 2, 0
		; #4 moco, east plain (top 168)
		defw		1000
		defb		152, 0
		defw		940, 1060
		defb		168, 0, 0, 1, 2, 0
		; #5 dashhorn, entrance plain (top 168)
		defw		120
		defb		152, 2
		defw		56, 184
		defb		168, 0, 0, 0, 4, 0
		; #6 dashhorn, hill 2 plateau (top 128)
		defw		700
		defb		112, 2
		defw		656, 752
		defb		128, 0, 0, 1, 4, 0
		; #7 dashhorn, second valley (top 168)
		defw		1360
		defb		152, 2
		defw		1340, 1396
		defb		168, 0, 0, 0, 4, 0

en_cave::
		defb		8
		; VER 1.4: placements follow the redesigned hall
		; (SPEC2 section 13); flappy ranges are the outer
		; bounds of the random turnaround (span >= 96).
		; #0 flappy, entrance (ground top 168, centre Y 116)
		defw		224
		defb		116, 1
		defw		160, 280
		defb		168, 116, 0, 0, 2, 0
		; #1 flappy, door A shelf (ground top 152, centre 100)
		defw		344
		defb		100, 1
		defw		296, 424
		defb		152, 100, 32, 1, 2, 0
		; #2 moco, door B flat (top 168). The patrol
		; starts 24 dots east of the door B landing
		; (448): a patrol crossing a warp landing
		; would hit the player the moment they
		; return (found by the VER 1.4 stal tour).
		defw		496
		defb		152, 0
		defw		472, 512
		defb		168, 0, 0, 0, 2, 0
		; #3 flappy, east slope (ground top 160, centre 108)
		defw		696
		defb		108, 1
		defw		664, 760
		defb		160, 108, 16, 0, 2, 0
		; #4 moco, door C flat (top 168). Patrol
		; stays west of the door C landing (800)
		; for the same reason as #2.
		defw		752
		defb		152, 0
		defw		728, 776
		defb		168, 0, 0, 1, 2, 0
		; #5 flappy, exit rise (ground top 160, centre 108)
		defw		952
		defb		108, 1
		defw		896, 1008
		defb		160, 108, 48, 1, 2, 0
		; #6 stalactite, the B-C slope (floor top 152)
		defw		600
		defb		16, 6
		defw		600, 600
		defb		152, 0, 0, 0, 1, 0
		; #7 stalactite, the exit rise (floor top 160)
		defw		920
		defb		16, 6
		defw		920, 920
		defb		160, 0, 0, 0, 1, 0

en_tower::
		defb		6
		; #0 moco, entrance flat (top 168)
		defw		120
		defb		152, 0
		defw		60, 200
		defb		168, 0, 0, 0, 2, 0
		; #1 flappy, stairs (ground top 144, centre Y 96)
		defw		400
		defb		96, 1
		defw		360, 440
		defb		144, 96, 0, 1, 2, 0
		; #2 dashhorn, entrance flat (top 168)
		defw		180
		defb		152, 2
		defw		100, 240
		defb		168, 0, 0, 1, 4, 0
		; #3 moco, descent (top 152)
		defw		480
		defb		136, 0
		defw		456, 504
		defb		152, 0, 0, 0, 2, 0
		; #4 flappy, boss door flat (ground top 168, centre Y 116)
		defw		640
		defb		116, 1
		defw		600, 690
		defb		168, 116, 24, 0, 2, 0
		; #5 dashhorn, boss door flat (top 168)
		defw		660
		defb		152, 2
		defw		600, 736
		defb		168, 0, 0, 0, 4, 0

en_final::
		defb		0

; VER 1.4 branch / side area placements (SPEC2 section 13).
en_cavea::
		defb		4
		; #0 flappy, west rise (ground top 152, centre 100)
		defw		176
		defb		100, 1
		defw		120, 232
		defb		152, 100, 0, 0, 2, 0
		; #1 elder flappy, east flat (centre 116)
		defw		360
		defb		116, 4
		defw		320, 424
		defb		168, 116, 24, 1, 5, 0
		; #2 moco, chest flat (top 168)
		defw		448
		defb		152, 0
		defw		424, 488
		defb		168, 0, 0, 1, 2, 0
		; #3 stalactite, east flat approach (floor top 168)
		defw		400
		defb		16, 6
		defw		400, 400
		defb		168, 0, 0, 0, 1, 0

en_caveb::
		defb		4
		; #0 elder flappy, over the lake (ground 176, centre 124)
		defw		320
		defb		124, 4
		defw		264, 392
		defb		176, 124, 0, 0, 5, 0
		; #1 elder flappy, east shore (centre 116)
		defw		480
		defb		116, 4
		defw		448, 560
		defb		168, 116, 32, 1, 5, 0
		; #2 moco, east shore (top 168)
		defw		560
		defb		152, 0
		defw		520, 616
		defb		168, 0, 0, 1, 2, 0
		; #3 stalactite, west shore (floor top 168)
		defw		200
		defb		16, 6
		defw		200, 200
		defb		168, 0, 0, 0, 1, 0

en_cavec::
		defb		3
		; #0 the GUARDIAN (kind 3), before the good chest
		defw		400
		defb		152, 3
		defw		368, 472
		defb		168, 0, 0, 1, 12, 0
		; #1 flappy, west hall (centre 116)
		defw		200
		defb		116, 1
		defw		120, 232
		defb		168, 116, 16, 0, 2, 0
		; #2 stalactite, mid hall (floor top 168)
		defw		288
		defb		16, 6
		defw		288, 288
		defb		168, 0, 0, 0, 1, 0

en_hill::
		defb		2
		; #0 moco, summit plateau (top 144)
		defw		200
		defb		128, 0
		defw		176, 256
		defb		144, 0, 0, 0, 2, 0
		; #1 moco, west slope (top 160)
		defw		96
		defb		144, 0
		defw		72, 120
		defb		160, 0, 0, 1, 2, 0

en_valley::
		defb		2
		; #0 elder flappy, over the pond (centre 116)
		defw		160
		defb		116, 4
		defw		96, 224
		defb		168, 116, 0, 0, 5, 0
		; #1 elder flappy, east rise (ground 152, centre 100)
		defw		280
		defb		100, 4
		defw		232, 336
		defb		152, 100, 24, 1, 5, 0

; Per-type data: sprite tile (PX) and kill gold (SPEC2 section 4).
enemy_tile_table::
		defb		2, 240, 241			; moco, flappy, dashhorn (M8: PY15 band)
		defb		18, 20, 22			; VER 1.4: guardian, elder flappy, strong dashhorn
		defb		24					; VER 1.4: falling stalactite
enemy_gold_table::
		defb		10, 15, 20			; moco, flappy, dashhorn
		defb		150, 40, 60			; VER 1.4: guardian, elder flappy, strong dashhorn
		defb		0					; VER 1.4: a stalactite pays nothing
; Sword damage per sword level (SPEC2 section 4): Lv1..Lv4.
sword_dmg_table::
		defb		1, 2, 3, 5
; Enemy HP per type (M9, SPEC2 section 4): moco, flappy,
; dashhorn. init_enemies loads HP from this table (the
; placement tables carry the same values; this table rules).
; With the sword damage above: moco / flappy fall in 2 hits
; at Lv1 and 1 hit from Lv2 on; the dashhorn takes 4 / 2 /
; 2 / 1 hits at Lv1 / Lv2 / Lv3 / Lv4. VER 1.4 kinds: the
; guardian (12: a branch mini-boss, below VALG's boss-class
; HP), the elder flappy (5) and the strong dashhorn (8).
enemy_hp_table::
		defb		2, 2, 4, 12, 5, 8, 1
; Sword upgrade prices (M9, SPEC2 section 4): the price of
; going from level (index + 1) to the next: Lv1->2, 2->3, 3->4.
sword_price_table::
		defw		100, 300, 800

; -----------------------------------------------------------------------------
;	VER 1.4: door / path warps (SPEC2 section 13.2). Entry
;	(9 bytes): source area, key (0 = UP, 1 = DOWN), source X
;	range (min, max: the warp fires while the grounded
;	player's left edge is inside), destination area,
;	destination X. The destination Y and camera are derived
;	from the destination column top by do_warp. The table
;	ends with a 0xFF source byte.
; -----------------------------------------------------------------------------
warp_table::
		; cave hall door A <-> the crystal grotto
		defb		2, 0
		defw		248, 272
		defb		5
		defw		32
		defb		5, 0
		defw		0, 28
		defb		2
		defw		264
		; cave hall door B <-> the underground lake
		defb		2, 0
		defw		432, 464
		defb		6
		defw		32
		defb		6, 0
		defw		0, 28
		defb		2
		defw		448
		; cave hall door C <-> the fallen pillars
		defb		2, 0
		defw		784, 816
		defb		7
		defw		32
		defb		7, 0
		defw		0, 28
		defb		2
		defw		800
		; field path 1 <-> the hilltop (UP out, DOWN back)
		defb		1, 0
		defw		484, 516
		defb		8
		defw		24
		defb		8, 1
		defw		8, 40
		defb		1
		defw		504
		; field path 2 <-> the valley shore (DOWN out, UP back)
		defb		1, 1
		defw		1132, 1164
		defb		9
		defw		24
		defb		9, 0
		defw		8, 40
		defb		1
		defw		1152
		defb		0xFF

; -----------------------------------------------------------------------------
;	VER 1.4: treasure chests (SPEC2 section 13.3). Entry
;	(8 bytes): area, opened-flag bit in WK_CHEST_OPEN,
;	world X (u16), ground top, kind (0 = gold, 1 = life
;	herb), gold amount (u16; unused for the herb), pad.
;	At most one chest per area. The gold chests total
;	100 + 250 + 100 = 450 G; the two herbs are worth the
;	150 G shop price each but pay out in HP, not coin.
; -----------------------------------------------------------------------------
chest_table::
		; 8 bytes per entry: area, flag bit, X (word),
		; ground top, kind (0 gold / 1 herb), amount
		; (word). chest_resolve strides 8 -- a trailing
		; pad byte here once made every entry 9 bytes
		; and no chest ever resolved (VER 1.4 diag7).
		; #0 the crystal grotto: 100 G
		defb		5, 0
		defw		472
		defb		168, 0
		defw		100
		; #1 the underground lake: a life herb
		defb		6, 1
		defw		600
		defb		168, 1
		defw		0
		; #2 the fallen pillars, behind the guardian: 250 G
		defb		7, 2
		defw		472
		defb		168, 0
		defw		250
		; #3 the hilltop summit: 100 G
		defb		8, 3
		defw		216
		defb		144, 0
		defw		100
		; #4 the valley shore: a life herb
		defb		9, 4
		defw		328
		defb		152, 1
		defw		0

; VER 1.4: initial turnaround re-roll countdowns per enemy
; slot (staggered so a screenful of flappies does not change
; its ranges in lockstep).
flap_count_table::
		defb		67, 131, 89, 173, 113, 149, 97, 191

; Flappy vertical sine, 64 phases, amplitude 16 dots.
sine_table::
		defb		0, 2, 3, 5, 6, 8, 9, 11, 12, 13, 14, 15, 15, 16, 16, 16
		defb		16, 16, 16, 15, 15, 14, 13, 12, 11, 9, 8, 6, 5, 3, 2, 0
		defb		0, -2, -3, -5, -6, -8, -9, -11, -12, -13, -14, -15, -15, -16, -16, -16
		defb		-16, -16, -16, -15, -15, -14, -13, -12, -11, -9, -8, -6, -5, -3, -2, 0

; -----------------------------------------------------------------------------
;	Load an area: expand its descriptor into the work
;	variables, build the column-top table from its tile map
;	and populate its enemies. In) A = area id.
;	Clobbers A, BC, DE, HL. Does not move the player or the
;	camera: callers place the player, then call
;	reset_ring_current to rebuild the scroll ring.
;	Reaching the cave / tower sets the matching progress flag
;	(SPEC2 section 5; the save format itself is unchanged).
; -----------------------------------------------------------------------------
		scope		sc_load_area
load_area::
		ld			[WK_AREA], a
		; backdrop (R#7) follows the area: it is the palette
		; index the MSK band and the screen border show.
		push		af
		ld			l, a
		ld			h, 0
		ld			de, backdrop_table
		add			hl, de
		ld			a, [hl]
		ld			b, 7
		call		vdp_wreg
		pop			af
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl			; * 8 (descriptor size)
		ld			de, area_table
		add			hl, de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_WORLD_W], de
		ex			de, hl			; DE = descriptor + 2
		ld			hl, [WK_WORLD_W]
		ld			bc, -16
		add			hl, bc
		ld			[WK_WMAX_X], hl
		ld			hl, [WK_WORLD_W]
		ld			bc, -256
		add			hl, bc
		jr			c, la_cam_ok	; width >= 256: no borrow, carry set
		ld			hl, 0
	la_cam_ok:
		ld			[WK_CAM_MAX], hl
		ex			de, hl			; HL = descriptor + 2
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		push		de				; enemy table (for init_enemies)
		ld			a, [hl]			; BGM song id
		inc			hl
		ld			[WK_BGM_DESIRED], a
		ld			a, [hl]			; tile map bank
		inc			hl
		ld			[WK_MAPBANK], a
		ld			e, [hl]
		inc			hl
		ld			d, [hl]			; tile map offset inside its bank
		ld			hl, 0x8000
		add			hl, de
		ld			[WK_MAPPTR], hl
		; column count = width / 8
		ld			hl, [WK_WORLD_W]
		srl			h
		rr			l
		srl			h
		rr			l
		srl			h
		rr			l
		ld			a, l
		ld			[WK_COLS], a
		; VER 1.5.2: copy this area's animated-column list
		; (precomputed by gen_maps.py; anim_cols_table in
		; bank 2, 32-byte stride) for the tile animator,
		; and park the sweep until the next phase change.
		ld			a, [WK_AREA]
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl
		add			hl, hl		; HL = area * 32
		ld			de, ANIM_COLS_TABLE
		add			hl, de
		ld			a, [hl]		; the list length
		ld			[WK_ANIM_NCOLS], a
		inc			hl
		ld			de, WK_ANIM_COLS
		ld			c, a
		ld			b, 0
		or			a, a
		jr			z, la_ac_done
		ldir
	la_ac_done:
		ld			a, 0xFF
		ld			[WK_ANIM_IDX], a
		ld			[WK_ANIM_COL], a
		; --- build WK_COLTOP: for every column, the top of
		; its first solid tile (0xFF when it has none) ---
		ld			hl, [WK_MAPPTR]
		ld			[WK_T1], hl		; map cursor
		ld			hl, WK_COLTOP
		ld			[WK_T2], hl		; tops cursor
		ld			a, [WK_COLS]
		ld			[WK_EN_I], a	; columns left (init-time reuse)
	la_col_loop:
		ld			hl, [WK_T1]
		ld			a, [WK_MAPBANK]
		ld			[0x7000], a
		ld			de, WK_COLBUF
		ld			bc, MAP_ROWS
		ldir
		ld			[WK_T1], hl
		ld			a, 2
		ld			[0x7000], a		; data bank back in the window
		; scan the column for its first solid tile
		ld			hl, WK_COLBUF
		ld			b, MAP_ROWS
		ld			c, 0			; row
	la_scan:
		ld			a, [hl]
		inc			hl
		push		hl
		push		bc
		ld			e, a
		ld			d, 0
		ld			hl, TILE_ATTR_ADDR
		add			hl, de
		ld			a, [hl]
		pop			bc
		pop			hl
		and			a, 0x01
		jr			nz, la_found
		inc			c
		djnz		la_scan
		ld			a, 0xFF			; no solid tile in this column
		jr			la_store
	la_found:
		ld			a, c
		add			a, a
		add			a, a
		add			a, a			; top = row * 8
	la_store:
		ld			hl, [WK_T2]
		ld			[hl], a
		inc			hl
		ld			[WK_T2], hl
		ld			a, [WK_EN_I]
		dec			a
		ld			[WK_EN_I], a
		jp			nz, la_col_loop	; (jp: the VER 1.5.2 anim scan below la_store pushed this out of jr range)
		pop			hl				; enemy table
		call		init_enemies
		; VER 1.4: resolve this area's chest (if any) and
		; stir the frame counter into the flappy RNG, so
		; the turnaround pattern differs from visit to visit
		call		chest_resolve
		call		rng_stir
		; progress flags: cave / tower reached
		ld			a, [WK_AREA]
		cp			a, 2
		jr			z, la_flag_cave
		cp			a, 3
		jr			z, la_flag_tower
		ret
	la_flag_cave:
		ld			a, [WK_FLAGS]
		or			a, 0x02
		ld			[WK_FLAGS], a
		ret
	la_flag_tower:
		ld			a, [WK_FLAGS]
		or			a, 0x04
		ld			[WK_FLAGS], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Populate the enemy state from a placement table (M7).
;	In) HL = table (count byte, then 14-byte records).
;	Slots past the count are marked dead.
; -----------------------------------------------------------------------------
		scope		sc_init_enemies
init_enemies::
		ld			a, [hl]
		inc			hl
		ld			[WK_EN_COUNT], a
		ld			[WK_T1], hl		; table cursor
		xor			a, a
		ld			[WK_EN_I], a
	ie_loop:
		ld			a, [WK_EN_I]
		call		enemy_ptr		; HL = record
		ex			de, hl			; DE = record
		ld			a, [WK_EN_I]
		ld			b, a
		ld			a, [WK_EN_COUNT]
		cp			a, b
		jr			z, ie_dead		; index == count: dead slot
		jr			c, ie_dead		; index > count: dead slot
		ld			hl, [WK_T1]
		ld			bc, 14
		ldir					; copies +0..+13; DE -> +14
		ld			[WK_T1], hl
		; M9: HP comes from the per-type table (enemy_hp_table),
		; indexed by the record's type byte (+3) into +12. The
		; placement byte carries the same value; the table rules.
		push		hl
		ld			h, d
		ld			l, e
		ld			bc, -11			; DE was record + 14 -> +3 (type)
		add			hl, bc
		ld			a, [hl]
		ld			c, a
		ld			b, 0
		ld			hl, enemy_hp_table
		add			hl, bc
		ld			a, [hl]			; A = HP of this type
		ld			h, d
		ld			l, e
		ld			bc, -2			; -> record + 12 (HP)
		add			hl, bc
		ld			[hl], a
		pop			hl
		ld			a, 1
		ld			[de], a		; alive = 1
		; VER 1.4: a flappy kind (1 / 4) remembers its
		; placement range in WK_FLAP_BASE -- the outer
		; bounds the random turnaround never crosses --
		; and starts with a staggered re-roll countdown
		; in record +15.
		push		de				; record + 14
		ld			h, d
		ld			l, e
		ld			bc, -11
		add			hl, bc			; record + 3 (type)
		ld			a, [hl]
		cp			a, 1
		jr			z, ie_flap
		cp			a, 4
		jr			nz, ie_flap_done
	ie_flap:
		ld			h, d
		ld			l, e
		ld			bc, -10
		add			hl, bc			; record + 4 (min X)
		ld			a, [WK_EN_I]
		add			a, a
		add			a, a			; slot * 4
		ld			e, a
		ld			d, 0
		push		hl
		ld			hl, WK_FLAP_BASE
		add			hl, de
		ex			de, hl			; DE = base entry
		pop			hl
		ld			bc, 4
		ldir					; base min / max saved
		ld			a, [WK_EN_I]
		ld			e, a
		ld			d, 0
		ld			hl, flap_count_table
		add			hl, de
		ld			b, [hl]			; B = initial countdown
		pop			hl				; record + 14
		push		hl
		inc			hl				; record + 15
		ld			[hl], b
	ie_flap_done:
		pop			de
		jr			ie_next
	ie_dead:
		ld			hl, 14
		add			hl, de			; HL = record + 14
		xor			a, a
		ld			[hl], a		; alive = 0
	ie_next:
		ld			a, [WK_EN_I]
		inc			a
		ld			[WK_EN_I], a
		cp			a, ENEMY_MAX
		jp			nz, ie_loop		; (jp: the VER 1.4 flappy block outgrew jr range)
		ret
		endscope

; -----------------------------------------------------------------------------
;	Address of enemy A's state record.
;	in)  A = enemy index (0..ENEMY_MAX-1)
;	out) HL = WK_EN_STATE + 16 * A
; -----------------------------------------------------------------------------
		scope		sc_enemy_ptr
enemy_ptr::
		ld			l, a
		ld			h, 0
		add			hl, hl			; x2
		add			hl, hl			; x4
		add			hl, hl			; x8
		add			hl, hl			; x16
		ld			de, WK_EN_STATE
		add			hl, de
		ret
		endscope

; -----------------------------------------------------------------------------
;	Horizontal overlap of two 16-dot spans.
;	in)  HL = left edge of span A, DE = left edge of span B (u16)
;	out) carry set when [A, A+16) and [B, B+16) overlap.
;	Destroys HL, DE, BC and A.
; -----------------------------------------------------------------------------
		scope		sc_overlap_x16
overlap_x16::
		push		hl
		ld			bc, 16
		add			hl, bc			; A + 16
		or			a, a
		sbc			hl, de			; vs B
		jr			z, ov_no_p		; A + 16 == B: no overlap
		jr			c, ov_no_p		; A + 16 < B: no overlap
		pop			hl				; HL = A
		ex			de, hl			; HL = B, DE = A
		ld			bc, 16
		add			hl, bc			; B + 16
		or			a, a
		sbc			hl, de			; vs A
		jr			z, ov_no
		jr			c, ov_no
		scf
		ret
	ov_no_p:
		pop			hl
	ov_no:
		xor			a, a			; carry clear
		ret
		endscope

; -----------------------------------------------------------------------------
;	Vertical overlap of the player with another 16-dot-tall span.
;	in)  A = the other span's attribute Y
;	out) carry set when the spans overlap vertically.
;	Destroys A and B.
; -----------------------------------------------------------------------------
		scope		sc_overlap_y16
overlap_y16::
		ld			b, a			; B = other Y
		ld			a, [WK_PLAYER_Y]
		add			a, 16			; player bottom
		cp			a, b
		jr			z, oy_no		; bottom == other top
		jr			c, oy_no		; bottom < other top
		ld			a, b
		add			a, 16			; other bottom
		ld			b, a
		ld			a, [WK_PLAYER_Y]
		cp			a, b
		jr			z, oy_no		; top == other bottom
		jr			nc, oy_no		; top > other bottom
		scf
		ret
	oy_no:
		xor			a, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Apply contact damage to the player. HP dropping to 0 sends the
;	player back to the town entrance with full HP; gold is kept
;	(demo-friendly rule, see SPEC M4). Otherwise a short hop and
;	INV_FRAMES of invincibility prevent instant re-hits.
;	VER 1.5: the hop gains a horizontal knockback -- the player
;	is pushed away from the damage source (whose world X anchor
;	the caller stored in WK_DMG_X) for KB_FRAMES frames at
;	KB_SPEED dots per frame, applied in update_player through
;	the ordinary move routines, so terrain, boxes and the boss
;	arena seal all clamp it as usual. A centred hit (the source
;	anchor equals the player's X) pushes backward, away from
;	the way the player faces.
; -----------------------------------------------------------------------------
		scope		sc_apply_damage
apply_damage::
		ld			a, SE_DAMAGE	; M5: damage sound
		call		se_start
		ld			a, [WK_HP]
		sub			a, DMG_PER_HIT
		jr			z, ad_die
		jr			c, ad_die
		ld			[WK_HP], a
		ld			a, INV_FRAMES
		ld			[WK_INV_T], a
		; VER 1.5: knockback direction, away from the source
		ld			hl, [WK_PLAYER_X]
		ld			de, [WK_DMG_X]
		or			a, a
		sbc			hl, de
		jr			z, ad_kb_back	; centred: push backward
		jr			c, ad_kb_left	; player left of the source
		xor			a, a		; player right of it: knock right
		jr			ad_kb_set
	ad_kb_left:
		ld			a, 1
		jr			ad_kb_set
	ad_kb_back:
		ld			a, [WK_FACING]
		xor			a, 1		; the side opposite the facing
	ad_kb_set:
		ld			[WK_KB_DIR], a
		ld			a, KB_FRAMES
		ld			[WK_KB_T], a
		; small hop (M4)
		ld			a, -5
		ld			[WK_PLAYER_VY], a
		xor			a, a
		ld			[WK_ON_GROUND], a
		ret
	ad_die:
		; M6: no instant respawn. The game-over window opens
		; (mode 1) and asks: SPACE revives in town (the M4
		; behaviour, see respawn_town), X returns to the
		; title screen. HP is 0 while the window is open
		; (the death path above never stored the subtraction,
		; so store the 0 explicitly) and update_sprite hides
		; the fallen player.
		xor			a, a
		ld			[WK_HP], a
		ld			hl, msg_text_dead
		ld			[WK_MSG_TEXT], hl
		ld			a, 1
		ld			[WK_MSG_MODE], a
		call		msg_draw
		ld			a, 1
		ld			[WK_MSG], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.4: the flappy RNG. A 16-bit Galois LFSR (polynomial
;	0xB400, period 65535) in WK_RNG; each call steps it twice
;	and returns the XOR of its two bytes. Seeded at start_game
;	from WK_FRAME (the title wait -- player timing) and
;	stirred at every load_area, so a fresh power-on never
;	replays the same sequence. A test harness may poke
;	WK_RNG (0xC160) with a known value to make every later
;	draw deterministic.
;	out) A = random byte. Clobbers A, HL.
; -----------------------------------------------------------------------------
		scope		sc_rng_next
rng_next::
		ld			hl, [WK_RNG]
		call		rng_step
		call		rng_step
		ld			[WK_RNG], hl
		ld			a, h
		xor			a, l
		ret
	rng_step:
		srl			h
		rr			l
		ret			nc				; no tap: done
		ld			a, h
		xor			a, 0xB4
		ld			h, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.4: stir the frame counter into the RNG state
;	(called at every load_area). Clobbers A, HL.
; -----------------------------------------------------------------------------
		scope		sc_rng_stir
rng_stir::
		ld			hl, [WK_RNG]
		ld			a, [WK_FRAME]
		xor			a, l
		ld			l, a
		ld			a, [WK_FRAME]
		rlca
		rlca
		xor			a, h
		ld			h, a
		ld			a, h
		or			a, l
		jr			nz, rs_ok		; never leave the LFSR at 0
		ld			hl, 0xACE1
	rs_ok:
		ld			[WK_RNG], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.4: the falling stalactite (kind 6, SPEC2 13.7).
;	State (aux1): 0 hanging, 1 wobbling (the telegraph --
;	STAL_WOBBLE_T frames, the sprite shakes via
;	update_sprite), 2 falling (vy in aux2, gravity up to
;	MAX_FALL_VY). It shatters when its bottom reaches the
;	floor top in record +8. Contact damage and sword hits
;	ride the shared code after the dispatch: the record Y
;	is its live position, and with HP 1 a sword hit breaks
;	it in mid-fall; hanging, it sits above sword reach, so
;	it cannot be broken in place -- no special-casing.
;	In) IX = state record.
; -----------------------------------------------------------------------------
		scope		sc_stalactite_move
stalactite_move::
		ld			a, [ix + 9]		; state
		or			a, a
		jr			z, sm_hang
		cp			a, 1
		jr			z, sm_wobble
		; --- falling: accelerate, move, test the floor ---
		ld			a, [ix + 10]	; vy
		cp			a, MAX_FALL_VY
		jr			nc, sm_fall_go
		inc			a
		ld			[ix + 10], a
	sm_fall_go:
		ld			b, a
		ld			a, [ix + 2]		; attribute Y
		add			a, b
		ld			[ix + 2], a
		add			a, 16			; bottom edge
		cp			a, [ix + 8]		; floor top
		ret			c				; still airborne
		ld			[ix + 14], 0	; shatter on the floor
		ld			a, SE_BHIT
		jp			se_start
	sm_wobble:
		ld			a, [ix + 10]
		dec			a
		ld			[ix + 10], a
		ret			nz
		ld			[ix + 9], 2		; let go
		ld			[ix + 10], 0	; vy = 0
		ret
	sm_hang:
		; trigger: |player X - stalactite X| <= STAL_TRIGGER
		ld			hl, [WK_PLAYER_X]
		ld			e, [ix + 0]
		ld			d, [ix + 1]
		or			a, a
		sbc			hl, de			; HL = signed distance
		bit			7, h
		jr			z, sm_dist_ok	; >= 0 already
		ld			a, l
		cpl
		ld			l, a
		ld			a, h
		cpl
		ld			h, a
		inc			hl				; HL = |distance|
	sm_dist_ok:
		ld			a, h
		or			a, a
		ret			nz				; 256+ dots away
		ld			a, l
		cp			a, STAL_TRIGGER + 1
		ret			nc				; out of trigger range
		ld			[ix + 9], 1		; start wobbling
		ld			[ix + 10], STAL_WOBBLE_T
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.4: re-roll one flappy's turnaround range inside its
;	placement bounds (WK_FLAP_BASE + slot * 4; SPEC2 13.5).
;	Two shrink amounts (0-28 dots per side, steps of 4) are
;	drawn and then reduced until the remaining span is at
;	least 48 dots, so any placement span stays safe. The
;	sine phase jumps a little too, and the countdown (record
;	+15) restarts at 150-213 frames. In) IX = the record,
;	WK_EN_I = its slot. Clobbers A, BC, DE, HL.
; -----------------------------------------------------------------------------
		scope		sc_flap_reroll
flap_reroll::
		ld			a, [WK_EN_I]
		add			a, a
		add			a, a			; slot * 4
		ld			e, a
		ld			d, 0
		ld			hl, WK_FLAP_BASE
		add			hl, de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]			; DE = base min
		inc			hl
		ld			c, [hl]
		inc			hl
		ld			b, [hl]			; BC = base max
		push		de				; base min
		push		bc				; base max
		ld			l, c
		ld			h, b
		or			a, a
		sbc			hl, de			; HL = base span
		ld			[WK_T1], hl
		call		rng_next
		and			a, 0x07
		add			a, a
		add			a, a
		ld			[WK_T2], a		; shrinkL = 0..28 step 4
		call		rng_next
		and			a, 0x07
		add			a, a
		add			a, a
		ld			b, a			; B = shrinkR
		ld			a, [WK_T2]
		ld			c, a			; C = shrinkL
	fr_fit:
		ld			a, c
		or			a, b
		jr			z, fr_apply		; nothing left to give back
		ld			hl, [WK_T1]
		ld			a, c
		add			a, b			; total shrink (<= 56)
		ld			e, a
		ld			d, 0
		or			a, a
		sbc			hl, de			; remaining span
		ld			de, 48
		or			a, a
		sbc			hl, de
		jr			nc, fr_apply	; remaining >= 48: good
		ld			a, c
		or			a, a
		jr			z, fr_r_only
		sub			a, 4
		ld			c, a
	fr_r_only:
		ld			a, b
		or			a, a
		jr			z, fr_fit
		sub			a, 4
		ld			b, a
		jr			fr_fit
	fr_apply:
		pop			hl				; base max
		ld			e, b
		ld			d, 0
		or			a, a
		sbc			hl, de			; new max = base max - shrinkR
		ld			[ix + 6], l
		ld			[ix + 7], h
		pop			hl				; base min
		ld			e, c
		ld			d, 0
		add			hl, de			; new min = base min + shrinkL
		ld			[ix + 4], l
		ld			[ix + 5], h
		call		rng_next
		and			a, 0x0F
		ld			b, a
		ld			a, [ix + 10]	; sine phase
		add			a, b
		ld			[ix + 10], a
		call		rng_next
		and			a, 0x3F
		add			a, 150
		ld			[ix + 15], a	; next re-roll in 150-213 frames
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.4: resolve the current area's chest (if any) into
;	WK_CH_IDX / WK_CH_X / WK_CH_TOP / WK_CH_OPEN. Called by
;	load_area. Clobbers A, BC, DE, HL.
; -----------------------------------------------------------------------------
		scope		sc_chest_resolve
chest_resolve::
		ld			a, 0xFF
		ld			[WK_CH_IDX], a
		ld			hl, chest_table
		ld			b, CHEST_COUNT
		ld			c, 0			; C = chest index
	cr_loop:
		ld			a, [hl]			; entry area
		ld			d, a
		ld			a, [WK_AREA]
		cp			a, d
		jr			z, cr_found
		ld			de, 8
		add			hl, de
		inc			c
		djnz		cr_loop
		ret
	cr_found:
		ld			a, c
		ld			[WK_CH_IDX], a
		inc			hl				; skip the flag bit
		inc			hl				; X low byte
		ld			e, [hl]
		inc			hl
		ld			d, [hl]			; DE = chest X
		inc			hl				; ground top
		ld			[WK_CH_X], de
		ld			a, [hl]
		ld			[WK_CH_TOP], a
		ld			e, c
		ld			d, 0
		ld			hl, bit_mask_table
		add			hl, de
		ld			a, [WK_CHEST_OPEN]
		and			a, [hl]
		ld			[WK_CH_OPEN], a	; nonzero = already opened
		ret
		endscope

bit_mask_table::
		defb		1, 2, 4, 8, 16, 32, 64, 128

; -----------------------------------------------------------------------------
;	Enemy update (M4, generalised in M7): per-type movement,
;	sword hits, contact damage.
;	Movement is dispatched on the record's type byte:
;	  0 moco:     ground patrol at ENEMY_SPEED inside [min, max],
;	              turning at the ends (the M4 behaviour).
;	  1 flappy:   the same horizontal patrol, plus a sine-wave
;	              vertical bob: Y = base Y (aux1) + sine[phase],
;	              the phase (aux2) advancing one step per frame.
;	              It is not bound by the terrain; its lowest bob
;	              reaches sword height over its ground (aux1 is
;	              placed ground_top - 52, amplitude 16).
;	  2 dashhorn: a state machine in aux1 (timer in aux2):
;	              0 walk (patrol at ENEMY_SPEED; when the player
;	                stands on the same ground within DASH_TRIGGER
;	                dots in front, go to state 1),
;	              1 wind-up (DASH_WINDUP frames, standing still),
;	              2 charge (DASH_SPEED dots/frame in the facing
;	                direction until the patrol end, then flip
;	                direction and go to state 3),
;	              3 rest (DASH_REST frames, standing still).
;	Sword hits subtract the sword-level damage (sword_dmg_table)
;	from the enemy HP; at 0 the enemy dies and pays its per-type
;	gold (enemy_gold_table). HP is per type (enemy_hp_table,
;	M9): moco 2, flappy 2, dashhorn 4. A hit that does not
;	kill starts the record's +13 timer (ENEMY_FLASH_T): while
;	it runs, the sprite blinks (update_sprite) and further
;	sword hits are ignored, so one swing lands exactly one
;	hit, as with the boss; SE_BHIT plays for the hit.
;	Contact with the player (not invincible) deals the usual
;	damage.
; -----------------------------------------------------------------------------
		scope		sc_update_enemies
update_enemies::
		xor			a, a
		ld			[WK_EN_I], a
	ue_loop:
		ld			a, [WK_EN_I]
		call		enemy_ptr
		push		hl
		pop			ix				; IX = state record
		ld			a, [ix + 14]
		or			a, a
		jp			z, ue_next		; dead enemies stay dead
		; --- M9: hit-flash countdown (record +13) ---
		ld			a, [ix + 13]
		or			a, a
		jr			z, ue_flash_done
		dec			a
		ld			[ix + 13], a
	ue_flash_done:
		; --- per-type movement (VER 1.4 dispatch) ---
		ld			a, [ix + 3]
		or			a, a
		jr			z, ue_moco
		cp			a, 1
		jr			z, ue_flappy
		cp			a, 4
		jr			z, ue_flappy	; elder flappy flies the same
		cp			a, 6
		jr			z, ue_stal
		cp			a, 3
		jr			z, ue_guard
		; kinds 2 and 5: the dash family at the base stats
		ld			a, DASH_TRIGGER
		ld			[WK_DASH_TRG], a
		ld			a, DASH_SPEED
		ld			[WK_DASH_SPD], a
		call		dash_move
		jr			ue_hit
	ue_guard:
		; kind 3: the guardian -- a bigger dash (SPEC2 13.4)
		ld			a, GUARD_TRIGGER
		ld			[WK_DASH_TRG], a
		ld			a, GUARD_SPEED
		ld			[WK_DASH_SPD], a
		call		dash_move
		jr			ue_hit
	ue_stal:
		call		stalactite_move
		jr			ue_hit
	ue_moco:
		call		patrol_move
		jr			ue_hit
	ue_flappy:
		call		patrol_move
		; vertical bob: phase advances, Y = base + sine[phase]
		ld			a, [ix + 10]
		inc			a
		ld			[ix + 10], a
		and			a, 0x3F
		ld			e, a
		ld			d, 0
		ld			hl, sine_table
		add			hl, de
		ld			a, [ix + 9]		; base Y
		add			a, [hl]			; + sine (signed; wraps mod 256)
		ld			[ix + 2], a
		; VER 1.4: the random turnaround countdown (record
		; +15); at zero the patrol range is re-rolled inside
		; the placement bounds, so the turn points wander
		ld			a, [ix + 15]
		dec			a
		ld			[ix + 15], a
		jr			nz, ue_hit
		call		flap_reroll
		jr			ue_hit
	ue_hit:
		; --- sword hit test ---
		ld			a, [WK_ATK_T]
		or			a, a
		jp			z, ue_contact	; (jp: ue_contact moved out of jr range in M9)
		ld			hl, [WK_PLAYER_X]
		ld			a, [WK_FACING]
		or			a, a
		jr			nz, ue_sw_l
		ld			bc, 16
		add			hl, bc			; sword box = player span shifted right
		jr			ue_sw_test
	ue_sw_l:
		ld			bc, 16
		or			a, a
		sbc			hl, bc			; sword box = player span shifted left
	ue_sw_test:
		ld			e, [ix + 0]
		ld			d, [ix + 1]		; DE = enemy X
		call		overlap_x16		; HL = sword left, DE = enemy left
		jr			nc, ue_contact
		ld			a, [ix + 2]		; enemy attribute Y
		call		overlap_y16
		jr			nc, ue_contact
		; M9: while the hit flash runs, this enemy cannot be
		; hit again (one swing = one hit); it stays dangerous,
		; so fall through to the contact test in that case.
		ld			a, [ix + 13]
		or			a, a
		jr			nz, ue_contact
		; hit: HP -= sword damage of the current sword level
		ld			a, [WK_SWORD_LV]
		ld			e, a
		ld			d, 0
		ld			hl, sword_dmg_table
		add			hl, de
		ld			a, [ix + 12]
		sub			a, [hl]
		jr			z, ue_killed
		jr			c, ue_killed
		ld			[ix + 12], a	; survives with reduced HP
		ld			a, ENEMY_FLASH_T
		ld			[ix + 13], a	; M9: flash + no-rehit window
		ld			a, SE_BHIT		; the boss's hit sound, reused
		call		se_start
		jr			ue_next
	ue_killed:
		ld			[ix + 14], 0
		ld			a, SE_KILL		; M5: kill / coin jingle
		call		se_start
		ld			a, [ix + 3]
		ld			e, a
		ld			d, 0
		ld			hl, enemy_gold_table
		add			hl, de
		ld			e, [hl]
		ld			d, 0			; DE = gold for this type
		ld			hl, [WK_GOLD]
		add			hl, de
		ld			de, GOLD_MAX + 1
		or			a, a
		sbc			hl, de
		jr			nc, ue_gold_cap	; reached 10000: cap at GOLD_MAX
		ld			hl, [WK_GOLD]
		ld			a, [ix + 3]
		ld			e, a
		ld			d, 0
		push		hl
		ld			hl, enemy_gold_table
		add			hl, de
		ld			e, [hl]
		ld			d, 0
		pop			hl
		add			hl, de
		jr			ue_gold_done
	ue_gold_cap:
		ld			hl, GOLD_MAX
	ue_gold_done:
		ld			[WK_GOLD], hl
		jr			ue_next
		; --- contact damage test ---
	ue_contact:
		ld			a, [WK_INV_T]
		or			a, a
		jr			nz, ue_next		; invincible: no re-hit
		ld			e, [ix + 0]
		ld			d, [ix + 1]
		ld			hl, [WK_PLAYER_X]
		call		overlap_x16		; HL = player left, DE = enemy left
		jr			nc, ue_next
		ld			a, [ix + 2]
		call		overlap_y16
		jr			nc, ue_next
		ld			e, [ix + 0]
		ld			d, [ix + 1]
		ld			[WK_DMG_X], de	; VER 1.5: knockback source
		call		apply_damage
	ue_next:
		ld			a, [WK_EN_I]
		inc			a
		ld			[WK_EN_I], a
		cp			a, ENEMY_MAX
		jp			nz, ue_loop
		ret
		endscope


; -----------------------------------------------------------------------------
;	M8: the boss fight. VALG the Shadow Eater King waits
;	behind the door drawn at the far end of the tower (the
;	flat at top 168, X 576-767). Pressing UP in front of the
;	door (player X 704-752, grounded) opens his speech in the
;	message window; when the window closes, the main loop
;	calls boss_start and the fight runs until one side falls.
;	While WK_BOSS_ACT = 1 the move routines seal the player's
;	X into the arena [576, 752], and the two tower enemies
;	placed inside the arena leave at the start.
;	The boss has its own state machine (not an enemy record):
;	  0 walk:    approach the player at the phase speed
;	             (1 dot/frame; phase 2: 2). When the gap to
;	             the player closes to 8 dots, go to wind-up.
;	             After BOSS_WALK_SPAN walk frames, leap if
;	             the leap timer has run out.
;	  1 wind-up: stand still (24 frames; phase 2: 16).
;	  2 swing:   12 frames; the slash plane shows and a
;	             16-dot box in front of the boss (the body's
;	             lower 24 lines) damages the player.
;	  3 rest:    stand still (30 frames; phase 2: 20; after
;	             a leap landing 36 / 24), then back to walk.
;	  4 air:     leap with gravity, drifting toward the
;	             player at the walk speed; on landing,
;	             shockwaves run along the ground (phase 1:
;	             toward the facing; phase 2: both ways).
;	Phase 2 starts at HP <= BOSS_PHASE2_HP. A sword hit costs
;	the sword-level damage (sword_dmg_table), grants the boss
;	BOSS_HIT_INV frames of invincibility (blink) and plays
;	SE_BHIT. Body contact, the slash and the waves all use
;	the normal damage rule (apply_damage, gated by the
;	player's invincibility). At HP 0 the boss pays BOSS_GOLD
;	gold and the dying sequence runs (WK_BOSS_ACT = 2):
;	BOSS_DYING_T frames of fast blinking with the player and
;	the enemies frozen, then game_clear and the ending.
; -----------------------------------------------------------------------------
		scope		sc_try_boss_door
try_boss_door::
		; grounded on the flat, facing a boss door
		ld			a, [WK_ON_GROUND]
		or			a, a
		ret			z
		ld			a, [WK_PLAYER_Y]
		cp			a, GROUND_Y
		ret			nz
		ld			a, [WK_AREA]
		cp			a, 3
		jr			z, tbd_tower
		cp			a, 4
		ret			nz				; only the two boss doors exist
		; --- the final door (area 4, east end) ---
		ld			hl, [WK_PLAYER_X]
		ld			de, FINAL_DOOR_MIN_X
		or			a, a
		sbc			hl, de
		ret			c				; left of the door range
		ld			hl, [WK_PLAYER_X]
		ld			de, FINAL_DOOR_MAX_X + 1
		or			a, a
		sbc			hl, de
		ret			nc				; right of the door range
		call		tbd_gate
		ret			nz				; fighting / speech already queued
		ld			a, [WK_CLEAR]
		or			a, a
		jr			nz, tbd_quiet_f
		ld			a, 1
		ld			[WK_BOSS_KIND], a	; NULGARDE
		ld			hl, msg_text_final
		jr			tbd_challenge
	tbd_quiet_f:
		ld			hl, msg_text_quiet_final
		jr			tbd_open
	tbd_tower:
		; --- the tower door (area 3, east end) ---
		ld			hl, [WK_PLAYER_X]
		ld			de, DOOR_MIN_X
		or			a, a
		sbc			hl, de
		ret			c				; left of the door range
		ld			hl, [WK_PLAYER_X]
		ld			de, DOOR_MAX_X + 1
		or			a, a
		sbc			hl, de
		ret			nc				; right of the door range
		call		tbd_gate
		ret			nz				; fighting / speech already queued
		ld			a, [WK_CLEAR]
		or			a, a
		jr			nz, tbd_quiet
		; VALG beaten? then the door leads to the black corridor
		ld			a, [WK_FLAGS]
		and			a, 0x08
		jr			nz, tbd_enter_final
		xor			a, a
		ld			[WK_BOSS_KIND], a	; VALG
		ld			hl, msg_text_boss
	tbd_challenge:
		push		hl
		ld			a, 1
		ld			[WK_BOSS_PEND], a
		ld			a, SE_ROAR
		call		se_start
		pop			hl
		jr			tbd_open
	tbd_enter_final:
		ld			a, 3
		ld			[WK_EXIT], a	; do_transition performs the switch
		ret
	tbd_quiet:
		ld			hl, msg_text_quiet
	tbd_open:
		ld			[WK_MSG_TEXT], hl
		xor			a, a
		ld			[WK_MSG_MODE], a	; mode 0 window (UP/SPACE/X closes)
		call		msg_draw
		ld			a, 1
		ld			[WK_MSG], a
		ret
		endscope

; Shared door gate: returns Z when a challenge may start
; (boss dormant and no speech queued), NZ otherwise.
		scope		sc_tbd_gate
tbd_gate::
		ld			a, [WK_BOSS_ACT]
		or			a, a
		ret			nz
		ld			a, [WK_BOSS_PEND]
		or			a, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Start the fight (called by the main loop on the first
;	frame after the door speech window closed).
; -----------------------------------------------------------------------------
		scope		sc_boss_start
boss_start::
		xor			a, a
		ld			[WK_BOSS_PEND], a
		ld			a, 1
		ld			[WK_BOSS_ACT], a
		; expand the kind record into the work variables
		ld			a, [WK_BOSS_KIND]
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl			; kind * 8
		ld			e, l
		ld			d, h
		add			hl, hl			; kind * 16
		add			hl, de			; kind * 24 (record size)
		ld			de, boss_kind_table
		add			hl, de
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_HP], a
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_PH2], a
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_BOSS_GOLDW], de
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_SPD1], a
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_SPD2], a
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_WU1], a
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_WU2], a
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_RS1], a
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_RS2], a
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_LR1], a
		ld			a, [hl]
		inc			hl
		ld			[WK_BOSS_LR2], a
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_BOSS_X], de	; spawn X
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_BMIN_X], de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_BMAX_X], de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_ARENA_MIN], de
		push		hl				; keep the record cursor
		ld			h, d
		ld			l, e
		ld			bc, -15
		add			hl, bc
		ld			[WK_AMIN15], hl	; wave despawn bound
		pop			hl
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_ARENA_MAX], de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		ld			[WK_T2], de		; arena enemy clear threshold
		; fixed state
		ld			a, BOSS_TOP_Y
		ld			[WK_BOSS_Y], a
		xor			a, a
		ld			[WK_BOSS_STATE], a	; walk
		ld			[WK_BOSS_T], a
		ld			[WK_BOSS_DIR], a	; face right, toward the player
		ld			[WK_BOSS_INV], a
		ld			[WK_BOSS_VY], a
		ld			[WK_BOSS_JT], a		; the first leap may come at once
		ld			[WK_BOSS_ALT], a
		ld			hl, -1
		ld			[WK_WAVEA_X], hl
		ld			[WK_WAVEB_X], hl
		ld			a, WAVE_Y
		ld			[WK_WAVEA_Y], a
		ld			[WK_WAVEB_Y], a
		ld			a, WAVE_TILE
		ld			[WK_WAVEA_T], a
		ld			[WK_WAVEB_T], a
		call		write_boss_tiles	; the kind's face goes on stage
		; the arena enemies (placements at X >= the kind's
		; threshold) leave
		xor			a, a
		ld			[WK_EN_I], a
	bs_loop:
		ld			a, [WK_EN_I]
		call		enemy_ptr
		push		hl
		pop			ix				; IX = state record
		ld			a, [ix + 14]
		or			a, a
		jr			z, bs_next		; already dead
		ld			l, [ix + 0]
		ld			h, [ix + 1]
		ld			de, [WK_T2]
		or			a, a
		sbc			hl, de
		jr			c, bs_next		; west of the arena: it stays
		ld			[ix + 14], 0
	bs_next:
		ld			a, [WK_EN_I]
		inc			a
		ld			[WK_EN_I], a
		cp			a, ENEMY_MAX
		jr			nz, bs_loop
		ld			a, 4
		ld			[WK_BGM_DESIRED], a	; boss theme at the loop boundary
		ret
		endscope

; Per-kind boss parameters (VER 1.2). Record (24 bytes):
; HP, phase-2 HP, gold (u16), speeds 1/2, wind-ups 1/2,
; rests 1/2, landing rests 1/2, spawn X, boss min / max X,
; arena min / max X, arena-enemy clear threshold X.
boss_kind_table::
		; kind 0: VALG, the tower mid-boss (VER 1.1 values;
		; gold rebalanced 500 -> 300, the orb is not his)
		defb		20, 10
		defw		300
		defb		1, 2
		defb		24, 16
		defb		30, 20
		defb		36, 24
		defw		608, 584, 720, 576, 752, 560
		; kind 1: NULGARDE, king of the abyss (final boss):
		; tougher, faster, and armed with the abyss bolt
		defb		32, 16
		defw		500
		defb		2, 3
		defb		20, 14
		defb		26, 18
		defb		30, 22
		defw		416, 264, 448, 256, 496, 0

; Write the current kind's four tiles over patterns 242-245,
; so a fight always shows its own boss whatever happened
; before (the two kinds share the pattern slots).
		scope		sc_write_boss_tiles
write_boss_tiles::
		ld			a, [WK_BOSS_KIND]
		or			a, a
		jr			nz, wbt_nul
		ld			hl, boss_tl_tile
		ld			a, BOSS_TILE_TL
		call		write_tile
		ld			hl, boss_tr_tile
		ld			a, BOSS_TILE_TR
		call		write_tile
		ld			hl, boss_bl_tile
		ld			a, BOSS_TILE_BL
		call		write_tile
		ld			hl, boss_br_tile
		ld			a, BOSS_TILE_BR
		jp			write_tile
	wbt_nul:
		ld			hl, 0
		ld			a, BOSS_TILE_TL
		call		stage_tile
		ld			hl, 128
		ld			a, BOSS_TILE_TR
		call		stage_tile
		ld			hl, 256
		ld			a, BOSS_TILE_BL
		call		stage_tile
		ld			hl, 384
		ld			a, BOSS_TILE_BR
		jp			stage_tile
		endscope

; -----------------------------------------------------------------------------
;	Clear all boss state (run start, revival, title): the
;	fight can always be attempted again from a fresh boss.
; -----------------------------------------------------------------------------
		scope		sc_boss_reset
boss_reset::
		xor			a, a
		ld			[WK_BOSS_ACT], a
		ld			[WK_BOSS_PEND], a
		ld			hl, -1
		ld			[WK_WAVEA_X], hl
		ld			[WK_WAVEB_X], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	The player's sword box left edge (the enemy test's box):
;	the player span shifted 16 dots toward the facing.
;	out) HL = sword box left. Destroys A, BC.
; -----------------------------------------------------------------------------
		scope		sc_sword_box_left
sword_box_left::
		ld			hl, [WK_PLAYER_X]
		ld			a, [WK_FACING]
		or			a, a
		jr			nz, sbl_l
		ld			bc, 16
		add			hl, bc
		ret
	sbl_l:
		ld			bc, 16
		or			a, a
		sbc			hl, bc
		ret
		endscope

; -----------------------------------------------------------------------------
;	Boss hit tests. boss_body_hit: carry when the player's
;	16x16 span overlaps the boss's 32x32 body (tested as two
;	16-dot halves plus a 32-line vertical test).
;	boss_box_hit: in) HL = world left of a 16-dot-wide box;
;	the box spans the body's lower 24 lines (top = boss
;	Y + 8); carry on overlap with the player.
; -----------------------------------------------------------------------------
		scope		sc_boss_body_hit
boss_body_hit::
		ld			hl, [WK_PLAYER_X]
		ld			de, [WK_BOSS_X]
		call		overlap_x16		; player vs the body's left half
		jr			c, bbh_y
		ld			hl, [WK_BOSS_X]
		ld			de, 16
		add			hl, de
		ex			de, hl			; DE = the body's right half
		ld			hl, [WK_PLAYER_X]
		call		overlap_x16
		jr			nc, bbh_no
	bbh_y:
		ld			a, [WK_PLAYER_Y]
		add			a, 16
		ld			b, a			; player bottom
		ld			a, [WK_BOSS_Y]	; boss top
		cp			a, b
		jr			nc, bbh_no		; boss top >= player bottom
		add			a, 32
		ld			b, a			; boss bottom
		ld			a, [WK_PLAYER_Y]
		cp			a, b
		jr			nc, bbh_no		; player top >= boss bottom
		scf
		ret
	bbh_no:
		xor			a, a
		ret
		endscope

		scope		sc_boss_box_hit
boss_box_hit::
		ld			de, [WK_PLAYER_X]
		call		overlap_x16		; HL = box left (in), DE = player left
		jr			nc, bxh_no
		ld			a, [WK_PLAYER_Y]
		add			a, 16
		ld			b, a			; player bottom
		ld			a, [WK_BOSS_Y]
		add			a, 8			; band top
		cp			a, b
		jr			nc, bxh_no		; band top >= player bottom
		add			a, 24
		ld			b, a			; band bottom
		ld			a, [WK_PLAYER_Y]
		cp			a, b
		jr			nc, bxh_no		; player top >= band bottom
		scf
		ret
	bxh_no:
		xor			a, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	The slash box left edge for the boss's facing.
;	out) HL = box left. Destroys A, DE.
; -----------------------------------------------------------------------------
		scope		sc_boss_slash_box
boss_slash_box::
		ld			a, [WK_BOSS_DIR]
		or			a, a
		jr			nz, bsb_l
		ld			hl, [WK_BOSS_X]
		ld			de, 32
		add			hl, de
		ret
	bsb_l:
		ld			hl, [WK_BOSS_X]
		ld			de, 16
		or			a, a
		sbc			hl, de
		ret
		endscope

; -----------------------------------------------------------------------------
;	Shockwave spawn X for a travel direction (in) A = dir):
;	ahead of the boss's body on that side. out) HL = X.
; -----------------------------------------------------------------------------
		scope		sc_boss_wave_x
boss_wave_x::
		or			a, a
		jr			nz, bwx_l
		ld			hl, [WK_BOSS_X]
		ld			de, 32
		add			hl, de
		ret
	bwx_l:
		ld			hl, [WK_BOSS_X]
		ld			de, 16
		or			a, a
		sbc			hl, de
		ret
		endscope

; -----------------------------------------------------------------------------
;	Clamp HL into the boss's arena range [BOSS_MIN_X,
;	BOSS_MAX_X]. Destroys A, DE.
; -----------------------------------------------------------------------------
		scope		sc_boss_clamp_x
boss_clamp_x::
		push		hl
		ld			de, [WK_BMIN_X]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			nc, bcx_hi		; at/above the minimum: fine
		ld			hl, [WK_BMIN_X]
	bcx_hi:
		push		hl
		ld			de, [WK_BMAX_X]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, bcx_done		; below the maximum: fine
		jr			z, bcx_done
		ld			hl, [WK_BMAX_X]
	bcx_done:
		ret
		endscope

; -----------------------------------------------------------------------------
;	Phase test for the current boss. out) carry set in phase 2
;	(HP at or below the kind's threshold, WK_BOSS_PH2).
; -----------------------------------------------------------------------------
		scope		sc_boss_is_ph2
boss_is_ph2::
		ld			a, [WK_BOSS_PH2]
		ld			b, a
		ld			a, [WK_BOSS_HP]
		cp			a, b
		ret			c				; HP < threshold: phase 2
		ret			nz				; HP > threshold: phase 1
		scf							; HP == threshold: phase 2
		ret
		endscope

; -----------------------------------------------------------------------------
;	Face the player (centre against centre) into WK_BOSS_DIR.
; -----------------------------------------------------------------------------
		scope		sc_boss_face
boss_face::
		ld			hl, [WK_BOSS_X]
		ld			de, 16
		add			hl, de
		ex			de, hl			; DE = boss centre
		ld			hl, [WK_PLAYER_X]
		ld			bc, 8
		add			hl, bc			; HL = player centre
		or			a, a
		sbc			hl, de
		jr			c, bf_left		; the player is to the left
		xor			a, a
		ld			[WK_BOSS_DIR], a	; face right
		ret
	bf_left:
		ld			a, 1
		ld			[WK_BOSS_DIR], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Boss walk state: face the player, step toward him at the
;	phase speed, then either leap (timer permitting) or, when
;	the gap closes to 8 dots, start the wind-up. NULGARDE
;	alternates leaps with abyss-bolt casts (state 5).
; -----------------------------------------------------------------------------
		scope		sc_boss_walk
boss_walk::
		call		boss_face
	bw_move:
		call		boss_is_ph2
		ld			a, [WK_BOSS_SPD1]
		jr			nc, bw_spd
		ld			a, [WK_BOSS_SPD2]
	bw_spd:
		ld			b, a			; B = the phase walk speed
	bw_step:
		ld			hl, [WK_BOSS_X]
		ld			a, [WK_BOSS_DIR]
		or			a, a
		jr			nz, bw_left
		ld			e, b
		ld			d, 0
		add			hl, de
		jr			bw_clamp
	bw_left:
		ld			e, b
		ld			d, 0
		or			a, a
		sbc			hl, de
	bw_clamp:
		call		boss_clamp_x
		ld			[WK_BOSS_X], hl
		; walk timer: the leap check comes first
		ld			a, [WK_BOSS_T]
		inc			a
		ld			[WK_BOSS_T], a
		cp			a, BOSS_WALK_SPAN
		jr			c, bw_gap		; not yet
		ld			a, [WK_BOSS_JT]
		or			a, a
		jr			nz, bw_gap		; the leap is not ready
		; NULGARDE alternates: leap, cast, leap, cast...
		ld			a, [WK_BOSS_KIND]
		or			a, a
		jr			z, bw_leap
		ld			a, [WK_BOSS_ALT]
		or			a, a
		jr			nz, bw_cast
		ld			a, 1
		ld			[WK_BOSS_ALT], a
	bw_leap:
		ld			a, 4
		ld			[WK_BOSS_STATE], a	; airborne
		ld			a, BOSS_JUMP_VY
		ld			[WK_BOSS_VY], a
		ld			a, BOSS_LEAP_GAP
		ld			[WK_BOSS_JT], a
		xor			a, a
		ld			[WK_BOSS_T], a
		ret
	bw_cast:
		xor			a, a
		ld			[WK_BOSS_ALT], a
		ld			a, 5
		ld			[WK_BOSS_STATE], a	; cast
		ld			a, 30
		ld			[WK_BOSS_T], a
		ld			a, BOSS_LEAP_GAP
		ld			[WK_BOSS_JT], a
		ret
	bw_gap:
		; the gap between the two spans (0 when they overlap)
		ld			hl, [WK_BOSS_X]
		ld			de, 32
		add			hl, de
		ex			de, hl			; DE = boss right edge
		ld			hl, [WK_PLAYER_X]
		or			a, a
		sbc			hl, de			; player left - boss right
		jr			nc, bw_gap_v	; the player is to the right
		ld			hl, [WK_PLAYER_X]
		ld			de, 16
		add			hl, de
		ex			de, hl			; DE = player right edge
		ld			hl, [WK_BOSS_X]
		or			a, a
		sbc			hl, de			; boss left - player right
		jr			nc, bw_gap_v
		ld			hl, 0			; overlapping: gap 0
	bw_gap_v:
		ld			a, h
		or			a, a
		ret			nz				; gap >= 256: keep walking
		ld			a, l
		cp			a, 9
		ret			nc				; gap > 8: keep walking
		ld			a, 1
		ld			[WK_BOSS_STATE], a	; wind-up
		call		boss_is_ph2
		ld			a, [WK_BOSS_WU1]
		jr			nc, bw_wu_set
		ld			a, [WK_BOSS_WU2]
	bw_wu_set:
		ld			[WK_BOSS_T], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Boss airborne state: gravity, drift toward the player's
;	side at the walk speed, and the landing (shockwaves +
;	rest). The facing was set by the walk state at the leap.
; -----------------------------------------------------------------------------
		scope		sc_boss_air
boss_air::
		ld			a, [WK_BOSS_VY]
		ld			b, a
		ld			a, [WK_BOSS_Y]
		add			a, b
		ld			[WK_BOSS_Y], a
		ld			a, b
		cp			a, MAX_FALL_VY
		jr			z, ba_drift		; at the fall cap
		inc			a
		ld			[WK_BOSS_VY], a
	ba_drift:
		call		boss_is_ph2
		ld			a, [WK_BOSS_SPD1]
		jr			nc, ba_spd
		ld			a, [WK_BOSS_SPD2]
	ba_spd:
		ld			b, a
	ba_step:
		ld			hl, [WK_BOSS_X]
		ld			a, [WK_BOSS_DIR]
		or			a, a
		jr			nz, ba_left
		ld			e, b
		ld			d, 0
		add			hl, de
		jr			ba_clamp
	ba_left:
		ld			e, b
		ld			d, 0
		or			a, a
		sbc			hl, de
	ba_clamp:
		call		boss_clamp_x
		ld			[WK_BOSS_X], hl
		; landing?
		ld			a, [WK_BOSS_Y]
		cp			a, BOSS_TOP_Y
		ret			c				; still above the ground line
		ld			a, BOSS_TOP_Y
		ld			[WK_BOSS_Y], a
		xor			a, a
		ld			[WK_BOSS_VY], a
		ld			a, 3
		ld			[WK_BOSS_STATE], a	; rest
		call		boss_is_ph2
		ld			a, [WK_BOSS_LR1]
		jr			nc, ba_rest_set
		ld			a, [WK_BOSS_LR2]
	ba_rest_set:
		ld			[WK_BOSS_T], a
		; shockwave A runs toward the facing (a ground wave:
		; the slot's Y and pattern are set accordingly)
		ld			a, [WK_BOSS_DIR]
		ld			[WK_WAVEA_DIR], a
		call		boss_wave_x
		ld			[WK_WAVEA_X], hl
		ld			a, WAVE_Y
		ld			[WK_WAVEA_Y], a
		ld			a, WAVE_TILE
		ld			[WK_WAVEA_T], a
		; shockwave B runs the other way: for VALG only in
		; phase 2; NULGARDE always fires both ways
		ld			a, [WK_BOSS_KIND]
		or			a, a
		jr			nz, ba_wave_b
		call		boss_is_ph2
		jr			nc, ba_se		; VALG phase 1: one wave only
	ba_wave_b:
		ld			a, [WK_BOSS_DIR]
		xor			a, 1
		ld			[WK_WAVEB_DIR], a
		call		boss_wave_x
		ld			[WK_WAVEB_X], hl
		ld			a, WAVE_Y
		ld			[WK_WAVEB_Y], a
		ld			a, WAVE_TILE
		ld			[WK_WAVEB_T], a
	ba_se:
		ld			a, SE_SWING		; the landing thud (noise burst)
		call		se_start
		ret
		endscope

; -----------------------------------------------------------------------------
;	Shockwaves: move at WAVE_SPEED toward their direction,
;	die at the arena ends, and damage the player on contact
;	(the usual invincibility gate). Wave B mirrors wave A.
; -----------------------------------------------------------------------------
		scope		sc_update_waves
update_waves::
		; --- wave A ---
		ld			hl, [WK_WAVEA_X]
		inc			hl
		ld			a, h
		or			a, l
		jr			z, uwave_b		; inactive (X was 0xFFFF)
		dec			hl				; HL = wave X
		ld			a, [WK_WAVEA_DIR]
		or			a, a
		jr			nz, uwa_l
		ld			de, WAVE_SPEED
		add			hl, de
		jr			uwave_a_bounds
	uwa_l:
		ld			de, WAVE_SPEED
		or			a, a
		sbc			hl, de
	uwave_a_bounds:
		push		hl
		ld			de, [WK_AMIN15]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, uwa_off		; X + 16 <= arena left: out
		push		hl
		ld			de, [WK_WORLD_W]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			nc, uwa_off		; X >= area width: out
		ld			[WK_WAVEA_X], hl
		ld			a, [WK_INV_T]
		or			a, a
		jr			nz, uwave_b		; invincible: no hit
		ld			de, [WK_PLAYER_X]
		call		overlap_x16		; HL = wave left, DE = player left
		jr			nc, uwave_b
		ld			a, [WK_WAVEA_Y]
		call		overlap_y16
		jr			nc, uwave_b
		ld			[WK_DMG_X], hl	; VER 1.5: HL = the wave's X
		call		apply_damage
		jr			uwave_b
	uwa_off:
		ld			hl, -1
		ld			[WK_WAVEA_X], hl
	uwave_b:
		; --- wave B ---
		ld			hl, [WK_WAVEB_X]
		inc			hl
		ld			a, h
		or			a, l
		ret			z				; inactive
		dec			hl
		ld			a, [WK_WAVEB_DIR]
		or			a, a
		jr			nz, uwb_l
		ld			de, WAVE_SPEED
		add			hl, de
		jr			uwave_b_bounds
	uwb_l:
		ld			de, WAVE_SPEED
		or			a, a
		sbc			hl, de
	uwave_b_bounds:
		push		hl
		ld			de, [WK_AMIN15]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, uwb_off
		push		hl
		ld			de, [WK_WORLD_W]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			nc, uwb_off
		ld			[WK_WAVEB_X], hl
		ld			a, [WK_INV_T]
		or			a, a
		ret			nz
		ld			de, [WK_PLAYER_X]
		call		overlap_x16
		ret			nc
		ld			a, [WK_WAVEB_Y]
		call		overlap_y16
		ret			nc
		ld			[WK_DMG_X], hl	; VER 1.5: HL = the wave's X
		call		apply_damage
		ret
	uwb_off:
		ld			hl, -1
		ld			[WK_WAVEB_X], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	The boss update: timers, the state dispatch, then the
;	hit tests (waves, body contact, the player's sword).
; -----------------------------------------------------------------------------
		scope		sc_update_boss
update_boss::
		ld			a, [WK_BOSS_ACT]
		or			a, a
		ret			z				; dormant: nothing to do
		cp			a, 2
		jp			z, ub_dying		; (jp: the handler sits far below)
		; timers that always run during the fight
		ld			a, [WK_BOSS_INV]
		or			a, a
		jr			z, ub_inv_done
		dec			a
		ld			[WK_BOSS_INV], a
	ub_inv_done:
		ld			a, [WK_BOSS_JT]
		or			a, a
		jr			z, ub_jt_done
		dec			a
		ld			[WK_BOSS_JT], a
	ub_jt_done:
		; dispatch on the state
		ld			a, [WK_BOSS_STATE]
		or			a, a
		jp			z, ub_walk
		cp			a, 1
		jp			z, ub_windup
		cp			a, 2
		jp			z, ub_swing
		cp			a, 3
		jp			z, ub_rest
		cp			a, 5
		jp			z, ub_cast
		call		boss_air		; state 4
		jp			ub_hits
	ub_cast:
		; NULGARDE's abyss bolt cast: face the player, loose
		; bolt A as the timer passes 22, and (phase 2 only)
		; bolt B as it passes 8; then rest.
		call		boss_face
		ld			a, [WK_BOSS_T]
		dec			a
		ld			[WK_BOSS_T], a
		cp			a, 22
		jr			nz, ub_cast_b
		ld			a, [WK_BOSS_DIR]
		ld			[WK_WAVEA_DIR], a
		call		boss_wave_x
		ld			[WK_WAVEA_X], hl
		ld			a, [WK_BOSS_Y]
		add			a, 6
		ld			[WK_WAVEA_Y], a	; the bolt flies at chest height
		ld			a, BOLT_TILE
		ld			[WK_WAVEA_T], a
		ld			a, SE_SWING
		call		se_start
	ub_cast_b:
		call		boss_is_ph2
		jr			nc, ub_cast_end	; phase 1: a single bolt
		ld			a, [WK_BOSS_T]
		cp			a, 8
		jr			nz, ub_cast_end
		ld			a, [WK_BOSS_DIR]
		ld			[WK_WAVEB_DIR], a
		call		boss_wave_x
		ld			[WK_WAVEB_X], hl
		ld			a, [WK_BOSS_Y]
		add			a, 6
		ld			[WK_WAVEB_Y], a
		ld			a, BOLT_TILE
		ld			[WK_WAVEB_T], a
		ld			a, SE_SWING
		call		se_start
	ub_cast_end:
		ld			a, [WK_BOSS_T]
		or			a, a
		jp			nz, ub_hits	; (jp: VER 1.5 code growth pushed
								; ub_hits out of jr range)
		ld			a, 3
		ld			[WK_BOSS_STATE], a	; rest
		call		boss_is_ph2
		ld			a, [WK_BOSS_RS1]
		jr			nc, ub_cast_rs
		ld			a, [WK_BOSS_RS2]
	ub_cast_rs:
		ld			[WK_BOSS_T], a
		jp			ub_hits
	ub_walk:
		call		boss_walk
		jp			ub_hits
	ub_windup:
		ld			a, [WK_BOSS_T]
		dec			a
		ld			[WK_BOSS_T], a
		jr			nz, ub_hits
		ld			a, 2
		ld			[WK_BOSS_STATE], a	; swing
		ld			a, BOSS_SWING_T
		ld			[WK_BOSS_T], a
		ld			a, SE_SWING
		call		se_start
		jp			ub_hits
	ub_swing:
		ld			a, [WK_INV_T]
		or			a, a
		jr			nz, ub_swing_t	; invincible: the slash cannot hit
		call		boss_slash_box
		call		boss_box_hit
		jr			nc, ub_swing_t
		ld			hl, [WK_BOSS_X]
		ld			de, 8
		add			hl, de		; the boss body's anchor
		ld			[WK_DMG_X], hl	; VER 1.5: knockback source
		call		apply_damage
	ub_swing_t:
		ld			a, [WK_BOSS_T]
		dec			a
		ld			[WK_BOSS_T], a
		jr			nz, ub_hits
		ld			a, 3
		ld			[WK_BOSS_STATE], a	; rest
		call		boss_is_ph2
		ld			a, [WK_BOSS_RS1]
		jr			nc, ub_rest_set
		ld			a, [WK_BOSS_RS2]
	ub_rest_set:
		ld			[WK_BOSS_T], a
		jp			ub_hits
	ub_rest:
		ld			a, [WK_BOSS_T]
		dec			a
		ld			[WK_BOSS_T], a
		jr			nz, ub_hits
		xor			a, a
		ld			[WK_BOSS_STATE], a	; back to walk
		ld			[WK_BOSS_T], a
		; (falls into the hit tests)
	ub_hits:
		call		update_waves
		; body contact
		ld			a, [WK_INV_T]
		or			a, a
		jr			nz, ub_sword
		call		boss_body_hit
		jr			nc, ub_sword
		ld			hl, [WK_BOSS_X]
		ld			de, 8
		add			hl, de		; the boss body's anchor
		ld			[WK_DMG_X], hl	; VER 1.5: knockback source
		call		apply_damage
	ub_sword:
		; the player's sword against the boss
		ld			a, [WK_BOSS_INV]
		or			a, a
		ret			nz				; boss invincible: no multi-hit
		ld			a, [WK_ATK_T]
		or			a, a
		ret			z				; not swinging
		call		sword_box_left
		ld			de, [WK_BOSS_X]
		call		overlap_x16		; sword vs the body's left half
		jr			c, ub_sw_y
		ld			hl, [WK_BOSS_X]
		ld			de, 16
		add			hl, de
		ex			de, hl			; DE = the body's right half
		call		sword_box_left
		call		overlap_x16
		ret			nc				; the swing missed
	ub_sw_y:
		; vertical: the sword span (player Y + 4, 16 tall)
		; against the body's 32 lines
		ld			a, [WK_PLAYER_Y]
		add			a, 20
		ld			b, a			; sword bottom
		ld			a, [WK_BOSS_Y]
		cp			a, b
		ret			nc				; boss top >= sword bottom: miss
		add			a, 32
		ld			b, a			; boss bottom
		ld			a, [WK_PLAYER_Y]
		add			a, 4			; sword top
		cp			a, b
		ret			nc				; sword top >= boss bottom: miss
		; VER 1.6: the Bane gate. NULGARDE's shell turns any
		; blade while the player lacks the Bane Orb: the hit
		; lands with a high metallic clang, a brief flash of
		; invincibility frames (the boss flickers, as on a
		; real hit) and NO damage. VALG (kind 0) is not gated.
		ld			a, [WK_BOSS_KIND]
		or			a, a
		jr			z, ub_hit_ok
		ld			a, [WK_STORY]
		and			a, 0x02			; bit1: the Bane Orb is held
		jr			nz, ub_hit_ok
		ld			a, BOSS_HIT_INV
		ld			[WK_BOSS_INV], a
		ld			a, SE_CLANG
		call		se_start
		ret
	ub_hit_ok:
		; the hit lands: HP -= the sword-level damage
		ld			a, [WK_SWORD_LV]
		ld			e, a
		ld			d, 0
		ld			hl, sword_dmg_table
		add			hl, de
		ld			a, [WK_BOSS_HP]
		sub			a, [hl]
		jr			z, ub_killed
		jr			c, ub_killed
		ld			[WK_BOSS_HP], a
		ld			a, BOSS_HIT_INV
		ld			[WK_BOSS_INV], a
		ld			a, SE_BHIT
		call		se_start
		ret
	ub_killed:
		ld			a, 2
		ld			[WK_BOSS_ACT], a	; the dying sequence
		ld			a, BOSS_DYING_T
		ld			[WK_BOSS_T], a
		xor			a, a
		ld			[WK_BOSS_HP], a
		ld			hl, -1			; the waves die with him
		ld			[WK_WAVEA_X], hl
		ld			[WK_WAVEB_X], hl
		; gold += the kind's reward, capped at GOLD_MAX
		ld			hl, [WK_GOLD]
		ld			de, [WK_BOSS_GOLDW]
		add			hl, de
		ld			de, GOLD_MAX + 1
		or			a, a
		sbc			hl, de
		jr			nc, ub_gold_cap	; reached 10000: cap
		ld			hl, [WK_GOLD]
		ld			de, [WK_BOSS_GOLDW]
		add			hl, de
		jr			ub_gold_done
	ub_gold_cap:
		ld			hl, GOLD_MAX
	ub_gold_done:
		ld			[WK_GOLD], hl
		ld			a, SE_ROAR		; the death cry
		call		se_start
		ret
	ub_dying:
		ld			a, [WK_BOSS_T]
		dec			a
		ld			[WK_BOSS_T], a
		ret			nz
		ld			a, [WK_BOSS_KIND]
		or			a, a
		jr			nz, ub_dying_final
		; VALG (the mid-boss) is down: the mid-boss flag is
		; set (it rides the save record's flags byte), the
		; seal lifts, and the black door stands open. The
		; game does NOT end here -- the orb is still beyond.
		xor			a, a
		ld			[WK_BOSS_ACT], a
		ld			a, [WK_FLAGS]
		or			a, 0x08
		ld			[WK_FLAGS], a
		ld			hl, msg_text_door_open
		ld			[WK_MSG_TEXT], hl
		xor			a, a
		ld			[WK_MSG_MODE], a
		call		msg_draw
		ld			a, 1
		ld			[WK_MSG], a
		ret
	ub_dying_final:
		xor			a, a
		ld			[WK_BOSS_ACT], a
		call		game_clear		; clear flag + immediate save
		jp			start_ending
		endscope

; -----------------------------------------------------------------------------
;	Patrol move shared by the moco and the flappy (M7): step
;	ENEMY_SPEED dots in the facing direction inside [min, max],
;	clamping and turning at the ends. In) IX = state record.
; -----------------------------------------------------------------------------
		scope		sc_patrol_move
patrol_move::
		ld			e, [ix + 0]
		ld			d, [ix + 1]		; DE = X
		bit			0, [ix + 11]
		jr			nz, pm_left
		inc			de				; move right
		ld			l, [ix + 6]
		ld			h, [ix + 7]		; HL = max
		or			a, a
		sbc			hl, de			; max - new X
		jr			nc, pm_store	; max >= new X: fine
		ld			e, [ix + 6]		; clamp to max, turn left
		ld			d, [ix + 7]
		ld			[ix + 11], 1
		jr			pm_store
	pm_left:
		dec			de				; move left
		ld			l, [ix + 4]
		ld			h, [ix + 5]		; HL = min
		or			a, a
		sbc			hl, de			; min - new X
		jr			c, pm_store		; min < new X: fine
		ld			e, [ix + 4]		; clamp to min, turn right
		ld			d, [ix + 5]
		ld			[ix + 11], 0
	pm_store:
		ld			[ix + 0], e
		ld			[ix + 1], d
		ret
		endscope

; -----------------------------------------------------------------------------
;	Dashhorn movement (M7): the state machine described at
;	update_enemies. In) IX = state record.
; -----------------------------------------------------------------------------
		scope		sc_dash_move
dash_move::
		ld			a, [ix + 9]		; state
		or			a, a
		jr			z, dm_walk
		cp			a, 1
		jr			z, dm_timer		; wind-up: count down to charge
		cp			a, 2
		jr			z, dm_charge
		jr			dm_timer		; rest: count down to walk
	dm_timer:
		ld			a, [ix + 10]
		dec			a
		ld			[ix + 10], a
		ret			nz
		ld			a, [ix + 9]
		inc			a				; 1 -> 2 (charge), 3 -> 4?
		cp			a, 4
		jr			nz, dm_set
		xor			a, a			; rest over: back to walk (0)
	dm_set:
		ld			[ix + 9], a
		ret
	dm_walk:
		call		patrol_move
		; trigger: the player stands on the same ground (feet
		; on this enemy's top), in front, within DASH_TRIGGER
		ld			a, [WK_ON_GROUND]
		or			a, a
		ret			z
		ld			a, [WK_PLAYER_Y]
		add			a, 16
		cp			a, [ix + 8]		; player feet == enemy ground top?
		ret			nz
		; signed distance: HL = player X - enemy X
		ld			hl, [WK_PLAYER_X]
		ld			e, [ix + 0]
		ld			d, [ix + 1]
		or			a, a
		sbc			hl, de
		bit			0, [ix + 11]
		jr			nz, dm_trig_l
		; facing right: distance must be +1..+WK_DASH_TRG
		; (VER 1.4: the trigger distance is per-kind, set by
		; the update_enemies dispatch before the call)
		ld			a, h
		or			a, a
		ret			nz				; >= 256 or negative (sign in H)
		ld			a, l
		or			a, a
		ret			z				; 0: overlapping, not "in front"
		ld			b, a			; B = distance
		ld			a, [WK_DASH_TRG]
		inc			a
		cp			a, b
		ret			c				; distance > trigger: no charge
		jr			dm_trigger
	dm_trig_l:
		; facing left: distance must be -1..-WK_DASH_TRG,
		; i.e. enemy X - player X in 1..WK_DASH_TRG
		ld			a, h
		cp			a, 0xFF
		ret			nz				; not a small negative
		ld			a, l
		cpl
		inc			a				; A = -(distance) = enemy - player
		or			a, a
		ret			z
		ld			b, a
		ld			a, [WK_DASH_TRG]
		inc			a
		cp			a, b
		ret			c
	dm_trigger:
		ld			a, 1
		ld			[ix + 9], a		; wind-up
		ld			a, DASH_WINDUP
		ld			[ix + 10], a
		ret
	dm_charge:
		ld			e, [ix + 0]
		ld			d, [ix + 1]		; DE = X
		bit			0, [ix + 11]
		jr			nz, dm_ch_l
		ld			a, [WK_DASH_SPD]	; VER 1.4: per-kind speed
		ld			l, a
		ld			h, 0
		add			hl, de
		ex			de, hl			; DE = X + speed
		ld			l, [ix + 6]
		ld			h, [ix + 7]		; HL = max
		or			a, a
		sbc			hl, de
		jr			nc, dm_ch_store	; max >= new X: keep charging
		ld			e, [ix + 6]		; clamp to max, turn, rest
		ld			d, [ix + 7]
		ld			[ix + 11], 1
		jr			dm_ch_end
	dm_ch_l:
		ld			a, [WK_DASH_SPD]
		ld			l, a
		ld			h, 0
		ex			de, hl
		or			a, a
		sbc			hl, de			; HL = X - speed
		ex			de, hl			; DE = new X
		ld			l, [ix + 4]
		ld			h, [ix + 5]		; HL = min
		or			a, a
		sbc			hl, de
		jr			c, dm_ch_store	; min < new X: keep charging
		ld			e, [ix + 4]		; clamp to min, turn, rest
		ld			d, [ix + 5]
		ld			[ix + 11], 0
	dm_ch_end:
		ld			[ix + 0], e
		ld			[ix + 1], d
		ld			a, 3
		ld			[ix + 9], a		; rest
		ld			a, DASH_REST
		ld			[ix + 10], a
		ret
	dm_ch_store:
		ld			[ix + 0], e
		ld			[ix + 1], d
		ret
		endscope

; -----------------------------------------------------------------------------
;	Column terrain queries (VER 1.2). A map column IS a
;	terrain segment: WK_COLTOP (built by load_area from the
;	tile map's solid attributes) holds the top Y of the
;	first solid tile of every column, so column c spans
;	[c*8, c*8+8) at that top. The query routines keep their
;	VER 1.1 names and contracts. The building boxes are
;	gone: buildings are non-solid background tiles now.
; -----------------------------------------------------------------------------

;	Top of a column's first solid tile.
;	in)  A = column index; out) A = top. Destroys DE, HL.
; -----------------------------------------------------------------------------
		scope		sc_col_top
col_top::
		ld			l, a
		ld			h, 0
		ld			de, WK_COLTOP
		add			hl, de
		ld			a, [hl]
		ret
		endscope

; -----------------------------------------------------------------------------
;	Column span of a world X.
;	in)  HL = world X; out) A = column index,
;	     WK_Q_SEGSTART / WK_Q_SEGEND = [col*8, col*8+8).
; -----------------------------------------------------------------------------
		scope		sc_col_span
col_span::
		srl			h
		rr			l
		srl			h
		rr			l
		srl			h
		rr			l				; HL = column
		ld			a, l
		ld			[WK_COLIDX], a
		add			hl, hl
		add			hl, hl
		add			hl, hl			; HL = column * 8
		ld			[WK_Q_SEGSTART], hl
		ld			de, 8
		add			hl, de
		ld			[WK_Q_SEGEND], hl
		ld			a, [WK_COLIDX]
		ret
		endscope

; -----------------------------------------------------------------------------
;	Top of the terrain column containing a point.
;	in)  HL = world X of the point
;	out) A = column top, WK_Q_SEGSTART / WK_Q_SEGEND = its span
; -----------------------------------------------------------------------------
		scope		sc_seg_top_at_point
seg_top_at_point::
		call		col_span		; A = column
		jp			col_top			; A = its top
		endscope

; -----------------------------------------------------------------------------
;	First and last column overlapped by [WK_Q_X, WK_Q_X+16).
;	out) B = first column, C = last column.
; -----------------------------------------------------------------------------
		scope		sc_q_cols
q_cols::
		ld			hl, [WK_Q_X]
		call		col_span
		ld			b, a			; B = first column
		ld			hl, [WK_Q_X]
		ld			de, 15
		add			hl, de
		srl			h
		rr			l
		srl			h
		rr			l
		srl			h
		rr			l
		ld			a, l
		ld			c, a			; C = last column
		ret
		endscope

; -----------------------------------------------------------------------------
;	Highest terrain top under the query range.
;	in)  WK_Q_X = range start (range is 16 dots wide)
;	out) WK_Q_TOP = minimum top among the overlapped columns
; -----------------------------------------------------------------------------
		scope		sc_range_min_top
range_min_top::
		ld			a, 0xFF
		ld			[WK_Q_TOP], a
		call		q_cols
	rmt_loop:
		ld			a, b
		push		bc
		call		col_top
		pop			bc
		ld			e, a			; E = this column's top
		ld			a, [WK_Q_TOP]
		cp			a, e
		jr			c, rmt_next		; current min is higher (smaller)
		jr			z, rmt_next
		ld			a, e
		ld			[WK_Q_TOP], a
	rmt_next:
		ld			a, b
		cp			a, c
		ret			z				; last column done
		inc			b
		jr			rmt_loop
		endscope

; -----------------------------------------------------------------------------
;	Is any column under the query range exactly at WK_Q_FEET?
;	in)  WK_Q_X = range start, WK_Q_FEET = feet line
;	out) carry set when found.
; -----------------------------------------------------------------------------
		scope		sc_range_top_eq
range_top_eq::
		call		q_cols
	rte_loop:
		ld			a, b
		push		bc
		call		col_top
		pop			bc
		ld			e, a
		ld			a, [WK_Q_FEET]
		cp			a, e
		jr			z, rte_yes
		ld			a, b
		cp			a, c
		jr			z, rte_no
		inc			b
		jr			rte_loop
	rte_yes:
		scf
		ret
	rte_no:
		xor			a, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Consider the current candidate top (WK_Q_SEGTOP) for landing:
;	if WK_Q_OLD <= top <= WK_Q_NEW and it is the highest such top
;	so far, keep it in WK_Q_TOP. Shared by crossed_top.
; -----------------------------------------------------------------------------
		scope		sc_ct_consider
ct_consider::
		ld			a, [WK_Q_SEGTOP]
		ld			b, a			; B = top
		ld			a, [WK_Q_OLD]
		cp			a, b
		jr			c, ctc_ok_old	; OLD < top: crossed from above
		jr			z, ctc_ok_old	; OLD == top: starts exactly on it
		ret							; OLD > top: was already below it
	ctc_ok_old:
		ld			a, [WK_Q_NEW]
		cp			a, b
		jr			c, ctc_ret		; NEW < top: not reached
		ld			a, [WK_Q_TOP]
		cp			a, b
		jr			c, ctc_ret		; current best is higher
		jr			z, ctc_ret
		ld			a, b
		ld			[WK_Q_TOP], a
	ctc_ret:
		ret
		endscope

; -----------------------------------------------------------------------------
;	Highest surface crossed while falling from WK_Q_OLD feet to
;	WK_Q_NEW feet, over the player's current x-range.
;	in)  WK_Q_X = player world X, WK_Q_OLD / WK_Q_NEW = feet lines
;	out) carry set and A = top when a surface was crossed.
; -----------------------------------------------------------------------------
		scope		sc_crossed_top
crossed_top::
		ld			a, 0xFF
		ld			[WK_Q_TOP], a
		call		q_cols
	ct_loop:
		ld			a, b
		push		bc
		call		col_top
		ld			[WK_Q_SEGTOP], a
		call		ct_consider
		pop			bc
		ld			a, b
		cp			a, c
		jr			z, ct_done
		inc			b
		jr			ct_loop
	ct_done:
		ld			a, [WK_Q_TOP]
		cp			a, 0xFF
		jr			z, ct_none
		scf
		ret
	ct_none:
		xor			a, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Try to move right by PLAYER_SPEED in world coordinates,
;	stopping at the area end and at terrain steps that are
;	too high to walk up. At the east edge of areas 0-2 the
;	move instead requests an area exit (WK_EXIT = 1;
;	update_player performs the switch). The tower's east
;	edge is a wall (VER 1.2: area 4 is door-only), and so
;	is the final area's.
; -----------------------------------------------------------------------------
		scope		sc_try_move_right
try_move_right::
		ld			hl, [WK_PLAYER_X]
		ld			de, [WK_WMAX_X]
		or			a, a
		sbc			hl, de
		jr			c, tmr_move		; below the east edge: move
		; at the east edge: exit east if a next area exists
		ld			a, [WK_AREA]
		cp			a, 3
		ret			nc				; tower / final area: the edge is a wall
		ld			a, 1
		ld			[WK_EXIT], a
		ret
	tmr_move:
		; candidate = world X + PLAYER_SPEED, clamped to WK_WMAX_X
		ld			hl, [WK_PLAYER_X]
		inc			hl
		inc			hl
		push		hl
		ld			de, [WK_WMAX_X]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, cand_ok
		jr			z, cand_ok
		ld			hl, [WK_WMAX_X]
	cand_ok:
		ld			[WK_CAND], hl
		; terrain step clamp, only while grounded
		ld			a, [WK_ON_GROUND]
		or			a, a
		jr			z, store_x
		ld			hl, [WK_CAND]
		ld			de, 15
		add			hl, de			; leading edge dot
		call		seg_top_at_point
		ld			c, a			; C = top at the leading edge
		ld			a, [WK_PLAYER_Y]
		add			a, 16			; feet
		sub			a, c			; feet - top
		jr			c, store_x		; top below feet: downhill, fine
		cp			a, STEP_SNAP + 1
		jr			c, store_x		; walkable step (snapped up later)
		; too high: clamp at the column boundary
		ld			hl, [WK_Q_SEGSTART]
		ld			de, 16
		or			a, a
		sbc			hl, de
		ld			[WK_CAND], hl
	store_x:
		; while the boss fight runs, the arena is sealed
		ld			a, [WK_BOSS_ACT]
		cp			a, 1
		jr			nz, sx_store
		ld			hl, [WK_CAND]
		ld			de, [WK_ARENA_MAX]
		or			a, a
		sbc			hl, de
		jr			c, sx_store		; candidate below the seal: fine
		jr			z, sx_store
		ld			hl, [WK_ARENA_MAX]
		ld			[WK_CAND], hl
	sx_store:
		ld			hl, [WK_CAND]
		ld			[WK_PLAYER_X], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Try to move left by PLAYER_SPEED in world coordinates.
;	Mirror of try_move_right.
; -----------------------------------------------------------------------------
		scope		sc_try_move_left
try_move_left::
		ld			hl, [WK_PLAYER_X]
		ld			a, h
		or			a, l
		jr			nz, tml_move	; X > 0: move
		; at the west edge: exit west if a previous area exists
		ld			a, [WK_AREA]
		or			a, a
		ret			z				; town: the edge is a wall
		cp			a, 5
		ret			nc				; VER 1.5.1: the cave branches and
									; field side paths (areas 5-9) have
									; no west neighbour -- area-1 is a
									; different area, not their parent,
									; and landing at its east edge
									; stranded the player inside its
									; end wall with no way back east.
									; Branches return by door / path.
		ld			a, 2
		ld			[WK_EXIT], a
		ret
	tml_move:
		; candidate = world X - PLAYER_SPEED (world X is always
		; even, so this never underflows when world X > 0)
		dec			hl
		dec			hl
		ld			[WK_CAND], hl
		ld			a, [WK_ON_GROUND]
		or			a, a
		jr			z, store_x
		ld			hl, [WK_CAND]	; leading edge dot = candidate itself
		call		seg_top_at_point
		ld			c, a
		ld			a, [WK_PLAYER_Y]
		add			a, 16
		sub			a, c
		jr			c, store_x
		cp			a, STEP_SNAP + 1
		jr			c, store_x
		; too high: clamp at the column end
		ld			hl, [WK_Q_SEGEND]
		ld			[WK_CAND], hl
	store_x:
		; while the boss fight runs, the arena is sealed
		ld			a, [WK_BOSS_ACT]
		cp			a, 1
		jr			nz, sx_store
		ld			hl, [WK_CAND]
		ld			de, [WK_ARENA_MIN]
		or			a, a
		sbc			hl, de
		jr			nc, sx_store	; candidate at/above the seal: fine
		ld			hl, [WK_ARENA_MIN]
		ld			[WK_CAND], hl
	sx_store:
		ld			hl, [WK_CAND]
		ld			[WK_PLAYER_X], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Support test: is the player standing on terrain?
;	out) A = 1 if supported, 0 if not
; -----------------------------------------------------------------------------
		scope		sc_check_support
check_support::
		ld			hl, [WK_PLAYER_X]
		ld			[WK_Q_X], hl
		ld			a, [WK_PLAYER_Y]
		add			a, 16
		ld			[WK_Q_FEET], a
		call		range_top_eq
		jr			nc, not_supported
		ld			a, 1
		ret
	not_supported:
		xor			a, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Vertical motion, generalized from M2 to world terrain.
;	When supported, first a walk-up snap is tried (grounded steps
;	of at most STEP_SNAP dots), then the support test runs (walking
;	off an edge starts a fall). When airborne, the player first
;	moves by the current VY, then gravity accelerates VY for the
;	next frame. Falling across a terrain top or a roof top (with
;	x overlap) lands on it; the terrain table covers the whole
;	world, so its lowest top (168) acts as the ground everywhere.
;	Rising has no ceiling check (building boxes are solid to the
;	ground, and side collision keeps the player out of a box's
;	x-range below its roof; terrain steps are handled the same
;	way by the crossed-surface test on the way down).
; -----------------------------------------------------------------------------
		scope		sc_vertical_move
vertical_move::
		ld			a, [WK_ON_GROUND]
		or			a, a
		jr			z, airborne
		; walk-up snap: highest terrain top under the player
		ld			hl, [WK_PLAYER_X]
		ld			[WK_Q_X], hl
		call		range_min_top
		ld			a, [WK_PLAYER_Y]
		add			a, 16
		ld			b, a			; B = feet
		ld			a, [WK_Q_TOP]
		ld			c, a			; C = highest terrain top
		cp			a, b
		jr			nc, support		; top >= feet: nothing to snap up to
		ld			a, b
		sub			a, c			; feet - top
		cp			a, STEP_SNAP + 1
		jr			nc, support		; too high to snap (a wall; move clamp kept us out)
		ld			a, c
		sub			a, 16
		ld			[WK_PLAYER_Y], a
		ret							; snapped up, still grounded
	support:
		call		check_support
		or			a, a
		ret			nz				; still supported
		; walked off an edge: start falling from VY = 0
		xor			a, a
		ld			[WK_ON_GROUND], a
		ld			[WK_PLAYER_VY], a
	airborne:
		; HL = Y + sign-extended VY (new Y); E = old Y
		ld			a, [WK_PLAYER_VY]
		ld			l, a
		rlca
		sbc			a, a
		ld			h, a
		ld			a, [WK_PLAYER_Y]
		ld			e, a
		ld			d, 0
		add			hl, de
		; D = feet before the move
		ld			a, e
		add			a, 16
		ld			d, a
		; falling? (VY is a signed byte)
		ld			a, [WK_PLAYER_VY]
		or			a, a
		jp			m, rising		; VY < 0
		jr			z, apply_gravity	; VY = 0: no move yet
		; falling: E = new feet
		ld			a, l
		add			a, 16
		ld			e, a
		; landing test over terrain + roofs
		push		hl
		ld			hl, [WK_PLAYER_X]
		ld			[WK_Q_X], hl
		ld			a, d
		ld			[WK_Q_OLD], a
		ld			a, e
		ld			[WK_Q_NEW], a
		call		crossed_top
		pop			hl
		jr			nc, no_cross
		sub			a, 16			; landed: Y = top - 16
		jr			landed
	no_cross:
		; crossed_top destroys D/E: recompute the new feet from L
		ld			a, l
		add			a, 16
		ld			e, a
		; safety net: the ground line (terrain always covers it,
		; so this only fires on an inconsistent state)
		ld			a, e
		cp			a, GROUND_FEET
		jr			c, store_y
		ld			a, GROUND_Y
		jr			landed
	store_y:
		ld			a, l
		ld			[WK_PLAYER_Y], a
		jr			apply_gravity
	rising:
		bit			7, h
		jr			nz, clamp_top
		ld			a, l
		ld			[WK_PLAYER_Y], a
		jr			apply_gravity
	clamp_top:
		xor			a, a
		ld			[WK_PLAYER_Y], a
	apply_gravity:
		ld			a, [WK_PLAYER_VY]
		cp			a, MAX_FALL_VY
		ret			z
		add			a, GRAVITY
		ld			[WK_PLAYER_VY], a
		ret
	landed:
		ld			[WK_PLAYER_Y], a
		xor			a, a
		ld			[WK_PLAYER_VY], a
		ld			a, 1
		ld			[WK_ON_GROUND], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Read the keyboard and update the player.
;	Keyboard row 8: bit7=RIGHT, bit6=UP (inn talk, M5), bit4=LEFT,
;	bit0=SPACE (0 = pressed).
;	Keyboard row 5: bit5=X (attack). Both rows are snapshotted to
;	WK_KEYS / WK_KEYS5 first, because the move routines destroy
;	the registers (M2 bug #5).
; -----------------------------------------------------------------------------
		scope		sc_update_player
update_player::
		call		read_keys		; snapshots: try_move_* destroy B/C

		; invincibility countdown (M4)
		ld			a, [WK_INV_T]
		or			a, a
		jr			z, inv_done
		dec			a
		ld			[WK_INV_T], a
	inv_done:

		; --- VER 1.6: the Bane Orb light (area 6, the
		; underground lake's east shore). Touching the light
		; with the challenger's words heard (story bit0 set)
		; and the orb not yet held (bit1 clear) grants the
		; orb: no key press, just standing in the light on
		; its own ground. Before the words, nothing happens. ---
		ld			a, [WK_AREA]
		cp			a, 6
		jr			nz, glow_done
		ld			a, [WK_STORY]
		and			a, 0x03
		cp			a, 0x01			; heard, not yet held
		jr			nz, glow_done
		ld			a, [WK_ON_GROUND]
		or			a, a
		jr			z, glow_done
		ld			a, [WK_PLAYER_Y]
		add			a, 16			; feet line
		cp			a, GLOW_TOP
		jr			nz, glow_done
		ld			hl, [WK_PLAYER_X]
		ld			de, GLOW_X - 12
		or			a, a
		sbc			hl, de
		jr			c, glow_done
		ld			hl, [WK_PLAYER_X]
		ld			de, GLOW_X + 13
		or			a, a
		sbc			hl, de
		jr			nc, glow_done
		; --- the orb is taken: the light goes out, the
		; HUD icon appears (update_sprite, story bit1) ---
		ld			a, [WK_STORY]
		or			a, 0x02
		ld			[WK_STORY], a
		ld			a, SE_HEAL		; the acquisition jingle
		call		se_start
		ld			hl, msg_orb_got
		ld			[WK_MSG_TEXT], hl
		xor			a, a
		ld			[WK_MSG_MODE], a
		call		msg_draw
		ld			a, 1
		ld			[WK_MSG], a
		ret						; the window opened: freeze this frame
	glow_done:

		; --- input inhibit (M6): the key that confirmed the
		; title menu (or the game-over window) is level-tested
		; by the jump / attack checks below, so it must not
		; leak into the game. While WK_INHIBIT is set those
		; checks are skipped; the inhibit clears on the first
		; frame both SPACE and X are released. ---
		ld			a, [WK_INHIBIT]
		or			a, a
		jr			z, inhib_done
		ld			a, [WK_KEYS]
		bit			0, a			; SPACE still held?
		jr			z, inhib_done
		ld			a, [WK_KEYS5]
		bit			5, a			; X still held?
		jr			z, inhib_done
		xor			a, a
		ld			[WK_INHIBIT], a
	inhib_done:

		; --- inn talk (M5): UP key edge next to the innkeeper ---
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b			; A = newly pressed row-8 bits
		bit			6, a			; UP
		jr			z, talk_done
		call		try_talk
		ld			a, [WK_MSG]
		or			a, a
		ret			nz				; message opened: freeze this frame
	talk_done:

		; --- weapon shop (M9): the same UP edge at the stall ---
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b			; A = newly pressed row-8 bits
		bit			6, a			; UP
		jr			z, shop_done
		call		try_shop
		ld			a, [WK_MSG]
		or			a, a
		ret			nz				; shop opened: freeze this frame
	shop_done:

		; --- boss door (M8): the same UP edge at the tower door ---
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b			; A = newly pressed row-8 bits
		bit			6, a			; UP
		jr			z, door_done
		call		try_boss_door
		ld			a, [WK_MSG]
		or			a, a
		ret			nz				; message opened: freeze this frame
	door_done:

		; --- treasure chest (VER 1.4): the same UP edge ---
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b			; A = newly pressed row-8 bits
		bit			6, a			; UP
		jr			z, chest_done
		call		try_chest
		ld			a, [WK_MSG]
		or			a, a
		ret			nz				; message opened: freeze this frame
	chest_done:

		; --- VER 1.6: the dying challenger (area 5): the
		; same UP edge ---
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b			; A = newly pressed row-8 bits
		bit			6, a			; UP
		jr			z, chal_done
		call		try_challenger
		ld			a, [WK_MSG]
		or			a, a
		ret			nz				; message opened: freeze this frame
	chal_done:

		; --- door / path warps (VER 1.4): UP and DOWN edges.
		; The switch itself runs at the end of update_player
		; (WK_WARP, next to WK_EXIT). ---
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b
		bit			6, a			; UP
		jr			z, warp_up_done
		xor			a, a			; key 0 = UP
		call		try_warp
	warp_up_done:
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b
		bit			5, a			; DOWN
		jr			z, warp_dn_done
		ld			a, 1			; key 1 = DOWN
		call		try_warp
	warp_dn_done:

		; --- knockback (VER 1.5): while WK_KB_T runs, the
		; push overrides directional input. The move goes
		; through try_move_*, so terrain, boxes and the boss
		; arena seal clamp it exactly as they clamp walking.
		ld			a, [WK_KB_T]
		or			a, a
		jr			z, kb_done
		dec			a
		ld			[WK_KB_T], a
		ld			a, [WK_KB_DIR]
		or			a, a
		jr			nz, kb_left
		ld			b, KB_SPEED
	kb_right:
		push		bc
		call		try_move_right
		pop			bc
		djnz		kb_right
		jr			check_jump
	kb_left:
		ld			b, KB_SPEED
	kb_left_loop:
		push		bc
		call		try_move_left
		pop			bc
		djnz		kb_left_loop
		jr			check_jump
	kb_done:

		; --- sword attack (M4; VER 1.5: movement allowed) ---
		; The swing lasts ATK_FRAMES frames. VER 1.5: the
		; player may walk while swinging (a held direction
		; moves at the normal speed), but the facing is
		; locked for the swing's duration: the sword box is
		; defined on the facing side, and turning mid-swing
		; would teleport it across the player. Jumping stays
		; free, as before.
		ld			a, [WK_ATK_T]
		or			a, a
		jr			z, atk_trigger
		dec			a
		ld			[WK_ATK_T], a
		jr			nz, move_input	; mid-swing: walk, no turning
		; the swing expired this frame: fall into the trigger
		; check, so a held key starts the next swing at once
		; (the M4 timing is unchanged)
	atk_trigger:
		; M6: no swing from the still-held title confirm key
		ld			a, [WK_INHIBIT]
		or			a, a
		jr			nz, move_normal
		; X key (row 5, bit5, 0 = pressed)
		ld			a, [WK_KEYS5]
		bit			5, a
		jr			z, atk_start
		; joystick trigger B, port 1 (GTTRIG 2) and port 2 (4);
		; GTTRIG returns A = 0xFF while pressed, 0x00 otherwise
		ld			a, 2
		call		GTTRIG
		or			a, a
		jr			nz, atk_start
		ld			a, 4
		call		GTTRIG
		or			a, a
		jr			z, move_normal
	atk_start:
		ld			a, ATK_FRAMES
		ld			[WK_ATK_T], a
		ld			a, SE_SWING
		call		se_start
		jr			move_input		; the first swing frame may walk too

	move_normal:
		; LEFT: face left (RVX) and try to move
		ld			a, [WK_KEYS]
		bit			4, a
		jr			nz, check_right
		ld			a, 1
		ld			[WK_FACING], a
		call		try_move_left

	check_right:
		ld			a, [WK_KEYS]
		bit			7, a
		jr			nz, check_jump
		xor			a, a
		ld			[WK_FACING], a
		call		try_move_right
		jr			check_jump

	move_input:
		; LEFT / RIGHT while swinging: move, never turn
		ld			a, [WK_KEYS]
		bit			4, a
		jr			nz, mi_right
		call		try_move_left
	mi_right:
		ld			a, [WK_KEYS]
		bit			7, a
		jr			nz, check_jump
		call		try_move_right

	check_jump:
		; M6: no jump from the still-held title confirm key
		ld			a, [WK_INHIBIT]
		or			a, a
		jr			nz, vertical
		ld			a, [WK_KEYS]
		bit			0, a
		jr			nz, vertical
		ld			a, [WK_ON_GROUND]
		or			a, a
		jr			z, vertical
		ld			a, JUMP_VY
		ld			[WK_PLAYER_VY], a
		xor			a, a
		ld			[WK_ON_GROUND], a
		ld			a, SE_JUMP
		call		se_start

	vertical:
		call		vertical_move
		; --- area exit (M7): a move routine that ran into an
		; area edge with a neighbour on the other side left a
		; request in WK_EXIT; perform the switch now, with
		; the frame's physics settled. VER 1.4: a door /
		; path warp request (WK_WARP) is performed the same
		; way. ---
		ld			a, [WK_EXIT]
		or			a, a
		jr			nz, up_exit
		ld			a, [WK_WARP]
		or			a, a
		ret			z
		; VER 1.5: a field path (WK_WARP >= PATH_WARP_FIRST)
		; first plays the walk-away / walk-toward animation;
		; update_warp_anim performs the warp when it ends.
		; Cave doors switch at once, as before.
		cp			a, PATH_WARP_FIRST
		jr			c, up_warp_now
		ld			a, WARP_ANIM_FRAMES
		ld			[WK_WARP_ANIM], a
		xor			a, a
		ld			[WK_INV_T], a	; VER 1.5.2: the world is frozen
								; during the warp animation and no new
								; damage can land; a leftover
								; invincibility timer would only make
								; the scaling player blink (pl_alive).
		ret
	up_warp_now:
		jp			do_warp
	up_exit:
		jp			do_transition
		endscope

; -----------------------------------------------------------------------------
;	Perform a pending area transition (M7). East exits enter
;	the next area at its west edge (X = 0, facing right);
;	west exits enter the previous area at its east edge
;	(X = WK_WMAX_X, facing left). HP / gold / sword level and
;	the other run state are untouched. Every area starts and
;	ends on a top-168 flat (see area_table), so the player
;	always lands grounded at GROUND_Y; the scroll ring is
;	rebuilt around the entry point at once.
; -----------------------------------------------------------------------------
; -----------------------------------------------------------------------------
;	VER 1.5.1: blank the display (R#1 bit6) while an area
;	switch rebuilds the scroll ring, and restore it when the
;	rebuild finishes (reset_ring_current calls
;	unblank_display on every exit path). The rebuild can
;	span several frames; unblanked it is displayed with the
;	previous area's scroll value, so one frame shows the old
;	area on one side and the new area on the other (seen in
;	the user's VER 1.5 play video). R#1's live value is kept
;	in RG1SAV by init_screen, and nothing else writes R#1.
; -----------------------------------------------------------------------------
		scope		sc_blank_display
unblank_display::
		ld			a, [RG1SAV]
		jr			bd_write
blank_display::
		ld			a, [RG1SAV]
		and			a, 0xBF		; BL = 0: display off
	bd_write:
		ld			b, 1
		jp			vdp_wreg
		endscope

		scope		sc_do_transition
do_transition::
		call		blank_display	; VER 1.5.1: hide the ring rebuild
		ld			a, [WK_EXIT]
		cp			a, 3
		jr			z, dt_door		; VER 1.2: through the black door
		cp			a, 1
		jr			z, dt_east
		ld			a, [WK_AREA]
		dec			a
		call		load_area
		ld			hl, [WK_WMAX_X]
		ld			[WK_PLAYER_X], hl
		ld			a, 1
		ld			[WK_FACING], a
		jr			dt_common
	dt_east:
		ld			a, [WK_AREA]
		inc			a
		call		load_area
		ld			hl, 0
		ld			[WK_PLAYER_X], hl
		xor			a, a
		ld			[WK_FACING], a
		jr			dt_common
	dt_door:
		ld			a, 4
		call		load_area
		ld			hl, 8
		ld			[WK_PLAYER_X], hl
		xor			a, a
		ld			[WK_FACING], a
	dt_common:
		ld			a, GROUND_Y
		ld			[WK_PLAYER_Y], a
		xor			a, a
		ld			[WK_PLAYER_VY], a
		ld			[WK_ATK_T], a
		ld			[WK_KB_T], a	; VER 1.5: knockback ends at a switch
		ld			[WK_EXIT], a
		ld			a, 1
		ld			[WK_ON_GROUND], a
		jp			reset_ring_current
		endscope

; -----------------------------------------------------------------------------
;	VER 1.4: try a door / path warp (SPEC2 13.2). Called on
;	an UP or DOWN key edge with the key in A (0 = UP,
;	1 = DOWN). Sets WK_WARP (entry index + 1) when the
;	player is grounded inside a warp entry of the current
;	area for that key; update_player performs the switch
;	at its end via do_warp, next to WK_EXIT.
; -----------------------------------------------------------------------------
		scope		sc_try_warp
try_warp::
		ld			[WK_T1], a		; the key
		ld			a, [WK_ON_GROUND]
		or			a, a
		ret			z				; airborne
		ld			hl, warp_table
		ld			[WK_T2], hl		; entry cursor
		ld			c, 0			; C = entry index
	tw_loop:
		ld			hl, [WK_T2]
		ld			a, [hl]			; source area (0xFF = end)
		cp			a, 0xFF
		ret			z
		ld			b, a
		ld			a, [WK_AREA]
		cp			a, b
		jr			nz, tw_next
		inc			hl
		ld			a, [hl]			; the entry's key
		ld			b, a
		ld			a, [WK_T1]
		cp			a, b
		jr			nz, tw_next
		inc			hl				; min X
		ld			e, [hl]
		inc			hl
		ld			d, [hl]			; DE = min X
		inc			hl				; max X
		push		hl
		ld			hl, [WK_PLAYER_X]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, tw_next		; player left of the range
		ld			e, [hl]
		inc			hl
		ld			d, [hl]			; DE = max X
		push		hl
		ld			hl, [WK_PLAYER_X]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			z, tw_fire		; exactly at max: inside
		jr			nc, tw_next		; player right of the range
	tw_fire:
		ld			a, c
		inc			a
		ld			[WK_WARP], a
		ld			a, [WK_T1]	; VER 1.5: remember the key (the
		ld			[WK_WARP_KEY], a	; warp animation's direction)
		ret
	tw_next:
		ld			hl, [WK_T2]
		ld			de, 9
		add			hl, de
		ld			[WK_T2], hl
		inc			c
		jr			tw_loop
		endscope

; -----------------------------------------------------------------------------
;	VER 1.4: perform a pending door / path warp. The
;	destination Y comes from the destination column's top,
;	so a warp can land on any ground height (the edge
;	transitions all land on top-168 flats); the facing is
;	kept. The ring is rebuilt around the landing point by
;	reset_ring_current, as with the edge transitions.
; -----------------------------------------------------------------------------
		scope		sc_do_warp
do_warp::
		call		blank_display	; VER 1.5.1: hide the ring rebuild
		ld			a, [WK_WARP]
		dec			a				; warp_table index
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl			; index * 8
		ld			e, a
		ld			d, 0
		add			hl, de			; index * 9 (entry size)
		ld			de, warp_table
		add			hl, de
		ld			de, 6
		add			hl, de			; +6: destination area
		ld			a, [hl]
		inc			hl
		ld			e, [hl]
		inc			hl
		ld			d, [hl]			; DE = destination X
		push		de
		call		load_area		; (A = destination area)
		pop			hl				; HL = destination X
		ld			[WK_PLAYER_X], hl
		srl			h
		rr			l
		srl			h
		rr			l
		srl			h
		rr			l				; HL = destination column
		ld			a, l
		call		col_top			; A = the column's top
		cp			a, 0xFF
		jr			z, dw_flat		; no solid tile: use the flat
		sub			a, 16
		jr			dw_set_y
	dw_flat:
		ld			a, GROUND_Y
	dw_set_y:
		ld			[WK_PLAYER_Y], a
		xor			a, a
		ld			[WK_PLAYER_VY], a
		ld			[WK_ATK_T], a
		ld			[WK_KB_T], a	; VER 1.5: knockback ends at a switch
		ld			[WK_WARP], a
		ld			a, 1
		ld			[WK_ON_GROUND], a
		jp			reset_ring_current
		endscope

; -----------------------------------------------------------------------------
;	VER 1.5: advance the field-path warp animation. The
;	scaling itself is computed in update_sprite from
;	WK_WARP_ANIM / WK_WARP_KEY (see warp_mg_table); this
;	routine only counts the frames down and performs the
;	pending warp (WK_WARP) when they run out.
; -----------------------------------------------------------------------------
		scope		sc_update_warp_anim
update_warp_anim::
		ld			a, [WK_WARP_ANIM]
		dec			a
		ld			[WK_WARP_ANIM], a
		ret			nz
		jp			do_warp
		endscope

; Warp animation profile, indexed by "distance" i
; (0 = near the viewer, 30 = far away): the mode 3
; magnification and the vertical drift. Walking away
; (UP key) runs i from 0 to 30, walking toward the
; viewer (DOWN key) from 30 to 0.
warp_mg_table::
		defb		16, 16, 16, 15, 15, 15, 14, 14, 14, 13, 13, 13, 12, 12, 12, 11
		defb		11, 11, 10, 10, 10, 9, 9, 9, 8, 8, 8, 7, 7, 7, 6
warp_dy_table::
		defb		0, 0, 0, -1, -1, -2, -2, -2, -3, -3, -4, -4, -4, -5, -5, -6
		defb		-6, -6, -7, -7, -8, -8, -8, -9, -9, -10, -10, -10, -11, -11, -12

; -----------------------------------------------------------------------------
;	Emit one mode 3 plane into the attribute build buffer.
;	in)  HL = buffer cursor, A = Y, B = +3 flags (RVX etc.),
;	     C = X low byte, D = +5 (X9-8), E = +7 pattern (PY/PX)
;	out) HL advanced by 8. A is destroyed; B, C, D, E preserved.
; -----------------------------------------------------------------------------
		scope		sc_emit_plane
emit_plane::
		ld			[hl], a			; +0 Y
		inc			hl
		xor			a, a
		ld			[hl], a			; +1 SZ = 0, Y9-8 = 0
		inc			hl
		ld			a, 16
		ld			[hl], a			; +2 MGY = 16 (x1)
		inc			hl
		ld			a, b
		ld			[hl], a			; +3 flags
		inc			hl
		ld			a, c
		ld			[hl], a			; +4 X low
		inc			hl
		ld			a, d
		ld			[hl], a			; +5 PTS = 0, X9-8
		inc			hl
		ld			a, 16
		ld			[hl], a			; +6 MGX = 16 (x1)
		inc			hl
		ld			a, e
		ld			[hl], a			; +7 PY/PX
		inc			hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Emit one mode 3 plane with a custom magnification
;	(VER 1.5: the warp animation's player). Same contract
;	as emit_plane, except MGY / MGX come from WK_WARP_MG
;	instead of the fixed 16 (x1).
; -----------------------------------------------------------------------------
		scope		sc_emit_plane_mg
emit_plane_mg::
		ld			[hl], a			; +0 Y
		inc			hl
		xor			a, a
		ld			[hl], a			; +1 SZ = 0, Y9-8 = 0
		inc			hl
		ld			a, [WK_WARP_MG]
		ld			[hl], a			; +2 MGY
		inc			hl
		ld			a, b
		ld			[hl], a			; +3 flags
		inc			hl
		ld			a, c
		ld			[hl], a			; +4 X low
		inc			hl
		ld			a, d
		ld			[hl], a			; +5 PTS = 0, X9-8
		inc			hl
		ld			a, [WK_WARP_MG]
		ld			[hl], a			; +6 MGX
		inc			hl
		ld			a, e
		ld			[hl], a			; +7 PY/PX
		inc			hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Split HP and gold into decimal digits for the HUD.
;	out) WK_DIG+0/+1 = HP tens/ones, WK_DIG+2..+5 = gold digits
; -----------------------------------------------------------------------------
		scope		sc_compute_digits
compute_digits::
		ld			a, [WK_HP]
		ld			b, 0
	cd_hp:
		cp			a, 10
		jr			c, cd_hp_done
		sub			a, 10
		inc			b
		jr			cd_hp
	cd_hp_done:
		ld			[WK_DIG + 1], a
		ld			a, b
		ld			[WK_DIG], a
		ld			hl, [WK_GOLD]
		ld			de, 1000
		call		cd_div
		ld			[WK_DIG + 2], a
		ld			de, 100
		call		cd_div
		ld			[WK_DIG + 3], a
		ld			de, 10
		call		cd_div
		ld			[WK_DIG + 4], a
		ld			a, l
		ld			[WK_DIG + 5], a
		ret
		; in) HL = value, DE = divisor (power of ten)
		; out) A = quotient digit (0-9), HL = remainder
	cd_div:
		ld			b, 0
	cd_div_loop:
		or			a, a
		sbc			hl, de
		jr			c, cd_div_done
		inc			b
		jr			cd_div_loop
	cd_div_done:
		add			hl, de			; undo the failing subtraction
		ld			a, b
		ret
		endscope

; -----------------------------------------------------------------------------
;	Build all 27 mode 3 planes in WK_SATBUF and copy them to the
;	attribute table. Sprites do not follow the hardware scroll,
;	so screen X = world X - camera X for the player, the sword
;	and the enemies, while the HUD planes use fixed screen
;	positions and therefore stay put at every camera position.
;	Plane map (M8): 0 player, 1 sword, 2-9 enemies, 10-13 boss,
;	14 slash, 15-16 shockwaves, 17 heart, 18-19 HP digits,
;	20 coin, 21-24 gold digits, 25 NPC, 26 terminator.
;	Individual planes are hidden with Y = HIDE_Y (212), which is
;	below the 212-line display but is NOT the terminator value:
;	Y = 216 would stop the plane scan and hide all later planes.
;	While invincible, the player blinks (hidden every other
;	4-frame window).
; -----------------------------------------------------------------------------
		scope		sc_update_sprite
update_sprite::
		; --- plane 0: player ---
		ld			hl, WK_SATBUF
		ld			[WK_T2], hl		; SAT build cursor
		ld			hl, [WK_PLAYER_X]
		ld			de, [WK_CAMX]
		or			a, a
		sbc			hl, de
		ld			[WK_T1], hl		; player screen X (sword reuses it)
		ld			c, l
		ld			a, h
		and			a, 0x03
		ld			d, a
		ld			a, [WK_FACING]
		or			a, a
		ld			b, 0x00
		jr			z, pl_flags
		ld			b, 0x10			; RVX: face left
	pl_flags:
		; VER 1.2: walk animation. Grounded, not swinging and
		; a direction held: the frame follows the world X
		; (one frame per 4 dots), so the legs move with the
		; ground. Otherwise the standing pattern PX0.
		ld			e, 0x00			; pattern PX0
		ld			a, [WK_ATK_T]
		or			a, a
		jr			nz, pl_pat_done
		ld			a, [WK_ON_GROUND]
		or			a, a
		jr			z, pl_pat_done
		ld			a, [WK_KEYS]
		and			a, 0x90			; RIGHT (bit7) or LEFT (bit4)
		jr			z, pl_pat_done
		ld			a, [WK_PLAYER_X]
		and			a, 0x04
		ld			e, WALK_TILE_A
		jr			z, pl_pat_done
		ld			e, WALK_TILE_B
	pl_pat_done:
		; M6: while the game-over window is open the player
		; has fallen: hide the plane (the inn window keeps
		; the player visible).
		ld			a, [WK_MSG]
		or			a, a
		jr			z, pl_alive
		ld			a, [WK_MSG_MODE]
		or			a, a
		jr			z, pl_alive
		ld			a, HIDE_Y
		jr			pl_emit
	pl_alive:
		ld			a, [WK_INV_T]
		or			a, a
		jr			z, pl_y
		ld			a, [WK_FRAME]
		and			a, 0x04
		jr			z, pl_y
		ld			a, HIDE_Y		; blink off-phase
		jr			pl_emit
	pl_y:
		ld			a, [WK_PLAYER_Y]
	pl_emit:
		; VER 1.5: during the field-path warp animation the
		; player steps in place, scaled by the mode 3
		; magnification: walking away (UP key) he shrinks
		; toward the horizon, walking toward the viewer
		; (DOWN key) he grows out of it. The profile index
		; i (0 = near .. 30 = far) comes from the animation
		; counter and the warp's key; the feet stay planted
		; (the drift lifts the whole figure) and X is
		; centre-corrected so he shrinks around his middle.
		ld			[WK_ANIM_TMP], a	; keep the Y
		ld			a, [WK_WARP_ANIM]
		or			a, a
		jr			z, pl_emit_normal
		push		bc
		push		de
		ld			a, [WK_WARP_KEY]
		or			a, a
		jr			nz, plw_i		; toward: i = the counter
		ld			a, [WK_WARP_ANIM]
		ld			d, a
		ld			a, 30
		sub			a, d		; away: i = 30 - the counter
		jr			plw_have_i
	plw_i:
		ld			a, [WK_WARP_ANIM]
	plw_have_i:
		ld			l, a
		ld			h, 0
		ld			de, warp_mg_table
		add			hl, de
		ld			a, [hl]
		ld			[WK_WARP_MG], a
		ld			de, 31
		add			hl, de		; warp_dy_table follows warp_mg_table
								; (both 31 entries; keep them adjacent)
		ld			e, [hl]		; E = the vertical drift (signed)
		ld			a, [WK_ANIM_TMP]
		cp			a, HIDE_Y
		jr			z, plw_y_done	; hidden (invincibility blink)
		add			a, e
	plw_y_done:
		ld			[WK_ANIM_TMP], a
		pop			de				; D = X9-8 restored
		pop			bc				; B = flags, C = X low restored
		ld			a, [WK_WARP_MG]
		ld			e, a
		ld			a, 16
		sub			a, e
		srl			a			; VER 1.5.2: (16 - MG) / 2. This was
								; rrca up to VER 1.5.1: a rotate, so an
								; odd (16 - MG) wrapped bit 0 into bit 7
								; and threw the player 128 dots right,
								; off screen, on every odd-MG frame --
								; the visible flicker of the warp
								; animation (see PROGRESS.md).
		add			a, c
		ld			c, a
		jr			nc, plw_x_done
		inc			d
	plw_x_done:
		ld			a, [WK_FRAME]
		and			a, 0x04
		ld			e, WALK_TILE_A
		jr			z, plw_pat
		ld			e, WALK_TILE_B
	plw_pat:
		ld			a, [WK_ANIM_TMP]
		ld			hl, [WK_T2]
		call		emit_plane_mg
		ld			[WK_T2], hl
		jr			pl_done
	pl_emit_normal:
		ld			a, [WK_ANIM_TMP]	; restore the Y (A held the
						; warp counter check meanwhile)
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
	pl_done:

		; --- plane 1: sword (visible only while attacking) ---
		ld			a, [WK_ATK_T]
		or			a, a
		jr			z, sw_hide
		ld			a, [WK_FACING]
		or			a, a
		ld			b, 0x00
		jr			z, sw_right
		ld			b, 0x10			; RVX: sword points left
		ld			hl, [WK_T1]
		ld			de, 16
		or			a, a
		sbc			hl, de
		jr			sw_x
	sw_right:
		ld			hl, [WK_T1]
		ld			de, 16
		add			hl, de
	sw_x:
		ld			c, l
		ld			a, h
		and			a, 0x03
		ld			d, a
		ld			e, 0x01			; pattern PX1
		ld			a, [WK_PLAYER_Y]
		add			a, 4			; sword at hand height
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		jr			sw_done
	sw_hide:
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, 0x01
		call		emit_plane
		ld			[WK_T2], hl
	sw_done:

		; --- planes 2-9: enemies (M7: per-type tile and Y) ---
		; M9: in the town there are no enemy placements, so
		; slot 7's plane (plane 9) shows the weapon-shop
		; keeper instead -- the SAT layout and buffer size
		; stay exactly as they were.
		xor			a, a
		ld			[WK_EN_I], a
	es_loop:
		ld			a, [WK_EN_I]
		call		enemy_ptr
		push		hl
		pop			ix				; IX = state record
		ld			a, [WK_EN_I]
		cp			a, ENEMY_MAX - 1
		jr			nz, es_normal
		ld			a, [WK_AREA]
		or			a, a
		jp			z, es_shop
	es_normal:
		ld			a, [ix + 14]
		or			a, a
		jp			z, es_hide		; dead (jp: es_hide moved out of jr range in M9)
		ld			l, [ix + 0]
		ld			h, [ix + 1]
		ld			de, [WK_CAMX]
		or			a, a
		sbc			hl, de			; HL = screen X (signed)
		push		hl
		ld			de, 16
		add			hl, de			; t = screen X + 16
		ld			a, h
		or			a, l
		jp			z, es_hide_p	; t == 0: fully off the left edge
		ld			de, 272
		or			a, a
		sbc			hl, de
		jp			nc, es_hide_p	; t >= 272: fully off either edge
		pop			hl				; HL = screen X
		; M9: hit flash (record +13): blink off-phase hides
		; the plane, the same convention as the boss.
		ld			a, [ix + 13]
		or			a, a
		jr			z, es_flash_ok
		ld			a, [WK_FRAME]
		and			a, 0x02
		jp			nz, es_hide
	es_flash_ok:
		; type -> tile (PX), via a scratch byte (C/D below
		; carry the sprite X and must not be clobbered)
		ld			a, [ix + 3]
		ld			e, a
		ld			d, 0
		push		hl
		ld			hl, enemy_tile_table
		add			hl, de
		ld			a, [hl]
		ld			[WK_T1], a
		pop			hl
		; VER 1.4: a wobbling stalactite (kind 6, state 1)
		; shakes one dot either side of its anchor -- the
		; visible telegraph before it falls
		ld			a, [ix + 3]
		cp			a, 6
		jr			nz, es_nowob
		ld			a, [ix + 9]
		cp			a, 1
		jr			nz, es_nowob
		ld			a, [WK_FRAME]
		and			a, 0x02
		jr			z, es_wob_l
		inc			hl
		jr			es_nowob
	es_wob_l:
		dec			hl
	es_nowob:
		ld			c, l
		ld			a, h
		and			a, 0x03
		ld			d, a
		ld			a, [ix + 11]
		or			a, a
		ld			b, 0x00
		jr			z, es_flags
		ld			b, 0x10			; RVX: facing left
	es_flags:
		; VER 1.2: second frames. The moco bobs and the
		; dashhorn's legs move with their world X (one frame
		; per 4 dots); the flappy's wings follow its sine
		; phase (a flap every 8 phase steps). VER 1.4: the
		; guardian and strong dashhorn share the ground
		; rule, the elder flappy the wing rule; the
		; stalactite has no second frame.
		ld			a, [ix + 3]
		or			a, a
		jr			z, es_anim_ground	; moco
		cp			a, 2
		jr			z, es_anim_ground	; dashhorn
		cp			a, 3
		jr			z, es_anim_ground	; guardian
		cp			a, 5
		jr			z, es_anim_ground	; strong dashhorn
		cp			a, 1
		jr			z, es_anim_flap
		cp			a, 4
		jr			nz, es_anim_done
	es_anim_flap:
		ld			a, [ix + 10]	; flappy phase
		and			a, 0x08
		jr			z, es_anim_done
		ld			a, [ix + 3]
		cp			a, 4
		jr			z, es_af_elder
		ld			a, FLAPPY_TILE_B
		jr			es_anim_set
	es_af_elder:
		ld			a, ELDER_TILE_B
		jr			es_anim_set
	es_anim_ground:
		ld			a, [ix + 0]		; world X low byte
		and			a, 0x04
		jr			z, es_anim_done
		ld			a, [ix + 3]
		or			a, a
		jr			z, es_ag_moco
		cp			a, 3
		jr			z, es_ag_guard
		cp			a, 5
		jr			z, es_ag_sdash
		ld			a, DASH_TILE_B	; kind 2
		jr			es_anim_set
	es_ag_moco:
		ld			a, MOCO_TILE_B
		jr			es_anim_set
	es_ag_guard:
		ld			a, GUARD_TILE_B
		jr			es_anim_set
	es_ag_sdash:
		ld			a, SDASH_TILE_B
	es_anim_set:
		ld			[WK_T1], a
	es_anim_done:
		ld			a, [WK_T1]
		ld			e, a			; pattern PX (per type)
		ld			a, [ix + 2]		; attribute Y (record field)
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		jr			es_next
	es_shop:
		; M9: the weapon-shop keeper on slot 7's plane
		; (town only; the slot's record is dead here).
		ld			hl, SHOP_X
		ld			de, [WK_CAMX]
		or			a, a
		sbc			hl, de			; HL = screen X (signed)
		push		hl
		ld			de, 16
		add			hl, de			; t = screen X + 16
		ld			a, h
		or			a, l
		jr			z, es_shop_hide	; t == 0: fully off the left edge
		ld			de, 272
		or			a, a
		sbc			hl, de
		jr			nc, es_shop_hide	; t >= 272: fully off either edge
		pop			hl				; HL = screen X
		ld			c, l
		ld			a, h
		and			a, 0x03
		ld			d, a
		ld			b, 0x00
		ld			e, SHOP_TILE	; pattern 249
		ld			a, GROUND_Y		; stands on the town ground
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		jr			es_next
	es_shop_hide:
		pop			hl				; discard the saved screen X
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, SHOP_TILE
		call		emit_plane
		ld			[WK_T2], hl
		jr			es_next
	es_hide_p:
		pop			hl				; discard the saved screen X
	es_hide:
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, 0x02
		call		emit_plane
		ld			[WK_T2], hl
	es_next:
		ld			a, [WK_EN_I]
		inc			a
		ld			[WK_EN_I], a
		cp			a, ENEMY_MAX
		jp			nz, es_loop		; (jp: the loop body outgrew jr range in M9)

		; --- planes 10-13: boss (M8), 14: slash, 15-16: waves ---
		ld			a, [WK_BOSS_ACT]
		or			a, a
		jr			nz, sb_active
		jp			sb_hide7		; dormant: hide all seven planes
	sb_active:
		; blink while hit-invincible, faster while dying
		cp			a, 2
		jr			z, sb_blink2
		ld			a, [WK_BOSS_INV]
		or			a, a
		jr			z, sb_vis
		ld			a, [WK_FRAME]
		and			a, 0x04
		jr			z, sb_vis		; blink on-phase: show
		jp			sb_hide7		; blink off-phase: hide
	sb_blink2:
		ld			a, [WK_FRAME]
		and			a, 0x02
		jr			z, sb_vis		; dying blink on-phase: show
		jp			sb_hide7		; dying: the faster blink's off-phase
	sb_vis:
		ld			hl, [WK_BOSS_X]
		ld			de, [WK_CAMX]
		or			a, a
		sbc			hl, de
		ld			[WK_T1], hl		; boss screen X
		ld			a, [WK_BOSS_DIR]
		or			a, a
		jr			nz, sb_left
		; facing right: TL TR / BL BR, no mirroring
		ld			b, 0x00
		ld			hl, [WK_T1]
		ld			e, BOSS_TILE_TL
		ld			a, [WK_BOSS_Y]
		call		sb_emit
		ld			b, 0x00
		ld			hl, [WK_T1]
		ld			de, 16
		add			hl, de
		ld			e, BOSS_TILE_TR
		ld			a, [WK_BOSS_Y]
		call		sb_emit
		ld			b, 0x00
		ld			hl, [WK_T1]
		ld			e, BOSS_TILE_BL
		ld			a, [WK_BOSS_Y]
		add			a, 16
		call		sb_emit
		ld			b, 0x00
		ld			hl, [WK_T1]
		ld			de, 16
		add			hl, de
		ld			e, BOSS_TILE_BR
		ld			a, [WK_BOSS_Y]
		add			a, 16
		call		sb_emit
		jr			sb_slash
	sb_left:
		; facing left: RVX mirrors each tile, so the columns
		; swap places: TR TL / BR BL
		ld			b, 0x10
		ld			hl, [WK_T1]
		ld			e, BOSS_TILE_TR
		ld			a, [WK_BOSS_Y]
		call		sb_emit
		ld			b, 0x10
		ld			hl, [WK_T1]
		ld			de, 16
		add			hl, de
		ld			e, BOSS_TILE_TL
		ld			a, [WK_BOSS_Y]
		call		sb_emit
		ld			b, 0x10
		ld			hl, [WK_T1]
		ld			e, BOSS_TILE_BR
		ld			a, [WK_BOSS_Y]
		add			a, 16
		call		sb_emit
		ld			b, 0x10
		ld			hl, [WK_T1]
		ld			de, 16
		add			hl, de
		ld			e, BOSS_TILE_BL
		ld			a, [WK_BOSS_Y]
		add			a, 16
		call		sb_emit
	sb_slash:
		; plane 14: the slash arc, only while swinging
		ld			a, [WK_BOSS_ACT]
		cp			a, 1
		jr			nz, sb_slash_hide
		ld			a, [WK_BOSS_STATE]
		cp			a, 2
		jr			nz, sb_slash_hide
		ld			a, [WK_BOSS_DIR]
		or			a, a
		ld			b, 0x00
		jr			z, sb_sl_r
		ld			b, 0x10			; RVX: the arc mirrors
		ld			hl, [WK_T1]
		ld			de, 16
		or			a, a
		sbc			hl, de
		jr			sb_sl_x
	sb_sl_r:
		ld			hl, [WK_T1]
		ld			de, 32
		add			hl, de
	sb_sl_x:
		ld			e, SLASH_TILE
		ld			a, [WK_BOSS_Y]
		add			a, 8
		call		sb_emit
		jr			sb_wave_a
	sb_slash_hide:
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, SLASH_TILE
		call		emit_plane
		ld			[WK_T2], hl
	sb_wave_a:
		; plane 15: shockwave A
		ld			hl, [WK_WAVEA_X]
		inc			hl
		ld			a, h
		or			a, l
		jr			z, sb_wa_hide	; inactive
		dec			hl
		ld			de, [WK_CAMX]
		or			a, a
		sbc			hl, de
		ld			b, 0x00
		ld			a, [WK_WAVEA_T]
		ld			e, a
		ld			a, [WK_WAVEA_Y]
		call		sb_emit
		jr			sb_wave_b
	sb_wa_hide:
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, WAVE_TILE
		call		emit_plane
		ld			[WK_T2], hl
	sb_wave_b:
		; plane 16: shockwave B
		ld			hl, [WK_WAVEB_X]
		inc			hl
		ld			a, h
		or			a, l
		jr			z, sb_wb_hide	; inactive
		dec			hl
		ld			de, [WK_CAMX]
		or			a, a
		sbc			hl, de
		ld			b, 0x00
		ld			a, [WK_WAVEB_T]
		ld			e, a
		ld			a, [WK_WAVEB_Y]
		call		sb_emit
		jr			sb_done
	sb_wb_hide:
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, WAVE_TILE
		call		emit_plane
		ld			[WK_T2], hl
		jr			sb_done
	sb_hide7:
		ld			b, 7
	sb_hide_loop:
		push		bc
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, BOSS_TILE_TL
		call		emit_plane
		ld			[WK_T2], hl
		pop			bc
		djnz		sb_hide_loop
	sb_done:
		; (M9 fix: sb_emit sits between here and the HUD
		; block; without this jump the flow fell into
		; sb_emit and its ret left update_sprite early --
		; the HUD, NPC, terminator and the VRAM copy never
		; ran. Present since M8; the game logic was always
		; correct, only the in-game sprite upload stopped
		; at plane 16.)
		jr			sb_hud

	; emit one boss-area plane: in) A = Y, HL = screen X,
	; B = flags, E = pattern. Advances the WK_T2 cursor.
	sb_emit:
		push		af				; keep Y
		ld			c, l
		ld			a, h
		and			a, 0x03
		ld			d, a
		pop			af
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		ret

	sb_hud:
		; --- planes 17-24: HUD (fixed screen positions) ---
		call		compute_digits
		; heart icon
		ld			hl, [WK_T2]
		ld			a, 0
		ld			b, 0
		ld			c, 8
		ld			d, 0
		ld			e, 0x03			; pattern PX3
		call		emit_plane
		ld			[WK_T2], hl
		; HP tens
		ld			a, [WK_DIG]
		add			a, 0x05
		ld			e, a
		ld			hl, [WK_T2]
		ld			a, 0
		ld			b, 0
		ld			c, 26
		ld			d, 0
		call		emit_plane
		ld			[WK_T2], hl
		; HP ones
		ld			a, [WK_DIG + 1]
		add			a, 0x05
		ld			e, a
		ld			hl, [WK_T2]
		ld			a, 0
		ld			b, 0
		ld			c, 34
		ld			d, 0
		call		emit_plane
		ld			[WK_T2], hl
		; coin icon
		ld			hl, [WK_T2]
		ld			a, 0
		ld			b, 0
		ld			c, 52
		ld			d, 0
		ld			e, 0x04			; pattern PX4
		call		emit_plane
		ld			[WK_T2], hl
		; gold thousands
		ld			a, [WK_DIG + 2]
		add			a, 0x05
		ld			e, a
		ld			hl, [WK_T2]
		ld			a, 0
		ld			b, 0
		ld			c, 70
		ld			d, 0
		call		emit_plane
		ld			[WK_T2], hl
		; gold hundreds
		ld			a, [WK_DIG + 3]
		add			a, 0x05
		ld			e, a
		ld			hl, [WK_T2]
		ld			a, 0
		ld			b, 0
		ld			c, 78
		ld			d, 0
		call		emit_plane
		ld			[WK_T2], hl
		; gold tens
		ld			a, [WK_DIG + 4]
		add			a, 0x05
		ld			e, a
		ld			hl, [WK_T2]
		ld			a, 0
		ld			b, 0
		ld			c, 86
		ld			d, 0
		call		emit_plane
		ld			[WK_T2], hl
		; gold ones
		ld			a, [WK_DIG + 5]
		add			a, 0x05
		ld			e, a
		ld			hl, [WK_T2]
		ld			a, 0
		ld			b, 0
		ld			c, 94
		ld			d, 0
		call		emit_plane
		ld			[WK_T2], hl

		; --- plane 25: innkeeper NPC (M5), town area only (M7);
		; VER 1.4: in any other area that has one, the area's
		; treasure chest rides the same plane ---
		ld			a, [WK_AREA]
		or			a, a
		jr			z, npc_town
		ld			a, [WK_CH_IDX]
		cp			a, 0xFF
		jp			z, npc_hide2	; no chest in this area (jp: chest block grew the gap)
		ld			hl, [WK_CH_X]
		ld			de, [WK_CAMX]
		or			a, a
		sbc			hl, de			; HL = screen X (signed)
		push		hl
		ld			de, 16
		add			hl, de			; t = screen X + 16
		ld			a, h
		or			a, l
		jr			z, npc_hide_p	; t == 0: fully off the left edge
		ld			de, 272
		or			a, a
		sbc			hl, de
		jr			nc, npc_hide_p	; t >= 272: fully off either edge
		pop			hl				; HL = screen X
		ld			c, l
		ld			a, h
		and			a, 0x03
		ld			d, a
		ld			b, 0x00
		ld			a, [WK_CH_OPEN]
		or			a, a
		ld			e, CHEST_TILE
		jr			z, npc_chest_emit
		ld			e, CHEST_OPEN_TILE
	npc_chest_emit:
		ld			a, [WK_CH_TOP]
		sub			a, 16			; stands on its ground
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		jr			npc_done
	npc_town:
		ld			hl, NPC_X
		ld			de, [WK_CAMX]
		or			a, a
		sbc			hl, de			; HL = screen X (signed)
		push		hl
		ld			de, 16
		add			hl, de			; t = screen X + 16
		ld			a, h
		or			a, l
		jr			z, npc_hide_p	; t == 0: fully off the left edge
		ld			de, 272
		or			a, a
		sbc			hl, de
		jr			nc, npc_hide_p	; t >= 272: fully off either edge
		pop			hl				; HL = screen X
		ld			c, l
		ld			a, h
		and			a, 0x03
		ld			d, a
		ld			b, 0x00
		ld			e, NPC_TILE		; pattern PX15
		ld			a, GROUND_Y		; stands on the town ground
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		jr			npc_done
	npc_hide_p:
		pop			hl				; discard the saved screen X
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, NPC_TILE
		call		emit_plane
		ld			[WK_T2], hl
		jr			npc_done
	npc_hide2:
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, NPC_TILE
		call		emit_plane
		ld			[WK_T2], hl
	npc_done:

		; --- plane 26: VER 1.6: the Bane Orb HUD icon,
		; shown on the HUD row once the orb is held (story
		; bit1), right of the gold readout ---
		ld			hl, [WK_T2]
		ld			a, [WK_STORY]
		and			a, 0x02
		ld			a, HIDE_Y
		jr			z, orb_icon_emit
		xor			a, a			; Y = 0: the HUD row
	orb_icon_emit:
		ld			b, 0
		ld			c, 110
		ld			d, 0
		ld			e, BANE_TILE
		call		emit_plane
		ld			[WK_T2], hl

		; --- plane 27: VER 1.6 story event: the challenger
		; (area 5: standing before his last words, fallen
		; after) or the Bane Orb light (area 6: only while
		; heard-of and unclaimed, two sparkle frames with
		; a gentle bob) ---
		ld			a, [WK_AREA]
		cp			a, 5
		jr			z, ev_chal
		cp			a, 6
		jp			nz, ev_hide
		ld			a, [WK_STORY]
		and			a, 0x03
		cp			a, 0x01			; heard, not yet held
		jp			nz, ev_hide
		ld			hl, GLOW_X
		ld			a, [WK_FRAME]
		and			a, 0x10
		ld			e, GLOW_TILE
		jr			z, ev_glow_pat
		ld			e, GLOW_TILE_B
	ev_glow_pat:
		ld			a, e
		ld			[WK_T1 + 1], a	; the pattern (DE dies in the clip math)
		ld			a, GLOW_TOP - 16
		ld			[WK_T1], a		; attribute Y base
		ld			a, [WK_FRAME]
		and			a, 0x20
		jr			z, ev_clip		; bob: -2 on the other phase
		ld			a, [WK_T1]
		sub			a, 2
		ld			[WK_T1], a
		jr			ev_clip
	ev_chal:
		ld			hl, CHAL_X
		ld			a, [WK_STORY]
		and			a, 0x01
		ld			e, CHAL_TILE
		jr			z, ev_chal_pat
		ld			e, CHAL_DOWN_TILE	; fallen, forever
	ev_chal_pat:
		ld			a, e
		ld			[WK_T1 + 1], a	; the pattern (DE dies in the clip math)
		ld			a, CHAL_TOP - 16
		ld			[WK_T1], a
	ev_clip:
		; HL = world X, E = pattern, [WK_T1] = attribute Y:
		; the chest emit's clipping idiom
		ld			de, [WK_CAMX]
		or			a, a
		sbc			hl, de			; HL = screen X (signed)
		push		hl
		ld			de, 16
		add			hl, de			; t = screen X + 16
		ld			a, h
		or			a, l
		jr			z, ev_hide_p	; t == 0: fully off the left edge
		ld			de, 272
		or			a, a
		sbc			hl, de
		jr			nc, ev_hide_p	; t >= 272: fully off either edge
		pop			hl				; HL = screen X
		ld			c, l
		ld			a, h
		and			a, 0x03
		ld			d, a
		ld			b, 0x00
		ld			a, [WK_T1 + 1]
		ld			e, a			; the pattern, restored
		ld			a, [WK_T1]
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		jr			ev_done
	ev_hide_p:
		pop			hl				; discard the saved screen X
	ev_hide:
		ld			hl, [WK_T2]
		ld			a, HIDE_Y
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, CHAL_TILE
		call		emit_plane
		ld			[WK_T2], hl
	ev_done:

		; --- plane 28: terminator ---
		ld			hl, [WK_T2]
		ld			a, 216
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, 0
		call		emit_plane

		; --- copy the buffer to the attribute table ---
		; (VER 1.2.1: written at both 0x30000 and 0x30180;
		; see the VRAM_SAT3 comment)
		ld			hl, VRAM_SAT3
		ld			a, SAT3_HI
		call		vram_write_addr
		ld			hl, WK_SATBUF
		ld			bc, (232 << 8) | IO_VDP_PORT0
		otir
		ld			hl, VRAM_SAT3B
		ld			a, SAT3_HI
		call		vram_write_addr
		ld			hl, WK_SATBUF
		ld			bc, (232 << 8) | IO_VDP_PORT0
		otir
		ret
		endscope

; -----------------------------------------------------------------------------
;	The palette lives in bank 2 (pal_data, gen_tiles.py): under
;	EPAL=1, entries 0-15 keep the VER 1.1 sprite colours above
;	(same RGB values, widened to 5 bits), entries 16-255 are
;	the background zones. init_screen uploads all 256 entries.
; -----------------------------------------------------------------------------
;	Player tile for sprite mode 3, 16x16 dots x 4 bits (original
;	character: red hat with a yellow emblem, face, blue clothes,
;	brown belt and boots, gray sword in the right hand).
;	Each row is 8 bytes, high nibble = left dot. Color 0 = transparent.
;	The tile is stored linearly here and written to the pattern
;	sheet with a 128-byte stride by init_sprites.
; -----------------------------------------------------------------------------
player_tile::
		defb		0x00, 0x00, 0xAA, 0xAA, 0xAA, 0x00, 0x00, 0x00	; ....RRRRRR......
		defb		0x00, 0x0A, 0xAA, 0xAA, 0xAA, 0xA0, 0x00, 0x00	; ...RRRRRRRR.....
		defb		0x00, 0xAE, 0xAA, 0xAA, 0xAA, 0xAA, 0xA0, 0x00	; ..RYRRRRRRRRR...
		defb		0x00, 0x0A, 0xCC, 0xCC, 0xCC, 0xA0, 0x00, 0x00	; ...RSSSSSSR.....
		defb		0x00, 0x0A, 0xCC, 0x1C, 0x1C, 0xA0, 0x0D, 0x00	; ...RSSKSKSR..G..
		defb		0x00, 0x0A, 0xCC, 0xCC, 0xCC, 0xA0, 0x00, 0x00	; ...RSSSSSSR..G..
		defb		0x00, 0x00, 0xCC, 0xCC, 0xCC, 0x00, 0x0D, 0x00	; ....SSSSSS...G..
		defb		0x00, 0x00, 0x0C, 0xCC, 0xC0, 0x00, 0x0D, 0x00	; .....SSSS....G..
		defb		0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0x0D, 0x00	; ..BBBBBBBBBB.G..
		defb		0x00, 0xB6, 0x6B, 0xBB, 0xBB, 0xBB, 0x0D, 0x00	; ..BWWBBBBBBB.G..
		defb		0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0x0D, 0x00	; ..BBBBBBBBBB.G..
		defb		0x0B, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0xEE, 0xE0	; .BBBBBBBBBBBYYY.
		defb		0x00, 0x88, 0x88, 0x88, 0x88, 0x88, 0x08, 0x00	; ..NNNNNNNNNN.N..
		defb		0x00, 0xBB, 0xBB, 0x00, 0xBB, 0xBB, 0x00, 0x00	; ..BBBB..BBBB....
		defb		0x00, 0xBB, 0xBB, 0x00, 0xBB, 0xBB, 0x00, 0x00	; ..BBBB..BBBB....
		defb		0x08, 0x88, 0x88, 0x00, 0x88, 0x88, 0x80, 0x00	; .NNNNN..NNNNN...

; -----------------------------------------------------------------------------
;	Sword tile (PX1), 16x16: a sword pointing right (brown handle,
;	yellow guard, gray blade). Shown next to the player while
;	attacking; RVX flips it for a left-facing swing.
; -----------------------------------------------------------------------------
sword_tile::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x0E, 0x0D, 0xDD, 0xDD, 0xDD, 0xD0
		defb		0x88, 0x88, 0xEE, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD
		defb		0x88, 0x88, 0xEE, 0xDD, 0xDD, 0xDD, 0xDD, 0xD0
		defb		0x00, 0x00, 0x0E, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00

; -----------------------------------------------------------------------------
;	Enemy tile (PX2), 16x16: a round green creature with two eyes
;	and red feet, facing right (RVX flips it when walking left).
; -----------------------------------------------------------------------------
enemy_tile::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x33, 0x33, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x33, 0x33, 0x33, 0x33, 0x00, 0x00
		defb		0x00, 0x03, 0x33, 0x33, 0x33, 0x33, 0x30, 0x00
		defb		0x00, 0x33, 0x33, 0x33, 0x31, 0x33, 0x13, 0x00
		defb		0x00, 0x33, 0x33, 0x33, 0x31, 0x33, 0x13, 0x00
		defb		0x00, 0x33, 0x33, 0x33, 0x33, 0x33, 0x33, 0x00
		defb		0x00, 0x33, 0x33, 0x33, 0x33, 0x33, 0x33, 0x00
		defb		0x00, 0x33, 0x33, 0x33, 0x33, 0x33, 0x33, 0x00
		defb		0x00, 0x03, 0x33, 0x33, 0x33, 0x33, 0x30, 0x00
		defb		0x00, 0x00, 0x33, 0x33, 0x33, 0x33, 0x00, 0x00
		defb		0x00, 0x0A, 0xAA, 0x00, 0x00, 0xAA, 0xA0, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00

; -----------------------------------------------------------------------------
;	Flappy tile (pattern 240, PY15 band), 16x16: a round violet bird with a wing,
;	a yellow beak and feet, facing right (M7). Original.
; -----------------------------------------------------------------------------
flappy_tile::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x0B, 0xBB, 0xBB, 0x00, 0x00, 0x00
		defb		0x00, 0x0B, 0xBB, 0xBB, 0xBB, 0xB0, 0x00, 0x00
		defb		0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0x0E, 0xE0
		defb		0x0B, 0xBB, 0xBB, 0x1B, 0xBB, 0xBB, 0xE0, 0x00
		defb		0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0xB0, 0x00, 0x00
		defb		0xAB, 0xBB, 0xBB, 0xBB, 0xB0, 0x00, 0x00, 0x00
		defb		0xAA, 0xBA, 0xBB, 0xB0, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0xAA, 0x00, 0x00, 0x0B, 0xB0, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0xE0, 0xE0, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00

; -----------------------------------------------------------------------------
;	Dashhorn tile (pattern 241, PY15 band), 16x16: a brown horned quadruped with
;	a light belly, facing right (M7). Original.
; -----------------------------------------------------------------------------
dash_tile::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x60, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x06, 0x66, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x88, 0x88, 0x88, 0x80
		defb		0x00, 0x00, 0x88, 0x88, 0x88, 0x81, 0x88, 0x80
		defb		0x00, 0x88, 0x88, 0x88, 0x88, 0x88, 0x88, 0x00
		defb		0x08, 0x88, 0x88, 0x88, 0x88, 0x88, 0x88, 0x80
		defb		0x08, 0x89, 0x99, 0x99, 0x99, 0x99, 0x88, 0x80
		defb		0x00, 0x89, 0x99, 0x99, 0x99, 0x99, 0x88, 0x00
		defb		0x00, 0x88, 0x88, 0x88, 0x88, 0x88, 0x88, 0x00
		defb		0x00, 0x88, 0x08, 0x80, 0x88, 0x08, 0x80, 0x00
		defb		0x00, 0x88, 0x08, 0x80, 0x88, 0x08, 0x80, 0x00
		defb		0x00, 0x88, 0x08, 0x80, 0x88, 0x08, 0x80, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00


; -----------------------------------------------------------------------------
;	Boss tiles (M8, patterns 242-245): VALG the Shadow Eater
;	King, 32x32 dots facing right, drawn as four 16x16 tiles
;	(top-left / top-right / bottom-left / bottom-right). A
;	crowned, horned wraith in a dark-blue robe with a gold
;	belt, red eyes and a red-gem scepter. Generated from a
;	character map (hidden_files/m8_verify/gen_boss.py).
;	Original.
; -----------------------------------------------------------------------------
;	VER 1.2 sprite tiles (NULGARDE, the walk / second frames,
;	the abyss bolt) live in ROM bank 3 (sprdata.asm) -- page 1
;	is full. stage_tile in the init section uploads them.
; -----------------------------------------------------------------------------

; -----------------------------------------------------------------------------
boss_tl_tile::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x0E, 0x00, 0x0E
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x0E, 0x00, 0x0E
		defb		0x00, 0x00, 0xD0, 0x00, 0x00, 0x0E, 0xEE, 0xEE
		defb		0x00, 0x0D, 0xDD, 0x00, 0x00, 0x0E, 0xEE, 0xEE
		defb		0x00, 0xDD, 0x00, 0xDD, 0x00, 0x0B, 0xBB, 0xBB
		defb		0x00, 0xD0, 0x00, 0x0D, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x0D, 0x00, 0x00, 0x0D, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x0D, 0x00, 0x00, 0x0D, 0xBB, 0x1B, 0xBB, 0xBB
		defb		0x00, 0xD0, 0x00, 0x0D, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x0D, 0x00, 0x0D, 0xBB, 0xAA, 0xBB, 0xBA
		defb		0x00, 0x00, 0xD0, 0x0D, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x00, 0x0D, 0x0D, 0xBB, 0xB1, 0xBB, 0xBB
		defb		0x00, 0x00, 0x00, 0xDD, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x00, 0x00, 0x0D, 0xBB, 0x1B, 0xBF, 0xFB
		defb		0x00, 0x00, 0x00, 0x00, 0xDB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x00, 0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB
boss_tr_tile::
		defb		0x00, 0x0E, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x0E, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0xEE, 0xEE, 0x00, 0x00, 0x00, 0xD0, 0x00, 0x00
		defb		0xEE, 0xEE, 0x00, 0x00, 0x0D, 0xDD, 0x00, 0x00
		defb		0xBB, 0xBB, 0x00, 0x0D, 0xD0, 0x0D, 0xD0, 0x00
		defb		0xBB, 0xBB, 0xBB, 0xD0, 0x00, 0x0D, 0x00, 0x00
		defb		0xBB, 0xBB, 0xBB, 0xD0, 0x0A, 0xAA, 0x00, 0x00
		defb		0xBB, 0x1B, 0xBD, 0x00, 0xAE, 0xFA, 0x00, 0x00
		defb		0xBB, 0xBB, 0xBD, 0x00, 0xAA, 0xA0, 0x00, 0x00
		defb		0xAB, 0xBB, 0xD0, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xBB, 0xBD, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0x1B, 0xBB, 0xD0, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xBD, 0xD0, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xB1, 0xBD, 0x00, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xD0, 0x00, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xBB, 0x00, 0x00, 0x0E, 0x00, 0x00, 0x00
boss_bl_tile::
		defb		0x00, 0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x0B, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x1B, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x1B, 0xBB, 0xBB, 0xBD, 0xDD, 0xDD, 0xDD
		defb		0x00, 0x0B, 0xBB, 0xBB, 0xBD, 0xDD, 0xDD, 0xDD
		defb		0x00, 0x00, 0xBB, 0xBB, 0xEE, 0xEE, 0xEE, 0xEE
		defb		0x00, 0x00, 0x1B, 0xBB, 0xEE, 0xEA, 0xAE, 0xEE
		defb		0x00, 0x00, 0x0B, 0xBB, 0xBE, 0xEE, 0xEE, 0xEE
		defb		0x00, 0x00, 0x0F, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x00, 0xF0, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x0F, 0x00, 0x0B, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x00, 0x00, 0x0B, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x00, 0x00, 0x0B, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x00, 0x00, 0x0B, 0xBB, 0x1B, 0xBB, 0xB1
		defb		0x00, 0x00, 0x00, 0x0B, 0xBB, 0xBB, 0xBB, 0xBB
		defb		0x00, 0x00, 0x00, 0x0B, 0xBB, 0x1B, 0xBB, 0x1B
boss_br_tile::
		defb		0xBB, 0xBB, 0xBB, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xBB, 0xBB, 0xB0, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xBB, 0xBB, 0xB1, 0x0E, 0x00, 0x00, 0x00
		defb		0xDB, 0xBB, 0xBB, 0xB1, 0x0E, 0x00, 0x00, 0x00
		defb		0xDB, 0xBB, 0xBB, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xEE, 0xBB, 0xBB, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xEB, 0xBB, 0x10, 0x00, 0x00, 0xE0, 0x00, 0x00
		defb		0xEB, 0xBB, 0xB0, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xBB, 0xF0, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xBB, 0x00, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xB0, 0x00, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xB0, 0x00, 0x00, 0x0E, 0x00, 0x00, 0x00
		defb		0xBB, 0xB0, 0x00, 0x00, 0x11, 0x00, 0x00, 0x00
		defb		0xBB, 0xB0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0xBB, 0xB0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0xBB, 0xB0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
; Shockwave tile (M8, pattern 246): a ground-hugging burst
; of dust and sparks that runs along the floor. Original.
tile_wave::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x0F, 0xF0, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0xFA, 0xAF, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x0F, 0xAA, 0xAA, 0xF0, 0x00, 0x00
		defb		0x00, 0x00, 0xFA, 0xDD, 0xDD, 0xAF, 0x00, 0x00
		defb		0x00, 0x0F, 0xAD, 0xDD, 0xDD, 0xDA, 0xF0, 0x00
		defb		0x00, 0xFA, 0xDD, 0xDD, 0xDD, 0xDD, 0xAF, 0x00
		defb		0x0F, 0xAD, 0xDD, 0xDD, 0xDD, 0xDD, 0xDA, 0xF0
		defb		0xFA, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD, 0xAF
		defb		0xDD, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD
; Slash tile (M8, pattern 247): the boss's diagonal sword
; arc, drawn pointing right-down (RVX mirrors it). Original.
tile_slash::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0F, 0xF0
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFE, 0xF0
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x0F, 0xEF, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0xFE, 0xF0, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x0F, 0xEF, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0xFE, 0xF0, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x0F, 0xEF, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0xFE, 0xF0, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x0F, 0xEF, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0xFE, 0xF0, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x0F, 0xEF, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0xFE, 0xF0, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x0F, 0xEF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x0F, 0xF0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
; Astra Orb tile (M8, pattern 248): a glowing yellow-white
; orb, shown on the ending screen. Original.
tile_orb::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x0F, 0xF0, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0xFE, 0xEF, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x0F, 0xEE, 0xEE, 0xF0, 0x00, 0x00
		defb		0x00, 0x00, 0xFE, 0xFF, 0xFF, 0xEF, 0x00, 0x00
		defb		0x00, 0x0F, 0xEF, 0xFF, 0xFF, 0xFE, 0xF0, 0x00
		defb		0x00, 0x0E, 0xFF, 0xFF, 0xFF, 0xFF, 0xE0, 0x00
		defb		0x00, 0x0E, 0xFF, 0xFF, 0xFF, 0xFF, 0xE0, 0x00
		defb		0x00, 0x0E, 0xFF, 0xFF, 0xFF, 0xFF, 0xE0, 0x00
		defb		0x00, 0x0F, 0xEF, 0xFF, 0xFF, 0xFE, 0xF0, 0x00
		defb		0x00, 0x00, 0xFE, 0xFF, 0xFF, 0xEF, 0x00, 0x00
		defb		0x00, 0x00, 0x0F, 0xEE, 0xEE, 0xF0, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0xFE, 0xEF, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x0F, 0xF0, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00

; -----------------------------------------------------------------------------
;	Heart tile (PX3) for the HUD: a red heart with a white shine.
; -----------------------------------------------------------------------------
heart_tile::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0xAA, 0xAA, 0x00, 0xAA, 0xAA, 0x00, 0x00
		defb		0x00, 0x6A, 0xAA, 0xAA, 0xAA, 0xAA, 0x00, 0x00
		defb		0x00, 0xAA, 0xAA, 0xAA, 0xAA, 0xAA, 0x00, 0x00
		defb		0x00, 0xAA, 0xAA, 0xAA, 0xAA, 0xAA, 0x00, 0x00
		defb		0x00, 0x0A, 0xAA, 0xAA, 0xAA, 0xA0, 0x00, 0x00
		defb		0x00, 0x00, 0xAA, 0xAA, 0xAA, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x0A, 0xAA, 0xA0, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0xAA, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00

; -----------------------------------------------------------------------------
;	Coin tile (PX4) for the HUD: a gold coin with a darker core.
; -----------------------------------------------------------------------------
coin_tile::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x0E, 0xEE, 0xEE, 0xE0, 0x00, 0x00
		defb		0x00, 0x0E, 0xEE, 0xEE, 0xEE, 0xEE, 0x00, 0x00
		defb		0x00, 0xEE, 0xEE, 0x77, 0x77, 0xEE, 0xE0, 0x00
		defb		0x00, 0xEE, 0xEE, 0x77, 0x77, 0xEE, 0xE0, 0x00
		defb		0x00, 0xEE, 0xEE, 0x77, 0x77, 0xEE, 0xE0, 0x00
		defb		0x00, 0x0E, 0xEE, 0xEE, 0xEE, 0xEE, 0x00, 0x00
		defb		0x00, 0x00, 0x0E, 0xEE, 0xEE, 0xE0, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00

; -----------------------------------------------------------------------------
;	Digit font for the HUD tiles (PX5-PX14), 1 bit per dot,
;	bit7 = leftmost dot, 16 rows per digit (the glyph sits in
;	rows 2-12). Expanded to color-6 nibbles by write_digit_tiles.
; -----------------------------------------------------------------------------
digit_font::
		; '0'
		defb		0x00, 0x00, 0x3C, 0x66, 0x6E, 0x76, 0x66, 0x66
		defb		0x66, 0x66, 0x66, 0x3C, 0x00, 0x00, 0x00, 0x00
		; '1'
		defb		0x00, 0x00, 0x18, 0x38, 0x18, 0x18, 0x18, 0x18
		defb		0x18, 0x18, 0x18, 0x3C, 0x00, 0x00, 0x00, 0x00
		; '2'
		defb		0x00, 0x00, 0x3C, 0x66, 0x06, 0x0C, 0x18, 0x30
		defb		0x60, 0x60, 0x60, 0x7E, 0x00, 0x00, 0x00, 0x00
		; '3'
		defb		0x00, 0x00, 0x3C, 0x66, 0x06, 0x06, 0x1C, 0x06
		defb		0x06, 0x06, 0x06, 0x3C, 0x00, 0x00, 0x00, 0x00
		; '4'
		defb		0x00, 0x00, 0x0C, 0x1C, 0x3C, 0x6C, 0x6C, 0x7E
		defb		0x0C, 0x0C, 0x0C, 0x0C, 0x00, 0x00, 0x00, 0x00
		; '5'
		defb		0x00, 0x00, 0x7E, 0x60, 0x60, 0x60, 0x7C, 0x06
		defb		0x06, 0x06, 0x66, 0x3C, 0x00, 0x00, 0x00, 0x00
		; '6'
		defb		0x00, 0x00, 0x3C, 0x66, 0x60, 0x60, 0x7C, 0x66
		defb		0x66, 0x66, 0x66, 0x3C, 0x00, 0x00, 0x00, 0x00
		; '7'
		defb		0x00, 0x00, 0x7E, 0x06, 0x06, 0x06, 0x0C, 0x0C
		defb		0x18, 0x18, 0x18, 0x18, 0x00, 0x00, 0x00, 0x00
		; '8'
		defb		0x00, 0x00, 0x3C, 0x66, 0x66, 0x66, 0x3C, 0x66
		defb		0x66, 0x66, 0x66, 0x3C, 0x00, 0x00, 0x00, 0x00
		; '9'
		defb		0x00, 0x00, 0x3C, 0x66, 0x66, 0x66, 0x66, 0x3E
		defb		0x06, 0x06, 0x06, 0x3C, 0x00, 0x00, 0x00, 0x00

; =============================================================================
;	Milestone 5 additions: town NPC (inn) + message window,
;	PSG sound effects, OPLL BGM.
; =============================================================================

; -----------------------------------------------------------------------------
;	Innkeeper tile (PX15), 16x16: white headscarf, face, gray robe
;	with a white apron, brown shoes. Original character.
; -----------------------------------------------------------------------------
innkeeper_tile::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; ................
		defb		0x00, 0x00, 0x06, 0x66, 0x66, 0x60, 0x00, 0x00	; .....WWWWWW.....
		defb		0x00, 0x00, 0x66, 0x66, 0x66, 0x66, 0x00, 0x00	; ....WWWWWWWW....
		defb		0x00, 0x00, 0x6C, 0xCC, 0xCC, 0xC6, 0x00, 0x00	; ....WSSSSSSW....
		defb		0x00, 0x00, 0xCC, 0x1C, 0xC1, 0xCC, 0x00, 0x00	; ....SSKSSKSS....
		defb		0x00, 0x00, 0xCC, 0xCC, 0xCC, 0xCC, 0x00, 0x00	; ....SSSSSSSS....
		defb		0x00, 0x00, 0x0C, 0xCC, 0xCC, 0xC0, 0x00, 0x00	; .....SSSSSS.....
		defb		0x00, 0x0D, 0xDD, 0xDD, 0xDD, 0xDD, 0xD0, 0x00	; ...GGGGGGGGGG...
		defb		0x00, 0xDD, 0xDD, 0x66, 0x66, 0xDD, 0xDD, 0x00	; ..GGGGWWWWGGGG..
		defb		0x00, 0xDD, 0xDD, 0x66, 0x66, 0xDD, 0xDD, 0x00	; ..GGGGWWWWGGGG..
		defb		0x00, 0xDD, 0xDD, 0x66, 0x66, 0xDD, 0xDD, 0x00	; ..GGGGWWWWGGGG..
		defb		0x00, 0xDD, 0xDD, 0x66, 0x66, 0xDD, 0xDD, 0x00	; ..GGGGWWWWGGGG..
		defb		0x00, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD, 0x00	; ..GGGGGGGGGGGG..
		defb		0x00, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD, 0x00	; ..GGGGGGGGGGGG..
		defb		0x00, 0x08, 0x88, 0x00, 0x00, 0x88, 0x80, 0x00	; ...NNN....NNN...
		defb		0x00, 0x88, 0x88, 0x00, 0x00, 0x88, 0x88, 0x00	; ..NNNN....NNNN..

; -----------------------------------------------------------------------------
;	Shopkeeper tile (pattern 249, PY15 band), 16x16: a
;	blacksmith with a red bandana, gray shirt and brown
;	apron, a hammer raised in his right hand (M9).
;	Original character.
; -----------------------------------------------------------------------------
shopkeeper_tile::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; ................
		defb		0x00, 0x00, 0x0A, 0xAA, 0xAA, 0xA0, 0x00, 0x00	; .....RRRRRR.....
		defb		0x00, 0x00, 0xAA, 0xAA, 0xAA, 0xAA, 0x00, 0x00	; ....RRRRRRRR....
		defb		0x00, 0x00, 0xAC, 0xCC, 0xCC, 0xCA, 0x00, 0x00	; ....RSSSSSSR....
		defb		0x00, 0x00, 0xCC, 0x1C, 0xC1, 0xCC, 0x00, 0x00	; ....SSKSSKSS....
		defb		0x00, 0x00, 0xCC, 0xCC, 0xCC, 0xCC, 0x0F, 0xF0	; ....SSSSSSSS..FF
		defb		0x00, 0x00, 0x0C, 0xCC, 0xCC, 0xC0, 0x8F, 0xF0	; .....SSSSSS..HFF
		defb		0x00, 0x0D, 0xDD, 0xDD, 0xDD, 0xDD, 0x80, 0x00	; ...GGGGGGGGG.H..
		defb		0x00, 0xDD, 0xD8, 0x88, 0x8D, 0xDC, 0x80, 0x00	; ..GGGNNNNGGSH...
		defb		0x00, 0xDD, 0xD8, 0x88, 0x8D, 0xDD, 0x80, 0x00	; ..GGGNNNNGGG.H..
		defb		0x00, 0xDD, 0xD8, 0x88, 0x8D, 0xDD, 0x00, 0x00	; ..GGGNNNNGGG....
		defb		0x00, 0x0D, 0xD8, 0x88, 0x8D, 0xD0, 0x00, 0x00	; ...GGNNNNGG.....
		defb		0x00, 0x00, 0x88, 0x88, 0x88, 0x00, 0x00, 0x00	; ....NNNNNN......
		defb		0x00, 0x00, 0xBB, 0x00, 0xBB, 0x00, 0x00, 0x00	; ....BB..BB......
		defb		0x00, 0x00, 0xBB, 0x00, 0xBB, 0x00, 0x00, 0x00	; ....BB..BB......
		defb		0x00, 0x08, 0x88, 0x00, 0x88, 0x80, 0x00, 0x00	; ...NNN..NNN.....

; -----------------------------------------------------------------------------
;	Snapshot the keyboard rows used by the game (row 8: cursors /
;	space, row 5: X key), keeping the previous frame's values for
;	press-edge detection (M5). The snapshots exist because the
;	move routines destroy the registers (M2 bug #5).
; -----------------------------------------------------------------------------
		scope		sc_read_keys
read_keys::
		ld			a, [WK_KEYS]
		ld			[WK_KEYS_PREV], a
		ld			a, [WK_KEYS5]
		ld			[WK_KEYS5_PREV], a
		ld			a, 8
		call		SNSMAT
		ld			[WK_KEYS], a
		ld			a, 5
		call		SNSMAT
		ld			[WK_KEYS5], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Try to talk to the innkeeper (M5). Called on an UP key press
;	edge. The talk only happens while the player stands on the
;	town ground within NPC_X +/- 24 dots and is not mid-swing.
;	The inn charges INN_PRICE gold for a full heal (SPEC: fixed
;	price); with full HP it only shows the message, and with too
;	little gold it refuses. The message itself is always the
;	same fixed line (SPEC section 1).
; -----------------------------------------------------------------------------
		scope		sc_try_talk
try_talk::
		ld			a, [WK_AREA]	; the innkeeper is in the town (M7)
		or			a, a
		ret			nz
		ld			a, [WK_ON_GROUND]
		or			a, a
		ret			z				; airborne
		ld			a, [WK_PLAYER_Y]
		cp			a, GROUND_Y
		ret			nz				; not on the town ground (roof etc.)
		ld			a, [WK_ATK_T]
		or			a, a
		ret			nz				; mid-swing
		ld			hl, [WK_PLAYER_X]
		ld			de, NPC_X - 24
		or			a, a
		sbc			hl, de
		ret			c				; left of the talk range
		ld			hl, [WK_PLAYER_X]
		ld			de, NPC_X + 25
		or			a, a
		sbc			hl, de
		ret			nc				; right of the talk range
		; --- the talk happens ---
		ld			a, [WK_HP]
		ld			b, a
		ld			a, [WK_HPMAX]	; M6: the maximum is a variable now
		cp			a, b
		jr			z, tt_full
		ld			hl, [WK_GOLD]
		ld			de, INN_PRICE
		or			a, a
		sbc			hl, de
		jr			c, tt_denied		; not enough gold
		ld			[WK_GOLD], hl
		ld			a, [WK_HPMAX]
		ld			[WK_HP], a
		ld			a, SE_HEAL
		call		se_start
		ld			hl, msg_text_healed
		jr			tt_save
	tt_denied:
		ld			a, SE_DENIED
		call		se_start
		ld			hl, msg_text_denied
		jr			tt_save
	tt_full:
		ld			a, SE_TALK
		call		se_start
		ld			hl, msg_text_saved
	tt_save:
		; M6: record the journey (SPEC2 section 5). Talking
		; to the innkeeper saves the game for free, in the
		; state after the heal above; the record is written
		; now, at the start of the conversation, so it
		; survives even a reset while the window is open.
		; Without cartridge SRAM the inn keeps the exact M5
		; behaviour (heal only, the classic one-line text).
		ld			a, [WK_FLAGS]
		or			a, 0x01			; flag: talked to the innkeeper
		ld			[WK_FLAGS], a
		ld			a, [WK_SRAM_OK]
		or			a, a
		jr			nz, tt_have_text
		ld			hl, msg_text		; M5 line (no SRAM)
	tt_have_text:
		ld			[WK_MSG_TEXT], hl
		call		save_write		; no-op when SRAM is absent
		xor			a, a
		ld			[WK_MSG_MODE], a	; inn window mode
		call		msg_draw
		ld			a, 1
		ld			[WK_MSG], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.6: talk to the dying challenger in the crystal
;	cave (area 5). Same shape as the inn talk (grounded, not
;	mid-swing, within +/-24 dots, on his own ground line).
;	The event is one-shot: story bit0 is set the moment the
;	talk starts, so he never speaks again -- from the next
;	frame on he lies fallen (update_sprite draws the fallen
;	pattern), and the bit reaches the save record at the
;	inn. His three lines run through the message chain
;	(WK_MSG_CHAIN; see umi_close).
; -----------------------------------------------------------------------------
		scope		sc_try_challenger
try_challenger::
		ld			a, [WK_AREA]	; the challenger is in area 5
		cp			a, 5
		ret			nz
		ld			a, [WK_STORY]
		and			a, 0x01
		ret			nz				; his words are spent
		ld			a, [WK_ON_GROUND]
		or			a, a
		ret			z				; airborne
		ld			a, [WK_PLAYER_Y]
		add			a, 16			; feet line
		cp			a, CHAL_TOP
		ret			nz				; not on his ground
		ld			a, [WK_ATK_T]
		or			a, a
		ret			nz				; mid-swing
		ld			hl, [WK_PLAYER_X]
		ld			de, CHAL_X - 24
		or			a, a
		sbc			hl, de
		ret			c				; left of the talk range
		ld			hl, [WK_PLAYER_X]
		ld			de, CHAL_X + 25
		or			a, a
		sbc			hl, de
		ret			nc				; right of the talk range
		; --- his last words begin: the event flag goes in
		; at once, so even a reset mid-speech leaves him
		; silent (the talk itself is not repeatable) ---
		ld			a, [WK_STORY]
		or			a, 0x01
		ld			[WK_STORY], a
		ld			a, SE_TALK
		call		se_start
		ld			hl, msg_chal_1
		ld			[WK_MSG_TEXT], hl
		ld			hl, chal_chain	; lines 2 and 3 follow on close
		ld			[WK_MSG_CHAIN], hl
		xor			a, a
		ld			[WK_MSG_MODE], a	; plain window mode
		call		msg_draw
		ld			a, 1
		ld			[WK_MSG], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Try to talk to the weapon-shop keeper (M9). Same shape
;	as the inn talk (try_talk): town area, on the town
;	ground, not mid-swing, within SHOP_X +/- 24 -- a range
;	that does not overlap the innkeeper's. Opens the shop
;	window (message mode 2) on the sword line. Buying does
;	NOT save the game: recording the journey stays the
;	inn's job (SPEC2 section 5).
; -----------------------------------------------------------------------------
		scope		sc_try_shop
try_shop::
		ld			a, [WK_AREA]	; the shop is in the town
		or			a, a
		ret			nz
		ld			a, [WK_ON_GROUND]
		or			a, a
		ret			z				; airborne
		ld			a, [WK_PLAYER_Y]
		cp			a, GROUND_Y
		ret			nz				; not on the town ground
		ld			a, [WK_ATK_T]
		or			a, a
		ret			nz				; mid-swing
		ld			hl, [WK_PLAYER_X]
		ld			de, SHOP_X - 24
		or			a, a
		sbc			hl, de
		ret			c				; left of the talk range
		ld			hl, [WK_PLAYER_X]
		ld			de, SHOP_X + 25
		or			a, a
		sbc			hl, de
		ret			nc				; right of the talk range
		; --- the shop opens ---
		ld			a, SE_TALK
		call		se_start
		xor			a, a
		ld			[WK_SHOP_ITEM], a	; start on the sword line
		ld			[WK_SHOP_DENY], a
		call		shop_line
		ld			a, 2
		ld			[WK_MSG_MODE], a	; shop window mode
		call		msg_draw
		ld			a, 1
		ld			[WK_MSG], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.4: try to open the area's treasure chest (SPEC2
;	13.3). Called on an UP key edge; the conditions mirror
;	the inn talk (grounded, not mid-swing), with the feet
;	on the chest's own ground and the player within 12
;	dots of it. The opened bit is set in WK_CHEST_OPEN at
;	once (it reaches the save record the next time the
;	inn writes one). A gold chest pays its amount; a herb
;	chest raises max HP by HERB_HP_UP and heals fully
;	(the shop rule), or pays HERB_PRICE gold when max HP
;	is already at the cap.
; -----------------------------------------------------------------------------
		scope		sc_try_chest
try_chest::
		ld			a, [WK_CH_IDX]
		cp			a, 0xFF
		ret			z				; no chest in this area
		ld			a, [WK_CH_OPEN]
		or			a, a
		ret			nz				; already opened
		ld			a, [WK_ON_GROUND]
		or			a, a
		ret			z				; airborne
		ld			a, [WK_PLAYER_Y]
		add			a, 16			; feet line
		ld			b, a
		ld			a, [WK_CH_TOP]
		cp			a, b
		ret			nz				; not on the chest's ground
		ld			a, [WK_ATK_T]
		or			a, a
		ret			nz				; mid-swing
		ld			hl, [WK_PLAYER_X]
		ld			de, [WK_CH_X]
		or			a, a
		sbc			hl, de			; HL = player - chest (signed)
		bit			7, h
		jr			z, tc_dist_ok
		ld			a, l
		cpl
		ld			l, a
		ld			a, h
		cpl
		ld			h, a
		inc			hl				; HL = |distance|
	tc_dist_ok:
		ld			a, h
		or			a, a
		ret			nz				; 256+ dots away
		ld			a, l
		cp			a, 13
		ret			nc				; more than 12 dots away
		; --- open it: the flag bit goes in first ---
		ld			a, [WK_CH_IDX]
		ld			e, a
		ld			d, 0
		ld			hl, bit_mask_table
		add			hl, de
		ld			a, [WK_CHEST_OPEN]
		or			a, [hl]
		ld			[WK_CHEST_OPEN], a
		ld			a, [hl]
		ld			[WK_CH_OPEN], a	; the plane shows it open now
		; --- fetch the kind / amount from the table ---
		ld			a, [WK_CH_IDX]
		add			a, a
		add			a, a
		add			a, a			; index * 8
		ld			e, a
		ld			d, 0
		ld			hl, chest_table
		add			hl, de
		ld			de, 5
		add			hl, de			; +5: kind
		ld			a, [hl]
		inc			hl				; +6: amount
		ld			e, [hl]
		inc			hl
		ld			d, [hl]			; DE = amount
		or			a, a
		jr			z, tc_gold
		; --- a life herb (or its price at the HP cap) ---
		ld			a, [WK_HPMAX]
		cp			a, HPMAX_LIMIT
		jr			nc, tc_herb_gold
		add			a, HERB_HP_UP
		ld			[WK_HPMAX], a
		ld			[WK_HP], a		; full heal, the shop rule
		ld			a, SE_HEAL
		call		se_start
		ld			hl, msg_text_herb
		jr			tc_show
	tc_herb_gold:
		ld			de, HERB_PRICE	; at the cap the herb turns to coin
	tc_gold:
		ld			[WK_T1], de		; the amount, for the message
		ld			hl, [WK_GOLD]
		add			hl, de
		push		hl				; the sum
		ld			de, GOLD_MAX + 1
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, tc_gold_ok	; sum < 10000: keep it
		ld			hl, GOLD_MAX
	tc_gold_ok:
		ld			[WK_GOLD], hl
		ld			a, SE_KILL		; the coin jingle
		call		se_start
		call		chest_gold_text
		ld			hl, WK_CHEST_STR
	tc_show:
		ld			[WK_MSG_TEXT], hl
		xor			a, a
		ld			[WK_MSG_MODE], a	; plain window mode
		call		msg_draw
		ld			a, 1
		ld			[WK_MSG], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.4: compose the gold chest line into WK_CHEST_STR:
;	"YOU GOT n GOLD!" for the amount in WK_T1 (100-250, so
;	the decimal conversion is three fixed digits).
; -----------------------------------------------------------------------------
		scope		sc_chest_gold_text
chest_gold_text::
		ld			hl, msg_text_got	; "YOU GOT "
		ld			de, WK_CHEST_STR
	cg_copy:
		ld			a, [hl]
		or			a, a
		jr			z, cg_num
		ld			[de], a
		inc			hl
		inc			de
		jr			cg_copy
	cg_num:
		ld			a, [WK_T1]		; amount (< 256)
		ld			b, -1
	cg_h:
		inc			b
		sub			a, 100
		jr			nc, cg_h
		add			a, 100			; A = remainder, B = hundreds
		ld			c, a
		ld			a, b
		add			a, '0'
		ld			[de], a
		inc			de
		ld			a, c
		ld			b, -1
	cg_t:
		inc			b
		sub			a, 10
		jr			nc, cg_t
		add			a, 10
		ld			c, a
		ld			a, b
		add			a, '0'
		ld			[de], a
		inc			de
		ld			a, c
		add			a, '0'
		ld			[de], a
		inc			de
		ld			hl, msg_text_gtail	; " GOLD!"
	cg_tail:
		ld			a, [hl]
		ld			[de], a
		inc			hl
		inc			de
		or			a, a
		jr			nz, cg_tail		; copies the terminator too
		ret
		endscope

; -----------------------------------------------------------------------------
;	Pick the shop window's line for the current state
;	(denial notice > selected item; the sword line follows
;	the current sword level, the herb line the HP cap).
;	Sets WK_MSG_TEXT only; callers redraw with msg_draw.
;	Every line carries its price and the buy key, because
;	the window holds exactly one line.
; -----------------------------------------------------------------------------
		scope		sc_shop_line
shop_line::
		ld			a, [WK_SHOP_DENY]
		or			a, a
		jr			nz, sl_deny
		ld			a, [WK_SHOP_ITEM]
		or			a, a
		jr			nz, sl_herb
		ld			a, [WK_SWORD_LV]
		or			a, a
		jr			z, sl_sw2
		cp			a, 1
		jr			z, sl_sw3
		cp			a, 2
		jr			z, sl_sw4
		ld			hl, shop_txt_swmax	; Lv4: nothing to sell
		jr			sl_set
	sl_sw2:
		ld			hl, shop_txt_sw2
		jr			sl_set
	sl_sw3:
		ld			hl, shop_txt_sw3
		jr			sl_set
	sl_sw4:
		ld			hl, shop_txt_sw4
		jr			sl_set
	sl_herb:
		ld			a, [WK_HPMAX]
		cp			a, HPMAX_LIMIT
		jr			nc, sl_herbmax		; HP already at the cap
		ld			hl, shop_txt_herb
		jr			sl_set
	sl_herbmax:
		ld			hl, shop_txt_herbmax
		jr			sl_set
	sl_deny:
		ld			hl, shop_txt_deny
	sl_set:
		ld			[WK_MSG_TEXT], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Refresh the open shop window with the current line
;	(msg_draw repaints the box and the text in place; the
;	background restore on close is unaffected).
; -----------------------------------------------------------------------------
		scope		sc_shop_redraw
shop_redraw::
		call		shop_line
		jp			msg_draw
		endscope

; -----------------------------------------------------------------------------
;	Buy the selected shop item (M9). Sword: next level at
;	sword_price_table[current level], then the blade tint
;	is reapplied. Herb: HERB_PRICE for +HERB_HP_UP max HP
;	(and the same amount of current HP), capped by
;	HPMAX_LIMIT. A capped item only refuses (SE_DENIED);
;	a short purse raises the denial line instead. A bought
;	item plays the coin jingle (SE_KILL) and the window
;	stays open on the refreshed line.
; -----------------------------------------------------------------------------
		scope		sc_shop_buy
shop_buy::
		ld			a, [WK_SHOP_ITEM]
		or			a, a
		jr			nz, sb_herb
		; --- sword upgrade ---
		ld			a, [WK_SWORD_LV]
		cp			a, SWORD_LV_MAX
		jr			nc, sb_refuse		; already Lv4: sound only
		ld			e, a
		ld			d, 0
		ld			hl, sword_price_table
		add			hl, de
		add			hl, de			; entries are words
		ld			e, [hl]
		inc			hl
		ld			d, [hl]			; DE = the price
		ld			hl, [WK_GOLD]
		or			a, a
		sbc			hl, de
		jr			c, sb_nogold
		ld			[WK_GOLD], hl
		ld			a, [WK_SWORD_LV]
		inc			a
		ld			[WK_SWORD_LV], a
		call		apply_sword_tint
		jr			sb_bought
	sb_herb:
		ld			a, [WK_HPMAX]
		cp			a, HPMAX_LIMIT
		jr			nc, sb_refuse		; HP already at the cap
		ld			hl, [WK_GOLD]
		ld			de, HERB_PRICE
		or			a, a
		sbc			hl, de
		jr			c, sb_nogold
		ld			[WK_GOLD], hl
		ld			a, [WK_HPMAX]
		add			a, HERB_HP_UP
		ld			[WK_HPMAX], a
		ld			a, [WK_HP]		; the new capacity comes filled
		add			a, HERB_HP_UP
		ld			[WK_HP], a
	sb_bought:
		ld			a, SE_KILL		; the coin jingle
		call		se_start
		jp			shop_redraw
	sb_nogold:
		ld			a, 1
		ld			[WK_SHOP_DENY], a
		ld			a, SE_DENIED
		call		se_start
		jp			shop_redraw
	sb_refuse:
		ld			a, SE_DENIED
		call		se_start
		ret
		endscope

; -----------------------------------------------------------------------------
;	Message-open frame handler. The window mode (WK_MSG_MODE)
;	selects the key set:
;	  mode 0 (inn, M5): a fresh press of UP, SPACE or X closes
;	    the window.
;	  mode 1 (game over, M6): SPACE revives the player in town
;	    (respawn_town), X returns to the title screen (the run
;	    is abandoned; progress reverts to the last save). UP
;	    does nothing here.
;	  mode 2 (weapon shop, M9): LEFT / RIGHT switch the item
;	    on display, SPACE buys it (or first clears the
;	    "NOT ENOUGH GOLD." line), X closes the window. A
;	    purchase keeps the window open on the refreshed line.
;	Closing redraws the background chunks the window covered
;	(msg_restore) in all modes.
; -----------------------------------------------------------------------------
		scope		sc_update_msg_input
update_msg_input::
		call		read_keys
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b			; A = newly pressed row-8 bits
		ld			[WK_T1], a		; (consumed before any draw call)
		ld			a, [WK_KEYS5_PREV]
		ld			b, a
		ld			a, [WK_KEYS5]
		cpl
		and			a, b			; A = newly pressed row-5 bits
		ld			[WK_T1 + 1], a
		ld			a, [WK_MSG_MODE]
		cp			a, 2
		jr			z, umi_shop		; M9: weapon shop window
		or			a, a
		jr			nz, umi_death
		; inn window: UP / SPACE / X close it (M5 behaviour)
		ld			a, [WK_T1]
		bit			6, a			; UP
		jr			nz, umi_close
		bit			0, a			; SPACE
		jr			nz, umi_close
		ld			a, [WK_T1 + 1]
		bit			5, a			; X
		ret			z
	umi_close:
		; VER 1.6: a chained message (the challenger's
		; lines) shows its next line instead of closing.
		ld			hl, [WK_MSG_CHAIN]
		ld			a, h
		or			a, l
		jr			z, umi_close_shut
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_MSG_CHAIN], hl
		ld			a, d
		or			a, e
		jr			z, umi_close_shut	; the chain's 0 word: close
		ex			de, hl
		ld			[WK_MSG_TEXT], hl
		call		msg_draw
		ld			a, SE_TALK
		call		se_start
		ret
	umi_close_shut:
		call		umi_shut
		ret
	umi_death:
		ld			a, [WK_T1]
		bit			0, a			; SPACE: revive in town
		jr			nz, umi_revive
		ld			a, [WK_T1 + 1]
		bit			5, a			; X: back to the title
		ret			z
		call		umi_shut
		jp			goto_title
	umi_revive:
		call		umi_shut
		jp			respawn_town
	umi_shop:
		; M9 shop window: X closes (shared with the inn path)
		ld			a, [WK_T1 + 1]
		bit			5, a			; X (row 5)
		jr			z, umi_shop_nox
		jp			umi_close
	umi_shop_nox:
		; LEFT / RIGHT switch the item on display
		ld			a, [WK_T1]
		bit			4, a			; LEFT
		jr			nz, umi_shop_sw
		bit			7, a			; RIGHT
		jr			nz, umi_shop_sw
		; SPACE buys (or first clears the denial line)
		bit			0, a			; SPACE
		ret			z
		ld			a, [WK_SHOP_DENY]
		or			a, a
		jr			z, umi_shop_buy
		xor			a, a
		ld			[WK_SHOP_DENY], a
		jp			shop_redraw
	umi_shop_buy:
		jp			shop_buy
	umi_shop_sw:
		ld			a, [WK_SHOP_ITEM]
		xor			a, 1			; two items: toggle
		ld			[WK_SHOP_ITEM], a
		xor			a, a
		ld			[WK_SHOP_DENY], a
		ld			a, SE_TALK
		call		se_start
		jp			shop_redraw
		endscope

; -----------------------------------------------------------------------------
;	Close the message window (shared tail): clear the flag,
;	restore the background it covered, play the blip.
; -----------------------------------------------------------------------------
		scope		sc_umi_shut
umi_shut::
		xor			a, a
		ld			[WK_MSG], a
		ld			hl, 0			; VER 1.6: no chain survives a close
		ld			[WK_MSG_CHAIN], hl
		call		msg_restore
		ld			a, SE_TALK
		call		se_start
		ret
		endscope

; -----------------------------------------------------------------------------
;	Ring position of the window's left edge. SCREEN 8 is one
;	byte per dot, so no byte alignment is needed any more.
;	out) DE = camera mod 512
; -----------------------------------------------------------------------------
		scope		sc_msg_ring_start
msg_ring_start::
		ld			hl, [WK_CAMX]
		ld			e, l
		ld			a, h
		and			a, 0x01
		ld			d, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	VRAM address of a byte in the scroll ring (SCREEN 8:
;	address = page * 0x10000 + Y * 256 + dot-in-page).
;	in)  HL = ring dot position (0-511), A = Y (0-211)
;	out) HL = address bits 15-0, D = page (bits 17-16 for
;	     vram_write_addr)
; -----------------------------------------------------------------------------
		scope		sc_msg_row_addr
msg_row_addr::
		ld			e, a			; E = Y
		ld			a, h
		and			a, 0x01
		ld			d, a			; D = page (0/1)
		ld			a, l			; A = dot inside the page
		ld			h, e			; HL = Y * 256 + dot
		ld			l, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Write a byte run into the scroll ring (SCREEN 8: one byte
;	per dot, so bytes and dots coincide).
;	in)  HL = source, B = byte count (1-255), DE = ring dot
;	     position of the first byte (0-511), A = Y.
;	The run is split at the 256-dot page boundary (the VRAM
;	address is not linear across the two ring pages).
; -----------------------------------------------------------------------------
		scope		sc_msg_write_run
msg_write_run::
		ld			[WK_MSG_Y], a
		ld			[WK_MSG_SRC], hl
		ld			a, b
		ld			[WK_MSG_CNT], a
		ld			[WK_MSG_RING], de
	mwr_seg:
		; bytes left in this page from the ring position:
		; 256 - (position mod 256); position mod 256 = L, and
		; when L = 0 the whole page (256) remains, which the
		; 8-bit arithmetic below expresses as 0 = "no split
		; needed" because the count can never exceed 255.
		ld			hl, [WK_MSG_RING]
		ld			a, l
		neg							; A = (256 - L) mod 256
		ld			b, a
		ld			a, [WK_MSG_CNT]
		cp			a, b
		jr			c, mwr_len		; count < to-end: segment = count
		ld			a, b			; segment = to-end (or count if B=0)
		or			a, a
		jr			nz, mwr_len
		ld			a, [WK_MSG_CNT]
	mwr_len:
		ld			[WK_MSG_SEG], a
		ld			hl, [WK_MSG_RING]
		ld			a, [WK_MSG_Y]
		call		msg_row_addr	; HL = low address, D = page
		ld			a, d
		call		vram_write_addr
		ld			hl, [WK_MSG_SRC]
		ld			a, [WK_MSG_SEG]
		ld			b, a
		ld			c, IO_VDP_PORT0
		otir
		ld			[WK_MSG_SRC], hl
		; ring position += segment (mod 512)
		ld			a, [WK_MSG_SEG]
		ld			l, a
		ld			h, 0
		ld			de, [WK_MSG_RING]
		add			hl, de
		ld			a, h
		and			a, 0x01
		ld			h, a
		ld			[WK_MSG_RING], hl
		; remaining bytes
		ld			a, [WK_MSG_CNT]
		ld			b, a
		ld			a, [WK_MSG_SEG]
		ld			c, a
		ld			a, b
		sub			a, c
		ret			z
		ld			[WK_MSG_CNT], a
		jr			mwr_seg
		endscope

; -----------------------------------------------------------------------------
;	Fill one message-window row with a constant byte (a
;	palette index in SCREEN 8).
;	in)  A = Y, C = fill byte. The row covers exactly the
;	window width [camera, camera + 256): one byte per dot,
;	so 256 bytes, split at the page boundary by
;	msg_write_run (255 + 1 at worst alignment).
; -----------------------------------------------------------------------------
		scope		sc_msg_fill_row
msg_fill_row::
		ld			[WK_MSG_Y], a
		ld			hl, WK_MSGBUF
		ld			b, 0			; 256 bytes
	mfr_fill:
		ld			[hl], c
		inc			hl
		djnz		mfr_fill
		call		msg_ring_start	; DE = ring start
		ld			b, 255			; first write: 255 bytes
		ld			hl, WK_MSGBUF
		ld			a, [WK_MSG_Y]
		call		msg_write_run
		; second write: the last byte, at ring start + 255
		ld			hl, [WK_CAMX]
		ld			de, 255
		add			hl, de
		ld			a, h
		and			a, 0x01
		ld			h, a
		ex			de, hl			; DE = ring position of byte 255
		ld			hl, WK_MSGBUF + 255
		ld			b, 1
		ld			a, [WK_MSG_Y]
		jp			msg_write_run
		endscope

; -----------------------------------------------------------------------------
;	Build one text row into WK_MSGBUF (232 bytes = 29 chars).
;	in)  D = glyph row (0-7). The buffer covers the ring dots
;	TB..TB+231, where TB is the ring position of the first
;	text dot; glyph dots are palette 114 (text white) on
;	palette 112 (the window body), one byte per dot.
; -----------------------------------------------------------------------------
		scope		sc_msg_build_text_row
msg_build_text_row::
		ld			a, d
		ld			[WK_MSG_ROW], a
		ld			hl, WK_MSGBUF
		ld			b, 232
		ld			a, 112			; window body index
	mb_fill:
		ld			[hl], a
		inc			hl
		djnz		mb_fill
		ld			hl, [WK_MSG_TEXT]	; M6: text chosen by the opener
		ld			[WK_MSG_TPTR], hl
		xor			a, a
		ld			[WK_MSG_CI], a
		ld			[WK_MSG_POS], a	; dot position = char * 8 + dot
	mb_char:
		ld			hl, [WK_MSG_TPTR]
		ld			a, [hl]
		inc			hl
		ld			[WK_MSG_TPTR], hl
		or			a, a
		ret			z				; end of the string
		sub			a, 0x20			; glyph index
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl			; * 8 (bytes per glyph)
		ld			de, msg_font
		add			hl, de
		ld			a, [WK_MSG_ROW]
		ld			e, a
		ld			d, 0
		add			hl, de			; HL = the glyph row byte
		ld			a, [hl]
		ld			[WK_MSG_GLYPH], a
		ld			a, [WK_MSG_GLYPH]
		ld			c, a			; C = glyph bits, consumed from bit7
		ld			b, 8
	mb_dot:
		rl			c				; next dot into carry
		jr			nc, mb_next
		ld			a, [WK_MSG_POS]
		ld			e, a
		ld			d, 0
		ld			hl, WK_MSGBUF
		add			hl, de
		ld			a, 114			; text index
		ld			[hl], a
	mb_next:
		ld			a, [WK_MSG_POS]
		inc			a
		ld			[WK_MSG_POS], a
		djnz		mb_dot
		ld			a, [WK_MSG_CI]
		inc			a
		ld			[WK_MSG_CI], a
		jp			mb_char
		endscope

; -----------------------------------------------------------------------------
;	Draw the inn message window (M5): a black box with a white
;	border at the bottom of the screen, holding the fixed
;	one-line text. The pixels are written by the CPU directly
;	into the scroll ring (the window covers the visible window
;	[camera, camera + 256) at lines MSG_BOX_Y..+MSG_BOX_H-1);
;	msg_restore undoes it by redrawing the covered chunks.
; -----------------------------------------------------------------------------
		scope		sc_msg_draw
msg_draw::
		; window body: palette 112 on all rows
		ld			b, MSG_BOX_H
		ld			d, MSG_BOX_Y
	md_rows:
		push		bc
		push		de
		ld			a, d
		ld			c, 112
		call		msg_fill_row
		pop			de
		pop			bc
		inc			d
		djnz		md_rows
		; top and bottom border rows: palette 113
		ld			a, MSG_BOX_Y
		ld			c, 113
		call		msg_fill_row
		ld			a, MSG_BOX_Y + MSG_BOX_H - 1
		ld			c, 113
		call		msg_fill_row
		; side borders: in SCREEN 8 a border dot is a byte of
		; its own (palette 113), exactly on the window's first
		; and last dot -- no parity cases.
		ld			a, 113
		ld			[WK_MSG_EBYTE], a
		ld			a, MSG_BOX_Y + 1
		ld			[WK_MSG_ROW], a
		ld			b, MSG_BOX_H - 2
	md_edge_loop:
		push		bc
		; left edge byte
		call		msg_ring_start	; DE = ring start
		ld			hl, WK_MSG_EBYTE
		ld			b, 1
		ld			a, [WK_MSG_ROW]
		call		msg_write_run
		; right edge byte: ring position camera + 255
		ld			hl, [WK_CAMX]
		ld			de, 255
		add			hl, de
		ld			a, h
		and			a, 0x01
		ld			h, a
		ex			de, hl			; DE = last dot ring position
		ld			hl, WK_MSG_EBYTE
		ld			b, 1
		ld			a, [WK_MSG_ROW]
		call		msg_write_run
		ld			a, [WK_MSG_ROW]
		inc			a
		ld			[WK_MSG_ROW], a
		pop			bc
		djnz		md_edge_loop
		; text: 8 glyph rows
		xor			a, a
		ld			[WK_MSG_TROW], a
		ld			b, 8
	md_text_loop:
		push		bc
		ld			a, [WK_MSG_TROW]
		ld			d, a
		call		msg_build_text_row
		ld			hl, [WK_CAMX]
		ld			de, MSG_TXT_X
		add			hl, de
		ld			a, h
		and			a, 0x01
		ld			d, a
		ld			e, l			; DE = text ring start (exact dot)
		ld			hl, WK_MSGBUF
		ld			b, 232
		ld			a, [WK_MSG_TROW]
		add			a, MSG_TXT_Y
		call		msg_write_run
		ld			a, [WK_MSG_TROW]
		inc			a
		ld			[WK_MSG_TROW], a
		pop			bc
		djnz		md_text_loop
		ret
		endscope

; -----------------------------------------------------------------------------
;	Restore the background under the message window (M5) by
;	redrawing every 64-dot world chunk the window covered
;	(including the chunks of the two spill dots at the sides).
; -----------------------------------------------------------------------------
		scope		sc_msg_restore
msg_restore::
		; first chunk start = ((camera - 1) >> 6) << 6, camera 0 safe
		ld			hl, [WK_CAMX]
		ld			a, h
		or			a, l
		jr			z, mr_first_ok
		dec			hl
	mr_first_ok:
		ld			a, l
		and			a, 0xC0
		ld			l, a
		ld			[WK_MSG_RING], hl	; chunk cursor (scratch reuse)
		; last chunk start = min(((camera + 256) >> 6) << 6,
		; WK_WORLD_W - 64) (M7: was the fixed 1216 of the old
		; 1280-dot world)
		ld			hl, [WK_CAMX]
		ld			de, 256
		add			hl, de
		ld			a, l
		and			a, 0xC0
		ld			l, a
		ld			[WK_MSG_LAST], hl
		ld			hl, [WK_WORLD_W]
		ld			de, -64
		add			hl, de			; HL = last possible chunk start
		ld			de, [WK_MSG_LAST]
		or			a, a
		sbc			hl, de
		jr			nc, mr_loop		; limit >= computed: keep computed
		ld			hl, [WK_WORLD_W]
		ld			de, -64
		add			hl, de
		ld			[WK_MSG_LAST], hl
	mr_loop:
		ld			hl, [WK_MSG_RING]
		push		hl
		call		draw_chunk
		pop			hl
		ld			de, [WK_MSG_LAST]
		or			a, a
		sbc			hl, de
		ret			nc				; the last chunk was drawn
		ld			hl, [WK_MSG_RING]
		ld			de, 64
		add			hl, de
		ld			[WK_MSG_RING], hl
		jr			mr_loop
		endscope

; -----------------------------------------------------------------------------
;	PSG register write (M5). in) A = register, C = value.
; -----------------------------------------------------------------------------
		scope		sc_psg_write
psg_write::
		out			[PSG_ADR], a
		ld			a, c
		out			[PSG_WR], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	OPLL (YM2413) register write (M5). in) A = register, C = value.
;	The chip needs a recovery wait after each write (12 cycles
;	after the address write, 56+ after the data write); the waits
;	below are conservative.
; -----------------------------------------------------------------------------
		scope		sc_opll_write
opll_write::
		out			[OPLL_ADR], a
		nop
		ld			a, c
		out			[OPLL_WR], a
		push		bc
		ld			b, 8
	ow_wait:
		djnz		ow_wait
		pop			bc
		ret
		endscope

; -----------------------------------------------------------------------------
;	Sound initialisation (M5): PSG silent with tone A enabled,
;	OPLL in melodic mode with all channels keyed off, then the
;	town theme is loaded.
; -----------------------------------------------------------------------------
		scope		sc_init_sound
init_sound::
		ld			c, 0
		ld			a, 8
		call		psg_write		; volume A = 0
		ld			c, 0
		ld			a, 9
		call		psg_write		; volume B = 0
		ld			c, 0
		ld			a, 10
		call		psg_write		; volume C = 0
		ld			c, 0xBE
		ld			a, 7
		call		psg_write		; mixer: tone A only (bits 7-6 match
								; the BIOS joystick port setup, as in
								; the value GTTRIG leaves behind)
		xor			a, a
		ld			[WK_SE_ID], a
		ld			c, 0
		ld			a, 0x0E
		call		opll_write		; rhythm off: melodic mode
		ld			b, 9
		xor			a, a
		ld			[WK_SND_CH], a
	is_off:
		push		bc
		ld			a, [WK_SND_CH]
		add			a, 0x20
		ld			c, 0
		call		opll_write		; key off, F-hi = 0
		ld			a, [WK_SND_CH]
		inc			a
		ld			[WK_SND_CH], a
		pop			bc
		djnz		is_off
		ld			a, 0xFF
		ld			[WK_BGM_PEND], a
		xor			a, a
		call		bgm_load		; town theme
		ret
		endscope

; -----------------------------------------------------------------------------
;	Start a sound effect (M5). in) A = effect id (SE_*).
;	The new effect restarts the PSG sequencer even if another
;	effect is playing (last trigger wins; effects are short).
;	Clobbers A, BC, DE, HL.
; -----------------------------------------------------------------------------
		scope		sc_se_start
se_start::
		ld			[WK_SE_ID], a
		dec			a
		add			a, a
		ld			e, a
		ld			d, 0
		ld			hl, SE_TABLE
		add			hl, de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		ex			de, hl			; HL = effect data
		ld			c, [hl]			; header: mixer value
		inc			hl
		ld			a, c
		ld			[WK_SE_MIX], a	; se_update rewrites it every frame
		ld			a, 7
		call		psg_write
		ld			c, [hl]			; header: noise period
		inc			hl
		ld			a, c
		cp			a, 0xFF
		jr			z, ss_no_noise	; 0xFF: leave the noise period alone
		ld			a, 6
		call		psg_write
	ss_no_noise:
		ld			[WK_SE_PTR], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Advance the sound effect sequencer by one frame (M5).
;	Each frame entry sets the channel A tone period and the
;	A / B volumes; a 0xFF period-low byte ends the effect and
;	silences both channels.
; -----------------------------------------------------------------------------
		scope		sc_se_update
se_update::
		ld			a, [WK_SE_ID]
		or			a, a
		ret			z
		; rewrite the mixer every frame: BIOS GTTRIG (called
		; from update_player) also writes R7 for its joystick
		; port setup, and would otherwise silence the noise
		; channel for most of each frame.
		ld			a, [WK_SE_MIX]
		ld			c, a
		ld			a, 7
		call		psg_write
		ld			hl, [WK_SE_PTR]
		ld			a, [hl]
		cp			a, 0xFF
		jr			z, se_end
		ld			c, a
		ld			a, 0
		call		psg_write		; R0 = period low
		inc			hl
		ld			c, [hl]
		ld			a, 1
		call		psg_write		; R1 = period high
		inc			hl
		ld			c, [hl]
		ld			a, 8
		call		psg_write		; R8 = volume A
		inc			hl
		ld			c, [hl]
		ld			a, 9
		call		psg_write		; R9 = volume B (noise)
		inc			hl
		ld			[WK_SE_PTR], hl
		ret
	se_end:
		xor			a, a
		ld			[WK_SE_ID], a
		ld			c, a
		ld			a, 8
		call		psg_write
		ld			c, 0
		ld			a, 9
		call		psg_write
		ret
		endscope

; -----------------------------------------------------------------------------
;	Load a BGM song (M5). in) A = song id (0 = town, 1 = field).
;	Sets the tempo, the loop length, the three channel
;	instruments, keys all channels off and rewinds the steps.
; -----------------------------------------------------------------------------
		scope		sc_bgm_load
bgm_load::
		ld			[WK_BGM_SONG], a
		add			a, a
		ld			e, a
		ld			d, 0
		ld			hl, song_table
		add			hl, de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		ex			de, hl			; HL = song header
		ld			a, [hl]
		inc			hl
		ld			[WK_BGM_TEMPO], a
		ld			a, [hl]
		inc			hl
		ld			[WK_BGM_LEN], a
		; instruments: header bytes are the final R#0x30+ch values
		ld			b, 3
		xor			a, a
		ld			[WK_SND_CH], a
	bl_ins:
		push		bc
		ld			c, [hl]
		inc			hl
		push		hl
		ld			a, [WK_SND_CH]
		add			a, 0x30
		call		opll_write
		ld			a, [WK_SND_CH]
		inc			a
		ld			[WK_SND_CH], a
		pop			hl
		pop			bc
		djnz		bl_ins
		; channel data pointers
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_BGM_PTRM], de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_BGM_PTRB], de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		ld			[WK_BGM_PTRP], de
		; key off all three channels, clear the note shadows
		ld			b, 3
		xor			a, a
		ld			[WK_SND_CH], a
	bl_off:
		push		bc
		ld			a, [WK_SND_CH]
		add			a, 0x20
		ld			c, 0
		call		opll_write
		ld			hl, WK_BGM_HI
		ld			a, [WK_SND_CH]
		ld			e, a
		ld			d, 0
		add			hl, de
		ld			[hl], 0
		ld			a, [WK_SND_CH]
		inc			a
		ld			[WK_SND_CH], a
		pop			bc
		djnz		bl_off
		xor			a, a
		ld			[WK_BGM_STEP], a
		ld			[WK_BGM_DIV], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Apply one sequencer step of one BGM channel (M5).
;	in)  WK_SND_CH = channel (0-2), HL = channel data pointer
;	out) HL = data pointer + 1
;	Data byte: 0 = key off, 0xFF = hold, else a note (index + 1
;	into note_table).
; -----------------------------------------------------------------------------
		scope		sc_bgm_chan
bgm_chan::
		ld			a, [hl]
		inc			hl
		cp			a, 0xFF
		ret			z				; hold: nothing to do
		or			a, a
		jr			z, bc_off
		; note on
		push		hl				; save the data pointer
		dec			a				; note table index
		ld			l, a
		ld			h, 0
		add			hl, hl
		ld			de, note_table
		add			hl, de
		ld			e, [hl]			; E = F-number low
		inc			hl
		ld			d, [hl]			; D = F high | block << 1
		; shadow[ch] = D (used by the key-off path)
		push		de
		ld			hl, WK_BGM_HI
		ld			a, [WK_SND_CH]
		ld			e, a
		ld			d, 0
		add			hl, de
		pop			de				; D = table high byte again
		ld			[hl], d
		ld			a, [WK_SND_CH]
		add			a, 0x10
		ld			c, e
		call		opll_write		; R#0x10+ch = F low
		ld			a, [WK_SND_CH]
		add			a, 0x20
		ld			c, d
		set			4, c			; key on
		call		opll_write		; R#0x20+ch = key | block | F high
		pop			hl				; data pointer
		ret
	bc_off:
		push		hl
		ld			hl, WK_BGM_HI
		ld			a, [WK_SND_CH]
		ld			e, a
		ld			d, 0
		add			hl, de
		ld			c, [hl]			; shadow (key bit is clear)
		ld			a, [WK_SND_CH]
		add			a, 0x20
		call		opll_write		; key off, keeping block / F high
		pop			hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Advance the BGM sequencer (M5), called once per frame.
;	The current area selects the desired song (WK_BGM_DESIRED,
;	set by load_area; the title screen wants the town theme);
;	a change is only applied at the loop boundary, so the
;	music never restarts mid-phrase just because the player
;	crossed an area border (M7: was the town/field X test).
; -----------------------------------------------------------------------------
		scope		sc_bgm_update
bgm_update::
		ld			a, [WK_BGM_DESIRED]
		ld			b, a
		ld			a, [WK_BGM_SONG]
		cp			a, b
		jr			z, bu_div
		ld			a, b
		ld			[WK_BGM_PEND], a
	bu_div:
		ld			a, [WK_BGM_DIV]
		inc			a
		ld			[WK_BGM_DIV], a
		ld			b, a
		ld			a, [WK_BGM_TEMPO]
		cp			a, b			; tempo - counted
		jr			c, bu_step		; counted more (cannot happen)
		jr			z, bu_step		; counted == tempo: step
		ret							; not yet
	bu_step:
		xor			a, a
		ld			[WK_BGM_DIV], a
		xor			a, a
		ld			[WK_SND_CH], a
		ld			hl, [WK_BGM_PTRM]
		call		bgm_chan
		ld			[WK_BGM_PTRM], hl
		ld			a, 1
		ld			[WK_SND_CH], a
		ld			hl, [WK_BGM_PTRB]
		call		bgm_chan
		ld			[WK_BGM_PTRB], hl
		ld			a, 2
		ld			[WK_SND_CH], a
		ld			hl, [WK_BGM_PTRP]
		call		bgm_chan
		ld			[WK_BGM_PTRP], hl
		ld			a, [WK_BGM_STEP]
		inc			a
		ld			[WK_BGM_STEP], a
		ld			b, a
		ld			a, [WK_BGM_LEN]
		cp			a, b
		ret			nz				; the loop continues
		; loop boundary: switch songs if a change is pending,
		; otherwise rewind the current song
		ld			a, [WK_BGM_PEND]
		cp			a, 0xFF
		jr			z, bu_rewind
		push		af
		ld			a, 0xFF
		ld			[WK_BGM_PEND], a
		pop			af
		jp			bgm_load
	bu_rewind:
		ld			a, [WK_BGM_SONG]
		jp			bgm_load
		endscope

; -----------------------------------------------------------------------------
;	Per-frame sound update (M5): sound effects, then BGM.
; -----------------------------------------------------------------------------
		scope		sc_update_sound
update_sound::
		call		se_update
		call		bgm_update
		ret
		endscope

; =============================================================================
;	M6: cartridge SRAM, save record, title screen, game states
;
;	SRAM access discipline (SPEC2 section 5): the cartridge
;	SRAM (8KB) is mapped into the 0xA000-0xBFFF window by
;	writing SRAM_SEL (0x40 = the bit above the 512KB ROM
;	bank bits) to the ASCII8 bank register at 0x7800, and
;	unmapped by writing the normal bank 3 back. This window
;	was the only one verified read/write on both the user's
;	fork openMSX and official openMSX 22.0 (see PROGRESS,
;	M6 SRAM survey), and it matches the Simple Mega Flash
;	CPLD behaviour (SRAM lives in the bank-4 window only).
;	Safety: the whole game runs with interrupts disabled
;	(the VDP interrupt enable is off and DI is executed at
;	boot), so no interrupt handler can run while the window
;	is mapped; and no game code executes from page 2
;	(0x8000-0xBFFF), so mapping the SRAM there can never
;	pull the rug from under running code. Every access is
;	bracketed by sram_select / sram_release, restoring the
;	ROM bank before any other page-2 read.
; =============================================================================

; -----------------------------------------------------------------------------
;	Map the SRAM into the 0xA000 window / restore ROM bank 3.
; -----------------------------------------------------------------------------
		scope		sc_sram_select
sram_select::
		ld			a, SRAM_SEL
		ld			[0x7800], a
		ret
		endscope

		scope		sc_sram_release
sram_release::
		ld			a, SRAM_BANK3
		ld			[0x7800], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Boot probe: does the cartridge answer with writable SRAM?
;	Two patterns are written to a scratch byte near the end
;	of the save area and read back; the original byte is
;	restored afterwards, so the probe never disturbs a real
;	save. On a plain ASCII8 cartridge the reads return ROM
;	bytes and the probe fails (WK_SRAM_OK = 0).
; -----------------------------------------------------------------------------
		scope		sc_sram_probe
sram_probe::
		xor			a, a
		ld			[WK_SRAM_OK], a
		call		sram_select
		ld			a, [SRAM_SCRATCH]
		ld			[WK_T1], a		; keep the original byte
		ld			a, 0xA5
		ld			[SRAM_SCRATCH], a
		ld			a, [SRAM_SCRATCH]
		cp			a, 0xA5
		jr			nz, sp_done
		ld			a, 0x5A
		ld			[SRAM_SCRATCH], a
		ld			a, [SRAM_SCRATCH]
		cp			a, 0x5A
		jr			nz, sp_done
		ld			a, 1
		ld			[WK_SRAM_OK], a
	sp_done:
		ld			a, [WK_T1]
		ld			[SRAM_SCRATCH], a	; restore the original byte
		call		sram_release
		ret
		endscope

; -----------------------------------------------------------------------------
;	16-bit byte sum of 30 bytes. In) HL = base. Out) HL = sum.
;	Clobbers A, B, DE.
; -----------------------------------------------------------------------------
		scope		sc_save_sum
save_sum::
		ld			de, 0
		ld			b, 30
	ss_loop:
		ld			a, [hl]
		inc			hl
		add			a, e
		ld			e, a
		jr			nc, ss_nc
		inc			d
	ss_nc:
		djnz		ss_loop
		ex			de, hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Write the save record (SPEC2 section 5) to SRAM offset 0.
;	The record is built in WK_SAVBUF, checksummed, copied to
;	the SRAM window, then verified byte by byte against the
;	buffer. No-op when the boot probe found no SRAM.
; -----------------------------------------------------------------------------
		scope		sc_save_write
save_write::
		ld			a, [WK_SRAM_OK]
		or			a, a
		ret			z
		ld			hl, WK_SAVBUF
		ld			[hl], 0x41		; 'A'
		inc			hl
		ld			[hl], 0x53		; 'S'
		inc			hl
		ld			[hl], 0x56		; 'V'
		inc			hl
		ld			[hl], 0x31		; '1'
		inc			hl
		ld			[hl], SAVE_VER
		inc			hl
		ld			a, [WK_HP]
		ld			[hl], a
		inc			hl
		ld			a, [WK_HPMAX]
		ld			[hl], a
		inc			hl
		ld			a, [WK_SWORD_LV]
		ld			[hl], a
		inc			hl
		ld			a, [WK_GOLD]
		ld			[hl], a
		inc			hl
		ld			a, [WK_GOLD + 1]
		ld			[hl], a
		inc			hl
		ld			a, [WK_FLAGS]
		ld			[hl], a
		inc			hl
		ld			a, [WK_CLEAR]
		ld			[hl], a
		inc			hl
		; VER 1.4: +12 carries the chest opened bitmask
		; (SPEC2 13.3); the rest of the reserved field
		; stays zero-filled, and the checksum covers it
		ld			a, [WK_CHEST_OPEN]
		ld			[hl], a
		inc			hl
		; VER 1.6: +13 carries the story flags (WK_STORY:
		; the challenger event / the Bane Orb). The record
		; version stays 2: VER 1.5 records have +13 = 0,
		; which reads back as "not heard, no orb".
		ld			a, [WK_STORY]
		ld			[hl], a
		inc			hl
		ld			b, 16			; +14..+29 reserved, zero-filled
	sw_zero:
		ld			[hl], 0
		inc			hl
		djnz		sw_zero
		ld			hl, WK_SAVBUF
		call		save_sum
		ld			[WK_T1], hl		; the checksum
		ld			hl, WK_SAVBUF + 30
		ld			a, [WK_T1]
		ld			[hl], a
		inc			hl
		ld			a, [WK_T1 + 1]
		ld			[hl], a
		call		sram_select
		ld			hl, WK_SAVBUF
		ld			de, SRAM_BASE
		ld			bc, 32
		ldir
		; verify: compare all 32 bytes back
		ld			hl, WK_SAVBUF
		ld			de, SRAM_BASE
		ld			b, 32
	sw_vloop:
		ld			a, [de]
		cp			a, [hl]
		jr			nz, sw_done
		inc			hl
		inc			de
		djnz		sw_vloop
	sw_done:
		call		sram_release
		ret
		endscope

; -----------------------------------------------------------------------------
;	Validate the save record in SRAM. Out) carry set when a
;	usable save exists (WK_SAVE_OK = 1, WK_SAVE_CLEAR = the
;	record's clear flag, the record left in WK_SAVBUF).
;	Anything off -- no SRAM, wrong magic or version, a field
;	out of range, a checksum mismatch -- means "no save":
;	CONTINUE is not offered and the data is left untouched.
; -----------------------------------------------------------------------------
		scope		sc_save_validate
save_validate::
		xor			a, a			; (also clears carry)
		ld			[WK_SAVE_OK], a
		ld			[WK_SAVE_CLEAR], a
		ld			a, [WK_SRAM_OK]
		or			a, a
		ret			z
		call		sram_select
		ld			hl, SRAM_BASE
		ld			de, WK_SAVBUF
		ld			bc, 32
		ldir
		call		sram_release
		ld			hl, WK_SAVBUF
		ld			a, [hl]
		cp			a, 0x41			; 'A'
		jr			nz, sv_no
		inc			hl
		ld			a, [hl]
		cp			a, 0x53			; 'S'
		jr			nz, sv_no
		inc			hl
		ld			a, [hl]
		cp			a, 0x56			; 'V'
		jr			nz, sv_no
		inc			hl
		ld			a, [hl]
		cp			a, 0x31			; '1'
		jr			nz, sv_no
		inc			hl
		ld			a, [hl]
		cp			a, SAVE_VER
		jr			nz, sv_no
		; field ranges (SPEC2 section 5)
		ld			a, [WK_SAVBUF + 6]	; max HP: 16..99
		cp			a, 16
		jr			c, sv_no
		cp			a, 100
		jr			nc, sv_no
		ld			b, a
		ld			a, [WK_SAVBUF + 5]	; HP <= max HP
		cp			a, b
		jr			c, sv_hp_ok
		jr			z, sv_hp_ok
		jr			sv_no
	sv_hp_ok:
		ld			a, [WK_SAVBUF + 7]	; sword level 0..3
		cp			a, SWORD_LV_MAX + 1
		jr			nc, sv_no
		ld			hl, [WK_SAVBUF + 8]	; gold 0..9999
		ld			de, GOLD_MAX + 1
		or			a, a
		sbc			hl, de
		jr			nc, sv_no
		ld			a, [WK_SAVBUF + 11]	; clear flag 0/1
		cp			a, 2
		jr			nc, sv_no
		; checksum over +0..+29
		ld			hl, WK_SAVBUF
		call		save_sum
		ld			a, [WK_SAVBUF + 30]
		cp			a, l
		jr			nz, sv_no
		ld			a, [WK_SAVBUF + 31]
		cp			a, h
		jr			nz, sv_no
		; valid
		ld			a, [WK_SAVBUF + 11]
		ld			[WK_SAVE_CLEAR], a
		ld			a, 1
		ld			[WK_SAVE_OK], a
		scf
		ret
	sv_no:
		xor			a, a			; carry clear: no save
		ret
		endscope

; -----------------------------------------------------------------------------
;	Revive in town (the M4 death behaviour, now behind the
;	game-over window's SPACE choice): full HP, back at the
;	town entrance, brief invincibility, and the scroll ring
;	forced to rebuild around the town window.
; -----------------------------------------------------------------------------
		scope		sc_respawn_town
respawn_town::
		call		boss_reset		; M8: a lost boss fight can be retried
		xor			a, a			; M7: revival is always in the town
		call		load_area
		ld			a, [WK_HPMAX]
		ld			[WK_HP], a
		ld			hl, 32
		ld			[WK_PLAYER_X], hl
		ld			a, GROUND_Y
		ld			[WK_PLAYER_Y], a
		xor			a, a
		ld			[WK_PLAYER_VY], a
		ld			[WK_FACING], a
		ld			[WK_ATK_T], a
		ld			a, 1
		ld			[WK_ON_GROUND], a
		ld			a, INV_FRAMES
		ld			[WK_INV_T], a
		ld			a, 1
		ld			[WK_INHIBIT], a	; M6: the revive SPACE must not jump
		ld			hl, 0
		ld			[WK_RING_FROM], hl
		ld			[WK_RING_TO], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Reset the camera and the 512-dot scroll ring around the
;	player's current position in the current area (M7,
;	generalised from the M6 reset_ring): CAMX is the clamped
;	follow position, and the ring is filled with the 512 dots
;	ending at the area edge when the window is near it (or
;	with the whole area when it is narrower than the ring).
; -----------------------------------------------------------------------------

; -----------------------------------------------------------------------------
; VER 1.5.2: build this area's animated-column list
; (WK_ANIM_COLS / WK_ANIM_NCOLS) for the distributed tile
; animator, and the animated-base-tile flag table
; WK_ANIM_BASE (built once, on first use). Called from
; reset_ring_current while the transition is blanked, so
; the one-off map scan costs nothing visible. A column
; enters the list when any of its cells holds an animated
; base tile (the fast/slow table bases); the sweep then
; only ever fetches listed columns.
		scope		sc_reset_ring_current
reset_ring_current::
		; CAMX = clamp(playerX - 128, 0, WK_CAM_MAX)
		ld			hl, [WK_PLAYER_X]
		ld			de, 128
		or			a, a
		sbc			hl, de
		jr			nc, rrc_pos
		ld			hl, 0
		jr			rrc_cam
	rrc_pos:
		push		hl
		ld			de, [WK_CAM_MAX]
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, rrc_cam
		jr			z, rrc_cam
		ld			hl, [WK_CAM_MAX]
	rrc_cam:
		ld			[WK_CAMX], hl
		; FROM = CAMX & ~63, at most WORLD_W - 512 (0 if the
		; area is narrower than the ring)
		ld			a, l
		and			a, 0xC0
		ld			l, a
		ld			[WK_RING_FROM], hl
		ld			hl, [WK_WORLD_W]
		ld			de, -512
		add			hl, de
		jr			c, rrc_lim		; W >= 512: HL = W - 512
		ld			hl, 0			; W < 512: FROM = 0
		ld			[WK_RING_FROM], hl
		jr			rrc_to
	rrc_lim:
		ld			de, [WK_RING_FROM]
		or			a, a
		sbc			hl, de			; limit - FROM
		jr			nc, rrc_to		; FROM <= limit: fine
		ld			hl, [WK_WORLD_W]
		ld			de, -512
		add			hl, de
		ld			[WK_RING_FROM], hl
	rrc_to:
		; TO = min(FROM + 512, WORLD_W)
		ld			hl, [WK_RING_FROM]
		ld			de, 512
		add			hl, de
		ld			de, [WK_WORLD_W]
		or			a, a
		sbc			hl, de
		jr			c, rrc_to_calc
		jr			z, rrc_to_calc
		ld			hl, [WK_WORLD_W]
		jr			rrc_to_set
	rrc_to_calc:
		ld			hl, [WK_RING_FROM]
		ld			de, 512
		add			hl, de
	rrc_to_set:
		ld			[WK_RING_TO], hl
		; draw the chunks FROM .. TO-64
		ld			hl, [WK_RING_FROM]
		ld			[WK_T1], hl		; chunk cursor
	rrc_loop:
		ld			hl, [WK_T1]
		ld			de, [WK_RING_TO]
		or			a, a
		sbc			hl, de
		jr			nc, rrc_done	; cursor reached TO
		ld			hl, [WK_T1]
		push		hl
		call		draw_chunk
		pop			hl
		ld			de, 64
		add			hl, de
		ld			[WK_T1], hl
		jr			rrc_loop
	rrc_done:
		; VER 1.5.2: the ring was rebuilt synchronously;
		; the distributed painter starts from no column
		; in flight.
		ld			a, 0xFF
		ld			[WK_PNT_RC], a
		ld			[WK_PNT_LC], a
		; VER 1.5.1: the rebuild is complete; show the new
		; area (a no-op write when the display was not
		; blanked, e.g. at game start / respawn).
		jp			unblank_display
		endscope

; -----------------------------------------------------------------------------
;	Leave the title screen and start a run.
;	In) A = 0: NEW GAME (all state initialised).
;	    A = 1: CONTINUE (fields restored from the validated
;	           save; falls back to NEW GAME if the record no
;	           longer validates). Both start at the town
;	           entrance with the enemies reset (SPEC2 5.3).
; -----------------------------------------------------------------------------
		scope		sc_start_game
start_game::
		or			a, a
		jr			nz, sg_cont
	sg_new:
		ld			a, HP_MAX
		ld			[WK_HPMAX], a
		ld			[WK_HP], a
		ld			hl, 0
		ld			[WK_GOLD], hl
		xor			a, a
		ld			[WK_SWORD_LV], a
		ld			[WK_FLAGS], a
		ld			[WK_CLEAR], a
		ld			[WK_CHEST_OPEN], a	; VER 1.4: all chests shut
		ld			[WK_STORY], a	; VER 1.6: no story flags yet
		jr			sg_common
	sg_cont:
		call		save_validate
		jr			nc, sg_new		; record went bad: start new
		ld			a, [WK_SAVBUF + 5]
		ld			[WK_HP], a
		ld			a, [WK_SAVBUF + 6]
		ld			[WK_HPMAX], a
		ld			a, [WK_SAVBUF + 7]
		ld			[WK_SWORD_LV], a
		ld			hl, [WK_SAVBUF + 8]
		ld			[WK_GOLD], hl
		ld			a, [WK_SAVBUF + 10]
		ld			[WK_FLAGS], a
		ld			a, [WK_SAVBUF + 11]
		ld			[WK_CLEAR], a
		ld			a, [WK_SAVBUF + 12]
		ld			[WK_CHEST_OPEN], a	; VER 1.4: chest flags restored
		ld			a, [WK_SAVBUF + 13]
		ld			[WK_STORY], a	; VER 1.6: story flags restored
	sg_common:
		; VER 1.6: a picture screen (title) leaves its own
		; palette behind and R#25 unmasked -- restore the
		; game's palette and the in-game R#25 (SP2 + MSK).
		ld			hl, pal_data
		call		upload_palette
		ld			a, 0x03
		ld			b, 25
		call		vdp_wreg
		ld			hl, 0
		ld			[WK_MSG_CHAIN], hl	; no stale message chain
		ld			a, 0xFF		; VER 1.5.1: animator sweep idle
		ld			[WK_ANIM_COL], a
		; VER 1.4: seed the flappy RNG from the frame
		; counter -- the title wait is player timing, so
		; every power-on plays a different pattern
		ld			a, [WK_FRAME]
		ld			l, a
		rlca
		rlca
		xor			a, 0x5A
		ld			h, a
		ld			a, h
		or			a, l
		jr			nz, sg_seed_ok
		ld			hl, 0xACE1
	sg_seed_ok:
		ld			[WK_RNG], hl
		call		apply_sword_tint	; M9: blade colour of the run's level
		xor			a, a			; M7: a run always starts in the town
		call		load_area
		ld			hl, 32
		ld			[WK_PLAYER_X], hl
		ld			a, GROUND_Y
		ld			[WK_PLAYER_Y], a
		xor			a, a
		ld			[WK_PLAYER_VY], a
		ld			[WK_FACING], a
		ld			[WK_ATK_T], a
		ld			[WK_INV_T], a
		ld			[WK_MSG], a
		ld			[WK_MSG_MODE], a
		ld			a, 1
		ld			[WK_ON_GROUND], a
		ld			[WK_INHIBIT], a	; M6: the confirm key must not leak in
		xor			a, a			; M7: no stale exit request
		ld			[WK_EXIT], a
		ld			[WK_WARP], a	; VER 1.4: nor a stale warp
		ld			[WK_KB_T], a	; VER 1.5: no stale knockback,
		ld			[WK_WARP_ANIM], a	; warp animation or anim phase
		ld			hl, WK_ANIM_TGT
		ld			de, WK_ANIM_TGT + 1
		ld			bc, 255
		ld			[hl], a
		ldir
		dec			a			; 0xFF: force a first-frame rebuild
		ld			[WK_ANIM_PH], a
		call		boss_reset		; M8: no boss state survives a run start
		call		reset_ring_current	; M7: rebuild the town ring now
		ld			a, 1
		ld			[WK_STATE], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Enter the title screen: game state off, camera home, the
;	save re-validated (CONTINUE / CLEARED! reflect the
;	current SRAM), and the title picture drawn.
; -----------------------------------------------------------------------------
		scope		sc_goto_title
goto_title::
		xor			a, a
		ld			[WK_STATE], a
		ld			[WK_MSG], a
		ld			[WK_MSG_MODE], a
		ld			[WK_TSEL], a
		ld			[WK_AREA], a	; M7: title lives in the town context
		ld			[WK_BGM_DESIRED], a	; title BGM = town theme
		ld			hl, 0
		ld			[WK_PLAYER_X], hl	; town area: title BGM = town theme
		ld			[WK_CAMX], hl
		call		boss_reset		; M8: abandoning a run clears the boss
		call		save_validate
		call		title_draw
		ret
		endscope

; -----------------------------------------------------------------------------
;	M8 hook: the game is cleared. Sets the clear flag and
;	saves at once, so the title screen can show the CLEARED!
;	badge even before the player visits the inn again.
; -----------------------------------------------------------------------------
		scope		sc_game_clear
game_clear::
		ld			a, 1
		ld			[WK_CLEAR], a
		call		save_write
		ret
		endscope

; -----------------------------------------------------------------------------
;	Title screen frame: keyboard (UP / DOWN edges move the
;	cursor, SPACE / X confirm) and joystick 1 (direction
;	edges, trigger A confirms). The cursor can only move
;	when a valid save exists. The decorative sprites and the
;	sword cursor are (re)written every frame by
;	title_sprites.
; -----------------------------------------------------------------------------
		scope		sc_update_title
update_title::
		call		read_keys
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b
		ld			[WK_T1], a		; row-8 edges (bit6 UP, bit5 DOWN, bit0 SPACE)
		ld			a, [WK_KEYS5_PREV]
		ld			b, a
		ld			a, [WK_KEYS5]
		cpl
		and			a, b
		ld			[WK_T1 + 1], a	; row-5 edges (bit5 X)
		; joystick 1: direction and trigger A
		ld			a, 1
		call		GTSTCK
		ld			[WK_T2], a		; direction 0-8
		ld			a, 1
		call		GTTRIG
		or			a, a
		ld			a, 0
		jr			z, ut_trig0
		ld			a, 0x80
	ut_trig0:
		ld			[WK_T2 + 1], a	; trigger bit
		; direction edges become UP / DOWN presses
		ld			a, [WK_STICK_PREV]
		and			a, 0x7F
		ld			b, a
		ld			a, [WK_T2]
		cp			a, b
		jr			z, ut_stick_done
		cp			a, 1			; pushed up
		jr			nz, ut_not_up
		ld			a, [WK_T1]
		or			a, 0x40
		ld			[WK_T1], a
		jr			ut_stick_done
	ut_not_up:
		ld			a, [WK_T2]
		cp			a, 5			; pushed down
		jr			nz, ut_stick_done
		ld			a, [WK_T1]
		or			a, 0x20
		ld			[WK_T1], a
	ut_stick_done:
		; trigger A edge becomes a SPACE press
		ld			a, [WK_STICK_PREV]
		and			a, 0x80
		jr			nz, ut_trig_done
		ld			a, [WK_T2 + 1]
		or			a, a
		jr			z, ut_trig_done
		ld			a, [WK_T1]
		or			a, 0x01
		ld			[WK_T1], a
	ut_trig_done:
		ld			a, [WK_T2]
		ld			b, a
		ld			a, [WK_T2 + 1]
		or			a, b
		ld			[WK_STICK_PREV], a
		; confirm?
		ld			a, [WK_T1]
		bit			0, a			; SPACE
		jr			nz, ut_confirm
		ld			a, [WK_T1 + 1]
		bit			5, a			; X
		jr			nz, ut_confirm
		; cursor move (needs a save to point at)
		ld			a, [WK_SAVE_OK]
		or			a, a
		jr			z, ut_sat
		ld			a, [WK_T1]
		bit			6, a			; UP
		jr			nz, ut_sel0
		bit			5, a			; DOWN
		jr			z, ut_sat
		ld			a, 1
		ld			[WK_TSEL], a
		jr			ut_blip
	ut_sel0:
		xor			a, a
		ld			[WK_TSEL], a
	ut_blip:
		ld			a, SE_TALK
		call		se_start
	ut_sat:
		call		title_sprites
		ret
	ut_confirm:
		ld			a, SE_TALK
		call		se_start
		ld			a, [WK_TSEL]
		or			a, a
		jr			nz, ut_cont
		xor			a, a
		call		start_game
		ret
	ut_cont:
		ld			a, [WK_SAVE_OK]
		or			a, a
		jr			z, ut_new2		; no save after all: NEW GAME
		ld			a, 1
		call		start_game
		ret
	ut_new2:
		xor			a, a
		call		start_game
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.6: the title screen is one full-screen picture
;	(the manual's key visual over a navy band carrying the
;	baked gold logo and subtitle; gen_pictures.py). The
;	picture loads with its own palette and R#25 unmasked;
;	the menu lines are drawn over the band (opaque, the
;	band colour as backdrop), CLEARED! and the VER stamp
;	over the picture's lower corners (transparent).
;	start_game restores the game palette and R#25.
; -----------------------------------------------------------------------------
		scope		sc_title_draw
title_draw::
		call		blank_display
		ld			a, 0x01			; R#25: SP2 only -- the left-edge
		ld			b, 25			; mask must not eat the picture
		call		vdp_wreg
		ld			a, PIC_TITLE_BANK
		call		load_picture
		ld			hl, menu_new_str
		ld			a, TITLE_MENU_Y1	; y: the band's menu lines
		ld			b, 96			; x
		ld			c, TITLE_CREAM_IDX
		ld			d, TITLE_NAVY_IDX
		call		tt_text1x
		ld			a, [WK_SAVE_OK]
		or			a, a
		jr			z, td_badges
		ld			hl, menu_cont_str
		ld			a, TITLE_MENU_Y2
		ld			b, 96
		ld			c, TITLE_CREAM_IDX
		ld			d, TITLE_NAVY_IDX
		call		tt_text1x
	td_badges:
		ld			a, [WK_SAVE_CLEAR]
		or			a, a
		jr			z, td_ver
		ld			hl, clear_str
		ld			a, 136			; the picture's lower right,
		ld			b, 186			; over the harbour lights
		ld			c, TITLE_GOLD_IDX
		ld			d, 0
		call		tt_text1x_trans
	td_ver:
		ld			hl, ver_str
		ld			a, 136			; the picture's lower left
		ld			b, 6
		ld			c, TITLE_VER_IDX
		ld			d, 0
		call		tt_text1x_trans
		call		unblank_display
		ret
		endscope

		scope		sc_tt_text1x
tt_text1x::
		push		af
		ld			a, 1
		ld			[WK_TXT_SCALE], a
		xor			a, a
		ld			[WK_TXT_TRANS], a
		pop			af
		jr			tt_text
		endscope

		scope		sc_tt_text1x_trans
tt_text1x_trans::
		push		af
		ld			a, 1
		ld			[WK_TXT_SCALE], a
		ld			[WK_TXT_TRANS], a
		pop			af
		jr			tt_text
		endscope

		scope		sc_tt_text2x
tt_text2x::
		push		af
		ld			a, 2
		ld			[WK_TXT_SCALE], a
		xor			a, a
		ld			[WK_TXT_TRANS], a
		pop			af
		jr			tt_text
		endscope

; -----------------------------------------------------------------------------
;	Draw one string with the message font (msg_font), in
;	normal size (tt_text1x) or double size (tt_text2x).
;	In) HL = string, A = y of the top glyph row, B = x dot,
;	    C = text palette index, D = background palette index.
;	SCREEN 8 is one byte per dot, so the uploaded range is
;	the string's dot range [x, x + chars*8*scale) on the
;	flat VRAM page 0 (the title uses no scrolling).
; -----------------------------------------------------------------------------
		scope		sc_tt_text
tt_text::
		ld			[WK_MSG_SRC], hl	; string start (msg scratch reuse)
		ld			[WK_MSG_Y], a
		ld			a, b
		ld			[WK_MSG_OFF], a
		ld			a, c
		ld			[WK_TXT_COL], a
		ld			a, d
		ld			[WK_TXT_BG], a
		; dot range: first byte = x, count = chars * 8 * scale
		ld			hl, [WK_MSG_SRC]
		ld			b, 0
	tt_count:
		ld			a, [hl]
		or			a, a
		jr			z, tt_counted
		inc			hl
		inc			b
		jr			tt_count
	tt_counted:
		ld			a, b
		add			a, a
		add			a, a
		add			a, a			; chars * 8 dots
		ld			b, a
		ld			a, [WK_TXT_SCALE]
		cp			a, 2
		jr			nz, tt_cnt1
		sla			b
	tt_cnt1:
		ld			a, b
		ld			[WK_MSG_CNT], a	; byte count (= dot count)
		ld			a, [WK_MSG_OFF]
		ld			[WK_MSG_SEG], a	; first byte (= x dot)
		xor			a, a
		ld			[WK_MSG_TROW], a
	tt_row:
		ld			a, [WK_MSG_TROW]
		ld			d, a
		call		tt_build_row
		ld			a, [WK_MSG_TROW]
		ld			b, a
		ld			a, [WK_TXT_SCALE]
		cp			a, 2
		jr			nz, tt_line1
		sla			b
	tt_line1:
		ld			a, [WK_MSG_Y]
		add			a, b
		call		tt_write_run
		ld			a, [WK_TXT_SCALE]
		cp			a, 2
		jr			nz, tt_next
		ld			a, [WK_MSG_TROW]
		ld			b, a
		sla			b
		ld			a, [WK_MSG_Y]
		add			a, b
		inc			a				; second line of the doubled row
		call		tt_write_run
	tt_next:
		ld			a, [WK_MSG_TROW]
		inc			a
		ld			[WK_MSG_TROW], a
		cp			a, 8
		jr			nz, tt_row
		ret
		endscope

; -----------------------------------------------------------------------------
;	Build one glyph row of the title string into WK_MSGBUF
;	(background index everywhere, text index where the
;	glyphs have pixels; doubled horizontally at scale 2).
;	The buffer is indexed by absolute dot position.
;	In) D = glyph row (0-7).
; -----------------------------------------------------------------------------
		scope		sc_tt_build_row
tt_build_row::
		ld			a, d
		ld			[WK_MSG_ROW], a
		ld			a, [WK_TXT_TRANS]
		or			a, a
		jr			nz, tb_readbg
		ld			hl, WK_MSGBUF
		ld			b, 0			; 256 bytes
		ld			a, [WK_TXT_BG]
	tb_fill:
		ld			[hl], a
		inc			hl
		djnz		tb_fill
		jr			tb_chars
	tb_readbg:
		; VER 1.6 transparent text: seed the row buffer with
		; the VRAM line itself, so only the glyphs land on
		; top of the picture (CLEARED! / VER on the title).
		ld			a, [WK_MSG_Y]
		ld			b, a
		ld			a, [WK_MSG_TROW]
		add			a, b			; the line (scale 1)
		ld			[WK_T1], a
		srl			a
		srl			a
		srl			a
		srl			a
		srl			a
		srl			a				; line >> 6: A15-A14 for R#14
		ld			b, 14
		call		vdp_wreg
		xor			a, a
		out			[IO_VDP_PORT1], a	; address bits 7-0 = 0
		ld			a, [WK_T1]
		rlca
		rlca
		and			a, 0x3F			; address bits 13-8, read mode
		out			[IO_VDP_PORT1], a
		ld			hl, WK_MSGBUF
		ld			bc, (0 << 8) | IO_VDP_PORT0
		inir
	tb_chars:
		ld			hl, [WK_MSG_SRC]
		ld			[WK_MSG_TPTR], hl
		xor			a, a
		ld			[WK_MSG_CI], a
	tb_char:
		ld			hl, [WK_MSG_TPTR]
		ld			a, [hl]
		inc			hl
		ld			[WK_MSG_TPTR], hl
		or			a, a
		ret			z
		sub			a, 0x20
		ld			l, a
		ld			h, 0
		add			hl, hl
		add			hl, hl
		add			hl, hl			; (char - 0x20) * 8
		ld			de, msg_font
		add			hl, de
		ld			a, [WK_MSG_ROW]
		ld			e, a
		ld			d, 0
		add			hl, de
		ld			a, [hl]
		ld			[WK_MSG_GLYPH], a
		; dot position = x offset + char index * 8 * scale
		ld			a, [WK_MSG_CI]
		add			a, a
		add			a, a
		add			a, a
		ld			b, a
		ld			a, [WK_TXT_SCALE]
		cp			a, 2
		jr			nz, tb_pos
		sla			b
	tb_pos:
		ld			a, [WK_MSG_OFF]
		add			a, b
		ld			[WK_MSG_POS], a
		ld			a, [WK_MSG_GLYPH]
		ld			c, a
		ld			b, 8
	tb_dot:
		rl			c
		jr			nc, tb_next
		push		bc
		call		tt_plot
		ld			a, [WK_TXT_SCALE]
		cp			a, 2
		jr			nz, tb_plotted
		ld			hl, WK_MSG_POS	; doubled dot: plot the twin too
		ld			a, [hl]
		inc			a
		ld			[hl], a
		call		tt_plot
		ld			hl, WK_MSG_POS
		ld			a, [hl]
		dec			a
		ld			[hl], a
	tb_plotted:
		pop			bc
	tb_next:
		ld			hl, WK_MSG_POS
		ld			a, [WK_TXT_SCALE]
		add			a, [hl]
		ld			[hl], a
		djnz		tb_dot
		ld			a, [WK_MSG_CI]
		inc			a
		ld			[WK_MSG_CI], a
		jp			tb_char
		endscope

; -----------------------------------------------------------------------------
;	Plot one dot of WK_TXT_COL at dot WK_MSG_POS in WK_MSGBUF
;	(SCREEN 8: the dot is a byte of its own).
; -----------------------------------------------------------------------------
		scope		sc_tt_plot
tt_plot::
		ld			a, [WK_MSG_POS]
		ld			e, a
		ld			d, 0
		ld			hl, WK_MSGBUF
		add			hl, de
		ld			a, [WK_TXT_COL]
		ld			[hl], a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Upload the built row's byte range to one VRAM line
;	(page 0, no scrolling on the title screen).
;	In) A = line.
; -----------------------------------------------------------------------------
		scope		sc_tt_write_run
tt_write_run::
		ld			l, 0
		ld			h, a			; HL = line * 256 (SCREEN 8)
		ld			a, [WK_MSG_SEG]
		ld			e, a
		ld			d, 0
		add			hl, de
		xor			a, a			; page 0 (bits 17-16 = 0)
		call		vram_write_addr
		ld			hl, WK_MSGBUF
		ld			a, [WK_MSG_SEG]
		ld			e, a
		ld			d, 0
		add			hl, de
		ld			a, [WK_MSG_CNT]
		ld			b, a
		ld			c, IO_VDP_PORT0
		otir
		ret
		endscope

; -----------------------------------------------------------------------------
;	Title screen sprites: only the sword cursor remains
;	(plane 0), beside the selected menu line; plane 1 is
;	the terminator. The picture palette keeps entries 0-15
;	identical to the game's, so the cursor keeps its colours.
; -----------------------------------------------------------------------------
		scope		sc_title_sprites
title_sprites::
		ld			hl, WK_SATBUF
		ld			[WK_T2], hl
		; plane 0: sword cursor at the selected line
		ld			a, [WK_TSEL]
		or			a, a
		ld			a, TITLE_MENU_Y1 - 5	; NEW GAME line y - 5
		jr			z, ts_cur
		ld			a, TITLE_MENU_Y2 - 5	; CONTINUE line y - 5
	ts_cur:
		ld			b, 0x00
		ld			c, 74
		ld			d, 0
		ld			e, 0x01			; PX1 (the sword)
		call		ts_emit
		; plane 1: terminator
		ld			a, 216
		ld			b, 0x00
		ld			c, 0
		ld			d, 0
		ld			e, 0x00
		call		ts_emit
		; upload the table (VER 1.2.1: both SAT copies)
		ld			hl, VRAM_SAT3
		ld			a, SAT3_HI
		call		vram_write_addr
		ld			hl, WK_SATBUF
		ld			bc, (16 << 8) | IO_VDP_PORT0
		otir
		ld			hl, VRAM_SAT3B
		ld			a, SAT3_HI
		call		vram_write_addr
		ld			hl, WK_SATBUF
		ld			bc, (16 << 8) | IO_VDP_PORT0
		otir
		ret
	ts_emit:
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		ret
		endscope


; -----------------------------------------------------------------------------
;	M8: the ending. start_ending switches WK_STATE to 2;
;	VER 1.6 draws the ending as one full-screen picture
;	(ending_draw). A fresh SPACE / X press (or joystick
;	trigger A) returns to the title screen, where the
;	CLEARED! badge now shows.
; -----------------------------------------------------------------------------
		scope		sc_start_ending
start_ending::
		ld			a, 2
		ld			[WK_STATE], a
		ld			hl, 0
		ld			[WK_CAMX], hl
		xor			a, a
		ld			[WK_BGM_DESIRED], a	; the town theme returns
		ld			a, 1
		ld			[WK_INHIBIT], a		; the killing blow's keys must not leak
		call		ending_draw
		ret
		endscope

		scope		sc_ending_draw
ending_draw::
		; VER 1.6: the ending is one full-screen picture
		; (the key visual full-bleed, the gold THE END logo
		; and the ending lines baked in; gen_pictures.py),
		; loaded with its own palette, R#25 unmasked.
		call		blank_display
		ld			a, 0x01
		ld			b, 25
		call		vdp_wreg
		ld			a, PIC_ENDING_BANK
		call		load_picture
		call		unblank_display
		ret
		endscope

; -----------------------------------------------------------------------------
;	Ending screen frame: a fresh SPACE / X press (or
;	joystick trigger A) returns to the title screen. The
;	press that killed the boss must be released first
;	(WK_INHIBIT), mirroring the game-start rule.
; -----------------------------------------------------------------------------
		scope		sc_update_ending
update_ending::
		call		read_keys
		ld			a, [WK_KEYS_PREV]
		ld			b, a
		ld			a, [WK_KEYS]
		cpl
		and			a, b
		ld			[WK_T1], a		; row-8 edges (bit0 SPACE)
		ld			a, [WK_KEYS5_PREV]
		ld			b, a
		ld			a, [WK_KEYS5]
		cpl
		and			a, b
		ld			[WK_T1 + 1], a	; row-5 edges (bit5 X)
		; joystick trigger A edge (the title idiom)
		ld			a, 1
		call		GTTRIG
		or			a, a
		ld			a, 0
		jr			z, ue_trig0
		ld			a, 0x80
	ue_trig0:
		ld			b, a			; B = trigger level bit
		ld			a, [WK_STICK_PREV]
		and			a, 0x80
		jr			nz, ue_trig_done	; was down: no edge
		ld			a, b
		or			a, a
		jr			z, ue_trig_done
		ld			a, [WK_T1]
		or			a, 0x01
		ld			[WK_T1], a
	ue_trig_done:
		ld			a, b
		ld			[WK_STICK_PREV], a	; only the trigger bit is kept here
		; inhibit: SPACE, X and the trigger must all be released
		ld			a, [WK_INHIBIT]
		or			a, a
		jr			z, ue_check
		ld			a, [WK_KEYS]
		bit			0, a			; SPACE still held? (0 = pressed)
		jr			z, ue_sprites
		ld			a, [WK_KEYS5]
		bit			5, a			; X still held?
		jr			z, ue_sprites
		ld			a, b
		or			a, a
		jr			nz, ue_sprites	; trigger still held
		xor			a, a
		ld			[WK_INHIBIT], a
		jr			ue_sprites
	ue_check:
		ld			a, [WK_T1]
		bit			0, a			; SPACE edge
		jr			nz, ue_exit
		ld			a, [WK_T1 + 1]
		bit			5, a			; X edge
		jr			z, ue_sprites
	ue_exit:
		ld			a, SE_TALK
		call		se_start
		call		goto_title
		ret
	ue_sprites:
		call		ending_sprites
		ret
		endscope

; -----------------------------------------------------------------------------
;	Ending screen sprites: VER 1.6 parks the terminator
;	only -- the picture carries the scene.
; -----------------------------------------------------------------------------
		scope		sc_ending_sprites
ending_sprites::
		; VER 1.6: the picture carries the scene now; the
		; sprite layer only parks its terminator.
		ld			hl, WK_SATBUF
		ld			[WK_T2], hl
		ld			a, 216
		ld			b, 0x00
		ld			c, 0
		ld			d, 0
		ld			e, 0x00
		call		es_emit
		ld			hl, VRAM_SAT3
		ld			a, SAT3_HI
		call		vram_write_addr
		ld			hl, WK_SATBUF
		ld			bc, (8 << 8) | IO_VDP_PORT0
		otir
		ld			hl, VRAM_SAT3B
		ld			a, SAT3_HI
		call		vram_write_addr
		ld			hl, WK_SATBUF
		ld			bc, (8 << 8) | IO_VDP_PORT0
		otir
		ret
	es_emit:
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	VER 1.6: the ending texts and title/menu strings moved
;	to bank 2 (data.asm); the ending and title backdrops
;	are the baked pictures now (pic_title.bin /
;	pic_ending.bin), so end_str_*, ending_rects and
;	title_rects are gone.
; -----------------------------------------------------------------------------

; -----------------------------------------------------------------------------
;	VER 1.4: the message font and the BGM song data moved
;	to bank 2 (data.asm) -- page 1 outgrew 16 KiB. Their
;	addresses reach this file through data_tables.inc
;	(generated from data.sym by build.sh).
; -----------------------------------------------------------------------------

; -----------------------------------------------------------------------------
;	Sound effect data (M5). Format: mixer (R7), noise period
;	(R6; 0xFF = leave unchanged), then frames of (period low,
;	period high, volume A, volume B), ended by a 0xFF byte.
;	Channel A carries the tones, channel B the noise.
; -----------------------------------------------------------------------------

; -----------------------------------------------------------------------------
;	Sound effect data (M5) lives in bank 2 (data.asm) since
;	VER 1.5.2 -- page 1 outgrew 16 KiB again. The sequencer
;	reads it through WK_SE_PTR with bank 2 in the page-2
;	window, the same arrangement as the BGM songs.
; -----------------------------------------------------------------------------

