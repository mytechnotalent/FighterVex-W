;
; FILE: booth.asm
;
; DESCRIPTION:
; FighterVex Booth Mode. Named after Kathleen Booth, who wrote the first assembly
; language. Holding shift and typing a secret number switches it: nothing hurts, and
; ammunition never ends. The digits also pick weapons, so shift keeps the two apart.
; The number is hidden in the exe and the switch does nothing while a debugger watches.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 31, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"
%include "raylib.inc"

extern cosf
extern DrawCircleV
extern DrawRing
extern DrawTexturePro
extern expf
extern Fade
extern GenTextureMipmaps
extern GetKeyPressed
extern IsKeyDown
extern LoadImageFromMemory
extern LoadTextureFromImage
extern PlatformDebugger
extern Player_Time
extern SetTextureFilter
extern sinf
extern SoundFind
extern SoundPlay
extern UnloadImage
extern View_Height
extern View_Width

CODE_LETTERS                  equ 7                             ; digits of the secret number
CODE_KEY                      equ 0x5A                          ; byte that hides the number in the exe
FIRST_DIGIT                   equ '0'                           ; first key that is a digit
LAST_DIGIT                    equ '9'                           ; last key that is a digit
RING_CORNERS                  equ 96                            ; corners of a ring
GLOW_RINGS                    equ 4                             ; weak rings around the icon
PIECES                        equ 4                             ; pieces of the broken icon
PICTURE_WIDTH                 equ 4                             ; place of the width in a texture of raylib
PICTURE_HEIGHT                equ 8                             ; place of the height in a texture of raylib
PANEL_COLOR                   equ 0xC8140F0C                    ; dark blue, a little clear
GLOW_COLOR                    equ 0xFFFFD28C                    ; cold blue
SMOOTH                        equ 2                             ; smooth texture with smaller sizes

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Loads the white A and both sounds.
;
; @details The picture is inside of the exe.
;
; @param   None
; @retval  None
;
global BoothLoad
BoothLoad:
.image                        equ 32                            ; place of the image
.copy                         equ 56                            ; place of the copy of the image
.BoothLoad_Push_Registers:
  sub       rsp, 88                                             ; reserve space on the stack
.BoothLoad_Picture:
  lea       rcx, [rsp+.image]                                   ; load address of the result
  lea       rdx, [Booth_Type]                                   ; load extension of the file
  lea       r8, [Booth_File]                                    ; load address of the file
  mov       r9d, Booth_File_End-Booth_File                      ; load size of the file
  call      LoadImageFromMemory                                 ; decode the file
  movups    xmm0, [rsp+.image]                                  ; load the first part of the image
  movups    [rsp+.copy], xmm0                                   ; store the first part
  mov       rax, [rsp+.image+16]                                ; load the rest
  mov       [rsp+.copy+16], rax                                 ; store the rest
  lea       rcx, [Booth_Picture]                                ; load address of the result
  lea       rdx, [rsp+.copy]                                    ; load the copy
  call      LoadTextureFromImage                                ; send it to the graphics card
  lea       rcx, [Booth_Picture]                                ; load the picture
  call      GenTextureMipmaps                                   ; make smaller sizes
  lea       rcx, [Booth_Picture]                                ; load the picture
  mov       edx, SMOOTH                                         ; load the filter
  call      SetTextureFilter                                    ; make it smooth
  lea       rcx, [rsp+.image]                                   ; load the image
  call      UnloadImage                                         ; release it
.BoothLoad_Sounds:
  mov       rcx, "BOOTHON"                                      ; load name of the first sound
  call      SoundFind                                           ; load it
  mov       rcx, "BOOTHOFF"                                     ; load name of the second sound
  call      SoundFind                                           ; load it
.BoothLoad_Pop_Registers:
  add       rsp, 88                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Switches the mode.
;
; @details The icon shows a moment later, together with the hit in the sound.
;          A watching debugger makes it do nothing, so the mode stays hidden.
;
; @param   None
; @retval  None
;
Switch_Mode:
.Switch_Mode_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Switch_Mode_Guard:
  call      PlatformDebugger                                    ; look for a debugger
  test      eax, eax                                            ; test the result
  jnz       .Switch_Mode_Pop_Registers                          ; branch if someone watches, do nothing
.Switch_Mode_Start:
  mov       dword [Booth_Typed], 0                              ; forget the digits
  mov       dword [Booth_Age], 0                                ; it was switched just now
  mov       dword [Booth_Shown], 1                              ; it was used at least once
  xor       dword [Booth_On], 1                                 ; switch it
  mov       rcx, "BOOTHOFF"                                     ; load sound of the end
  mov       rax, "BOOTHON"                                      ; load sound of the start
  cmovnz    rcx, rax                                            ; use it if the mode is on now
  call      SoundPlay                                           ; play it
.Switch_Mode_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tells if a shift key is held.
;
; @details Either the left or the right shift counts.
;
; @param   None
; @retval  eax  1 if a shift key is down, else 0
;
Shift_Held:
.Shift_Held_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Shift_Held_Left:
  mov       ecx, KEY_LEFT_SHIFT                                 ; load the left shift
  call      IsKeyDown                                           ; ask if it is down
  test      eax, eax                                            ; test it
  jnz       .Shift_Held_Pop_Registers                           ; branch if it is down
.Shift_Held_Right:
  mov       ecx, KEY_RIGHT_SHIFT                                ; load the right shift
  call      IsKeyDown                                           ; ask if it is down
.Shift_Held_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Listens for the secret number.
;
; @details A shift key must be held, so the digits do not pick weapons by mistake.
;          A wrong digit or a long pause starts the number again. The digits are
;          compared to the hidden number one byte at a time, never as a whole.
;
; @param   None
; @retval  None
;
global BoothUpdate
BoothUpdate:
.BoothUpdate_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
.BoothUpdate_Time:
  movss     xmm0, [Player_Time]                                 ; load the time
  movss     xmm1, [Booth_Age]                                   ; load the age of the mode
  addss     xmm1, xmm0                                          ; add the time
  movss     [Booth_Age], xmm1                                   ; store the age
  addss     xmm0, [Booth_Pause]                                 ; add the time since the last letter
  movss     [Booth_Pause], xmm0                                 ; store it
  comiss    xmm0, [Booth_Longest]                               ; compare with the longest pause
  jb        .BoothUpdate_Next                                   ; branch if it is short
  mov       dword [Booth_Typed], 0                              ; start the word again
.BoothUpdate_Next:
  call      GetKeyPressed                                       ; get the next key
  test      eax, eax                                            ; test for a key
  jz        .BoothUpdate_Pop_Registers                          ; branch if there are no more
  cmp       eax, FIRST_DIGIT                                    ; compare with the first digit
  jb        .BoothUpdate_Next                                   ; branch if it is no digit
  cmp       eax, LAST_DIGIT                                     ; compare with the last digit
  ja        .BoothUpdate_Next                                   ; branch if it is no digit
  mov       ebx, eax                                            ; keep the digit over the call
  call      Shift_Held                                          ; a shift key must be held
  test      eax, eax                                            ; test the result
  jz        .BoothUpdate_Next                                   ; branch if not, it is only a weapon key
  mov       eax, ebx                                            ; load the digit again
  mov       dword [Booth_Pause], 0                              ; a digit was typed just now
  lea       rdx, [Booth_Code]                                   ; load the hidden number
  mov       ecx, [Booth_Typed]                                  ; load number of right digits
  movzx     r8d, byte [rdx+rcx]                                 ; load the next hidden digit
  xor       r8d, CODE_KEY                                       ; uncover it for a moment
  cmp       al, r8b                                             ; compare with the next digit
  je        .BoothUpdate_Right                                  ; branch if it is right
  xor       ecx, ecx                                            ; start the number again
  movzx     r8d, byte [rdx]                                     ; load the first hidden digit
  xor       r8d, CODE_KEY                                       ; uncover it for a moment
  cmp       al, r8b                                             ; compare with the first digit
  jne       .BoothUpdate_Store                                  ; branch if it is another one
.BoothUpdate_Right:
  inc       ecx                                                 ; count the digit
.BoothUpdate_Store:
  mov       [Booth_Typed], ecx                                  ; store number of right digits
  cmp       ecx, CODE_LETTERS                                   ; compare with the whole number
  jb        .BoothUpdate_Next                                   ; branch if digits are missing
  call      Switch_Mode                                         ; switch the mode
  jmp       .BoothUpdate_Next                                   ; repeat for the next key
.BoothUpdate_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws a full ring.
;
; @details All sizes grow with the screen.
;
; @param   rcx  middle, two floats in pixels
; @param   xmm1 inner radius for a screen of 720 rows
; @param   xmm2 outer radius for a screen of 720 rows
; @param   r9d  color
; @retval  None
;
Draw_Ring:
.end                          equ 32                            ; place of argument 5
.corners                      equ 40                            ; place of argument 6
.color                        equ 48                            ; place of argument 7
.Draw_Ring_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
.Draw_Ring_Draw:
  mulss     xmm1, [Booth_Scale]                                 ; fit the inner radius to the screen
  mulss     xmm2, [Booth_Scale]                                 ; fit the outer radius to the screen
  xorps     xmm3, xmm3                                          ; start at angle 0
  mov       eax, [Booth_Turn]                                   ; load a whole turn
  mov       [rsp+.end], eax                                     ; store it as argument 5
  mov       dword [rsp+.corners], RING_CORNERS                  ; store number of corners as argument 6
  mov       [rsp+.color], r9d                                   ; store the color as argument 7
  call      DrawRing                                            ; draw the ring
.Draw_Ring_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws the ring of light that spreads over the screen.
;
; @details It gets larger, wider and weaker.
;
; @param   xmm0 seconds since the hit
; @retval  None
;
Draw_Wave:
.part                         equ 32                            ; place of the part of the way
.middle                       equ 40                            ; place of the middle of the screen
.Draw_Wave_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
.Draw_Wave_Part:
  divss     xmm0, [Booth_Wave_Time]                             ; make a part of the way
  movss     [rsp+.part], xmm0                                   ; keep it
  comiss    xmm0, [Booth_One]                                   ; compare with the end
  ja        .Draw_Wave_Pop_Registers                            ; branch if it is over
  mov       ecx, WHITE                                          ; load the color
  movss     xmm1, [Booth_One]                                   ; load the start
  subss     xmm1, xmm0                                          ; it gets weaker
  mulss     xmm1, [Booth_Wave_Light]                            ; multiply by the first light
  call      Fade                                                ; make the color clear
  mov       r9d, eax                                            ; load the color
  cvtsi2ss  xmm0, dword [View_Width]                            ; load width of the screen
  mulss     xmm0, [Booth_Half]                                  ; calculate the middle
  movss     [rsp+.middle], xmm0                                 ; store it
  cvtsi2ss  xmm0, dword [View_Height]                           ; load height of the screen
  mulss     xmm0, [Booth_Half]                                  ; calculate the middle
  movss     [rsp+.middle+4], xmm0                               ; store it
  mov       rcx, [rsp+.middle]                                  ; load the middle
  movss     xmm1, [rsp+.part]                                   ; load part of the way
  movss     xmm2, xmm1                                          ; copy it
  mulss     xmm1, [Booth_Wave_Reach]                            ; calculate the inner radius
  mulss     xmm2, [Booth_Wave_Grow]                             ; calculate how much wider it is
  addss     xmm2, [Booth_Wave_Width]                            ; add the first width
  addss     xmm2, xmm1                                          ; calculate the outer radius
  call      Draw_Ring                                           ; draw the ring
.Draw_Wave_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws a part of the white A.
;
; @details Booth_Source and Booth_Target say which part and where.
;
; @param   xmm0 turn in degrees
; @param   ecx  color
; @retval  None
;
Draw_Part:
.turn                         equ 32                            ; place of argument 5
.color                        equ 40                            ; place of argument 6
.middle                       equ 48                            ; place of the middle of the part
.Draw_Part_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
.Draw_Part_Draw:
  movss     [rsp+.turn], xmm0                                   ; store the turn as argument 5
  mov       [rsp+.color], ecx                                   ; store the color as argument 6
  movss     xmm0, [Booth_Target+8]                              ; load the size
  mulss     xmm0, [Booth_Half]                                  ; calculate its middle
  movss     [rsp+.middle], xmm0                                 ; store it for X
  movss     [rsp+.middle+4], xmm0                               ; store it for Y
  lea       rcx, [Booth_Picture]                                ; load the picture
  lea       rdx, [Booth_Source]                                 ; load the part of it
  lea       r8, [Booth_Target]                                  ; load the place on the screen
  mov       r9, [rsp+.middle]                                   ; turn around the middle
  call      DrawTexturePro                                      ; draw it
.Draw_Part_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws the white A in its ring.
;
; @details The icon grows past its size, then swings back. After that, its
;          light goes up and down.
;
; @param   None
; @retval  None
;
Draw_Icon:
.radius                       equ 32                            ; place of the radius
.light                        equ 36                            ; place of the light
.Draw_Icon_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space on the stack
.Draw_Icon_Radius:
  movss     xmm0, [Booth_Age]                                   ; load the age
  mulss     xmm0, [Booth_Calm]                                  ; multiply by how fast it comes to rest
  call      expf                                                ; calculate size of the swing
  movss     [rsp+.radius], xmm0                                 ; keep it
  movss     xmm0, [Booth_Age]                                   ; load the age
  mulss     xmm0, [Booth_Swing]                                 ; multiply by the speed of the swing
  call      cosf                                                ; calculate the swing
  mulss     xmm0, [rsp+.radius]                                 ; multiply by its size
  movss     xmm1, [Booth_One]                                   ; load the full size
  subss     xmm1, xmm0                                          ; subtract the swing
  mulss     xmm1, [Booth_Radius]                                ; multiply by the radius
  movss     [rsp+.radius], xmm1                                 ; store the radius
.Draw_Icon_Light:
  movss     xmm0, [Booth_Age]                                   ; load the age
  mulss     xmm0, [Booth_Pulse]                                 ; multiply by speed of the pulse
  call      sinf                                                ; calculate the pulse
  mulss     xmm0, [Booth_Pulse_Light]                           ; multiply by its light
  addss     xmm0, [Booth_Glow_Light]                            ; add the usual light
  movss     [rsp+.light], xmm0                                  ; store the light
.Draw_Icon_Panel:
  mov       rcx, [Booth_Middle]                                 ; load the middle
  movss     xmm1, [rsp+.radius]                                 ; load the radius
  mulss     xmm1, [Booth_Scale]                                 ; fit it to the screen
  mov       r8d, PANEL_COLOR                                    ; load the color
  call      DrawCircleV                                         ; draw the panel
  mov       ebx, GLOW_RINGS                                     ; start with the largest ring
.Draw_Icon_Glow:
  mov       ecx, GLOW_COLOR                                     ; load the color
  movss     xmm1, [rsp+.light]                                  ; load the light
  call      Fade                                                ; make it clear
  mov       r9d, eax                                            ; load the color
  mov       rcx, [Booth_Middle]                                 ; load the middle
  movss     xmm1, [rsp+.radius]                                 ; load the inner radius
  cvtsi2ss  xmm2, ebx                                           ; load number of the ring
  mulss     xmm2, [Booth_Glow_Step]                             ; calculate how much larger it is
  addss     xmm2, xmm1                                          ; calculate the outer radius
  call      Draw_Ring                                           ; draw the ring
  dec       ebx                                                 ; go to the smaller ring
  jnz       .Draw_Icon_Glow                                     ; branch until all are drawn
.Draw_Icon_Ring:
  mov       rcx, [Booth_Middle]                                 ; load the middle
  movss     xmm2, [rsp+.radius]                                 ; load the outer radius
  movss     xmm1, xmm2                                          ; copy it
  subss     xmm1, [Booth_Ring_Width]                            ; calculate the inner radius
  mov       r9d, WHITE                                          ; load the color
  call      Draw_Ring                                           ; draw the ring
.Draw_Icon_Letter:
  xorps     xmm0, xmm0                                          ; load zero
  movups    [Booth_Source], xmm0                                ; start in the upper left corner
  cvtsi2ss  xmm0, dword [Booth_Picture+PICTURE_WIDTH]           ; load width of the picture
  movss     [Booth_Source+8], xmm0                              ; use all of it
  cvtsi2ss  xmm0, dword [Booth_Picture+PICTURE_HEIGHT]          ; load height of the picture
  movss     [Booth_Source+12], xmm0                             ; use all of it
  mov       rax, [Booth_Middle]                                 ; load the middle
  mov       [Booth_Target], rax                                 ; store the place
  movss     xmm0, [rsp+.radius]                                 ; load the radius
  mulss     xmm0, [Booth_Letter]                                ; calculate size of the letter
  mulss     xmm0, [Booth_Scale]                                 ; fit it to the screen
  movss     [Booth_Target+8], xmm0                              ; store the width
  movss     [Booth_Target+12], xmm0                             ; store the height
  xorps     xmm0, xmm0                                          ; do not turn it
  mov       ecx, WHITE                                          ; load the color
  call      Draw_Part                                           ; draw the letter
.Draw_Icon_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws one piece of the broken icon.
;
; @details The pieces move apart, fall, turn and fade.
;
; @param   ecx  number of the piece, from 0 to 3
; @retval  None
;
Draw_Piece:
.side                         equ 32                            ; place of the side, -0.5 is left
.row                          equ 36                            ; place of the row, -0.5 is top
.Draw_Piece_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
.Draw_Piece_Source:
  mov       eax, ecx                                            ; copy the number
  and       eax, 1                                              ; calculate the column
  shr       ecx, 1                                              ; calculate the row
  cvtsi2ss  xmm2, eax                                           ; make a float of the column
  cvtsi2ss  xmm3, ecx                                           ; make a float of the row
  cvtsi2ss  xmm0, dword [Booth_Picture+PICTURE_WIDTH]           ; load width of the picture
  mulss     xmm0, [Booth_Half]                                  ; take half of it
  movss     [Booth_Source+8], xmm0                              ; store width of the piece
  mulss     xmm0, xmm2                                          ; calculate the left edge
  movss     [Booth_Source], xmm0                                ; store it
  cvtsi2ss  xmm0, dword [Booth_Picture+PICTURE_HEIGHT]          ; load height of the picture
  mulss     xmm0, [Booth_Half]                                  ; take half of it
  movss     [Booth_Source+12], xmm0                             ; store height of the piece
  mulss     xmm0, xmm3                                          ; calculate the top edge
  movss     [Booth_Source+4], xmm0                              ; store it
  subss     xmm2, [Booth_Half]                                  ; count from the middle
  subss     xmm3, [Booth_Half]                                  ; count from the middle
  movss     [rsp+.side], xmm2                                   ; keep the side
  movss     [rsp+.row], xmm3                                    ; keep the row
.Draw_Piece_Target:
  movss     xmm4, [Booth_Age]                                   ; load the age
  movss     xmm0, xmm4                                          ; copy it
  mulss     xmm0, [Booth_Apart]                                 ; calculate how far they moved
  addss     xmm0, [Booth_Piece]                                 ; add size of a piece
  mulss     xmm2, xmm0                                          ; calculate the way to the side
  mulss     xmm3, xmm0                                          ; calculate the way up or down
  mulss     xmm4, xmm4                                          ; square the age
  mulss     xmm4, [Booth_Fall]                                  ; calculate how far they fell
  addss     xmm3, xmm4                                          ; add the fall
  mulss     xmm2, [Booth_Scale]                                 ; fit it to the screen
  mulss     xmm3, [Booth_Scale]                                 ; fit it to the screen
  addss     xmm2, [Booth_Middle]                                ; add the middle
  addss     xmm3, [Booth_Middle+4]                              ; add the middle
  movss     [Booth_Target], xmm2                                ; store X
  movss     [Booth_Target+4], xmm3                              ; store Y
  movss     xmm0, [Booth_Piece]                                 ; load size of a piece
  mulss     xmm0, [Booth_Scale]                                 ; fit it to the screen
  movss     [Booth_Target+8], xmm0                              ; store the width
  movss     [Booth_Target+12], xmm0                             ; store the height
.Draw_Piece_Draw:
  mov       ecx, WHITE                                          ; load the color
  movss     xmm1, [Booth_One]                                   ; load the start
  subss     xmm1, [Booth_Age]                                   ; it gets weaker
  call      Fade                                                ; make it clear
  mov       ecx, eax                                            ; load the color
  movss     xmm0, [rsp+.side]                                   ; load the side
  mulss     xmm0, [Booth_Age]                                   ; multiply by the age
  mulss     xmm0, [Booth_Spin]                                  ; calculate the turn
  call      Draw_Part                                           ; draw the piece
.Draw_Piece_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws the Booth mode over the display.
;
; @details Nothing shows until the secret word was typed once.
;
; @param   None
; @retval  None
;
global BoothDraw
BoothDraw:
.BoothDraw_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  cmp       dword [Booth_Shown], 0                              ; test if it was used
  je        .BoothDraw_Pop_Registers                            ; branch if it was not
.BoothDraw_Place:
  cvtsi2ss  xmm0, dword [View_Height]                           ; load height of the screen
  divss     xmm0, [Booth_Rows]                                  ; calculate the scale
  movss     [Booth_Scale], xmm0                                 ; store it
  mulss     xmm0, [Booth_Edge]                                  ; calculate distance from the edges
  movss     [Booth_Middle+4], xmm0                              ; store Y of the icon
  cvtsi2ss  xmm1, dword [View_Width]                            ; load width of the screen
  subss     xmm1, xmm0                                          ; calculate X of the icon
  movss     [Booth_Middle], xmm1                                ; store it
  cmp       dword [Booth_On], 0                                 ; test the mode
  je        .BoothDraw_Off                                      ; branch if it is off
.BoothDraw_Icon:
  movss     xmm0, [Booth_Age]                                   ; load the age
  subss     xmm0, [Booth_Hit]                                   ; subtract the time of the hit
  xorps     xmm1, xmm1                                          ; load zero
  comiss    xmm0, xmm1                                          ; compare with the hit
  jb        .BoothDraw_Pop_Registers                            ; branch if it comes later
  mov       ebx, [Booth_Age]                                    ; keep the age
  movss     [Booth_Age], xmm0                                   ; count from the hit
  call      Draw_Wave                                           ; draw the ring of light
  call      Draw_Icon                                           ; draw the icon
  mov       [Booth_Age], ebx                                    ; count from the word again
  jmp       .BoothDraw_Pop_Registers                            ; branch to the end
.BoothDraw_Off:
  movss     xmm0, [Booth_Age]                                   ; load the age
  comiss    xmm0, [Booth_One]                                   ; compare with one second
  jae       .BoothDraw_Pop_Registers                            ; branch if the pieces are gone
  mov       ebx, PIECES                                         ; load number of pieces
.BoothDraw_Piece:
  lea       ecx, [rbx-1]                                        ; load number of the piece
  call      Draw_Piece                                          ; draw it
  dec       ebx                                                 ; count down
  jnz       .BoothDraw_Piece                                    ; branch until all are drawn
.BoothDraw_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Booth_Code:
  db        0x62, 0x6C, 0x6D, 0x6F, 0x69, 0x6A, 0x63            ; secret number hidden with CODE_KEY
Booth_Type:
  db        ".png", 0                                           ; extension of the picture
Booth_File:
  incbin    "assets/badge.png"                                  ; letters FV
Booth_File_End:
  db        0                                                   ; end of the picture
  align     4                                                   ; floats need multiples of 4
Booth_Longest:
  dd        2.0                                                 ; longest pause between two letters
Booth_Hit:
  dd        0.7                                                 ; time from the word to the hit in the sound
Booth_One:
  dd        1.0                                                 ; one
Booth_Half:
  dd        0.5                                                 ; one half
Booth_Turn:
  dd        360.0                                               ; a whole turn
Booth_Rows:
  dd        720.0                                               ; rows of the screen that all sizes are made for
Booth_Edge:
  dd        62.0                                                ; distance of the icon from the edges
Booth_Radius:
  dd        40.0                                                ; radius of the icon
Booth_Letter:
  dd        1.36                                                ; size of the letter for a radius of 1
Booth_Ring_Width:
  dd        2.5                                                 ; width of the white ring
Booth_Glow_Step:
  dd        3.0                                                 ; width of a weak ring
Booth_Glow_Light:
  dd        0.16                                                ; usual light of the weak rings
Booth_Pulse_Light:
  dd        0.06                                                ; how much this light changes
Booth_Pulse:
  dd        2.4                                                 ; how fast this light changes
Booth_Calm:
  dd        -9.0                                                ; how fast the icon comes to rest
Booth_Swing:
  dd        16.0                                                ; how fast the icon swings
Booth_Wave_Time:
  dd        0.7                                                 ; time of the ring of light
Booth_Wave_Light:
  dd        0.55                                                ; its light at the start
Booth_Wave_Reach:
  dd        960.0                                               ; its radius at the end
Booth_Wave_Grow:
  dd        60.0                                                ; how much wider it gets
Booth_Wave_Width:
  dd        8.0                                                 ; its width at the start
Booth_Piece:
  dd        27.2                                                ; size of a piece
Booth_Apart:
  dd        60.0                                                ; how fast the pieces move apart
Booth_Fall:
  dd        120.0                                               ; how fast they fall
Booth_Spin:
  dd        160.0                                               ; how fast they turn

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Booth_On
  alignb    16                                                  ; places are stored 16 bytes at once
Booth_Source:
  resd      4                                                   ; part of the picture
Booth_Target:
  resd      4                                                   ; place on the screen
Booth_Middle:
  resd      2                                                   ; middle of the icon
Booth_Picture:
  resd      5                                                   ; the white A as a texture of raylib
Booth_Scale:
  resd      1                                                   ; pixels for one row of 720
Booth_Typed:
  resd      1                                                   ; right letters so far
Booth_Pause:
  resd      1                                                   ; seconds since the last letter
Booth_Age:
  resd      1                                                   ; seconds since the last switch
Booth_Shown:
  resd      1                                                   ; 1 if it was used at least once
Booth_On:
  resd      1                                                   ; 1 if nothing can hurt
