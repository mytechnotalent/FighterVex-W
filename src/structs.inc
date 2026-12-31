;
; FILE: structs.inc
;
; DESCRIPTION:
; FighterVex Structures. Defines how data lies in memory and in WAD files.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

; One lump in the directory of a WAD file on disk (16 bytes)
struc DiskLump
  .position:            resd 1                                  ; place in the file
  .size:                resd 1                                  ; size in bytes
  .name:                resb 8                                  ; name, not always ended by zero
endstruc

; One lump of all loaded WAD files (32 bytes)
struc Lump
  .data:                resq 1                                  ; address of the contents
  .name:                resb 8                                  ; name in capitals, filled up with zeros
  .size:                resd 1                                  ; size in bytes
  .file:                resd 1                                  ; number of the WAD file
  .kind:                resd 1                                  ; what the markers around it say, see KIND_ names
  .pad:                 resd 1                                  ; keeps the size a power of 2
endstruc

; One loaded WAD file (48 bytes)
struc WadFile
  .data:                resq 1                                  ; address of the whole file
  .size:                resd 1                                  ; size in bytes
  .count:               resd 1                                  ; number of lumps
  .name:                resb 32                                 ; file name without folder
endstruc

; What the command line asks for
struc Options
  .iwad:                resq 1                                  ; main WAD, or 0
  .files:               resq MAX_WADS                           ; more WAD files
  .shot:                resq 1                                  ; picture file for tests, or 0
  .map:                 resq 1                                  ; packed map name, or 0
  .host:                resq 1                                  ; address to listen at, or 0
  .join:                resq 1                                  ; address of a host, or 0
  .file_count:          resd 1                                  ; number of more WAD files
  .skill:               resd 1                                  ; skill from 1 to 5, or 0
  .at:                  resd 1                                  ; 1 if a start place is given
  .place:               resd 3                                  ; X, Y and angle of the start place, for tests
  .pad:                 resd 2                                  ; keeps the size a multiple of 8
endstruc

; What game.cfg says
struc Config
  .title:               resq 1                                  ; name of the game, or 0
  .base:                resq 1                                  ; WAD with shared pictures, or 0
  .wad:                 resq 1                                  ; WAD of the game, or 0
  .scale:               resq 1                                  ; pixels per monitor pixel and axis, or 0
  .map:                 resq 1                                  ; name of the first map, or 0
  .music:               resq 1                                  ; music file or lump that repeats, or 0
  .pack:                resq 1                                  ; WAD with textures, or 0
  .port:                resq 1                                  ; port for games with others
endstruc

; Music of raylib (56 bytes)
struc Music
  .buffer:              resq 1                                  ; sound buffer
  .processor:           resq 1                                  ; sound effects
  .rate:                resd 1                                  ; samples per second
  .sample_size:         resd 1                                  ; bits per sample
  .channels:            resd 1                                  ; number of channels
  .pad:                 resd 1                                  ; padding of the stream
  .frames:              resd 1                                  ; number of samples
  .looping:             resd 1                                  ; 1 to repeat, only the first byte counts
  .kind:                resd 1                                  ; file type
  .pad2:                resd 1                                  ; padding in front of the address
  .context:             resq 1                                  ; decoder
endstruc

; Image of raylib (24 bytes)
struc Image
  .data:                resq 1                                  ; address of the pixels
  .width:               resd 1                                  ; width in pixels
  .height:              resd 1                                  ; height in pixels
  .mipmaps:             resd 1                                  ; number of smaller copies
  .format:              resd 1                                  ; pixel format
endstruc

; Font of raylib (48 bytes)
struc Font
  .base:                resd 1                                  ; height of the letters
  .count:               resd 1                                  ; number of letters
  .padding:             resd 1                                  ; space around a letter
  .texture:             resd 5                                  ; picture with all letters
  .places:              resq 1                                  ; places in the picture
  .glyphs:              resq 1                                  ; details of the letters
endstruc

; One corner of a surface, as the graphics card reads it (32 bytes)
struc Corner
  .x:                   resd 1                                  ; X on the map
  .y:                   resd 1                                  ; Y on the map
  .z:                   resd 1                                  ; height
  .u:                   resd 1                                  ; place in the texture from left to right, 1 is one repeat
  .v:                   resd 1                                  ; place in the texture from top to bottom, 1 is one repeat
  .light:               resd 1                                  ; light from 0 to 1
  .texture:             resd 1                                  ; number of the texture
  .pad:                 resd 1                                  ; keeps the size a power of 2
endstruc

; One texture (32 bytes)
struc Texture
  .name:                resq 1                                  ; packed name
  .id:                  resd 1                                  ; number on the graphics card
  .kind:                resd 1                                  ; KIND_FLAT or 0 for a wall
  .width:               resd 1                                  ; width in map units
  .height:              resd 1                                  ; height in map units
  .left:                resd 1                                  ; place of the middle of a sprite from the left
  .top:                 resd 1                                  ; place of the feet of a sprite from the top
endstruc

; How a texture changes, one for each texture (16 bytes)
struc Look
  .next:                resd 1                                  ; texture that follows in an animation
  .count:               resd 1                                  ; number of pictures in the animation, or 0
  .time:                resd 1                                  ; how long each shows, in steps of 1/35 second
  .other:               resd 1                                  ; texture of the pressed switch, or 0
endstruc

; Vertex of a map (8 bytes)
struc MapVertex
  .x:                   resd 1                                  ; X
  .y:                   resd 1                                  ; Y
endstruc

; Sector of a map (32 bytes)
struc MapSector
  .floor:               resd 1                                  ; height of the floor
  .ceiling:             resd 1                                  ; height of the ceiling
  .light:               resd 1                                  ; light from 0 to 1
  .floor_texture:       resd 1                                  ; texture of the floor
  .ceiling_texture:     resd 1                                  ; texture of the ceiling
  .special:             resd 1                                  ; type of the sector
  .tag:                 resd 1                                  ; number that lines use to find it
  .moves:               resd 1                                  ; 1 if a lift or a door is here
endstruc

; Side of a line (32 bytes)
struc MapSide
  .x:                   resd 1                                  ; texture offset to the right
  .y:                   resd 1                                  ; texture offset to the bottom
  .upper:               resd 1                                  ; texture above the opening
  .lower:               resd 1                                  ; texture below the opening
  .middle:              resd 1                                  ; texture in the opening
  .sector:              resd 1                                  ; sector that the side belongs to
  .pad:                 resq 1                                  ; keeps the size a power of 2
endstruc

; Line of a map (32 bytes)
struc MapLine
  .start:               resd 1                                  ; vertex at the start
  .end:                 resd 1                                  ; vertex at the end
  .flags:               resd 1                                  ; LINE_ bits
  .special:             resd 1                                  ; what the line does
  .tag:                 resd 1                                  ; sectors that it changes
  .front:               resd 1                                  ; side on the right, or -1
  .back:                resd 1                                  ; side on the left, or -1
  .look:                resd 1                                  ; LOOK_ bits of its switch
endstruc

; Thing of a map (32 bytes)
struc MapThing
  .x:                   resd 1                                  ; X
  .y:                   resd 1                                  ; Y
  .angle:               resd 1                                  ; angle in degrees, 0 is east
  .type:                resd 1                                  ; type of the thing
  .flags:               resd 1                                  ; skills where it appears
  .pad:                 resd 3                                  ; keeps the size a power of 2
endstruc

; Body that walks through the map
struc Body
  .x:                   resd 1                                  ; X
  .y:                   resd 1                                  ; Y
  .z:                   resd 1                                  ; height of the feet
  .ground:              resd 1                                  ; height of the ground below
  .radius:              resd 1                                  ; half of the width
  .height:              resd 1                                  ; height from feet to head
  .kind:                resd 1                                  ; see BODY_ names
  .tough:               resd 1                                  ; 1 if explosions do not hurt
endstruc

; Enemy on the map, starts like Body
struc Enemy
  .body:                resb Body_size                          ; where it is
  .kind:                resq 1                                  ; what it is, or 0
  .frame:               resq 1                                  ; picture that it shows
  .target:              resq 1                                  ; body that it hunts, or 0
  .time:                resd 1                                  ; seconds until the next picture
  .health:              resd 1                                  ; health, dead at 0 or less
  .way:                 resd 2                                  ; direction of its steps
  .turn:                resd 1                                  ; angle that it faces
  .state:               resd 1                                  ; what it does, see STATE_ names
  .steps:               resd 1                                  ; steps until it looks for a new way
  .light:               resd 1                                  ; light of its sector
  .ambush:              resd 1                                  ; not 0 if it waits until it sees somebody
  .react:               resd 1                                  ; steps until it may shoot
  .push:                resd 2                                  ; speed from hits
  .fall:                resd 1                                  ; speed upward
  .pad:                 resd 1                                  ; keeps the size a multiple of 8
endstruc

; One picture of an enemy (16 bytes)
struc EnemyFrame
  .name:                resq 1                                  ; sprite and letter without a direction, 0 at the end
  .time:                resd 1                                  ; steps of 1/35 second, or less than 0 for ever
  .action:              resd 1                                  ; what happens now, see ACT_ names
endstruc

; What an enemy is
struc EnemyKind
  .type:                resd 1                                  ; number in Ultimate Doom Builder
  .health:              resd 1                                  ; health at the start
  .pain:                resd 1                                  ; chance of 256 that a hit hurts
  .radius:              resd 1                                  ; half of the width
  .height:              resd 1                                  ; height from feet to head
  .speed:               resd 1                                  ; units per second
  .push:                resd 1                                  ; how far hits push it, 1 for a light one
  .flags:               resd 1                                  ; see KIND_IS_ names
  .idle:                resq 1                                  ; pictures while it waits
  .walk:                resq 1                                  ; pictures while it hunts
  .melee:               resq 1                                  ; pictures of a bite, or 0
  .shoot:               resq 1                                  ; pictures of a shot, or 0
  .hurt:                resq 1                                  ; pictures of pain
  .die:                 resq 1                                  ; pictures of death
  .burst:               resq 1                                  ; pictures of a violent death, or 0
  .see:                 resq 1                                  ; sound when it wakes up
  .cry:                 resq 1                                  ; sound of pain
  .scream:              resq 1                                  ; sound of death
  .talk:                resq 1                                  ; sound while it hunts
  .attack:              resq 1                                  ; sound of a shot
  .bite:                resq 1                                  ; sound of a bite
  .missile:             resq 1                                  ; effect that it throws, or 0
  .count:               resd 1                                  ; missiles at once
  .bullets:             resd 1                                  ; bullets at once
  .damage:              resd 1                                  ; damage of a bite for each point of the dice
  .dice:                resd 1                                  ; sides of the dice of a bite
  .drop:                resd 1                                  ; type of what it loses, or 0
  .pad:                 resd 1                                  ; keeps the size a multiple of 8
endstruc

; Sound of raylib (40 bytes)
struc Sound
  .buffer:              resq 1                                  ; sound buffer
  .processor:           resq 1                                  ; sound effects
  .rate:                resd 1                                  ; samples per second
  .sample_size:         resd 1                                  ; bits per sample
  .channels:            resd 1                                  ; number of channels
  .pad:                 resd 1                                  ; padding of the stream
  .frames:              resd 1                                  ; number of samples
  .pad2:                resd 1                                  ; keeps the size a multiple of 8
endstruc

; Samples of a sound, as raylib wants them (24 bytes)
struc Wave
  .frames:              resd 1                                  ; number of samples
  .rate:                resd 1                                  ; samples per second
  .sample_size:         resd 1                                  ; bits per sample
  .channels:            resd 1                                  ; number of channels
  .data:                resq 1                                  ; address of the samples
endstruc

; One picture of an effect that moves or fades (16 bytes)
struc EffectFrame
  .name:                resq 1                                  ; name of the sprite, 0 ends the list
  .time:                resd 1                                  ; how long it shows, in steps of 1/35 second
  .pad:                 resd 1                                  ; keeps the size a power of 2
endstruc

; What an effect does (48 bytes)
struc EffectKind
  .frames:              resq 1                                  ; its pictures
  .sound:               resq 1                                  ; sound at its start, or 0
  .after:               resq 1                                  ; what a missile becomes when it hits, or 0
  .speed:               resd 1                                  ; speed in units per second
  .loop:                resd 1                                  ; 1 to repeat the pictures
  .damage:              resd 1                                  ; damage of a hit for each point of the dice
  .blast:               resd 1                                  ; damage of the explosion
  .spray:               resd 1                                  ; 1 if it hurts all in front of its owner
  .wide:                resd 1                                  ; half of its width
endstruc

; One picture of a weapon in use (32 bytes)
struc WeaponFrame
  .name:                resq 1                                  ; name of the sprite, 0 ends the list
  .flash:               resq 1                                  ; name of the muzzle flash, or 0
  .sound:               resq 1                                  ; sound at its start, or 0
  .time:                resd 1                                  ; how long it shows, in steps of 1/35 second
  .action:              resd 1                                  ; what happens, see ACTION_ names
endstruc

; What a weapon does (80 bytes)
struc Weapon
  .title:               resq 1                                  ; name for the player
  .frames:              resq 1                                  ; pictures of a shot
  .idle:                resq 1                                  ; name of the sprite at rest
  .idle2:               resq 1                                  ; name of the second sprite at rest
  .missile:             resq 1                                  ; what it shoots, or 0 for bullets
  .ammo:                resd 1                                  ; kind of ammunition, or AMMO_NONE
  .use:                 resd 1                                  ; ammunition for a shot
  .count:               resd 1                                  ; bullets per shot
  .side:                resd 1                                  ; spread to the side, 1 is 45 degrees
  .high:                resd 1                                  ; spread up and down
  .range:               resd 1                                  ; how far it reaches
  .key:                 resd 1                                  ; number key that chooses it
  .hum:                 resd 1                                  ; 1 if it sounds at rest
  .damage:              resd 1                                  ; damage of a bullet for each point of the dice
  .dice:                resd 1                                  ; sides of the dice
endstruc

; One thing that can be picked up (32 bytes)
struc Pickup
  .type:                resd 1                                  ; type of the thing on the map
  .weapon:              resd 1                                  ; weapon in it, or WEAPON_NONE
  .ammo:                resd 1                                  ; kind of ammunition in it, or AMMO_NONE
  .amount:              resd 1                                  ; amount of ammunition
  .sprite:              resq 1                                  ; name of the sprite
  .title:               resq 1                                  ; name for the player
endstruc

; Start of every packet between two players (32 bytes)
struc Packet
  .magic:               resd 1                                  ; mark and version of FighterVex
  .kind:                resb 1                                  ; PACKET_ number
  .player:              resb 1                                  ; number of the client
  .count:               resb 1                                  ; number of events or copies
  .round:               resb 1                                  ; number of the map in this game
  .key:                 resq 1                                  ; secret number of this client
  .sequence:            resd 1                                  ; number of the packet, or first half of the question
  .ack:                 resd 1                                  ; next event that is expected, or second half of the question
  .first:               resd 1                                  ; number of the first event
  .value:               resd 1                                  ; number of killed enemies
endstruc

; Something that must arrive (32 bytes)
struc Event
  .kind:                resb 1                                  ; EVENT_ number
  .round:               resb 1                                  ; map that it belongs to
  .number:              resw 1                                  ; enemy, line, effect or text
  .value:               resd 1                                  ; damage, owner, skill or type
  .place:               resd 3                                  ; where it happens, or name of a map
  .way:                 resd 3                                  ; direction, or name of a sound
endstruc

; What the others see of a player (24 bytes)
struc State
  .x:                   resd 1                                  ; X
  .y:                   resd 1                                  ; Y
  .z:                   resd 1                                  ; height of the feet
  .turn:                resd 1                                  ; angle
  .health:              resd 1                                  ; health, -1 if nobody is there
  .pose:                resd 1                                  ; STATE_ number, what the body does
endstruc

; What clients see of an enemy (12 bytes)
struc EnemyCopy
  .number:              resw 1                                  ; number of the enemy
  .x:                   resw 1                                  ; X
  .y:                   resw 1                                  ; Y
  .z:                   resw 1                                  ; height of the feet
  .frame:               resw 1                                  ; number of the picture
  .turn:                resb 1                                  ; angle, 256 is a full turn
  .state:               resb 1                                  ; STATE_ number
endstruc

; What clients see of a lift or a door (12 bytes)
struc SectorCopy
  .number:              resd 1                                  ; number of the sector
  .floor:               resd 1                                  ; height of the floor
  .ceiling:             resd 1                                  ; height of the ceiling
endstruc
