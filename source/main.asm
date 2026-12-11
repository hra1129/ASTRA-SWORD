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
WK_MSGBUF		:= 0xC160		; message row byte buffer (129 bytes)

; M6: game framework / SRAM save state
WK_MSG_MODE		:= 0xC010		; message window mode (0 = inn, 1 = game over)
WK_INHIBIT		:= 0xC011		; 1 = title/respawn confirm press not yet released
WK_MSG_TEXT		:= 0xC208		; current message window text pointer (u16)
WK_SAVE_CLEAR	:= 0xC20A		; clear flag of the save found at the title
WK_TXT_BG		:= 0xC20B		; title text row background byte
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

WK_SHOP_ITEM	:= 0xC070		; M9: shop cursor (0 = sword, 1 = herb)
WK_SHOP_DENY	:= 0xC071		; M9: 1 = the "NOT ENOUGH GOLD." line is up
WK_TINT			:= 0xC072		; M9: sword tint target colour
WK_TINT_PAT		:= 0xC073		; M9: pattern number being tint-written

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
; 2 dashhorn), +4 min X (u16), +6 max X (u16), +8 ground top,
; +9 aux1 (flappy: base Y; dashhorn: state), +10 aux2 (flappy:
; phase; dashhorn: timer), +11 dir (0 = right, 1 = left),
; +12 HP, +13 hit-flash / brief invincibility timer (M9),
; +14 alive (0/1), +15 pad
WK_EN_STATE		:= 0xC210
WK_EN_I			:= 0xC098		; enemy loop index / init scratch

WK_SATBUF		:= 0xC290		; mode 3 attribute build buffer (27 planes x 8, M8)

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

; M7: areas (see area_table / SPEC2 section 2)
AREA_COUNT		:= 4
RECT_DIR_ADDR	:= 0x8004		; bank 2: rect table pointer directory

; M4 constants
HP_MAX			:= 16			; player HP (also the start value)
DMG_PER_HIT		:= 2			; HP lost per enemy contact
ATK_FRAMES		:= 14			; sword swing length in frames
INV_FRAMES		:= 60			; invincibility after a hit (1 second)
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

; M8 constants: the boss fight (SPEC2 section 3)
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
SAVE_VER		:= 1			; save record format version
SWORD_LV_MAX	:= 3			; highest sword level value (Lv4)

VDP_PORT4		:= 0x9C			; interrupt clear / LockExtReg port

VRAM_SAT3		:= 0x7600		; sprite mode 3 attribute table (R#5/R#11)
VRAM_SPT3		:= 0x7800		; sprite mode 3 pattern sheet (R#6)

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
		call		update_player
		call		update_enemies
		call		update_boss
		jr			main_sound
	main_boss_only:
		call		update_boss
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
;	Set VRAM write address. A14-A16 live in R#14, so it is set from the
;	address bits 15-14 first (all addresses used here are below 0x10000).
;	in)  HL = VRAM address
; -----------------------------------------------------------------------------
		scope		sc_vram_write_addr
vram_write_addr::
		ld			a, h
		rlca
		rlca
		and			a, 0x03			; A14-A15 (H bits 7-6, via rotate-left)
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
		ld			a, 5
		call		CHGMOD

		; This game polls the VDP and never services interrupts.
		; Disable the VDP interrupt (R#1 bit5, IE): the BIOS IRQ
		; handler touches the VDP status select (R#15), which can
		; corrupt a wait_cmd poll that straddles a frame boundary.
		ld			a, [RG1SAV]
		and			a, 0xDF
		ld			[RG1SAV], a
		ld			b, 1
		call		vdp_wreg

		; Extended mode: R#21 bit0 (V58) = 0. Bits 7-1 are fixed
		; (0 0 1 1 1 0 1), so the value written is 0x3A.
		ld			a, 0x3A
		ld			b, 21
		call		vdp_wreg

		; Sprite mode 3: R#20 bit3 (SP3) = 1, all other bits 0.
		ld			a, 0x08
		ld			b, 20
		call		vdp_wreg

		; Sprite table bases: attribute table 0x7600, pattern
		; sheet 0x7800 (SCREEN 5 defaults, set explicitly).
		ld			a, 0xED			; R#5: SAT base 0x7600
		ld			b, 5
		call		vdp_wreg
		ld			a, 0			; R#11: SAT base high bits
		ld			b, 11
		call		vdp_wreg
		ld			a, 0x0F			; R#6: pattern base 0x7800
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
		; Display page base = page 1 (odd). Multi-page scrolling
		; is only active while R#2 selects an odd page (measured
		; on the fork, M3.1); the ring order itself is page 0
		; followed by page 1, and R#2 is never changed again.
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

		; Palette: point R#16 at color 0, then send 16 colors (2 bytes each)
		xor			a, a
		ld			b, 16
		call		vdp_wreg
		ld			hl, palette_data
		ld			bc, (32 << 8) | IO_VDP_PORT2
		otir
		ret
		endscope

; -----------------------------------------------------------------------------
;	Draw a vertical slice of the current area into a display page.
;	in)  WK_SL_X0  = world X of the slice start (u16)
;	     WK_SL_W   = slice width in dots (u16, 1-256)
;	     WK_SL_CAM = camera X of the window the slice belongs to;
;	                 screen X = world X - WK_SL_CAM
;	     WK_SL_PAGE = target page (0/1); page 1 adds 256 to DY
;	Every record of the current area's rectangle table (bank 2,
;	WK_RECTPTR) is clipped against the slice and drawn with
;	HMMV, in table order.
;	Record format: flag(0 = rect, 0xFF = end), DX(u16 world), DY,
;	NX, NY (all defw), color byte, ARG=0, CMD=0xC0.
; -----------------------------------------------------------------------------
		scope		sc_draw_slice
draw_slice::
		ld			hl, [WK_RECTPTR]
		ld			[WK_TBLPTR], hl
	rect_loop:
		ld			hl, [WK_TBLPTR]
		ld			a, [hl]
		cp			a, 0xFF
		ret			z
		; read the record fields
		inc			hl
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_R_RX], de	; rect world X
		ld			e, [hl]
		inc			hl
		inc			hl				; DY high byte is 0 by construction
		ld			a, e
		ld			[WK_R_RY], a	; rect Y
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_R_RW], de	; rect width
		ld			e, [hl]
		inc			hl
		inc			hl				; NY high byte is 0 by construction
		ld			a, e
		ld			[WK_R_RH], a	; rect height
		ld			a, [hl]
		inc			hl
		ld			[WK_R_COL], a	; color byte
		inc			hl				; skip ARG
		inc			hl				; skip CMD
		ld			[WK_TBLPTR], hl

		; IX0 = max(RX, SL_X0)
		ld			hl, [WK_R_RX]
		ld			de, [WK_SL_X0]
		or			a, a
		sbc			hl, de
		jr			nc, ix0_is_rx	; RX >= X0
		ld			hl, [WK_SL_X0]
		jr			ix0_done
	ix0_is_rx:
		ld			hl, [WK_R_RX]
	ix0_done:
		ld			[WK_IX0], hl

		; T1 = RX + RW (rect end), T2 = SL_X0 + SL_W (slice end)
		ld			hl, [WK_R_RX]
		ld			de, [WK_R_RW]
		add			hl, de
		ld			[WK_T1], hl
		ld			hl, [WK_SL_X0]
		ld			de, [WK_SL_W]
		add			hl, de
		ld			[WK_T2], hl
		; IX1 = min(T1, T2)
		ld			hl, [WK_T1]
		ld			de, [WK_T2]
		or			a, a
		sbc			hl, de
		jr			nc, ix1_is_t2	; T1 >= T2
		ld			hl, [WK_T1]
		jr			ix1_done
	ix1_is_t2:
		ld			hl, [WK_T2]
	ix1_done:
		ld			[WK_IX1], hl

		; if IX0 >= IX1: nothing of this rect is inside the slice
		ld			hl, [WK_IX0]
		ld			de, [WK_IX1]
		or			a, a
		sbc			hl, de
		jp			nc, rect_loop

		; T1 = DX = IX0 - SL_CAM, T2 = NX = IX1 - IX0
		ld			hl, [WK_IX0]
		ld			de, [WK_SL_CAM]
		or			a, a
		sbc			hl, de
		ld			[WK_T1], hl
		ld			hl, [WK_IX1]
		ld			de, [WK_IX0]
		or			a, a
		sbc			hl, de
		ld			[WK_T2], hl

		; build the HMMV parameter block (R#36..R#46)
		ld			hl, WK_CMDBUF
		ld			a, [WK_T1]
		ld			[hl], a
		inc			hl
		ld			a, [WK_T1 + 1]
		ld			[hl], a
		inc			hl
		ld			a, [WK_R_RY]
		ld			[hl], a
		inc			hl
		ld			a, [WK_SL_PAGE]	; DY high: page adds 256
		ld			[hl], a
		inc			hl
		ld			a, [WK_T2]
		ld			[hl], a
		inc			hl
		ld			a, [WK_T2 + 1]
		ld			[hl], a
		inc			hl
		ld			a, [WK_R_RH]
		ld			[hl], a
		inc			hl
		xor			a, a
		ld			[hl], a
		inc			hl
		ld			a, [WK_R_COL]
		ld			[hl], a
		inc			hl
		xor			a, a
		ld			[hl], a			; ARG = 0
		inc			hl
		ld			a, 0xC0
		ld			[hl], a			; CMD = HMMV

		ld			a, 36
		ld			b, 17
		call		vdp_wreg		; R#17 = 36 (auto-increment)
		ld			hl, WK_CMDBUF
		ld			bc, (11 << 8) | IO_VDP_PORT3
		otir
		call		wait_cmd
		jp			rect_loop
		endscope


; -----------------------------------------------------------------------------
;	Draw one 64-dot chunk of the world into the 512-dot ring.
;	in)  HL = chunk start world X (multiple of 64, 0-1216)
;	A 64-aligned chunk never crosses a 256-dot ring page boundary,
;	so the whole chunk lands in one VRAM page: ring position
;	p = chunk mod 512, page = p / 256, DX = p mod 256. draw_slice
;	computes DX = world X - WK_SL_CAM, so WK_SL_CAM is the chunk
;	start with its low byte cleared, and WK_SL_PAGE is the page.
; -----------------------------------------------------------------------------
		scope		sc_draw_chunk
draw_chunk::
		ld			[WK_SL_X0], hl
		ld			a, h
		and			a, 0x01
		ld			[WK_SL_PAGE], a
		ld			l, 0			; SL_CAM = chunk & 0xFF00
		ld			[WK_SL_CAM], hl
		ld			hl, 64
		ld			[WK_SL_W], hl
		jp			draw_slice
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

		; --- extend the ring to the right ---
		; NEED = min(camX + 256 + RING_LOOKAHEAD, WK_WORLD_W)
		ld			hl, [WK_CAMX]
		ld			de, 256 + RING_LOOKAHEAD
		add			hl, de
		ld			de, [WK_WORLD_W]
		or			a, a
		sbc			hl, de
		jr			c, need_r_ok
		jr			z, need_r_ok
		ld			hl, [WK_WORLD_W]
		jr			need_r_set
	need_r_ok:
		ld			hl, [WK_CAMX]
		ld			de, 256 + RING_LOOKAHEAD
		add			hl, de
	need_r_set:
		ld			[WK_NEED], hl
	ext_r_loop:
		ld			hl, [WK_RING_TO]
		ld			de, [WK_NEED]
		or			a, a
		sbc			hl, de
		jr			nc, ext_r_done		; TO >= NEED
		ld			hl, [WK_RING_TO]
		push		hl
		call		draw_chunk
		pop			hl
		ld			de, 64
		add			hl, de
		ld			[WK_RING_TO], hl
		; if TO - FROM > 512: FROM = TO - 512 (oldest chunk fell out)
		ld			de, [WK_RING_FROM]
		or			a, a
		sbc			hl, de
		ld			de, 512
		or			a, a
		sbc			hl, de
		jr			c, ext_r_loop
		jr			z, ext_r_loop
		ld			hl, [WK_RING_TO]
		ld			de, 512
		or			a, a
		sbc			hl, de
		ld			[WK_RING_FROM], hl
		jr			ext_r_loop
	ext_r_done:

		; --- extend the ring to the left ---
		; NEED = (camX > RING_LOOKAHEAD) ? camX - RING_LOOKAHEAD : 0
		ld			hl, [WK_CAMX]
		ld			de, RING_LOOKAHEAD + 1
		or			a, a
		sbc			hl, de
		jr			c, need_l_zero		; camX <= RING_LOOKAHEAD
		ld			hl, [WK_CAMX]
		ld			de, RING_LOOKAHEAD
		or			a, a
		sbc			hl, de
		jr			need_l_set
	need_l_zero:
		ld			hl, 0
	need_l_set:
		ld			[WK_NEED], hl
	ext_l_loop:
		ld			hl, [WK_RING_FROM]
		ld			de, [WK_NEED]
		or			a, a
		sbc			hl, de
		jr			z, ext_l_done		; FROM == NEED
		jr			c, ext_l_done		; FROM < NEED (safety; cannot happen)
		ld			hl, [WK_RING_FROM]
		ld			de, 64
		or			a, a
		sbc			hl, de
		ld			[WK_RING_FROM], hl
		push		hl
		call		draw_chunk
		pop			hl
		; if TO - FROM > 512: TO = FROM + 512
		ld			hl, [WK_RING_TO]
		ld			de, [WK_RING_FROM]
		or			a, a
		sbc			hl, de
		ld			de, 512
		or			a, a
		sbc			hl, de
		jr			c, ext_l_loop
		jr			z, ext_l_loop
		ld			hl, [WK_RING_FROM]
		ld			de, 512
		add			hl, de
		ld			[WK_RING_TO], hl
		jr			ext_l_loop
	ext_l_done:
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
		call		write_digit_tiles

		; All 27 planes start as terminators (Y = 216);
		; update_sprite rewrites every plane on the first frame.
		ld			hl, VRAM_SAT3
		call		vram_write_addr
		ld			b, 27
	ai_plane:
		push		bc
		ld			a, 216
		out			[IO_VDP_PORT0], a
		xor			a, a
		ld			b, 7
	ai_zero:
		out			[IO_VDP_PORT0], a
		djnz		ai_zero
		pop			bc
		djnz		ai_plane
		ret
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

; -----------------------------------------------------------------------------
;	Building collision boxes (town, world X 0-255). Each box is solid
;	from its roof top down to the ground line, so no head-bump check
;	is needed: the player can only enter a box's x-range from above
;	its roof (see SPEC section 5).
;	Side clamps use the BODY width (the visible wall), while landing
;	and support use the ROOF width, so the player can stand on the
;	roof overhang (M3.1, user feedback). The widths come from the
;	drawing rectangles in data.asm.
;	Format: body_left, body_right (exclusive), roof_left,
;	        roof_right (exclusive), roof_top. 0xFF terminates.
;	Box A: body x16-63,  roof x12-67,  top y80
;	Box B: body x88-127, roof x84-131, top y96
;	Box C: body x160-215, roof x156-219, top y88
; -----------------------------------------------------------------------------
box_table::
		defb		16, 64, 12, 68, 80
		defb		88, 128, 84, 132, 96
		defb		160, 216, 156, 220, 88
		defb		0xFF

; -----------------------------------------------------------------------------
;	Area descriptors (M7). One record per area:
;	  +0 width (u16), +2 segment table, +4 enemy table,
;	  +6 BGM song id, +7 pad.
;	The rectangle table pointer comes from the bank-2 directory
;	(RECT_DIR_ADDR + 2 * area). load_area expands a descriptor
;	into WK_WORLD_W / WK_WMAX_X / WK_CAM_MAX / WK_SEGPTR /
;	WK_RECTPTR / WK_BGM_DESIRED and (re)populates the enemies.
;	Design rule: every area starts and ends on a top-168 flat,
;	so an area transition can always place the player grounded
;	at Y = GROUND_Y on the far side.
; -----------------------------------------------------------------------------
area_table::
		defw		256, seg_town, en_town
		defb		0, 0
		defw		1536, seg_field, en_field
		defb		1, 0
		defw		1024, seg_cave, en_cave
		defb		2, 0
		defw		768, seg_tower, en_tower
		defb		3, 0

; -----------------------------------------------------------------------------
;	Terrain segments, per area. Format: start X (defw), ground
;	top Y (defb), terminated by a start of 0xFFFF. A segment spans
;	up to the next segment's start (the last one up to the area
;	width). Walked slopes are cut into 8-dot steps (STEP_SNAP);
;	bigger rises need a jump (the field's 24-dot step at 640,
;	the cave's two 16-dot steps at 608 / 672).
; -----------------------------------------------------------------------------
seg_town::
		defw		0
		defb		168
		defw		0xFFFF

seg_field::
		defw		0
		defb		168
		defw		192
		defb		160
		defw		240
		defb		152
		defw		288
		defb		144
		defw		336
		defb		136
		defw		416
		defb		144
		defw		448
		defb		152
		defw		480
		defb		160
		defw		512
		defb		168
		defw		576
		defb		160
		defw		608
		defb		152
		defw		640
		defb		128
		defw		768
		defb		136
		defw		800
		defb		144
		defw		832
		defb		152
		defw		864
		defb		160
		defw		896
		defb		168
		defw		1088
		defb		160
		defw		1136
		defb		152
		defw		1184
		defb		144
		defw		1232
		defb		152
		defw		1280
		defb		160
		defw		1328
		defb		168
		defw		1408
		defb		160
		defw		1456
		defb		152
		defw		1488
		defb		160
		defw		1512
		defb		168
		defw		0xFFFF

seg_cave::
		defw		0
		defb		168
		defw		160
		defb		160
		defw		224
		defb		152
		defw		288
		defb		144
		defw		352
		defb		152
		defw		416
		defb		160
		defw		480
		defb		168
		defw		608
		defb		152
		defw		672
		defb		136
		defw		736
		defb		152
		defw		800
		defb		160
		defw		864
		defb		168
		defw		0xFFFF

seg_tower::
		defw		0
		defb		168
		defw		256
		defb		160
		defw		320
		defb		152
		defw		384
		defb		144
		defw		448
		defb		152
		defw		512
		defb		160
		defw		576
		defb		168
		defw		0xFFFF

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
		defb		6
		; #0 flappy, entrance (ground top 168, centre Y 116)
		defw		200
		defb		116, 1
		defw		160, 280
		defb		168, 116, 0, 0, 2, 0
		; #1 flappy, high ledge (ground top 144, centre Y 92)
		defw		330
		defb		92, 1
		defw		296, 400
		defb		144, 92, 32, 1, 2, 0
		; #2 moco, cave valley (top 168)
		defw		540
		defb		152, 0
		defw		496, 584
		defb		168, 0, 0, 0, 2, 0
		; #3 flappy, high ledge east (ground top 136, centre Y 84)
		defw		700
		defb		84, 1
		defw		680, 728
		defb		136, 84, 16, 0, 2, 0
		; #4 flappy, exit flat (ground top 168, centre Y 116)
		defw		920
		defb		116, 1
		defw		880, 990
		defb		168, 116, 48, 1, 2, 0
		; #5 moco, exit flat (top 168)
		defw		950
		defb		152, 0
		defw		900, 1000
		defb		168, 0, 0, 1, 2, 0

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

; Per-type data: sprite tile (PX) and kill gold (SPEC2 section 4).
enemy_tile_table::
		defb		2, 240, 241			; moco, flappy, dashhorn (M8: PY15 band)
enemy_gold_table::
		defb		10, 15, 20			; moco, flappy, dashhorn
; Sword damage per sword level (SPEC2 section 4): Lv1..Lv4.
sword_dmg_table::
		defb		1, 2, 3, 5
; Enemy HP per type (M9, SPEC2 section 4): moco, flappy,
; dashhorn. init_enemies loads HP from this table (the
; placement tables carry the same values; this table rules).
; With the sword damage above: moco / flappy fall in 2 hits
; at Lv1 and 1 hit from Lv2 on; the dashhorn takes 4 / 2 /
; 2 / 1 hits at Lv1 / Lv2 / Lv3 / Lv4.
enemy_hp_table::
		defb		2, 2, 4
; Sword upgrade prices (M9, SPEC2 section 4): the price of
; going from level (index + 1) to the next: Lv1->2, 2->3, 3->4.
sword_price_table::
		defw		100, 300, 800

; Flappy vertical sine, 64 phases, amplitude 16 dots.
sine_table::
		defb		0, 2, 3, 5, 6, 8, 9, 11, 12, 13, 14, 15, 15, 16, 16, 16
		defb		16, 16, 16, 15, 15, 14, 13, 12, 11, 9, 8, 6, 5, 3, 2, 0
		defb		0, -2, -3, -5, -6, -8, -9, -11, -12, -13, -14, -15, -15, -16, -16, -16
		defb		-16, -16, -16, -15, -15, -14, -13, -12, -11, -9, -8, -6, -5, -3, -2, 0

; -----------------------------------------------------------------------------
;	Load an area (M7): expand its descriptor into the work
;	variables and populate its enemies. In) A = area id.
;	Clobbers A, BC, DE, HL. Does not move the player or the
;	camera: callers place the player, then call
;	reset_ring_current to rebuild the scroll ring.
;	Reaching the cave / tower sets the matching progress flag
;	(SPEC2 section 5; the save format itself is unchanged).
; -----------------------------------------------------------------------------
		scope		sc_load_area
load_area::
		ld			[WK_AREA], a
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
		ld			[WK_SEGPTR], de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		push		de				; enemy table (for init_enemies)
		ld			a, [hl]			; BGM song id
		ld			[WK_BGM_DESIRED], a
		; rectangle table pointer from the bank-2 directory
		ld			a, [WK_AREA]
		add			a, a
		ld			e, a
		ld			d, 0
		ld			hl, RECT_DIR_ADDR
		add			hl, de
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		ld			[WK_RECTPTR], de
		pop			hl				; enemy table
		call		init_enemies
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
		jr			nz, ie_loop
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
		; small hop (no horizontal knockback: a sideways push
		; could shove the player into a building box)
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
		; --- per-type movement ---
		ld			a, [ix + 3]
		or			a, a
		jr			z, ue_moco
		cp			a, 1
		jr			z, ue_flappy
		call		dash_move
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
		; tower area only, grounded on the flat, facing the door
		ld			a, [WK_AREA]
		cp			a, 3
		ret			nz
		ld			a, [WK_ON_GROUND]
		or			a, a
		ret			z
		ld			a, [WK_PLAYER_Y]
		cp			a, GROUND_Y
		ret			nz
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
		ld			a, [WK_BOSS_ACT]
		or			a, a
		ret			nz				; already fighting / dying
		ld			a, [WK_BOSS_PEND]
		or			a, a
		ret			nz				; the speech is already queued
		ld			a, [WK_CLEAR]
		or			a, a
		jr			nz, tbd_quiet
		; the challenge: speech first, the fight on window close
		ld			a, 1
		ld			[WK_BOSS_PEND], a
		ld			a, SE_ROAR
		call		se_start
		ld			hl, msg_text_boss
		jr			tbd_open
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
		ld			hl, BOSS_SPAWN_X
		ld			[WK_BOSS_X], hl
		ld			a, BOSS_TOP_Y
		ld			[WK_BOSS_Y], a
		ld			a, BOSS_HP_MAX
		ld			[WK_BOSS_HP], a
		xor			a, a
		ld			[WK_BOSS_STATE], a	; walk
		ld			[WK_BOSS_T], a
		ld			[WK_BOSS_DIR], a	; face right, toward the player
		ld			[WK_BOSS_INV], a
		ld			[WK_BOSS_VY], a
		ld			[WK_BOSS_JT], a		; the first leap may come at once
		ld			hl, -1
		ld			[WK_WAVEA_X], hl
		ld			[WK_WAVEB_X], hl
		; the arena enemies (tower placements at X >= 560) leave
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
		ld			de, 560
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
		ld			de, BOSS_MIN_X
		or			a, a
		sbc			hl, de
		pop			hl
		jr			nc, bcx_hi		; at/above the minimum: fine
		ld			hl, BOSS_MIN_X
	bcx_hi:
		push		hl
		ld			de, BOSS_MAX_X
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, bcx_done		; below the maximum: fine
		jr			z, bcx_done
		ld			hl, BOSS_MAX_X
	bcx_done:
		ret
		endscope

; -----------------------------------------------------------------------------
;	Boss walk state: face the player, step toward him at the
;	phase speed, then either leap (timer permitting) or, when
;	the gap closes to 8 dots, start the wind-up.
; -----------------------------------------------------------------------------
		scope		sc_boss_walk
boss_walk::
		; face the player (centre against centre)
		ld			hl, [WK_BOSS_X]
		ld			de, 16
		add			hl, de
		ex			de, hl			; DE = boss centre
		ld			hl, [WK_PLAYER_X]
		ld			bc, 8
		add			hl, bc			; HL = player centre
		or			a, a
		sbc			hl, de
		jr			c, bw_face_l	; the player is to the left
		xor			a, a
		ld			[WK_BOSS_DIR], a	; face right
		jr			bw_move
	bw_face_l:
		ld			a, 1
		ld			[WK_BOSS_DIR], a
	bw_move:
		ld			a, [WK_BOSS_HP]
		cp			a, BOSS_PHASE2_HP + 1
		ld			b, 1			; phase 1 speed
		jr			nc, bw_step
		ld			b, 2			; phase 2 speed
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
		ld			a, 4
		ld			[WK_BOSS_STATE], a	; airborne
		ld			a, BOSS_JUMP_VY
		ld			[WK_BOSS_VY], a
		ld			a, BOSS_LEAP_GAP
		ld			[WK_BOSS_JT], a
		xor			a, a
		ld			[WK_BOSS_T], a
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
		ld			a, [WK_BOSS_HP]
		cp			a, BOSS_PHASE2_HP + 1
		ld			a, BOSS_WINDUP1
		jr			nc, bw_wu_set
		ld			a, 16			; phase 2 wind-up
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
		ld			a, [WK_BOSS_HP]
		cp			a, BOSS_PHASE2_HP + 1
		ld			b, 1
		jr			nc, ba_step
		ld			b, 2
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
		ld			a, [WK_BOSS_HP]
		cp			a, BOSS_PHASE2_HP + 1
		ld			a, BOSS_LAND_REST1
		jr			nc, ba_rest_set
		ld			a, 24			; phase 2 landing rest
	ba_rest_set:
		ld			[WK_BOSS_T], a
		; shockwave A runs toward the facing
		ld			a, [WK_BOSS_DIR]
		ld			[WK_WAVEA_DIR], a
		call		boss_wave_x
		ld			[WK_WAVEA_X], hl
		; phase 2: shockwave B runs the other way
		ld			a, [WK_BOSS_HP]
		cp			a, BOSS_PHASE2_HP + 1
		jr			nc, ba_se		; phase 1: one wave only
		ld			a, [WK_BOSS_DIR]
		xor			a, 1
		ld			[WK_WAVEB_DIR], a
		call		boss_wave_x
		ld			[WK_WAVEB_X], hl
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
		ld			de, ARENA_MIN_X - 15
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, uwa_off		; X + 16 <= arena left: out
		push		hl
		ld			de, 768
		or			a, a
		sbc			hl, de
		pop			hl
		jr			nc, uwa_off		; X >= 768: out
		ld			[WK_WAVEA_X], hl
		ld			a, [WK_INV_T]
		or			a, a
		jr			nz, uwave_b		; invincible: no hit
		ld			de, [WK_PLAYER_X]
		call		overlap_x16		; HL = wave left, DE = player left
		jr			nc, uwave_b
		ld			a, WAVE_Y
		call		overlap_y16
		jr			nc, uwave_b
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
		ld			de, ARENA_MIN_X - 15
		or			a, a
		sbc			hl, de
		pop			hl
		jr			c, uwb_off
		push		hl
		ld			de, 768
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
		ld			a, WAVE_Y
		call		overlap_y16
		ret			nc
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
		jr			z, ub_walk
		cp			a, 1
		jr			z, ub_windup
		cp			a, 2
		jr			z, ub_swing
		cp			a, 3
		jr			z, ub_rest
		call		boss_air		; state 4
		jr			ub_hits
	ub_walk:
		call		boss_walk
		jr			ub_hits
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
		jr			ub_hits
	ub_swing:
		ld			a, [WK_INV_T]
		or			a, a
		jr			nz, ub_swing_t	; invincible: the slash cannot hit
		call		boss_slash_box
		call		boss_box_hit
		jr			nc, ub_swing_t
		call		apply_damage
	ub_swing_t:
		ld			a, [WK_BOSS_T]
		dec			a
		ld			[WK_BOSS_T], a
		jr			nz, ub_hits
		ld			a, 3
		ld			[WK_BOSS_STATE], a	; rest
		ld			a, [WK_BOSS_HP]
		cp			a, BOSS_PHASE2_HP + 1
		ld			a, BOSS_REST1
		jr			nc, ub_rest_set
		ld			a, 20			; phase 2 rest
	ub_rest_set:
		ld			[WK_BOSS_T], a
		jr			ub_hits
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
		; gold += BOSS_GOLD, capped at GOLD_MAX
		ld			hl, [WK_GOLD]
		ld			de, BOSS_GOLD
		add			hl, de
		ld			de, GOLD_MAX + 1
		or			a, a
		sbc			hl, de
		jr			nc, ub_gold_cap	; reached 10000: cap
		ld			hl, [WK_GOLD]
		ld			de, BOSS_GOLD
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
		; facing right: distance must be +1..+DASH_TRIGGER
		ld			a, h
		or			a, a
		ret			nz				; >= 256 or negative (sign in H)
		ld			a, l
		or			a, a
		ret			z				; 0: overlapping, not "in front"
		cp			a, DASH_TRIGGER + 1
		ret			nc
		jr			dm_trigger
	dm_trig_l:
		; facing left: distance must be -1..-DASH_TRIGGER,
		; i.e. enemy X - player X in 1..DASH_TRIGGER
		ld			a, h
		cp			a, 0xFF
		ret			nz				; not a small negative
		ld			a, l
		cpl
		inc			a				; A = -(distance) = enemy - player
		or			a, a
		ret			z
		cp			a, DASH_TRIGGER + 1
		ret			nc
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
		ld			hl, DASH_SPEED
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
		ld			hl, DASH_SPEED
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
;	Segment table iterator.
;	in)  WK_Q_TBL = pointer to the current entry
;	out) carry set when an entry was decoded into WK_Q_SEGSTART /
;	     WK_Q_SEGTOP / WK_Q_SEGEND, WK_Q_TBL advanced to the next
;	     entry; carry clear at the end of the table.
; -----------------------------------------------------------------------------
		scope		sc_seg_next
seg_next::
		ld			hl, [WK_Q_TBL]
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			a, d
		cp			a, 0xFF
		jr			nz, sn_entry
		ld			a, e
		cp			a, 0xFF
		jr			nz, sn_entry
		xor			a, a			; end of table: carry clear
		ret
	sn_entry:
		ld			[WK_Q_SEGSTART], de
		ld			a, [hl]
		inc			hl
		ld			[WK_Q_SEGTOP], a
		ld			[WK_Q_TBL], hl	; -> next entry's start
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		ld			a, d
		cp			a, 0xFF
		jr			nz, sn_have_end
		ld			a, e
		cp			a, 0xFF
		jr			nz, sn_have_end
		ld			de, [WK_WORLD_W]
	sn_have_end:
		ld			[WK_Q_SEGEND], de
		scf
		ret
		endscope

; -----------------------------------------------------------------------------
;	Overlap test between the query range [WK_Q_X, WK_Q_X+16) and the
;	current segment [WK_Q_SEGSTART, WK_Q_SEGEND).
;	out) carry set on overlap.
; -----------------------------------------------------------------------------
		scope		sc_seg_overlap
seg_overlap::
		ld			hl, [WK_Q_X]
		ld			de, [WK_Q_SEGEND]
		or			a, a
		sbc			hl, de
		jr			nc, so_no		; QX >= segment end
		ld			hl, [WK_Q_X]
		ld			de, 16
		add			hl, de
		ld			de, [WK_Q_SEGSTART]
		or			a, a
		sbc			hl, de
		jr			z, so_no		; QX+16 == segment start
		jr			c, so_no		; QX+16 < segment start
		scf
		ret
	so_no:
		xor			a, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Top of the terrain segment containing a point.
;	in)  HL = world X of the point
;	out) A = segment top, WK_Q_SEGSTART / WK_Q_SEGEND = its span
; -----------------------------------------------------------------------------
		scope		sc_seg_top_at_point
seg_top_at_point::
		ld			[WK_T1], hl
		ld			hl, [WK_SEGPTR]
		ld			[WK_Q_TBL], hl
	stp_loop:
		call		seg_next
		jr			nc, stp_none
		ld			hl, [WK_T1]
		ld			de, [WK_Q_SEGSTART]
		or			a, a
		sbc			hl, de
		jr			c, stp_loop		; point < segment start
		ld			hl, [WK_T1]
		ld			de, [WK_Q_SEGEND]
		or			a, a
		sbc			hl, de
		jr			nc, stp_loop	; point >= segment end
		ld			a, [WK_Q_SEGTOP]
		ret
	stp_none:
		ld			a, GROUND_FEET	; unreachable; safest value
		ret
		endscope

; -----------------------------------------------------------------------------
;	Highest terrain top under the query range.
;	in)  WK_Q_X = range start (range is 16 dots wide)
;	out) WK_Q_TOP = minimum top among overlapped segments
; -----------------------------------------------------------------------------
		scope		sc_range_min_top
range_min_top::
		ld			hl, [WK_SEGPTR]
		ld			[WK_Q_TBL], hl
		ld			a, 0xFF
		ld			[WK_Q_TOP], a
	rmt_loop:
		call		seg_next
		ret			nc
		call		seg_overlap
		jr			nc, rmt_loop
		ld			a, [WK_Q_SEGTOP]
		ld			b, a
		ld			a, [WK_Q_TOP]
		cp			a, b
		jr			c, rmt_loop		; current min is higher (smaller)
		jr			z, rmt_loop
		ld			a, b
		ld			[WK_Q_TOP], a
		jr			rmt_loop
		endscope

; -----------------------------------------------------------------------------
;	Is any terrain segment under the query range exactly at WK_Q_FEET?
;	in)  WK_Q_X = range start, WK_Q_FEET = feet line
;	out) carry set when found.
; -----------------------------------------------------------------------------
		scope		sc_range_top_eq
range_top_eq::
		ld			hl, [WK_SEGPTR]
		ld			[WK_Q_TBL], hl
	rte_loop:
		call		seg_next
		jr			nc, rte_no
		call		seg_overlap
		jr			nc, rte_loop
		ld			a, [WK_Q_SEGTOP]
		ld			b, a
		ld			a, [WK_Q_FEET]
		cp			a, b
		jr			nz, rte_loop
		scf
		ret
	rte_no:
		xor			a, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Horizontal overlap test between the player and a building box.
;	in)  B = box x_left, C = box x_right (exclusive)
;	out) carry set if the player's x-range overlaps the box.
;	Boxes live at world X < 256, so a player at world X >= 256
;	never overlaps.
; -----------------------------------------------------------------------------
		scope		sc_player_overlaps_x16
player_overlaps_x16::
		ld			a, [WK_PLAYER_XH]
		or			a, a
		jr			nz, pox_no
		ld			a, [WK_PLAYER_X]
		cp			a, c			; player_left < right ?
		jr			nc, pox_no
		add			a, 16
		jr			c, pox_yes		; player_right >= 256 > left
		cp			a, b			; player_right > left ?
		jr			z, pox_no
		jr			c, pox_no
	pox_yes:
		scf
		ret
	pox_no:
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
;	WK_Q_NEW feet, over the player's current x-range. Candidates
;	are terrain segments and (in town) building boxes.
;	in)  WK_Q_X = player world X, WK_Q_OLD / WK_Q_NEW = feet lines
;	out) carry set and A = top when a surface was crossed.
; -----------------------------------------------------------------------------
		scope		sc_crossed_top
crossed_top::
		ld			a, 0xFF
		ld			[WK_Q_TOP], a
		ld			hl, [WK_SEGPTR]
		ld			[WK_Q_TBL], hl
	ct_tloop:
		call		seg_next
		jr			nc, ct_boxes
		call		seg_overlap
		jr			nc, ct_tloop
		call		ct_consider
		jr			ct_tloop
	ct_boxes:
		; building roofs are landing candidates in the town
		; only (M7: other areas have X < 256 too, so the area
		; check must come first)
		ld			a, [WK_AREA]
		or			a, a
		jr			nz, ct_done
		ld			a, [WK_PLAYER_XH]
		or			a, a
		jr			nz, ct_done
		ld			hl, box_table
	ct_bloop:
		ld			a, [hl]
		cp			a, 0xFF
		jr			z, ct_done
		inc			hl				; skip body left
		inc			hl				; skip body right
		ld			a, [hl]
		ld			b, a			; B = roof left
		inc			hl
		ld			a, [hl]
		ld			c, a			; C = roof right
		inc			hl
		ld			a, [hl]			; A = top
		inc			hl
		ld			[WK_Q_SEGTOP], a
		push		hl
		call		player_overlaps_x16
		pop			hl
		jr			nc, ct_bloop
		call		ct_consider
		jr			ct_bloop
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
;	Clamp a right-move candidate at building BODY sides (M3.1).
;	Only called when both the current and candidate world X are
;	below 256, so byte arithmetic is exact.
;	in/out) D = candidate X (byte)
; -----------------------------------------------------------------------------
		scope		sc_box_clamp_right
box_clamp_right::
		; At X >= 240 the player's right edge reaches 256 and the
		; player is already right of every box (all body rights
		; are <= 216): no approach or overlap is possible, so no
		; clamp can apply. This early return is also the M3.1
		; item-2 fix: without it, X + 16 wraps in 8 bits at
		; X = 252 (268 -> 12), false-matching box A's left edge
		; and freezing the player there ("invisible wall").
		ld			a, [WK_PLAYER_X]
		cp			a, 240
		ret			nc
		ld			hl, box_table
	box_loop:
		ld			a, [hl]
		cp			a, 0xFF
		ret			z
		ld			b, a			; B = body left
		inc			hl
		inc			hl
		inc			hl
		inc			hl
		ld			a, [hl]			; A = top
		inc			hl
		; feet below the roof top? (feet > top blocks)
		ld			e, a
		ld			a, [WK_PLAYER_Y]
		add			a, 16
		cp			a, e
		jr			c, box_loop		; feet < top: passes over
		jr			z, box_loop		; feet = top: standing on it
		; approaching from the left side? (X + 16 <= left)
		ld			a, [WK_PLAYER_X]
		add			a, 16
		cp			a, b
		jr			z, check_reach
		jr			nc, box_loop	; already overlapping: no clamp
	check_reach:
		; candidate reaches into the box? (candidate + 16 > left)
		ld			a, d
		add			a, 16
		cp			a, b
		jr			z, box_loop
		jr			c, box_loop
		; clamp: candidate = left - 16
		ld			a, b
		sub			a, 16
		ld			d, a
		jr			box_loop
		endscope

; -----------------------------------------------------------------------------
;	Clamp a left-move candidate at building BODY sides (M3.1).
;	in/out) D = candidate X (byte)
; -----------------------------------------------------------------------------
		scope		sc_box_clamp_left
box_clamp_left::
		ld			hl, box_table
	box_loop:
		ld			a, [hl]
		cp			a, 0xFF
		ret			z
		inc			hl				; skip body left
		ld			a, [hl]			; A = body right
		ld			c, a			; C = body right
		inc			hl
		inc			hl
		inc			hl
		ld			a, [hl]			; A = top
		inc			hl
		ld			e, a
		ld			a, [WK_PLAYER_Y]
		add			a, 16
		cp			a, e
		jr			c, box_loop
		jr			z, box_loop
		; approaching from the right side? (X >= right)
		ld			a, [WK_PLAYER_X]
		cp			a, c
		jr			c, box_loop		; X < right: overlapping, no clamp
		; candidate enters the box? (candidate < right)
		ld			a, d
		cp			a, c
		jr			nc, box_loop
		; clamp: candidate = right
		ld			d, c
		jr			box_loop
		endscope

; -----------------------------------------------------------------------------
;	Try to move right by PLAYER_SPEED in world coordinates,
;	stopping at the area end, at building sides (town) and at
;	terrain steps that are too high to walk up. At the east
;	edge of areas 0-2 the move instead requests an area exit
;	(WK_EXIT = 1; update_player performs the switch).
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
		cp			a, AREA_COUNT - 1
		ret			nc				; last area: the edge is a wall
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
		; building clamp, town area only, fully inside X < 256
		ld			a, [WK_AREA]
		or			a, a
		jr			nz, terrain_check
		ld			a, [WK_PLAYER_XH]
		or			a, a
		jr			nz, terrain_check
		ld			a, [WK_CAND + 1]
		or			a, a
		jr			nz, terrain_check
		ld			a, [WK_CAND]
		ld			d, a
		call		box_clamp_right
		ld			a, d
		ld			[WK_CAND], a
	terrain_check:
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
		; too high: clamp at the segment boundary
		ld			hl, [WK_Q_SEGSTART]
		ld			de, 16
		or			a, a
		sbc			hl, de
		ld			[WK_CAND], hl
	store_x:
		; M8: while the boss fight runs, the arena is sealed
		ld			a, [WK_BOSS_ACT]
		cp			a, 1
		jr			nz, sx_store
		ld			hl, [WK_CAND]
		ld			de, ARENA_MAX_X
		or			a, a
		sbc			hl, de
		jr			c, sx_store		; candidate below the seal: fine
		jr			z, sx_store
		ld			hl, ARENA_MAX_X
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
		ld			a, 2
		ld			[WK_EXIT], a
		ret
	tml_move:
		; candidate = world X - PLAYER_SPEED (world X is always
		; even, so this never underflows when world X > 0)
		dec			hl
		dec			hl
		ld			[WK_CAND], hl
		; building clamp, town area only, fully inside X < 256
		ld			a, [WK_AREA]
		or			a, a
		jr			nz, terrain_check
		ld			a, [WK_PLAYER_XH]
		or			a, a
		jr			nz, terrain_check
		ld			a, [WK_CAND + 1]
		or			a, a
		jr			nz, terrain_check
		ld			a, [WK_CAND]
		ld			d, a
		call		box_clamp_left
		ld			a, d
		ld			[WK_CAND], a
	terrain_check:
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
		; too high: clamp at the segment end
		ld			hl, [WK_Q_SEGEND]
		ld			[WK_CAND], hl
	store_x:
		; M8: while the boss fight runs, the arena is sealed
		ld			a, [WK_BOSS_ACT]
		cp			a, 1
		jr			nz, sx_store
		ld			hl, [WK_CAND]
		ld			de, ARENA_MIN_X
		or			a, a
		sbc			hl, de
		jr			nc, sx_store	; candidate at/above the seal: fine
		ld			hl, ARENA_MIN_X
		ld			[WK_CAND], hl
	sx_store:
		ld			hl, [WK_CAND]
		ld			[WK_PLAYER_X], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Support test: is the player standing on terrain or on a roof?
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
		jr			nc, check_boxes
		ld			a, 1
		ret
	check_boxes:
		ld			a, [WK_AREA]	; roofs exist in the town only (M7)
		or			a, a
		jr			nz, not_supported
		ld			a, [WK_PLAYER_XH]
		or			a, a
		jr			nz, not_supported
		ld			hl, box_table
	box_loop:
		ld			a, [hl]
		cp			a, 0xFF
		jr			z, not_supported
		inc			hl				; skip body left
		inc			hl				; skip body right
		ld			a, [hl]
		ld			b, a			; B = roof left
		inc			hl
		ld			a, [hl]
		ld			c, a			; C = roof right
		inc			hl
		ld			a, [hl]			; A = top
		inc			hl
		ld			d, a			; D = top
		ld			a, [WK_Q_FEET]
		cp			a, d
		jr			nz, box_loop
		push		hl
		call		player_overlaps_x16
		pop			hl
		jr			nc, box_loop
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

		; --- sword attack (M4) ---
		; The swing lasts ATK_FRAMES frames. While it runs,
		; walking and turning are locked (jumping stays free),
		; which keeps the sword box on the side it started on.
		ld			a, [WK_ATK_T]
		or			a, a
		jr			z, atk_trigger
		dec			a
		ld			[WK_ATK_T], a
		jr			nz, check_jump	; mid-swing: movement locked
	atk_trigger:
		; M6: no swing from the still-held title confirm key
		ld			a, [WK_INHIBIT]
		or			a, a
		jr			nz, atk_ready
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
		jr			z, atk_ready
	atk_start:
		ld			a, ATK_FRAMES
		ld			[WK_ATK_T], a
		ld			a, SE_SWING
		call		se_start
		jr			check_jump		; the swing starts out locked
	atk_ready:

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
		; the frame's physics settled. ---
		ld			a, [WK_EXIT]
		or			a, a
		ret			z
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
		scope		sc_do_transition
do_transition::
		ld			a, [WK_EXIT]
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
	dt_common:
		ld			a, GROUND_Y
		ld			[WK_PLAYER_Y], a
		xor			a, a
		ld			[WK_PLAYER_VY], a
		ld			[WK_ATK_T], a
		ld			[WK_EXIT], a
		ld			a, 1
		ld			[WK_ON_GROUND], a
		jp			reset_ring_current
		endscope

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
		ld			e, 0x00			; pattern PX0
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
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl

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
		jr			z, es_shop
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
		jr			nz, es_hide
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
		ld			e, WAVE_TILE
		ld			a, WAVE_Y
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
		ld			e, WAVE_TILE
		ld			a, WAVE_Y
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

		; --- plane 25: innkeeper NPC (M5), town area only (M7) ---
		ld			a, [WK_AREA]
		or			a, a
		jr			nz, npc_hide2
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

		; --- plane 26: terminator ---
		ld			hl, [WK_T2]
		ld			a, 216
		ld			b, 0
		ld			c, 0
		ld			d, 0
		ld			e, 0
		call		emit_plane

		; --- copy the buffer to the attribute table ---
		ld			hl, VRAM_SAT3
		call		vram_write_addr
		ld			hl, WK_SATBUF
		ld			bc, (216 << 8) | IO_VDP_PORT0
		otir
		ret
		endscope

; -----------------------------------------------------------------------------
;	Palette data: per color, byte0 = 0RRR0BBB, byte1 = 00000GGG.
; -----------------------------------------------------------------------------
palette_data::
		defb		0x00, 0x00		; 0 transparent
		defb		0x00, 0x00		; 1 black
		defb		0x51, 0x02		; 2 soil      (5,2,1)
		defb		0x22, 0x05		; 3 grass     (2,5,2)
		defb		0x37, 0x05		; 4 sky low   (3,5,7)
		defb		0x16, 0x03		; 5 sky high  (1,3,6)
		defb		0x77, 0x07		; 6 white
		defb		0x72, 0x05		; 7 roof      (7,5,2)
		defb		0x61, 0x03		; 8 wall dark (6,3,1)
		defb		0x74, 0x06		; 9 wall      (7,6,4)
		defb		0x72, 0x02		; 10 accent   (7,2,2)
		defb		0x25, 0x02		; 11 clothes  (2,2,5)
		defb		0x75, 0x06		; 12 skin     (7,6,5)
		defb		0x44, 0x04		; 13 gray
		defb		0x72, 0x07		; 14 sun/window (7,7,2)
		defb		0x55, 0x05		; 15 light gray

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
		call		msg_restore
		ld			a, SE_TALK
		call		se_start
		ret
		endscope

; -----------------------------------------------------------------------------
;	Byte-aligned ring position of the window's left edge.
;	out) DE = (camera mod 512) with the low bit cleared
; -----------------------------------------------------------------------------
		scope		sc_msg_ring_start
msg_ring_start::
		ld			hl, [WK_CAMX]
		ld			a, l
		and			a, 0xFE
		ld			e, a
		ld			a, h
		and			a, 0x01
		ld			d, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	VRAM address of a byte in the scroll ring.
;	in)  HL = ring dot position (0-511, even), A = Y (0-211)
;	out) HL = VRAM address (page 0 base 0x0000, page 1 base 0x8000)
; -----------------------------------------------------------------------------
		scope		sc_msg_row_addr
msg_row_addr::
		ld			e, a			; E = Y
		ld			a, h
		and			a, 0x01
		ld			d, a			; D = page (0/1)
		ld			a, l
		srl			a				; byte offset inside the row
		ld			c, a
		ld			h, e
		ld			l, 0
		srl			h
		rr			l				; HL = Y * 128
		ld			a, l
		add			a, c
		ld			l, a			; HL += byte offset (cannot carry)
		ld			a, d
		or			a, a
		ret			z
		ld			a, h
		add			a, 0x80			; page 1 base
		ld			h, a
		ret
		endscope

; -----------------------------------------------------------------------------
;	Write a byte run into the scroll ring.
;	in)  HL = source, B = byte count (1-129), DE = ring dot
;	     position of the first byte (even, 0-511), A = Y.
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
		; bytes left in this page from the ring position
		ld			hl, [WK_MSG_RING]
		ld			a, l
		srl			a				; (position in page) / 2
		ld			c, a
		ld			a, 128
		sub			a, c			; A = bytes to the page end
		ld			b, a
		ld			a, [WK_MSG_CNT]
		cp			a, b
		jr			c, mwr_len		; count < to-end: segment = count
		jr			z, mwr_len		; equal: segment = count
		ld			a, b			; segment = to-end
	mwr_len:
		ld			[WK_MSG_SEG], a
		ld			hl, [WK_MSG_RING]
		ld			a, [WK_MSG_Y]
		call		msg_row_addr
		call		vram_write_addr
		ld			hl, [WK_MSG_SRC]
		ld			a, [WK_MSG_SEG]
		ld			b, a
		ld			c, IO_VDP_PORT0
		otir
		ld			[WK_MSG_SRC], hl
		; ring position += segment * 2 (mod 512)
		ld			a, [WK_MSG_SEG]
		ld			l, a
		ld			h, 0
		add			hl, hl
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
;	Fill one message-window row with a constant byte.
;	in)  A = Y, C = fill byte. The row covers the whole window
;	width [camera, camera + 256); when the camera is odd, the
;	byte-aligned run also touches the dot just left of the
;	window and the dot just right of it. Both are outside the
;	display, and msg_restore redraws the affected chunks, so
;	no world content is lost.
; -----------------------------------------------------------------------------
		scope		sc_msg_fill_row
msg_fill_row::
		ld			[WK_MSG_Y], a
		ld			hl, WK_MSGBUF
		ld			b, 129
	mfr_fill:
		ld			[hl], c
		inc			hl
		djnz		mfr_fill
		call		msg_ring_start	; DE = ring start (byte aligned)
		ld			a, [WK_CAMX]
		and			a, 0x01			; camera parity
		add			a, 128
		ld			b, a			; count = 128 + parity
		ld			hl, WK_MSGBUF
		ld			a, [WK_MSG_Y]
		jp			msg_write_run
		endscope

; -----------------------------------------------------------------------------
;	Build one text row into WK_MSGBUF (109 bytes).
;	in)  D = glyph row (0-7). The buffer covers the ring dots
;	TB..TB+217, where TB is the byte-aligned ring position of
;	the first text dot; glyph dots are color 6 on color 1.
; -----------------------------------------------------------------------------
		scope		sc_msg_build_text_row
msg_build_text_row::
		ld			a, d
		ld			[WK_MSG_ROW], a
		ld			hl, WK_MSGBUF
		ld			b, 109
		ld			a, 0x11
	mb_fill:
		ld			[hl], a
		inc			hl
		djnz		mb_fill
		; base offset = (camera + MSG_TXT_X) bit 0
		ld			hl, [WK_CAMX]
		ld			de, MSG_TXT_X
		add			hl, de
		ld			a, l
		and			a, 0x01
		ld			[WK_MSG_OFF], a
		ld			hl, [WK_MSG_TEXT]	; M6: text chosen by the opener
		ld			[WK_MSG_TPTR], hl
		xor			a, a
		ld			[WK_MSG_CI], a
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
		; dot position of this character's left edge
		ld			a, [WK_MSG_CI]
		add			a, a
		add			a, a
		add			a, a			; * 8
		ld			b, a
		ld			a, [WK_MSG_OFF]
		add			a, b
		ld			[WK_MSG_POS], a
		ld			a, [WK_MSG_GLYPH]
		ld			c, a			; C = glyph bits, consumed from bit7
		ld			b, 8
	mb_dot:
		rl			c				; next dot into carry
		jr			nc, mb_next
		push		bc
		ld			a, [WK_MSG_POS]
		ld			c, a			; C bit0 = nibble select
		srl			a				; byte index = position / 2
		ld			e, a
		ld			d, 0
		ld			hl, WK_MSGBUF
		add			hl, de
		bit			0, c
		jr			nz, mb_low
		ld			a, [hl]
		and			a, 0x0F
		or			a, 0x60			; high nibble = color 6
		ld			[hl], a
		jr			mb_plotted
	mb_low:
		ld			a, [hl]
		and			a, 0xF0
		or			a, 0x06			; low nibble = color 6
		ld			[hl], a
	mb_plotted:
		pop			bc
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
		; window body: color 1 on all rows
		ld			b, MSG_BOX_H
		ld			d, MSG_BOX_Y
	md_rows:
		push		bc
		push		de
		ld			a, d
		ld			c, 0x11
		call		msg_fill_row
		pop			de
		pop			bc
		inc			d
		djnz		md_rows
		; top and bottom border rows: color 6
		ld			a, MSG_BOX_Y
		ld			c, 0x66
		call		msg_fill_row
		ld			a, MSG_BOX_Y + MSG_BOX_H - 1
		ld			c, 0x66
		call		msg_fill_row
		; side border byte values depend on the camera parity:
		; the white dot must land exactly on the window's first
		; and last dot (the byte neighbour outside the window
		; is redrawn by msg_restore later).
		ld			hl, [WK_CAMX]
		ld			a, l
		and			a, 0x01
		jr			nz, md_odd
		ld			a, 0x61
		ld			[WK_MSG_EBYTE], a
		ld			a, 0x16
		ld			[WK_MSG_EBYTE2], a
		jr			md_edges
	md_odd:
		ld			a, 0x16
		ld			[WK_MSG_EBYTE], a
		ld			a, 0x61
		ld			[WK_MSG_EBYTE2], a
	md_edges:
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
		; right edge byte: ring position of the run's last byte
		call		msg_ring_start	; DE = ring start
		push		de
		ld			hl, [WK_CAMX]
		ld			a, l
		and			a, 0x01
		add			a, 127			; byte count - 1
		ld			l, a
		ld			h, 0
		add			hl, hl			; HL = dot offset of the last byte
		pop			de
		ex			de, hl
		add			hl, de
		ld			a, h
		and			a, 0x01
		ld			h, a
		ex			de, hl			; DE = last byte ring position
		ld			hl, WK_MSG_EBYTE2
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
		ld			a, l
		and			a, 0xFE
		ld			e, a
		ld			a, h
		and			a, 0x01
		ld			d, a			; DE = byte-aligned text ring start
		ld			hl, WK_MSGBUF
		ld			b, 109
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
		ld			hl, se_table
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
		ld			b, 18			; +12..+29 reserved, zero-filled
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
		ret			nc				; cursor reached TO
		ld			hl, [WK_T1]
		push		hl
		call		draw_chunk
		pop			hl
		ld			de, 64
		add			hl, de
		ld			[WK_T1], hl
		jr			rrc_loop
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
	sg_common:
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
;	Draw the title picture: the HMMV backdrop (title_fill),
;	the game name in double-size font glyphs, and the menu
;	lines in normal size (CONTINUE only with a valid save,
;	CLEARED! only with the clear flag set).
; -----------------------------------------------------------------------------
		scope		sc_title_draw
title_draw::
		ld			hl, title_rects
		call		title_fill
		ld			hl, title_str
		ld			a, 28			; y
		ld			b, 40			; x
		ld			c, 14			; color
		ld			d, 0x55			; background byte (upper sky)
		call		tt_text2x
		ld			hl, menu_new_str
		ld			a, 118
		ld			b, 96
		ld			c, 6
		ld			d, 0x11			; background byte (menu box)
		call		tt_text1x
		ld			a, [WK_SAVE_OK]
		or			a, a
		jr			z, td_clear
		ld			hl, menu_cont_str
		ld			a, 134
		ld			b, 96
		ld			c, 6
		ld			d, 0x11
		call		tt_text1x
	td_clear:
		ld			a, [WK_SAVE_CLEAR]
		or			a, a
		jr			z, td_ver
		ld			hl, clear_str
		ld			a, 158
		ld			b, 96
		ld			c, 14
		ld			d, 0x44			; background byte (lower sky)
		call		tt_text1x
	td_ver:
		ld			hl, ver_str
		ld			a, 196			; y (over the soil strip)
		ld			b, 192			; x
		ld			c, 14			; color
		ld			d, 0x22			; background byte (soil)
		call		tt_text1x
		ret
		endscope

		scope		sc_tt_text1x
tt_text1x::
		push		af
		ld			a, 1
		ld			[WK_TXT_SCALE], a
		pop			af
		jr			tt_text
		endscope

		scope		sc_tt_text2x
tt_text2x::
		push		af
		ld			a, 2
		ld			[WK_TXT_SCALE], a
		pop			af
		jr			tt_text
		endscope

; -----------------------------------------------------------------------------
;	Draw one string with the message font (msg_font), in
;	normal size (tt_text1x) or double size (tt_text2x).
;	In) HL = string, A = y of the top glyph row, B = x dot,
;	    C = color nibble, D = background byte (both nibbles).
;	Only the string's own byte range is uploaded, over the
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
		; byte range: from x/2 to (x + chars*8*scale)/2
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
		ld			a, [WK_MSG_OFF]
		add			a, b
		srl			a				; end byte (exclusive)
		ld			c, a
		ld			a, [WK_MSG_OFF]
		srl			a
		ld			[WK_MSG_SEG], a	; first byte
		ld			b, a
		ld			a, c
		sub			a, b
		ld			[WK_MSG_CNT], a	; byte count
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
;	(background byte everywhere, color nibbles where the
;	glyphs have pixels; doubled horizontally at scale 2).
;	In) D = glyph row (0-7).
; -----------------------------------------------------------------------------
		scope		sc_tt_build_row
tt_build_row::
		ld			a, d
		ld			[WK_MSG_ROW], a
		ld			hl, WK_MSGBUF
		ld			b, 128
		ld			a, [WK_TXT_BG]
	tb_fill:
		ld			[hl], a
		inc			hl
		djnz		tb_fill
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
;	Plot one dot of WK_TXT_COL at dot WK_MSG_POS in WK_MSGBUF.
; -----------------------------------------------------------------------------
		scope		sc_tt_plot
tt_plot::
		ld			a, [WK_MSG_POS]
		ld			c, a
		srl			a
		ld			e, a
		ld			d, 0
		ld			hl, WK_MSGBUF
		add			hl, de
		bit			0, c
		jr			nz, tp_low
		ld			a, [WK_TXT_COL]
		add			a, a
		add			a, a
		add			a, a
		add			a, a			; color << 4
		ld			c, a
		ld			a, [hl]
		and			a, 0x0F
		or			a, c
		ld			[hl], a
		ret
	tp_low:
		ld			a, [hl]
		and			a, 0xF0
		ld			c, a
		ld			a, [WK_TXT_COL]
		or			a, c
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
		ld			h, a
		srl			h
		rr			l				; HL = line * 128
		ld			a, [WK_MSG_SEG]
		ld			e, a
		ld			d, 0
		add			hl, de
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
;	Fill a page-0 backdrop with HMMV rectangles from a rect
;	table (same 12-byte record format as the world rectangle
;	table). In) HL = the table (title_rects / ending_rects).
; -----------------------------------------------------------------------------
		scope		sc_title_fill
title_fill::
		ld			[WK_TBLPTR], hl
	tf_loop:
		ld			hl, [WK_TBLPTR]
		ld			a, [hl]
		cp			a, 0xFF
		ret			z
		inc			hl
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_T1], de		; DX
		ld			a, [hl]
		ld			[WK_R_RY], a	; DY (low byte)
		inc			hl
		inc			hl
		ld			e, [hl]
		inc			hl
		ld			d, [hl]
		inc			hl
		ld			[WK_T2], de		; NX
		ld			a, [hl]
		ld			[WK_R_RH], a	; NY (low byte)
		inc			hl
		inc			hl
		ld			a, [hl]
		ld			[WK_R_COL], a	; color
		inc			hl
		inc			hl				; skip ARG
		inc			hl				; skip CMD
		ld			[WK_TBLPTR], hl
		; HMMV block (same byte layout as draw_slice)
		ld			hl, WK_CMDBUF
		ld			a, [WK_T1]
		ld			[hl], a
		inc			hl
		ld			a, [WK_T1 + 1]
		ld			[hl], a
		inc			hl
		ld			a, [WK_R_RY]
		ld			[hl], a
		inc			hl
		xor			a, a			; DY high = page 0
		ld			[hl], a
		inc			hl
		ld			a, [WK_T2]
		ld			[hl], a
		inc			hl
		ld			a, [WK_T2 + 1]
		ld			[hl], a
		inc			hl
		ld			a, [WK_R_RH]
		ld			[hl], a
		inc			hl
		xor			a, a			; NY high
		ld			[hl], a
		inc			hl
		ld			a, [WK_R_COL]
		ld			[hl], a
		inc			hl
		xor			a, a			; ARG
		ld			[hl], a
		inc			hl
		ld			a, 0xC0			; CMD = HMMV
		ld			[hl], a
		ld			a, 36
		ld			b, 17
		call		vdp_wreg
		ld			hl, WK_CMDBUF
		ld			bc, (11 << 8) | IO_VDP_PORT3
		otir
		call		wait_cmd
		jr			tf_loop
		endscope

; -----------------------------------------------------------------------------
;	Title screen sprites: the hero (plane 0), the sword
;	cursor next to the selected menu line (plane 1), an
;	enemy facing the hero (plane 2), the innkeeper (plane
;	14), everything else hidden, terminator on plane 15.
; -----------------------------------------------------------------------------
		scope		sc_title_sprites
title_sprites::
		ld			hl, WK_SATBUF
		ld			[WK_T2], hl
		; plane 0: hero
		ld			a, GROUND_Y
		ld			b, 0x00
		ld			c, 32
		ld			d, 0
		ld			e, 0x00			; PX0
		call		ts_emit
		; plane 1: sword cursor at the selected line
		ld			a, [WK_TSEL]
		add			a, a
		add			a, a
		add			a, a
		add			a, a			; * 16
		add			a, 113			; line y - 5
		ld			b, 0x00
		ld			c, 76
		ld			d, 0
		ld			e, 0x01			; PX1
		call		ts_emit
		; plane 2: enemy, mirrored to face left
		ld			a, GROUND_Y
		ld			b, 0x10			; RVX
		ld			c, 208
		ld			d, 0
		ld			e, 0x02			; PX2
		call		ts_emit
		; planes 3-13: hidden
		ld			a, 11
		ld			[WK_EN_I], a
	ts_hide:
		ld			a, HIDE_Y
		ld			b, 0x00
		ld			c, 0
		ld			d, 0
		ld			e, 0x02
		call		ts_emit
		ld			a, [WK_EN_I]
		dec			a
		ld			[WK_EN_I], a
		jr			nz, ts_hide
		; plane 14: innkeeper (left of centre, so it never
		; covers the CLEARED! badge under the menu box)
		ld			a, GROUND_Y
		ld			b, 0x00
		ld			c, 56
		ld			d, 0
		ld			e, 0x0F			; PX15
		call		ts_emit
		; plane 15: terminator
		ld			a, 216
		ld			b, 0x00
		ld			c, 0
		ld			d, 0
		ld			e, 0x00
		call		ts_emit
		; upload the table
		ld			hl, VRAM_SAT3
		call		vram_write_addr
		ld			hl, WK_SATBUF
		ld			bc, (128 << 8) | IO_VDP_PORT0
		otir
		ret
	ts_emit:
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		ret
		endscope


; -----------------------------------------------------------------------------
;	M8: the ending. start_ending switches WK_STATE to 2 and
;	draws the dawn picture on page 0 (the title's method: HMMV
;	rectangles plus tt_text lines, camera at 0). The hero and
;	the innkeeper stand on the quay with the Astra Orb
;	bobbing between them (ending_sprites). A fresh SPACE / X
;	press (or joystick trigger A) returns to the title
;	screen, where the CLEARED! badge now shows.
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
		ld			hl, ending_rects
		call		title_fill
		ld			hl, end_str_title
		ld			a, 34
		ld			b, 72
		ld			c, 14
		ld			d, 0x55			; background: high dawn band
		call		tt_text2x
		ld			hl, end_str_1
		ld			a, 84
		ld			b, 20
		ld			c, 6
		ld			d, 0x44			; background: low dawn band
		call		tt_text1x
		ld			hl, end_str_2
		ld			a, 100
		ld			b, 28
		ld			c, 6
		ld			d, 0x44
		call		tt_text1x
		ld			hl, end_str_3
		ld			a, 116
		ld			b, 20
		ld			c, 6
		ld			d, 0x44
		call		tt_text1x
		ld			hl, end_str_4
		ld			a, 132
		ld			b, 28
		ld			c, 6
		ld			d, 0x88			; background: harbour band
		call		tt_text1x
		ld			hl, end_str_5
		ld			a, 148
		ld			b, 20
		ld			c, 6
		ld			d, 0x88
		call		tt_text1x
		ld			hl, end_str_press
		ld			a, 176
		ld			b, 84
		ld			c, 14
		ld			d, 0x11			; background: the quay
		call		tt_text1x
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
;	Ending screen sprites: the hero (plane 0), the Astra Orb
;	bobbing gently (plane 1), the innkeeper (plane 2) and
;	the terminator (plane 3), uploaded directly like the
;	title's table.
; -----------------------------------------------------------------------------
		scope		sc_ending_sprites
ending_sprites::
		ld			hl, WK_SATBUF
		ld			[WK_T2], hl
		; plane 0: the hero, facing right toward the orb
		ld			a, GROUND_Y
		ld			b, 0x00
		ld			c, 96
		ld			d, 0
		ld			e, 0x00			; PX0
		call		es_emit
		; plane 1: the Astra Orb, bobbing with the frame counter
		ld			a, [WK_FRAME]
		and			a, 0x20
		jr			z, es_orb_hi
		ld			a, 140
		jr			es_orb
	es_orb_hi:
		ld			a, 136
	es_orb:
		ld			b, 0x00
		ld			c, 124
		ld			d, 0
		ld			e, ORB_TILE
		call		es_emit
		; plane 2: the innkeeper
		ld			a, GROUND_Y
		ld			b, 0x00
		ld			c, 152
		ld			d, 0
		ld			e, NPC_TILE		; PX15
		call		es_emit
		; plane 3: terminator
		ld			a, 216
		ld			b, 0x00
		ld			c, 0
		ld			d, 0
		ld			e, 0x00
		call		es_emit
		; upload the table (4 planes = 32 bytes)
		ld			hl, VRAM_SAT3
		call		vram_write_addr
		ld			hl, WK_SATBUF
		ld			bc, (32 << 8) | IO_VDP_PORT0
		otir
		ret
	es_emit:
		ld			hl, [WK_T2]
		call		emit_plane
		ld			[WK_T2], hl
		ret
		endscope

; -----------------------------------------------------------------------------
;	Ending texts (M8). All lines use glyphs defined in
;	msg_font (0x20-0x5A) and are original.
; -----------------------------------------------------------------------------
end_str_title::
		defb		"THE END", 0
end_str_1::
		defb		"VALG THE SHADOW EATER FELL.", 0
end_str_2::
		defb		"RIO BROUGHT THE ASTRA ORB", 0
end_str_3::
		defb		"BACK TO THE TOWN OF SERENA.", 0
end_str_4::
		defb		"THE LIGHTS CAME ON AGAIN,", 0
end_str_5::
		defb		"ONE BY ONE OVER THE HARBOR.", 0
end_str_press::
		defb		"PRESS SPACE", 0

; -----------------------------------------------------------------------------
;	Ending backdrop rectangles: flag, DX, DY, NX, NY (words),
;	color byte, ARG, CMD -- the title table's record format.
; -----------------------------------------------------------------------------
ending_rects::
		defb		0
		defw		0, 0, 256, 64
		defb		0x55, 0, 0xC0		; dawn sky, high band
		defb		0
		defw		0, 64, 256, 64
		defb		0x44, 0, 0xC0		; dawn sky, low band
		defb		0
		defw		0, 128, 256, 40
		defb		0x88, 0, 0xC0		; the brightening harbour
		defb		0
		defw		0, 168, 256, 44
		defb		0x11, 0, 0xC0		; the dark quay
		defb		0
		defw		196, 18, 28, 28
		defb		0xEE, 0, 0xC0		; the rising sun
		defb		0
		defw		1, 62, 20, 10
		defb		0x11, 0, 0xC0		; tower silhouette, battlements
		defb		0
		defw		4, 72, 14, 96
		defb		0x11, 0, 0xC0		; tower silhouette
		defb		0
		defw		24, 184, 6, 8
		defb		0xEE, 0, 0xC0		; a lit window
		defb		0
		defw		120, 192, 6, 8
		defb		0xEE, 0, 0xC0		; another window
		defb		0
		defw		226, 184, 6, 8
		defb		0xEE, 0, 0xC0		; another window
		defb		0
		defw		150, 198, 60, 4
		defb		0x44, 0, 0xC0		; light on the water
		defb		0xFF


; -----------------------------------------------------------------------------
;	Message texts (M6): the inn lines depend on the save
;	outcome (SPEC2 section 4.2); the SRAM-less case keeps the
;	M5 line (msg_text below). All lines use glyphs defined in
;	msg_font (0x20-0x5A) and fit the 27-character window.
; -----------------------------------------------------------------------------
msg_text_healed::
		defb		"HEALED! RECORD SAVED.", 0
msg_text_saved::
		defb		"RECORD SAVED. TAKE CARE!", 0
msg_text_denied::
		defb		"NO GOLD... RECORD SAVED.", 0
msg_text_dead::
		defb		"DOWN! SPACE:TOWN X:TITLE", 0
msg_text_boss::
		defb		"VALG: THE ORB IS MINE NOW!", 0
msg_text_quiet::
		defb		"THE TOWER IS QUIET NOW.", 0
; Shop lines (M9): one line per state, each with its price
; and the buy key (the window holds a single line). All use
; glyphs defined in msg_font and fit the 27-character window.
shop_txt_sw2::
		defb		"SWORD LV2: 100G. SPC:BUY", 0
shop_txt_sw3::
		defb		"SWORD LV3: 300G. SPC:BUY", 0
shop_txt_sw4::
		defb		"SWORD LV4: 800G. SPC:BUY", 0
shop_txt_swmax::
		defb		"SWORD LV4: MAX LEVEL.", 0
shop_txt_herb::
		defb		"LIFE HERB: 150G. SPC:BUY", 0
shop_txt_herbmax::
		defb		"LIFE HERB: HP IS MAX.", 0
shop_txt_deny::
		defb		"NOT ENOUGH GOLD.", 0
title_str::
		defb		"ASTRA SWORD", 0
menu_new_str::
		defb		"NEW GAME", 0
menu_cont_str::
		defb		"CONTINUE", 0
clear_str::
		defb		"CLEARED!", 0
ver_str::
		defb		"VER 1.1", 0

; -----------------------------------------------------------------------------
;	Title backdrop rectangles: flag, DX, DY, NX, NY (words),
;	color byte, ARG, CMD -- the world table's record format.
; -----------------------------------------------------------------------------
title_rects::
		defb		0
		defw		0, 0, 256, 100
		defb		0x55, 0, 0xC0		; upper sky
		defb		0
		defw		0, 100, 256, 68
		defb		0x44, 0, 0xC0		; lower sky
		defb		0
		defw		204, 14, 24, 24
		defb		0xEE, 0, 0xC0		; sun
		defb		0
		defw		28, 22, 32, 8
		defb		0x66, 0, 0xC0		; cloud
		defb		0
		defw		150, 40, 24, 8
		defb		0x66, 0, 0xC0		; cloud
		defb		0
		defw		24, 104, 48, 64
		defb		0x99, 0, 0xC0		; house A body
		defb		0
		defw		20, 96, 56, 10
		defb		0x77, 0, 0xC0		; house A roof
		defb		0
		defw		36, 120, 8, 10
		defb		0xEE, 0, 0xC0		; house A window
		defb		0
		defw		52, 120, 8, 10
		defb		0xEE, 0, 0xC0		; house A window
		defb		0
		defw		41, 144, 10, 24
		defb		0x88, 0, 0xC0		; house A door
		defb		0
		defw		184, 96, 56, 72
		defb		0x88, 0, 0xC0		; house C body
		defb		0
		defw		180, 88, 64, 10
		defb		0x77, 0, 0xC0		; house C roof
		defb		0
		defw		196, 112, 8, 10
		defb		0xEE, 0, 0xC0		; house C window
		defb		0
		defw		216, 112, 8, 10
		defb		0xEE, 0, 0xC0		; house C window
		defb		0
		defw		206, 136, 8, 10
		defb		0xEE, 0, 0xC0		; house C window
		defb		0
		defw		84, 110, 88, 40
		defb		0x11, 0, 0xC0		; menu box
		defb		0
		defw		0, 168, 256, 8
		defb		0x33, 0, 0xC0		; grass strip
		defb		0
		defw		0, 176, 256, 36
		defb		0x22, 0, 0xC0		; soil
		defb		0xFF

; -----------------------------------------------------------------------------
;	Message text (M5): the inn's fixed one line (SPEC section 1).
; -----------------------------------------------------------------------------
msg_text::
		defb		"ASTRA INN: 10G FOR FULL HP!", 0

; -----------------------------------------------------------------------------
;	Message font (M5): 8x8 dots per glyph, 1 bit per dot
;	(bit7 = leftmost), for characters 0x20-0x5A. Glyphs not
;	listed in the generator are blank.
; -----------------------------------------------------------------------------
msg_font::
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; ' ' (0x20)
		defb		0x00, 0x18, 0x18, 0x18, 0x18, 0x18, 0x00, 0x18	; '!' (0x21)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '"' (0x22)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '#' (0x23)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '$' (0x24)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '%' (0x25)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '&' (0x26)
		defb		0x18, 0x18, 0x30, 0x00, 0x00, 0x00, 0x00, 0x00	; 0x27 (0x27)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '(' (0x28)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; ')' (0x29)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '*' (0x2A)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '+' (0x2B)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x18, 0x18, 0x30	; ',' (0x2C)
		defb		0x00, 0x00, 0x00, 0x3E, 0x3E, 0x00, 0x00, 0x00	; '-' (0x2D)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x18, 0x18	; '.' (0x2E)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '/' (0x2F)
		defb		0x3C, 0x42, 0x46, 0x4A, 0x52, 0x62, 0x42, 0x3C	; '0' (0x30)
		defb		0x08, 0x18, 0x28, 0x08, 0x08, 0x08, 0x08, 0x3E	; '1' (0x31)
		defb		0x3C, 0x42, 0x02, 0x04, 0x08, 0x10, 0x20, 0x7E	; '2' (0x32)
		defb		0x3C, 0x42, 0x02, 0x1C, 0x02, 0x02, 0x42, 0x3C	; '3' (0x33)
		defb		0x04, 0x0C, 0x14, 0x24, 0x7E, 0x04, 0x04, 0x04	; '4' (0x34)
		defb		0x7E, 0x40, 0x7C, 0x02, 0x02, 0x42, 0x3C, 0x00	; '5' (0x35)
		defb		0x3C, 0x40, 0x40, 0x7C, 0x42, 0x42, 0x3C, 0x00	; '6' (0x36)
		defb		0x7E, 0x02, 0x04, 0x08, 0x08, 0x08, 0x08, 0x00	; '7' (0x37)
		defb		0x3C, 0x42, 0x42, 0x3C, 0x42, 0x42, 0x3C, 0x00	; '8' (0x38)
		defb		0x3C, 0x42, 0x42, 0x3E, 0x02, 0x02, 0x3C, 0x00	; '9' (0x39)
		defb		0x00, 0x18, 0x18, 0x00, 0x00, 0x18, 0x18, 0x00	; ':' (0x3A)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; ';' (0x3B)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '<' (0x3C)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '=' (0x3D)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '>' (0x3E)
		defb		0x3C, 0x42, 0x02, 0x0E, 0x08, 0x00, 0x08, 0x00	; '?' (0x3F)
		defb		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00	; '@' (0x40)
		defb		0x3C, 0x42, 0x42, 0x7E, 0x42, 0x42, 0x42, 0x00	; 'A' (0x41)
		defb		0x7C, 0x42, 0x42, 0x7C, 0x42, 0x42, 0x7C, 0x00	; 'B' (0x42)
		defb		0x3C, 0x42, 0x40, 0x40, 0x40, 0x42, 0x3C, 0x00	; 'C' (0x43)
		defb		0x78, 0x44, 0x42, 0x42, 0x42, 0x44, 0x78, 0x00	; 'D' (0x44)
		defb		0x7E, 0x40, 0x40, 0x7C, 0x40, 0x40, 0x7E, 0x00	; 'E' (0x45)
		defb		0x7E, 0x40, 0x40, 0x7C, 0x40, 0x40, 0x40, 0x00	; 'F' (0x46)
		defb		0x3C, 0x42, 0x40, 0x4E, 0x42, 0x42, 0x3C, 0x00	; 'G' (0x47)
		defb		0x42, 0x42, 0x42, 0x7E, 0x42, 0x42, 0x42, 0x00	; 'H' (0x48)
		defb		0x3C, 0x08, 0x08, 0x08, 0x08, 0x08, 0x3C, 0x00	; 'I' (0x49)
		defb		0x3E, 0x04, 0x04, 0x04, 0x04, 0x44, 0x38, 0x00	; 'J' (0x4A)
		defb		0x42, 0x44, 0x48, 0x70, 0x48, 0x44, 0x42, 0x00	; 'K' (0x4B)
		defb		0x40, 0x40, 0x40, 0x40, 0x40, 0x40, 0x7E, 0x00	; 'L' (0x4C)
		defb		0x42, 0x66, 0x5A, 0x42, 0x42, 0x42, 0x42, 0x00	; 'M' (0x4D)
		defb		0x42, 0x62, 0x52, 0x4A, 0x46, 0x42, 0x42, 0x00	; 'N' (0x4E)
		defb		0x3C, 0x42, 0x42, 0x42, 0x42, 0x42, 0x3C, 0x00	; 'O' (0x4F)
		defb		0x7C, 0x42, 0x42, 0x7C, 0x40, 0x40, 0x40, 0x00	; 'P' (0x50)
		defb		0x3C, 0x42, 0x42, 0x42, 0x4A, 0x44, 0x34, 0x00	; 'Q' (0x51)
		defb		0x7C, 0x42, 0x42, 0x7C, 0x48, 0x44, 0x42, 0x00	; 'R' (0x52)
		defb		0x3C, 0x42, 0x40, 0x3C, 0x02, 0x42, 0x3C, 0x00	; 'S' (0x53)
		defb		0x7E, 0x08, 0x08, 0x08, 0x08, 0x08, 0x08, 0x00	; 'T' (0x54)
		defb		0x42, 0x42, 0x42, 0x42, 0x42, 0x42, 0x3C, 0x00	; 'U' (0x55)
		defb		0x42, 0x42, 0x42, 0x42, 0x42, 0x28, 0x10, 0x00	; 'V' (0x56)
		defb		0x42, 0x42, 0x42, 0x42, 0x5A, 0x66, 0x42, 0x00	; 'W' (0x57)
		defb		0x42, 0x24, 0x18, 0x18, 0x24, 0x42, 0x42, 0x00	; 'X' (0x58)
		defb		0x42, 0x24, 0x18, 0x08, 0x08, 0x08, 0x08, 0x00	; 'Y' (0x59)
		defb		0x7E, 0x02, 0x04, 0x08, 0x10, 0x20, 0x7E, 0x00	; 'Z' (0x5A)

; -----------------------------------------------------------------------------
;	Sound effect data (M5). Format: mixer (R7), noise period
;	(R6; 0xFF = leave unchanged), then frames of (period low,
;	period high, volume A, volume B), ended by a 0xFF byte.
;	Channel A carries the tones, channel B the noise.
; -----------------------------------------------------------------------------
se_table::
		defw		sed_jump, sed_swing, sed_kill, sed_damage
		defw		sed_heal, sed_denied, sed_talk, sed_roar, sed_bhit

sed_jump::
		defb		0xBE, 0xFF
		defb		0xA4, 0x01, 13, 0		; period 420, sweeping up
		defb		0x68, 0x01, 13, 0		; 360
		defb		0x2C, 0x01, 12, 0		; 300
		defb		0xFA, 0x00, 12, 0		; 250
		defb		0xCD, 0x00, 11, 0		; 205
		defb		0xA5, 0x00, 10, 0		; 165
		defb		0x82, 0x00, 9, 0		; 130
		defb		0x64, 0x00, 8, 0		; 100
		defb		0xFF

sed_swing::
		defb		0xAE, 6					; noise on channel B
		defb		0x00, 0x00, 0, 14
		defb		0x00, 0x00, 0, 12
		defb		0x00, 0x00, 0, 10
		defb		0x00, 0x00, 0, 7
		defb		0x00, 0x00, 0, 4
		defb		0x00, 0x00, 0, 2
		defb		0xFF

sed_kill::
		defb		0xBE, 0xFF				; two-tone kill / coin jingle
		defb		0x98, 0x00, 13, 0		; period 152
		defb		0x98, 0x00, 13, 0
		defb		0x98, 0x00, 12, 0
		defb		0x65, 0x00, 13, 0		; period 101
		defb		0x65, 0x00, 12, 0
		defb		0x65, 0x00, 11, 0
		defb		0x65, 0x00, 9, 0
		defb		0x65, 0x00, 7, 0
		defb		0xFF

sed_damage::
		defb		0xBE, 0xFF
		defb		0xBC, 0x02, 14, 0		; period 700, sagging down
		defb		0xD0, 0x02, 14, 0		; 720
		defb		0xE4, 0x02, 13, 0		; 740
		defb		0xF8, 0x02, 12, 0		; 760
		defb		0x0C, 0x03, 11, 0		; 780
		defb		0x20, 0x03, 10, 0		; 800
		defb		0x34, 0x03, 8, 0		; 820
		defb		0x48, 0x03, 6, 0		; 840
		defb		0x5C, 0x03, 4, 0		; 860
		defb		0x70, 0x03, 2, 0		; 880
		defb		0xFF

sed_heal::
		defb		0xBE, 0xFF				; rising arpeggio C5 E5 G5 C6
		defb		0xD6, 0x00, 12, 0		; period 214
		defb		0xD6, 0x00, 12, 0
		defb		0xD6, 0x00, 11, 0
		defb		0xAA, 0x00, 12, 0		; 170
		defb		0xAA, 0x00, 12, 0
		defb		0xAA, 0x00, 11, 0
		defb		0x8F, 0x00, 12, 0		; 143
		defb		0x8F, 0x00, 12, 0
		defb		0x8F, 0x00, 11, 0
		defb		0x6B, 0x00, 12, 0		; 107
		defb		0x6B, 0x00, 11, 0
		defb		0x6B, 0x00, 9, 0
		defb		0xFF

sed_denied::
		defb		0xBE, 0xFF				; two low buzzes
		defb		0xC2, 0x01, 12, 0		; period 450
		defb		0xC2, 0x01, 12, 0
		defb		0xC2, 0x01, 0, 0
		defb		0xC2, 0x01, 12, 0
		defb		0xC2, 0x01, 12, 0
		defb		0xC2, 0x01, 0, 0
		defb		0xFF

sed_talk::
		defb		0xBE, 0xFF				; short confirmation blip
		defb		0xFA, 0x00, 10, 0		; period 250
		defb		0xFA, 0x00, 9, 0
		defb		0xFA, 0x00, 7, 0
		defb		0xFF

sed_roar::
		defb		0xBE, 0xFF				; M8: the boss's roar -- a low
		defb		0xBC, 0x02, 13, 0		; growl sagging from period 700
		defb		0xD0, 0x02, 13, 0		; 720
		defb		0xE4, 0x02, 13, 0		; 740
		defb		0xF8, 0x02, 12, 0		; 760
		defb		0x0C, 0x03, 12, 0		; 780
		defb		0x20, 0x03, 12, 0		; 800
		defb		0x34, 0x03, 11, 0		; 820
		defb		0x48, 0x03, 11, 0		; 840
		defb		0x5C, 0x03, 11, 0		; 860
		defb		0x70, 0x03, 10, 0		; 880
		defb		0x84, 0x03, 10, 0		; 900
		defb		0x98, 0x03, 10, 0		; 920
		defb		0xAC, 0x03, 9, 0		; 940
		defb		0xC0, 0x03, 9, 0		; 960
		defb		0xD4, 0x03, 8, 0		; 980
		defb		0xE8, 0x03, 7, 0		; 1000
		defb		0xFF

sed_bhit::
		defb		0xBE, 0xFF				; M8: a sword hit on the boss --
		defb		0x78, 0x00, 14, 0		; a short metallic clang
		defb		0x6E, 0x00, 13, 0		; period 110
		defb		0x82, 0x00, 11, 0		; 130
		defb		0x78, 0x00, 9, 0
		defb		0x6E, 0x00, 7, 0
		defb		0x82, 0x00, 5, 0
		defb		0x78, 0x00, 3, 0
		defb		0xFF

; -----------------------------------------------------------------------------
;	BGM songs (M5, extended in M7). Header: tempo (frames per
;	step), length (steps), the three R#0x30+ch values
;	(instrument << 4 | volume) for channels 0-2, then the
;	channel data pointers. All songs are original compositions
;	written for this game. Town: 64 steps at 7 frames/step,
;	chords C F C G, flute melody. Field: 64 steps at 4
;	frames/step, chords Am Am F G, trumpet melody. Cave
;	(M7): 64 steps at 6 frames/step, A minor, violin melody.
;	Tower (M7): 64 steps at 5 frames/step, D minor, clarinet
;	melody.
; -----------------------------------------------------------------------------
song_table::
		defw		town_header, field_header, cave_header, tower_header
		defw		boss_header

town_header::
		defb		7, 64
		defb		0x43, 0xE5, 0x87		; flute v3, acoustic bass v5, organ v7
		defw		town_mel, town_bas, town_pad

field_header::
		defb		4, 64
		defb		0x74, 0xD5, 0x87		; trumpet v4, synth bass v5, organ v7
		defw		field_mel, field_bas, field_pad

note_table::
; OPLL note table, MIDI 36-83. Entry (defw): low byte = F-number
; bits 0-7, high byte = ((F >> 8) & 1) | (block << 1), i.e. the
; value ORed with the key bit (0x10) goes to R#0x20+ch.
		defw		0x04AC, 0x04B7, 0x04C2, 0x04CD, 0x04D9, 0x04E6	; MIDI 36-41
		defw		0x04F4, 0x0502, 0x0512, 0x0522, 0x0533, 0x0546	; MIDI 42-47
		defw		0x06AC, 0x06B7, 0x06C2, 0x06CD, 0x06D9, 0x06E6	; MIDI 48-53
		defw		0x06F4, 0x0702, 0x0712, 0x0722, 0x0733, 0x0746	; MIDI 54-59
		defw		0x08AC, 0x08B7, 0x08C2, 0x08CD, 0x08D9, 0x08E6	; MIDI 60-65
		defw		0x08F4, 0x0902, 0x0912, 0x0922, 0x0933, 0x0946	; MIDI 66-71
		defw		0x0AAC, 0x0AB7, 0x0AC2, 0x0ACD, 0x0AD9, 0x0AE6	; MIDI 72-77
		defw		0x0AF4, 0x0B02, 0x0B12, 0x0B22, 0x0B33, 0x0B46	; MIDI 78-83

; Town theme channels (64 steps).
town_mel::
		defb		29, 0xFF, 0xFF, 0xFF, 32, 0xFF, 0xFF, 0xFF
		defb		34, 0xFF, 0xFF, 0xFF, 32, 0xFF, 0xFF, 0xFF
		defb		34, 0xFF, 0xFF, 0xFF, 37, 0xFF, 0xFF, 0xFF
		defb		34, 0xFF, 0xFF, 0xFF, 30, 0xFF, 0xFF, 0xFF
		defb		29, 0xFF, 0xFF, 0xFF, 32, 0xFF, 0xFF, 0xFF
		defb		37, 0xFF, 0xFF, 0xFF, 32, 0xFF, 0xFF, 0xFF
		defb		39, 0xFF, 0xFF, 0xFF, 36, 0xFF, 0xFF, 0xFF
		defb		37, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
town_bas::
		defb		13, 0xFF, 0xFF, 0xFF, 13, 0xFF, 0xFF, 0xFF
		defb		13, 0xFF, 0xFF, 0xFF, 13, 0xFF, 0xFF, 0xFF
		defb		18, 0xFF, 0xFF, 0xFF, 18, 0xFF, 0xFF, 0xFF
		defb		18, 0xFF, 0xFF, 0xFF, 18, 0xFF, 0xFF, 0xFF
		defb		13, 0xFF, 0xFF, 0xFF, 13, 0xFF, 0xFF, 0xFF
		defb		13, 0xFF, 0xFF, 0xFF, 13, 0xFF, 0xFF, 0xFF
		defb		8, 0xFF, 0xFF, 0xFF, 8, 0xFF, 0xFF, 0xFF
		defb		8, 0xFF, 0xFF, 0xFF, 8, 0xFF, 0xFF, 0xFF
town_pad::
		defb		29, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		22, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		29, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		24, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
; Field theme channels (64 steps).
field_mel::
		defb		34, 0xFF, 37, 0xFF, 41, 0xFF, 37, 0xFF
		defb		34, 0xFF, 37, 0xFF, 36, 0xFF, 32, 0xFF
		defb		34, 0xFF, 37, 0xFF, 41, 0xFF, 46, 0xFF
		defb		44, 0xFF, 41, 0xFF, 39, 0xFF, 36, 0xFF
		defb		46, 0xFF, 44, 0xFF, 42, 0xFF, 46, 0xFF
		defb		44, 0xFF, 42, 0xFF, 41, 0xFF, 39, 0xFF
		defb		39, 0xFF, 41, 0xFF, 44, 0xFF, 41, 0xFF
		defb		39, 0xFF, 36, 0xFF, 37, 0xFF, 34, 0xFF
field_bas::
		defb		10, 0xFF, 10, 0xFF, 22, 0xFF, 10, 0xFF
		defb		10, 0xFF, 22, 0xFF, 10, 0xFF, 22, 0xFF
		defb		10, 0xFF, 10, 0xFF, 22, 0xFF, 10, 0xFF
		defb		10, 0xFF, 22, 0xFF, 10, 0xFF, 22, 0xFF
		defb		6, 0xFF, 6, 0xFF, 18, 0xFF, 6, 0xFF
		defb		6, 0xFF, 18, 0xFF, 6, 0xFF, 18, 0xFF
		defb		8, 0xFF, 8, 0xFF, 20, 0xFF, 8, 0xFF
		defb		8, 0xFF, 20, 0xFF, 8, 0xFF, 20, 0xFF
field_pad::
		defb		25, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		25, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		22, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		24, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF

; Cave theme (M7): 64 steps at 6 frames/step, A minor.
cave_header::
		defb		6, 64
		defb		0x34, 0xD5, 0x86		; violin v4, synth bass v5, organ v6
		defw		cave_mel, cave_bas, cave_pad

cave_mel::
		defb		34, 0xFF, 0xFF, 0xFF, 37, 0xFF, 0xFF, 0xFF
		defb		41, 0xFF, 0xFF, 0xFF, 39, 0xFF, 37, 0xFF
		defb		36, 0xFF, 0xFF, 0xFF, 32, 0xFF, 0xFF, 0xFF
		defb		34, 0xFF, 0xFF, 0xFF, 0, 0xFF, 0xFF, 0xFF
		defb		34, 0xFF, 0xFF, 0xFF, 37, 0xFF, 0xFF, 0xFF
		defb		39, 0xFF, 0xFF, 0xFF, 41, 0xFF, 0xFF, 0xFF
		defb		42, 0xFF, 0xFF, 0xFF, 41, 0xFF, 0xFF, 0xFF
		defb		37, 0xFF, 0xFF, 0xFF, 34, 0xFF, 0xFF, 0xFF
cave_bas::
		defb		10, 0xFF, 0xFF, 0xFF, 10, 0xFF, 0xFF, 0xFF
		defb		10, 0xFF, 0xFF, 0xFF, 10, 0xFF, 0xFF, 0xFF
		defb		6, 0xFF, 0xFF, 0xFF, 6, 0xFF, 0xFF, 0xFF
		defb		6, 0xFF, 0xFF, 0xFF, 6, 0xFF, 0xFF, 0xFF
		defb		10, 0xFF, 0xFF, 0xFF, 10, 0xFF, 0xFF, 0xFF
		defb		10, 0xFF, 0xFF, 0xFF, 10, 0xFF, 0xFF, 0xFF
		defb		5, 0xFF, 0xFF, 0xFF, 5, 0xFF, 0xFF, 0xFF
		defb		5, 0xFF, 0xFF, 0xFF, 5, 0xFF, 0xFF, 0xFF
cave_pad::
		defb		22, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		18, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		22, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		17, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF

; Tower theme (M7): 64 steps at 5 frames/step, D minor.
tower_header::
		defb		5, 64
		defb		0x64, 0xD5, 0x87		; clarinet v4, synth bass v5, organ v7
		defw		tower_mel, tower_bas, tower_pad

tower_mel::
		defb		39, 0xFF, 0xFF, 0xFF, 42, 0xFF, 0xFF, 0xFF
		defb		46, 0xFF, 0xFF, 0xFF, 44, 0xFF, 0xFF, 0xFF
		defb		42, 0xFF, 0xFF, 0xFF, 41, 0xFF, 0xFF, 0xFF
		defb		38, 0xFF, 0xFF, 0xFF, 39, 0xFF, 0xFF, 0xFF
		defb		46, 0xFF, 0xFF, 0xFF, 44, 0xFF, 0xFF, 0xFF
		defb		42, 0xFF, 0xFF, 0xFF, 41, 0xFF, 0xFF, 0xFF
		defb		39, 0xFF, 0xFF, 0xFF, 34, 0xFF, 0xFF, 0xFF
		defb		38, 0xFF, 0xFF, 0xFF, 39, 0xFF, 0xFF, 0xFF
tower_bas::
		defb		3, 0xFF, 0xFF, 0xFF, 3, 0xFF, 0xFF, 0xFF
		defb		3, 0xFF, 0xFF, 0xFF, 3, 0xFF, 0xFF, 0xFF
		defb		11, 0xFF, 0xFF, 0xFF, 11, 0xFF, 0xFF, 0xFF
		defb		11, 0xFF, 0xFF, 0xFF, 11, 0xFF, 0xFF, 0xFF
		defb		3, 0xFF, 0xFF, 0xFF, 3, 0xFF, 0xFF, 0xFF
		defb		3, 0xFF, 0xFF, 0xFF, 3, 0xFF, 0xFF, 0xFF
		defb		10, 0xFF, 0xFF, 0xFF, 10, 0xFF, 0xFF, 0xFF
		defb		10, 0xFF, 0xFF, 0xFF, 10, 0xFF, 0xFF, 0xFF
tower_pad::
		defb		27, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		23, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		27, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		22, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF

; Boss theme (M8): 64 steps at 3 frames/step, D minor -- a
; driving oboe line over Dm / Bb / C / A, written for the
; VALG fight. Original.
boss_header::
		defb		3, 64
		defb		0x64, 0xD4, 0x85		; oboe v4, synth bass v4, organ v5
		defw		boss_mel, boss_bas, boss_pad

boss_mel::
		defb		26, 0xFF, 29, 0xFF, 33, 0xFF, 29, 0xFF
		defb		26, 0xFF, 29, 0xFF, 38, 0xFF, 36, 0xFF
		defb		22, 0xFF, 26, 0xFF, 29, 0xFF, 26, 0xFF
		defb		22, 0xFF, 26, 0xFF, 34, 0xFF, 29, 0xFF
		defb		26, 0xFF, 29, 0xFF, 33, 0xFF, 29, 0xFF
		defb		36, 0xFF, 33, 0xFF, 29, 0xFF, 26, 0xFF
		defb		24, 0xFF, 28, 0xFF, 31, 0xFF, 28, 0xFF
		defb		21, 0xFF, 25, 0xFF, 28, 0xFF, 33, 0xFF
boss_bas::
		defb		2, 0xFF, 2, 0xFF, 9, 0xFF, 2, 0xFF
		defb		2, 0xFF, 2, 0xFF, 9, 0xFF, 2, 0xFF
		defb		10, 0xFF, 10, 0xFF, 17, 0xFF, 10, 0xFF
		defb		10, 0xFF, 10, 0xFF, 17, 0xFF, 10, 0xFF
		defb		2, 0xFF, 2, 0xFF, 9, 0xFF, 2, 0xFF
		defb		2, 0xFF, 2, 0xFF, 9, 0xFF, 2, 0xFF
		defb		12, 0xFF, 12, 0xFF, 19, 0xFF, 12, 0xFF
		defb		9, 0xFF, 9, 0xFF, 16, 0xFF, 9, 0xFF
boss_pad::
		defb		26, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		22, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		26, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		24, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
		defb		21, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
