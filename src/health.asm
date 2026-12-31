;
; FILE: health.asm
;
; DESCRIPTION:
; FighterVex Health. Holds health and armor of the player, takes damage, and lets the
; player die and start the map again.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern Booth_On
extern EventSound
extern ExitWalk
extern ExitWants
extern Fight_From
extern FightPush
extern Game_Options
extern ItemsLoad
extern Keys_Owned
extern MapEnter
extern MapFindSector
extern Net_Role
extern Player_Body
extern Player_Speed
extern Player_Time
extern PlayerStart
extern SoundPlay
extern Weapon_Flash
extern Weapon_Message
extern Weapon_Message_Text
extern WeaponStart

HEALTH_FULL                   equ 100                           ; usual limit of health
HEALTH_MOST                   equ 200                           ; highest limit of health and armor
SHARE_GREEN                   equ 3                             ; green armor saves one part of 3
SHARE_BLUE                    equ 2                             ; blue armor saves one part of 2

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Gives the player full health.
;
; @details None.
;
; @param   None
; @retval  None
;
global HealthStart
HealthStart:
.HealthStart_Start:
  xor       eax, eax                                            ; load 0
  mov       dword [Health], HEALTH_FULL                         ; full health
  mov       [Health_Armor], eax                                 ; no armor
  mov       [Health_Share], eax                                 ; armor saves nothing
  mov       [Health_Dead], eax                                  ; the player lives
  mov       [Health_Red], eax                                   ; the screen is clear
  mov       [Health_Berserk], eax                               ; the fists are weak
  mov       [Keys_Owned], eax                                   ; all keys are gone
  mov       [Health_Time], eax                                  ; nothing is counted
  ret                                                           ; return to caller

;
; @brief   Lets the armor take its share of the damage.
;
; @details Green armor saves a third, blue armor one half. Needs no stack.
;
; @param   edx  damage
; @retval  edx  damage that is left
;
Use_Armor:
.Use_Armor_Start:
  mov       ecx, [Health_Share]                                 ; load the divisor
  test      ecx, ecx                                            ; test the armor
  jz        .Use_Armor_Return                                   ; branch if there is none
  mov       r8d, edx                                            ; keep the damage
  mov       eax, edx                                            ; load the damage
  xor       edx, edx                                            ; clear the upper half
  div       ecx                                                 ; calculate the share
  mov       edx, r8d                                            ; load the damage
  cmp       eax, [Health_Armor]                                 ; compare with the armor
  jb        .Use_Armor_Take                                     ; branch if it is enough
  mov       eax, [Health_Armor]                                 ; use all of it
  mov       dword [Health_Share], 0                             ; the armor is gone
.Use_Armor_Take:
  sub       [Health_Armor], eax                                 ; use the armor
  sub       edx, eax                                            ; reduce the damage
.Use_Armor_Return:
  ret                                                           ; return to caller

;
; @brief   Hurts the player.
;
; @details Nothing hurts in the Booth mode. Skill 1 halves all damage.
;
; @param   rcx  body of the player
; @param   edx  damage
; @retval  None
;
global HealthHurt
HealthHurt:
.HealthHurt_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, edx                                            ; keep the damage
  cmp       dword [Health_Dead], 0                              ; test if the player lives
  jne       .HealthHurt_Pop_Registers                           ; branch if not
  cmp       dword [Booth_On], 0                                 ; test the Booth mode
  jne       .HealthHurt_Pop_Registers                           ; branch if nothing hurts
.HealthHurt_Push:
  call      FightPush                                           ; calculate how the hit pushes
  addss     xmm0, [Player_Speed]                                ; add speed along X
  movss     [Player_Speed], xmm0                                ; store it
  addss     xmm1, [Player_Speed+4]                              ; add speed along Y
  movss     [Player_Speed+4], xmm1                              ; store it
.HealthHurt_Take:
  mov       edx, ebx                                            ; load the damage
  cmp       dword [Game_Options+Options.skill], 1               ; test for the easiest skill
  jne       .HealthHurt_Armor                                   ; branch if it is harder
  inc       edx                                                 ; round up
  shr       edx, 1                                              ; take one half
.HealthHurt_Armor:
  call      Use_Armor                                           ; let the armor help
  cvtsi2ss  xmm0, edx                                           ; load the damage
  mulss     xmm0, [Health_Red_Part]                             ; calculate the red light
  addss     xmm0, [Health_Red]                                  ; add it
  minss     xmm0, [Health_Red_Most]                             ; limit it
  movss     [Health_Red], xmm0                                  ; store it
  mov       rcx, "DSPLPAIN"                                     ; load sound of pain
  sub       [Health], edx                                       ; reduce the health
  jg        .HealthHurt_Sound                                   ; branch if the player lives
  mov       dword [Health], 0                                   ; never show less than 0
  mov       dword [Health_Dead], 1                              ; the player is dead
  mov       dword [Health_Time], 0                              ; count from now
  mov       dword [Weapon_Flash], 0                             ; no light from the weapon
  mov       rcx, "DSPLDETH"                                     ; load sound of death
.HealthHurt_Sound:
  mov       rbx, rcx                                            ; keep the sound
  call      SoundPlay                                           ; play it
  mov       rcx, rbx                                            ; load the sound
  lea       rdx, [Player_Body]                                  ; load the place
  call      EventSound                                          ; tell the others
.HealthHurt_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds health.
;
; @details Needs no stack.
;
; @param   edx  amount
; @param   r8d  limit
; @retval  eax  1 if there was room, else 0
;
Add_Health:
.Add_Health_Start:
  xor       eax, eax                                            ; load result, no room
  cmp       [Health], r8d                                       ; compare with the limit
  jge       .Add_Health_Return                                  ; branch if there is no room
  add       edx, [Health]                                       ; add the health
  cmp       edx, r8d                                            ; compare with the limit
  cmovg     edx, r8d                                            ; stay below it
  mov       [Health], edx                                       ; store the health
  mov       eax, 1                                              ; load result, it helped
.Add_Health_Return:
  ret                                                           ; return to caller

;
; @brief   Gives the player a whole armor.
;
; @details 100 points are green armor, 200 are blue. Needs no stack.
;
; @param   edx  points
; @retval  eax  1 if it is better than the old one, else 0
;
Wear_Armor:
.Wear_Armor_Start:
  xor       eax, eax                                            ; load result, no use
  cmp       [Health_Armor], edx                                 ; compare with the old armor
  jge       .Wear_Armor_Return                                  ; branch if it is not better
  mov       [Health_Armor], edx                                 ; store the points
  mov       eax, SHARE_GREEN                                    ; load share of green armor
  mov       ecx, SHARE_BLUE                                     ; load share of blue armor
  cmp       edx, HEALTH_FULL                                    ; compare the points
  cmova     eax, ecx                                            ; use the one that fits
  mov       [Health_Share], eax                                 ; store the share
  mov       eax, 1                                              ; load result, it helped
.Wear_Armor_Return:
  ret                                                           ; return to caller

;
; @brief   Gives the player health or armor from the map.
;
; @details What does not help stays where it is, except small bonuses.
;
; @param   rcx  the pickup
; @retval  rax  name of the sound, or 0 if the player has no use for it
;
global HealthGive
HealthGive:
.HealthGive_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the pickup
  mov       rsi, "DSITEMUP"                                     ; load the usual sound
  mov       edx, [rbx+Pickup.amount]                            ; load the amount
  mov       r8d, HEALTH_FULL                                    ; load the usual limit
  mov       eax, [rbx+Pickup.ammo]                              ; load what it gives
  cmp       eax, GIFT_EXTRA                                     ; compare with a bonus
  jb        .HealthGive_Health                                  ; branch if it is usual health
  je        .HealthGive_Extra                                   ; branch if it is a bonus
  cmp       eax, GIFT_ARMOR                                     ; compare with armor
  jb        .HealthGive_Shard                                   ; branch if it is a little armor
  je        .HealthGive_Armor                                   ; branch if it is a whole armor
  mov       rsi, "DSGETPOW"                                     ; load sound of something strong
  cmp       eax, GIFT_BERSERK                                   ; compare with strong fists
  je        .HealthGive_Berserk                                 ; branch if it is this
.HealthGive_Mega:
  mov       dword [Health], HEALTH_MOST                         ; most health
  mov       edx, HEALTH_MOST                                    ; load most armor
  call      Wear_Armor                                          ; wear it
  jmp       .HealthGive_Message                                 ; branch to the end
.HealthGive_Berserk:
  call      Add_Health                                          ; fill up the health
  mov       dword [Health_Berserk], 1                           ; make the fists strong
  jmp       .HealthGive_Message                                 ; branch to the end
.HealthGive_Extra:
  mov       r8d, HEALTH_MOST                                    ; load the high limit
  call      Add_Health                                          ; add the health
  jmp       .HealthGive_Message                                 ; take it always
.HealthGive_Shard:
  add       edx, [Health_Armor]                                 ; add the armor
  mov       eax, HEALTH_MOST                                    ; load the limit
  cmp       edx, eax                                            ; compare with it
  cmovg     edx, eax                                            ; stay below it
  mov       [Health_Armor], edx                                 ; store the armor
  cmp       dword [Health_Share], 0                             ; test for an old armor
  jne       .HealthGive_Message                                 ; branch if it keeps its share
  mov       dword [Health_Share], SHARE_GREEN                   ; it is green armor
  jmp       .HealthGive_Message                                 ; branch to the end
.HealthGive_Armor:
  call      Wear_Armor                                          ; wear it
  jmp       .HealthGive_Test                                    ; branch to the test
.HealthGive_Health:
  call      Add_Health                                          ; add the health
.HealthGive_Test:
  test      eax, eax                                            ; test if it helped
  jnz       .HealthGive_Message                                 ; branch if it did
  xor       esi, esi                                            ; load no sound
  jmp       .HealthGive_Done                                    ; it stays on the map
.HealthGive_Message:
  mov       rax, [rbx+Pickup.title]                             ; load the name
  mov       [Weapon_Message_Text], rax                          ; show it
  mov       eax, [Health_Message_Time]                          ; load how long
  mov       [Weapon_Message], eax                               ; store it
.HealthGive_Done:
  mov       rax, rsi                                            ; load result
.HealthGive_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Hurts a player who stands on a dangerous floor.
;
; @details The types are the standard ones of Ultimate Doom Builder.
;
; @param   None
; @retval  None
;
Burn_Feet:
.Burn_Feet_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  movss     xmm0, [Health_Time]                                 ; load the time
  addss     xmm0, [Player_Time]                                 ; add the frame
  movss     [Health_Time], xmm0                                 ; store the time
  comiss    xmm0, [Health_Burn_Time]                            ; compare with the time between two burns
  jb        .Burn_Feet_Pop_Registers                            ; branch if it is too early
  mov       dword [Health_Time], 0                              ; count again
  movss     xmm0, [Player_Body+Body.x]                          ; load X
  movss     xmm1, [Player_Body+Body.y]                          ; load Y
  call      MapFindSector                                       ; find the sector
  test      rax, rax                                            ; test the sector
  jz        .Burn_Feet_Pop_Registers                            ; branch if there is none
  movss     xmm0, [Player_Body+Body.z]                          ; load height of the feet
  comiss    xmm0, [rax+MapSector.floor]                         ; compare with the floor
  ja        .Burn_Feet_Pop_Registers                            ; branch if the player is above it
  mov       ecx, [rax+MapSector.special]                        ; load type of the sector
  lea       rax, [Health_Floors]                                ; load the dangerous types
.Burn_Feet_Next:
  movzx     edx, byte [rax+1]                                   ; load the damage
  test      edx, edx                                            ; test for the end of the list
  jz        .Burn_Feet_Pop_Registers                            ; branch if the floor is safe
  movzx     r8d, byte [rax]                                     ; load the type
  add       rax, 2                                              ; go to the next type
  cmp       r8d, ecx                                            ; compare the types
  jne       .Burn_Feet_Next                                     ; branch if they differ
  mov       rax, [Player_Body+Body.x]                           ; load place of the player
  mov       [Fight_From], rax                                   ; it does not push
  lea       rcx, [Player_Body]                                  ; load the player
  call      HealthHurt                                          ; hurt the player
.Burn_Feet_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Runs the health for one frame.
;
; @details A dead player starts the map again after a key, with full health and the
;          first weapons, as in the old games. With others the map goes on.
;
; @param   None
; @retval  None
;
global HealthUpdate
HealthUpdate:
.HealthUpdate_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  movss     xmm0, [Player_Time]                                 ; load the frame
  mulss     xmm0, [Health_Fade]                                 ; calculate how much light goes away
  movss     xmm1, [Health_Red]                                  ; load the red light
  subss     xmm1, xmm0                                          ; make it weaker
  xorps     xmm0, xmm0                                          ; load 0
  maxss     xmm1, xmm0                                          ; never less than 0
  movss     [Health_Red], xmm1                                  ; store it
  cmp       dword [Health_Dead], 0                              ; test if the player lives
  jne       .HealthUpdate_Dead                                  ; branch if not
  call      Burn_Feet                                           ; test the floor
  jmp       .HealthUpdate_Pop_Registers                         ; branch to the end
.HealthUpdate_Dead:
  movss     xmm0, [Health_Red_Dead]                             ; load red light of death
  movss     [Health_Red], xmm0                                  ; keep the screen red
  movss     xmm0, [Health_Time]                                 ; load the time
  addss     xmm0, [Player_Time]                                 ; add the frame
  movss     [Health_Time], xmm0                                 ; store the time
  comiss    xmm0, [Health_Wait]                                 ; compare with the shortest wait
  jb        .HealthUpdate_Pop_Registers                         ; branch if it is too early
  call      ExitWants                                           ; test the keys
  test      eax, eax                                            ; test the result
  jz        .HealthUpdate_Pop_Registers                         ; branch if none is pressed
  call      HealthStart                                         ; give new health
  call      WeaponStart                                         ; give the first weapons
  cmp       dword [Net_Role], ROLE_HOST                         ; test for a game with others
  jae       .HealthUpdate_Others                                ; branch if the map goes on
  call      MapEnter                                            ; start the map again
  jmp       .HealthUpdate_Pop_Registers                         ; branch to the end
.HealthUpdate_Others:
  mov       dword [Game_Options+Options.at], 0                  ; start at the place of the map
  call      PlayerStart                                         ; go to the start
  call      ItemsLoad                                           ; everything waits again for this player
  call      ExitWalk                                            ; no line is crossed on the way
.HealthUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Health_Floors:
  db        5, 10, 7, 5, 4, 20, 16, 20, 11, 20, 0, 0            ; types and damage of dangerous floors
  align     4                                                   ; floats need multiples of 4
Health_Red_Part:
  dd        0.012                                               ; red light for each point of damage
Health_Red_Most:
  dd        0.6                                                 ; most red light
Health_Red_Dead:
  dd        0.4                                                 ; red light of a dead player
Health_Fade:
  dd        0.6                                                 ; red light that goes away in a second
Health_Burn_Time:
  dd        0.9142857                                           ; seconds between two burns, 32/35
Health_Wait:
  dd        1.0                                                 ; seconds until a dead player can start again
Health_Message_Time:
  dd        3.0                                                 ; seconds that a message stays

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

global Health                                                   ; accessible to other modules
global Health_Armor                                             ; accessible to other modules
global Health_Berserk                                           ; accessible to other modules
global Health_Dead                                              ; accessible to other modules
global Health_Red                                               ; accessible to other modules
Health:
  resd      1                                                   ; health
Health_Armor:
  resd      1                                                   ; points of armor
Health_Share:
  resd      1                                                   ; divisor for the share of the armor, or 0
Health_Dead:
  resd      1                                                   ; 1 if the player is dead
Health_Berserk:
  resd      1                                                   ; 1 if the fists are strong
Health_Red:
  resd      1                                                   ; red light on the screen
Health_Time:
  resd      1                                                   ; seconds since the last burn or since death
