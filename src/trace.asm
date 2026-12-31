;
; FILE: trace.asm
;
; DESCRIPTION:
; FighterVex Trace. Follows a straight way through the map and finds the first wall,
; floor or ceiling. Bullets and missiles use it.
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

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Finds where the way crosses a line.
;
; @details Only counts what is nearer than Trace_Part.
;
; @param   rcx  line
; @retval  eax  0 for no crossing, 1 if the way comes from the right side of
;               the line, 2 if it comes from the left side
; @retval  xmm0 part of the way in front of the line
;
global TraceCross
TraceCross:
.TraceCross_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.TraceCross_Slope:
  call      MapLineEnds                                         ; get both ends
  subss     xmm2, xmm0                                          ; calculate length of the line along X
  subss     xmm3, xmm1                                          ; calculate length of the line along Y
  subss     xmm0, [Trace_From]                                  ; calculate X from the start of the way
  subss     xmm1, [Trace_From+4]                                ; calculate Y from the start of the way
  movss     xmm4, [Trace_Way]                                   ; load the way along X
  mulss     xmm4, xmm3                                          ; multiply by the line along Y
  movss     xmm5, [Trace_Way+4]                                 ; load the way along Y
  mulss     xmm5, xmm2                                          ; multiply by the line along X
  subss     xmm4, xmm5                                          ; calculate how steep they cross
  xor       eax, eax                                            ; load result, no crossing
  xorps     xmm5, xmm5                                          ; load zero
  ucomiss   xmm4, xmm5                                          ; compare with zero
  je        .TraceCross_Pop_Registers                           ; branch if both have the same direction
.TraceCross_Place:
  mulss     xmm3, xmm0                                          ; multiply line along Y by X
  mulss     xmm2, xmm1                                          ; multiply line along X by Y
  subss     xmm3, xmm2                                          ; calculate the place on the way
  divss     xmm3, xmm4                                          ; make a part of the way
  mulss     xmm0, [Trace_Way+4]                                 ; multiply X by the way along Y
  mulss     xmm1, [Trace_Way]                                   ; multiply Y by the way along X
  subss     xmm0, xmm1                                          ; calculate the place on the line
  divss     xmm0, xmm4                                          ; make a part of the line
  comiss    xmm0, xmm5                                          ; compare with the start of the line
  jb        .TraceCross_Pop_Registers                           ; branch if it is in front
  comiss    xmm0, [Trace_One]                                   ; compare with the end of the line
  ja        .TraceCross_Pop_Registers                           ; branch if it is behind
  comiss    xmm3, xmm5                                          ; compare with the start of the way
  jb        .TraceCross_Pop_Registers                           ; branch if the line is behind the start
  comiss    xmm3, [Trace_Part]                                  ; compare with the nearest hit
  jae       .TraceCross_Pop_Registers                           ; branch if it is farther
  movss     xmm0, xmm3                                          ; load part of the way
  comiss    xmm4, xmm5                                          ; test the direction
  seta      al                                                  ; set if the way comes from the left side
  inc       eax                                                 ; count from 1
.TraceCross_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Calculates the height at a part of the way.
;
; @details The way is straight.
;
; @param   xmm0 part of the way
; @retval  xmm1 height
;
Height_At:
.Height_At_Start:
  movss     xmm1, [Trace_Way+8]                                 ; load the way upward
  mulss     xmm1, xmm0                                          ; take the part
  addss     xmm1, [Trace_From+8]                                ; add height of the start
  ret                                                           ; return to caller

;
; @brief   Tests one line of the map.
;
; @details Remembers the hit and the sectors on both sides.
;
; @param   rcx  line
; @retval  None
;
Test_Line:
.part                         equ 32                            ; place of the part of the way
.Test_Line_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the line
.Test_Line_Cross:
  call      TraceCross                                          ; find the crossing
  test      eax, eax                                            ; test result
  jz        .Test_Line_Pop_Registers                            ; branch if there is none
  movss     [rsp+.part], xmm0                                   ; keep part of the way
  lea       esi, [rax-1]                                        ; keep the near side
  mov       ecx, [rbx+rsi*4+MapLine.front]                      ; load the near side
  call      MapSideSector                                       ; get its sector
  test      rax, rax                                            ; test the sector
  jz        .Test_Line_Pop_Registers                            ; branch if the way comes from nowhere
  mov       rdi, rax                                            ; keep the near sector
  xor       esi, 1                                              ; take the far side
  mov       ecx, [rbx+rsi*4+MapLine.front]                      ; load the far side
  call      MapSideSector                                       ; get its sector
  movss     xmm0, [rsp+.part]                                   ; load part of the way
  test      rax, rax                                            ; test the far sector
  jz        .Test_Line_Hit                                      ; branch if there is no opening
  call      Height_At                                           ; calculate the height
  movss     xmm2, [rax+MapSector.floor]                         ; load the far floor
  maxss     xmm2, [rdi+MapSector.floor]                         ; take the higher one
  comiss    xmm1, xmm2                                          ; compare the height
  jb        .Test_Line_Hit                                      ; branch if it is below the opening
  movss     xmm2, [rax+MapSector.ceiling]                       ; load the far ceiling
  minss     xmm2, [rdi+MapSector.ceiling]                       ; take the lower one
  comiss    xmm1, xmm2                                          ; compare the height
  jbe       .Test_Line_Pop_Registers                            ; branch if it is in the opening
.Test_Line_Hit:
  movss     [Trace_Part], xmm0                                  ; store part of the way
  mov       [Trace_Near], rdi                                   ; store the near sector
  mov       [Trace_Far], rax                                    ; store the far sector
.Test_Line_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Stores where the way ends.
;
; @details Uses Trace_Part.
;
; @param   None
; @retval  None
;
Store_Place:
.Store_Place_Start:
  movups    xmm0, [Trace_Way]                                   ; load the way
  movss     xmm1, [Trace_Part]                                  ; load the part of it
  shufps    xmm1, xmm1, 0                                       ; use it for all axes
  mulps     xmm0, xmm1                                          ; calculate the way to the end
  movups    xmm1, [Trace_From]                                  ; load the start
  addps     xmm0, xmm1                                          ; add it
  movups    [Trace_Place], xmm0                                 ; store the end
  ret                                                           ; return to caller

;
; @brief   Tests if the way ends at a floor or a ceiling of the last sector.
;
; @details The way was in this sector since the last opening, so floor and
;          ceiling come in front of the wall. At the corner of a pillar this can
;          be wrong, and the wall counts.
;
; @param   rcx  sector
; @param   edx  result if neither is hit
; @retval  eax  TRACE_ number
;
Test_Heights:
.Test_Heights_Start:
  mov       eax, edx                                            ; load the result of the wall
  movss     xmm0, [Trace_Part]                                  ; load part of the way
  movss     xmm1, [Trace_Way+8]                                 ; load the way upward
  mulss     xmm1, xmm0                                          ; take the part
  addss     xmm1, [Trace_From+8]                                ; calculate the height at the end
  movss     xmm2, [rcx+MapSector.floor]                         ; load the floor
  mov       r8d, [rcx+MapSector.floor_texture]                  ; load its texture
  comiss    xmm1, xmm2                                          ; compare the height
  jb        .Test_Heights_Hit                                   ; branch if it is below the floor
  movss     xmm2, [rcx+MapSector.ceiling]                       ; load the ceiling
  mov       r8d, [rcx+MapSector.ceiling_texture]                ; load its texture
  comiss    xmm1, xmm2                                          ; compare the height
  jbe       .Test_Heights_Return                                ; branch if it is below the ceiling
.Test_Heights_Hit:
  subss     xmm2, [Trace_From+8]                                ; calculate the way up or down
  divss     xmm2, [Trace_Way+8]                                 ; make a part of the way
  comiss    xmm2, [Trace_Part]                                  ; compare with the end
  ja        .Test_Heights_Return                                ; branch if the wall comes first
  xorps     xmm0, xmm0                                          ; load zero
  comiss    xmm2, xmm0                                          ; compare with the start
  jb        .Test_Heights_Return                                ; branch if the way goes away from it
  movss     [Trace_Part], xmm2                                  ; store it
  mov       eax, TRACE_HIT                                      ; load result, a hit
  mov       ecx, TRACE_SKY                                      ; load result, the sky
  cmp       r8d, TEXTURE_SKY                                    ; compare with the sky
  cmove     eax, ecx                                            ; use it if it is the sky
.Test_Heights_Return:
  ret                                                           ; return to caller

;
; @brief   Tests if a wall is only sky.
;
; @details Above an opening between two skies there is no wall to see.
;
; @param   None
; @retval  eax  TRACE_SKY or TRACE_HIT
;
Test_Sky:
.Test_Sky_Start:
  mov       eax, TRACE_HIT                                      ; load result, a wall
  mov       rcx, [Trace_Near]                                   ; load the near sector
  mov       rdx, [Trace_Far]                                    ; load the far sector
  test      rdx, rdx                                            ; test the far sector
  jz        .Test_Sky_Return                                    ; branch if there is none
  cmp       dword [rcx+MapSector.ceiling_texture], TEXTURE_SKY  ; compare the near ceiling
  jne       .Test_Sky_Return                                    ; branch if it is no sky
  cmp       dword [rdx+MapSector.ceiling_texture], TEXTURE_SKY  ; compare the far ceiling
  jne       .Test_Sky_Return                                    ; branch if it is no sky
  movss     xmm0, [Trace_Place+8]                               ; load height of the hit
  comiss    xmm0, [rdx+MapSector.ceiling]                       ; compare with the far ceiling
  jbe       .Test_Sky_Return                                    ; branch if it is below
  mov       eax, TRACE_SKY                                      ; load result, the sky
.Test_Sky_Return:
  ret                                                           ; return to caller

;
; @brief   Tests all lines of a list.
;
; @details Keeps the nearest hit.
;
; @param   rcx  addresses of the lines
; @param   edx  number of lines
; @retval  None
;
Test_List:
.Test_List_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the first line
  mov       esi, edx                                            ; keep number of lines
.Test_List_Next:
  sub       esi, 1                                              ; count down
  js        .Test_List_Pop_Registers                            ; branch if all lines are tested
  mov       rcx, [rbx]                                          ; load the line
  call      Test_Line                                           ; test it
  add       rbx, 8                                              ; go to the next line
  jmp       .Test_List_Next                                     ; repeat for the next line
.Test_List_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests the lines along the way.
;
; @details Stops every 64 units and takes the lines near that point. The grid
;          knows all lines within 32 units, so none is missed. A hit ends the
;          search one stop later.
;
; @param   None
; @retval  None
;
Test_Cells:
.part                         equ 32                            ; place of the part of the way
.step                         equ 36                            ; place of the part between two stops
.Test_Cells_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 56                                             ; reserve space on the stack
  movss     xmm0, [Trace_Way]                                   ; load the way along X
  mulss     xmm0, xmm0                                          ; square it
  movss     xmm1, [Trace_Way+4]                                 ; load the way along Y
  mulss     xmm1, xmm1                                          ; square it
  addss     xmm0, xmm1                                          ; add both squares
  sqrtss    xmm0, xmm0                                          ; calculate the length
  mulss     xmm0, [Trace_Stop]                                  ; divide by the way between two stops
  cvttss2si esi, xmm0                                           ; make a whole number of it
  inc       esi                                                 ; one more for the rest
  cvtsi2ss  xmm1, esi                                           ; load number of stops
  movss     xmm0, [Trace_One]                                   ; load the whole way
  divss     xmm0, xmm1                                          ; calculate the part between two stops
  movss     [rsp+.step], xmm0                                   ; keep it
  mov       dword [rsp+.part], 0                                ; begin at the start
  xor       ebx, ebx                                            ; no list is tested yet
.Test_Cells_Next:
  movss     xmm0, [rsp+.part]                                   ; load the part of the way
  movss     xmm2, xmm0                                          ; copy it
  subss     xmm2, [rsp+.step]                                   ; go back by one stop
  comiss    xmm2, [Trace_Part]                                  ; compare with the nearest hit
  ja        .Test_Cells_Pop_Registers                           ; branch if nothing nearer can come
  movss     xmm1, xmm0                                          ; copy the part
  mulss     xmm0, [Trace_Way]                                   ; calculate the way along X
  addss     xmm0, [Trace_From]                                  ; calculate X of the stop
  mulss     xmm1, [Trace_Way+4]                                 ; calculate the way along Y
  addss     xmm1, [Trace_From+4]                                ; calculate Y of the stop
  call      GridCell                                            ; find the lines there
  test      ecx, ecx                                            ; test for an empty list
  jz        .Test_Cells_Skip                                    ; branch if it is, it has the address of the next one
  cmp       rax, rbx                                            ; compare with the list from before
  je        .Test_Cells_Skip                                    ; branch if it is the same
  mov       rbx, rax                                            ; remember the list
  mov       edx, ecx                                            ; load number of lines
  mov       rcx, rax                                            ; load the first line
  call      Test_List                                           ; test all of them
.Test_Cells_Skip:
  movss     xmm0, [rsp+.part]                                   ; load the part of the way
  addss     xmm0, [rsp+.step]                                   ; go to the next stop
  movss     [rsp+.part], xmm0                                   ; keep it
  sub       esi, 1                                              ; count down
  jns       .Test_Cells_Next                                    ; branch until the end is tested too
.Test_Cells_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Follows a way until something stops it.
;
; @details Trace_Place holds the end, Trace_Part how much of the way it is.
;
; @param   rcx  address of X, Y and height of the start
; @param   rdx  address of the way along X, Y and upward
; @retval  eax  TRACE_FREE, TRACE_HIT or TRACE_SKY
;
global Trace
Trace:
.Trace_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
.Trace_Start:
  mov       rax, [rcx]                                          ; load X and Y of the start
  mov       [Trace_From], rax                                   ; store them
  mov       eax, [rcx+8]                                        ; load height of the start
  mov       [Trace_From+8], eax                                 ; store it
  mov       rax, [rdx]                                          ; load the way along X and Y
  mov       [Trace_Way], rax                                    ; store it
  mov       eax, [rdx+8]                                        ; load the way upward
  mov       [Trace_Way+8], eax                                  ; store it
  mov       eax, [Trace_One]                                    ; load the whole way
  mov       [Trace_Part], eax                                   ; start with it
  mov       qword [Trace_Near], 0                               ; no wall is hit yet
  call      Test_Cells                                          ; test all lines on the way
.Trace_End:
  call      Store_Place                                         ; calculate the end
  mov       rcx, [Trace_Near]                                   ; load the near sector
  test      rcx, rcx                                            ; test for a wall
  jz        .Trace_Air                                          ; branch if no wall is hit
  call      Test_Sky                                            ; test for the sky
  mov       edx, eax                                            ; load the result
  mov       rcx, [Trace_Near]                                   ; load the near sector
  jmp       .Trace_Heights                                      ; branch to test floor and ceiling
.Trace_Air:
  movss     xmm0, [Trace_Place]                                 ; load X of the end
  movss     xmm1, [Trace_Place+4]                               ; load Y of the end
  call      MapFindSector                                       ; find the sector there
  mov       rcx, rax                                            ; load the sector
  mov       edx, TRACE_FREE                                     ; load result, the way is free
  mov       eax, TRACE_HIT                                      ; load result, a hit
  test      rcx, rcx                                            ; test the sector
  jz        .Trace_Pop_Registers                                ; branch if it ends outside of the map
.Trace_Heights:
  call      Test_Heights                                        ; test floor and ceiling
  mov       ebx, eax                                            ; keep the result
  call      Store_Place                                         ; calculate the end again
  mov       eax, ebx                                            ; load the result
.Trace_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Trace_One:
  dd        1.0                                                 ; the whole way
Trace_Stop:
  dd        0.015625                                            ; 1 / 64, the way between two stops

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Trace_From
global Trace_Part
global Trace_Place
global Trace_Way
  alignb    16                                                  ; places are read 16 bytes at once
Trace_From:
  resd      4                                                   ; start of the way
Trace_Way:
  resd      4                                                   ; the way
Trace_Place:
  resd      4                                                   ; end of the way
Trace_Near:
  resq      1                                                   ; sector in front of the hit
Trace_Far:
  resq      1                                                   ; sector behind the hit, or 0
Trace_Part:
  resd      1                                                   ; part of the way until the hit
