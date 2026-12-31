;
; FILE: enemies.asm
;
; DESCRIPTION:
; FighterVex Enemies. Lets the enemies of the map look, listen, hunt, attack, feel
; pain and die. What each one can do is in enemy_kinds.asm.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern atan2f
extern BodyFindGround
extern BodyFits
extern BodyLine
extern BodyMove
extern CopyMove
extern CopyStart
extern cosf
extern DiceRoll
extern Effect_Puff
extern EffectAdd
extern Enemy_Frames
extern Enemy_Kinds
extern EventBlast
extern EventDrop
extern EventSoundAt
extern Fight_From
extern FightBlast
extern FightBullet
extern FightHurt
extern FightPush
extern FightSight
extern GridCell
extern Health_Dead
extern Items_Alone
extern ItemsDrop
extern ItemsSkill
extern Map_Thing_Count
extern Map_Things
extern MapFindSector
extern Mate_Kind
extern MateNear
extern MateNext
extern MemAlloc
extern MemFree
extern Movers_Moved
extern MoverTrigger
extern Net_Role
extern NoiseHeard
extern NoiseLoad
extern Player_Body
extern Player_Time
extern Player_View
extern sinf
extern SoundFind
extern SpriteShow
extern TexFind
extern Trace_Place
extern WadGetLump

SIDES                         equ 8                             ; sides of an enemy
LISTS                         equ 7                             ; lists of pictures of a kind
SOUNDS                        equ 6                             ; sounds of a kind
WAYS                          equ 8                             ; ways that are tried
DOOR_USE                      equ 1                             ; line: usual door that is opened by hand
BARREL_DAMAGE                 equ 128                           ; damage of a barrel
REACTION                      equ 8                             ; steps between waking up and the first shot
REST_STEPS                    equ 2                             ; steps of rest after an attack
CHANCE_DICE                   equ 256                           ; dice for a chance
SPREAD_DICE                   equ 256                           ; dice for the spread of bullets
BULLET_DICE                   equ 5                             ; dice for the damage of a bullet
SWAY_DICE                     equ 64                            ; dice for a way that is not straight
STEPS_DICE                    equ 16                            ; dice for the number of steps
START_DICE                    equ 10                            ; dice for the first look
AGAIN_STOPS                   equ 40                            ; chance of 256 to stop to shoot
TALKS                         equ 3                             ; chance of 256 to talk with each step
SHOT_NEAR                     equ 64                            ; distance in which it always shoots
SHOT_FAR                      equ 128                           ; more of it for enemies that cannot bite
SHOT_LEAST                    equ 200                           ; 256 less the least chance to shoot

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Starts a list of pictures.
;
; @details The first picture comes with the next step, so nothing happens twice.
;
; @param   rcx  the enemy
; @param   rdx  first picture, or 0 to change nothing
; @param   r8d  new state
; @retval  None
;
Set_List:
.Set_List_Start:
  test      rdx, rdx                                            ; test the list
  jz        .Set_List_Return                                    ; branch if there is none
  sub       rdx, EnemyFrame_size                                ; go in front of the first picture
  mov       [rcx+Enemy.frame], rdx                              ; store the place
  mov       [rcx+Enemy.state], r8d                              ; store the state
  mov       dword [rcx+Enemy.time], 0                           ; show it at once
.Set_List_Return:
  ret                                                           ; return to caller

;
; @brief   Tests if the target of an enemy lives.
;
; @details Needs no stack.
;
; @param   rcx  the enemy
; @retval  eax  1 if there is a target that lives, else 0
;
Target_Lives:
.Target_Lives_Start:
  xor       eax, eax                                            ; load result, no target
  mov       rdx, [rcx+Enemy.target]                             ; load the target
  test      rdx, rdx                                            ; test it
  jz        .Target_Lives_Return                                ; branch if there is none
  lea       r8, [Player_Body]                                   ; load the player
  cmp       rdx, r8                                             ; compare with the target
  je        .Target_Lives_Player                                ; branch if it is the player
  cmp       dword [rdx+Enemy.health], 0                         ; test health of the other enemy
  setg      al                                                  ; set 1 if it lives
  ret                                                           ; return to caller
.Target_Lives_Player:
  cmp       dword [Health_Dead], 0                              ; test if the player lives
  sete      al                                                  ; set 1 if so
.Target_Lives_Return:
  ret                                                           ; return to caller

;
; @brief   Measures the way to the target.
;
; @details The result is also in Enemies_To and Enemies_Far. Needs no stack.
;
; @param   rcx  the enemy, it must have a target
; @retval  xmm0 distance on the floor
;
Measure_Target:
.Measure_Target_Start:
  mov       rdx, [rcx+Enemy.target]                             ; load the target
  movss     xmm0, [rdx+Body.height]                             ; load its height
  mulss     xmm0, [Enemies_Half]                                ; calculate its middle
  addss     xmm0, [rdx+Body.z]                                  ; add the feet
  movss     xmm1, [rcx+Body.height]                             ; load height of the enemy
  mulss     xmm1, [Enemies_Hand]                                ; calculate height of its hand
  addss     xmm1, [rcx+Body.z]                                  ; add the feet
  subss     xmm0, xmm1                                          ; calculate the way upward
  movss     [Enemies_To+8], xmm0                                ; store it
  movss     xmm0, [rdx+Body.x]                                  ; load X of the target
  subss     xmm0, [rcx+Body.x]                                  ; calculate the way along X
  movss     [Enemies_To], xmm0                                  ; store it
  movss     xmm1, [rdx+Body.y]                                  ; load Y of the target
  subss     xmm1, [rcx+Body.y]                                  ; calculate the way along Y
  movss     [Enemies_To+4], xmm1                                ; store it
  mulss     xmm0, xmm0                                          ; calculate square of X
  mulss     xmm1, xmm1                                          ; calculate square of Y
  addss     xmm0, xmm1                                          ; calculate square of the distance
  sqrtss    xmm0, xmm0                                          ; calculate the distance
  movss     [Enemies_Far], xmm0                                 ; store it
  ret                                                           ; return to caller

;
; @brief   Turns an enemy to its target.
;
; @details None.
;
; @param   rcx  the enemy, it must have a target
; @retval  None
;
Face_Target:
.Face_Target_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  call      Measure_Target                                      ; get the way to the target
  movss     xmm0, [Enemies_To+4]                                ; load Y
  movss     xmm1, [Enemies_To]                                  ; load X
  call      atan2f                                              ; calculate the angle
  movss     [rbx+Enemy.turn], xmm0                              ; store it
.Face_Target_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if an enemy can bite its target.
;
; @details None.
;
; @param   rcx  the enemy, it must have a target
; @retval  eax  1 if the target is near enough, else 0
;
Can_Bite:
.Can_Bite_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  call      Measure_Target                                      ; get the distance
  mov       rdx, [rcx+Enemy.target]                             ; load the target
  subss     xmm0, [rdx+Body.radius]                             ; count from its edge
  xor       eax, eax                                            ; load result, too far
  comiss    xmm0, [Enemies_Reach]                               ; compare with the reach
  jae       .Can_Bite_Pop_Registers                             ; branch if it is too far away
  movss     xmm1, [rdx+Body.z]                                  ; load feet of the target
  subss     xmm1, [rcx+Body.z]                                  ; calculate the way upward
  comiss    xmm1, [rcx+Body.height]                             ; compare with the head of the enemy
  ja        .Can_Bite_Pop_Registers                             ; branch if the target is above it
  addss     xmm1, [rdx+Body.height]                             ; calculate the way to its head
  xorps     xmm0, xmm0                                          ; load 0
  comiss    xmm1, xmm0                                          ; compare with the feet of the enemy
  jb        .Can_Bite_Pop_Registers                             ; branch if the target is below it
  call      FightSight                                          ; look for a wall
.Can_Bite_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Bites the target.
;
; @details Nothing happens if the target went away.
;
; @param   rcx  the enemy, it must have a target
; @retval  None
;
Bite:
.Bite_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  call      Face_Target                                         ; turn to the target
  mov       rcx, rbx                                            ; load the enemy
  call      Can_Bite                                            ; test the distance
  test      eax, eax                                            ; test the result
  jz        .Bite_Pop_Registers                                 ; branch if it is too far away
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rcx, [rax+EnemyKind.bite]                           ; load its sound
  mov       rdx, rbx                                            ; load the place
  call      EventSoundAt                                        ; play it
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       ecx, [rax+EnemyKind.dice]                           ; load the sides of the dice
  mov       edx, [rax+EnemyKind.damage]                         ; load the damage
  call      DiceRoll                                            ; throw it
  imul      edx, eax                                            ; calculate the damage
  mov       rax, [rbx+Body.x]                                   ; load place of the enemy
  mov       [Fight_From], rax                                   ; the hit comes from there
  mov       rcx, [rbx+Enemy.target]                             ; load the target
  mov       r8, rbx                                             ; load the enemy
  call      FightHurt                                           ; hurt the target
.Bite_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Shoots the bullets of an enemy.
;
; @details Two dice make most bullets go near the middle.
;
; @param   rcx  the enemy, it must have a target
; @retval  None
;
Shoot_Bullets:
.from                         equ 32                            ; place of the start
.way                          equ 48                            ; place of the way
.Shoot_Bullets_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 72                                             ; reserve space for places
  mov       rbx, rcx                                            ; keep the enemy
  call      Face_Target                                         ; turn to the target
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       esi, [rax+EnemyKind.bullets]                        ; load number of bullets
  mov       rcx, [rax+EnemyKind.attack]                         ; load sound of the shot
  mov       rdx, rbx                                            ; load the place
  call      EventSoundAt                                        ; play it
.Shoot_Bullets_Next:
  sub       esi, 1                                              ; count down
  js        .Shoot_Bullets_Pop_Registers                        ; branch if all are shot
  mov       rcx, rbx                                            ; load the enemy
  call      Measure_Target                                      ; get the way, a hit can change it
  movss     xmm1, [Enemies_To+8]                                ; load the way upward
  maxss     xmm0, [Enemies_One]                                 ; never divide by zero
  divss     xmm1, xmm0                                          ; calculate the slope
  mulss     xmm1, [Enemies_Range]                               ; multiply by the range
  movss     [rsp+.way+8], xmm1                                  ; store it
  mov       ecx, SPREAD_DICE                                    ; load the sides of the dice
  call      DiceRoll                                            ; throw the first
  mov       edx, eax                                            ; keep it
  call      DiceRoll                                            ; throw the second
  sub       eax, edx                                            ; subtract them
  cvtsi2ss  xmm0, eax                                           ; convert the number
  mulss     xmm0, [Enemies_Spread]                              ; calculate the angle
  addss     xmm0, [rbx+Enemy.turn]                              ; add the angle of the enemy
  movss     [rsp+.from], xmm0                                   ; keep the angle
  call      cosf                                                ; calculate X
  mulss     xmm0, [Enemies_Range]                               ; multiply by the range
  movss     [rsp+.way], xmm0                                    ; store it
  movss     xmm0, [rsp+.from]                                   ; load the angle
  call      sinf                                                ; calculate Y
  mulss     xmm0, [Enemies_Range]                               ; multiply by the range
  movss     [rsp+.way+4], xmm0                                  ; store it
  mov       rcx, rbx                                            ; load the enemy
  lea       rdx, [rsp+.from]                                    ; load address of the start
  call      Hand_Place                                          ; calculate the start
  mov       ecx, BULLET_DICE                                    ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  lea       r8d, [rax+rax*2]                                    ; calculate the damage, 3 to 15
  lea       rcx, [rsp+.from]                                    ; load the start
  lea       rdx, [rsp+.way]                                     ; load the way
  mov       r9, rbx                                             ; load the enemy
  call      FightBullet                                         ; shoot
  cmp       eax, TRACE_HIT                                      ; compare with a wall
  jne       .Shoot_Bullets_Next                                 ; branch if no wall is hit
  lea       rcx, [Effect_Puff]                                  ; load smoke
  lea       rdx, [Trace_Place]                                  ; load the place
  lea       r8, [Enemies_Upward]                                ; load the direction
  xor       r9d, r9d                                            ; it belongs to nobody
  call      EffectAdd                                           ; show it
  jmp       .Shoot_Bullets_Next                                 ; repeat for the next bullet
.Shoot_Bullets_Pop_Registers:
  add       rsp, 72                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Calculates where the hand of an enemy is.
;
; @details Needs no stack.
;
; @param   rcx  the enemy
; @param   rdx  where the place goes
; @retval  None
;
Hand_Place:
.Hand_Place_Start:
  mov       rax, [rcx+Body.x]                                   ; load X and Y
  mov       [rdx], rax                                          ; store them
  movss     xmm0, [rcx+Body.height]                             ; load the height
  mulss     xmm0, [Enemies_Hand]                                ; calculate height of the hand
  addss     xmm0, [rcx+Body.z]                                  ; add the feet
  movss     [rdx+8], xmm0                                       ; store it
  ret                                                           ; return to caller

;
; @brief   Throws the missiles of an enemy.
;
; @details More than one missile spread to the sides.
;
; @param   rcx  the enemy, it must have a target
; @retval  None
;
Throw_Missiles:
.from                         equ 32                            ; place of the start
.way                          equ 48                            ; place of the direction
.side                         equ 60                            ; place of the angle to the side
.Throw_Missiles_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 72                                             ; reserve space for places
  mov       rbx, rcx                                            ; keep the enemy
  call      Face_Target                                         ; turn to the target
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       esi, [rax+EnemyKind.count]                          ; load number of missiles
  mov       rcx, [rax+EnemyKind.attack]                         ; load sound of the shot
  mov       rdx, rbx                                            ; load the place
  call      EventSoundAt                                        ; play it
  lea       eax, [rsi-1]                                        ; count the gaps
  cvtsi2ss  xmm0, eax                                           ; convert the number
  mulss     xmm0, [Enemies_Gap]                                 ; calculate half of all gaps
  addss     xmm0, [rbx+Enemy.turn]                              ; add the angle of the enemy
  movss     [rsp+.side], xmm0                                   ; store the first angle
.Throw_Missiles_Next:
  sub       esi, 1                                              ; count down
  js        .Throw_Missiles_Pop_Registers                       ; branch if all are thrown
  movss     xmm0, [Enemies_Far]                                 ; load the distance
  movss     xmm1, [Enemies_To+8]                                ; load the way upward
  maxss     xmm0, [Enemies_One]                                 ; never divide by zero
  divss     xmm1, xmm0                                          ; calculate the slope
  movss     xmm2, xmm1                                          ; copy it
  mulss     xmm2, xmm2                                          ; calculate its square
  addss     xmm2, [Enemies_One]                                 ; calculate square of the length
  sqrtss    xmm2, xmm2                                          ; calculate the length
  divss     xmm1, xmm2                                          ; make it a direction
  movss     [rsp+.way+8], xmm1                                  ; store the way upward
  movss     xmm0, [Enemies_One]                                 ; load 1
  divss     xmm0, xmm2                                          ; calculate the part along the floor
  movss     [rsp+.from], xmm0                                   ; keep it
  movss     xmm0, [rsp+.side]                                   ; load the angle
  call      cosf                                                ; calculate X
  mulss     xmm0, [rsp+.from]                                   ; multiply by the part
  movss     [rsp+.way], xmm0                                    ; store it
  movss     xmm0, [rsp+.side]                                   ; load the angle
  call      sinf                                                ; calculate Y
  mulss     xmm0, [rsp+.from]                                   ; multiply by the part
  movss     [rsp+.way+4], xmm0                                  ; store it
  movss     xmm0, [rsp+.side]                                   ; load the angle
  subss     xmm0, [Enemies_Gap]                                 ; go one half to the next one
  subss     xmm0, [Enemies_Gap]                                 ; go the other half
  movss     [rsp+.side], xmm0                                   ; store the angle
  mov       rcx, rbx                                            ; load the enemy
  lea       rdx, [rsp+.from]                                    ; load address of the start
  call      Hand_Place                                          ; calculate the start
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rcx, [rax+EnemyKind.missile]                        ; load the missile
  lea       rdx, [rsp+.from]                                    ; load the start
  lea       r8, [rsp+.way]                                      ; load the direction
  mov       r9, rbx                                             ; load the owner
  call      EffectAdd                                           ; throw it
  jmp       .Throw_Missiles_Next                                ; repeat for the next one
.Throw_Missiles_Pop_Registers:
  add       rsp, 72                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Bites a near target, or throws at a far one.
;
; @details None.
;
; @param   rcx  the enemy, it must have a target
; @retval  None
;
Bite_Or_Throw:
.Bite_Or_Throw_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  call      Can_Bite                                            ; test the distance
  mov       rcx, rbx                                            ; load the enemy
  test      eax, eax                                            ; test the result
  jz        .Bite_Or_Throw_Far                                  ; branch if the target is far away
  call      Bite                                                ; bite it
  jmp       .Bite_Or_Throw_Pop_Registers                        ; branch to the end
.Bite_Or_Throw_Far:
  call      Throw_Missiles                                      ; throw at it
.Bite_Or_Throw_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Goes on with a shot while the target is seen.
;
; @details The list goes back to its second picture.
;
; @param   rcx  the enemy, it must have a target
; @retval  None
;
Shoot_Again:
.Shoot_Again_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  call      Face_Target                                         ; turn to the target
  mov       ecx, CHANCE_DICE                                    ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  cmp       eax, AGAIN_STOPS                                    ; compare with the chance to stop
  jbe       .Shoot_Again_Pop_Registers                          ; branch if it stops
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, [rbx+Enemy.target]                             ; load the target
  call      FightSight                                          ; look for a wall
  test      eax, eax                                            ; test the result
  jz        .Shoot_Again_Pop_Registers                          ; branch if the target is hidden
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rax, [rax+EnemyKind.shoot]                          ; load pictures of the shot
  mov       [rbx+Enemy.frame], rax                              ; the second one comes next
.Shoot_Again_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Lets an enemy fly at its target.
;
; @details None.
;
; @param   rcx  the enemy, it must have a target
; @retval  None
;
Start_Charge:
.Start_Charge_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  cmp       dword [rbx+Enemy.state], STATE_CHARGE               ; test if it flies already
  je        .Start_Charge_Pop_Registers                         ; branch if it does
  call      Face_Target                                         ; turn to the target
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rcx, [rax+EnemyKind.attack]                         ; load its sound
  mov       rdx, rbx                                            ; load the place
  call      EventSoundAt                                        ; play it
  mov       dword [rbx+Enemy.state], STATE_CHARGE               ; it flies now
  movss     xmm0, [Enemies_Far]                                 ; load the distance
  maxss     xmm0, [Enemies_One]                                 ; never divide by zero
  movss     xmm1, [Enemies_Charge]                              ; load the speed
  divss     xmm1, xmm0                                          ; divide by the distance
  movss     xmm0, [Enemies_To]                                  ; load X
  mulss     xmm0, xmm1                                          ; calculate speed along X
  movss     [rbx+Enemy.push], xmm0                              ; store it
  movss     xmm0, [Enemies_To+4]                                ; load Y
  mulss     xmm0, xmm1                                          ; calculate speed along Y
  movss     [rbx+Enemy.push+4], xmm0                            ; store it
  mulss     xmm1, [Enemies_To+8]                                ; calculate speed upward
  movss     [rbx+Enemy.fall], xmm1                              ; store it
.Start_Charge_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Plays the sound of death.
;
; @details None.
;
; @param   rcx  the enemy
; @retval  None
;
Scream:
.Scream_Start:
  mov       rdx, rcx                                            ; load the place
  mov       rax, [rcx+Enemy.kind]                               ; load the kind
  mov       rcx, [rax+EnemyKind.scream]                         ; load the sound
  jmp       EventSoundAt                                        ; play it

;
; @brief   Plays the sound of a violent death.
;
; @details None.
;
; @param   rcx  the enemy
; @retval  None
;
Slop:
.Slop_Start:
  mov       rdx, rcx                                            ; load the place
  mov       rcx, "DSSLOP"                                       ; load the sound
  jmp       EventSoundAt                                        ; play it

;
; @brief   Lets a barrel explode.
;
; @details Who shot the barrel also caused the explosion.
;
; @param   rcx  the barrel
; @retval  None
;
Explode:
.place                        equ 32                            ; place of the explosion
.Explode_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space for the place
  mov       rbx, rcx                                            ; keep the barrel
  lea       rdx, [rsp+.place]                                   ; load address of the place
  call      Hand_Place                                          ; calculate it above the floor
  lea       rcx, [rsp+.place]                                   ; load the place
  mov       edx, BARREL_DAMAGE                                  ; load the damage
  call      EventBlast                                          ; tell the others
  lea       rcx, [rsp+.place]                                   ; load the place
  mov       edx, BARREL_DAMAGE                                  ; load the damage
  mov       r8, [rbx+Enemy.target]                              ; load who shot it
  call      FightBlast                                          ; hurt everybody near it
.Explode_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Does what a picture says.
;
; @details Attacks need a target that lives.
;
; @param   rcx  the enemy
; @retval  None
;
Act:
.Act_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  mov       rax, [rbx+Enemy.frame]                              ; load the picture
  mov       esi, [rax+EnemyFrame.action]                        ; load what happens
  and       esi, ACT_MASK                                       ; keep the number
  jz        .Act_Pop_Registers                                  ; branch if nothing happens
  cmp       esi, ACT_SCREAM                                     ; compare with the first act without a target
  jae       .Act_Call                                           ; branch if it needs none
  call      Target_Lives                                        ; test the target
  test      eax, eax                                            ; test the result
  jz        .Act_Pop_Registers                                  ; branch if there is none
.Act_Call:
  mov       rcx, rbx                                            ; load the enemy
  lea       rax, [Enemies_Acts]                                 ; load the table
  call      [rax+rsi*8]                                         ; do it
.Act_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Wakes an enemy up.
;
; @details None.
;
; @param   rcx  the enemy
; @param   rdx  body that it hunts
; @retval  None
;
Wake_Up:
.Wake_Up_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  mov       [rbx+Enemy.target], rdx                             ; hunt this body
  mov       dword [rbx+Enemy.react], REACTION                   ; wait before the first shot
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rdx, [rax+EnemyKind.walk]                           ; load pictures of the hunt
  mov       r8d, STATE_CHASE                                    ; load the state
  call      Set_List                                            ; start them
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rcx, [rax+EnemyKind.see]                            ; load its sound
  mov       rdx, rbx                                            ; load the place
  call      EventSoundAt                                        ; play it
.Wake_Up_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if an enemy notices somebody whom it can see.
;
; @details It looks forward, and it feels everybody who is very near.
;
; @param   rcx  Enemy
; @param   rdx  Body
; @retval  eax  1 if it notices the body, else 0
;
Is_In_Front:
.way                          equ 32                            ; place of the way forward
.Is_In_Front_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the enemy
  mov       [rbx+Enemy.target], rdx                             ; measure to this body
  call      Measure_Target                                      ; measure the way
  mov       qword [rbx+Enemy.target], 0                         ; it hunts nobody yet
  mov       eax, 1                                              ; load result, noticed
  comiss    xmm0, [Enemies_Near]                                ; compare the distance
  jb        .Is_In_Front_Pop_Registers                          ; branch if it is very near
  movss     xmm0, [rbx+Enemy.turn]                              ; load its angle
  call      cosf                                                ; calculate cosine
  mulss     xmm0, [Enemies_To]                                  ; multiply by the way along X
  movss     [rsp+.way], xmm0                                    ; store it
  movss     xmm0, [rbx+Enemy.turn]                              ; load its angle
  call      sinf                                                ; calculate sine
  mulss     xmm0, [Enemies_To+4]                                ; multiply by the way along Y
  addss     xmm0, [rsp+.way]                                    ; calculate the way forward
  xorps     xmm1, xmm1                                          ; load zero
  xor       eax, eax                                            ; load result, not noticed
  comiss    xmm0, xmm1                                          ; test the way
  seta      al                                                  ; set 1 if it is in front
.Is_In_Front_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if a waiting enemy finds a player.
;
; @details After a shot it is enough to see the player.
;
; @param   rcx  Enemy
; @param   rdx  Body of the player
; @param   r8d  not 0 if it heard a shot
; @retval  eax  1 if it does, else 0
;
Notices:
.Notices_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the enemy
  mov       rdi, rdx                                            ; keep the player
  mov       esi, r8d                                            ; keep the noise
  call      FightSight                                          ; test if it sees the player
  test      eax, eax                                            ; test the result
  jz        .Notices_Pop_Registers                              ; branch if not
  test      esi, esi                                            ; test the noise
  jnz       .Notices_Pop_Registers                              ; branch if it heard something
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, rdi                                            ; load the player
  call      Is_In_Front                                         ; test if it looks there
.Notices_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Lets a waiting enemy look and listen.
;
; @details It wakes up if it hears a shot, sees a player in front of it or feels one
;          very near. One that waits in ambush must see the player. The nearest
;          player comes first.
;
; @param   rcx  Enemy
; @retval  None
;
Look_Around:
.Look_Around_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the enemy
  mov       rax, [rbx+Enemy.kind]                               ; load its kind
  test      dword [rax+EnemyKind.flags], KIND_IS_THING          ; test for a barrel
  jnz       .Look_Around_Pop_Registers                          ; branch if it is one
  call      MateNear                                            ; find the nearest player
  mov       rdi, r9                                             ; keep the player
  mov       r12, r9                                             ; keep that this one is tested first
  test      rdi, rdi                                            ; test the player
  jz        .Look_Around_Pop_Registers                          ; branch if all are dead
.Look_Around_Listen:
  movss     xmm0, [rbx+Body.x]                                  ; load X
  movss     xmm1, [rbx+Body.y]                                  ; load Y
  call      MapFindSector                                       ; find its sector
  mov       rcx, rax                                            ; load the sector
  call      NoiseHeard                                          ; test for noise
  mov       esi, eax                                            ; keep the result
  test      esi, esi                                            ; test it
  jz        .Look_Around_Near                                   ; branch if it is quiet
  cmp       dword [rbx+Enemy.ambush], 0                         ; test for an ambush
  je        .Look_Around_Wake                                   ; branch if the noise is enough
.Look_Around_Near:
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, rdi                                            ; load the player
  mov       r8d, esi                                            ; load the noise
  call      Notices                                             ; test the nearest player
  test      eax, eax                                            ; test the result
  jnz       .Look_Around_Wake                                   ; branch if it wakes up
  xor       edi, edi                                            ; start with the first player
.Look_Around_Next:
  mov       r9, rdi                                             ; load the player
  call      MateNext                                            ; get the next one
  mov       rdi, r9                                             ; keep the player
  test      rdi, rdi                                            ; test the player
  jz        .Look_Around_Pop_Registers                          ; branch if all are tested
  cmp       rdi, r12                                            ; compare with the nearest one
  je        .Look_Around_Next                                   ; branch if this one was tested
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, rdi                                            ; load the player
  mov       r8d, esi                                            ; load the noise
  call      Notices                                             ; test the player
  test      eax, eax                                            ; test the result
  jz        .Look_Around_Next                                   ; branch if it goes on waiting
.Look_Around_Wake:
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, rdi                                            ; load the player
  call      Wake_Up                                             ; wake it up
.Look_Around_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if two bodies overlap.
;
; @details Needs no stack and keeps rcx, rdx and r9.
;
; @param   rcx  first body
; @param   r9   second body
; @retval  eax  1 if they overlap, else 0
; @retval  xmm0 way from the second to the first along X
; @retval  xmm1 way along Y
; @retval  xmm2 square of the distance
; @retval  xmm3 sum of both radii
;
Test_Overlap:
.Test_Overlap_Start:
  xor       eax, eax                                            ; load result, they do not
  movss     xmm0, [rcx+Body.x]                                  ; load X of the first
  subss     xmm0, [r9+Body.x]                                   ; calculate the way along X
  movss     xmm1, [rcx+Body.y]                                  ; load Y of the first
  subss     xmm1, [r9+Body.y]                                   ; calculate the way along Y
  movss     xmm2, xmm0                                          ; copy X
  mulss     xmm2, xmm2                                          ; calculate its square
  movss     xmm3, xmm1                                          ; copy Y
  mulss     xmm3, xmm3                                          ; calculate its square
  addss     xmm2, xmm3                                          ; calculate square of the distance
  movss     xmm3, [rcx+Body.radius]                             ; load the first radius
  addss     xmm3, [r9+Body.radius]                              ; add the second
  movss     xmm4, xmm3                                          ; copy the sum
  mulss     xmm4, xmm4                                          ; calculate its square
  comiss    xmm2, xmm4                                          ; compare with the distance
  jae       .Test_Overlap_Return                                ; branch if they are apart
  movss     xmm4, [rcx+Body.z]                                  ; load feet of the first
  addss     xmm4, [rcx+Body.height]                             ; calculate its head
  comiss    xmm4, [r9+Body.z]                                   ; compare with feet of the second
  jbe       .Test_Overlap_Return                                ; branch if the first is below
  movss     xmm4, [r9+Body.z]                                   ; load feet of the second
  addss     xmm4, [r9+Body.height]                              ; calculate its head
  comiss    xmm4, [rcx+Body.z]                                  ; compare with feet of the first
  jbe       .Test_Overlap_Return                                ; branch if the first is above
  mov       eax, 1                                              ; load result, they overlap
.Test_Overlap_Return:
  ret                                                           ; return to caller

;
; @brief   Tests if an enemy came too near to one body.
;
; @details It may always go away from a body, so nobody gets stuck.
;
; @param   rcx  the enemy at its new place
; @param   rdx  address of its old X and Y
; @param   r9   the other body
; @retval  eax  1 if it is too near, else 0
;
Too_Near:
.Too_Near_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  call      Test_Overlap                                        ; test the new place
  test      eax, eax                                            ; test the result
  jz        .Too_Near_Pop_Registers                             ; branch if they are apart
  movss     xmm0, [rdx]                                         ; load the old X
  subss     xmm0, [r9+Body.x]                                   ; calculate the old way
  mulss     xmm0, xmm0                                          ; calculate its square
  movss     xmm1, [rdx+4]                                       ; load the old Y
  subss     xmm1, [r9+Body.y]                                   ; calculate the old way
  mulss     xmm1, xmm1                                          ; calculate its square
  addss     xmm0, xmm1                                          ; calculate square of the old distance
  xor       eax, eax                                            ; load result, it goes away
  comiss    xmm2, xmm0                                          ; compare with the new distance
  setb      al                                                  ; set 1 if it came nearer
.Too_Near_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tests if an enemy came too near to anybody.
;
; @details None.
;
; @param   rcx  the enemy at its new place
; @param   rdx  address of its old X and Y
; @retval  eax  1 if it is too near, else 0
;
Is_Crowded:
.Is_Crowded_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, [Enemies]                                      ; load the first enemy
  mov       esi, [Enemies_Count]                                ; load number of enemies
  xor       r9d, r9d                                            ; start with the first player
.Is_Crowded_Player:
  call      MateNext                                            ; get a player who lives
  test      r9, r9                                              ; test the player
  jz        .Is_Crowded_Next                                    ; branch if all are tested
  call      Too_Near                                            ; test the player
  test      eax, eax                                            ; test the result
  jnz       .Is_Crowded_Pop_Registers                           ; branch if it is too near
  jmp       .Is_Crowded_Player                                  ; repeat for the next player
.Is_Crowded_Next:
  xor       eax, eax                                            ; load result, there is room
  sub       esi, 1                                              ; count down
  js        .Is_Crowded_Pop_Registers                           ; branch if all are tested
  mov       r9, rbx                                             ; load the other enemy
  add       rbx, Enemy_size                                     ; go to the next one
  cmp       r9, rcx                                             ; compare with the enemy itself
  je        .Is_Crowded_Next                                    ; branch if it is the same
  cmp       dword [r9+Enemy.health], 0                          ; test if the other lives
  jle       .Is_Crowded_Next                                    ; branch if not
  call      Too_Near                                            ; test the other
  test      eax, eax                                            ; test the result
  jz        .Is_Crowded_Next                                    ; branch if there is room
.Is_Crowded_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Pushes the player out of all enemies.
;
; @details Walls still stop the player.
;
; @param   rcx  body of the player
; @retval  None
;
global EnemiesPush
EnemiesPush:
.EnemiesPush_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rdi, rcx                                            ; keep the body
  mov       rbx, [Enemies]                                      ; load the first enemy
  mov       esi, [Enemies_Count]                                ; load number of enemies
.EnemiesPush_Next:
  sub       esi, 1                                              ; count down
  js        .EnemiesPush_Pop_Registers                          ; branch if all are tested
  mov       r9, rbx                                             ; load the enemy
  add       rbx, Enemy_size                                     ; go to the next one
  cmp       dword [r9+Enemy.health], 0                          ; test if it lives
  jle       .EnemiesPush_Next                                   ; branch if not
  mov       rcx, rdi                                            ; load the body
  call      Test_Overlap                                        ; test both
  test      eax, eax                                            ; test the result
  jz        .EnemiesPush_Next                                   ; branch if they are apart
  sqrtss    xmm2, xmm2                                          ; calculate the distance
  subss     xmm3, xmm2                                          ; calculate how far they overlap
  maxss     xmm2, [Enemies_One]                                 ; never divide by zero
  divss     xmm3, xmm2                                          ; divide by the distance
  mulss     xmm0, xmm3                                          ; calculate the way along X
  mulss     xmm1, xmm3                                          ; calculate the way along Y
  movss     xmm2, xmm1                                          ; load Y
  movss     xmm1, xmm0                                          ; load X
  mov       rcx, rdi                                            ; load the body
  call      BodyMove                                            ; push it out
  jmp       .EnemiesPush_Next                                   ; repeat for the next enemy
.EnemiesPush_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if a living enemy stands under a door.
;
; @details None.
;
; @param   rcx  the sector that closes
; @retval  eax  1 if the ceiling touches a head, else 0
;
global EnemiesHead
EnemiesHead:
.EnemiesHead_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rdi, rcx                                            ; keep the sector
  mov       rbx, [Enemies]                                      ; load the first enemy
  mov       esi, [Enemies_Count]                                ; load number of enemies
.EnemiesHead_Next:
  xor       eax, eax                                            ; load result, nobody is there
  sub       esi, 1                                              ; count down
  js        .EnemiesHead_Pop_Registers                          ; branch if all are tested
  mov       rcx, rbx                                            ; load the enemy
  add       rbx, Enemy_size                                     ; go to the next one
  cmp       dword [rcx+Enemy.health], 0                         ; test if it lives
  jle       .EnemiesHead_Next                                   ; branch if not
  movss     xmm0, [rcx+Body.z]                                  ; load its feet
  addss     xmm0, [rcx+Body.height]                             ; calculate its head
  comiss    xmm0, [rdi+MapSector.ceiling]                       ; compare with the ceiling
  jbe       .EnemiesHead_Next                                   ; branch if there is room
  movss     xmm0, [rcx+Body.x]                                  ; load X
  movss     xmm1, [rcx+Body.y]                                  ; load Y
  call      MapFindSector                                       ; find its sector
  cmp       rax, rdi                                            ; compare the sectors
  jne       .EnemiesHead_Next                                   ; branch if it stands somewhere else
  mov       eax, 1                                              ; load result, the door hits it
.EnemiesHead_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves an enemy by one short way.
;
; @details It slides along walls. Another body in the way stops it, and so does a step
;          under a low ceiling.
;
; @param   rcx  the enemy
; @param   xmm1 way along X
; @param   xmm2 way along Y
; @retval  eax  1 if it got at least half of the way, else 0
;
Step_Enemy:
.old                          equ 32                            ; place of the old body
.x                            equ 48                            ; place of the way along X
.y                            equ 52                            ; place of the way along Y
.Step_Enemy_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 64                                             ; reserve space for the old place
  mov       rbx, rcx                                            ; keep the enemy
  movss     [rsp+.x], xmm1                                      ; store X
  movss     [rsp+.y], xmm2                                      ; store Y
  movups    xmm0, [rbx+Body.x]                                  ; load the old place
  movups    [rsp+.old], xmm0                                    ; store it
  call      BodyMove                                            ; move the enemy
  cmp       dword [rbx+Enemy.health], 0                         ; test if it lives
  jle       .Step_Enemy_Compare                                 ; branch if nobody stops a dead one
  movss     xmm0, [rbx+Body.ground]                             ; load the new ground
  comiss    xmm0, [rbx+Body.z]                                  ; compare with the feet
  jbe       .Step_Enemy_Others                                  ; branch if it does not go up
  movss     [rbx+Body.z], xmm0                                  ; stand on the ground
  mov       rcx, rbx                                            ; load the enemy
  call      BodyFits                                            ; test if there is room at this height
  test      eax, eax                                            ; test the result
  jz        .Step_Enemy_Back                                    ; branch if there is none
.Step_Enemy_Others:
  mov       rcx, rbx                                            ; load the enemy
  lea       rdx, [rsp+.old]                                     ; load the old place
  call      Is_Crowded                                          ; look for other bodies
  test      eax, eax                                            ; test the result
  jz        .Step_Enemy_Compare                                 ; branch if there is room
.Step_Enemy_Back:
  movups    xmm0, [rsp+.old]                                    ; load the old place
  movups    [rbx+Body.x], xmm0                                  ; go back
  xor       eax, eax                                            ; load result, it is stopped
  jmp       .Step_Enemy_Pop_Registers                           ; branch to the end
.Step_Enemy_Compare:
  movss     xmm0, [rbx+Body.x]                                  ; load the new X
  subss     xmm0, [rsp+.old]                                    ; calculate the real way
  movss     xmm1, [rbx+Body.y]                                  ; load the new Y
  subss     xmm1, [rsp+.old+4]                                  ; calculate the real way
  movss     xmm2, [rsp+.x]                                      ; load the wanted X
  movss     xmm3, [rsp+.y]                                      ; load the wanted Y
  mulss     xmm0, xmm2                                          ; multiply both X
  mulss     xmm1, xmm3                                          ; multiply both Y
  addss     xmm0, xmm1                                          ; calculate how far it got
  mulss     xmm2, xmm2                                          ; calculate square of X
  mulss     xmm3, xmm3                                          ; calculate square of Y
  addss     xmm2, xmm3                                          ; calculate how far it wanted to go
  mulss     xmm2, [Enemies_Half]                                ; take one half
  xor       eax, eax                                            ; clear the result
  comiss    xmm0, xmm2                                          ; compare them
  setae     al                                                  ; set 1 if it got far enough
.Step_Enemy_Pop_Registers:
  add       rsp, 64                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Opens the doors in front of an enemy.
;
; @details Enemies use the usual doors, but no secret ones, switches or lifts.
;
; @param   rcx  the enemy
; @retval  None
;
Open_Doors:
.Open_Doors_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  movss     xmm0, [rbx+Body.x]                                  ; load X
  movss     xmm1, [rbx+Body.y]                                  ; load Y
  call      GridCell                                            ; get the lines near it
  mov       rsi, rax                                            ; keep the lines
  mov       edi, ecx                                            ; keep the number
.Open_Doors_Next:
  sub       edi, 1                                              ; count down
  js        .Open_Doors_Pop_Registers                           ; branch if all are tested
  mov       rcx, [rsi]                                          ; load the line
  add       rsi, 8                                              ; go to the next one
  cmp       dword [rcx+MapLine.special], DOOR_USE               ; test for a usual door
  jne       .Open_Doors_Next                                    ; branch if it is none
  test      dword [rcx+MapLine.flags], LINE_SECRET              ; test for a secret
  jnz       .Open_Doors_Next                                    ; branch if it is one
  mov       rdx, rbx                                            ; load the enemy
  call      BodyLine                                            ; measure the distance
  movss     xmm3, [rbx+Body.radius]                             ; load its radius
  addss     xmm3, [Enemies_Arm]                                 ; add the length of its arm
  mulss     xmm3, xmm3                                          ; calculate the square
  comiss    xmm2, xmm3                                          ; compare the distances
  jae       .Open_Doors_Next                                    ; branch if the door is too far away
  mov       rcx, [rsi-8]                                        ; load the line
  mov       edx, MOVER_USE                                      ; it is used by hand
  call      MoverTrigger                                        ; open the door
  jmp       .Open_Doors_Next                                    ; repeat for the next line
.Open_Doors_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if an enemy can walk in a direction.
;
; @details If it can, the direction is stored. The enemy stays where it is.
;
; @param   rcx  the enemy
; @param   xmm1 angle
; @retval  eax  1 if the way is free, else 0
;
Try_Way:
.old                          equ 32                            ; place of the old body
.angle                        equ 48                            ; place of the angle
.Try_Way_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 64                                             ; reserve space for the old place
  mov       rbx, rcx                                            ; keep the enemy
  movss     [rsp+.angle], xmm1                                  ; store the angle
  movss     xmm0, xmm1                                          ; load the angle
  call      cosf                                                ; calculate X
  movss     [rbx+Enemy.way], xmm0                               ; store it
  movss     xmm0, [rsp+.angle]                                  ; load the angle
  call      sinf                                                ; calculate Y
  movss     [rbx+Enemy.way+4], xmm0                             ; store it
  movups    xmm1, [rbx+Body.x]                                  ; load the place
  movups    [rsp+.old], xmm1                                    ; keep it
  movss     xmm2, xmm0                                          ; load Y
  mulss     xmm2, [Enemies_Test]                                ; make it a short way
  movss     xmm1, [rbx+Enemy.way]                               ; load X
  mulss     xmm1, [Enemies_Test]                                ; make it a short way
  mov       rcx, rbx                                            ; load the enemy
  call      Step_Enemy                                          ; try it
  movups    xmm0, [rsp+.old]                                    ; load the old place
  movups    [rbx+Body.x], xmm0                                  ; go back
  test      eax, eax                                            ; test the result
  jz        .Try_Way_Pop_Registers                              ; branch if it is not free
  movss     xmm0, [rsp+.angle]                                  ; load the angle
  movss     [rbx+Enemy.turn], xmm0                              ; look in this direction
.Try_Way_Pop_Registers:
  add       rsp, 64                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Chooses a new way toward the target.
;
; @details The straight way comes first, then ways more and more to the side. A
;          door in the way is opened.
;
; @param   rcx  the enemy, it must have a target
; @retval  None
;
Choose_Way:
.angle                        equ 32                            ; place of the straight angle
.Choose_Way_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 48                                             ; reserve space for the angle
  mov       rbx, rcx                                            ; keep the enemy
  call      Measure_Target                                      ; get the way to the target
  movss     xmm0, [Enemies_To+4]                                ; load Y
  movss     xmm1, [Enemies_To]                                  ; load X
  call      atan2f                                              ; calculate the angle
  movss     [rsp+.angle], xmm0                                  ; store it
  movss     xmm1, [Enemies_Far]                                 ; load the distance
  comiss    xmm1, [Enemies_Direct]                              ; compare with a short distance
  jb        .Choose_Way_Side                                    ; branch if it goes straight
  mov       ecx, SWAY_DICE                                      ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  sub       eax, SWAY_DICE/2                                    ; go to both sides
  cvtsi2ss  xmm1, eax                                           ; convert the number
  mulss     xmm1, [Enemies_Sway]                                ; calculate a small angle
  addss     xmm0, xmm1                                          ; do not come in a straight line
  movss     [rsp+.angle], xmm0                                  ; store the angle
.Choose_Way_Side:
  mov       ecx, 2                                              ; load two sides
  call      DiceRoll                                            ; choose one
  lea       edi, [rax*2-3]                                      ; make it 1 or -1
  xor       esi, esi                                            ; start with the straight way
.Choose_Way_Next:
  lea       rax, [Enemies_Turns]                                ; load the list of turns
  movsx     eax, byte [rax+rsi]                                 ; load the turn
  imul      eax, edi                                            ; choose its side
  cvtsi2ss  xmm1, eax                                           ; convert it
  mulss     xmm1, [Enemies_Eighth]                              ; make it an angle
  addss     xmm1, [rsp+.angle]                                  ; add the straight angle
  mov       rcx, rbx                                            ; load the enemy
  call      Try_Way                                             ; try it
  test      eax, eax                                            ; test the result
  jnz       .Choose_Way_Found                                   ; branch if it is free
  test      esi, esi                                            ; test for the straight way
  jnz       .Choose_Way_Count                                   ; branch if it is another one
  mov       rcx, rbx                                            ; load the enemy
  call      Open_Doors                                          ; perhaps a door is in the way
.Choose_Way_Count:
  inc       esi                                                 ; go to the next turn
  cmp       esi, WAYS                                           ; compare with the last one
  jb        .Choose_Way_Next                                    ; branch if there are more
  mov       qword [rbx+Enemy.way], 0                            ; stand still
  mov       dword [rbx+Enemy.steps], 0                          ; look again soon
  jmp       .Choose_Way_Pop_Registers                           ; branch to the end
.Choose_Way_Found:
  mov       ecx, STEPS_DICE                                     ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  dec       eax                                                 ; count from 0
  mov       [rbx+Enemy.steps], eax                              ; keep the way for some steps
.Choose_Way_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Decides if an enemy shoots now.
;
; @details Near targets are shot at more often than far ones.
;
; @param   rcx  the enemy, it must have a target
; @retval  eax  1 if it shoots, else 0
;
Wants_Shot:
.Wants_Shot_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  xor       eax, eax                                            ; load result, no shot
  cmp       dword [rbx+Enemy.steps], 0                          ; test the steps
  jg        .Wants_Shot_Pop_Registers                           ; branch if it still walks
  cmp       dword [rbx+Enemy.react], 0                          ; test the reaction
  jg        .Wants_Shot_Pop_Registers                           ; branch if it is not ready
  mov       rsi, [rbx+Enemy.kind]                               ; load the kind
  cmp       qword [rsi+EnemyKind.shoot], 0                      ; test for a shot
  je        .Wants_Shot_Pop_Registers                           ; branch if it cannot shoot
  call      Measure_Target                                      ; get the distance
  cvttss2si eax, xmm0                                           ; convert it
  sub       eax, SHOT_NEAR                                      ; a near target is always shot at
  lea       ecx, [rax-SHOT_FAR]                                 ; go further without a bite
  cmp       qword [rsi+EnemyKind.melee], 0                      ; test for a bite
  cmove     eax, ecx                                            ; use it if there is none
  mov       ecx, eax                                            ; copy the distance
  sar       ecx, 1                                              ; take one half
  test      dword [rsi+EnemyKind.flags], KIND_IS_BOLD           ; test if it is bold
  cmovnz    eax, ecx                                            ; use the half if it is
  mov       ecx, SHOT_LEAST                                     ; load the least chance
  cmp       eax, ecx                                            ; compare with it
  cmovg     eax, ecx                                            ; even far targets are shot at
  mov       esi, eax                                            ; keep the number
  mov       ecx, CHANCE_DICE                                    ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  cmp       eax, esi                                            ; compare with the chance
  mov       eax, 0                                              ; load result, no shot
  jle       .Wants_Shot_Pop_Registers                           ; branch if it does not shoot
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, [rbx+Enemy.target]                             ; load the target
  call      FightSight                                          ; look for a wall
.Wants_Shot_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Starts an attack.
;
; @details After it, the enemy walks before it can shoot again.
;
; @param   rcx  the enemy, it must have a target
; @param   rdx  pictures of the attack
; @retval  None
;
Start_Attack:
.Start_Attack_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  mov       rsi, rdx                                            ; keep the pictures
  call      Face_Target                                         ; turn to the target
  mov       dword [rbx+Enemy.react], REST_STEPS                 ; rest after it
  mov       dword [rbx+Enemy.steps], 0                          ; look for a new way after it
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, rsi                                            ; load the pictures
  mov       r8d, STATE_ATTACK                                   ; load the state
  call      Set_List                                            ; start them
.Start_Attack_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Lets a hunting enemy think.
;
; @details Runs with every picture of its walk.
;
; @param   rcx  the enemy
; @retval  None
;
Hunt:
.Hunt_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  mov       eax, [rbx+Enemy.react]                              ; load the reaction
  sub       eax, 1                                              ; count down
  adc       eax, 0                                              ; stay at 0
  mov       [rbx+Enemy.react], eax                              ; store it
.Hunt_Target:
  call      Target_Lives                                        ; test the target
  test      eax, eax                                            ; test the result
  jnz       .Hunt_Bite                                          ; branch if it lives
  mov       rcx, rbx                                            ; load the enemy
  call      MateNear                                            ; find the nearest player
  mov       [rbx+Enemy.target], r9                              ; hunt the player, or nobody
  test      r9, r9                                              ; test the player
  jnz       .Hunt_Bite                                          ; branch if somebody lives
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, [rax+EnemyKind.idle]                           ; load pictures of waiting
  mov       r8d, STATE_IDLE                                     ; load the state
  call      Set_List                                            ; wait
  jmp       .Hunt_Pop_Registers                                 ; branch to the end
.Hunt_Bite:
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  cmp       qword [rax+EnemyKind.melee], 0                      ; test for a bite
  je        .Hunt_Shoot                                         ; branch if it has none
  mov       rcx, rbx                                            ; load the enemy
  call      Can_Bite                                            ; test the distance
  test      eax, eax                                            ; test the result
  jz        .Hunt_Shoot                                         ; branch if it is too far away
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rdx, [rax+EnemyKind.melee]                          ; load pictures of the bite
  mov       rcx, rbx                                            ; load the enemy
  call      Start_Attack                                        ; bite
  jmp       .Hunt_Pop_Registers                                 ; branch to the end
.Hunt_Shoot:
  mov       rcx, rbx                                            ; load the enemy
  call      Wants_Shot                                          ; decide
  test      eax, eax                                            ; test the result
  jz        .Hunt_Walk                                          ; branch if it does not shoot
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rdx, [rax+EnemyKind.shoot]                          ; load pictures of the shot
  mov       rcx, rbx                                            ; load the enemy
  call      Start_Attack                                        ; shoot
  jmp       .Hunt_Pop_Registers                                 ; branch to the end
.Hunt_Walk:
  sub       dword [rbx+Enemy.steps], 1                          ; count the step
  jns       .Hunt_Talk                                          ; branch if it keeps its way
  mov       rcx, rbx                                            ; load the enemy
  call      Choose_Way                                          ; look for a new way
.Hunt_Talk:
  mov       ecx, CHANCE_DICE                                    ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  cmp       eax, TALKS                                          ; compare with the chance to talk
  ja        .Hunt_Pop_Registers                                 ; branch if it is quiet
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rcx, [rax+EnemyKind.talk]                           ; load its sound
  mov       rdx, rbx                                            ; load the place
  call      EventSoundAt                                        ; play it
.Hunt_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Chooses what comes after the last picture of a list.
;
; @details A waiting enemy starts again, a dead one goes away, and all others hunt.
;
; @param   rcx  the enemy
; @retval  None
;
End_List:
.End_List_Start:
  mov       rax, [rcx+Enemy.kind]                               ; load the kind
  mov       edx, [rcx+Enemy.state]                              ; load the state
  cmp       edx, STATE_DEAD                                     ; test for death
  je        .End_List_Dead                                      ; branch if it is dead
  cmp       edx, STATE_CHARGE                                   ; test for a charge
  je        .End_List_Charge                                    ; branch if it flies
  mov       r8, [rax+EnemyKind.idle]                            ; load pictures of waiting
  test      edx, edx                                            ; test if it waits
  jz        .End_List_Store                                     ; branch if it does
  mov       r8, [rax+EnemyKind.walk]                            ; load pictures of the hunt
  mov       dword [rcx+Enemy.state], STATE_CHASE                ; hunt
.End_List_Store:
  mov       [rcx+Enemy.frame], r8                               ; show the first picture
  ret                                                           ; return to caller
.End_List_Dead:
  mov       qword [rcx+Enemy.kind], 0                           ; remove it from the map
  ret                                                           ; return to caller
.End_List_Charge:
  sub       qword [rcx+Enemy.frame], 2*EnemyFrame_size          ; repeat the last two pictures
  ret                                                           ; return to caller

;
; @brief   Gives an enemy the light of its room.
;
; @details Outside of the map it keeps the old one.
;
; @param   rcx  Enemy
; @retval  None
;
global EnemyLight
EnemyLight:
.EnemyLight_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the enemy
  movss     xmm0, [rbx+Body.x]                                  ; load X
  movss     xmm1, [rbx+Body.y]                                  ; load Y
  call      MapFindSector                                       ; find its sector
  test      rax, rax                                            ; test the sector
  jz        .EnemyLight_Pop_Registers                           ; branch if there is none
  mov       eax, [rax+MapSector.light]                          ; load its light
  mov       [rbx+Enemy.light], eax                              ; store it
.EnemyLight_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Shows the next picture of an enemy and lets it think.
;
; @details None.
;
; @param   rcx  the enemy
; @retval  None
;
Next_Picture:
.Next_Picture_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  add       qword [rbx+Enemy.frame], EnemyFrame_size            ; go to the next picture
  mov       rax, [rbx+Enemy.frame]                              ; load it
  cmp       qword [rax+EnemyFrame.name], 0                      ; test for the end of the list
  jne       .Next_Picture_Light                                 ; branch if there is a picture
  call      End_List                                            ; choose what comes now
  cmp       qword [rbx+Enemy.kind], 0                           ; test if it is still there
  je        .Next_Picture_Pop_Registers                         ; branch if it is gone
.Next_Picture_Light:
  mov       rcx, rbx                                            ; load the enemy
  call      EnemyLight                                          ; get the light of the room
  mov       rax, [rbx+Enemy.frame]                              ; load the picture
  movss     xmm0, [rax+EnemyFrame.time]                         ; load its time
  mulss     xmm0, [Enemies_Step]                                ; convert it to seconds
  xorps     xmm1, xmm1                                          ; load 0
  comiss    xmm0, xmm1                                          ; test for a picture that stays
  jae       .Next_Picture_Add                                   ; branch if it has an end
  movss     xmm0, [Enemies_Forever]                             ; wait very long
.Next_Picture_Add:
  addss     xmm0, [rbx+Enemy.time]                              ; add the time that is left
  movss     [rbx+Enemy.time], xmm0                              ; store it
  mov       rcx, rbx                                            ; load the enemy
  mov       eax, [rbx+Enemy.state]                              ; load the state
  cmp       eax, STATE_CHASE                                    ; compare with the hunt
  ja        .Next_Picture_Act                                   ; branch if it does something else
  je        .Next_Picture_Hunt                                  ; branch if it hunts
  call      Look_Around                                         ; look for the player
  jmp       .Next_Picture_Pop_Registers                         ; branch to the end
.Next_Picture_Hunt:
  call      Hunt                                                ; hunt the target
  jmp       .Next_Picture_Pop_Registers                         ; branch to the end
.Next_Picture_Act:
  call      Act                                                 ; do what the picture says
.Next_Picture_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves an enemy up and down.
;
; @details Flying enemies go to the height of their target. All others fall.
;
; @param   rcx  the enemy
; @retval  None
;
Move_Height:
.Move_Height_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  movss     xmm0, [rbx+Body.z]                                  ; load the height
  cmp       dword [rbx+Enemy.health], 0                         ; test if it lives
  jle       .Move_Height_Fall                                   ; branch if not
  cmp       dword [rbx+Body.kind], BODY_FLIES                   ; test if it flies
  je        .Move_Height_Fly                                    ; branch if it does
.Move_Height_Fall:
  movss     xmm1, [Enemies_Gravity]                             ; load the gravity
  mulss     xmm1, [Player_Time]                                 ; multiply by the frame
  movss     xmm2, [rbx+Enemy.fall]                              ; load the speed
  subss     xmm2, xmm1                                          ; fall faster
  movss     xmm1, xmm2                                          ; copy the speed
  mulss     xmm1, [Player_Time]                                 ; calculate the way
  addss     xmm0, xmm1                                          ; calculate the new height
  comiss    xmm0, [rbx+Body.ground]                             ; compare with the ground
  ja        .Move_Height_Store                                  ; branch if it is in the air
  movss     xmm0, [rbx+Body.ground]                             ; stand on the ground
  xorps     xmm2, xmm2                                          ; stop to fall
.Move_Height_Store:
  movss     [rbx+Enemy.fall], xmm2                              ; store the speed
  movss     [rbx+Body.z], xmm0                                  ; store the height
  jmp       .Move_Height_Pop_Registers                          ; branch to the end
.Move_Height_Fly:
  movss     xmm1, [rbx+Enemy.fall]                              ; load speed of a charge
  mulss     xmm1, [Player_Time]                                 ; calculate the way
  cmp       dword [rbx+Enemy.state], STATE_CHARGE               ; test for a charge
  je        .Move_Height_Add                                    ; branch if it flies at its target
  xorps     xmm1, xmm1                                          ; load no way
  mov       rax, [rbx+Enemy.target]                             ; load the target
  test      rax, rax                                            ; test it
  jz        .Move_Height_Add                                    ; branch if there is none
  movss     xmm1, [rax+Body.height]                             ; load height of the target
  subss     xmm1, [rbx+Body.height]                             ; compare both heights
  mulss     xmm1, [Enemies_Half]                                ; bring both middles together
  addss     xmm1, [rax+Body.z]                                  ; add feet of the target
  subss     xmm1, xmm0                                          ; calculate the way
  movss     xmm2, [Enemies_Climb]                               ; load the speed upward
  mulss     xmm2, [Player_Time]                                 ; calculate the longest way
  minss     xmm1, xmm2                                          ; do not go up faster
  xorps     xmm3, xmm3                                          ; load 0
  subss     xmm3, xmm2                                          ; calculate the longest way down
  maxss     xmm1, xmm3                                          ; do not go down faster
.Move_Height_Add:
  addss     xmm1, xmm0                                          ; calculate the new height
  movss     [rbx+Body.z], xmm1                                  ; store it
  movss     xmm0, [rbx+Body.x]                                  ; load X
  movss     xmm1, [rbx+Body.y]                                  ; load Y
  call      MapFindSector                                       ; find the sector
  test      rax, rax                                            ; test the sector
  jz        .Move_Height_Pop_Registers                          ; branch if there is none
  movss     xmm0, [rax+MapSector.ceiling]                       ; load the ceiling
  subss     xmm0, [rbx+Body.height]                             ; calculate the highest place
  minss     xmm0, [rbx+Body.z]                                  ; stay below the ceiling
  maxss     xmm0, [rbx+Body.ground]                             ; stay above the ground
  movss     [rbx+Body.z], xmm0                                  ; store the height
.Move_Height_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Ends a charge and hurts the target if it is touched.
;
; @details None.
;
; @param   rcx  the enemy
; @retval  None
;
End_Charge:
.End_Charge_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  xor       eax, eax                                            ; load 0
  mov       [rbx+Enemy.push], rax                               ; stop
  mov       [rbx+Enemy.fall], eax                               ; stop upward too
  call      Target_Lives                                        ; test the target
  test      eax, eax                                            ; test the result
  jz        .End_Charge_Hunt                                    ; branch if there is none
  mov       rcx, rbx                                            ; load the enemy
  call      Can_Bite                                            ; test the distance
  test      eax, eax                                            ; test the result
  jz        .End_Charge_Hunt                                    ; branch if it hit something else
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       ecx, [rax+EnemyKind.dice]                           ; load the sides of the dice
  mov       edx, [rax+EnemyKind.damage]                         ; load the damage
  call      DiceRoll                                            ; throw it
  imul      edx, eax                                            ; calculate the damage
  mov       rax, [rbx+Body.x]                                   ; load place of the enemy
  mov       [Fight_From], rax                                   ; the hit comes from there
  mov       rcx, [rbx+Enemy.target]                             ; load the target
  mov       r8, rbx                                             ; load the enemy
  call      FightHurt                                           ; hurt it
.End_Charge_Hunt:
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, [rax+EnemyKind.walk]                           ; load pictures of the hunt
  mov       r8d, STATE_CHASE                                    ; load the state
  call      Set_List                                            ; hunt again
  mov       dword [rbx+Enemy.react], REST_STEPS                 ; rest first
.End_Charge_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves an enemy for one frame.
;
; @details Its own steps and pushes from hits come together.
;
; @param   rcx  the enemy
; @retval  None
;
Move_Enemy:
.Move_Enemy_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  xorps     xmm1, xmm1                                          ; load no way along X
  xorps     xmm2, xmm2                                          ; load no way along Y
  cmp       dword [rbx+Enemy.state], STATE_CHASE                ; test if it hunts
  jne       .Move_Enemy_Push                                    ; branch if it stands
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  movss     xmm0, [rax+EnemyKind.speed]                         ; load its speed
  movss     xmm1, [rbx+Enemy.way]                               ; load X of its way
  mulss     xmm1, xmm0                                          ; calculate speed along X
  movss     xmm2, [rbx+Enemy.way+4]                             ; load Y of its way
  mulss     xmm2, xmm0                                          ; calculate speed along Y
.Move_Enemy_Push:
  addss     xmm1, [rbx+Enemy.push]                              ; add the push along X
  addss     xmm2, [rbx+Enemy.push+4]                            ; add the push along Y
  mulss     xmm1, [Player_Time]                                 ; calculate the way along X
  mulss     xmm2, [Player_Time]                                 ; calculate the way along Y
  xorps     xmm0, xmm0                                          ; load 0
  ucomiss   xmm1, xmm0                                          ; test X
  jne       .Move_Enemy_Step                                    ; branch if it moves
  ucomiss   xmm2, xmm0                                          ; test Y
  jne       .Move_Enemy_Step                                    ; branch if it moves
  cmp       dword [Movers_Moved], 0                             ; test if a lift moved
  je        .Move_Enemy_Height                                  ; branch if the ground is the same
  call      BodyFindGround                                      ; find the ground
  jmp       .Move_Enemy_Height                                  ; branch to the height
.Move_Enemy_Step:
  call      Step_Enemy                                          ; move it
  test      eax, eax                                            ; test the result
  jnz       .Move_Enemy_Slow                                    ; branch if nothing stopped it
  mov       qword [rbx+Enemy.way], 0                            ; stand still
  mov       dword [rbx+Enemy.steps], 0                          ; look for a new way
  cmp       dword [rbx+Enemy.state], STATE_CHARGE               ; test for a charge
  jne       .Move_Enemy_Slow                                    ; branch if it was none
  mov       rcx, rbx                                            ; load the enemy
  call      End_Charge                                          ; end the charge
.Move_Enemy_Slow:
  cmp       dword [rbx+Enemy.state], STATE_CHARGE               ; test for a charge
  je        .Move_Enemy_Height                                  ; branch if it does not get slower
  movss     xmm0, [Player_Time]                                 ; load the frame
  mulss     xmm0, [Enemies_Friction]                            ; calculate the part that is lost
  movss     xmm1, [Enemies_One]                                 ; load 1
  subss     xmm1, xmm0                                          ; calculate the part that is left
  shufps    xmm1, xmm1, 0                                       ; copy it
  movsd     xmm0, [rbx+Enemy.push]                              ; load the push
  mulps     xmm0, xmm1                                          ; make it weaker
  movsd     [rbx+Enemy.push], xmm0                              ; store it
  mulps     xmm0, xmm0                                          ; calculate the squares
  movss     xmm1, xmm0                                          ; copy the first
  shufps    xmm0, xmm0, 1                                       ; load the second
  addss     xmm0, xmm1                                          ; calculate square of the speed
  comiss    xmm0, [Enemies_Slow]                                ; compare with a very slow one
  ja        .Move_Enemy_Height                                  ; branch if it still moves
  mov       qword [rbx+Enemy.push], 0                           ; stop
.Move_Enemy_Height:
  mov       rcx, rbx                                            ; load the enemy
  call      Move_Height                                         ; move it up and down
.Move_Enemy_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws an enemy.
;
; @details The picture depends on the side that the player sees.
;
; @param   rcx  the enemy
; @retval  None
;
global EnemyDraw
EnemyDraw:
.EnemyDraw_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  movss     xmm0, [rbx+Body.y]                                  ; load Y
  subss     xmm0, [Player_View+4]                               ; calculate the way from the eyes
  movss     xmm1, [rbx+Body.x]                                  ; load X
  subss     xmm1, [Player_View]                                 ; calculate the way from the eyes
  call      atan2f                                              ; calculate the angle
  subss     xmm0, [rbx+Enemy.turn]                              ; compare with the angle of the enemy
  addss     xmm0, [Enemies_Front]                               ; make 0 the front
  mulss     xmm0, [Enemies_Sides]                               ; calculate the side
  cvttss2si edx, xmm0                                           ; convert it
  and       edx, 7                                              ; there are 8 sides
  mov       rax, [rbx+Enemy.frame]                              ; load the picture
  lea       rcx, [Enemy_Frames]                                 ; load the first picture
  mov       r8d, [rax+EnemyFrame.action]                        ; load what it does
  sub       rax, rcx                                            ; calculate its place
  lea       rcx, [Enemies_Pictures]                             ; load the textures
  lea       rcx, [rcx+rax*2]                                    ; go to the 8 sides of the picture
  mov       ecx, [rcx+rdx*4]                                    ; load the texture
.EnemyDraw_Light:
  movss     xmm3, [rbx+Enemy.light]                             ; load the light
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  test      r8d, ACT_BRIGHT                                     ; test for own light
  jz        .EnemyDraw_Ghost                                    ; branch if it has none
  movss     xmm3, [Enemies_One]                                 ; load full light
.EnemyDraw_Ghost:
  test      dword [rax+EnemyKind.flags], KIND_IS_GHOST          ; test for a ghost
  jz        .EnemyDraw_Draw                                     ; branch if it is none
  mulss     xmm3, [Enemies_Dark]                                ; make it dark
.EnemyDraw_Draw:
  mov       r8d, SPRITE_STANDS                                  ; it stands on the floor
  xor       eax, eax                                            ; load a picture in the air
  cmp       dword [rbx+Body.kind], BODY_FLIES                   ; test if it flies
  cmove     r8d, eax                                            ; its feet can be below the picture
  mov       rdx, rbx                                            ; load the place
  call      SpriteShow                                          ; draw it
.EnemyDraw_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Runs all enemies for one frame.
;
; @details None.
;
; @param   None
; @retval  None
;
global EnemiesUpdate
EnemiesUpdate:
.EnemiesUpdate_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, [Enemies]                                      ; load the first enemy
  mov       esi, [Enemies_Count]                                ; load number of enemies
.EnemiesUpdate_Next:
  sub       esi, 1                                              ; count down
  js        .EnemiesUpdate_Pop_Registers                        ; branch if all are done
  cmp       qword [rbx+Enemy.kind], 0                           ; test if it is there
  je        .EnemiesUpdate_Skip                                 ; branch if it is gone
  cmp       dword [Net_Role], ROLE_CLIENT                       ; test for a client
  jne       .EnemiesUpdate_Time                                 ; branch if the enemies think here
  mov       rcx, rbx                                            ; load the enemy
  call      CopyMove                                            ; move the copy
  cmp       qword [rbx+Enemy.kind], 0                           ; test if something is left
  je        .EnemiesUpdate_Skip                                 ; branch if not
  jmp       .EnemiesUpdate_Draw                                 ; branch to the picture
.EnemiesUpdate_Time:
  movss     xmm0, [rbx+Enemy.time]                              ; load the time
  subss     xmm0, [Player_Time]                                 ; subtract the frame
  movss     [rbx+Enemy.time], xmm0                              ; store it
.EnemiesUpdate_Picture:
  xorps     xmm0, xmm0                                          ; load 0
  comiss    xmm0, [rbx+Enemy.time]                              ; test if the picture is over
  jb        .EnemiesUpdate_Move                                 ; branch if it is not
  mov       rcx, rbx                                            ; load the enemy
  call      Next_Picture                                        ; show the next one
  cmp       qword [rbx+Enemy.kind], 0                           ; test if it is still there
  je        .EnemiesUpdate_Skip                                 ; branch if it is gone
  jmp       .EnemiesUpdate_Picture                              ; test the time again
.EnemiesUpdate_Move:
  mov       rcx, rbx                                            ; load the enemy
  call      Move_Enemy                                          ; move it
.EnemiesUpdate_New:
  cmp       dword [rbx+Enemy.time], 0                           ; test if the move started a new list
  jne       .EnemiesUpdate_Draw                                 ; branch if not
  mov       rcx, rbx                                            ; load the enemy
  call      Next_Picture                                        ; show its first picture
  jmp       .EnemiesUpdate_New                                  ; that can start a list too
.EnemiesUpdate_Draw:
  mov       rcx, rbx                                            ; load the enemy
  call      EnemyDraw                                           ; draw it
.EnemiesUpdate_Skip:
  add       rbx, Enemy_size                                     ; go to the next one
  jmp       .EnemiesUpdate_Next                                 ; repeat for the next one
.EnemiesUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Lets an enemy die.
;
; @details Much damage at once makes it burst. Some lose what they carry.
;
; @param   rcx  the enemy
; @retval  None
;
Kill_Enemy:
.Kill_Enemy_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rdx, [rax+EnemyKind.die]                            ; load pictures of death
  mov       r8d, [rax+EnemyKind.health]                         ; load its first health
  add       r8d, [rbx+Enemy.health]                             ; add the health below 0
  jns       .Kill_Enemy_Start                                   ; branch if the damage was not that high
  mov       r8, [rax+EnemyKind.burst]                           ; load pictures of a violent death
  test      r8, r8                                              ; test them
  cmovnz    rdx, r8                                             ; use them if there are some
.Kill_Enemy_Start:
  mov       r8d, STATE_DEAD                                     ; load the state
  call      Set_List                                            ; start the pictures
  mov       dword [rbx+Enemy.fall], 0                           ; start to fall
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  test      dword [rax+EnemyKind.flags], KIND_IS_THING          ; test for a barrel
  jnz       .Kill_Enemy_Pop_Registers                           ; branch if it does not count
  inc       dword [Enemies_Killed]                              ; count it
  mov       edx, [rax+EnemyKind.drop]                           ; load what it carries
  test      edx, edx                                            ; test it
  jz        .Kill_Enemy_Pop_Registers                           ; branch if it is nothing
  mov       rcx, rbx                                            ; load the place
  call      ItemsDrop                                           ; put it down
  mov       rcx, rbx                                            ; load the place
  mov       rdx, [rbx+Enemy.kind]                               ; load the kind
  mov       edx, [rdx+EnemyKind.drop]                           ; load what it loses
  call      EventDrop                                           ; tell the others
.Kill_Enemy_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Hurts an enemy.
;
; @details It hunts whoever hurt it, also another enemy.
;
; @param   rcx  the enemy
; @param   edx  damage
; @param   r8   body that caused it, or 0
; @retval  None
;
global EnemyHurt
EnemyHurt:
.EnemyHurt_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the enemy
  mov       esi, edx                                            ; keep the damage
  mov       rdi, r8                                             ; keep who caused it
  cmp       dword [rbx+Enemy.health], 0                         ; test if it lives
  jle       .EnemyHurt_Pop_Registers                            ; branch if not
.EnemyHurt_Push:
  cmp       dword [rbx+Enemy.state], STATE_CHARGE               ; test for a charge
  jne       .EnemyHurt_Force                                    ; branch if it does not fly
  mov       qword [rbx+Enemy.push], 0                           ; stop the charge
  mov       dword [rbx+Enemy.fall], 0                           ; stop it upward too
  mov       dword [rbx+Enemy.state], STATE_CHASE                ; hunt again
.EnemyHurt_Force:
  call      FightPush                                           ; calculate how the hit pushes
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  movss     xmm2, [rax+EnemyKind.push]                          ; load how light it is
  mulss     xmm0, xmm2                                          ; calculate speed along X
  mulss     xmm1, xmm2                                          ; calculate speed along Y
  addss     xmm0, [rbx+Enemy.push]                              ; add the old speed
  movss     [rbx+Enemy.push], xmm0                              ; store it
  addss     xmm1, [rbx+Enemy.push+4]                            ; add the old speed
  movss     [rbx+Enemy.push+4], xmm1                            ; store it
.EnemyHurt_Target:
  test      dword [rax+EnemyKind.flags], KIND_IS_THING          ; test for a barrel
  jnz       .EnemyHurt_Store                                    ; branch if it only remembers who it was
  test      rdi, rdi                                            ; test who it was
  jz        .EnemyHurt_Take                                     ; branch if it was nobody
  cmp       rdi, rbx                                            ; compare with the enemy itself
  je        .EnemyHurt_Take                                     ; branch if it hurt itself
.EnemyHurt_Store:
  mov       [rbx+Enemy.target], rdi                             ; hunt who it was
.EnemyHurt_Take:
  sub       [rbx+Enemy.health], esi                             ; reduce the health
  mov       rcx, rbx                                            ; load the enemy
  jg        .EnemyHurt_Pain                                     ; branch if it lives
  call      Kill_Enemy                                          ; let it die
  jmp       .EnemyHurt_Pop_Registers                            ; branch to the end
.EnemyHurt_Pain:
  mov       ecx, CHANCE_DICE                                    ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  mov       rdx, [rbx+Enemy.kind]                               ; load the kind
  cmp       eax, [rdx+EnemyKind.pain]                           ; compare with the chance
  ja        .EnemyHurt_Wake                                     ; branch if it feels no pain
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, [rdx+EnemyKind.hurt]                           ; load pictures of pain
  mov       r8d, STATE_PAIN                                     ; load the state
  call      Set_List                                            ; start them
  mov       rax, [rbx+Enemy.kind]                               ; load the kind
  mov       rcx, [rax+EnemyKind.cry]                            ; load sound of pain
  mov       rdx, rbx                                            ; load the place
  call      EventSoundAt                                        ; play it
  jmp       .EnemyHurt_Pop_Registers                            ; branch to the end
.EnemyHurt_Wake:
  cmp       dword [rbx+Enemy.state], STATE_IDLE                 ; test if it waits
  jne       .EnemyHurt_Pop_Registers                            ; branch if it is awake
  test      dword [rdx+EnemyKind.flags], KIND_IS_THING          ; test for a barrel
  jnz       .EnemyHurt_Pop_Registers                            ; branch if it cannot hunt
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, [rdx+EnemyKind.walk]                           ; load pictures of the hunt
  mov       r8d, STATE_CHASE                                    ; load the state
  call      Set_List                                            ; hunt
.EnemyHurt_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds an enemy by its number in Ultimate Doom Builder.
;
; @details Needs no stack.
;
; @param   ecx  type of the thing
; @retval  rax  the kind, or 0
;
Find_Kind:
.Find_Kind_Start:
  lea       rax, [Enemy_Kinds]                                  ; load the first kind
.Find_Kind_Next:
  mov       edx, [rax+EnemyKind.type]                           ; load its number
  test      edx, edx                                            ; test for the end of the table
  jz        .Find_Kind_None                                     ; branch if there are no more
  cmp       edx, ecx                                            ; compare the numbers
  je        .Find_Kind_Return                                   ; branch if it is found
  add       rax, EnemyKind_size                                 ; go to the next one
  jmp       .Find_Kind_Next                                     ; repeat for the next one
.Find_Kind_None:
  xor       eax, eax                                            ; load result, nothing found
.Find_Kind_Return:
  ret                                                           ; return to caller

;
; @brief   Stores the texture for one or all sides of a picture.
;
; @details Needs no stack.
;
; @param   rcx  the 8 sides
; @param   edx  texture, or the negative number to turn it around
; @param   r8d  sign for the side, 0 for all
; @retval  None
;
Store_Side:
.Store_Side_Start:
  sub       r8d, '0'                                            ; make the sign a number
  jz        .Store_Side_All                                     ; branch if it is for all sides
  dec       r8d                                                 ; count from 0
  cmp       r8d, SIDES                                          ; compare with the last side
  jae       .Store_Side_Return                                  ; branch if there is no such side
  mov       [rcx+r8*4], edx                                     ; store the texture
  ret                                                           ; return to caller
.Store_Side_All:
  mov       r8d, SIDES                                          ; load number of sides
.Store_Side_Next:
  mov       [rcx+r8*4-4], edx                                   ; store the texture
  dec       r8d                                                 ; go to the side in front
  jnz       .Store_Side_Next                                    ; branch until all are stored
.Store_Side_Return:
  ret                                                           ; return to caller

;
; @brief   Uses one lump for a picture if the names fit.
;
; @details The name has four letters for the enemy, one for the picture and one for
;          the side. Two more are for a side that shows the lump turned around.
;
; @param   rcx  the lump
; @param   rdx  the picture
; @param   r8   its 8 sides
; @retval  None
;
Use_Lump:
.Use_Lump_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve shadow space
  lea       rbx, [rcx+Lump.name]                                ; keep the name
  mov       rsi, rdx                                            ; keep the picture
  mov       rdi, r8                                             ; keep the sides
  movzx     r12d, byte [rsi+EnemyFrame.name+4]                  ; load letter of the picture
  cmp       r12b, [rbx+4]                                       ; compare the first letter
  je        .Use_Lump_Load                                      ; branch if it fits
  cmp       r12b, [rbx+6]                                       ; compare the second letter
  jne       .Use_Lump_Pop_Registers                             ; branch if none fits
.Use_Lump_Load:
  mov       rcx, rbx                                            ; load the name
  mov       edx, KIND_SPRITE                                    ; load kind of a sprite
  call      TexFind                                             ; load the texture
  mov       edx, eax                                            ; load the texture
  cmp       r12b, [rbx+4]                                       ; compare the first letter
  jne       .Use_Lump_Turned                                    ; branch if it does not fit
  mov       rcx, rdi                                            ; load the sides
  movzx     r8d, byte [rbx+5]                                   ; load sign for the side
  call      Store_Side                                          ; store it
.Use_Lump_Turned:
  cmp       r12b, [rbx+6]                                       ; compare the second letter
  jne       .Use_Lump_Pop_Registers                             ; branch if it does not fit
  neg       edx                                                 ; turn the picture around
  mov       rcx, rdi                                            ; load the sides
  movzx     r8d, byte [rbx+7]                                   ; load sign for the side
  call      Store_Side                                          ; store it
.Use_Lump_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Loads a list of pictures with all sides.
;
; @details Later WAD files replace the pictures of earlier ones.
;
; @param   rcx  first picture, or 0
; @retval  None
;
Load_List:
.Load_List_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the picture
  test      rcx, rcx                                            ; test the list
  jz        .Load_List_Pop_Registers                            ; branch if there is none
.Load_List_Picture:
  cmp       qword [rbx+EnemyFrame.name], 0                      ; test for the end of the list
  je        .Load_List_Pop_Registers                            ; branch if all are loaded
  mov       rax, rbx                                            ; load the picture
  lea       rdi, [Enemy_Frames]                                 ; load the first picture
  sub       rax, rdi                                            ; calculate its place
  lea       rdi, [Enemies_Pictures]                             ; load the textures
  lea       rdi, [rdi+rax*2]                                    ; go to its 8 sides
  xor       esi, esi                                            ; start with the first lump
.Load_List_Lump:
  mov       ecx, esi                                            ; load number of the lump
  inc       esi                                                 ; go to the next one
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test for the last lump
  jz        .Load_List_Next                                     ; branch if all are tested
  cmp       dword [rax+Lump.kind], KIND_SPRITE                  ; test for a sprite
  jne       .Load_List_Lump                                     ; branch if it is none
  mov       ecx, [rax+Lump.name]                                ; load four letters
  cmp       ecx, [rbx+EnemyFrame.name]                          ; compare with the enemy
  jne       .Load_List_Lump                                     ; branch if they differ
  mov       rcx, rax                                            ; load the lump
  mov       rdx, rbx                                            ; load the picture
  mov       r8, rdi                                             ; load its sides
  call      Use_Lump                                            ; use it if it fits
  jmp       .Load_List_Lump                                     ; repeat for the next lump
.Load_List_Next:
  add       rbx, EnemyFrame_size                                ; go to the next picture
  jmp       .Load_List_Picture                                  ; repeat for the next one
.Load_List_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Loads pictures and sounds of one kind of enemy.
;
; @details Only kinds that are on a map are loaded, and only once.
;
; @param   rcx  the kind
; @retval  None
;
global EnemyKindLoad
EnemyKindLoad:
.EnemyKindLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the kind
  mov       rax, [rbx+EnemyKind.idle]                           ; load the first picture
  lea       rcx, [Enemy_Frames]                                 ; load the first of all pictures
  sub       rax, rcx                                            ; calculate its place
  lea       rcx, [Enemies_Pictures]                             ; load the textures
  cmp       dword [rcx+rax*2], 0                                ; test if it is loaded
  jne       .EnemyKindLoad_Pop_Registers                        ; branch if it is
  mov       esi, LISTS-1                                        ; start with the last list
.EnemyKindLoad_List:
  mov       rcx, [rbx+rsi*8+EnemyKind.idle]                     ; load the list
  call      Load_List                                           ; load its pictures
  sub       esi, 1                                              ; go to the list in front
  jns       .EnemyKindLoad_List                                 ; branch until all are loaded
  mov       esi, SOUNDS-1                                       ; start with the last sound
.EnemyKindLoad_Sound:
  mov       rcx, [rbx+rsi*8+EnemyKind.see]                      ; load the sound
  call      SoundFind                                           ; load its samples
  sub       esi, 1                                              ; go to the sound in front
  jns       .EnemyKindLoad_Sound                                ; branch until all are loaded
.EnemyKindLoad_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Puts an enemy on the map.
;
; @details None.
;
; @param   rcx  the thing of the map
; @param   rdx  its kind
; @retval  None
;
Add_Enemy:
.Add_Enemy_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rsi, rcx                                            ; keep the thing
  mov       rdi, rdx                                            ; keep the kind
  mov       eax, [Enemies_Count]                                ; load number of enemies
  imul      rbx, rax, Enemy_size                                ; calculate the place
  add       rbx, [Enemies]                                      ; calculate the address
  movss     xmm0, [rsi+MapThing.x]                              ; load X
  movss     xmm1, [rsi+MapThing.y]                              ; load Y
  call      MapFindSector                                       ; find the sector
  test      rax, rax                                            ; test the sector
  jz        .Add_Enemy_Pop_Registers                            ; branch if it is outside of the map
  mov       ecx, [rax+MapSector.floor]                          ; load its floor
  mov       [rbx+Body.z], ecx                                   ; stand on it
  mov       ecx, [rax+MapSector.light]                          ; load its light
  mov       [rbx+Enemy.light], ecx                              ; store it
  mov       rax, [rsi+MapThing.x]                               ; load X and Y
  mov       [rbx+Body.x], rax                                   ; store them
.Add_Enemy_Size:
  mov       eax, [rdi+EnemyKind.radius]                         ; load the radius
  mov       [rbx+Body.radius], eax                              ; store it
  mov       eax, [rdi+EnemyKind.height]                         ; load the height
  mov       [rbx+Body.height], eax                              ; store it
  mov       ecx, [rdi+EnemyKind.flags]                          ; load what it is
  mov       eax, BODY_WALKS                                     ; load a body on the ground
  mov       edx, BODY_FLIES                                     ; load a body in the air
  test      ecx, KIND_IS_FLYING                                 ; test if it flies
  cmovnz    eax, edx                                            ; use it if so
  mov       edx, BODY_THING                                     ; load a barrel
  test      ecx, KIND_IS_THING                                  ; test for a barrel
  cmovnz    eax, edx                                            ; use it if so
  mov       [rbx+Body.kind], eax                                ; store the kind of body
  sete      dl                                                  ; set 1 for an enemy
  movzx     edx, dl                                             ; extend the number
  add       [Enemies_Total], edx                                ; barrels do not count
  shr       ecx, 3                                              ; move the sign for a tough one to the end
  and       ecx, 1                                              ; keep only this sign
  mov       [rbx+Body.tough], ecx                               ; store it
.Add_Enemy_State:
  mov       [rbx+Enemy.kind], rdi                               ; store the kind
  mov       eax, [rdi+EnemyKind.health]                         ; load the health
  mov       [rbx+Enemy.health], eax                             ; store it
  movss     xmm0, [rsi+MapThing.angle]                          ; load the angle
  mulss     xmm0, [Enemies_Degree]                              ; convert it
  movss     [rbx+Enemy.turn], xmm0                              ; store it
  mov       eax, [rsi+MapThing.flags]                           ; load the flags
  and       eax, FLAG_AMBUSH                                    ; keep the one for an ambush
  mov       [rbx+Enemy.ambush], eax                             ; store it
  mov       rcx, rbx                                            ; load the enemy
  mov       rdx, [rdi+EnemyKind.idle]                           ; load pictures of waiting
  xor       r8d, r8d                                            ; load the state
  call      Set_List                                            ; start them
  mov       ecx, START_DICE                                     ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  cvtsi2ss  xmm0, eax                                           ; convert the number
  mulss     xmm0, [Enemies_Step]                                ; convert it to seconds
  movss     [rbx+Enemy.time], xmm0                              ; not all think at the same time
  add       qword [rbx+Enemy.frame], EnemyFrame_size            ; show the first picture until then
  mov       rcx, rbx                                            ; load the enemy
  call      BodyFindGround                                      ; find the ground
  mov       eax, [rbx+Body.ground]                              ; load it
  mov       [rbx+Body.z], eax                                   ; stand on it
  inc       dword [Enemies_Count]                               ; count it
  mov       rcx, rbx                                            ; load the enemy
  call      CopyStart                                           ; prepare it for a client
  mov       rcx, rdi                                            ; load the kind
  call      EnemyKindLoad                                       ; load its pictures
.Add_Enemy_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Puts all enemies of the map in their places.
;
; @details The flags of a thing say for which skill it is.
;
; @param   None
; @retval  None
;
global EnemiesLoad
EnemiesLoad:
.EnemiesLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  call      NoiseLoad                                           ; prepare the noise
  mov       dword [Enemies_Count], 0                            ; no enemies are left
  mov       dword [Enemies_Total], 0                            ; none has to be killed
  mov       dword [Enemies_Killed], 0                           ; none is killed
  mov       rcx, [Enemies]                                      ; load the old list
  call      MemFree                                             ; release it
  mov       ecx, [Map_Thing_Count]                              ; load number of things
  inc       ecx                                                 ; never ask for nothing
  imul      ecx, ecx, Enemy_size                                ; calculate the size
  call      MemAlloc                                            ; get memory, it is all zero
  mov       [Enemies], rax                                      ; store the address
  test      rax, rax                                            ; test the memory
  jz        .EnemiesLoad_Pop_Registers                          ; branch if there is none
  cmp       dword [Net_Role], ROLE_HOST                         ; test for a game with others
  jb        .EnemiesLoad_Skill                                  ; branch if nobody else is there
  lea       rcx, [Mate_Kind]                                    ; load the kind of the other players
  call      EnemyKindLoad                                       ; load their pictures
.EnemiesLoad_Skill:
  call      ItemsSkill                                          ; get bit of the skill
  mov       edi, eax                                            ; keep it
  mov       rbx, [Map_Things]                                   ; load the first thing
  mov       esi, [Map_Thing_Count]                              ; load number of things
.EnemiesLoad_Next:
  sub       esi, 1                                              ; count down
  js        .EnemiesLoad_Pop_Registers                          ; branch if all are done
  mov       eax, [rbx+MapThing.flags]                           ; load the flags
  test      eax, edi                                            ; test the skill
  jz        .EnemiesLoad_Skip                                   ; branch if it is for another skill
  test      eax, [Items_Alone]                                  ; test for a thing that needs others
  jnz       .EnemiesLoad_Skip                                   ; branch if it is only for them
  mov       ecx, [rbx+MapThing.type]                            ; load the type
  call      Find_Kind                                           ; find the enemy
  test      rax, rax                                            ; test the result
  jz        .EnemiesLoad_Skip                                   ; branch if it is none
  mov       rcx, rbx                                            ; load the thing
  mov       rdx, rax                                            ; load the kind
  call      Add_Enemy                                           ; put it on the map
.EnemiesLoad_Skip:
  add       rbx, MapThing_size                                  ; go to the next thing
  jmp       .EnemiesLoad_Next                                   ; repeat for the next thing
.EnemiesLoad_Pop_Registers:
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

  align     8                                                   ; addresses need multiples of 8
Enemies_Acts:
  dq        0, Face_Target, Shoot_Bullets                       ; functions for the ACT_ numbers
  dq        Bite_Or_Throw, Bite, Throw_Missiles                 ; bites and missiles
  dq        Shoot_Again, Start_Charge                           ; shots without an end, and a charge
  dq        Scream, Slop, Explode                               ; what a body does
Enemies_Turns:
  db        0, 1, -1, 2, -2, 3, -3, 4                           ; order of the ways, in eighths of a circle
Enemies_Upward:
  dd        0.0, 0.0, 1.0                                       ; direction upward
Enemies_One:
  dd        1.0                                                 ; one
Enemies_Half:
  dd        0.5                                                 ; one half
Enemies_Hand:
  dd        0.6                                                 ; part of the height where the hand is
Enemies_Reach:
  dd        44.0                                                ; reach of a bite to the edge of the target
Enemies_Arm:
  dd        16.0                                                ; reach to a door
Enemies_Near:
  dd        64.0                                                ; distance in which it feels the player behind it
Enemies_Direct:
  dd        200.0                                               ; distance in which it goes straight
Enemies_Range:
  dd        2048.0                                              ; range of bullets
Enemies_Spread:
  dd        0.0015339808                                        ; angle for each point of the dice, 22.5 degrees at most
Enemies_Gap:
  dd        0.0981748                                           ; half of the angle between two missiles
Enemies_Sway:
  dd        0.0125                                              ; small angle for each point of the dice
Enemies_Eighth:
  dd        0.78539816                                          ; one eighth of a circle
Enemies_Test:
  dd        12.0                                                ; length of a way that is tested
Enemies_Charge:
  dd        700.0                                               ; speed of a charge
Enemies_Climb:
  dd        140.0                                               ; speed of flying enemies upward
Enemies_Gravity:
  dd        1100.0                                              ; gravity
Enemies_Friction:
  dd        3.4                                                 ; part of a push that is lost in a second
Enemies_Slow:
  dd        25.0                                                ; square of a speed that is no move any more
Enemies_Step:
  dd        0.0285714286                                        ; one step in seconds, 1/35
Enemies_Forever:
  dd        1.0e9                                               ; seconds for a picture that stays
Enemies_Front:
  dd        28.6670328                                          ; 202.5 degrees and four full turns, never negative
Enemies_Sides:
  dd        1.27323954                                          ; sides for each part of a circle
Enemies_Dark:
  dd        0.45                                                ; light of a ghost
Enemies_Degree:
  dd        0.01745329252                                       ; one degree

;
; Variables.
; The .bss section is used for data that starts as zero.
;
section .bss                                                    ; section of variables

global Enemies                                                  ; accessible to other modules
global Enemies_Count                                            ; accessible to other modules
global Enemies_Killed                                           ; accessible to other modules
global Enemies_Total                                            ; accessible to other modules
  alignb    8                                                   ; addresses need multiples of 8
Enemies:
  resq      1                                                   ; all enemies of the map
Enemies_Count:
  resd      1                                                   ; number of places in the list
Enemies_Total:
  resd      1                                                   ; number of enemies at the start
Enemies_Killed:
  resd      1                                                   ; number of enemies that were killed
Enemies_To:
  resd      3                                                   ; way to the target
Enemies_Far:
  resd      1                                                   ; distance to the target
Enemies_Pictures:
  resd      MAX_ENEMY_FRAMES*SIDES                              ; textures of all pictures, less than 0 if turned around
