;
; FILE: player.asm
;
; DESCRIPTION:
; FighterVex Player. Reads keys and mouse, walks, falls and climbs, and gives the
; renderer the eye and the axes of the view.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"
%include "raylib.inc"

extern BodyFindGround
extern BodyMove
extern cosf
extern EnemiesPush
extern Game_Options
extern GetFrameTime
extern GetMouseDelta
extern Health_Dead
extern IsKeyDown
extern Map_Thing_Count
extern Map_Things
extern Menu_Open
extern Net_Player
extern sinf

CALM_FRAMES                   equ 10                            ; frames at the start without mouse

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Finds the start place of a player.
;
; @details The first one on the map is used.
;
; @param   r8d  type of the thing
; @retval  rdx  MapThing, or 0 if there is none
;
Find_Start:
.Find_Start_Start:
  mov       rdx, [Map_Things]                                   ; load the first thing
  mov       ecx, [Map_Thing_Count]                              ; load number of things
.Find_Start_Next:
  sub       ecx, 1                                              ; count down
  js        .Find_Start_None                                    ; branch if there is none
  cmp       [rdx+MapThing.type], r8d                            ; compare the type
  je        .Find_Start_Return                                  ; branch if it is found
  add       rdx, MapThing_size                                  ; go to the next thing
  jmp       .Find_Start_Next                                    ; repeat for the next one
.Find_Start_None:
  xor       edx, edx                                            ; load result, none
.Find_Start_Return:
  ret                                                           ; return to caller

;
; @brief   Puts the player at the start of the map.
;
; @details The command line can name another place. Without a start the player
;          stands at the middle of the map.
;
; @param   None
; @retval  None
;
global PlayerStart
PlayerStart:
.PlayerStart_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.PlayerStart_Find:
  lea       rdx, [Game_Options+Options.place]                   ; load the place of the command line
  cmp       dword [Game_Options+Options.at], 0                  ; test if there is one
  jne       .PlayerStart_Place                                  ; branch if there is one
  mov       r8d, [Net_Player]                                   ; load number of the player
  inc       r8d                                                 ; the places have the numbers 1 to 4
  call      Find_Start                                          ; find the own place
  test      rdx, rdx                                            ; test it
  jnz       .PlayerStart_Place                                  ; branch if there is one
  mov       r8d, THING_PLAYER                                   ; load the first place
  call      Find_Start                                          ; find it
  test      rdx, rdx                                            ; test it
  jz        .PlayerStart_Ground                                 ; branch if there is none
.PlayerStart_Place:
  mov       rax, [rdx+MapThing.x]                               ; load X and Y
  mov       [Player_Body+Body.x], rax                           ; store them
  movss     xmm0, [rdx+MapThing.angle]                          ; load the angle
  mulss     xmm0, [Player_Degree]                               ; change the unit
  movss     [Player_Turn], xmm0                                 ; store the angle
.PlayerStart_Ground:
  mov       dword [Player_Body+Body.kind], BODY_PLAYER          ; it is a player
  mov       eax, [Player_Wide]                                  ; load half of the width
  mov       [Player_Body+Body.radius], eax                      ; store it
  mov       eax, [Player_Tall]                                  ; load the height
  mov       [Player_Body+Body.height], eax                      ; store it
  xor       eax, eax                                            ; load zero
  mov       [Player_Speed], rax                                 ; stand still
  mov       [Player_Fall], eax                                  ; do not fall
  mov       eax, [Player_High]                                  ; load a height above all floors
  mov       [Player_Body+Body.z], eax                           ; start there, so every floor counts
  lea       rcx, [Player_Body]                                  ; load the body
  call      BodyFindGround                                      ; find the ground
  mov       eax, [Player_Body+Body.ground]                      ; load the ground
  mov       [Player_Body+Body.z], eax                           ; stand on it
  movss     xmm0, [Player_Body+Body.z]                          ; load height of the feet
  addss     xmm0, [Player_Eye]                                  ; add height of the eyes
  movss     [Player_Look], xmm0                                 ; store height of the eyes
.PlayerStart_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Reads two keys as one number.
;
; @details Both keys together cancel each other.
;
; @param   ecx  key for 1
; @param   edx  key for -1
; @retval  xmm0 1, 0 or -1
;
Read_Keys:
.Read_Keys_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       ebx, edx                                            ; keep the second key
.Read_Keys_Test:
  call      IsKeyDown                                           ; test the first key
  movzx     esi, al                                             ; keep the result
  mov       ecx, ebx                                            ; load the second key
  call      IsKeyDown                                           ; test the second key
  movzx     eax, al                                             ; keep the result byte only
  sub       esi, eax                                            ; calculate the direction
  xor       eax, eax                                            ; load 0
  cmp       [Menu_Open], eax                                    ; test for the menu
  cmovne    esi, eax                                            ; the player stands still behind it
  cvtsi2ss  xmm0, esi                                           ; make a float of it
.Read_Keys_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Turns the player with mouse and arrow keys.
;
; @details Nobody can look over the zenith.
;
; @param   None
; @retval  None
;
Turn_View:
.way                          equ 32                            ; place of the way of the mouse
.Turn_View_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
.Turn_View_Mouse:
  call      GetMouseDelta                                       ; get the way of the mouse, both floats are in rax
  xor       ecx, ecx                                            ; load no way
  cmp       [Game_Options+Options.shot], rcx                    ; test for a test picture
  cmovne    rax, rcx                                            ; ignore the mouse while a picture is made
  cmp       [Menu_Open], ecx                                    ; test for the menu
  cmovne    rax, rcx                                            ; the mouse belongs to the menu
  cmp       dword [Player_Frames], CALM_FRAMES                  ; compare with the first frames
  cmovb     rax, rcx                                            ; the mouse jumps when the window catches it
  inc       dword [Player_Frames]                               ; count the frame
  mov       [rsp+.way], rax                                     ; store the way
  movss     xmm0, [rsp+.way]                                    ; load the way to the right
  mulss     xmm0, [Player_Mouse]                                ; multiply by the speed of the mouse
  movss     xmm1, [Player_Turn]                                 ; load the angle
  subss     xmm1, xmm0                                          ; turn, right is negative
  movss     [Player_Turn], xmm1                                 ; store the angle
  movss     xmm0, [rsp+.way+4]                                  ; load the way down
  mulss     xmm0, [Player_Mouse]                                ; multiply by the speed of the mouse
  movss     xmm1, [Player_Tilt]                                 ; load the tilt
  subss     xmm1, xmm0                                          ; tilt, down is negative
  minss     xmm1, [Player_Most_Tilt]                            ; not over the zenith
  maxss     xmm1, [Player_Least_Tilt]                           ; not under the feet
  movss     [Player_Tilt], xmm1                                 ; store the tilt
.Turn_View_Arrows:
  mov       ecx, KEY_LEFT                                       ; load key for a left turn
  mov       edx, KEY_RIGHT                                      ; load key for a right turn
  call      Read_Keys                                           ; read both
  mulss     xmm0, [Player_Arrow]                                ; multiply by the speed of the keys
  mulss     xmm0, [Player_Time]                                 ; multiply by the time
  addss     xmm0, [Player_Turn]                                 ; add the angle
  movss     [Player_Turn], xmm0                                 ; store the angle
.Turn_View_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Calculates the axes of the view.
;
; @details Right is always level. Up stands on both other axes.
;
; @param   None
; @retval  None
;
global PlayerAim
PlayerAim:
.PlayerAim_Push_Registers:
  sub       rsp, 72                                             ; reserve space on the stack
  movaps    [rsp+32], xmm6                                      ; keep xmm6
  movaps    [rsp+48], xmm7                                      ; keep xmm7
.PlayerAim_Turn:
  movss     xmm0, [Player_Turn]                                 ; load the angle
  call      cosf                                                ; calculate the cosine
  movss     xmm6, xmm0                                          ; keep it
  movss     xmm0, [Player_Turn]                                 ; load the angle
  call      sinf                                                ; calculate the sine
  movss     xmm7, xmm0                                          ; keep it
  movss     [Player_Right], xmm7                                ; store X of right
  xorps     xmm1, xmm1                                          ; load zero
  movss     [Player_Right+8], xmm1                              ; store height of right
  subss     xmm1, xmm6                                          ; calculate minus cosine
  movss     [Player_Right+4], xmm1                              ; store Y of right
.PlayerAim_Tilt:
  movss     xmm0, [Player_Tilt]                                 ; load the tilt
  call      sinf                                                ; calculate the sine
  movss     [Player_Forward+8], xmm0                            ; store height of forward
  xorps     xmm1, xmm1                                          ; load zero
  subss     xmm1, xmm0                                          ; calculate minus sine
  movss     xmm2, xmm1                                          ; copy it
  mulss     xmm1, xmm6                                          ; calculate X of up
  mulss     xmm2, xmm7                                          ; calculate Y of up
  movss     [Player_Up], xmm1                                   ; store X of up
  movss     [Player_Up+4], xmm2                                 ; store Y of up
  movss     xmm0, [Player_Tilt]                                 ; load the tilt
  call      cosf                                                ; calculate the cosine
  movss     [Player_Up+8], xmm0                                 ; store height of up
  mulss     xmm6, xmm0                                          ; calculate X of forward
  mulss     xmm7, xmm0                                          ; calculate Y of forward
  movss     [Player_Forward], xmm6                              ; store X of forward
  movss     [Player_Forward+4], xmm7                            ; store Y of forward
.PlayerAim_Eye:
  mov       rax, [Player_Body+Body.x]                           ; load X and Y
  mov       [Player_View], rax                                  ; store X and Y of the eye
  mov       eax, [Player_Look]                                  ; load height of the eyes
  mov       [Player_View+8], eax                                ; store height of the eye
.PlayerAim_Pop_Registers:
  movaps    xmm6, [rsp+32]                                      ; restore xmm6
  movaps    xmm7, [rsp+48]                                      ; restore xmm7
  add       rsp, 72                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Changes the speed of the player.
;
; @details The speed comes close to the wanted one, so starts and stops are
;          soft. Player_Right holds the direction from the last frame.
;
; @param   None
; @retval  None
;
Change_Speed:
.side                         equ 32                            ; place of the wish to the side
.front                        equ 36                            ; place of the wish to the front
.Change_Speed_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
.Change_Speed_Keys:
  mov       ecx, KEY_D                                          ; load key for right
  mov       edx, KEY_A                                          ; load key for left
  call      Read_Keys                                           ; read both
  movss     [rsp+.side], xmm0                                   ; store the wish
  mov       ecx, KEY_W                                          ; load key for forward
  mov       edx, KEY_S                                          ; load key for back
  call      Read_Keys                                           ; read both
  movss     [rsp+.front], xmm0                                  ; store the wish
  mov       ecx, KEY_LEFT_SHIFT                                 ; load key for slow steps
  call      IsKeyDown                                           ; test the key
  movss     xmm4, [Player_Run]                                  ; load the normal speed
  test      al, al                                              ; test result
  jz        .Change_Speed_Wish                                  ; branch if it is not pressed
  movss     xmm4, [Player_Walk]                                 ; load the slow speed
.Change_Speed_Wish:
  cmp       dword [Health_Dead], 0                              ; test if the player lives
  je        .Change_Speed_Lives                                 ; branch if so
  xorps     xmm4, xmm4                                          ; a dead player does not walk
.Change_Speed_Lives:
  movss     xmm0, [rsp+.side]                                   ; load the wish to the side
  movss     xmm1, [rsp+.front]                                  ; load the wish to the front
  movss     xmm2, xmm0                                          ; copy it
  mulss     xmm2, xmm1                                          ; multiply both
  xorps     xmm3, xmm3                                          ; load zero
  ucomiss   xmm2, xmm3                                          ; compare with zero
  je        .Change_Speed_Turn                                  ; branch if only one direction is wanted
  mulss     xmm4, [Player_Diagonal]                             ; not faster in both directions
.Change_Speed_Turn:
  mulss     xmm0, xmm4                                          ; make a speed of the wish
  mulss     xmm1, xmm4                                          ; make a speed of the wish
  movss     xmm2, [Player_Right]                                ; load X of right, the sine
  movss     xmm3, [Player_Right+4]                              ; load Y of right, minus cosine
  movss     xmm4, xmm0                                          ; copy the speed to the side
  mulss     xmm4, xmm2                                          ; calculate its X
  mulss     xmm0, xmm3                                          ; calculate its Y
  mulss     xmm3, xmm1                                          ; calculate minus X of the speed to the front
  mulss     xmm2, xmm1                                          ; calculate Y of the speed to the front
  subss     xmm4, xmm3                                          ; calculate X of the wanted speed
  addss     xmm0, xmm2                                          ; calculate Y of the wanted speed
.Change_Speed_Soft:
  movss     xmm5, [Player_Time]                                 ; load the time
  mulss     xmm5, [Player_Grip]                                 ; multiply by the grip of the shoes
  minss     xmm5, [Player_One]                                  ; not more than the whole way
  subss     xmm4, [Player_Speed]                                ; calculate the difference along X
  subss     xmm0, [Player_Speed+4]                              ; calculate the difference along Y
  mulss     xmm4, xmm5                                          ; take a part of it
  mulss     xmm0, xmm5                                          ; take a part of it
  addss     xmm4, [Player_Speed]                                ; add the old speed
  addss     xmm0, [Player_Speed+4]                              ; add the old speed
  movss     [Player_Speed], xmm4                                ; store speed along X
  movss     [Player_Speed+4], xmm0                              ; store speed along Y
.Change_Speed_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Lets the player fall and climb.
;
; @details The feet climb a step at once, but the eyes follow softly.
;
; @param   None
; @retval  None
;
Move_Height:
.Move_Height_Start:
  movss     xmm0, [Player_Body+Body.z]                          ; load height of the feet
  movss     xmm1, [Player_Body+Body.ground]                     ; load the ground
  movss     xmm2, [Player_Fall]                                 ; load speed upward
  movss     xmm3, [Player_Gravity]                              ; load gravity
  mulss     xmm3, [Player_Time]                                 ; multiply by the time
  subss     xmm2, xmm3                                          ; fall faster
  movss     xmm4, xmm2                                          ; copy the speed
  mulss     xmm4, [Player_Time]                                 ; multiply by the time
  addss     xmm0, xmm4                                          ; move the feet
  comiss    xmm0, xmm1                                          ; compare with the ground
  ja        .Move_Height_Store                                  ; branch if they are in the air
  movss     xmm0, xmm1                                          ; stand on the ground
  xorps     xmm2, xmm2                                          ; stop to fall
.Move_Height_Store:
  movss     [Player_Body+Body.z], xmm0                          ; store height of the feet
  movss     [Player_Fall], xmm2                                 ; store speed upward
.Move_Height_Eyes:
  movss     xmm1, [Player_Eye]                                  ; load height of the eyes
  cmp       dword [Health_Dead], 0                              ; test if the player lives
  je        .Move_Height_Look                                   ; branch if so
  movss     xmm1, [Player_Low_Eye]                              ; the eyes are near the ground
.Move_Height_Look:
  addss     xmm0, xmm1                                          ; calculate height of the eyes
  movss     xmm1, [Player_Look]                                 ; load height of the eyes
  subss     xmm0, xmm1                                          ; calculate the difference
  movss     xmm2, [Player_Time]                                 ; load the time
  mulss     xmm2, [Player_Follow]                               ; multiply by the speed of the eyes
  minss     xmm2, [Player_One]                                  ; not more than the whole way
  mulss     xmm0, xmm2                                          ; take a part of it
  addss     xmm0, xmm1                                          ; move the eyes
  movss     [Player_Look], xmm0                                 ; store height of the eyes
  ret                                                           ; return to caller

;
; @brief   Moves the player for one frame.
;
; @details A frame never counts more than a twentieth of a second.
;
; @param   None
; @retval  None
;
global PlayerUpdate
PlayerUpdate:
.PlayerUpdate_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.PlayerUpdate_Move:
  call      GetFrameTime                                        ; get the time of the last frame
  minss     xmm0, [Player_Longest]                              ; limit it
  movss     [Player_Time], xmm0                                 ; store the time
  call      Turn_View                                           ; turn the view
  call      PlayerAim                                           ; calculate the axes
  call      Change_Speed                                        ; change the speed
  movss     xmm1, [Player_Speed]                                ; load speed along X
  mulss     xmm1, [Player_Time]                                 ; multiply by the time
  movss     xmm2, [Player_Speed+4]                              ; load speed along Y
  mulss     xmm2, [Player_Time]                                 ; multiply by the time
  lea       rcx, [Player_Body]                                  ; load the body
  call      BodyMove                                            ; move through the map
  lea       rcx, [Player_Body]                                  ; load the body
  call      EnemiesPush                                         ; enemies stop the player too
  call      Move_Height                                         ; fall or climb
  call      PlayerAim                                           ; move the eye to the new place
.PlayerUpdate_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Player_Degree:
  dd        0.01745329252                                       ; one degree
Player_High:
  dd        100000.0                                            ; height above all floors
Player_Eye:
  dd        41.0                                                ; height of the eyes above the feet
Player_Low_Eye:
  dd        8.0                                                 ; height of the eyes after death
Player_Wide:
  dd        16.0                                                ; half of the width of the body
Player_Tall:
  dd        56.0                                                ; height of the body
Player_Mouse:
  dd        0.0022                                              ; turn for one step of the mouse
Player_Arrow:
  dd        2.6                                                 ; turn per second with the arrow keys
Player_Most_Tilt:
  dd        1.55                                                ; almost straight up
Player_Least_Tilt:
  dd        -1.55                                               ; almost straight down
Player_Run:
  dd        420.0                                               ; normal speed in units per second
Player_Walk:
  dd        200.0                                               ; slow speed in units per second
Player_Diagonal:
  dd        0.70710678                                          ; part of the speed in two directions
Player_Grip:
  dd        11.0                                                ; how fast the speed changes
Player_Gravity:
  dd        1100.0                                              ; speed that a second of falling adds
Player_Follow:
  dd        16.0                                                ; how fast the eyes follow the feet
Player_Longest:
  dd        0.05                                                ; longest time of a frame
Player_One:
  dd        1.0                                                 ; one

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Player_Frames                                            ; accessible to other modules
global Player_Body
global Player_Speed
global Player_Time
global Player_Turn                                              ; accessible to other modules
global Player_View
  alignb    8                                                   ; two floats are copied at once
Player_Body:
  resb      Body_size                                           ; place of the player
Player_Speed:
  resd      2                                                   ; speed along X and Y
Player_View:
  resd      3                                                   ; place of the eye, the axes follow
Player_Right:
  resd      3                                                   ; axis to the right
Player_Up:
  resd      3                                                   ; axis upward
Player_Forward:
  resd      3                                                   ; axis forward
Player_Turn:
  resd      1                                                   ; angle, 0 is east
Player_Tilt:
  resd      1                                                   ; tilt, up is positive
Player_Look:
  resd      1                                                   ; height of the eyes
Player_Fall:
  resd      1                                                   ; speed upward
Player_Time:
  resd      1                                                   ; time of the frame in seconds
Player_Frames:
  resd      1                                                   ; number of frames so far
