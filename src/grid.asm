;
; FILE: grid.asm
;
; DESCRIPTION:
; FighterVex Grid. Knows which lines are near a place and which belong to a
; sector, so a whole city is as fast as a small room.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

MAX_PLACES                    equ 0x4000000                     ; most places in all lists together

extern Map_Line_Count
extern Map_Lines
extern Map_Sector_Count
extern Map_Sectors
extern MapLineEnds
extern MapSideSector
extern MemAlloc
extern MemFree


;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Finds the lines near a place.
;
; @details All lines that are not farther than 32 units are in the list.
;
; @param   xmm0  X
; @param   xmm1  Y
; @retval  rax   addresses of the lines, or 0 outside of the map
; @retval  ecx   number of lines
;
global GridCell
GridCell:
.GridCell_Start:
  xor       eax, eax                                            ; load result, no cell
  xor       ecx, ecx                                            ; load result, no lines
  movss     xmm2, xmm0                                          ; copy X
  subss     xmm2, [Grid_West]                                   ; count from the west
  mulss     xmm2, [Grid_Part]                                   ; divide by the size of a cell
  movss     xmm3, xmm1                                          ; copy Y
  subss     xmm3, [Grid_South]                                  ; count from the south
  mulss     xmm3, [Grid_Part]                                   ; divide by the size of a cell
  cvttss2si edx, xmm2                                           ; load the column
  cvttss2si r8d, xmm3                                           ; load the row
  cmp       edx, [Grid_Width]                                   ; compare with the number of columns
  jae       .GridCell_Return                                    ; branch if it is outside
  cmp       r8d, [Grid_Height]                                  ; compare with the number of rows
  jae       .GridCell_Return                                    ; branch if it is outside
  imul      r8d, [Grid_Width]                                   ; calculate the first cell of the row
  add       edx, r8d                                            ; add the column
  mov       r8, [Grid_First]                                    ; load start of all lists
  mov       eax, [r8+rdx*4]                                     ; load start of this list
  mov       ecx, [r8+rdx*4+4]                                   ; load its end
  sub       ecx, eax                                            ; calculate number of lines
  shl       rax, 3                                              ; multiply by the size of an address
  add       rax, [Grid_Lines]                                   ; calculate address of the list
.GridCell_Return:
  ret                                                           ; return to caller

;
; @brief   Finds the lines of a sector.
;
; @details A line with the sector on both sides is there once.
;
; @param   rcx  sector
; @retval  rax  addresses of the lines
; @retval  ecx  number of lines
;
global GridSector
GridSector:
.GridSector_Start:
  sub       rcx, [Map_Sectors]                                  ; calculate place of the sector
  shr       rcx, 5                                              ; divide by the size of a sector
  mov       r8, [Grid_Sector_First]                             ; load start of all lists
  mov       eax, [r8+rcx*4]                                     ; load start of this list
  mov       ecx, [r8+rcx*4+4]                                   ; load its end
  sub       ecx, eax                                            ; calculate number of lines
  shl       rax, 3                                              ; multiply by the size of an address
  add       rax, [Grid_Sector_Lines]                            ; calculate address of the list
  ret                                                           ; return to caller

;
; @brief   Measures the map.
;
; @details Leaves some room at all edges.
;
; @param   None
; @retval  None
;
Measure_Map:
.Measure_Map_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, [Map_Lines]                                    ; load the first line
  mov       esi, [Map_Line_Count]                               ; load number of lines
  movss     xmm4, [Grid_Huge]                                   ; load a very large number
  movss     xmm5, xmm4                                          ; south starts there too
  movss     [rsp+32], xmm4                                      ; keep it
  xorps     xmm2, xmm2                                          ; load zero
  subss     xmm2, xmm4                                          ; make it negative
  movss     [Grid_East], xmm2                                   ; east starts there
  movss     [Grid_North], xmm2                                  ; north starts there
  movss     [Grid_West], xmm4                                   ; west starts there
  movss     [Grid_South], xmm5                                  ; south starts there
.Measure_Map_Next:
  sub       esi, 1                                              ; count down
  js        .Measure_Map_Size                                   ; branch if all lines are done
  mov       rcx, rbx                                            ; load the line
  add       rbx, MapLine_size                                   ; go to the next line
  call      MapLineEnds                                         ; get both ends
  movss     xmm4, xmm0                                          ; copy X of the start
  minss     xmm4, xmm2                                          ; take the smaller X
  minss     xmm4, [Grid_West]                                   ; compare with the west
  movss     [Grid_West], xmm4                                   ; store it
  maxss     xmm0, xmm2                                          ; take the larger X
  maxss     xmm0, [Grid_East]                                   ; compare with the east
  movss     [Grid_East], xmm0                                   ; store it
  movss     xmm4, xmm1                                          ; copy Y of the start
  minss     xmm4, xmm3                                          ; take the smaller Y
  minss     xmm4, [Grid_South]                                  ; compare with the south
  movss     [Grid_South], xmm4                                  ; store it
  maxss     xmm1, xmm3                                          ; take the larger Y
  maxss     xmm1, [Grid_North]                                  ; compare with the north
  movss     [Grid_North], xmm1                                  ; store it
  jmp       .Measure_Map_Next                                   ; repeat for the next line
.Measure_Map_Size:
  movss     xmm0, [Grid_West]                                   ; load the west
  subss     xmm0, [Grid_Edge]                                   ; leave some room
  movss     [Grid_West], xmm0                                   ; store it
  movss     xmm1, [Grid_East]                                   ; load the east
  addss     xmm1, [Grid_Edge]                                   ; leave some room
  subss     xmm1, xmm0                                          ; calculate the width
  mulss     xmm1, [Grid_Part]                                   ; divide by the size of a cell
  cvttss2si eax, xmm1                                           ; make a whole number of it
  inc       eax                                                 ; count the last column too
  mov       [Grid_Width], eax                                   ; store number of columns
  movss     xmm0, [Grid_South]                                  ; load the south
  subss     xmm0, [Grid_Edge]                                   ; leave some room
  movss     [Grid_South], xmm0                                  ; store it
  movss     xmm1, [Grid_North]                                  ; load the north
  addss     xmm1, [Grid_Edge]                                   ; leave some room
  subss     xmm1, xmm0                                          ; calculate the height
  mulss     xmm1, [Grid_Part]                                   ; divide by the size of a cell
  cvttss2si eax, xmm1                                           ; make a whole number of it
  inc       eax                                                 ; count the last row too
  mov       [Grid_Height], eax                                  ; store number of rows
.Measure_Map_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Calculates the first and the last cell of a stretch.
;
; @details Works for columns and rows.
;
; @param   xmm0  one end
; @param   xmm2  other end
; @param   xmm4  start of the map
; @retval  eax   first cell
; @retval  edx   last cell
;
Cell_Range:
.Cell_Range_Start:
  movss     xmm5, xmm0                                          ; copy one end
  minss     xmm5, xmm2                                          ; take the smaller one
  subss     xmm5, [Grid_Reach]                                  ; start a little earlier
  subss     xmm5, xmm4                                          ; count from the start of the map
  mulss     xmm5, [Grid_Part]                                   ; divide by the size of a cell
  cvttss2si eax, xmm5                                           ; load the first cell
  maxss     xmm0, xmm2                                          ; take the larger one
  addss     xmm0, [Grid_Reach]                                  ; end a little later
  subss     xmm0, xmm4                                          ; count from the start of the map
  mulss     xmm0, [Grid_Part]                                   ; divide by the size of a cell
  cvttss2si edx, xmm0                                           ; load the last cell
  ret                                                           ; return to caller

;
; @brief   Adds a line to all cells that it touches.
;
; @details The first round only counts, the second one stores addresses.
;
; @param   rcx  line
; @param   edx  0 to count, 1 to store
; @retval  None
;
Add_Line:
.Add_Line_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  push      r13                                                 ; push r13 to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the line
  mov       r12d, edx                                           ; keep the round
.Add_Line_Range:
  call      MapLineEnds                                         ; get both ends
  movss     [rsp+32], xmm1                                      ; keep Y of the start
  movss     [rsp+36], xmm3                                      ; keep Y of the end
  movss     xmm4, [Grid_West]                                   ; load start of the columns
  call      Cell_Range                                          ; calculate the columns
  mov       esi, eax                                            ; keep the first column
  mov       edi, edx                                            ; keep the last column
  movss     xmm0, [rsp+32]                                      ; load Y of the start
  movss     xmm2, [rsp+36]                                      ; load Y of the end
  movss     xmm4, [Grid_South]                                  ; load start of the rows
  call      Cell_Range                                          ; calculate the rows
  mov       r13d, edx                                           ; keep the last row
  mov       r8, [Grid_First]                                    ; load the counters
.Add_Line_Row:
  mov       ecx, esi                                            ; start with the first column
.Add_Line_Column:
  mov       r9d, eax                                            ; load the row
  imul      r9d, [Grid_Width]                                   ; calculate its first cell
  add       r9d, ecx                                            ; add the column
  test      r12d, r12d                                          ; test the round
  jnz       .Add_Line_Store                                     ; branch if lines are stored
  inc       dword [r8+r9*4+8]                                   ; count the line, two places later
  jmp       .Add_Line_Next                                      ; branch to the next cell
.Add_Line_Store:
  mov       r10d, [r8+r9*4+4]                                   ; load the next free place
  inc       dword [r8+r9*4+4]                                   ; go behind it
  mov       r11, [Grid_Lines]                                   ; load address of the lists
  mov       [r11+r10*8], rbx                                    ; store the line
.Add_Line_Next:
  inc       ecx                                                 ; go to the next column
  cmp       ecx, edi                                            ; compare with the last one
  jbe       .Add_Line_Column                                    ; branch until all are done
  inc       eax                                                 ; go to the next row
  cmp       eax, r13d                                           ; compare with the last one
  jbe       .Add_Line_Row                                       ; branch until all are done
.Add_Line_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       r13                                                 ; pop r13 from the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds a line to the sectors on both sides.
;
; @details The first round only counts, the second one stores addresses.
;
; @param   rcx  line
; @param   edx  0 to count, 1 to store
; @retval  None
;
Add_Sides:
.Add_Sides_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the line
  mov       esi, edx                                            ; keep the round
  mov       ecx, [rbx+MapLine.front]                            ; load the right side
  call      MapSideSector                                       ; get its sector
  mov       rdi, rax                                            ; keep it
  mov       ecx, [rbx+MapLine.back]                             ; load the left side
  call      MapSideSector                                       ; get its sector
  cmp       rax, rdi                                            ; compare both
  jne       .Add_Sides_Next                                     ; branch if they differ
  xor       eax, eax                                            ; count it once
.Add_Sides_Next:
  test      rdi, rdi                                            ; test the sector
  jz        .Add_Sides_Other                                    ; branch if there is none
  mov       r8, [Grid_Sector_First]                             ; load the counters
  sub       rdi, [Map_Sectors]                                  ; calculate place of the sector
  shr       rdi, 5                                              ; divide by the size of a sector
  test      esi, esi                                            ; test the round
  jnz       .Add_Sides_Store                                    ; branch if lines are stored
  inc       dword [r8+rdi*4+8]                                  ; count the line, two places later
  jmp       .Add_Sides_Other                                    ; branch to the other side
.Add_Sides_Store:
  mov       ecx, [r8+rdi*4+4]                                   ; load the next free place
  inc       dword [r8+rdi*4+4]                                  ; go behind it
  mov       rdx, [Grid_Sector_Lines]                            ; load address of the lists
  mov       [rdx+rcx*8], rbx                                    ; store the line
.Add_Sides_Other:
  mov       rdi, rax                                            ; take the other sector
  xor       eax, eax                                            ; it is the last one
  test      rdi, rdi                                            ; test it
  jnz       .Add_Sides_Next                                     ; branch if there is one
.Add_Sides_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Goes over all lines once.
;
; @details Calls the same function for each line.
;
; @param   rcx  function that gets the line and the round
; @param   edx  0 to count, 1 to store
; @retval  None
;
All_Lines:
.All_Lines_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rdi, rcx                                            ; keep the function
  mov       r12d, edx                                           ; keep the round
  mov       rbx, [Map_Lines]                                    ; load the first line
  mov       esi, [Map_Line_Count]                               ; load number of lines
.All_Lines_Next:
  sub       esi, 1                                              ; count down
  js        .All_Lines_Pop_Registers                            ; branch if all are done
  mov       rcx, rbx                                            ; load the line
  mov       edx, r12d                                           ; load the round
  call      rdi                                                 ; add the line
  add       rbx, MapLine_size                                   ; go to the next line
  jmp       .All_Lines_Next                                     ; repeat for the next line
.All_Lines_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Makes one kind of lists.
;
; @details Counts first, so each list knows its place. Then it stores.
;
; @param   rcx  function that adds a line
; @param   edx  number of lists
; @param   r8   place for the address of the starts, the lists follow
; @retval  eax  1 if there is memory, else 0
;
Make_Lists:
.Make_Lists_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the function
  mov       esi, edx                                            ; keep number of lists
  mov       rdi, r8                                             ; keep place of both addresses
  lea       ecx, [rdx*4+12]                                     ; calculate size of the counters
  call      MemAlloc                                            ; get clear memory
  mov       [rdi], rax                                          ; store the address
  test      rax, rax                                            ; test the address
  jz        .Make_Lists_Pop_Registers                           ; branch if memory is full
  mov       rcx, rbx                                            ; load the function
  xor       edx, edx                                            ; only count
  call      All_Lines                                           ; go over all lines
  mov       rdx, [rdi]                                          ; load the counters
  mov       ecx, 1                                              ; start with the second one
.Make_Lists_Add:
  mov       eax, [rdx+rcx*4-4]                                  ; load the sum so far
  add       [rdx+rcx*4], eax                                    ; add it to the counter
  cmp       dword [rdx+rcx*4], MAX_PLACES                       ; compare with the most places
  ja        .Make_Lists_Fail                                    ; branch if a broken map wants more
  inc       ecx                                                 ; go to the next one
  lea       eax, [rsi+2]                                        ; load number of counters
  cmp       ecx, eax                                            ; compare with it
  jb        .Make_Lists_Add                                     ; branch until all are added
  mov       ecx, [rdx+rsi*4+4]                                  ; load number of all entries
  lea       ecx, [rcx*8+8]                                      ; calculate size of the lists
  call      MemAlloc                                            ; get the memory
  mov       [rdi+8], rax                                        ; store the address
  test      rax, rax                                            ; test the address
  jz        .Make_Lists_Pop_Registers                           ; branch if memory is full
  mov       rcx, rbx                                            ; load the function
  mov       edx, 1                                              ; store this time
  call      All_Lines                                           ; go over all lines
  mov       eax, 1                                              ; load result, all is stored
  jmp       .Make_Lists_Pop_Registers                           ; branch to the end
.Make_Lists_Fail:
  xor       eax, eax                                            ; load result, too many places
.Make_Lists_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Prepares the grid of a new map.
;
; @details Must run when all lines are loaded.
;
; @param   None
; @retval  eax  1 if there is memory, else 0
;
global GridBuild
GridBuild:
.GridBuild_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  xor       eax, eax                                            ; load result, no grid
  cmp       dword [Map_Line_Count], 0                           ; test the number of lines
  je        .GridBuild_Pop_Registers                            ; branch if a broken map has none
  call      Measure_Map                                         ; measure the map
  lea       rcx, [Add_Line]                                     ; load the function for cells
  mov       edx, [Grid_Width]                                   ; load number of columns
  imul      edx, [Grid_Height]                                  ; calculate number of cells
  lea       r8, [Grid_First]                                    ; load place of the addresses
  call      Make_Lists                                          ; make the lists of all cells
  test      eax, eax                                            ; test result
  jz        .GridBuild_Pop_Registers                            ; branch if memory is full
  lea       rcx, [Add_Sides]                                    ; load the function for sectors
  mov       edx, [Map_Sector_Count]                             ; load number of sectors
  lea       r8, [Grid_Sector_First]                             ; load place of the addresses
  call      Make_Lists                                          ; make the lists of all sectors
.GridBuild_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Releases the grid.
;
; @details Does nothing if there is none.
;
; @param   None
; @retval  None
;
global GridFree
GridFree:
.GridFree_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  lea       rbx, [Grid_First]                                   ; load the first address
  mov       esi, 4                                              ; load number of addresses
.GridFree_Next:
  mov       rcx, [rbx]                                          ; load the address
  call      MemFree                                             ; release the memory
  mov       qword [rbx], 0                                      ; forget it
  add       rbx, 8                                              ; go to the next address
  dec       esi                                                 ; count down
  jnz       .GridFree_Next                                      ; branch until all are released
  mov       dword [Grid_Width], 0                               ; there are no cells
.GridFree_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Grid_Part:
  dd        0.00390625                                          ; 1 / 256, the size of a cell
Grid_Reach:
  dd        64.0                                                ; how far a line reaches into other cells
Grid_Edge:
  dd        64.0                                                ; room around the map
Grid_Huge:
  dd        1.0e9                                               ; larger than any place

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

  alignb    8                                                   ; addresses need multiples of 8
Grid_First:
  resq      1                                                   ; start of the list of each cell
Grid_Lines:
  resq      1                                                   ; lists of all cells, must follow
Grid_Sector_First:
  resq      1                                                   ; start of the list of each sector
Grid_Sector_Lines:
  resq      1                                                   ; lists of all sectors, must follow
Grid_West:
  resd      1                                                   ; smallest X
Grid_South:
  resd      1                                                   ; smallest Y
Grid_East:
  resd      1                                                   ; largest X
Grid_North:
  resd      1                                                   ; largest Y
Grid_Width:
  resd      1                                                   ; number of columns
Grid_Height:
  resd      1                                                   ; number of rows
