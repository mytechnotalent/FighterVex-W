;
; FILE: body.asm
;
; DESCRIPTION:
; FighterVex Bodies. Moves somebody through the map as a circle that slides along
; walls and climbs small steps. The way is cut into pieces that are shorter
; than the circle, so nobody passes through a wall at high speed.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern GridCell
extern MapFindSector
extern MapLineEnds
extern MapSideSector

PUSHES                        equ 4                             ; rounds of pushing, corners need several

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Tests if a line stops a body.
;
; @details A line is open if both sides leave room for the body and the step is
;          not more than one step above the feet. Enemies also stop at a deep
;          edge and at lines that Ultimate Doom Builder closes for them.
;
; @param   rcx  the line
; @param   rdx  the body
; @retval  eax  1 if the line stops the body, else 0
;
Line_Stops:
.Line_Stops_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the line
  mov       rsi, rdx                                            ; keep the body
.Line_Stops_Solid:
  test      dword [rbx+MapLine.flags], LINE_BLOCKS              ; test if it blocks everybody
  jnz       .Line_Stops_Yes                                     ; branch if it does
  cmp       dword [rsi+Body.kind], BODY_PLAYER                  ; test for a player
  je        .Line_Stops_Sides                                   ; branch if it is one
  test      dword [rbx+MapLine.flags], LINE_BLOCKS_ENEMIES      ; test if it blocks enemies
  jnz       .Line_Stops_Yes                                     ; branch if it does
.Line_Stops_Sides:
  mov       ecx, [rbx+MapLine.back]                             ; load the back side
  call      MapSideSector                                       ; get its sector
  test      rax, rax                                            ; test the sector
  jz        .Line_Stops_Yes                                     ; branch if there is only a wall
  mov       rdx, rax                                            ; keep the back sector
  mov       ecx, [rbx+MapLine.front]                            ; load the front side
  call      MapSideSector                                       ; get its sector
  test      rax, rax                                            ; test the sector
  jz        .Line_Stops_Yes                                     ; branch if there is none
.Line_Stops_Opening:
  movss     xmm1, [rsi+Body.z]                                  ; load height of the feet
  movss     xmm2, [rax+MapSector.floor]                         ; load the front floor
  maxss     xmm2, [rdx+MapSector.floor]                         ; take the higher floor
  movss     xmm3, [rax+MapSector.ceiling]                       ; load the front ceiling
  minss     xmm3, [rdx+MapSector.ceiling]                       ; take the lower ceiling
  movss     xmm4, xmm3                                          ; copy the ceiling
  subss     xmm4, xmm2                                          ; calculate the opening
  comiss    xmm4, [rsi+Body.height]                             ; compare with the body
  jb        .Line_Stops_Yes                                     ; branch if it is too low
  subss     xmm3, xmm1                                          ; calculate room above the feet
  comiss    xmm3, [rsi+Body.height]                             ; compare with the body
  jb        .Line_Stops_Yes                                     ; branch if the head hits the ceiling
  subss     xmm2, xmm1                                          ; calculate the step
  comiss    xmm2, [Body_Step]                                   ; compare with the highest step
  ja        .Line_Stops_Yes                                     ; branch if it is too high
  cmp       dword [rsi+Body.kind], BODY_WALKS                   ; test for an enemy on the ground
  jne       .Line_Stops_No                                      ; branch if deep edges do not matter
  movss     xmm1, [rax+MapSector.floor]                         ; load the front floor
  subss     xmm1, [rdx+MapSector.floor]                         ; compare with the back floor
  xorps     xmm2, xmm2                                          ; load 0
  subss     xmm2, xmm1                                          ; load the same way with the other sign
  maxss     xmm1, xmm2                                          ; use the positive one
  comiss    xmm1, [Body_Step]                                   ; compare with the highest step
  ja        .Line_Stops_Yes                                     ; branch if it is too deep
.Line_Stops_No:
  xor       eax, eax                                            ; load result, the way is free
  jmp       .Line_Stops_Pop_Registers                           ; branch to the end
.Line_Stops_Yes:
  mov       eax, 1                                              ; load result, the line stops the body
.Line_Stops_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Measures the way from a line to a body.
;
; @details Takes the nearest point between both ends of the line.
;
; @param   rcx  line
; @param   rdx  body
; @retval  xmm0 way along X
; @retval  xmm1 way along Y
; @retval  xmm2 square of the distance
;
global BodyLine
BodyLine:
.BodyLine_Start:
  sub       rsp, 40                                             ; reserve shadow space
  call      MapLineEnds                                         ; get both ends
  add       rsp, 40                                             ; release the stack
  subss     xmm2, xmm0                                          ; calculate length along X
  subss     xmm3, xmm1                                          ; calculate length along Y
  movss     xmm4, [rdx+Body.x]                                  ; load X of the body
  subss     xmm4, xmm0                                          ; calculate way from the start along X
  movss     xmm5, [rdx+Body.y]                                  ; load Y of the body
  subss     xmm5, xmm1                                          ; calculate way from the start along Y
  movss     xmm0, xmm4                                          ; copy the way along X
  mulss     xmm0, xmm2                                          ; multiply by the length along X
  movss     xmm1, xmm5                                          ; copy the way along Y
  mulss     xmm1, xmm3                                          ; multiply by the length along Y
  addss     xmm0, xmm1                                          ; calculate how far the body is on the line
.BodyLine_Part:
  movss     [rsp+8], xmm2                                       ; keep the length along X in the shadow space
  movss     xmm1, xmm3                                          ; copy the length along Y
  mulss     xmm1, xmm3                                          ; square it
  mulss     xmm2, xmm2                                          ; square the length along X
  addss     xmm1, xmm2                                          ; calculate the square of the length
  maxss     xmm1, [Body_Tiny]                                   ; never divide by zero
  divss     xmm0, xmm1                                          ; make a part from 0 to 1 of it
  xorps     xmm1, xmm1                                          ; load zero
  maxss     xmm0, xmm1                                          ; not in front of the start
  minss     xmm0, [Body_One]                                    ; not behind the end
  mulss     xmm3, xmm0                                          ; calculate Y of the nearest point
  mulss     xmm0, [rsp+8]                                       ; calculate X of the nearest point
  subss     xmm4, xmm0                                          ; calculate way to the body along X
  subss     xmm5, xmm3                                          ; calculate way to the body along Y
  movss     xmm0, xmm4                                          ; load the way along X
  movss     xmm1, xmm5                                          ; load the way along Y
  mulss     xmm4, xmm4                                          ; square it
  mulss     xmm5, xmm5                                          ; square it
  movss     xmm2, xmm4                                          ; load the first square
  addss     xmm2, xmm5                                          ; add the second square
  ret                                                           ; return to caller

;
; @brief   Pushes a body out of all walls once.
;
; @details Each line pushes along the shortest way, so the body slides.
;
; @param   rcx  body
; @retval  None
;
Push_Out:
.Push_Out_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the body
  movss     xmm0, [rbx+Body.x]                                  ; load X of the body
  movss     xmm1, [rbx+Body.y]                                  ; load Y of the body
  call      GridCell                                            ; find the lines near it
  mov       rsi, rax                                            ; load the first line
  mov       edi, ecx                                            ; load number of lines
.Push_Out_Next:
  sub       edi, 1                                              ; count down
  js        .Push_Out_Pop_Registers                             ; branch if all lines are done
  mov       rcx, [rsi]                                          ; load the line
  add       rsi, 8                                              ; go to the next line
  mov       rdx, rbx                                            ; load the body
  call      BodyLine                                            ; measure the way
  movss     xmm3, [rbx+Body.radius]                             ; load the radius
  mulss     xmm3, xmm3                                          ; calculate its square
  comiss    xmm2, xmm3                                          ; compare the distances
  jae       .Push_Out_Next                                      ; branch if it is far enough
  mov       rcx, [rsi-8]                                        ; load the line
  mov       rdx, rbx                                            ; load the body
  call      Line_Stops                                          ; test if it stops the body
  test      eax, eax                                            ; test result
  jz        .Push_Out_Next                                      ; branch if the way is free
  mov       rcx, [rsi-8]                                        ; load the line
  mov       rdx, rbx                                            ; load the body
  call      BodyLine                                            ; measure the way again
  sqrtss    xmm2, xmm2                                          ; calculate the distance
  comiss    xmm2, [Body_Tiny]                                   ; compare with almost nothing
  jb        .Push_Out_Next                                      ; branch if there is no direction
  movss     xmm3, [rbx+Body.radius]                             ; load size of the body
  subss     xmm3, xmm2                                          ; calculate the missing distance
  divss     xmm3, xmm2                                          ; make a part of the way
  mulss     xmm0, xmm3                                          ; calculate the push along X
  mulss     xmm1, xmm3                                          ; calculate the push along Y
  addss     xmm0, [rbx+Body.x]                                  ; add X
  addss     xmm1, [rbx+Body.y]                                  ; add Y
  movss     [rbx+Body.x], xmm0                                  ; store X
  movss     [rbx+Body.y], xmm1                                  ; store Y
  jmp       .Push_Out_Next                                      ; repeat for the next line
.Push_Out_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if a body is clear of all walls.
;
; @details It may touch a wall by one unit, because corners cannot always be
;          solved exactly.
;
; @param   rcx  body
; @retval  eax  1 if it is clear, else 0
;
global BodyFits
BodyFits:
.BodyFits_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the body
  movss     xmm0, [rbx+Body.x]                                  ; load X of the body
  movss     xmm1, [rbx+Body.y]                                  ; load Y of the body
  call      GridCell                                            ; find the lines near it
  mov       rsi, rax                                            ; load the first line
  mov       edi, ecx                                            ; load number of lines
.BodyFits_Next:
  mov       eax, 1                                              ; load result, the body is clear
  sub       edi, 1                                              ; count down
  js        .BodyFits_Pop_Registers                             ; branch if all lines are done
  mov       rcx, [rsi]                                          ; load the line
  add       rsi, 8                                              ; go to the next line
  mov       rdx, rbx                                            ; load the body
  call      BodyLine                                            ; measure the way
  movss     xmm3, [rbx+Body.radius]                             ; load the radius
  subss     xmm3, [Body_One]                                    ; make it a little smaller
  mulss     xmm3, xmm3                                          ; calculate its square
  comiss    xmm2, xmm3                                          ; compare the distances
  jae       .BodyFits_Next                                      ; branch if it is far enough
  mov       rcx, [rsi-8]                                        ; load the line
  mov       rdx, rbx                                            ; load the body
  call      Line_Stops                                          ; test if it stops the body
  test      eax, eax                                            ; test result
  jz        .BodyFits_Next                                      ; branch if the way is free
  xor       eax, eax                                            ; load result, the body is inside of a wall
.BodyFits_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Raises the ground to the floor of a side.
;
; @details Floors above the highest step do not count.
;
; @param   rcx  body
; @param   rdx  sector, or 0
; @retval  None
;
Raise_Ground:
.Raise_Ground_Start:
  test      rdx, rdx                                            ; test the sector
  jz        .Raise_Ground_Return                                ; branch if there is none
  movss     xmm0, [rdx+MapSector.floor]                         ; load the floor
  movss     xmm1, xmm0                                          ; copy it
  subss     xmm1, [rcx+Body.z]                                  ; calculate height of the step
  comiss    xmm1, [Body_Step]                                   ; compare with the highest step
  ja        .Raise_Ground_Return                                ; branch if it is too high
  maxss     xmm0, [rcx+Body.ground]                             ; take the higher one
  movss     [rcx+Body.ground], xmm0                             ; store the ground
.Raise_Ground_Return:
  ret                                                           ; return to caller

;
; @brief   Finds the ground under a body.
;
; @details It is the highest floor that the circle touches, so nobody sinks
;          into a step and nobody falls before the whole body is over the edge.
;
; @param   rcx  body
; @retval  None
;
global BodyFindGround
BodyFindGround:
.BodyFindGround_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the body
.BodyFindGround_Middle:
  movss     xmm0, [rbx+Body.x]                                  ; load X
  movss     xmm1, [rbx+Body.y]                                  ; load Y
  call      MapFindSector                                       ; find the sector
  test      rax, rax                                            ; test the sector
  jz        .BodyFindGround_Pop_Registers                       ; branch if it is outside of the map
  mov       ecx, [rax+MapSector.floor]                          ; load its floor
  mov       [rbx+Body.ground], ecx                              ; start with this floor
  movss     xmm0, [rbx+Body.x]                                  ; load X of the body
  movss     xmm1, [rbx+Body.y]                                  ; load Y of the body
  call      GridCell                                            ; find the lines near it
  mov       rsi, rax                                            ; load the first line
  mov       edi, ecx                                            ; load number of lines
.BodyFindGround_Next:
  sub       edi, 1                                              ; count down
  js        .BodyFindGround_Pop_Registers                       ; branch if all lines are done
  mov       rcx, [rsi]                                          ; load the line
  add       rsi, 8                                              ; go to the next line
  cmp       dword [rcx+MapLine.back], 0                         ; test for an opening
  jl        .BodyFindGround_Next                                ; branch if there is none
  mov       rdx, rbx                                            ; load the body
  call      BodyLine                                            ; measure the way
  movss     xmm3, [rbx+Body.radius]                             ; load the radius
  subss     xmm3, [Body_One]                                    ; make it a little smaller
  mulss     xmm3, xmm3                                          ; calculate its square
  comiss    xmm2, xmm3                                          ; compare the distances
  jae       .BodyFindGround_Next                                ; branch if it is far enough
  mov       rcx, [rsi-8]                                        ; load the line again
  mov       ecx, [rcx+MapLine.front]                            ; load the right side
  call      MapSideSector                                       ; get its sector
  mov       rdx, rax                                            ; load the sector
  mov       rcx, rbx                                            ; load the body
  call      Raise_Ground                                        ; raise the ground
  mov       rcx, [rsi-8]                                        ; load the line again
  mov       ecx, [rcx+MapLine.back]                             ; load the left side
  call      MapSideSector                                       ; get its sector
  mov       rdx, rax                                            ; load the sector
  mov       rcx, rbx                                            ; load the body
  call      Raise_Ground                                        ; raise the ground
  jmp       .BodyFindGround_Next                                ; repeat for the next line
.BodyFindGround_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if a body fits, also after it climbed the step at its place.
;
; @details A step lifts the body, so its head can reach the ceiling of another line.
;
; @param   rcx  address of the body
; @retval  eax  1 if it fits, else 0
;
Can_Stand:
.height                       equ 32                            ; place of the old height
.Can_Stand_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the body
  call      BodyFits                                            ; test the place
  test      eax, eax                                            ; test result
  jz        .Can_Stand_Pop_Registers                            ; branch if it does not fit
.Can_Stand_Climb:
  mov       rcx, rbx                                            ; load the body
  call      BodyFindGround                                      ; find the ground
  mov       eax, 1                                              ; load result, the body fits
  movss     xmm0, [rbx+Body.ground]                             ; load the ground
  movss     xmm1, [rbx+Body.z]                                  ; load height of the feet
  comiss    xmm0, xmm1                                          ; compare them
  jbe       .Can_Stand_Pop_Registers                            ; branch if there is no step
  movss     [rsp+.height], xmm1                                 ; keep the height
  movss     [rbx+Body.z], xmm0                                  ; climb the step
  mov       rcx, rbx                                            ; load the body
  call      BodyFits                                            ; test the place again
  mov       ecx, [rsp+.height]                                  ; load the old height
  mov       [rbx+Body.z], ecx                                   ; go back to it
.Can_Stand_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves a body by one short piece.
;
; @details If it would end inside of a wall, it goes back. A body that was
;          already stuck may move, so it can get free.
;
; @param   rcx  body
; @param   xmm1 way along X
; @param   xmm2 way along Y
; @retval  None
;
Move_Piece:
.old                          equ 32                            ; place of the old X and Y
.new                          equ 40                            ; place of the new X and Y
.Move_Piece_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 56                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the body
  mov       rax, [rbx+Body.x]                                   ; load X and Y
  mov       [rsp+.old], rax                                     ; keep them
  addss     xmm1, [rbx+Body.x]                                  ; add X
  addss     xmm2, [rbx+Body.y]                                  ; add Y
  movss     [rbx+Body.x], xmm1                                  ; store X
  movss     [rbx+Body.y], xmm2                                  ; store Y
  mov       esi, PUSHES                                         ; load number of rounds
.Move_Piece_Push:
  mov       rcx, rbx                                            ; load the body
  call      Push_Out                                            ; push it out of the walls
  dec       esi                                                 ; count down
  jnz       .Move_Piece_Push                                    ; branch until all rounds are done
.Move_Piece_Check:
  mov       rcx, rbx                                            ; load the body
  call      Can_Stand                                           ; test the new place
  test      eax, eax                                            ; test result
  jnz       .Move_Piece_Pop_Registers                           ; branch if it is good
  mov       rax, [rbx+Body.x]                                   ; load the new X and Y
  mov       [rsp+.new], rax                                     ; keep them
  mov       rax, [rsp+.old]                                     ; load the old X and Y
  mov       [rbx+Body.x], rax                                   ; go back
  mov       rcx, rbx                                            ; load the body
  call      BodyFits                                            ; test the old place
  test      eax, eax                                            ; test result
  jnz       .Move_Piece_Pop_Registers                           ; branch if it was good
  mov       rax, [rsp+.new]                                     ; load the new X and Y
  mov       [rbx+Body.x], rax                                   ; use them, it was stuck anyway
.Move_Piece_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Moves a body over the map.
;
; @details Its height does not change, but it learns the ground under it.
;
; @param   rcx  body
; @param   xmm1 way along X
; @param   xmm2 way along Y
; @retval  None
;
global BodyMove
BodyMove:
.x                            equ 32                            ; place of the way of a piece along X
.y                            equ 36                            ; place of the way of a piece along Y
.BodyMove_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 56                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the body
.BodyMove_Cut:
  movss     xmm3, xmm1                                          ; copy the way along X
  mulss     xmm3, xmm3                                          ; square it
  movss     xmm4, xmm2                                          ; copy the way along Y
  mulss     xmm4, xmm4                                          ; square it
  addss     xmm3, xmm4                                          ; add both squares
  sqrtss    xmm3, xmm3                                          ; calculate the length
  divss     xmm3, [Body_Piece]                                  ; divide by the longest piece
  cvttss2si esi, xmm3                                           ; make a whole number of it
  inc       esi                                                 ; one piece more for the rest
  cvtsi2ss  xmm3, esi                                           ; load number of pieces
  divss     xmm1, xmm3                                          ; calculate the way of one piece
  divss     xmm2, xmm3                                          ; calculate the way of one piece
  movss     [rsp+.x], xmm1                                      ; keep it
  movss     [rsp+.y], xmm2                                      ; keep it
.BodyMove_Next:
  mov       rcx, rbx                                            ; load the body
  movss     xmm1, [rsp+.x]                                      ; load the way along X
  movss     xmm2, [rsp+.y]                                      ; load the way along Y
  call      Move_Piece                                          ; move by one piece
  dec       esi                                                 ; count down
  jnz       .BodyMove_Next                                      ; branch until all pieces are done
  mov       rcx, rbx                                            ; load the body
  call      BodyFindGround                                      ; find the ground
.BodyMove_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Body_Step:
  dd        24.0                                                ; highest step
Body_Piece:
  dd        8.0                                                 ; longest way without a test
Body_Tiny:
  dd        0.0001                                              ; almost nothing
Body_One:
  dd        1.0                                                 ; one
