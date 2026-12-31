;
; FILE: effects.asm
;
; DESCRIPTION:
; FighterVex Effects. Moves everything that flies or fades: rockets, plasma, puffs of
; bullets and explosions.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern DiceRoll
extern EventEffect
extern Fight_From
extern Fight_Wide
extern FightBlast
extern FightFind
extern FightHurt
extern FightSpray
extern Net_Role
extern Player_Body
extern Player_Time
extern SoundAt
extern SpriteAdd
extern TexFind
extern Trace
extern Trace_From
extern Trace_Part
extern Trace_Way

MAX_EFFECTS                   equ 512                           ; most effects at once
MISSILE_DICE                  equ 8                             ; dice for the damage of a missile

; One effect on the map
struc Effect
  .x:                   resd 1                                  ; X
  .y:                   resd 1                                  ; Y
  .z:                   resd 1                                  ; height
  .speed:               resd 3                                  ; speed along X, Y and upward
  .kind:                resq 1                                  ; what it is, 0 for a free place
  .frame:               resq 1                                  ; picture that shows now
  .time:                resd 1                                  ; time left for this picture in seconds
  .pad:                 resd 1                                  ; keeps the size a multiple of 8
  .owner:               resq 1                                  ; body that threw it, or 0
endstruc

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Gives an effect its kind and starts its pictures.
;
; @details Also plays the sound of the kind.
;
; @param   rcx  effect
; @param   rdx  kind
; @retval  None
;
Start_Kind:
.Start_Kind_Start:
  mov       [rcx+Effect.kind], rdx                              ; store the kind
  mov       rax, [rdx+EffectKind.frames]                        ; load the first picture
  mov       [rcx+Effect.frame], rax                             ; store it
  movss     xmm0, [rax+EffectFrame.time]                        ; load its time
  mulss     xmm0, [Effects_Step]                                ; make seconds of it
  movss     [rcx+Effect.time], xmm0                             ; store the time
  mov       rax, rcx                                            ; keep the effect
  mov       rcx, [rdx+EffectKind.sound]                         ; load its sound
  lea       rdx, [rax+Effect.x]                                 ; load its place
  jmp       SoundAt                                             ; play it

;
; @brief   Adds an effect to the map.
;
; @details If too many are there, the new one is left out.
;
; @param   rcx  kind
; @param   rdx  address of X, Y and height
; @param   r8   address of the direction, its length is 1
; @param   r9   body that threw it, or 0
; @retval  None
;
global EffectPut
EffectPut:
.EffectPut_Start:
  lea       rax, [Effects]                                      ; load the first effect
  mov       r10d, MAX_EFFECTS                                   ; load number of places
.EffectPut_Next:
  cmp       qword [rax+Effect.kind], 0                          ; test for a free place
  je        .EffectPut_Store                                    ; branch if it is free
  add       rax, Effect_size                                    ; go to the next one
  dec       r10d                                                ; count down
  jnz       .EffectPut_Next                                     ; branch until all are tested
  ret                                                           ; return to caller, there is no room
.EffectPut_Store:
  mov       [rax+Effect.owner], r9                              ; store the owner
  mov       r10, [rdx]                                          ; load X and Y
  mov       [rax+Effect.x], r10                                 ; store them
  mov       r10d, [rdx+8]                                       ; load the height
  mov       [rax+Effect.z], r10d                                ; store it
  movss     xmm0, [rcx+EffectKind.speed]                        ; load the speed
  movss     xmm1, [r8]                                          ; load X of the direction
  movss     xmm2, [r8+4]                                        ; load Y of the direction
  movss     xmm3, [r8+8]                                        ; load the direction upward
  mulss     xmm1, xmm0                                          ; calculate speed along X
  mulss     xmm2, xmm0                                          ; calculate speed along Y
  mulss     xmm3, xmm0                                          ; calculate speed upward
  movss     [rax+Effect.speed], xmm1                            ; store it
  movss     [rax+Effect.speed+4], xmm2                          ; store it
  movss     [rax+Effect.speed+8], xmm3                          ; store it
  mov       rdx, rcx                                            ; load the kind
  mov       rcx, rax                                            ; load the effect
  jmp       Start_Kind                                          ; start it and return

;
; @brief   Adds an effect for everybody.
;
; @details The other players get a copy.
;
; @param   rcx  EffectKind
; @param   rdx  address of the place
; @param   r8   address of the direction
; @param   r9   who did it, or 0
; @retval  None
;
global EffectAdd
EffectAdd:
.EffectAdd_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  cmp       dword [Net_Role], ROLE_HOST                         ; test for a game with others
  jb        .EffectAdd_Put                                      ; branch if nobody else is there
  mov       rbx, rcx                                            ; keep the kind
  mov       rsi, rdx                                            ; keep the place
  mov       rdi, r8                                             ; keep the direction
  mov       r12, r9                                             ; keep the owner
  call      EventEffect                                         ; tell the others
  mov       rcx, rbx                                            ; load the kind
  mov       rdx, rsi                                            ; load the place
  mov       r8, rdi                                             ; load the direction
  mov       r9, r12                                             ; load the owner
.EffectAdd_Put:
  call      EffectPut                                           ; show it here
.EffectAdd_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Hurts the first body in the way of a missile.
;
; @details The way is the one of the last trace. Missiles of an enemy do not hurt
;          its own kind.
;
; @param   rcx  the effect
; @retval  eax  1 if a body is hit, else 0
;
Hit_Body:
.Hit_Body_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the effect
  mov       rax, [rbx+Effect.kind]                              ; load the kind
  mov       eax, [rax+EffectKind.wide]                          ; load its width
  mov       [Fight_Wide], eax                                   ; use it
  lea       rcx, [Trace_From]                                   ; load the start
  lea       rdx, [Trace_Way]                                    ; load the way
  mov       r8, [rbx+Effect.owner]                              ; the owner is never hit
  movss     xmm3, [Trace_Part]                                  ; load the free part
  call      FightFind                                           ; look for a body
  mov       rsi, rax                                            ; keep the body
  xor       eax, eax                                            ; load result, nobody
  test      rsi, rsi                                            ; test the body
  jz        .Hit_Body_Pop_Registers                             ; branch if nobody is hit
.Hit_Body_Kind:
  mov       rcx, [rbx+Effect.owner]                             ; load the owner
  lea       rax, [Player_Body]                                  ; load the player
  cmp       rcx, rax                                            ; compare with the owner
  je        .Hit_Body_Hurt                                      ; branch if the player threw it
  cmp       rsi, rax                                            ; compare with the body
  je        .Hit_Body_Hurt                                      ; branch if the player is hit
  cmp       dword [rcx+Body.kind], BODY_PLAYER                  ; test for a missile of another player
  je        .Hit_Body_Done                                      ; branch if that computer counts the hit
  cmp       dword [rsi+Body.kind], BODY_PLAYER                  ; test for another player
  je        .Hit_Body_Done                                      ; branch if that computer counts the hit
  mov       rax, [rsi+Enemy.kind]                               ; load kind of the body
  cmp       rax, [rcx+Enemy.kind]                               ; compare with kind of the owner
  je        .Hit_Body_Done                                      ; branch if both are the same
.Hit_Body_Hurt:
  mov       rax, [rbx+Effect.x]                                 ; load place of the missile
  mov       [Fight_From], rax                                   ; the hit comes from there
  mov       ecx, MISSILE_DICE                                   ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  mov       rdx, [rbx+Effect.kind]                              ; load the kind
  imul      eax, [rdx+EffectKind.damage]                        ; calculate the damage
  mov       edx, eax                                            ; load it
  mov       rcx, rsi                                            ; load the body
  mov       r8, [rbx+Effect.owner]                              ; load the owner
  call      FightHurt                                           ; hurt the body
.Hit_Body_Done:
  mov       eax, 1                                              ; load result, a body is hit
.Hit_Body_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Hurts what is near the end of a missile.
;
; @details None.
;
; @param   rcx  the effect
; @retval  None
;
Burst:
.Burst_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the effect
  mov       rcx, [rbx+Effect.owner]                             ; load who did it
  lea       rax, [Player_Body]                                  ; load this player
  cmp       rcx, rax                                            ; compare them
  je        .Burst_Blast                                        ; branch if it is this player
  cmp       dword [rcx+Body.kind], BODY_PLAYER                  ; test for another player
  je        .Burst_Pop_Registers                                ; branch if that computer counts the damage
.Burst_Blast:
  mov       rax, [rbx+Effect.kind]                              ; load the kind
  mov       edx, [rax+EffectKind.blast]                         ; load the damage
  test      edx, edx                                            ; test it
  jz        .Burst_Spray                                        ; branch if it does not explode
  lea       rcx, [rbx+Effect.x]                                 ; load the place
  mov       r8, [rbx+Effect.owner]                              ; load the owner
  call      FightBlast                                          ; hurt everybody near it
.Burst_Spray:
  mov       rax, [rbx+Effect.kind]                              ; load the kind
  cmp       dword [rax+EffectKind.spray], 0                     ; test for rays
  je        .Burst_Pop_Registers                                ; branch if there are none
  lea       rcx, [rbx+Effect.speed]                             ; load its direction
  call      FightSpray                                          ; hurt everybody in front
.Burst_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves an effect.
;
; @details A missile that hits something becomes an explosion. In the sky it
;          just disappears.
;
; @param   rcx  effect
; @retval  None
;
Move_Effect:
.way                          equ 32                            ; place of the way of this frame
.wall                         equ 44                            ; place of what the wall says
.Move_Effect_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the effect
.Move_Effect_Way:
  movss     xmm3, [Player_Time]                                 ; load the time
  movss     xmm0, [rbx+Effect.speed]                            ; load speed along X
  movss     xmm1, [rbx+Effect.speed+4]                          ; load speed along Y
  movss     xmm2, [rbx+Effect.speed+8]                          ; load speed upward
  mulss     xmm0, xmm3                                          ; calculate the way
  mulss     xmm1, xmm3                                          ; calculate the way
  mulss     xmm2, xmm3                                          ; calculate the way
  movss     [rsp+.way], xmm0                                    ; store it
  movss     [rsp+.way+4], xmm1                                  ; store it
  movss     [rsp+.way+8], xmm2                                  ; store it
  mov       rax, [rbx+Effect.kind]                              ; load the kind
  cmp       qword [rax+EffectKind.after], 0                     ; test for a missile
  je        .Move_Effect_Free                                   ; branch if it is none
  lea       rcx, [rbx+Effect.x]                                 ; load the place
  lea       rdx, [rsp+.way]                                     ; load the way
  call      Trace                                               ; follow the way
  mov       [rsp+.wall], eax                                    ; keep what the wall says
  mov       rcx, rbx                                            ; load the effect
  call      Hit_Body                                            ; look for a body
  test      eax, eax                                            ; test the result
  jnz       .Move_Effect_Hit                                    ; branch if one is hit
  mov       eax, [rsp+.wall]                                    ; load what the wall says
  cmp       eax, TRACE_SKY                                      ; compare with the sky
  je        .Move_Effect_Sky                                    ; branch if it leaves the map
  cmp       eax, TRACE_HIT                                      ; compare with a wall
  je        .Move_Effect_Hit                                    ; branch if one is hit
.Move_Effect_Free:
  movss     xmm0, [rsp+.way]                                    ; load the way along X
  addss     xmm0, [rbx+Effect.x]                                ; add X
  movss     [rbx+Effect.x], xmm0                                ; store X
  movss     xmm0, [rsp+.way+4]                                  ; load the way along Y
  addss     xmm0, [rbx+Effect.y]                                ; add Y
  movss     [rbx+Effect.y], xmm0                                ; store Y
  movss     xmm0, [rsp+.way+8]                                  ; load the way upward
  addss     xmm0, [rbx+Effect.z]                                ; add the height
  movss     [rbx+Effect.z], xmm0                                ; store the height
  jmp       .Move_Effect_Pop_Registers                          ; branch to the end
.Move_Effect_Sky:
  mov       qword [rbx+Effect.kind], 0                          ; free the place
  jmp       .Move_Effect_Pop_Registers                          ; branch to the end
.Move_Effect_Hit:
  mov       rcx, rbx                                            ; load the effect
  call      Burst                                               ; hurt what is near
  xor       eax, eax                                            ; load zero
  mov       [rbx+Effect.speed], rax                             ; stop along X and Y
  mov       [rbx+Effect.speed+8], eax                           ; stop upward
  mov       rcx, rbx                                            ; load the effect
  mov       rdx, [rbx+Effect.kind]                              ; load the kind
  mov       rdx, [rdx+EffectKind.after]                         ; load what it becomes
  call      Start_Kind                                          ; explode
.Move_Effect_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Shows the next picture of an effect when it is time.
;
; @details After the last picture it starts again or disappears.
;
; @param   rcx  effect
; @retval  None
;
Change_Picture:
.Change_Picture_Start:
  movss     xmm0, [rcx+Effect.time]                             ; load the time
  subss     xmm0, [Player_Time]                                 ; subtract the time of the frame
  xorps     xmm1, xmm1                                          ; load zero
  mov       rdx, [rcx+Effect.frame]                             ; load the picture
.Change_Picture_Next:
  comiss    xmm0, xmm1                                          ; compare the time with zero
  ja        .Change_Picture_Store                               ; branch if it still shows
  add       rdx, EffectFrame_size                               ; go to the next picture
  cmp       qword [rdx+EffectFrame.name], 0                     ; test for the end
  jne       .Change_Picture_Add                                 ; branch if there is one
  mov       rax, [rcx+Effect.kind]                              ; load the kind
  mov       rdx, [rax+EffectKind.frames]                        ; load the first picture
  cmp       dword [rax+EffectKind.loop], 0                      ; test if it repeats
  jne       .Change_Picture_Add                                 ; branch if it does
  mov       qword [rcx+Effect.kind], 0                          ; free the place
  ret                                                           ; return to caller
.Change_Picture_Add:
  movss     xmm2, [rdx+EffectFrame.time]                        ; load time of the picture
  mulss     xmm2, [Effects_Step]                                ; make seconds of it
  addss     xmm0, xmm2                                          ; add it
  jmp       .Change_Picture_Next                                ; repeat until the time fits
.Change_Picture_Store:
  movss     [rcx+Effect.time], xmm0                             ; store the time
  mov       [rcx+Effect.frame], rdx                             ; store the picture
  ret                                                           ; return to caller

;
; @brief   Moves and draws all effects.
;
; @details All of them shine by themselves.
;
; @param   None
; @retval  None
;
global EffectsUpdate
EffectsUpdate:
.EffectsUpdate_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  lea       rbx, [Effects]                                      ; load the first effect
  mov       esi, MAX_EFFECTS                                    ; load number of places
.EffectsUpdate_Next:
  cmp       qword [rbx+Effect.kind], 0                          ; test for a free place
  je        .EffectsUpdate_Skip                                 ; branch if it is free
  mov       rcx, rbx                                            ; load the effect
  call      Move_Effect                                         ; move it
  cmp       qword [rbx+Effect.kind], 0                          ; test if it is gone
  je        .EffectsUpdate_Skip                                 ; branch if it is
  mov       rcx, rbx                                            ; load the effect
  call      Change_Picture                                      ; change its picture
  cmp       qword [rbx+Effect.kind], 0                          ; test if it is over
  je        .EffectsUpdate_Skip                                 ; branch if it is
  mov       rcx, [rbx+Effect.frame]                             ; load the picture, its name comes first
  lea       rdx, [rbx+Effect.x]                                 ; load the place
  mov       r8d, SPRITE_FLOATS                                  ; it hangs in the air
  movss     xmm3, [Effects_Light]                               ; load full light
  call      SpriteAdd                                           ; draw it
.EffectsUpdate_Skip:
  add       rbx, Effect_size                                    ; go to the next place
  dec       esi                                                 ; count down
  jnz       .EffectsUpdate_Next                                 ; branch until all are done
.EffectsUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Removes all effects.
;
; @details For the start of a map.
;
; @param   None
; @retval  None
;
global EffectsClear
EffectsClear:
.EffectsClear_Start:
  lea       rax, [Effects]                                      ; load the first effect
  mov       ecx, MAX_EFFECTS                                    ; load number of places
.EffectsClear_Next:
  mov       qword [rax+Effect.kind], 0                          ; free the place
  add       rax, Effect_size                                    ; go to the next one
  dec       ecx                                                 ; count down
  jnz       .EffectsClear_Next                                  ; branch until all are free
  ret                                                           ; return to caller

;
; @brief   Loads the pictures of all effects.
;
; @details So nothing has to be loaded during a fight.
;
; @param   None
; @retval  None
;
global EffectsLoad
EffectsLoad:
.EffectsLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  lea       rbx, [Effects_Pictures]                             ; load the first picture
.EffectsLoad_Next:
  cmp       qword [rbx+EffectFrame.name], 0                     ; test for the end of a list
  je        .EffectsLoad_Skip                                   ; branch if there is no name
  mov       rcx, rbx                                            ; load the name
  mov       edx, KIND_SPRITE                                    ; ask for a sprite
  call      TexFind                                             ; load the picture
.EffectsLoad_Skip:
  add       rbx, EffectFrame_size                               ; go to the next one
  lea       rax, [Effects_Pictures_End]                         ; load the end of all lists
  cmp       rbx, rax                                            ; compare both
  jb        .EffectsLoad_Next                                   ; branch until all are loaded
.EffectsLoad_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

; Writes one picture: name, time
%macro picture 2
  dq        %1                                                  ; name of the sprite
  dd        %2, 0                                               ; time and padding
%endmacro

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

global Effect_Ball                                              ; accessible to other modules
global Effect_Blood                                             ; accessible to other modules
global Effect_Bone                                              ; accessible to other modules
global Effect_Count                                             ; accessible to other modules
global Effect_Ember                                             ; accessible to other modules
global Effect_Fire                                              ; accessible to other modules
global Effect_Green                                             ; accessible to other modules
global Effect_Lightning                                         ; accessible to other modules
global Effect_Plasma                                            ; accessible to other modules
global Effect_Puff                                              ; accessible to other modules
global Effect_Rocket                                            ; accessible to other modules
global Effect_Shell                                             ; accessible to other modules
global Effect_Slime                                             ; accessible to other modules
Effects_Step:
  dd        0.0285714286                                        ; one step in seconds, 1/35
Effects_Light:
  dd        1.0                                                 ; full light
Effect_Count:
  dd        (Effects_Pictures-Effect_Puff)/EffectKind_size      ; number of kinds
  align     8                                                   ; addresses need multiples of 8
Effect_Puff:
  dq        Effects_Puff, 0, 0                                  ; smoke of a bullet
  dd        30.0, 0, 0, 0, 0, 0.0                               ; speed, loop, damage, explosion, rays, width
Effect_Blood:
  dq        Effects_Blood, 0, 0                                 ; blood that falls
  dd        -30.0, 0, 0, 0, 0, 0.0                              ; speed, loop, damage, explosion, rays, width
Effect_Rocket:
  dq        Effects_Rocket, "DSRLAUNC", Effect_Blast            ; rocket that flies
  dd        700.0, 1, 20, 128, 0, 11.0                          ; speed, loop, damage, explosion, rays, width
Effect_Blast:
  dq        Effects_Blast, "DSRXPLOD", 0                        ; explosion of a rocket
  dd        0.0, 0, 0, 0, 0, 0.0                                ; speed, loop, damage, explosion, rays, width
Effect_Plasma:
  dq        Effects_Plasma, "DSPLASMA", Effect_Spark            ; plasma that flies
  dd        875.0, 1, 5, 0, 0, 13.0                             ; speed, loop, damage, explosion, rays, width
Effect_Spark:
  dq        Effects_Spark, "DSFIRXPL", 0                        ; end of plasma
  dd        0.0, 0, 0, 0, 0, 0.0                                ; speed, loop, damage, explosion, rays, width
Effect_Ball:
  dq        Effects_Ball, 0, Effect_Burst                       ; ball of the BFG
  dd        875.0, 1, 100, 0, 1, 13.0                           ; speed, loop, damage, explosion, rays, width
Effect_Burst:
  dq        Effects_Burst, "DSRXPLOD", 0                        ; end of the ball
  dd        0.0, 0, 0, 0, 0, 0.0                                ; speed, loop, damage, explosion, rays, width
Effect_Fire:
  dq        Effects_Fire, "DSFIRSHT", Effect_Fire_End           ; fire of an imp
  dd        350.0, 1, 3, 0, 0, 6.0                              ; speed, loop, damage, explosion, rays, width
Effect_Fire_End:
  dq        Effects_Fire_End, "DSFIRXPL", 0                     ; end of the fire
  dd        0.0, 0, 0, 0, 0, 0.0                                ; speed, loop, damage, explosion, rays, width
Effect_Lightning:
  dq        Effects_Lightning, "DSFIRSHT", Effect_Lightning_End ; ball of a cacodemon
  dd        350.0, 1, 5, 0, 0, 6.0                              ; speed, loop, damage, explosion, rays, width
Effect_Lightning_End:
  dq        Effects_Lightning_End, "DSFIRXPL", 0                ; end of the ball
  dd        0.0, 0, 0, 0, 0, 0.0                                ; speed, loop, damage, explosion, rays, width
Effect_Slime:
  dq        Effects_Slime, "DSFIRSHT", Effect_Slime_End         ; green fire of a baron
  dd        525.0, 1, 8, 0, 0, 6.0                              ; speed, loop, damage, explosion, rays, width
Effect_Slime_End:
  dq        Effects_Slime_End, "DSFIRXPL", 0                    ; end of the green fire
  dd        0.0, 0, 0, 0, 0, 0.0                                ; speed, loop, damage, explosion, rays, width
Effect_Bone:
  dq        Effects_Bone, "DSSKEATK", Effect_Bone_End           ; missile of a revenant
  dd        350.0, 1, 10, 0, 0, 11.0                            ; speed, loop, damage, explosion, rays, width
Effect_Bone_End:
  dq        Effects_Bone_End, "DSBAREXP", 0                     ; end of the missile
  dd        0.0, 0, 0, 0, 0, 0.0                                ; speed, loop, damage, explosion, rays, width
Effect_Ember:
  dq        Effects_Ember, "DSFIRSHT", Effect_Ember_End         ; fire of a mancubus
  dd        700.0, 1, 8, 0, 0, 6.0                              ; speed, loop, damage, explosion, rays, width
Effect_Ember_End:
  dq        Effects_Ember_End, "DSFIRXPL", 0                    ; end of the fire
  dd        0.0, 0, 0, 0, 0, 0.0                                ; speed, loop, damage, explosion, rays, width
Effect_Green:
  dq        Effects_Green, "DSPLASMA", Effect_Green_End         ; plasma of an arachnotron
  dd        875.0, 1, 5, 0, 0, 13.0                             ; speed, loop, damage, explosion, rays, width
Effect_Green_End:
  dq        Effects_Green_End, "DSFIRXPL", 0                    ; end of the plasma
  dd        0.0, 0, 0, 0, 0, 0.0                                ; speed, loop, damage, explosion, rays, width
Effect_Shell:
  dq        Effects_Shell, "DSRLAUNC", Effect_Blast             ; rocket of a cyberdemon
  dd        700.0, 1, 20, 128, 0, 11.0                          ; speed, loop, damage, explosion, rays, width
Effects_Pictures:                                               ; all lists of pictures follow
Effects_Puff:
  picture   "PUFFA0", 4.0                                       ; bright spark
  picture   "PUFFB0", 4.0                                       ; small smoke
  picture   "PUFFC0", 4.0                                       ; larger smoke
  picture   "PUFFD0", 4.0                                       ; thin smoke
  picture   0, 0.0                                              ; end of the list
Effects_Rocket:
  picture   "MISLA5", 1.0                                       ; rocket from behind
  picture   0, 0.0                                              ; end of the list
Effects_Blast:
  picture   "MISLB0", 8.0                                       ; fire
  picture   "MISLC0", 6.0                                       ; larger fire
  picture   "MISLD0", 4.0                                       ; smoke
  picture   0, 0.0                                              ; end of the list
Effects_Plasma:
  picture   "PLSSA0", 6.0                                       ; small ball
  picture   "PLSSB0", 6.0                                       ; large ball
  picture   0, 0.0                                              ; end of the list
Effects_Spark:
  picture   "PLSEA0", 4.0                                       ; bright spark
  picture   "PLSEB0", 4.0                                       ; larger spark
  picture   "PLSEC0", 4.0                                       ; largest spark
  picture   "PLSED0", 4.0                                       ; thin spark
  picture   "PLSEE0", 4.0                                       ; last spark
  picture   0, 0.0                                              ; end of the list
Effects_Ball:
  picture   "BFS1A0", 4.0                                       ; green ball
  picture   "BFS1B0", 4.0                                       ; green ball, brighter
  picture   0, 0.0                                              ; end of the list
Effects_Burst:
  picture   "BFE1A0", 8.0                                       ; green fire
  picture   "BFE1B0", 8.0                                       ; larger fire
  picture   "BFE1C0", 8.0                                       ; largest fire
  picture   "BFE1D0", 8.0                                       ; thin fire
  picture   "BFE1E0", 8.0                                       ; small fire
  picture   "BFE1F0", 8.0                                       ; last fire
  picture   0, 0.0                                              ; end of the list
Effects_Blood:
  picture   "BLUDC0", 8.0                                       ; picture 1
  picture   "BLUDB0", 8.0                                       ; picture 2
  picture   "BLUDA0", 8.0                                       ; picture 3
  picture   0, 0.0                                              ; end of the list
Effects_Fire:
  picture   "BAL1A0", 4.0                                       ; picture 1
  picture   "BAL1B0", 4.0                                       ; picture 2
  picture   0, 0.0                                              ; end of the list
Effects_Fire_End:
  picture   "BAL1C0", 6.0                                       ; picture 1
  picture   "BAL1D0", 6.0                                       ; picture 2
  picture   "BAL1E0", 6.0                                       ; picture 3
  picture   0, 0.0                                              ; end of the list
Effects_Lightning:
  picture   "BAL2A0", 4.0                                       ; picture 1
  picture   "BAL2B0", 4.0                                       ; picture 2
  picture   0, 0.0                                              ; end of the list
Effects_Lightning_End:
  picture   "BAL2C0", 6.0                                       ; picture 1
  picture   "BAL2D0", 6.0                                       ; picture 2
  picture   "BAL2E0", 6.0                                       ; picture 3
  picture   0, 0.0                                              ; end of the list
Effects_Slime:
  picture   "BAL7A1A5", 4.0                                     ; picture 1
  picture   "BAL7B1B5", 4.0                                     ; picture 2
  picture   0, 0.0                                              ; end of the list
Effects_Slime_End:
  picture   "BAL7C0", 6.0                                       ; picture 1
  picture   "BAL7D0", 6.0                                       ; picture 2
  picture   "BAL7E0", 6.0                                       ; picture 3
  picture   0, 0.0                                              ; end of the list
Effects_Bone:
  picture   "FATBA1", 2.0                                       ; picture 1
  picture   "FATBB1", 2.0                                       ; picture 2
  picture   0, 0.0                                              ; end of the list
Effects_Bone_End:
  picture   "FBXPA0", 7.0                                       ; picture 1
  picture   "FBXPB0", 7.0                                       ; picture 2
  picture   "FBXPC0", 7.0                                       ; picture 3
  picture   0, 0.0                                              ; end of the list
Effects_Ember:
  picture   "MANFA1", 4.0                                       ; picture 1
  picture   "MANFB1", 4.0                                       ; picture 2
  picture   0, 0.0                                              ; end of the list
Effects_Ember_End:
  picture   "MISLB0", 6.0                                       ; picture 1
  picture   "MISLC0", 6.0                                       ; picture 2
  picture   "MISLD0", 6.0                                       ; picture 3
  picture   0, 0.0                                              ; end of the list
Effects_Green:
  picture   "APLSA0", 5.0                                       ; picture 1
  picture   "APLSB0", 5.0                                       ; picture 2
  picture   0, 0.0                                              ; end of the list
Effects_Green_End:
  picture   "APBXA0", 5.0                                       ; picture 1
  picture   "APBXB0", 5.0                                       ; picture 2
  picture   "APBXC0", 5.0                                       ; picture 3
  picture   "APBXD0", 5.0                                       ; picture 4
  picture   "APBXE0", 5.0                                       ; picture 5
  picture   0, 0.0                                              ; end of the list
Effects_Shell:
  picture   "MISLA1", 1.0                                       ; picture 1
  picture   0, 0.0                                              ; end of the list
Effects_Pictures_End:
  db        0                                                   ; end of all lists

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

  alignb    8                                                   ; addresses need multiples of 8
Effects:
  resb      MAX_EFFECTS*Effect_size                             ; all effects
