;
; FILE: weapons.asm
;
; DESCRIPTION:
; FighterVex Weapons. Holds what the player owns, chooses, raises, swings and fires a
; weapon. Every weapon is a row in a table, and every shot a list of pictures.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"
%include "raylib.inc"

extern Booth_On
extern cosf
extern DiceRoll
extern Effect_Ball
extern Effect_Plasma
extern Effect_Puff
extern Effect_Rocket
extern EffectAdd
extern EventSound
extern FightBullet
extern GetMouseWheelMove
extern Health_Berserk
extern IsKeyDown
extern IsKeyPressed
extern IsMouseButtonDown
extern MapFindSector
extern Menu_Open
extern NoiseMake
extern Player_Body
extern Player_Speed
extern Player_Time
extern Player_View
extern sinf
extern SoundFind
extern SoundPlay
extern SpriteScreen
extern TexFind
extern Trace_Place

RIGHT                         equ 12                            ; place of the axis to the right behind the eye
UP                            equ 24                            ; place of the axis upward behind the eye
FORWARD                       equ 36                            ; place of the axis forward behind the eye
KEYS                          equ 7                             ; number keys that choose a weapon
STRONG                        equ 10                            ; factor for strong fists
START_FIST                    equ 1<<WEAPON_FIST                ; mark of the fist
START_PISTOL                  equ 1<<WEAPON_PISTOL              ; mark of the pistol
START_WEAPONS                 equ START_FIST|START_PISTOL       ; weapons at the start
START_BULLETS                 equ 50                            ; bullets at the start

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Gets the row of a weapon.
;
; @details The number must be valid.
;
; @param   ecx  number of the weapon
; @retval  rax  address of the row
;
Get_Weapon:
.Get_Weapon_Start:
  imul      ecx, ecx, Weapon_size                               ; calculate place of the row
  lea       rax, [Weapon_Table]                                 ; load address of the table
  add       rax, rcx                                            ; calculate address of the row
  ret                                                           ; return to caller

;
; @brief   Tests if a weapon can shoot.
;
; @details It must be owned and have enough ammunition.
;
; @param   ecx  number of the weapon
; @retval  eax  1 if it can shoot, else 0
;
global WeaponReady
WeaponReady:
.WeaponReady_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.WeaponReady_Get:
  mov       edx, ecx                                            ; copy the number
  xor       r8d, r8d                                            ; load result, it cannot
  bt        [Weapon_Owned], edx                                 ; test if it is owned
  jnc       .WeaponReady_Pop_Registers                          ; branch if it is not
  call      Get_Weapon                                          ; get the row
  movsxd    rdx, dword [rax+Weapon.ammo]                        ; load kind of ammunition
  mov       r8d, 1                                              ; load result, it can
  test      edx, edx                                            ; test the kind
  js        .WeaponReady_Pop_Registers                          ; branch if it needs none
  cmp       dword [Booth_On], 0                                 ; test the Booth mode
  jne       .WeaponReady_Pop_Registers                          ; branch if ammunition never ends
  lea       r9, [Weapon_Ammo]                                   ; load address of the ammunition
  mov       ecx, [r9+rdx*4]                                     ; load the amount
  xor       r8d, r8d                                            ; load result, it cannot
  cmp       ecx, [rax+Weapon.use]                               ; compare with the need of a shot
  setge     r8b                                                 ; set result if there is enough
.WeaponReady_Pop_Registers:
  mov       eax, r8d                                            ; load the result
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Chooses the best weapon that can shoot.
;
; @details Rockets and the BFG are never chosen by the engine. The fist always
;          works.
;
; @param   None
; @retval  None
;
Choose_Best:
.Choose_Best_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  lea       rbx, [Weapon_Best]                                  ; load the list, best one first
.Choose_Best_Next:
  movzx     ecx, byte [rbx]                                     ; load a weapon
  call      WeaponReady                                         ; test it
  inc       rbx                                                 ; go to the next one
  test      eax, eax                                            ; test result
  jz        .Choose_Best_Next                                   ; branch until one can shoot
  movzx     ecx, byte [rbx-1]                                   ; load the weapon
  mov       [Weapon_Next], ecx                                  ; choose it
.Choose_Best_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Chooses the next owned weapon with a key.
;
; @details The same key again changes between both weapons it has.
;
; @param   ecx  number key from 1 to 7
; @retval  None
;
Choose_Key:
.Choose_Key_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, ecx                                            ; keep the key
  mov       esi, [Weapon_Next]                                  ; start with the chosen weapon
  mov       edi, WEAPONS                                        ; load number of weapons
.Choose_Key_Next:
  inc       esi                                                 ; go to the next weapon
  xor       eax, eax                                            ; load the first weapon
  cmp       esi, WEAPONS                                        ; compare with the number of weapons
  cmovae    esi, eax                                            ; start again after the last one
  mov       ecx, esi                                            ; load the weapon
  call      Get_Weapon                                          ; get its row
  cmp       [rax+Weapon.key], ebx                               ; compare the keys
  jne       .Choose_Key_Count                                   ; branch if it has another one
  bt        [Weapon_Owned], esi                                 ; test if it is owned
  jc        .Choose_Key_Store                                   ; branch if it is
.Choose_Key_Count:
  dec       edi                                                 ; count down
  jnz       .Choose_Key_Next                                    ; branch until all are tested
  jmp       .Choose_Key_Pop_Registers                           ; branch to the end, there is none
.Choose_Key_Store:
  mov       [Weapon_Next], esi                                  ; choose it
.Choose_Key_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Chooses a weapon with the mouse wheel.
;
; @details Leaves out weapons that cannot shoot.
;
; @param   ecx  1 for the next one, -1 for the one in front
; @retval  None
;
Choose_Wheel:
.Choose_Wheel_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       ebx, ecx                                            ; keep the direction
  mov       esi, [Weapon_Next]                                  ; start with the chosen weapon
.Choose_Wheel_Next:
  add       esi, ebx                                            ; go to the next weapon
  xor       eax, eax                                            ; load the first weapon
  cmp       esi, WEAPONS                                        ; compare with the number of weapons
  cmovge    esi, eax                                            ; start again after the last one
  mov       eax, WEAPONS-1                                      ; load the last weapon
  test      esi, esi                                            ; test the number
  cmovs     esi, eax                                            ; go on with the last one
  mov       ecx, esi                                            ; load the weapon
  call      WeaponReady                                         ; test it
  test      eax, eax                                            ; test result
  jz        .Choose_Wheel_Next                                  ; branch until one can shoot, the fist always can
  mov       [Weapon_Next], esi                                  ; choose it
.Choose_Wheel_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads the keys that choose a weapon.
;
; @details Number keys 1 to 7 and the mouse wheel.
;
; @param   None
; @retval  None
;
Read_Choice:
.Read_Choice_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, KEYS                                           ; start with the last key
.Read_Choice_Key:
  lea       ecx, [rbx+KEY_ONE-1]                                ; calculate the key
  call      IsKeyPressed                                        ; test it
  test      al, al                                              ; test result
  jz        .Read_Choice_Next                                   ; branch if it is not pressed
  mov       ecx, ebx                                            ; load the number
  call      Choose_Key                                          ; choose a weapon
.Read_Choice_Next:
  dec       ebx                                                 ; go to the key in front
  jnz       .Read_Choice_Key                                    ; branch until all are tested
  call      GetMouseWheelMove                                   ; get the way of the wheel
  xorps     xmm1, xmm1                                          ; load zero
  ucomiss   xmm0, xmm1                                          ; compare with zero
  je        .Read_Choice_Pop_Registers                          ; branch if it did not turn
  mov       ecx, -1                                             ; load the direction to the front
  mov       eax, 1                                              ; load the direction to the back
  cmovb     ecx, eax                                            ; down means the next weapon
  call      Choose_Wheel                                        ; choose a weapon
.Read_Choice_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests the trigger.
;
; @details Left mouse button or left control key.
;
; @param   None
; @retval  eax  1 if it is held and no other weapon is chosen, else 0
;
Read_Trigger:
.Read_Trigger_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Read_Trigger_Test:
  mov       ecx, [Weapon_Now]                                   ; load the weapon
  xor       eax, eax                                            ; load result, no shot
  cmp       ecx, [Weapon_Next]                                  ; compare with the chosen one
  jne       .Read_Trigger_Pop_Registers                         ; branch if another one is chosen
  cmp       [Menu_Open], eax                                    ; test for the menu
  jne       .Read_Trigger_Pop_Registers                         ; branch if the mouse belongs to it
  mov       ecx, MOUSE_LEFT                                     ; load the button
  call      IsMouseButtonDown                                   ; test it
  movzx     eax, al                                             ; keep the result byte only
  test      eax, eax                                            ; test result
  jnz       .Read_Trigger_Pop_Registers                         ; branch if it is held
  mov       ecx, KEY_LEFT_CONTROL                               ; load the key
  call      IsKeyDown                                           ; test it
  movzx     eax, al                                             ; keep the result byte only
.Read_Trigger_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Makes a random number.
;
; @details Numbers near zero come more often, like with two dice.
;
; @param   None
; @retval  xmm0 number between -1 and 1
;
Random_Part:
.Random_Part_Start:
  mov       eax, [Weapon_Seed]                                  ; load the last number
  imul      eax, eax, 1664525                                   ; mix its bits
  add       eax, 1013904223                                     ; never stay at zero
  mov       ecx, eax                                            ; keep the first number
  imul      eax, eax, 1664525                                   ; mix its bits
  add       eax, 1013904223                                     ; never stay at zero
  mov       [Weapon_Seed], eax                                  ; store the second number
  sar       ecx, 1                                              ; make room for the sum
  sar       eax, 1                                              ; make room for the sum
  add       eax, ecx                                            ; add both
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  mulss     xmm0, [Weapon_Random]                               ; scale it from -1 to 1
  ret                                                           ; return to caller

;
; @brief   Shoots one bullet.
;
; @details Shows a puff of smoke in front of the wall that it hits.
;
; @param   rcx  row of the weapon
; @retval  None
;
Shoot_Bullet:
.way                          equ 32                            ; place of the direction
.place                        equ 48                            ; place of the smoke
.Shoot_Bullet_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 64                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the row
.Shoot_Bullet_Aim:
  call      Random_Part                                         ; get a random number, it needs no stack
  mulss     xmm0, [rbx+Weapon.side]                             ; calculate the way to the side
  shufps    xmm0, xmm0, 0                                       ; use it for all axes
  movups    [rsp+.way], xmm0                                    ; keep it
  call      Random_Part                                         ; get a random number
  mulss     xmm0, [rbx+Weapon.high]                             ; calculate the way upward
  shufps    xmm0, xmm0, 0                                       ; use it for all axes
  lea       rax, [Player_View]                                  ; load the view
  movups    xmm1, [rax+UP]                                      ; load the axis upward
  mulps     xmm0, xmm1                                          ; calculate the way upward
  movups    xmm1, [rsp+.way]                                    ; load the way to the side
  movups    xmm2, [rax+RIGHT]                                   ; load the axis to the right
  mulps     xmm1, xmm2                                          ; calculate the way to the side
  addps     xmm0, xmm1                                          ; add both ways
  movups    xmm1, [rax+FORWARD]                                 ; load the axis forward
  addps     xmm0, xmm1                                          ; add it
  movups    [rsp+.way], xmm0                                    ; store the direction
  movss     xmm1, [rbx+Weapon.range]                            ; load the range
  shufps    xmm1, xmm1, 0                                       ; use it for all axes
  mulps     xmm0, xmm1                                          ; calculate the whole way
  movups    [rsp+.place], xmm0                                  ; store it
.Shoot_Bullet_Damage:
  mov       ecx, [rbx+Weapon.dice]                              ; load the sides of the dice
  call      DiceRoll                                            ; throw it
  imul      eax, [rbx+Weapon.damage]                            ; calculate the damage
  cmp       dword [Weapon_Now], WEAPON_FIST                     ; test for fists
  jne       .Shoot_Bullet_Shoot                                 ; branch if it is another weapon
  mov       ecx, 1                                              ; load usual strength
  mov       edx, STRONG                                         ; load great strength
  cmp       dword [Health_Berserk], 0                           ; test the strength
  cmovne    ecx, edx                                            ; use great strength
  imul      eax, ecx                                            ; calculate the damage
.Shoot_Bullet_Shoot:
  mov       r8d, eax                                            ; load the damage
  lea       rcx, [Player_View]                                  ; load the eyes
  lea       rdx, [rsp+.place]                                   ; load the way
  lea       r9, [Player_Body]                                   ; load the player
  call      FightBullet                                         ; shoot
  cmp       eax, TRACE_HIT                                      ; compare with a hit
  jne       .Shoot_Bullet_Pop_Registers                         ; branch if there is nothing to see
  movups    xmm0, [rsp+.way]                                    ; load the direction
  movss     xmm1, [Weapon_Gap]                                  ; load distance of the smoke
  shufps    xmm1, xmm1, 0                                       ; use it for all axes
  mulps     xmm0, xmm1                                          ; calculate the way back
  movups    xmm1, [Trace_Place]                                 ; load the hit
  subps     xmm1, xmm0                                          ; go back a little
  movups    [rsp+.place], xmm1                                  ; store place of the smoke
  lea       rcx, [Effect_Puff]                                  ; load the smoke
  lea       rdx, [rsp+.place]                                   ; load its place
  lea       r8, [Weapon_Upward]                                 ; it rises
  xor       r9d, r9d                                            ; it belongs to nobody
  call      EffectAdd                                           ; show it
.Shoot_Bullet_Pop_Registers:
  add       rsp, 64                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Shoots with a weapon.
;
; @details Takes the ammunition too.
;
; @param   None
; @retval  None
;
Shoot:
.place                        equ 32                            ; place where a missile starts
.Shoot_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 56                                             ; reserve space on the stack
  mov       ecx, [Weapon_Now]                                   ; load the weapon
  call      WeaponReady                                         ; test the ammunition
  test      eax, eax                                            ; test result
  jz        .Shoot_Pop_Registers                                ; branch if it is empty
  mov       ecx, [Weapon_Now]                                   ; load the weapon
  call      Get_Weapon                                          ; get its row
  mov       rbx, rax                                            ; keep the row
  movsxd    rdx, dword [rbx+Weapon.ammo]                        ; load kind of ammunition
  test      edx, edx                                            ; test the kind
  js        .Shoot_Missile                                      ; branch if it needs none
  mov       eax, [rbx+Weapon.use]                               ; load the need of a shot
  lea       rcx, [Weapon_Ammo]                                  ; load address of the ammunition
  xor       r8d, r8d                                            ; load no need
  cmp       dword [Booth_On], 0                                 ; test the Booth mode
  cmovne    eax, r8d                                            ; ammunition never ends there
  sub       [rcx+rdx*4], eax                                    ; take it
  mov       eax, [Weapon_Flash_Light]                           ; load light of a shot
  mov       [Weapon_Flash], eax                                 ; light the room
.Shoot_Missile:
  lea       rcx, [Player_Body]                                  ; load the player
  call      NoiseMake                                           ; enemies hear it
  mov       rcx, [rbx+Weapon.missile]                           ; load the missile
  test      rcx, rcx                                            ; test for bullets
  jz        .Shoot_Bullets                                      ; branch if it shoots bullets
  lea       r8, [Player_View+FORWARD]                           ; it flies forward
  mov       rax, [Player_View]                                  ; load X and Y of the eye
  mov       [rsp+.place], rax                                   ; store them
  movss     xmm0, [Player_View+8]                               ; load height of the eye
  subss     xmm0, [Weapon_Below]                                ; the muzzle is lower
  movss     [rsp+.place+8], xmm0                                ; store the height
  lea       rdx, [rsp+.place]                                   ; load the place
  lea       r9, [Player_Body]                                   ; load the owner
  call      EffectAdd                                           ; start the missile
  jmp       .Shoot_Pop_Registers                                ; branch to the end
.Shoot_Bullets:
  mov       esi, [rbx+Weapon.count]                             ; load number of bullets
.Shoot_Next:
  mov       rcx, rbx                                            ; load the row
  call      Shoot_Bullet                                        ; shoot one
  dec       esi                                                 ; count down
  jnz       .Shoot_Next                                         ; branch until all are shot
.Shoot_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Starts one picture of a shot.
;
; @details Adds its time to the rest of the last one, so the rate of fire does
;          not depend on the monitor.
;
; @param   rcx  picture
; @retval  None
;
Start_Frame:
.Start_Frame_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the picture
  mov       [Weapon_Frame], rcx                                 ; store it
  movss     xmm0, [rbx+WeaponFrame.time]                        ; load its time
  mulss     xmm0, [Weapon_Step]                                 ; make seconds of it
  addss     xmm0, [Weapon_Time]                                 ; add the rest of the last one
  movss     [Weapon_Time], xmm0                                 ; store the time
.Start_Frame_Act:
  test      dword [rbx+WeaponFrame.action], ACTION_SHOOT        ; test for a shot
  jz        .Start_Frame_Sound                                  ; branch if there is none
  call      Shoot                                               ; shoot
.Start_Frame_Sound:
  mov       rcx, [rbx+WeaponFrame.sound]                        ; load the sound
  call      SoundPlay                                           ; play it
  mov       rcx, [rbx+WeaponFrame.sound]                        ; load the sound
  lea       rdx, [Player_Body]                                  ; load the place
  call      EventSound                                          ; tell the others
.Start_Frame_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Starts a shot if the player wants one.
;
; @details Without ammunition the best other weapon is chosen.
;
; @param   None
; @retval  eax  1 if a shot started, else 0
;
Try_Shot:
.Try_Shot_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Try_Shot_Test:
  mov       ecx, [Weapon_Now]                                   ; load the weapon
  cmp       ecx, [Weapon_Next]                                  ; compare with the chosen one
  mov       eax, 0                                              ; load result, no shot
  jne       .Try_Shot_Pop_Registers                             ; branch if it is on the way out
  call      Read_Trigger                                        ; test the trigger
  test      eax, eax                                            ; test result
  jz        .Try_Shot_Pop_Registers                             ; branch if it is not held
  mov       ecx, [Weapon_Now]                                   ; load the weapon
  call      WeaponReady                                         ; test the ammunition
  test      eax, eax                                            ; test result
  jz        .Try_Shot_Empty                                     ; branch if there is not enough
  mov       ecx, [Weapon_Now]                                   ; load the weapon
  call      Get_Weapon                                          ; get its row
  mov       rcx, [rax+Weapon.frames]                            ; load the first picture
  call      Start_Frame                                         ; start the shot
  mov       eax, 1                                              ; load result, a shot
  jmp       .Try_Shot_Pop_Registers                             ; branch to the end
.Try_Shot_Empty:
  call      Choose_Best                                         ; choose another weapon
  xor       eax, eax                                            ; load result, no shot
.Try_Shot_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Goes on with a shot.
;
; @details Several short pictures can pass in one frame.
;
; @param   None
; @retval  None
;
Run_Shot:
.Run_Shot_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  movss     xmm0, [Weapon_Time]                                 ; load the time
  subss     xmm0, [Player_Time]                                 ; subtract the time of the frame
  movss     [Weapon_Time], xmm0                                 ; store the time
.Run_Shot_Next:
  xorps     xmm1, xmm1                                          ; load zero
  comiss    xmm1, [Weapon_Time]                                 ; compare with the time
  jb        .Run_Shot_Pop_Registers                             ; branch if the picture still shows
  mov       rbx, [Weapon_Frame]                                 ; load the picture
  test      dword [rbx+WeaponFrame.action], ACTION_AGAIN        ; test if it can start again
  jz        .Run_Shot_Step                                      ; branch if it cannot
  call      Try_Shot                                            ; try another shot
  test      eax, eax                                            ; test result
  jnz       .Run_Shot_Next                                      ; branch if it started
.Run_Shot_Step:
  lea       rcx, [rbx+WeaponFrame_size]                         ; load the next picture
  cmp       qword [rcx+WeaponFrame.name], 0                     ; test for the end
  je        .Run_Shot_End                                       ; branch if it was the last one
  call      Start_Frame                                         ; start the next picture
  jmp       .Run_Shot_Next                                      ; repeat until the time fits
.Run_Shot_End:
  mov       qword [Weapon_Frame], 0                             ; the weapon rests
  call      Try_Shot                                            ; try another shot
  test      eax, eax                                            ; test result
  jnz       .Run_Shot_Next                                      ; branch if it started
  mov       dword [Weapon_Time], 0                              ; forget the rest of the time
.Run_Shot_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Lowers the old weapon and raises the new one.
;
; @details A weapon that is up can shoot.
;
; @param   None
; @retval  None
;
Run_Rest:
.Run_Rest_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  movss     xmm0, [Weapon_Low]                                  ; load how low it is
  movss     xmm1, [Weapon_Raise]                                ; load the speed
  mulss     xmm1, [Player_Time]                                 ; multiply by the time
  mov       ecx, [Weapon_Next]                                  ; load the chosen weapon
  cmp       ecx, [Weapon_Now]                                   ; compare with the weapon
  je        .Run_Rest_Up                                        ; branch if it is the same
  addss     xmm0, xmm1                                          ; lower it
  movss     [Weapon_Low], xmm0                                  ; store how low it is
  comiss    xmm0, [Weapon_Lowest]                               ; compare with the lowest place
  jb        .Run_Rest_Pop_Registers                             ; branch if it still shows
  mov       [Weapon_Now], ecx                                   ; take the new weapon
  mov       eax, [Weapon_Lowest]                                ; load the lowest place
  mov       [Weapon_Low], eax                                   ; start there
  cmp       ecx, WEAPON_SAW                                     ; compare with the chainsaw
  jne       .Run_Rest_Pop_Registers                             ; branch if it is another one
  mov       rcx, "DSSAWUP"                                      ; load sound of the start
  call      SoundPlay                                           ; play it
  jmp       .Run_Rest_Pop_Registers                             ; branch to the end
.Run_Rest_Up:
  subss     xmm0, xmm1                                          ; raise it
  xorps     xmm1, xmm1                                          ; load zero
  maxss     xmm0, xmm1                                          ; not above its place
  movss     [Weapon_Low], xmm0                                  ; store how low it is
  ucomiss   xmm0, xmm1                                          ; compare with zero
  jne       .Run_Rest_Pop_Registers                             ; branch if it is not up yet
  call      Try_Shot                                            ; shoot if the player wants
.Run_Rest_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Swings the weapon while the player walks.
;
; @details It comes to rest softly, and is steady during a shot.
;
; @param   None
; @retval  xmm0 way to the right in old pixels
; @retval  xmm1 way down in old pixels
;
Swing:
.right                        equ 32                            ; place of the way to the right
.Swing_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
.Swing_Size:
  movss     xmm0, [Player_Speed]                                ; load speed along X
  mulss     xmm0, xmm0                                          ; square it
  movss     xmm1, [Player_Speed+4]                              ; load speed along Y
  mulss     xmm1, xmm1                                          ; square it
  addss     xmm0, xmm1                                          ; add both squares
  sqrtss    xmm0, xmm0                                          ; calculate the speed
  mulss     xmm0, [Weapon_Swing_Part]                           ; make old pixels of it
  cmp       qword [Weapon_Frame], 0                             ; test for a shot
  je        .Swing_Soft                                         ; branch if there is none
  xorps     xmm0, xmm0                                          ; stand still
.Swing_Soft:
  subss     xmm0, [Weapon_Swing]                                ; calculate the difference
  movss     xmm1, [Player_Time]                                 ; load the time
  mulss     xmm1, [Weapon_Soft]                                 ; multiply by the softness
  minss     xmm1, [Weapon_One]                                  ; not more than the whole way
  mulss     xmm0, xmm1                                          ; take a part of it
  addss     xmm0, [Weapon_Swing]                                ; add the old swing
  movss     [Weapon_Swing], xmm0                                ; store the swing
  movss     xmm0, [Player_Time]                                 ; load the time
  mulss     xmm0, [Weapon_Rhythm]                               ; multiply by the rhythm
  addss     xmm0, [Weapon_Phase]                                ; add the old phase
  movss     xmm1, xmm0                                          ; copy it
  subss     xmm1, [Weapon_Turn]                                 ; take a whole turn away
  comiss    xmm1, [Weapon_Zero]                                 ; compare with zero
  jb        .Swing_Phase                                        ; branch if the turn is not over
  movss     xmm0, xmm1                                          ; start a new turn
.Swing_Phase:
  movss     [Weapon_Phase], xmm0                                ; store the phase
.Swing_Ways:
  call      cosf                                                ; calculate the way to the right
  mulss     xmm0, [Weapon_Swing]                                ; multiply by the swing
  movss     [rsp+.right], xmm0                                  ; keep it
  movss     xmm0, [Weapon_Phase]                                ; load the phase
  call      sinf                                                ; calculate the way down
  mulss     xmm0, [Weapon_Swing]                                ; multiply by the swing
  movss     xmm1, xmm0                                          ; copy it
  mulss     xmm1, [Weapon_Minus]                                ; change the sign
  maxss     xmm1, xmm0                                          ; always down
  movss     xmm0, [rsp+.right]                                  ; load the way to the right
.Swing_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Finds the picture of a weapon at rest.
;
; @details The chainsaw changes between two pictures and hums.
;
; @param   rcx  row of the weapon
; @retval  rax  address of the name
;
Rest_Picture:
.Rest_Picture_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the row
  lea       rsi, [rbx+Weapon.idle]                              ; load the first picture
.Rest_Picture_Time:
  movss     xmm0, [Weapon_Rest]                                 ; load the time
  subss     xmm0, [Player_Time]                                 ; subtract the time of the frame
  movss     [Weapon_Rest], xmm0                                 ; store it
  comiss    xmm0, [Weapon_Rest_Half]                            ; compare with half the time
  ja        .Rest_Picture_Done                                  ; branch if the first picture shows
  lea       rsi, [rbx+Weapon.idle2]                             ; load the second picture
  comiss    xmm0, [Weapon_Zero]                                 ; compare with zero
  ja        .Rest_Picture_Done                                  ; branch if there is time left
  mov       eax, [Weapon_Rest_Time]                             ; load the whole time
  mov       [Weapon_Rest], eax                                  ; start again
  cmp       dword [rbx+Weapon.hum], 0                           ; test if it hums
  je        .Rest_Picture_Done                                  ; branch if it is silent
  mov       rcx, "DSSAWIDL"                                     ; load sound of the chainsaw
  call      SoundPlay                                           ; play it
.Rest_Picture_Done:
  mov       rax, rsi                                            ; load the picture
.Rest_Picture_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws the weapon and its muzzle flash.
;
; @details The weapon has the light of the room, the flash shines by itself.
;
; @param   None
; @retval  None
;
Draw_Weapon:
.x                            equ 32                            ; place of the way to the right
.y                            equ 36                            ; place of the way down
.light                        equ 40                            ; place of the light
.Draw_Weapon_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space on the stack
.Draw_Weapon_Light:
  movss     xmm0, [Player_Body+Body.x]                          ; load X
  movss     xmm1, [Player_Body+Body.y]                          ; load Y
  call      MapFindSector                                       ; find the room
  movss     xmm0, [Weapon_One]                                  ; load full light
  test      rax, rax                                            ; test the sector
  jz        .Draw_Weapon_Place                                  ; branch if there is none
  movss     xmm0, [rax+MapSector.light]                         ; load its light
.Draw_Weapon_Place:
  movss     [rsp+.light], xmm0                                  ; store the light
  call      Swing                                               ; swing the weapon
  movss     [rsp+.x], xmm0                                      ; store the way to the right
  addss     xmm1, [Weapon_Base]                                 ; add place of all weapons
  addss     xmm1, [Weapon_Low]                                  ; add how low it is
  movss     [rsp+.y], xmm1                                      ; store the way down
  mov       rbx, [Weapon_Frame]                                 ; load the picture of a shot
  mov       rcx, rbx                                            ; its name comes first
  test      rbx, rbx                                            ; test for a shot
  jnz       .Draw_Weapon_Draw                                   ; branch if there is one
  mov       ecx, [Weapon_Now]                                   ; load the weapon
  call      Get_Weapon                                          ; get its row
  mov       rcx, rax                                            ; load the row
  call      Rest_Picture                                        ; find its picture
  mov       rcx, rax                                            ; load the name
.Draw_Weapon_Draw:
  movss     xmm1, [rsp+.x]                                      ; load the way to the right
  movss     xmm2, [rsp+.y]                                      ; load the way down
  movss     xmm3, [rsp+.light]                                  ; load the light
  call      SpriteScreen                                        ; draw the weapon
  test      rbx, rbx                                            ; test for a shot
  jz        .Draw_Weapon_Pop_Registers                          ; branch if there is none
  cmp       qword [rbx+WeaponFrame.flash], 0                    ; test for a flash
  je        .Draw_Weapon_Pop_Registers                          ; branch if there is none
  lea       rcx, [rbx+WeaponFrame.flash]                        ; load its name
  movss     xmm1, [rsp+.x]                                      ; load the way to the right
  movss     xmm2, [rsp+.y]                                      ; load the way down
  movss     xmm3, [Weapon_One]                                  ; load full light
  call      SpriteScreen                                        ; draw the flash
.Draw_Weapon_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Runs the weapon for one frame.
;
; @details Must run after all sprites of the map, because it is in front.
;
; @param   None
; @retval  None
;
global WeaponUpdate
WeaponUpdate:
.WeaponUpdate_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.WeaponUpdate_Fade:
  movss     xmm0, [Player_Time]                                 ; load the time
  movss     xmm1, [Weapon_Message]                              ; load time of the message
  subss     xmm1, xmm0                                          ; it gets shorter
  movss     [Weapon_Message], xmm1                              ; store it
  mulss     xmm0, [Weapon_Fade]                                 ; calculate how much the light fades
  movss     xmm1, [Weapon_Flash]                                ; load light of the shot
  subss     xmm1, xmm0                                          ; make it darker
  maxss     xmm1, [Weapon_Zero]                                 ; not below zero
  movss     [Weapon_Flash], xmm1                                ; store it
.WeaponUpdate_Run:
  cmp       dword [Menu_Open], 0                                ; test for the menu
  jne       .WeaponUpdate_Frame                                 ; branch if the keys belong to it
  call      Read_Choice                                         ; read the keys
.WeaponUpdate_Frame:
  cmp       qword [Weapon_Frame], 0                             ; test for a shot
  je        .WeaponUpdate_Rest                                  ; branch if there is none
  call      Run_Shot                                            ; go on with it
  jmp       .WeaponUpdate_Draw                                  ; branch to draw
.WeaponUpdate_Rest:
  call      Run_Rest                                            ; raise or lower the weapon
.WeaponUpdate_Draw:
  call      Draw_Weapon                                         ; draw it
.WeaponUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Adds ammunition.
;
; @details The player cannot carry more than Weapon_Most.
;
; @param   ecx  kind of ammunition
; @param   edx  amount
; @retval  eax  1 if there was room, else 0
;
Give_Ammo:
.Give_Ammo_Start:
  xor       eax, eax                                            ; load result, no room
  cmp       ecx, AMMO_KINDS                                     ; compare with the number of kinds
  jae       .Give_Ammo_Return                                   ; branch if it is no ammunition
  lea       r8, [Weapon_Ammo]                                   ; load address of the ammunition
  lea       r9, [Weapon_Most]                                   ; load address of the limits
  mov       r10d, [r8+rcx*4]                                    ; load the amount
  cmp       r10d, [r9+rcx*4]                                    ; compare with the limit
  jge       .Give_Ammo_Return                                   ; branch if it is full
  add       r10d, edx                                           ; add the new amount
  cmp       r10d, [r9+rcx*4]                                    ; compare with the limit
  cmovg     r10d, [r9+rcx*4]                                    ; not above it
  mov       [r8+rcx*4], r10d                                    ; store the amount
  mov       eax, 1                                              ; load result, there was room
.Give_Ammo_Return:
  ret                                                           ; return to caller

;
; @brief   Gives the player a backpack.
;
; @details The first one doubles the limits. Each one has some ammunition.
;
; @param   None
; @retval  eax  1 always
;
Give_Backpack:
.Give_Backpack_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, AMMO_KINDS-1                                   ; start with the last kind
.Give_Backpack_Next:
  lea       rax, [Weapon_Start_Most]                            ; load the first limits
  mov       edx, [rax+rbx*4]                                    ; load the limit
  add       edx, edx                                            ; double it
  lea       rax, [Weapon_Most]                                  ; load the limits
  mov       [rax+rbx*4], edx                                    ; store it
  lea       rax, [Weapon_Pack]                                  ; load contents of a backpack
  mov       edx, [rax+rbx*4]                                    ; load the amount
  mov       ecx, ebx                                            ; load the kind
  call      Give_Ammo                                           ; add it
  sub       ebx, 1                                              ; go to the kind in front
  jns       .Give_Backpack_Next                                 ; branch until all are done
  mov       eax, 1                                              ; load result, it is always useful
.Give_Backpack_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Gives the player what lies on the map.
;
; @details A new weapon is taken into the hands at once.
;
; @param   rcx  pickup
; @retval  rax  name of the sound, or 0 if the player has no use for it
;
global WeaponGive
WeaponGive:
.WeaponGive_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the pickup
.WeaponGive_Ammo:
  mov       ecx, [rbx+Pickup.ammo]                              ; load kind of ammunition
  mov       edx, [rbx+Pickup.amount]                            ; load the amount
  cmp       ecx, AMMO_KINDS                                     ; compare with a backpack
  je        .WeaponGive_Backpack                                ; branch if it is one
  call      Give_Ammo                                           ; add the ammunition
  jmp       .WeaponGive_Weapon                                  ; branch to the weapon
.WeaponGive_Backpack:
  call      Give_Backpack                                       ; add the backpack
.WeaponGive_Weapon:
  mov       rsi, "DSITEMUP"                                     ; load sound of an item
  xor       ecx, ecx                                            ; load no sound
  test      eax, eax                                            ; test if there was room
  cmovz     rsi, rcx                                            ; there is no sound without use
  mov       ecx, [rbx+Pickup.weapon]                            ; load the weapon
  test      ecx, ecx                                            ; test for a weapon
  js        .WeaponGive_Message                                 ; branch if it is none
  bts       [Weapon_Owned], ecx                                 ; own it
  jc        .WeaponGive_Message                                 ; branch if it was owned before
  mov       [Weapon_Next], ecx                                  ; take it into the hands
  mov       rsi, "DSWPNUP"                                      ; load sound of a weapon
.WeaponGive_Message:
  test      rsi, rsi                                            ; test for use
  jz        .WeaponGive_Return                                  ; branch if there is none
  mov       rax, [rbx+Pickup.title]                             ; load the name
  mov       [Weapon_Message_Text], rax                          ; show it
  mov       eax, [Weapon_Message_Time]                          ; load time of the message
  mov       [Weapon_Message], eax                               ; start it
.WeaponGive_Return:
  mov       rax, rsi                                            ; load result, the sound
.WeaponGive_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tells what the player holds.
;
; @details The amount is -1 for weapons without ammunition.
;
; @param   None
; @retval  rax  name of the weapon
; @retval  edx  amount of ammunition
; @retval  ecx  limit of this ammunition
;
global WeaponState
WeaponState:
.WeaponState_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.WeaponState_Get:
  mov       ecx, [Weapon_Now]                                   ; load the weapon
  call      Get_Weapon                                          ; get its row
  movsxd    r8, dword [rax+Weapon.ammo]                         ; load kind of ammunition
  mov       rax, [rax+Weapon.title]                             ; load the name
  mov       edx, -1                                             ; load result, no ammunition
  xor       ecx, ecx                                            ; load result, no limit
  test      r8d, r8d                                            ; test the kind
  js        .WeaponState_Pop_Registers                          ; branch if it needs none
  lea       r9, [Weapon_Ammo]                                   ; load address of the ammunition
  mov       edx, [r9+r8*4]                                      ; load the amount
  lea       r9, [Weapon_Most]                                   ; load address of the limits
  mov       ecx, [r9+r8*4]                                      ; load the limit
.WeaponState_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Gives the player the first weapons.
;
; @details Fist, pistol and 50 bullets.
;
; @param   None
; @retval  None
;
global WeaponStart
WeaponStart:
.WeaponStart_Start:
  mov       dword [Weapon_Owned], START_WEAPONS                 ; own the first weapons
  mov       dword [Weapon_Now], WEAPON_PISTOL                   ; hold the pistol
  mov       dword [Weapon_Next], WEAPON_PISTOL                  ; keep it
  movups    xmm0, [Weapon_Start_Most]                           ; load the first limits
  movups    [Weapon_Most], xmm0                                 ; store them
  xorps     xmm0, xmm0                                          ; load zero
  movups    [Weapon_Ammo], xmm0                                 ; start without ammunition
  mov       dword [Weapon_Ammo+AMMO_BULLETS*4], START_BULLETS   ; add the bullets
  mov       eax, [Weapon_Lowest]                                ; load the lowest place
  mov       [Weapon_Low], eax                                   ; raise the weapon at the start
  mov       qword [Weapon_Frame], 0                             ; no shot is running
  mov       dword [Weapon_Time], 0                              ; no time is left from an old shot
  mov       dword [Weapon_Message], 0                           ; no message shows
  ret                                                           ; return to caller

;
; @brief   Loads pictures and sounds of all weapons.
;
; @details So the first shot does not wait.
;
; @param   None
; @retval  None
;
global WeaponLoad
WeaponLoad:
.WeaponLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  lea       rbx, [Weapon_Pictures]                              ; load the first picture
.WeaponLoad_Next:
  mov       rcx, rbx                                            ; load the name
  mov       edx, KIND_SPRITE                                    ; ask for a sprite
  call      TexFind                                             ; load the picture, no name is no picture
  lea       rcx, [rbx+WeaponFrame.flash]                        ; load name of the flash
  mov       edx, KIND_SPRITE                                    ; ask for a sprite
  call      TexFind                                             ; load the flash
  mov       rcx, [rbx+WeaponFrame.sound]                        ; load the sound
  call      SoundFind                                           ; load it
  add       rbx, WeaponFrame_size                               ; go to the next picture
  lea       rax, [Weapon_Pictures_End]                          ; load the end of all lists
  cmp       rbx, rax                                            ; compare both
  jb        .WeaponLoad_Next                                    ; branch until all are loaded
.WeaponLoad_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

; Writes one picture: name, flash, sound, time, action
%macro picture 5
  dq        %1, %2, %3                                          ; name, flash and sound
  dd        %4, %5                                              ; time and action
%endmacro

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

  align     16                                                  ; limits are read 16 bytes at once
Weapon_Start_Most:
  dd        200, 50, 50, 300                                    ; limits of bullets, shells, rockets, cells
Weapon_Pack:
  dd        10, 4, 1, 20                                        ; contents of a backpack
Weapon_Table:                                                   ; one row for each weapon, in the order of WEAPON_ numbers
; Fist
  dq        Weapon_Fist, Frames_Fist                            ; name for the player, pictures of a shot
  dq        "PUNGA0", "PUNGA0", 0                               ; pictures at rest, and missile
  dd        AMMO_NONE, 0, 1                                     ; ammunition, need and bullets
  dd        0.09, 0.0, 80.0                                     ; spread to the side and up, and range
  dd        1, 0                                                ; key, and 1 for a sound at rest
  dd        2, 10                                               ; damage and dice
; Chainsaw
  dq        Weapon_Saw, Frames_Saw                              ; name for the player, pictures of a shot
  dq        "SAWGC0", "SAWGD0", 0                               ; pictures at rest, and missile
  dd        AMMO_NONE, 0, 1                                     ; ammunition, need and bullets
  dd        0.09, 0.0, 81.0                                     ; spread to the side and up, and range
  dd        1, 1                                                ; key, and 1 for a sound at rest
  dd        2, 10                                               ; damage and dice
; Pistol
  dq        Weapon_Pistol, Frames_Pistol                        ; name for the player, pictures of a shot
  dq        "PISGA0", "PISGA0", 0                               ; pictures at rest, and missile
  dd        AMMO_BULLETS, 1, 1                                  ; ammunition, need and bullets
  dd        0.03, 0.02, 8192.0                                  ; spread to the side and up, and range
  dd        2, 0                                                ; key, and 1 for a sound at rest
  dd        5, 3                                                ; damage and dice
; Shotgun
  dq        Weapon_Shotgun, Frames_Shotgun                      ; name for the player, pictures of a shot
  dq        "SHTGA0", "SHTGA0", 0                               ; pictures at rest, and missile
  dd        AMMO_SHELLS, 1, 7                                   ; ammunition, need and bullets
  dd        0.098, 0.03, 8192.0                                 ; spread to the side and up, and range
  dd        3, 0                                                ; key, and 1 for a sound at rest
  dd        5, 3                                                ; damage and dice
; Super shotgun
  dq        Weapon_Super, Frames_Super                          ; name for the player, pictures of a shot
  dq        "SHT2A0", "SHT2A0", 0                               ; pictures at rest, and missile
  dd        AMMO_SHELLS, 2, 20                                  ; ammunition, need and bullets
  dd        0.198, 0.125, 8192.0                                ; spread to the side and up, and range
  dd        3, 0                                                ; key, and 1 for a sound at rest
  dd        5, 3                                                ; damage and dice
; Chaingun
  dq        Weapon_Chaingun, Frames_Chaingun                    ; name for the player, pictures of a shot
  dq        "CHGGA0", "CHGGA0", 0                               ; pictures at rest, and missile
  dd        AMMO_BULLETS, 1, 1                                  ; ammunition, need and bullets
  dd        0.07, 0.03, 8192.0                                  ; spread to the side and up, and range
  dd        4, 0                                                ; key, and 1 for a sound at rest
  dd        5, 3                                                ; damage and dice
; Rocket launcher
  dq        Weapon_Launcher, Frames_Launcher                    ; name for the player, pictures of a shot
  dq        "MISGA0", "MISGA0", Effect_Rocket                   ; pictures at rest, and missile
  dd        AMMO_ROCKETS, 1, 0                                  ; ammunition, need and bullets
  dd        0.0, 0.0, 0.0                                       ; spread to the side and up, and range
  dd        5, 0                                                ; key, and 1 for a sound at rest
  dd        0, 1                                                ; damage and dice
; Plasma rifle
  dq        Weapon_Plasma, Frames_Plasma                        ; name for the player, pictures of a shot
  dq        "PLSGA0", "PLSGA0", Effect_Plasma                   ; pictures at rest, and missile
  dd        AMMO_CELLS, 1, 0                                    ; ammunition, need and bullets
  dd        0.0, 0.0, 0.0                                       ; spread to the side and up, and range
  dd        6, 0                                                ; key, and 1 for a sound at rest
  dd        0, 1                                                ; damage and dice
; BFG
  dq        Weapon_Bfg, Frames_Bfg                              ; name for the player, pictures of a shot
  dq        "BFGGA0", "BFGGA0", Effect_Ball                     ; pictures at rest, and missile
  dd        AMMO_CELLS, 40, 0                                   ; ammunition, need and bullets
  dd        0.0, 0.0, 0.0                                       ; spread to the side and up, and range
  dd        7, 0                                                ; key, and 1 for a sound at rest
  dd        0, 1                                                ; damage and dice
Weapon_Pictures:                                                ; all lists of pictures follow
Frames_Fist:
  picture   "PUNGB0", 0, "DSPUNCH", 4.0, ACTION_SHOOT           ; strike
  picture   "PUNGC0", 0, 0, 4.0, ACTION_NONE                    ; arm is out
  picture   "PUNGD0", 0, 0, 5.0, ACTION_NONE                    ; arm comes back
  picture   "PUNGC0", 0, 0, 4.0, ACTION_AGAIN                   ; arm is down
  picture   0, 0, 0, 0.0, ACTION_NONE                           ; end of the list
Frames_Saw:
  picture   "SAWGA0", 0, "DSSAWFUL", 4.0, ACTION_SHOOT          ; saw forward
  picture   "SAWGB0", 0, "DSSAWFUL", 4.0, ACTION_REPEAT         ; saw back
  picture   0, 0, 0, 0.0, ACTION_NONE                           ; end of the list
Frames_Pistol:
  picture   "PISGB0", "PISFA0", "DSPISTOL", 6.0, ACTION_SHOOT   ; shot
  picture   "PISGC0", 0, 0, 4.0, ACTION_NONE                    ; recoil
  picture   "PISGB0", 0, 0, 4.0, ACTION_AGAIN                   ; back in place
  picture   0, 0, 0, 0.0, ACTION_NONE                           ; end of the list
Frames_Shotgun:
  picture   "SHTGA0", "SHTFA0", "DSSHOTGN", 4.0, ACTION_SHOOT   ; shot
  picture   "SHTGA0", "SHTFB0", 0, 3.0, ACTION_NONE             ; end of the flash
  picture   "SHTGB0", 0, 0, 5.0, ACTION_NONE                    ; hand goes to the pump
  picture   "SHTGC0", 0, 0, 5.0, ACTION_NONE                    ; pump back
  picture   "SHTGD0", 0, 0, 4.0, ACTION_NONE                    ; pump is back
  picture   "SHTGC0", 0, 0, 5.0, ACTION_NONE                    ; pump forward
  picture   "SHTGB0", 0, 0, 5.0, ACTION_NONE                    ; hand goes away
  picture   "SHTGA0", 0, 0, 6.0, ACTION_AGAIN                   ; back in place
  picture   0, 0, 0, 0.0, ACTION_NONE                           ; end of the list
Frames_Super:
  picture   "SHT2A0", "SHT2I0", "DSDSHTGN", 4.0, ACTION_SHOOT   ; shot
  picture   "SHT2A0", "SHT2J0", 0, 3.0, ACTION_NONE             ; end of the flash
  picture   "SHT2B0", 0, 0, 7.0, ACTION_NONE                    ; barrels go down
  picture   "SHT2C0", 0, "DSDBOPN", 7.0, ACTION_NONE            ; barrels open
  picture   "SHT2D0", 0, 0, 7.0, ACTION_NONE                    ; hand goes to the barrels
  picture   "SHT2E0", 0, "DSDBLOAD", 7.0, ACTION_NONE           ; shells go in
  picture   "SHT2F0", 0, 0, 7.0, ACTION_NONE                    ; hand goes away
  picture   "SHT2G0", 0, "DSDBCLS", 6.0, ACTION_NONE            ; barrels close
  picture   "SHT2H0", 0, 0, 7.0, ACTION_AGAIN                   ; back in place
  picture   0, 0, 0, 0.0, ACTION_NONE                           ; end of the list
Frames_Chaingun:
  picture   "CHGGA0", "CHGFA0", "DSPISTOL", 4.0, ACTION_SHOOT   ; first shot
  picture   "CHGGB0", "CHGFB0", "DSPISTOL", 4.0, ACTION_REPEAT  ; second shot
  picture   0, 0, 0, 0.0, ACTION_NONE                           ; end of the list
Frames_Launcher:
  picture   "MISGB0", "MISFA0", 0, 3.0, ACTION_SHOOT            ; rocket leaves
  picture   "MISGB0", "MISFB0", 0, 4.0, ACTION_NONE             ; fire
  picture   "MISGB0", "MISFC0", 0, 4.0, ACTION_NONE             ; fire gets smaller
  picture   "MISGB0", "MISFD0", 0, 4.0, ACTION_NONE             ; end of the fire
  picture   "MISGB0", 0, 0, 5.0, ACTION_AGAIN                   ; back in place
  picture   0, 0, 0, 0.0, ACTION_NONE                           ; end of the list
Frames_Plasma:
  picture   "PLSGA0", "PLSFA0", 0, 3.0, ACTION_REPEAT           ; shot
  picture   "PLSGB0", 0, 0, 20.0, ACTION_AGAIN                  ; cooling
  picture   0, 0, 0, 0.0, ACTION_NONE                           ; end of the list
Frames_Bfg:
  picture   "BFGGA0", 0, "DSBFG", 20.0, ACTION_NONE             ; charge
  picture   "BFGGB0", "BFGFA0", 0, 10.0, ACTION_NONE            ; bright flash
  picture   "BFGGC0", "BFGFB0", 0, 10.0, ACTION_REPEAT          ; ball leaves
  picture   0, 0, 0, 0.0, ACTION_NONE                           ; end of the list
Weapon_Pictures_End:                                            ; end of all lists
Weapon_Step:
  dd        0.0285714286                                        ; one step in seconds, 1/35
Weapon_Random:
  dd        4.65661287e-10                                      ; 1 / 2^31
Weapon_Zero:
  dd        0.0                                                 ; zero
Weapon_One:
  dd        1.0                                                 ; one
Weapon_Minus:
  dd        -1.0                                                ; changes a sign
Weapon_Upward:
  dd        0.0, 0.0, 1.0                                       ; direction upward
Weapon_Gap:
  dd        5.0                                                 ; distance of smoke from a wall
Weapon_Below:
  dd        9.0                                                 ; height of the eyes above the muzzle
Weapon_Base:
  dd        32.0                                                ; place of all weapons in old pixels
Weapon_Lowest:
  dd        96.0                                                ; how low a weapon goes until it is hidden
Weapon_Raise:
  dd        420.0                                               ; old pixels per second up and down
Weapon_Swing_Part:
  dd        0.019                                               ; old pixels of swing for one unit of speed
Weapon_Soft:
  dd        10.0                                                ; how fast the swing changes
Weapon_Rhythm:
  dd        6.4                                                 ; speed of the swing
Weapon_Turn:
  dd        6.28318531                                          ; one turn
Weapon_Flash_Light:
  dd        0.55                                                ; light of a shot
Weapon_Fade:
  dd        6.0                                                 ; how fast the light of a shot fades
Weapon_Rest_Time:
  dd        0.2285714                                           ; time of both pictures at rest
Weapon_Rest_Half:
  dd        0.1142857                                           ; time of one picture at rest
Weapon_Message_Time:
  dd        3.0                                                 ; how long a message shows
Weapon_Best:
  db        WEAPON_PLASMA, WEAPON_SUPER, WEAPON_CHAINGUN        ; best weapons first
  db        WEAPON_SHOTGUN, WEAPON_PISTOL                       ; then the usual ones
  db        WEAPON_SAW, WEAPON_FIST                             ; then those without ammunition
Weapon_Fist:
  db        "Fist", 0                                           ; name for the player
Weapon_Saw:
  db        "Chainsaw", 0                                       ; name for the player
Weapon_Pistol:
  db        "Pistol", 0                                         ; name for the player
Weapon_Shotgun:
  db        "Shotgun", 0                                        ; name for the player
Weapon_Super:
  db        "Super shotgun", 0                                  ; name for the player
Weapon_Chaingun:
  db        "Chaingun", 0                                       ; name for the player
Weapon_Launcher:
  db        "Rocket launcher", 0                                ; name for the player
Weapon_Plasma:
  db        "Plasma rifle", 0                                   ; name for the player
Weapon_Bfg:
  db        "BFG 9000", 0                                       ; name for the player

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Weapon_Ammo
global Weapon_Flash
global Weapon_Frame                                             ; accessible to other modules
global Weapon_Message
global Weapon_Message_Text
global Weapon_Next
global Weapon_Now
global Weapon_Owned
  alignb    16                                                  ; limits are stored 16 bytes at once
Weapon_Ammo:
  resd      AMMO_KINDS                                          ; ammunition of the player
Weapon_Most:
  resd      AMMO_KINDS                                          ; most ammunition that fits
Weapon_Frame:
  resq      1                                                   ; picture of a shot, or 0 at rest
Weapon_Message_Text:
  resq      1                                                   ; name of the last pickup
Weapon_Message:
  resd      1                                                   ; time left for the message
Weapon_Owned:
  resd      1                                                   ; one bit for each weapon
Weapon_Now:
  resd      1                                                   ; weapon in the hands
Weapon_Next:
  resd      1                                                   ; weapon that the player wants
Weapon_Time:
  resd      1                                                   ; time left for the picture
Weapon_Low:
  resd      1                                                   ; how low the weapon is in old pixels
Weapon_Flash:
  resd      1                                                   ; light of a shot
Weapon_Swing:
  resd      1                                                   ; size of the swing
Weapon_Phase:
  resd      1                                                   ; place in the swing
Weapon_Rest:
  resd      1                                                   ; time left for both pictures at rest
Weapon_Seed:
  resd      1                                                   ; last random number
