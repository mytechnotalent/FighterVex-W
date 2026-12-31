;
; FILE: fight.asm
;
; DESCRIPTION:
; FighterVex Fights. Finds out who is hit by bullets, missiles and explosions, and
; who can see whom. Players and enemies follow the same rules.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern Effect_Blood
extern Effect_Puff
extern EffectAdd
extern Enemies
extern Enemies_Count
extern EnemyHurt
extern EventHit
extern EventHurt
extern Health_Dead
extern HealthHurt
extern MateNext
extern Net_Role
extern Player_Body
extern Trace
extern Trace_From
extern Trace_Part
extern Trace_Place
extern Trace_Way

RAYS                          equ 40                            ; rays of a BFG ball
RAY_DICE                      equ 15                            ; random part of the damage of a ray
RAY_DAMAGE                    equ 59                            ; certain part of the damage of a ray

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Throws dice.
;
; @details Keeps all registers except eax.
;
; @param   ecx  number of sides, at most 65535
; @retval  eax  number from 1 to the number of sides
;
global DiceRoll
DiceRoll:
.DiceRoll_Start:
  mov       eax, [Fight_Seed]                                   ; load the last number
  imul      eax, eax, 1664525                                   ; multiply it
  add       eax, 1013904223                                     ; add an odd number
  mov       [Fight_Seed], eax                                   ; store the new one
  shr       eax, 16                                             ; the upper half is more random
  imul      eax, ecx                                            ; multiply by the sides
  shr       eax, 16                                             ; divide by the range
  inc       eax                                                 ; count from 1
  ret                                                           ; return to caller

;
; @brief   Tests if a way goes through one body.
;
; @details The body is a cylinder. Keeps rcx, rdx, r8 and r9, needs no stack.
;
; @param   rcx  start of the way
; @param   rdx  the way
; @param   r8   body that is never hit
; @param   r9   the body
; @retval  None
;
Test_Body:
.Test_Body_Start:
  cmp       r9, r8                                              ; compare with the body that is never hit
  je        .Test_Body_Return                                   ; branch if it is this one
  movss     xmm0, [r9+Body.x]                                   ; load X of the body
  subss     xmm0, [rcx]                                         ; calculate the way to it
  movss     xmm1, [r9+Body.y]                                   ; load Y of the body
  subss     xmm1, [rcx+4]                                       ; calculate the way to it
  movss     xmm2, [rdx]                                         ; load X of the way
  movss     xmm3, [rdx+4]                                       ; load Y of the way
  movss     xmm4, xmm2                                          ; copy X
  mulss     xmm4, xmm2                                          ; calculate its square
  movss     xmm5, xmm3                                          ; copy Y
  mulss     xmm5, xmm3                                          ; calculate its square
  addss     xmm4, xmm5                                          ; calculate square of the length
  comiss    xmm4, [Fight_Tiny]                                  ; compare with a way straight up or down
  jb        .Test_Body_Upright                                  ; branch if it is one
  movss     xmm5, xmm0                                          ; copy X to the body
  mulss     xmm5, xmm2                                          ; multiply by X of the way
  mulss     xmm2, xmm1                                          ; first half of the distance to the side
  mulss     xmm1, xmm3                                          ; multiply Y to the body by Y of the way
  addss     xmm5, xmm1                                          ; calculate how far the body is along the way
  mulss     xmm0, xmm3                                          ; second half of the distance to the side
  subss     xmm2, xmm0                                          ; calculate the distance to the side
  mulss     xmm2, xmm2                                          ; calculate its square
  divss     xmm2, xmm4                                          ; divide by the length
  movss     xmm3, [r9+Body.radius]                              ; load radius of the body
  addss     xmm3, [Fight_Wide]                                  ; add radius of the missile
  mulss     xmm3, xmm3                                          ; calculate the square
  subss     xmm3, xmm2                                          ; calculate half of the chord
  xorps     xmm0, xmm0                                          ; load 0
  comiss    xmm3, xmm0                                          ; compare with 0
  jbe       .Test_Body_Return                                   ; branch if the way passes by
  comiss    xmm5, xmm0                                          ; test where the body is
  jb        .Test_Body_Return                                   ; branch if it is behind the start
  divss     xmm5, xmm4                                          ; calculate part of the way to its middle
  divss     xmm3, xmm4                                          ; divide the chord by the length
  sqrtss    xmm3, xmm3                                          ; calculate its part of the way
  movss     xmm1, xmm5                                          ; copy the part to the middle
  subss     xmm1, xmm3                                          ; calculate the part to its front
  maxss     xmm1, xmm0                                          ; the start can be inside
  movss     xmm4, xmm1                                          ; test the front first
.Test_Body_Height:
  comiss    xmm4, [Fight_Best]                                  ; compare with the nearest hit
  jae       .Test_Body_Return                                   ; branch if something is in front
  movss     xmm2, [rdx+8]                                       ; load the way upward
  mulss     xmm2, xmm4                                          ; calculate the part of it
  addss     xmm2, [rcx+8]                                       ; calculate the height there
  subss     xmm2, [r9+Body.z]                                   ; count from the feet
  addss     xmm2, [Fight_Wide]                                  ; add radius of the missile
  comiss    xmm2, xmm0                                          ; compare with the feet
  jb        .Test_Body_Other                                    ; branch if it is below
  subss     xmm2, [Fight_Wide]                                  ; remove the radius
  subss     xmm2, [Fight_Wide]                                  ; subtract it for the other side
  comiss    xmm2, [r9+Body.height]                              ; compare with the head
  jbe       .Test_Body_Hit                                      ; branch if it is not above
.Test_Body_Other:
  comiss    xmm4, xmm5                                          ; test if the middle is done
  jae       .Test_Body_Return                                   ; branch if both places miss
  movss     xmm4, xmm5                                          ; test the middle
  jmp       .Test_Body_Height                                   ; repeat for the middle
.Test_Body_Hit:
  movss     [Fight_Best], xmm4                                  ; store the part of the way
  mov       [Fight_Found], r9                                   ; store the body
.Test_Body_Return:
  ret                                                           ; return to caller
.Test_Body_Upright:
  mulss     xmm0, xmm0                                          ; calculate square of the way along X
  mulss     xmm1, xmm1                                          ; calculate square of the way along Y
  addss     xmm0, xmm1                                          ; calculate square of the distance
  movss     xmm1, [r9+Body.radius]                              ; load radius of the body
  mulss     xmm1, xmm1                                          ; calculate its square
  comiss    xmm0, xmm1                                          ; compare them
  jae       .Test_Body_Return                                   ; branch if the way passes by
  xorps     xmm0, xmm0                                          ; load 0
  xorps     xmm4, xmm4                                          ; test the start
  movss     xmm5, xmm0                                          ; there is no other place
  jmp       .Test_Body_Height                                   ; branch to the height

;
; @brief   Finds the first body on a way.
;
; @details Fight_Wide makes the way wider, for missiles.
;
; @param   rcx  start of the way
; @param   rdx  the way
; @param   r8   body that is never hit
; @param   xmm3 part of the way that is free of walls
; @retval  rax  the body, or 0
; @retval  xmm0 part of the way in front of it
;
global FightFind
FightFind:
.FightFind_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  movss     [Fight_Best], xmm3                                  ; only things in front of the wall count
  mov       qword [Fight_Found], 0                              ; nothing is found yet
  mov       rbx, [Enemies]                                      ; load the first enemy
  mov       esi, [Enemies_Count]                                ; load number of enemies
  xor       r9d, r9d                                            ; start with the first player
  test      r8, r8                                              ; test who shoots
  jz        .FightFind_Player                                   ; branch if it is nobody
  cmp       dword [r8+Body.kind], BODY_PLAYER                   ; test for a player
  je        .FightFind_Next                                     ; branch if so, shots of players go through players
.FightFind_Player:
  call      MateNext                                            ; get a player who lives
  test      r9, r9                                              ; test it
  jz        .FightFind_Next                                     ; branch if all are tested
  call      Test_Body                                           ; test the player
  jmp       .FightFind_Player                                   ; repeat for the next player
.FightFind_Next:
  sub       esi, 1                                              ; count down
  js        .FightFind_Done                                     ; branch if all are tested
  mov       r9, rbx                                             ; load the enemy
  add       rbx, Enemy_size                                     ; go to the next one
  cmp       dword [r9+Enemy.health], 0                          ; test if it lives
  jle       .FightFind_Next                                     ; branch if not
  call      Test_Body                                           ; test the enemy
  jmp       .FightFind_Next                                     ; repeat for the next enemy
.FightFind_Done:
  mov       rax, [Fight_Found]                                  ; load result
  movss     xmm0, [Fight_Best]                                  ; load the part of the way
.FightFind_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if one body sees another.
;
; @details The look goes from head to head. Bodies do not hide each other.
;
; @param   rcx  body that looks
; @param   rdx  body that is looked for
; @retval  eax  1 if there is no wall between them, else 0
;
global FightSight
FightSight:
.from                         equ 32                            ; place of the first head
.way                          equ 48                            ; place of the way
.FightSight_Push_Registers:
  sub       rsp, 72                                             ; reserve space for both places
.FightSight_Heads:
  movss     xmm0, [rcx+Body.height]                             ; load height of the first body
  mulss     xmm0, [Fight_Head]                                  ; calculate height of its eyes
  addss     xmm0, [rcx+Body.z]                                  ; add the feet
  movss     xmm1, [rdx+Body.height]                             ; load height of the second body
  mulss     xmm1, [Fight_Head]                                  ; calculate height of its eyes
  addss     xmm1, [rdx+Body.z]                                  ; add the feet
  subss     xmm1, xmm0                                          ; calculate the way upward
  movss     [rsp+.from+8], xmm0                                 ; store the height
  movss     [rsp+.way+8], xmm1                                  ; store the way upward
  movsd     xmm0, [rcx+Body.x]                                  ; load the first place
  movsd     xmm1, [rdx+Body.x]                                  ; load the second place
  subps     xmm1, xmm0                                          ; calculate the way
  movsd     [rsp+.from], xmm0                                   ; store the place
  movsd     [rsp+.way], xmm1                                    ; store the way
  lea       rcx, [rsp+.from]                                    ; load the start
  lea       rdx, [rsp+.way]                                     ; load the way
  call      Trace                                               ; look for a wall
  cmp       eax, TRACE_FREE                                     ; compare with a free way
  sete      al                                                  ; set 1 if it is free
  movzx     eax, al                                             ; extend the result
.FightSight_Pop_Registers:
  add       rsp, 72                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Hurts a body.
;
; @details Fight_From must hold the place where the hit comes from.
;
; @param   rcx  the body
; @param   edx  damage
; @param   r8   body that caused it, or 0
; @retval  None
;
global FightHurt
FightHurt:
.FightHurt_Start:
  lea       rax, [Player_Body]                                  ; load the player
  cmp       rcx, rax                                            ; compare with the body
  je        HealthHurt                                          ; branch if the player is hurt
  cmp       dword [rcx+Body.kind], BODY_PLAYER                  ; test for another player
  je        EventHurt                                           ; branch if so, that computer takes the health
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       EnemyHurt                                           ; branch if the enemies think here
  cmp       r8, rax                                             ; test who did it
  je        EventHit                                            ; branch if it was this player, the host hurts the enemy
  ret                                                           ; return to caller, others tell the host themselves

;
; @brief   Calculates how a hit pushes a body.
;
; @details Needs no stack.
;
; @param   rcx  the body
; @param   edx  damage
; @retval  xmm0 speed along X
; @retval  xmm1 speed along Y
;
global FightPush
FightPush:
.FightPush_Start:
  movss     xmm0, [rcx+Body.x]                                  ; load X of the body
  subss     xmm0, [Fight_From]                                  ; calculate the way of the hit
  movss     xmm1, [rcx+Body.y]                                  ; load Y of the body
  subss     xmm1, [Fight_From+4]                                ; calculate the way of the hit
  movss     xmm2, xmm0                                          ; copy X
  mulss     xmm2, xmm2                                          ; calculate its square
  movss     xmm3, xmm1                                          ; copy Y
  mulss     xmm3, xmm3                                          ; calculate its square
  addss     xmm2, xmm3                                          ; calculate square of the distance
  sqrtss    xmm2, xmm2                                          ; calculate the distance
  maxss     xmm2, [Fight_One]                                   ; never divide by zero
  cvtsi2ss  xmm3, edx                                           ; load the damage
  mulss     xmm3, [Fight_Force]                                 ; calculate the speed
  divss     xmm3, xmm2                                          ; divide by the distance
  mulss     xmm0, xmm3                                          ; calculate speed along X
  mulss     xmm1, xmm3                                          ; calculate speed along Y
  ret                                                           ; return to caller

;
; @brief   Shoots one bullet.
;
; @details The end of the bullet is in Trace_Place. A body bleeds, a barrel does
;          not.
;
; @param   rcx  start of the bullet
; @param   rdx  its way
; @param   r8d  damage
; @param   r9   body that shoots
; @retval  eax  TRACE_ number
;
global FightBullet
FightBullet:
.wall                         equ 32                            ; place of what the wall says
.FightBullet_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 48                                             ; reserve space for calls
  mov       esi, r8d                                            ; keep the damage
  mov       rdi, r9                                             ; keep the shooter
.FightBullet_Trace:
  call      Trace                                               ; look for a wall
  mov       [rsp+.wall], eax                                    ; keep the result
  mov       dword [Fight_Wide], 0                               ; a bullet has no width
  lea       rcx, [Trace_From]                                   ; load the start
  lea       rdx, [Trace_Way]                                    ; load the way
  mov       r8, rdi                                             ; the shooter is never hit
  movss     xmm3, [Trace_Part]                                  ; load the free part
  call      FightFind                                           ; look for a body
  mov       rbx, rax                                            ; keep the body
  mov       eax, [rsp+.wall]                                    ; load result, what the wall says
  test      rbx, rbx                                            ; test the body
  jz        .FightBullet_Pop_Registers                          ; branch if nobody is hit
.FightBullet_Hit:
  shufps    xmm0, xmm0, 0                                       ; copy the part to all places
  movups    xmm1, [Trace_Way]                                   ; load the way
  mulps     xmm0, xmm1                                          ; calculate the way to the body
  movups    xmm1, [Trace_From]                                  ; load the start
  addps     xmm0, xmm1                                          ; calculate the place
  movups    [Trace_Place], xmm0                                 ; store it
  mov       rax, [Trace_From]                                   ; load place of the shooter
  mov       [Fight_From], rax                                   ; the hit comes from there
  mov       rcx, rbx                                            ; load the body
  mov       edx, esi                                            ; load the damage
  mov       r8, rdi                                             ; load the shooter
  call      FightHurt                                           ; hurt it
  cmp       dword [rbx+Body.kind], BODY_PLAYER                  ; test for a player
  je        .FightBullet_Done                                   ; branch if blood would hide the view
  lea       rcx, [Effect_Blood]                                 ; load blood
  lea       rax, [Effect_Puff]                                  ; load smoke
  cmp       dword [rbx+Body.kind], BODY_THING                   ; test for a barrel
  cmove     rcx, rax                                            ; barrels do not bleed
  lea       rdx, [Trace_Place]                                  ; load the place
  lea       r8, [Fight_Upward]                                  ; load the direction
  xor       r9d, r9d                                            ; it belongs to nobody
  call      EffectAdd                                           ; show it
.FightBullet_Done:
  mov       eax, TRACE_BODY                                     ; load result, a body is hit
.FightBullet_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Hurts one body with an explosion.
;
; @details The damage gets one less with every unit of distance. Walls protect.
;
; @param   rcx  the body
; @retval  None
;
Blast_Body:
.Blast_Body_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the body
.Blast_Body_Distance:
  cmp       dword [rbx+Body.tough], 0                           ; test if it is tough
  jne       .Blast_Body_Pop_Registers                           ; branch if it does not feel this
  movss     xmm0, [rbx+Body.x]                                  ; load X of the body
  subss     xmm0, [Fight_Burst+Body.x]                          ; calculate the way
  movss     xmm1, [rbx+Body.y]                                  ; load Y of the body
  subss     xmm1, [Fight_Burst+Body.y]                          ; calculate the way
  andps     xmm0, [Fight_Positive]                              ; remove the sign
  andps     xmm1, [Fight_Positive]                              ; remove the sign
  maxss     xmm0, xmm1                                          ; take the longer way
  subss     xmm0, [rbx+Body.radius]                             ; count from the edge of the body
  movss     xmm1, [rbx+Body.height]                             ; load height of the body
  mulss     xmm1, [Fight_Half]                                  ; calculate its middle
  movss     xmm2, xmm1                                          ; copy half of the height
  addss     xmm2, [rbx+Body.z]                                  ; add the feet
  subss     xmm2, [Fight_Burst+Body.z]                          ; calculate the way upward
  andps     xmm2, [Fight_Positive]                              ; remove the sign
  subss     xmm2, xmm1                                          ; count from feet or head
  maxss     xmm0, xmm2                                          ; take the longer way
  xorps     xmm1, xmm1                                          ; load 0
  maxss     xmm0, xmm1                                          ; the explosion can be inside
  cvttss2si eax, xmm0                                           ; convert the distance
  mov       esi, [Fight_Power]                                  ; load the damage
  sub       esi, eax                                            ; subtract the distance
  jle       .Blast_Body_Pop_Registers                           ; branch if it is too far away
.Blast_Body_Hurt:
  lea       rcx, [Fight_Burst]                                  ; load the explosion
  mov       rdx, rbx                                            ; load the body
  call      FightSight                                          ; look for a wall
  test      eax, eax                                            ; test the result
  jz        .Blast_Body_Pop_Registers                           ; branch if a wall protects it
  mov       rax, [Fight_Burst+Body.x]                           ; load place of the explosion
  mov       [Fight_From], rax                                   ; the hit comes from there
  mov       rcx, rbx                                            ; load the body
  mov       edx, esi                                            ; load the damage
  mov       r8, [Fight_Source]                                  ; load who caused it
  call      FightHurt                                           ; hurt it
.Blast_Body_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Hurts everybody near an explosion.
;
; @details None.
;
; @param   rcx  place of the explosion
; @param   edx  damage in the middle
; @param   r8   body that caused it, or 0
; @retval  None
;
global FightBlast
FightBlast:
.FightBlast_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rax, [rcx]                                          ; load X and Y
  mov       [Fight_Burst+Body.x], rax                           ; store them
  mov       eax, [rcx+8]                                        ; load the height
  mov       [Fight_Burst+Body.z], eax                           ; store it
  mov       [Fight_Power], edx                                  ; store the damage
  mov       [Fight_Source], r8                                  ; store who caused it
  cmp       dword [Health_Dead], 0                              ; test if the player lives
  jne       .FightBlast_Enemies                                 ; branch if not
  lea       rcx, [Player_Body]                                  ; load the player
  call      Blast_Body                                          ; hurt the player
.FightBlast_Enemies:
  mov       rbx, [Enemies]                                      ; load the first enemy
  mov       esi, [Enemies_Count]                                ; load number of enemies
.FightBlast_Next:
  sub       esi, 1                                              ; count down
  js        .FightBlast_Pop_Registers                           ; branch if all are done
  mov       rcx, rbx                                            ; load the enemy
  add       rbx, Enemy_size                                     ; go to the next one
  cmp       dword [rcx+Enemy.health], 0                         ; test if it lives
  jle       .FightBlast_Next                                    ; branch if not
  call      Blast_Body                                          ; hurt it
  jmp       .FightBlast_Next                                    ; repeat for the next enemy
.FightBlast_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Counts the rays of a BFG ball that hit an enemy.
;
; @details 40 rays fill a quarter of a circle. Wide and near enemies get more.
;
; @param   rcx  the enemy
; @retval  eax  number of rays, 0 if it is not in front
;
Count_Rays:
.Count_Rays_Start:
  xor       eax, eax                                            ; load result, no ray
  movss     xmm0, [rcx+Body.x]                                  ; load X of the enemy
  subss     xmm0, [Player_Body+Body.x]                          ; calculate the way to it
  movss     xmm1, [rcx+Body.y]                                  ; load Y of the enemy
  subss     xmm1, [Player_Body+Body.y]                          ; calculate the way to it
  movss     xmm2, xmm0                                          ; copy X
  mulss     xmm2, xmm2                                          ; calculate its square
  movss     xmm3, xmm1                                          ; copy Y
  mulss     xmm3, xmm3                                          ; calculate its square
  addss     xmm2, xmm3                                          ; calculate square of the distance
  sqrtss    xmm2, xmm2                                          ; calculate the distance
  maxss     xmm2, [Fight_One]                                   ; never divide by zero
  comiss    xmm2, [Fight_Rays_Reach]                            ; compare with the longest ray
  ja        .Count_Rays_Return                                  ; branch if it is too far away
  mulss     xmm0, [Fight_Aim]                                   ; multiply by X of the shot
  mulss     xmm1, [Fight_Aim+4]                                 ; multiply by Y of the shot
  addss     xmm0, xmm1                                          ; calculate how far it is in front
  divss     xmm0, xmm2                                          ; divide by the distance
  comiss    xmm0, [Fight_Corner]                                ; compare with the edge of the rays
  jb        .Count_Rays_Return                                  ; branch if it is outside
  movss     xmm0, [rcx+Body.radius]                             ; load its radius
  mulss     xmm0, [Fight_Rays_Part]                             ; multiply by the rays in one unit
  divss     xmm0, xmm2                                          ; divide by the distance
  cvttss2si eax, xmm0                                           ; convert the number
  inc       eax                                                 ; at least one ray hits
  mov       edx, RAYS                                           ; load number of all rays
  cmp       eax, edx                                            ; compare the numbers
  cmova     eax, edx                                            ; use at most all rays
.Count_Rays_Return:
  ret                                                           ; return to caller

;
; @brief   Hurts all enemies in front of the player, after a BFG ball hit.
;
; @details None.
;
; @param   rcx  direction of the ball as X and Y
; @retval  None
;
global FightSpray
FightSpray:
.FightSpray_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
.FightSpray_Aim:
  movss     xmm0, [rcx]                                         ; load X
  movss     xmm1, [rcx+4]                                       ; load Y
  movss     xmm2, xmm0                                          ; copy X
  mulss     xmm2, xmm2                                          ; calculate its square
  movss     xmm3, xmm1                                          ; copy Y
  mulss     xmm3, xmm3                                          ; calculate its square
  addss     xmm2, xmm3                                          ; calculate square of the length
  sqrtss    xmm2, xmm2                                          ; calculate the length
  maxss     xmm2, [Fight_Tiny]                                  ; never divide by zero
  divss     xmm0, xmm2                                          ; make X a direction
  divss     xmm1, xmm2                                          ; make Y a direction
  movss     [Fight_Aim], xmm0                                   ; store X
  movss     [Fight_Aim+4], xmm1                                 ; store Y
  mov       rbx, [Enemies]                                      ; load the first enemy
  mov       esi, [Enemies_Count]                                ; load number of enemies
.FightSpray_Next:
  sub       esi, 1                                              ; count down
  js        .FightSpray_Pop_Registers                           ; branch if all are done
  mov       rcx, rbx                                            ; load the enemy
  add       rbx, Enemy_size                                     ; go to the next one
  cmp       dword [rcx+Enemy.health], 0                         ; test if it lives
  jle       .FightSpray_Next                                    ; branch if not
  call      Count_Rays                                          ; count the rays that hit
  mov       edi, eax                                            ; keep the number
  test      eax, eax                                            ; test the number
  jz        .FightSpray_Next                                    ; branch if it is not hit
  lea       rcx, [Player_Body]                                  ; load the player
  lea       rdx, [rbx-Enemy_size]                               ; load the enemy
  call      FightSight                                          ; look for a wall
  test      eax, eax                                            ; test the result
  jz        .FightSpray_Next                                    ; branch if a wall protects it
  mov       ecx, RAY_DICE                                       ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  lea       edx, [rax+RAY_DAMAGE]                               ; calculate damage of one ray
  imul      edx, edi                                            ; multiply by the rays
  mov       rax, [Player_Body+Body.x]                           ; load place of the player
  mov       [Fight_From], rax                                   ; the hit comes from there
  lea       rcx, [rbx-Enemy_size]                               ; load the enemy
  lea       r8, [Player_Body]                                   ; load the player
  call      FightHurt                                           ; hurt it
  jmp       .FightSpray_Next                                    ; repeat for the next enemy
.FightSpray_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

  align     16                                                  ; andps needs multiples of 16
Fight_Positive:
  dd        0x7FFFFFFF, 0, 0, 0                                 ; removes a sign
Fight_Upward:
  dd        0.0, 0.0, 1.0                                       ; direction upward
Fight_Tiny:
  dd        0.00001                                             ; square of a way that has no length
Fight_One:
  dd        1.0                                                 ; one
Fight_Half:
  dd        0.5                                                 ; one half
Fight_Head:
  dd        0.75                                                ; part of the height where the eyes are
Fight_Force:
  dd        4.375                                               ; speed for each point of damage
Fight_Corner:
  dd        0.70710678                                          ; edge of the rays, 45 degrees to the side
Fight_Rays_Reach:
  dd        1024.0                                              ; length of the rays
Fight_Rays_Part:
  dd        50.93                                               ; rays for one unit of radius at distance 1

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

global Fight_From                                               ; accessible to other modules
global Fight_Wide                                               ; accessible to other modules
  alignb    16                                                  ; movups is faster on multiples of 16
Fight_Burst:
  resb      Body_size                                           ; explosion, as a body without a size
Fight_Found:
  resq      1                                                   ; nearest body
Fight_Source:
  resq      1                                                   ; who caused the explosion
Fight_From:
  resd      2                                                   ; where a hit comes from
Fight_Aim:
  resd      2                                                   ; direction of a BFG ball
Fight_Best:
  resd      1                                                   ; part of the way in front of the nearest body
Fight_Wide:
  resd      1                                                   ; half of the width of a missile
Fight_Power:
  resd      1                                                   ; damage of the explosion
Fight_Seed:
  resd      1                                                   ; last random number
