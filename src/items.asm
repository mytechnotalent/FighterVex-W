;
; FILE: items.asm
;
; DESCRIPTION:
; FighterVex Items. Shows the weapons and the ammunition that Ultimate Doom Builder
; put on the map, and gives them to a player who touches them.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern Game_Options
extern Health_Dead
extern HealthGive
extern KeysGive
extern Map_Thing_Count
extern Map_Things
extern MapFindSector
extern MemAlloc
extern MemFree
extern Net_Role
extern Player_Body
extern SoundPlay
extern SpriteAdd
extern TexFind
extern WeaponGive

; One thing that waits on the map (32 bytes)
struc Item
  .x:                   resd 1                                  ; X
  .y:                   resd 1                                  ; Y
  .z:                   resd 1                                  ; height
  .light:               resd 1                                  ; light of its sector
  .pickup:              resq 1                                  ; what it is, 0 if it was taken
  .pad:                 resq 1                                  ; keeps the size a power of 2
endstruc

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Finds out what a thing gives.
;
; @details Other things, such as monsters, are not known yet.
;
; @param   ecx  type of the thing
; @retval  rax  address of the pickup, or 0
;
Find_Pickup:
.Find_Pickup_Start:
  lea       rax, [Items_Pickups]                                ; load the first pickup
.Find_Pickup_Next:
  mov       edx, [rax+Pickup.type]                              ; load its number
  test      edx, edx                                            ; test for the end of the table
  jz        .Find_Pickup_None                                   ; branch if there are no more
  cmp       edx, ecx                                            ; compare the numbers
  je        .Find_Pickup_Return                                 ; branch if it is found
  add       rax, Pickup_size                                    ; go to the next one
  jmp       .Find_Pickup_Next                                   ; repeat for the next one
.Find_Pickup_None:
  xor       eax, eax                                            ; load result, nothing found
.Find_Pickup_Return:
  ret                                                           ; return to caller

;
; @brief   Calculates the bit of the skill.
;
; @details Things have one bit for skill 1 and 2, one for 3, one for 4 and 5.
;
; @param   None
; @retval  eax  bit of the skill
;
global ItemsSkill
ItemsSkill:
.ItemsSkill_Start:
  mov       ecx, [Game_Options+Options.skill]                   ; load the skill
  mov       eax, 2                                              ; load bit of the normal skill
  test      ecx, ecx                                            ; test for no wish
  jz        .ItemsSkill_Return                                  ; branch if there is none
  cmp       ecx, 3                                              ; compare with the normal skill
  je        .ItemsSkill_Return                                  ; branch if it is normal
  mov       eax, 1                                              ; load bit of the easy skills
  jb        .ItemsSkill_Return                                  ; branch if it is easy
  mov       eax, 4                                              ; load bit of the hard skills
.ItemsSkill_Return:
  ret                                                           ; return to caller

;
; @brief   Puts one thing of the map into the list.
;
; @details It stands on the floor.
;
; @param   rcx  thing of the map
; @param   rdx  pickup
; @retval  None
;
Add_Item:
.Add_Item_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       ebx, [Items_Count]                                  ; load number of items
  shl       rbx, 5                                              ; multiply by the size of an item
  add       rbx, [Items]                                        ; calculate address of the item
  mov       rsi, rdx                                            ; keep the pickup
.Add_Item_Place:
  movss     xmm0, [rcx+MapThing.x]                              ; load X
  movss     xmm1, [rcx+MapThing.y]                              ; load Y
  movss     [rbx+Item.x], xmm0                                  ; store X
  movss     [rbx+Item.y], xmm1                                  ; store Y
  call      MapFindSector                                       ; find the sector
  test      rax, rax                                            ; test the sector
  jz        .Add_Item_Pop_Registers                             ; branch if it is outside of the map
  mov       ecx, [rax+MapSector.floor]                          ; load the floor
  mov       [rbx+Item.z], ecx                                   ; store it
  mov       ecx, [rax+MapSector.light]                          ; load the light
  mov       [rbx+Item.light], ecx                               ; store it
  mov       [rbx+Item.pickup], rsi                              ; store what it is
  inc       dword [Items_Count]                                 ; count the item
  lea       rcx, [rsi+Pickup.sprite]                            ; load name of the sprite
  mov       edx, KIND_SPRITE                                    ; ask for a sprite
  call      TexFind                                             ; load the picture
.Add_Item_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Collects all items of the map.
;
; @details Leaves out what is not for this skill.
;
; @param   None
; @retval  None
;
global ItemsLoad
ItemsLoad:
.ItemsLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
.ItemsLoad_Memory:
  mov       rcx, [Items]                                        ; load the old list
  call      MemFree                                             ; release it
  mov       dword [Items_Count], 0                              ; start without items
  mov       ecx, [Map_Thing_Count]                              ; load number of things
  lea       ecx, [rcx*2]                                        ; every enemy can lose something
  inc       ecx                                                 ; one more, so it is never empty
  shl       ecx, 5                                              ; multiply by the size of an item
  call      MemAlloc                                            ; get clear memory
  mov       [Items], rax                                        ; store the address
  test      rax, rax                                            ; test the address
  jz        .ItemsLoad_Pop_Registers                            ; branch if memory is full
  mov       ecx, FLAG_ALONE                                     ; load the flag of things that need others
  xor       eax, eax                                            ; load no flag
  cmp       dword [Net_Role], ROLE_HOST                         ; test for a game with others
  cmovae    ecx, eax                                            ; everything belongs on the map
  mov       [Items_Alone], ecx                                  ; store it
  call      ItemsSkill                                          ; get the bit of the skill
  mov       edi, eax                                            ; keep it
  mov       rbx, [Map_Things]                                   ; load the first thing
  mov       esi, [Map_Thing_Count]                              ; load number of things
.ItemsLoad_Next:
  sub       esi, 1                                              ; count down
  js        .ItemsLoad_Pop_Registers                            ; branch if all are done
  mov       eax, [rbx+MapThing.flags]                           ; load the flags
  test      eax, edi                                            ; test the skill
  jz        .ItemsLoad_Skip                                     ; branch if it is not for this skill
  test      eax, [Items_Alone]                                  ; test for a thing that needs others
  jnz       .ItemsLoad_Skip                                     ; branch if it is only for those
  mov       ecx, [rbx+MapThing.type]                            ; load the type
  call      Find_Pickup                                         ; find out what it is
  test      rax, rax                                            ; test result
  jz        .ItemsLoad_Skip                                     ; branch if it is something else
  mov       rcx, rbx                                            ; load the thing
  mov       rdx, rax                                            ; load the pickup
  call      Add_Item                                            ; add it to the list
.ItemsLoad_Skip:
  add       rbx, MapThing_size                                  ; go to the next thing
  jmp       .ItemsLoad_Next                                     ; repeat for the next thing
.ItemsLoad_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if the player touches an item.
;
; @details Both are square boxes, like in the old games.
;
; @param   rcx  item
; @retval  eax  1 if the player touches it, else 0
;
Touch_Item:
.Touch_Item_Start:
  xor       eax, eax                                            ; load result, too far away
  movss     xmm0, [rcx+Item.x]                                  ; load X
  subss     xmm0, [Player_Body+Body.x]                          ; calculate distance along X
  mulss     xmm0, xmm0                                          ; square it
  comiss    xmm0, [Items_Reach]                                 ; compare with the reach
  ja        .Touch_Item_Return                                  ; branch if it is too far
  movss     xmm0, [rcx+Item.y]                                  ; load Y
  subss     xmm0, [Player_Body+Body.y]                          ; calculate distance along Y
  mulss     xmm0, xmm0                                          ; square it
  comiss    xmm0, [Items_Reach]                                 ; compare with the reach
  ja        .Touch_Item_Return                                  ; branch if it is too far
  movss     xmm0, [rcx+Item.z]                                  ; load the height
  subss     xmm0, [Player_Body+Body.z]                          ; calculate height above the feet
  comiss    xmm0, [Items_Highest]                               ; compare with the head
  ja        .Touch_Item_Return                                  ; branch if it is too high
  comiss    xmm0, [Items_Lowest]                                ; compare with the feet
  jb        .Touch_Item_Return                                  ; branch if it is too low
  mov       eax, 1                                              ; load result, the player touches it
.Touch_Item_Return:
  ret                                                           ; return to caller

;
; @brief   Gives a pickup to the player.
;
; @details None.
;
; @param   rcx  the pickup
; @retval  rax  name of the sound, or 0 if the player has no use for it
;
Give_Item:
.Give_Item_Start:
  cmp       dword [rcx+Pickup.ammo], GIFT_KEY                   ; test for a key
  je        KeysGive                                            ; branch if it is one
  cmp       dword [rcx+Pickup.ammo], GIFT_HEALTH                ; test for health
  jge       HealthGive                                          ; branch if it is health or armor
  jmp       WeaponGive                                          ; it is a weapon or ammunition

;
; @brief   Lets something fall to the ground.
;
; @details The list has a place for every thing of the map.
;
; @param   rcx  body that loses it
; @param   edx  type of the thing
; @retval  None
;
global ItemsDrop
ItemsDrop:
.ItemsDrop_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the body
  mov       ecx, edx                                            ; load the type
  call      Find_Pickup                                         ; find the pickup
  test      rax, rax                                            ; test the result
  jz        .ItemsDrop_Pop_Registers                            ; branch if there is none
  mov       ecx, [Map_Thing_Count]                              ; load number of things
  add       ecx, ecx                                            ; every enemy can lose one more
  cmp       [Items_Count], ecx                                  ; compare with the room
  jae       .ItemsDrop_Pop_Registers                            ; branch if there is none
  cmp       qword [Items], 0                                    ; test the list
  je        .ItemsDrop_Pop_Registers                            ; branch if there is none
  mov       rcx, rbx                                            ; load the place, X and Y come first as in a thing
  mov       rdx, rax                                            ; load the pickup
  call      Add_Item                                            ; put it on the map
.ItemsDrop_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws all items and gives away the ones that are touched.
;
; @details What the player cannot carry stays on the map.
;
; @param   None
; @retval  None
;
global ItemsUpdate
ItemsUpdate:
.ItemsUpdate_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, [Items]                                        ; load the first item
  mov       esi, [Items_Count]                                  ; load number of items
.ItemsUpdate_Next:
  sub       esi, 1                                              ; count down
  js        .ItemsUpdate_Pop_Registers                          ; branch if all are done
  cmp       qword [rbx+Item.pickup], 0                          ; test if it was taken
  je        .ItemsUpdate_Skip                                   ; branch if it was
  cmp       dword [Health_Dead], 0                              ; test if the player lives
  jne       .ItemsUpdate_Draw                                   ; branch if not
  mov       rcx, rbx                                            ; load the item
  call      Touch_Item                                          ; test the player
  test      eax, eax                                            ; test result
  jz        .ItemsUpdate_Draw                                   ; branch if nobody is there
  mov       rcx, [rbx+Item.pickup]                              ; load what it is
  call      Give_Item                                           ; give it to the player
  test      rax, rax                                            ; test the sound
  jz        .ItemsUpdate_Draw                                   ; branch if the player has no use for it
  mov       qword [rbx+Item.pickup], 0                          ; it is gone
  mov       rcx, rax                                            ; load the sound
  call      SoundPlay                                           ; play it
  jmp       .ItemsUpdate_Skip                                   ; branch to the next one
.ItemsUpdate_Draw:
  mov       rcx, [rbx+Item.pickup]                              ; load what it is
  add       rcx, Pickup.sprite                                  ; load name of the sprite
  lea       rdx, [rbx+Item.x]                                   ; load the place
  mov       r8d, SPRITE_STANDS                                  ; it stands on the floor
  movss     xmm3, [rbx+Item.light]                              ; load the light
  call      SpriteAdd                                           ; draw it
.ItemsUpdate_Skip:
  add       rbx, Item_size                                      ; go to the next item
  jmp       .ItemsUpdate_Next                                   ; repeat for the next item
.ItemsUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

; Writes one pickup: type, weapon, ammunition, amount, sprite, title
%macro pickup 4
  dd        %1, %2, %3, %4                                      ; type, weapon, ammunition, amount
%endmacro

; Picture and name of the thing in front of it.
%macro shown 2
  dq        %1, %2                                              ; sprite and title
%endmacro

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Items_Reach:
  dd        1296.0                                              ; square of 36 units
Items_Highest:
  dd        56.0                                                ; height of the head above the feet
Items_Lowest:
  dd        -8.0                                                ; a little below the feet
  align     8                                                   ; addresses need multiples of 8
Items_Pickups:                                                  ; everything that the engine knows
  pickup    2001, WEAPON_SHOTGUN, AMMO_SHELLS, 8                ; shotgun
  shown     "SHOTA0", Items_Shotgun                             ; its picture and name
  pickup    82, WEAPON_SUPER, AMMO_SHELLS, 8                    ; super shotgun
  shown     "SGN2A0", Items_Super                               ; its picture and name
  pickup    2002, WEAPON_CHAINGUN, AMMO_BULLETS, 20             ; chaingun
  shown     "MGUNA0", Items_Chaingun                            ; its picture and name
  pickup    2003, WEAPON_ROCKET, AMMO_ROCKETS, 2                ; rocket launcher
  shown     "LAUNA0", Items_Launcher                            ; its picture and name
  pickup    2004, WEAPON_PLASMA, AMMO_CELLS, 40                 ; plasma rifle
  shown     "PLASA0", Items_Plasma                              ; its picture and name
  pickup    2005, WEAPON_SAW, AMMO_NONE, 0                      ; chainsaw
  shown     "CSAWA0", Items_Saw                                 ; its picture and name
  pickup    2006, WEAPON_BFG, AMMO_CELLS, 40                    ; BFG
  shown     "BFUGA0", Items_Bfg                                 ; its picture and name
  pickup    2007, WEAPON_NONE, AMMO_BULLETS, 10                 ; clip
  shown     "CLIPA0", Items_Clip                                ; its picture and name
  pickup    2048, WEAPON_NONE, AMMO_BULLETS, 50                 ; box of bullets
  shown     "AMMOA0", Items_Bullets                             ; its picture and name
  pickup    2008, WEAPON_NONE, AMMO_SHELLS, 4                   ; shells
  shown     "SHELA0", Items_Shells                              ; its picture and name
  pickup    2049, WEAPON_NONE, AMMO_SHELLS, 20                  ; box of shells
  shown     "SBOXA0", Items_Shell_Box                           ; its picture and name
  pickup    2010, WEAPON_NONE, AMMO_ROCKETS, 1                  ; rocket
  shown     "ROCKA0", Items_Rocket                              ; its picture and name
  pickup    2046, WEAPON_NONE, AMMO_ROCKETS, 5                  ; box of rockets
  shown     "BROKA0", Items_Rockets                             ; its picture and name
  pickup    2047, WEAPON_NONE, AMMO_CELLS, 20                   ; cell
  shown     "CELLA0", Items_Cell                                ; its picture and name
  pickup    17, WEAPON_NONE, AMMO_CELLS, 100                    ; pack of cells
  shown     "CELPA0", Items_Cells                               ; its picture and name
  pickup    8, WEAPON_NONE, AMMO_KINDS, 0                       ; backpack
  shown     "BPAKA0", Items_Backpack                            ; its picture and name
  pickup    2007|DROPPED, WEAPON_NONE, AMMO_BULLETS, 5          ; clip of an enemy
  shown     "CLIPA0", Items_Clip                                ; its picture and name
  pickup    2001|DROPPED, WEAPON_SHOTGUN, AMMO_SHELLS, 4        ; shotgun of an enemy
  shown     "SHOTA0", Items_Shotgun                             ; its picture and name
  pickup    2002|DROPPED, WEAPON_CHAINGUN, AMMO_BULLETS, 10     ; chaingun of an enemy
  shown     "MGUNA0", Items_Chaingun                            ; its picture and name
  pickup    2011, WEAPON_NONE, GIFT_HEALTH, 10                  ; small health
  shown     "STIMA0", Items_Stim                                ; its picture and name
  pickup    2012, WEAPON_NONE, GIFT_HEALTH, 25                  ; health
  shown     "MEDIA0", Items_Medikit                             ; its picture and name
  pickup    2014, WEAPON_NONE, GIFT_EXTRA, 1                    ; a little health
  shown     "BON1A0", Items_Bonus                               ; its picture and name
  pickup    2013, WEAPON_NONE, GIFT_EXTRA, 100                  ; extra health
  shown     "SOULA0", Items_Soul                                ; its picture and name
  pickup    2015, WEAPON_NONE, GIFT_SHARD, 1                    ; a little armor
  shown     "BON2A0", Items_Shard                               ; its picture and name
  pickup    2018, WEAPON_NONE, GIFT_ARMOR, 100                  ; green armor
  shown     "ARM1A0", Items_Green                               ; its picture and name
  pickup    2019, WEAPON_NONE, GIFT_ARMOR, 200                  ; blue armor
  shown     "ARM2A0", Items_Blue                                ; its picture and name
  pickup    83, WEAPON_NONE, GIFT_MEGA, 200                     ; most health and armor
  shown     "MEGAA0", Items_Mega                                ; its picture and name
  pickup    2023, WEAPON_NONE, GIFT_BERSERK, 100                ; strong fists
  shown     "PSTRA0", Items_Berserk                             ; its picture and name
  pickup    5, WEAPON_NONE, GIFT_KEY, CARD_BLUE                 ; blue keycard
  shown     "BKEYA0", Items_Blue_Card                           ; its picture and name
  pickup    6, WEAPON_NONE, GIFT_KEY, CARD_YELLOW               ; yellow keycard
  shown     "YKEYA0", Items_Yellow_Card                         ; its picture and name
  pickup    13, WEAPON_NONE, GIFT_KEY, CARD_RED                 ; red keycard
  shown     "RKEYA0", Items_Red_Card                            ; its picture and name
  pickup    40, WEAPON_NONE, GIFT_KEY, CARD_BLUE                ; blue skull key
  shown     "BSKUA0", Items_Blue_Skull                          ; its picture and name
  pickup    39, WEAPON_NONE, GIFT_KEY, CARD_YELLOW              ; yellow skull key
  shown     "YSKUA0", Items_Yellow_Skull                        ; its picture and name
  pickup    38, WEAPON_NONE, GIFT_KEY, CARD_RED                 ; red skull key
  shown     "RSKUA0", Items_Red_Skull                           ; its picture and name
  pickup    0, WEAPON_NONE, AMMO_NONE, 0                        ; end of the table
  shown     0, 0                                                ; its picture and name
Items_Shotgun:
  db        "Shotgun", 0                                        ; name for the player
Items_Super:
  db        "Super shotgun", 0                                  ; name for the player
Items_Chaingun:
  db        "Chaingun", 0                                       ; name for the player
Items_Launcher:
  db        "Rocket launcher", 0                                ; name for the player
Items_Plasma:
  db        "Plasma rifle", 0                                   ; name for the player
Items_Saw:
  db        "Chainsaw", 0                                       ; name for the player
Items_Bfg:
  db        "BFG 9000", 0                                       ; name for the player
Items_Clip:
  db        "Clip", 0                                           ; name for the player
Items_Bullets:
  db        "Box of bullets", 0                                 ; name for the player
Items_Shells:
  db        "4 shotgun shells", 0                               ; name for the player
Items_Shell_Box:
  db        "Box of shells", 0                                  ; name for the player
Items_Rocket:
  db        "Rocket", 0                                         ; name for the player
Items_Rockets:
  db        "Box of rockets", 0                                 ; name for the player
Items_Cell:
  db        "Energy cell", 0                                    ; name for the player
Items_Cells:
  db        "Energy cell pack", 0                               ; name for the player
Items_Backpack:
  db        "Backpack", 0                                       ; name for the player
Items_Stim:
  db        "Stimpack", 0                                       ; name for the player
Items_Medikit:
  db        "Medikit", 0                                        ; name for the player
Items_Bonus:
  db        "Health bonus", 0                                   ; name for the player
Items_Soul:
  db        "Soul sphere", 0                                    ; name for the player
Items_Shard:
  db        "Armor bonus", 0                                    ; name for the player
Items_Green:
  db        "Green armor", 0                                    ; name for the player
Items_Blue:
  db        "Blue armor", 0                                     ; name for the player
Items_Mega:
  db        "Mega sphere", 0                                    ; name for the player
Items_Berserk:
  db        "Berserk", 0                                        ; name for the player
Items_Blue_Card:
  db        "Blue keycard", 0                                   ; name for the player
Items_Yellow_Card:
  db        "Yellow keycard", 0                                 ; name for the player
Items_Red_Card:
  db        "Red keycard", 0                                    ; name for the player
Items_Blue_Skull:
  db        "Blue skull key", 0                                 ; name for the player
Items_Yellow_Skull:
  db        "Yellow skull key", 0                               ; name for the player
Items_Red_Skull:
  db        "Red skull key", 0                                  ; name for the player

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Items_Alone                                              ; accessible to other modules
global Items_Count                                              ; accessible to other modules
  alignb    8                                                   ; addresses need multiples of 8
Items:
  resq      1                                                   ; address of the list
Items_Count:
  resd      1                                                   ; number of items
Items_Alone:
  resd      1                                                   ; flag of things that are left out, or 0
