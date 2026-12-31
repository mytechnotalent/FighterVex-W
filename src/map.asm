;
; FILE: map.asm
;
; DESCRIPTION:
; FighterVex Maps. Loads a map that Ultimate Doom Builder saved in the Doom format.
; The numbers of the file become floats, and every link between lines, sides
; and sectors is checked once, so the rest of the engine can trust them.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern GridBuild
extern GridCell
extern GridFree
extern MemAlloc
extern MemFree
extern TexFind
extern WadFind
extern WadGetLump

MAP_LUMPS                     equ 11                            ; most lumps behind the name of a map
MAX_ENTRIES                   equ 65536                         ; most entries of a lump, maps count with 16 bits

; How one kind of map lump is read (48 bytes)
struc Part
  .name:                resq 1                                  ; name of the lump
  .reader:              resq 1                                  ; function that reads one entry
  .list:                resq 1                                  ; place for the address of the list
  .count:               resq 1                                  ; place for the number of entries
  .disk:                resd 1                                  ; size of an entry in the file
  .memory:              resd 1                                  ; size of an entry in memory
  .pad:                 resq 1                                  ; keeps the size a multiple of 16
endstruc

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Reads a vertex.
;
; @details The file has whole numbers of 16 bits.
;
; @param   rcx  entry in the file
; @param   rdx  vertex that is filled
; @retval  eax  1 always
;
Read_Vertex:
.Read_Vertex_Start:
  movsx     eax, word [rcx]                                     ; load X
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rdx+MapVertex.x], xmm0                             ; store X
  movsx     eax, word [rcx+2]                                   ; load Y
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rdx+MapVertex.y], xmm0                             ; store Y
  mov       eax, 1                                              ; load result, the vertex is good
  ret                                                           ; return to caller

;
; @brief   Reads a sector.
;
; @details Loads the textures of floor and ceiling too.
;
; @param   rcx  entry in the file
; @param   rdx  sector that is filled
; @retval  eax  1 always
;
Read_Sector:
.Read_Sector_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rsi, rcx                                            ; keep the entry
  mov       rbx, rdx                                            ; keep the sector
.Read_Sector_Numbers:
  movsx     eax, word [rsi]                                     ; load height of the floor
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rbx+MapSector.floor], xmm0                         ; store height of the floor
  movsx     eax, word [rsi+2]                                   ; load height of the ceiling
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rbx+MapSector.ceiling], xmm0                       ; store height of the ceiling
  movsx     eax, word [rsi+20]                                  ; load light from 0 to 255
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  mulss     xmm0, [Map_Light_Unit]                              ; scale it from 0 to 1
  movss     [rbx+MapSector.light], xmm0                         ; store light
  movzx     eax, word [rsi+22]                                  ; load type
  mov       [rbx+MapSector.special], eax                        ; store type
  movzx     eax, word [rsi+24]                                  ; load tag
  mov       [rbx+MapSector.tag], eax                            ; store tag
.Read_Sector_Textures:
  lea       rcx, [rsi+4]                                        ; load name of the floor
  mov       edx, KIND_FLAT                                      ; ask for a floor
  call      TexFind                                             ; find the texture
  mov       [rbx+MapSector.floor_texture], eax                  ; store it
  lea       rcx, [rsi+12]                                       ; load name of the ceiling
  mov       edx, KIND_FLAT                                      ; ask for a floor
  call      TexFind                                             ; find the texture
  mov       [rbx+MapSector.ceiling_texture], eax                ; store it
  mov       eax, 1                                              ; load result, the sector is good
.Read_Sector_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads a side of a line.
;
; @details Loads its three textures too.
;
; @param   rcx  entry in the file
; @param   rdx  side that is filled
; @retval  eax  1 if the side is good, 0 if its sector does not exist
;
Read_Side:
.Read_Side_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rsi, rcx                                            ; keep the entry
  mov       rbx, rdx                                            ; keep the side
.Read_Side_Numbers:
  movsx     eax, word [rsi]                                     ; load offset to the right
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rbx+MapSide.x], xmm0                               ; store it
  movsx     eax, word [rsi+2]                                   ; load offset to the bottom
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rbx+MapSide.y], xmm0                               ; store it
.Read_Side_Textures:
  lea       rcx, [rsi+4]                                        ; load name of the upper texture
  xor       edx, edx                                            ; ask for a wall
  call      TexFind                                             ; find the texture
  mov       [rbx+MapSide.upper], eax                            ; store it
  lea       rcx, [rsi+12]                                       ; load name of the lower texture
  xor       edx, edx                                            ; ask for a wall
  call      TexFind                                             ; find the texture
  mov       [rbx+MapSide.lower], eax                            ; store it
  lea       rcx, [rsi+20]                                       ; load name of the middle texture
  xor       edx, edx                                            ; ask for a wall
  call      TexFind                                             ; find the texture
  mov       [rbx+MapSide.middle], eax                           ; store it
.Read_Side_Sector:
  movzx     ecx, word [rsi+28]                                  ; load number of the sector
  mov       [rbx+MapSide.sector], ecx                           ; store it
  xor       eax, eax                                            ; load result, the side is broken
  cmp       ecx, [Map_Sector_Count]                             ; compare with the number of sectors
  setb      al                                                  ; set result if the sector exists
.Read_Side_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Checks the number of a side.
;
; @details A number that does not exist counts as no side.
;
; @param   ecx  number of the side
; @retval  eax  the number, or -1
;
Check_Side:
.Check_Side_Start:
  mov       eax, -1                                             ; load result, no side
  cmp       ecx, [Map_Side_Count]                               ; compare with the number of sides
  cmovb     eax, ecx                                            ; take the number if it exists
  ret                                                           ; return to caller

;
; @brief   Reads a line.
;
; @details A line without a front side is broken.
;
; @param   rcx  entry in the file
; @param   rdx  line that is filled
; @retval  eax  1 if the line is good, else 0
;
Read_Line:
.Read_Line_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rsi, rcx                                            ; keep the entry
  mov       rbx, rdx                                            ; keep the line
.Read_Line_Numbers:
  movzx     eax, word [rsi+4]                                   ; load flags
  mov       [rbx+MapLine.flags], eax                            ; store flags
  movzx     eax, word [rsi+6]                                   ; load what the line does
  mov       [rbx+MapLine.special], eax                          ; store it
  movzx     eax, word [rsi+8]                                   ; load tag
  mov       [rbx+MapLine.tag], eax                              ; store tag
  movzx     ecx, word [rsi+12]                                  ; load number of the left side
  call      Check_Side                                          ; check it
  mov       [rbx+MapLine.back], eax                             ; store the left side
  movzx     ecx, word [rsi+10]                                  ; load number of the right side
  call      Check_Side                                          ; check it
  mov       [rbx+MapLine.front], eax                            ; store the right side
.Read_Line_Vertices:
  movzx     ecx, word [rsi]                                     ; load number of the start
  movzx     edx, word [rsi+2]                                   ; load number of the end
  mov       [rbx+MapLine.start], ecx                            ; store the start
  mov       [rbx+MapLine.end], edx                              ; store the end
  cmp       ecx, edx                                            ; compare both
  cmovb     ecx, edx                                            ; keep the larger one
  not       eax                                                 ; make -1 zero
  test      eax, eax                                            ; test for a missing right side
  setnz     al                                                  ; set result if there is one
  cmp       ecx, [Map_Vertex_Count]                             ; compare with the number of vertices
  setb      cl                                                  ; set if both vertices exist
  and       al, cl                                              ; join both results
  movzx     eax, al                                             ; keep the result byte only
.Read_Line_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads a thing.
;
; @details Things are monsters, items and the start of the player.
;
; @param   rcx  entry in the file
; @param   rdx  thing that is filled
; @retval  eax  1 always
;
Read_Thing:
.Read_Thing_Start:
  movsx     eax, word [rcx]                                     ; load X
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rdx+MapThing.x], xmm0                              ; store X
  movsx     eax, word [rcx+2]                                   ; load Y
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rdx+MapThing.y], xmm0                              ; store Y
  movsx     eax, word [rcx+4]                                   ; load angle
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rdx+MapThing.angle], xmm0                          ; store angle
  movzx     eax, word [rcx+6]                                   ; load type
  mov       [rdx+MapThing.type], eax                            ; store type
  movzx     eax, word [rcx+8]                                   ; load flags
  mov       [rdx+MapThing.flags], eax                           ; store flags
  mov       eax, 1                                              ; load result, the thing is good
  ret                                                           ; return to caller

;
; @brief   Finds a lump of the map.
;
; @details Only looks at the lumps right behind the name of the map.
;
; @param   rcx  packed name
; @retval  rax  address of the lump, or 0 if there is none
;
Find_Part:
.Find_Part_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the name
  mov       esi, [Map_Marker]                                   ; load number of the map name
  mov       edi, MAP_LUMPS                                      ; load most lumps of a map
.Find_Part_Next:
  inc       esi                                                 ; go to the next lump
  mov       ecx, esi                                            ; load its number
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Find_Part_Pop_Registers                            ; branch if the file ends
  cmp       [rax+Lump.name], rbx                                ; compare the names
  je        .Find_Part_Pop_Registers                            ; branch if it is found
  dec       edi                                                 ; count down
  jnz       .Find_Part_Next                                     ; branch until the map ends
  xor       eax, eax                                            ; load result, nothing found
.Find_Part_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds bytes to the sum of the map.
;
; @details Two players have the same map if the sums are the same.
;
; @param   rcx  address of the bytes
; @param   edx  number of bytes
; @retval  None
;
Add_Sum:
.Add_Sum_Start:
  mov       eax, [Map_Sum]                                      ; load the sum
.Add_Sum_Next:
  sub       edx, 1                                              ; count down
  js        .Add_Sum_Done                                       ; branch if all are added
  movzx     r8d, byte [rcx]                                     ; load a byte
  inc       rcx                                                 ; go to the next one
  xor       eax, r8d                                            ; add it
  imul      eax, eax, 16777619                                  ; mix the bits
  jmp       .Add_Sum_Next                                       ; repeat for the next one
.Add_Sum_Done:
  mov       [Map_Sum], eax                                      ; store the sum
  ret                                                           ; return to caller

;
; @brief   Reads all entries of one map lump.
;
; @details Gets the memory and calls the reader for each entry.
;
; @param   rcx  Part that says how
; @retval  eax  1 if all entries are good, else 0
;
Read_Part:
.Read_Part_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the part
.Read_Part_Find:
  mov       rcx, [rbx+Part.name]                                ; load the name
  call      Find_Part                                           ; find the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Read_Part_Fail                                     ; branch if it is missing
  mov       rsi, [rax+Lump.data]                                ; keep address of the entries
  mov       eax, [rax+Lump.size]                                ; load size of the lump
  xor       edx, edx                                            ; clear the upper half
  div       dword [rbx+Part.disk]                               ; calculate number of entries
  cmp       eax, MAX_ENTRIES                                    ; compare with the most
  ja        .Read_Part_Fail                                     ; branch if the numbers of a map cannot reach them
  mov       r12d, eax                                           ; keep the number
  mov       rcx, rsi                                            ; load the entries
  mov       edx, eax                                            ; load their number
  imul      edx, [rbx+Part.disk]                                ; calculate their size
  call      Add_Sum                                             ; add them to the sum of the map
  mov       eax, r12d                                           ; load the number
.Read_Part_Memory:
  lea       ecx, [rax+1]                                        ; ask for one more, so it is never empty
  imul      ecx, [rbx+Part.memory]                              ; calculate size in memory
  call      MemAlloc                                            ; get clear memory
  test      rax, rax                                            ; test the address
  jz        .Read_Part_Fail                                     ; branch if memory is full
  mov       rdi, rax                                            ; keep the first entry in memory
  mov       rcx, [rbx+Part.list]                                ; load place for the address
  mov       [rcx], rax                                          ; store the address
  mov       rcx, [rbx+Part.count]                               ; load place for the number
  mov       [rcx], r12d                                         ; store the number
.Read_Part_Next:
  sub       r12d, 1                                             ; count down
  js        .Read_Part_Done                                     ; branch if all are read
  mov       rcx, rsi                                            ; load the entry in the file
  mov       rdx, rdi                                            ; load the entry in memory
  call      [rbx+Part.reader]                                   ; read it
  test      eax, eax                                            ; test result
  jz        .Read_Part_Pop_Registers                            ; branch if it is broken
  mov       eax, [rbx+Part.disk]                                ; load size in the file
  add       rsi, rax                                            ; go to the next entry
  mov       eax, [rbx+Part.memory]                              ; load size in memory
  add       rdi, rax                                            ; go to the next entry in memory
  jmp       .Read_Part_Next                                     ; repeat for the next entry
.Read_Part_Done:
  mov       eax, 1                                              ; load result, all entries are good
  jmp       .Read_Part_Pop_Registers                            ; branch to the end
.Read_Part_Fail:
  xor       eax, eax                                            ; load result, the lump is missing
.Read_Part_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Releases the map.
;
; @details Does nothing if no map is loaded.
;
; @param   None
; @retval  None
;
global MapUnload
MapUnload:
.MapUnload_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  call      GridFree                                            ; release the grid
  lea       rbx, [Map_Parts]                                    ; load address of the table
.MapUnload_Next:
  mov       rsi, [rbx+Part.list]                                ; load place of the address
  test      rsi, rsi                                            ; test for the end of the table
  jz        .MapUnload_Pop_Registers                            ; branch if all are released
  mov       rcx, [rsi]                                          ; load the address
  call      MemFree                                             ; release the memory
  mov       qword [rsi], 0                                      ; forget the address
  mov       rcx, [rbx+Part.count]                               ; load place of the number
  mov       dword [rcx], 0                                      ; no entries are left
  add       rbx, Part_size                                      ; go to the next part
  jmp       .MapUnload_Next                                     ; repeat for the next part
.MapUnload_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Loads a map.
;
; @details If something is broken or missing, no map is loaded at all. Maps of
;          Hexen have the same names with other sizes, and are refused.
;
; @param   rcx  packed name
; @retval  eax  1 if the map is loaded, else 0
;
global MapLoad
MapLoad:
.MapLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the name
.MapLoad_Find:
  call      MapUnload                                           ; release the old map
  mov       dword [Map_Sum], 1                                  ; start the sum
  mov       rcx, rbx                                            ; load the name
  call      WadFind                                             ; find the map
  test      eax, eax                                            ; test number of the lump
  js        .MapLoad_Fail                                       ; branch if there is no such map
  mov       [Map_Marker], eax                                   ; store number of the lump
  mov       rcx, "BEHAVIOR"                                     ; load name of a lump that only Hexen has
  call      Find_Part                                           ; look for it
  test      rax, rax                                            ; test address of the lump
  jnz       .MapLoad_Fail                                       ; branch if the map is for Hexen
  lea       rbx, [Map_Parts]                                    ; load address of the table
.MapLoad_Part:
  mov       rcx, rbx                                            ; load the part
  call      Read_Part                                           ; read it
  test      eax, eax                                            ; test result
  jz        .MapLoad_Broken                                     ; branch if it is broken
  add       rbx, Part_size                                      ; go to the next part
  cmp       qword [rbx+Part.name], 0                            ; test for the end of the table
  jne       .MapLoad_Part                                       ; branch until all are read
  call      GridBuild                                           ; prepare the grid
  test      eax, eax                                            ; test result
  jz        .MapLoad_Broken                                     ; branch if memory is full
  jmp       .MapLoad_Pop_Registers                              ; branch to the end
.MapLoad_Broken:
  call      MapUnload                                           ; release what is there
.MapLoad_Fail:
  xor       eax, eax                                            ; load result, no map
.MapLoad_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Gets both ends of a line.
;
; @details Used wherever lines are measured.
;
; @param   rcx  line
; @retval  xmm0 X of the start
; @retval  xmm1 Y of the start
; @retval  xmm2 X of the end
; @retval  xmm3 Y of the end
;
global MapLineEnds
MapLineEnds:
.MapLineEnds_Start:
  mov       r8, [Map_Vertices]                                  ; load address of the vertices
  mov       eax, [rcx+MapLine.start]                            ; load number of the start
  movss     xmm0, [r8+rax*8+MapVertex.x]                        ; load X of the start
  movss     xmm1, [r8+rax*8+MapVertex.y]                        ; load Y of the start
  mov       eax, [rcx+MapLine.end]                              ; load number of the end
  movss     xmm2, [r8+rax*8+MapVertex.x]                        ; load X of the end
  movss     xmm3, [r8+rax*8+MapVertex.y]                        ; load Y of the end
  ret                                                           ; return to caller

;
; @brief   Gets the sector of a side.
;
; @details The number of the side can be -1 for no side.
;
; @param   ecx  number of the side
; @retval  rax  address of the sector, or 0 if there is no side
;
global MapSideSector
MapSideSector:
.MapSideSector_Start:
  xor       eax, eax                                            ; load result, no sector
  test      ecx, ecx                                            ; test for no side
  js        .MapSideSector_Return                               ; branch if there is none
  mov       eax, ecx                                            ; copy the number
  shl       rax, 5                                              ; multiply by the size of a side
  add       rax, [Map_Sides]                                    ; add address of the sides
  mov       eax, [rax+MapSide.sector]                           ; load number of the sector
  shl       rax, 5                                              ; multiply by the size of a sector
  add       rax, [Map_Sectors]                                  ; add address of the sectors
.MapSideSector_Return:
  ret                                                           ; return to caller

;
; @brief   Finds the sector at a place.
;
; @details Looks east from the place. The nearest line that is hit knows the
;          sector, because it faces the place with one of its sides.
;
; @param   xmm0 X
; @param   xmm1 Y
; @retval  rax  address of the sector, or 0 outside of the map
;
global MapFindSector
MapFindSector:
.MapFindSector_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 96                                             ; reserve space on the stack
  movaps    [rsp+32], xmm6                                      ; keep xmm6
  movaps    [rsp+48], xmm7                                      ; keep xmm7
  movss     xmm6, xmm0                                          ; keep X
  movss     xmm7, xmm1                                          ; keep Y
  mov       edi, -1                                             ; no side is found yet
  movss     xmm5, [Map_Far]                                     ; nearest hit is very far away
  movss     [rsp+80], xmm6                                      ; start to look at the place itself
.MapFindSector_Cell:
  movss     xmm0, [rsp+80]                                      ; load X
  movss     xmm1, xmm7                                          ; load Y
  call      GridCell                                            ; find the lines there
  test      rax, rax                                            ; test for the end of the map
  jz        .MapFindSector_Done                                 ; branch if there are no more cells
  mov       rbx, rax                                            ; load the first line
  mov       esi, ecx                                            ; load number of lines
.MapFindSector_Next:
  sub       esi, 1                                              ; count down
  js        .MapFindSector_East                                 ; branch if all lines are tested
  mov       rcx, [rbx]                                          ; load the line
  add       rbx, 8                                              ; go to the next line
  call      MapLineEnds                                         ; get both ends
  comiss    xmm1, xmm7                                          ; compare start with Y
  seta      al                                                  ; set if the start is above
  comiss    xmm3, xmm7                                          ; compare end with Y
  seta      dl                                                  ; set if the end is above
  cmp       al, dl                                              ; compare both
  je        .MapFindSector_Next                                 ; branch if the line does not cross
  subss     xmm2, xmm0                                          ; calculate way along X
  subss     xmm3, xmm1                                          ; calculate way along Y
  movss     xmm4, xmm7                                          ; copy Y
  subss     xmm4, xmm1                                          ; calculate height above the start
  mulss     xmm4, xmm2                                          ; multiply by the way along X
  divss     xmm4, xmm3                                          ; divide by the way along Y
  addss     xmm4, xmm0                                          ; calculate X where the line is hit
  comiss    xmm4, xmm6                                          ; compare with X
  jb        .MapFindSector_Next                                 ; branch if the hit is in the west
  comiss    xmm4, xmm5                                          ; compare with the nearest hit
  jae       .MapFindSector_Next                                 ; branch if it is farther
  movss     xmm5, xmm4                                          ; keep the nearest hit
  mov       rcx, [rbx-8]                                        ; load the line again
  mov       edi, [rcx+MapLine.front]                            ; take the right side
  test      dl, dl                                              ; test if the line goes up
  jz        .MapFindSector_Next                                 ; branch if it goes down, its right is west
  mov       edi, [rcx+MapLine.back]                             ; take the left side
  jmp       .MapFindSector_Next                                 ; repeat for the next line
.MapFindSector_East:
  movss     xmm0, [rsp+80]                                      ; load X of the cell
  comiss    xmm5, xmm0                                          ; compare with the nearest hit
  jbe       .MapFindSector_Done                                 ; branch if nothing in the east can be nearer
  addss     xmm0, [Map_Cell]                                    ; go to the next cell in the east
  movss     [rsp+80], xmm0                                      ; keep it
  jmp       .MapFindSector_Cell                                 ; repeat for this cell
.MapFindSector_Done:
  mov       ecx, edi                                            ; load the side
  call      MapSideSector                                       ; get its sector
.MapFindSector_Pop_Registers:
  movaps    xmm6, [rsp+32]                                      ; restore xmm6
  movaps    xmm7, [rsp+48]                                      ; restore xmm7
  add       rsp, 96                                             ; release the stack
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
Map_Parts:
  dq        "VERTEXES", Read_Vertex                             ; vertices come first
  dq        Map_Vertices, Map_Vertex_Count                      ; where they go
  dd        4, MapVertex_size                                   ; size in the file and in memory
  dq        0                                                   ; padding
  dq        "SECTORS", Read_Sector                              ; sides need the sectors
  dq        Map_Sectors, Map_Sector_Count                       ; where they go
  dd        26, MapSector_size                                  ; size in the file and in memory
  dq        0                                                   ; padding
  dq        "SIDEDEFS", Read_Side                               ; lines need the sides
  dq        Map_Sides, Map_Side_Count                           ; where they go
  dd        30, MapSide_size                                    ; size in the file and in memory
  dq        0                                                   ; padding
  dq        "LINEDEFS", Read_Line                               ; lines need vertices and sides
  dq        Map_Lines, Map_Line_Count                           ; where they go
  dd        14, MapLine_size                                    ; size in the file and in memory
  dq        0                                                   ; padding
  dq        "THINGS", Read_Thing                                ; things need nothing
  dq        Map_Things, Map_Thing_Count                         ; where they go
  dd        10, MapThing_size                                   ; size in the file and in memory
  dq        0                                                   ; padding
  times     6 dq 0                                              ; end of the table
Map_Light_Unit:
  dd        0.00392156863                                       ; 1 / 255
Map_Far:
  dd        1.0e9                                               ; farther than any map
Map_Cell:
  dd        256.0                                               ; size of a cell of the grid

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Map_Line_Count
global Map_Lines
global Map_Sector_Count
global Map_Sectors
global Map_Side_Count
global Map_Sum                                                  ; accessible to other modules
global Map_Sides
global Map_Thing_Count
global Map_Things
global Map_Vertex_Count
  alignb    8                                                   ; addresses need multiples of 8
Map_Vertices:
  resq      1                                                   ; address of the vertices
Map_Sectors:
  resq      1                                                   ; address of the sectors
Map_Sides:
  resq      1                                                   ; address of the sides
Map_Lines:
  resq      1                                                   ; address of the lines
Map_Things:
  resq      1                                                   ; address of the things
Map_Vertex_Count:
  resd      1                                                   ; number of vertices
Map_Sector_Count:
  resd      1                                                   ; number of sectors
Map_Side_Count:
  resd      1                                                   ; number of sides
Map_Line_Count:
  resd      1                                                   ; number of lines
Map_Thing_Count:
  resd      1                                                   ; number of things
Map_Marker:
  resd      1                                                   ; lump with the name of the map
Map_Sum:
  resd      1                                                   ; number that depends on every byte of the map
