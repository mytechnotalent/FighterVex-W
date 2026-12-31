;
; FILE: constants.inc
;
; DESCRIPTION:
; FighterVex Constants. Defines the numbers that more than one file uses.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

IWAD_MAGIC                    equ 0x44415749                    ; first word of a complete WAD
PWAD_MAGIC                    equ 0x44415750                    ; first word of a WAD that adds to another
WAD_HEADER_SIZE               equ 12                            ; bytes in front of the first lump
MAX_WADS                      equ 32                            ; most WAD files at once
MAX_TABLE_BYTES               equ 0x7FFFFFFF                    ; largest lump table in bytes
LINE_FEED                     equ 10                            ; end of a text line
BLANK                         equ 32                            ; space, all smaller letters are blank too
SHOT_FRAME                    equ 120                           ; frame that -shot saves
KIND_NONE                     equ 0                             ; lump outside of all markers
KIND_FLAT                     equ 1                             ; lump between F_START and F_END
KIND_TEXTURE                  equ 2                             ; lump between TX_START and TX_END
KIND_SHARP                    equ 3                             ; lump between HI_START and HI_END
MAX_TEXTURES                  equ 4096                          ; most textures at once
TEXTURE_NONE                  equ 0                             ; no texture
TEXTURE_SKY                   equ 1                             ; the sky
LINE_BLOCKS                   equ 1                             ; line stops everybody
LINE_BLOCKS_ENEMIES           equ 2                             ; line stops enemies
LINE_TWO_SIDED                equ 4                             ; line has an opening
LINE_SECRET                   equ 32                            ; line hides a secret, enemies do not open it
LINE_SOFTENS                  equ 64                            ; line makes noise weaker
LINE_UPPER_TOP                equ 8                             ; upper texture hangs from the ceiling
LINE_LOWER_BOTTOM             equ 16                            ; lower and middle texture stand on the bottom
THING_PLAYER                  equ 1                             ; start of the first player
KIND_SPRITE                   equ 4                             ; lump between S_START and S_END
MAX_SPRITES                   equ 4096                          ; most sprites in one picture
SPRITE_CORNERS                equ 6                             ; corners of a sprite, two triangles
SPRITE_FLOATS                 equ 0                             ; sprite hangs at its middle, for missiles
SPRITE_STANDS                 equ 1                             ; sprite never sinks into the floor
TRACE_FREE                    equ 0                             ; nothing is in the way
TRACE_HIT                     equ 1                             ; a wall, a floor or a ceiling is in the way
TRACE_SKY                     equ 2                             ; the way ends in the sky
TRACE_BODY                    equ 3                             ; way ends at somebody
AMMO_NONE                     equ -1                            ; weapon needs no ammunition
AMMO_BULLETS                  equ 0                             ; for pistol and chaingun
AMMO_SHELLS                   equ 1                             ; for both shotguns
AMMO_ROCKETS                  equ 2                             ; for the rocket launcher
AMMO_CELLS                    equ 3                             ; for plasma rifle and BFG
AMMO_KINDS                    equ 4                             ; number of kinds
WEAPON_NONE                   equ -1                            ; no weapon
WEAPON_FIST                   equ 0                             ; fist
WEAPON_SAW                    equ 1                             ; chainsaw
WEAPON_PISTOL                 equ 2                             ; pistol
WEAPON_SHOTGUN                equ 3                             ; shotgun
WEAPON_SUPER                  equ 4                             ; super shotgun
WEAPON_CHAINGUN               equ 5                             ; chaingun
WEAPON_ROCKET                 equ 6                             ; rocket launcher
WEAPON_PLASMA                 equ 7                             ; plasma rifle
WEAPON_BFG                    equ 8                             ; BFG
WEAPONS                       equ 9                             ; number of weapons
ACTION_NONE                   equ 0                             ; the picture only shows
ACTION_SHOOT                  equ 1                             ; a shot leaves the weapon
ACTION_AGAIN                  equ 2                             ; at the end, a held trigger starts again
ACTION_REPEAT                 equ ACTION_SHOOT|ACTION_AGAIN     ; both, it shoots on and on
MOVER_USE                     equ 0                             ; line works by hand
MOVER_WALK                    equ 1                             ; line works by walking over it
FLAG_AMBUSH                   equ 8                             ; thing waits until it sees somebody
FLAG_ALONE                    equ 16                            ; thing is only for games with others
BODY_PLAYER                   equ 0                             ; body of a player
BODY_WALKS                    equ 1                             ; body of an enemy on the ground
BODY_FLIES                    equ 2                             ; body of an enemy in the air
BODY_THING                    equ 3                             ; body of a barrel
GIFT_HEALTH                   equ 5                             ; pickup: health up to 100
GIFT_EXTRA                    equ 6                             ; pickup: health up to 200
GIFT_SHARD                    equ 7                             ; pickup: a little armor
GIFT_ARMOR                    equ 8                             ; pickup: a whole armor
GIFT_MEGA                     equ 9                             ; pickup: most health and armor
GIFT_BERSERK                  equ 10                            ; pickup: strong fists
GIFT_KEY                      equ 11                            ; pickup: a key
CARD_BLUE                     equ 1                             ; the blue key
CARD_YELLOW                   equ 2                             ; the yellow key
CARD_RED                      equ 4                             ; the red key
LOOK_SWITCH                   equ 1                             ; line has a switch that can change
LOOK_PRESSED                  equ 2                             ; switch shows its other texture
LOOK_STAYS                    equ 4                             ; switch never comes back
SWITCH_AGAIN                  equ 0                             ; switch comes back after a second
SWITCH_ONCE                   equ 1                             ; switch works one time
SWITCH_SILENT                 equ 2                             ; switch works one time and plays no sound
DROPPED                       equ 0x10000                       ; added to the type of a thing that an enemy lost
STATE_IDLE                    equ 0                             ; enemy waits
STATE_CHASE                   equ 1                             ; enemy hunts
STATE_ATTACK                  equ 2                             ; enemy attacks
STATE_PAIN                    equ 3                             ; enemy feels pain
STATE_CHARGE                  equ 4                             ; enemy flies at its target
STATE_DEAD                    equ 5                             ; enemy is dead
ACT_NONE                      equ 0                             ; picture: nothing happens
ACT_FACE                      equ 1                             ; picture: turn to the target
ACT_BULLET                    equ 2                             ; picture: shoot bullets
ACT_THROW                     equ 3                             ; picture: bite if the target is near, else throw
ACT_BITE                      equ 4                             ; picture: bite
ACT_MISSILE                   equ 5                             ; picture: throw
ACT_AGAIN                     equ 6                             ; picture: go on while the target is seen
ACT_CHARGE                    equ 7                             ; picture: fly at the target
ACT_SCREAM                    equ 8                             ; picture: sound of death
ACT_SLOP                      equ 9                             ; picture: sound of a violent death
ACT_BLAST                     equ 10                            ; picture: explosion
ACT_MASK                      equ 15                            ; part of the action that is a number
ACT_BRIGHT                    equ 16                            ; picture has its own light
KIND_IS_FLYING                equ 1                             ; enemy flies
KIND_IS_GHOST                 equ 2                             ; enemy is hard to see
KIND_IS_THING                 equ 4                             ; it is a barrel, no enemy
KIND_IS_TOUGH                 equ 8                             ; explosions do not hurt it
KIND_IS_BOLD                  equ 16                            ; enemy shoots more often
MAX_ENEMY_FRAMES              equ 512                           ; most pictures of all enemies
PLAYERS                       equ 4                             ; most players in one game
ROLE_ALONE                    equ 0                             ; no game with others
ROLE_KNOCKS                   equ 1                             ; waits for the answer of a host, plays alone until then
ROLE_HOST                     equ 2                             ; others play in this game, all enemies think here
ROLE_CLIENT                   equ 3                             ; plays in the game of a host
EVENT_MAP                     equ 1                             ; host: this map starts
EVENT_EFFECT                  equ 2                             ; both: a missile, a puff or blood
EVENT_SOUND                   equ 3                             ; both: a sound at a place
EVENT_HIT                     equ 4                             ; client: an enemy is hit
EVENT_HURT                    equ 5                             ; host: an enemy hit this player
EVENT_USE                     equ 6                             ; client: a line is used or crossed
EVENT_SHOT                    equ 7                             ; client: a shot that enemies can hear
EVENT_DROP                    equ 8                             ; host: an enemy lost something
EVENT_FINISH                  equ 9                             ; both: somebody found the exit
EVENT_GO                      equ 10                            ; client: go to the next map
EVENT_BLAST                   equ 11                            ; host: a barrel exploded
EVENT_TEXT                    equ 12                            ; host: a player came or left
EVENT_SWITCH                  equ 13                            ; host: a switch changed its look
ALL_PLAYERS                   equ (1<<PLAYERS)-1                ; one bit for each player
NO_OWNER                      equ 0x7FFFFFFF                    ; effect that belongs to nobody
PACKET_HELLO                  equ 1                             ; client asks for a key
PACKET_KEY                    equ 2                             ; host answers with the key
PACKET_JOIN                   equ 3                             ; client shows the key
PACKET_FULL                   equ 4                             ; host has no place
PACKET_BYE                    equ 5                             ; somebody leaves
PACKET_DATA                   equ 6                             ; players and events
PACKET_ENEMIES                equ 7                             ; places of enemies
PACKET_SECTORS                equ 8                             ; heights of lifts and doors
COPY_BYTES                    equ 12                            ; one enemy or one sector in a packet
COPY_MOST                     equ 96                            ; most of them in one packet
TEXT_JOINED                   equ 0                             ; text: a player came
TEXT_LEFT                     equ 1                             ; text: a player left
STATE_GONE                    equ 255                           ; enemy left nothing behind
