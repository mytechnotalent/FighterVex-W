;
; FILE: mesh.asm
;
; DESCRIPTION:
; FighterVex Map Surfaces. Turns a map into surfaces with four corners. Walls come
; from the lines. Floors and ceilings are cut into strips from south to north,
; which works for every shape, with holes and in many pieces, and needs no node
; builder. In the end all surfaces are sorted by texture.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern GridSector
extern Map_Line_Count
extern Map_Lines
extern Map_Sector_Count
extern Map_Sectors
extern Map_Sides
extern MapLineEnds
extern MapSideSector
extern MemAlloc
extern MemFree
extern MemRealloc
extern SwitchSide
extern Tex_Table

SURFACE_SIZE                  equ 4*Corner_size                 ; size of a surface with four corners
SENT_SIZE                     equ 6*Corner_size                 ; size of a surface as two triangles
FIRST_SURFACES                equ 4096                          ; room for surfaces at the start
MAX_SURFACES                  equ 0x400000                      ; most surfaces of a map

; One edge of a sector, from south to north (16 bytes)
struc Edge
  .x0:                  resd 1                                  ; X in the south
  .y0:                  resd 1                                  ; Y in the south
  .x1:                  resd 1                                  ; X in the north
  .y1:                  resd 1                                  ; Y in the north
endstruc

; One edge where it crosses a strip (16 bytes)
struc Cross
  .x0:                  resd 1                                  ; X at the south of the strip
  .x1:                  resd 1                                  ; X at the north of the strip
  .order:               resd 1                                  ; sum of both, sorts from west to east
  .pad:                 resd 1                                  ; keeps the size a power of 2
endstruc

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Adds the surface in Mesh_Corners to the list.
;
; @details Doubles the memory when it is full.
;
; @param   None
; @retval  None
;
Add_Surface:
.Add_Surface_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Add_Surface_Room:
  mov       eax, [Mesh_Count]                                   ; load number of surfaces
  cmp       eax, MAX_SURFACES                                   ; compare with the most surfaces
  jae       .Add_Surface_Pop_Registers                          ; branch if a broken map wants more
  cmp       eax, [Mesh_Room]                                    ; compare with the room
  jb        .Add_Surface_Copy                                   ; branch if there is room
  mov       edx, FIRST_SURFACES                                 ; load the first size
  add       eax, eax                                            ; double the number
  cmovz     eax, edx                                            ; take the first size if there are none
  mov       [rsp+32], eax                                       ; keep the new room
  imul      edx, eax, SURFACE_SIZE                              ; calculate the size in bytes
  mov       rcx, [Mesh_Surfaces]                                ; load address of the list
  call      MemRealloc                                          ; make it larger
  test      rax, rax                                            ; test the address
  jz        .Add_Surface_Pop_Registers                          ; branch if memory is full
  mov       [Mesh_Surfaces], rax                                ; store address of the list
  mov       eax, [rsp+32]                                       ; load the new room
  mov       [Mesh_Room], eax                                    ; store the new room
.Add_Surface_Copy:
  mov       eax, [Mesh_Count]                                   ; load number of surfaces
  inc       dword [Mesh_Count]                                  ; count the surface
  shl       rax, 7                                              ; multiply by the size of a surface
  add       rax, [Mesh_Surfaces]                                ; calculate address of the surface
  lea       rdx, [Mesh_Corners]                                 ; load address of the corners
  xor       ecx, ecx                                            ; start with the first bytes
.Add_Surface_Bytes:
  movaps    xmm0, [rdx+rcx]                                     ; load 16 bytes
  movups    [rax+rcx], xmm0                                     ; store 16 bytes
  add       ecx, 16                                             ; go to the next bytes
  cmp       ecx, SURFACE_SIZE                                   ; compare with the size
  jb        .Add_Surface_Bytes                                  ; branch until all are copied
.Add_Surface_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Sets texture and light of all four corners.
;
; @details The sky is lit by itself, so its light does not matter.
;
; @param   ecx  number of the texture
; @param   xmm0 light from 0 to 1
; @retval  None
;
Set_Look:
.Set_Look_Start:
  lea       rax, [Mesh_Corners]                                 ; load address of the corners
  mov       edx, 4                                              ; load number of corners
.Set_Look_Next:
  mov       [rax+Corner.texture], ecx                           ; store the texture
  movss     [rax+Corner.light], xmm0                            ; store the light
  add       rax, Corner_size                                    ; go to the next corner
  dec       edx                                                 ; count down
  jnz       .Set_Look_Next                                      ; branch until all are set
  ret                                                           ; return to caller

;
; @brief   Adds a piece of a wall.
;
; @details Mesh_Wall holds the ends of the wall and its offset. Pieces without
;          texture or height are left out.
;
; @param   ecx  number of the texture
; @param   xmm1 height of the top
; @param   xmm2 height of the bottom
; @param   xmm3 row of the texture at the top, in map units
; @retval  None
;
Add_Wall:
.Add_Wall_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Add_Wall_Check:
  test      ecx, ecx                                            ; test the texture
  jz        .Add_Wall_Pop_Registers                             ; branch if there is none
  comiss    xmm1, xmm2                                          ; compare top and bottom
  jbe       .Add_Wall_Pop_Registers                             ; branch if there is no height
  lea       r8, [Mesh_Corners]                                  ; load address of the corners
  mov       edx, ecx                                            ; copy the texture
  shl       edx, 5                                              ; multiply by the size of a texture
  lea       r9, [Tex_Table]                                     ; load address of the textures
  add       r9, rdx                                             ; calculate address of the texture
.Add_Wall_Rows:
  addss     xmm3, [Mesh_Wall_Row]                               ; add offset of the side
  movss     xmm4, xmm3                                          ; copy the row at the top
  addss     xmm4, xmm1                                          ; add the top
  subss     xmm4, xmm2                                          ; calculate the row at the bottom
  divss     xmm3, [r9+Texture.height]                           ; make repeats of the top row
  divss     xmm4, [r9+Texture.height]                           ; make repeats of the bottom row
  movss     [r8+Corner.v], xmm3                                 ; store row of the top right corner
  movss     [r8+Corner_size+Corner.v], xmm3                     ; store row of the top left corner
  movss     [r8+2*Corner_size+Corner.v], xmm4                   ; store row of the bottom left corner
  movss     [r8+3*Corner_size+Corner.v], xmm4                   ; store row of the bottom right corner
  movss     [r8+Corner.z], xmm1                                 ; store top on the right
  movss     [r8+Corner_size+Corner.z], xmm1                     ; store top on the left
  movss     [r8+2*Corner_size+Corner.z], xmm2                   ; store bottom on the left
  movss     [r8+3*Corner_size+Corner.z], xmm2                   ; store bottom on the right
.Add_Wall_Columns:
  movss     xmm3, [Mesh_Wall_Column]                            ; load column on the left
  movss     xmm4, xmm3                                          ; copy it
  addss     xmm4, [Mesh_Wall_Length]                            ; calculate column on the right
  divss     xmm3, [r9+Texture.width]                            ; make repeats of the left column
  divss     xmm4, [r9+Texture.width]                            ; make repeats of the right column
  movss     [r8+Corner.u], xmm4                                 ; store column of the top right corner
  movss     [r8+3*Corner_size+Corner.u], xmm4                   ; store column of the bottom right corner
  movss     [r8+Corner_size+Corner.u], xmm3                     ; store column of the top left corner
  movss     [r8+2*Corner_size+Corner.u], xmm3                   ; store column of the bottom left corner
.Add_Wall_Places:
  mov       rax, [Mesh_Wall_Right]                              ; load X and Y of the right end
  mov       [r8+Corner.x], rax                                  ; store them at the top
  mov       [r8+3*Corner_size+Corner.x], rax                    ; store them at the bottom
  mov       rax, [Mesh_Wall_Left]                               ; load X and Y of the left end
  mov       [r8+Corner_size+Corner.x], rax                      ; store them at the top
  mov       [r8+2*Corner_size+Corner.x], rax                    ; store them at the bottom
  movss     xmm0, [Mesh_Wall_Light]                             ; load the light
  call      Set_Look                                            ; set texture and light
  call      Add_Surface                                         ; add the surface
.Add_Wall_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Prepares a wall for its pieces.
;
; @details Walls along X are a little darker and walls along Y a little
;          brighter, so corners stay visible.
;
; @param   rcx  line
; @param   edx  0 for the right side, 1 for the left side
; @retval  None
;
Start_Wall:
.Start_Wall_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the line
  mov       esi, edx                                            ; keep the side
.Start_Wall_Ends:
  call      MapLineEnds                                         ; get both ends
  unpcklps  xmm0, xmm1                                          ; join X and Y of the start
  unpcklps  xmm2, xmm3                                          ; join X and Y of the end
  movaps    xmm4, xmm2                                          ; copy the end
  subps     xmm4, xmm0                                          ; calculate the way
  movlps    [Mesh_Wall_Left], xmm0                              ; seen from the right, the start is left
  movlps    [Mesh_Wall_Right], xmm2                             ; seen from the right, the end is right
  test      esi, esi                                            ; test the side
  jz        .Start_Wall_Length                                  ; branch if it is the right side
  movlps    [Mesh_Wall_Left], xmm2                              ; seen from the left, the end is left
  movlps    [Mesh_Wall_Right], xmm0                             ; seen from the left, the start is right
.Start_Wall_Length:
  xorps     xmm5, xmm5                                          ; load no change of the light
  movaps    xmm1, xmm4                                          ; copy the way
  shufps    xmm1, xmm1, 0x55                                    ; take the way along Y
  movss     xmm3, [Mesh_Contrast]                               ; load change of the light
  ucomiss   xmm4, xmm5                                          ; compare the way along X with zero
  jne       .Start_Wall_Dark                                    ; branch if the wall is not along Y
  addss     xmm5, xmm3                                          ; make it brighter
.Start_Wall_Dark:
  xorps     xmm2, xmm2                                          ; load zero
  ucomiss   xmm1, xmm2                                          ; compare the way along Y with zero
  jne       .Start_Wall_Square                                  ; branch if the wall is not along X
  subss     xmm5, xmm3                                          ; make it darker
.Start_Wall_Square:
  mulps     xmm4, xmm4                                          ; square both ways
  mulss     xmm1, xmm1                                          ; square the way along Y
  addss     xmm4, xmm1                                          ; add both squares
  sqrtss    xmm4, xmm4                                          ; calculate the length
  movss     [Mesh_Wall_Length], xmm4                            ; store the length
  movss     [Mesh_Wall_Light], xmm5                             ; store change of the light
.Start_Wall_Side:
  mov       ecx, [rbx+rsi*4+MapLine.front]                      ; load number of the side
  mov       eax, ecx                                            ; copy it
  shl       rax, 5                                              ; multiply by the size of a side
  add       rax, [Map_Sides]                                    ; calculate address of the side
  movss     xmm0, [rax+MapSide.x]                               ; load offset to the right
  movss     [Mesh_Wall_Column], xmm0                            ; store it
  movss     xmm0, [rax+MapSide.y]                               ; load offset to the bottom
  movss     [Mesh_Wall_Row], xmm0                               ; store it
  call      MapSideSector                                       ; get the sector
  movss     xmm0, [rax+MapSector.light]                         ; load its light
  addss     xmm0, [Mesh_Wall_Light]                             ; add the change
  movss     [Mesh_Wall_Light], xmm0                             ; store the light
.Start_Wall_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds the wall of a line without an opening.
;
; @details The texture hangs from the ceiling or stands on the floor.
;
; @param   rcx  line
; @param   rdx  side
; @param   r8   sector of the side
; @retval  None
;
Solid_Wall:
.Solid_Wall_Start:
  movss     xmm1, [r8+MapSector.ceiling]                        ; load the top
  movss     xmm2, [r8+MapSector.floor]                          ; load the bottom
  xorps     xmm3, xmm3                                          ; the texture starts at the top
  test      dword [rcx+MapLine.flags], LINE_LOWER_BOTTOM        ; test if it stands on the floor
  mov       ecx, [rdx+MapSide.middle]                           ; load the texture
  jz        .Solid_Wall_Add                                     ; branch if it hangs from the ceiling
  mov       eax, ecx                                            ; copy the texture
  shl       eax, 5                                              ; multiply by the size of a texture
  lea       r9, [Tex_Table]                                     ; load address of the textures
  movss     xmm3, [r9+rax+Texture.height]                       ; load height of the texture
  subss     xmm3, xmm1                                          ; subtract the top
  addss     xmm3, xmm2                                          ; add the bottom
.Solid_Wall_Add:
  jmp       Add_Wall                                            ; add the piece and return

;
; @brief   Adds the piece above an opening.
;
; @details Between two skies it becomes sky too, so that nothing behind it
;          shows.
;
; @param   rcx  line
; @param   rdx  side
; @param   r8   sector of the side
; @param   r9   sector behind the line
; @retval  None
;
Upper_Wall:
.Upper_Wall_Start:
  movss     xmm1, [r8+MapSector.ceiling]                        ; load the top
  movss     xmm2, [r9+MapSector.ceiling]                        ; load the bottom
  xorps     xmm3, xmm3                                          ; the texture starts at the top
  mov       r10d, [rcx+MapLine.flags]                           ; load the flags
  mov       ecx, [rdx+MapSide.upper]                            ; load the texture
  cmp       dword [r8+MapSector.ceiling_texture], TEXTURE_SKY   ; compare with the sky
  jne       .Upper_Wall_Row                                     ; branch if this ceiling is no sky
  cmp       dword [r9+MapSector.ceiling_texture], TEXTURE_SKY   ; compare with the sky
  jne       .Upper_Wall_Row                                     ; branch if the other one is no sky
  mov       ecx, TEXTURE_SKY                                    ; use the sky
.Upper_Wall_Row:
  test      r10d, LINE_UPPER_TOP                                ; test if it hangs from the ceiling
  jnz       .Upper_Wall_Add                                     ; branch if it does
  mov       eax, ecx                                            ; copy the texture
  shl       eax, 5                                              ; multiply by the size of a texture
  lea       r11, [Tex_Table]                                    ; load address of the textures
  movss     xmm3, [r11+rax+Texture.height]                      ; load height of the texture
  subss     xmm3, xmm1                                          ; subtract the top
  addss     xmm3, xmm2                                          ; add the bottom
.Upper_Wall_Add:
  jmp       Add_Wall                                            ; add the piece and return

;
; @brief   Adds the piece below an opening.
;
; @details It hangs from its own top, or lines up with the ceiling.
;
; @param   rcx  line
; @param   rdx  side
; @param   r8   sector of the side
; @param   r9   sector behind the line
; @retval  None
;
Lower_Wall:
.Lower_Wall_Start:
  movss     xmm1, [r9+MapSector.floor]                          ; load the top
  movss     xmm2, [r8+MapSector.floor]                          ; load the bottom
  xorps     xmm3, xmm3                                          ; the texture starts at the top
  test      dword [rcx+MapLine.flags], LINE_LOWER_BOTTOM        ; test if it lines up
  mov       ecx, [rdx+MapSide.lower]                            ; load the texture
  jz        .Lower_Wall_Add                                     ; branch if it does not
  movss     xmm3, [r8+MapSector.ceiling]                        ; load the ceiling
  subss     xmm3, xmm1                                          ; calculate the way down to the top
.Lower_Wall_Add:
  jmp       Add_Wall                                            ; add the piece and return

;
; @brief   Adds the piece in an opening, such as a grate.
;
; @details It never repeats from top to bottom, and is cut at the opening.
;
; @param   rcx  line
; @param   rdx  side
; @param   r8   sector of the side
; @param   r9   sector behind the line
; @retval  None
;
Middle_Wall:
.Middle_Wall_Start:
  movss     xmm1, [r8+MapSector.ceiling]                        ; load this ceiling
  minss     xmm1, [r9+MapSector.ceiling]                        ; take the lower one
  movss     xmm2, [r8+MapSector.floor]                          ; load this floor
  maxss     xmm2, [r9+MapSector.floor]                          ; take the higher one
  mov       r10d, [rcx+MapLine.flags]                           ; load the flags
  mov       ecx, [rdx+MapSide.middle]                           ; load the texture
  mov       eax, ecx                                            ; copy the texture
  shl       eax, 5                                              ; multiply by the size of a texture
  lea       r11, [Tex_Table]                                    ; load address of the textures
  movss     xmm4, [r11+rax+Texture.height]                      ; load height of the texture
  movss     xmm5, xmm1                                          ; the picture hangs from the top
  test      r10d, LINE_LOWER_BOTTOM                             ; test if it stands on the bottom
  jz        .Middle_Wall_Offset                                 ; branch if it hangs
  movss     xmm5, xmm2                                          ; load the bottom
  addss     xmm5, xmm4                                          ; calculate the top of the picture
.Middle_Wall_Offset:
  addss     xmm5, [rdx+MapSide.y]                               ; move the picture by its offset
  movss     xmm0, xmm5                                          ; copy the top of the picture
  subss     xmm0, xmm4                                          ; calculate its bottom
  minss     xmm1, xmm5                                          ; cut the top
  maxss     xmm2, xmm0                                          ; cut the bottom
  movss     xmm3, xmm5                                          ; load the top of the picture
  subss     xmm3, xmm1                                          ; calculate the first row that shows
  subss     xmm3, [rdx+MapSide.y]                               ; the offset is already in the place
  jmp       Add_Wall                                            ; add the piece and return

;
; @brief   Adds all pieces of one side of a line.
;
; @details Does nothing if the side does not exist.
;
; @param   rcx  line
; @param   edx  0 for the right side, 1 for the left side
; @retval  None
;
Side_Walls:
.Side_Walls_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the line
  mov       esi, edx                                            ; keep the side
.Side_Walls_Get:
  mov       ecx, [rbx+rsi*4+MapLine.front]                      ; load number of the side
  call      MapSideSector                                       ; get its sector
  test      rax, rax                                            ; test the sector
  jz        .Side_Walls_Pop_Registers                           ; branch if there is no side
  mov       rdi, rax                                            ; keep the sector
  mov       rcx, rbx                                            ; load the line
  mov       edx, esi                                            ; load the side
  call      Start_Wall                                          ; prepare the wall
  mov       eax, esi                                            ; copy the side
  xor       eax, 1                                              ; take the other one
  mov       ecx, [rbx+rax*4+MapLine.front]                      ; load number of the other side
  call      MapSideSector                                       ; get its sector
  mov       r12, rax                                            ; keep the other sector
  mov       eax, [rbx+rsi*4+MapLine.front]                      ; load number of the side
  shl       rax, 5                                              ; multiply by the size of a side
  add       rax, [Map_Sides]                                    ; calculate address of the side
  mov       rcx, rbx                                            ; load the line
  mov       rdx, rax                                            ; load the side
  mov       r8d, esi                                            ; load which side it is
  call      SwitchSide                                          ; get its look
  mov       rsi, rax                                            ; load the side
.Side_Walls_Solid:
  mov       rcx, rbx                                            ; load the line
  mov       rdx, rsi                                            ; load the side
  mov       r8, rdi                                             ; load the sector
  test      r12, r12                                            ; test for an opening
  jnz       .Side_Walls_Open                                    ; branch if there is one
  call      Solid_Wall                                          ; add the whole wall
  jmp       .Side_Walls_Pop_Registers                           ; branch to the end
.Side_Walls_Open:
  mov       r9, r12                                             ; load the other sector
  call      Upper_Wall                                          ; add the piece above
  mov       rcx, rbx                                            ; load the line
  mov       rdx, rsi                                            ; load the side
  mov       r8, rdi                                             ; load the sector
  mov       r9, r12                                             ; load the other sector
  call      Lower_Wall                                          ; add the piece below
  mov       rcx, rbx                                            ; load the line
  mov       rdx, rsi                                            ; load the side
  mov       r8, rdi                                             ; load the sector
  mov       r9, r12                                             ; load the other sector
  call      Middle_Wall                                         ; add the piece in the opening
.Side_Walls_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds a Y to the sorted list.
;
; @details A Y that is already there is left out.
;
; @param   xmm0 Y
; @retval  None
;
Add_Level:
.Add_Level_Start:
  mov       rdx, [Mesh_Levels]                                  ; load address of the list
  mov       ecx, [Mesh_Level_Count]                             ; load number of entries
  mov       eax, ecx                                            ; start behind the last one
.Add_Level_Find:
  test      eax, eax                                            ; test for the start of the list
  jz        .Add_Level_Move                                     ; branch if it belongs to the start
  movss     xmm1, [rdx+rax*4-4]                                 ; load the entry in front
  ucomiss   xmm1, xmm0                                          ; compare with Y
  je        .Add_Level_Return                                   ; branch if it is already there
  jb        .Add_Level_Move                                     ; branch if it belongs here
  dec       eax                                                 ; go to the entry in front
  jmp       .Add_Level_Find                                     ; repeat for this entry
.Add_Level_Move:
  cmp       ecx, eax                                            ; compare with the place
  jbe       .Add_Level_Store                                    ; branch if all are moved
  movss     xmm1, [rdx+rcx*4-4]                                 ; load the entry in front
  movss     [rdx+rcx*4], xmm1                                   ; move it to the back
  dec       ecx                                                 ; go to the entry in front
  jmp       .Add_Level_Move                                     ; repeat for this entry
.Add_Level_Store:
  movss     [rdx+rax*4], xmm0                                   ; store Y
  inc       dword [Mesh_Level_Count]                            ; count the entry
.Add_Level_Return:
  ret                                                           ; return to caller

;
; @brief   Collects the edges of a sector.
;
; @details Lines with the sector on both sides do not count. Edges from west to
;          east are not needed, because the strips end there anyway.
;
; @param   rcx  address of the sector
; @retval  None
;
Collect_Edges:
.Collect_Edges_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rdi, rcx                                            ; keep the sector
  call      GridSector                                          ; get its lines
  mov       rbx, rax                                            ; keep the first one
  mov       esi, ecx                                            ; keep their number
  mov       dword [Mesh_Edge_Count], 0                          ; start without edges
  mov       dword [Mesh_Level_Count], 0                         ; start without levels
.Collect_Edges_Next:
  sub       esi, 1                                              ; count down
  js        .Collect_Edges_Pop_Registers                        ; branch if all lines are done
  mov       rcx, [rbx]                                          ; load the line
  mov       ecx, [rcx+MapLine.front]                            ; load the right side
  call      MapSideSector                                       ; get its sector
  cmp       rax, rdi                                            ; compare with the wanted one
  sete      r12b                                                ; set if it belongs to the right side
  mov       rcx, [rbx]                                          ; load the line
  mov       ecx, [rcx+MapLine.back]                             ; load the left side
  call      MapSideSector                                       ; get its sector
  cmp       rax, rdi                                            ; compare with the wanted one
  sete      al                                                  ; set if it belongs to the left side
  mov       rcx, [rbx]                                          ; load the line
  add       rbx, 8                                              ; go to the next line
  cmp       al, r12b                                            ; compare both sides
  je        .Collect_Edges_Next                                 ; branch if none or both belong to it
  call      MapLineEnds                                         ; get both ends
  ucomiss   xmm1, xmm3                                          ; compare both Y
  je        .Collect_Edges_Next                                 ; branch if the edge goes from west to east
  jb        .Collect_Edges_Store                                ; branch if it goes to the north
  movaps    xmm4, xmm0                                          ; keep X of the start
  movaps    xmm5, xmm1                                          ; keep Y of the start
  movaps    xmm0, xmm2                                          ; start at the end
  movaps    xmm1, xmm3                                          ; start at the end
  movaps    xmm2, xmm4                                          ; end at the start
  movaps    xmm3, xmm5                                          ; end at the start
.Collect_Edges_Store:
  mov       eax, [Mesh_Edge_Count]                              ; load number of edges
  inc       dword [Mesh_Edge_Count]                             ; count the edge
  shl       rax, 4                                              ; multiply by the size of an edge
  add       rax, [Mesh_Edges]                                   ; calculate address of the edge
  movss     [rax+Edge.x0], xmm0                                 ; store X in the south
  movss     [rax+Edge.y0], xmm1                                 ; store Y in the south
  movss     [rax+Edge.x1], xmm2                                 ; store X in the north
  movss     [rax+Edge.y1], xmm3                                 ; store Y in the north
  movaps    xmm0, xmm1                                          ; load Y in the south
  movss     [rsp+32], xmm3                                      ; keep Y in the north
  call      Add_Level                                           ; add it to the list
  movss     xmm0, [rsp+32]                                      ; load Y in the north
  call      Add_Level                                           ; add it to the list
  jmp       .Collect_Edges_Next                                 ; repeat for the next line
.Collect_Edges_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds all edges that cross a strip, sorted from west to east.
;
; @details Two sectors calculate the same edge in the same way, so their floors
;          meet without a gap.
;
; @param   xmm0 Y of the south
; @param   xmm1 Y of the north
; @retval  None
;
Cross_Strip:
.Cross_Strip_Start:
  mov       r8, [Mesh_Edges]                                    ; load the first edge
  mov       r9d, [Mesh_Edge_Count]                              ; load number of edges
  mov       r10, [Mesh_Crosses]                                 ; load address of the result
  xor       r11d, r11d                                          ; start without a crossing
.Cross_Strip_Next:
  sub       r9d, 1                                              ; count down
  js        .Cross_Strip_Return                                 ; branch if all edges are done
  mov       rcx, r8                                             ; copy address of the edge
  add       r8, Edge_size                                       ; go to the next edge
  comiss    xmm0, [rcx+Edge.y0]                                 ; compare south of strip and edge
  jb        .Cross_Strip_Next                                   ; branch if the edge starts later
  comiss    xmm1, [rcx+Edge.y1]                                 ; compare north of strip and edge
  ja        .Cross_Strip_Next                                   ; branch if the edge ends earlier
  movss     xmm2, [rcx+Edge.x1]                                 ; load X in the north
  subss     xmm2, [rcx+Edge.x0]                                 ; calculate way along X
  movss     xmm3, [rcx+Edge.y1]                                 ; load Y in the north
  subss     xmm3, [rcx+Edge.y0]                                 ; calculate way along Y
  movss     xmm4, xmm0                                          ; load south of the strip
  subss     xmm4, [rcx+Edge.y0]                                 ; calculate the way on the edge
  divss     xmm4, xmm3                                          ; make a part of it
  mulss     xmm4, xmm2                                          ; calculate the way along X
  addss     xmm4, [rcx+Edge.x0]                                 ; calculate X at the south
  movss     xmm5, xmm1                                          ; load north of the strip
  subss     xmm5, [rcx+Edge.y0]                                 ; calculate the way on the edge
  divss     xmm5, xmm3                                          ; make a part of it
  mulss     xmm5, xmm2                                          ; calculate the way along X
  addss     xmm5, [rcx+Edge.x0]                                 ; calculate X at the north
  movss     xmm3, xmm4                                          ; copy X at the south
  addss     xmm3, xmm5                                          ; add X at the north
  mov       eax, r11d                                           ; start behind the last crossing
  inc       r11d                                                ; count the crossing
.Cross_Strip_Sort:
  mov       edx, eax                                            ; copy the place
  shl       rdx, 4                                              ; multiply by the size of a crossing
  add       rdx, r10                                            ; calculate the address
  test      eax, eax                                            ; test for the start of the list
  jz        .Cross_Strip_Store                                  ; branch if it belongs to the start
  comiss    xmm3, [rdx-Cross_size+Cross.order]                  ; compare with the one in front
  jae       .Cross_Strip_Store                                  ; branch if it belongs here
  movups    xmm2, [rdx-Cross_size]                              ; load the one in front
  movups    [rdx], xmm2                                         ; move it to the back
  dec       eax                                                 ; go to the one in front
  jmp       .Cross_Strip_Sort                                   ; repeat for this place
.Cross_Strip_Store:
  movss     [rdx+Cross.x0], xmm4                                ; store X at the south
  movss     [rdx+Cross.x1], xmm5                                ; store X at the north
  movss     [rdx+Cross.order], xmm3                             ; store the order
  jmp       .Cross_Strip_Next                                   ; repeat for the next edge
.Cross_Strip_Return:
  mov       [Mesh_Cross_Count], r11d                            ; store number of crossings
  ret                                                           ; return to caller

;
; @brief   Adds one piece of a floor or a ceiling.
;
; @details The texture is fixed to the map, so it goes on in the next sector.
;
; @param   ecx  number of the texture
; @param   xmm1 height
; @param   xmm2 light
; @retval  None
;
Add_Flat:
.Add_Flat_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Add_Flat_Check:
  test      ecx, ecx                                            ; test the texture
  jz        .Add_Flat_Pop_Registers                             ; branch if there is none
  lea       r8, [Mesh_Corners]                                  ; load address of the corners
  mov       eax, ecx                                            ; copy the texture
  shl       eax, 5                                              ; multiply by the size of a texture
  lea       r9, [Tex_Table]                                     ; load address of the textures
  add       r9, rax                                             ; calculate address of the texture
  mov       edx, 4                                              ; load number of corners
.Add_Flat_Corner:
  movss     [r8+Corner.z], xmm1                                 ; store the height
  movss     xmm0, [r8+Corner.x]                                 ; load X
  divss     xmm0, [r9+Texture.width]                            ; make repeats of it
  movss     [r8+Corner.u], xmm0                                 ; store the column
  xorps     xmm0, xmm0                                          ; load zero
  subss     xmm0, [r8+Corner.y]                                 ; load Y from north to south
  divss     xmm0, [r9+Texture.height]                           ; make repeats of it
  movss     [r8+Corner.v], xmm0                                 ; store the row
  add       r8, Corner_size                                     ; go to the next corner
  dec       edx                                                 ; count down
  jnz       .Add_Flat_Corner                                    ; branch until all are done
  movss     xmm0, xmm2                                          ; load the light
  call      Set_Look                                            ; set texture and light
  call      Add_Surface                                         ; add the surface
.Add_Flat_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Adds floor and ceiling of one strip.
;
; @details Between the first and the second crossing is the sector, then comes
;          a gap, then the sector again.
;
; @param   rcx  sector
; @param   xmm0 Y of the south
; @param   xmm1 Y of the north
; @retval  None
;
Add_Strip:
.Add_Strip_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the sector
  movss     [Mesh_Corners+Corner.y], xmm0                       ; store south of the first corner
  movss     [Mesh_Corners+Corner_size+Corner.y], xmm0           ; store south of the second corner
  movss     [Mesh_Corners+2*Corner_size+Corner.y], xmm1         ; store north of the third corner
  movss     [Mesh_Corners+3*Corner_size+Corner.y], xmm1         ; store north of the last corner
.Add_Strip_Find:
  call      Cross_Strip                                         ; find the crossings
  mov       rsi, [Mesh_Crosses]                                 ; load the first one
  mov       edi, [Mesh_Cross_Count]                             ; load their number
.Add_Strip_Next:
  sub       edi, 2                                              ; take two of them
  js        .Add_Strip_Pop_Registers                            ; branch if none are left
  mov       eax, [rsi+Cross.x0]                                 ; load X in the southwest
  mov       [Mesh_Corners+Corner.x], eax                        ; store the first corner
  mov       eax, [rsi+Cross_size+Cross.x0]                      ; load X in the southeast
  mov       [Mesh_Corners+Corner_size+Corner.x], eax            ; store the second corner
  mov       eax, [rsi+Cross_size+Cross.x1]                      ; load X in the northeast
  mov       [Mesh_Corners+2*Corner_size+Corner.x], eax          ; store the third corner
  mov       eax, [rsi+Cross.x1]                                 ; load X in the northwest
  mov       [Mesh_Corners+3*Corner_size+Corner.x], eax          ; store the last corner
  add       rsi, 2*Cross_size                                   ; go to the next two
  mov       ecx, [rbx+MapSector.floor_texture]                  ; load texture of the floor
  movss     xmm1, [rbx+MapSector.floor]                         ; load height of the floor
  movss     xmm2, [rbx+MapSector.light]                         ; load the light
  call      Add_Flat                                            ; add the floor
  mov       rax, [Mesh_Corners+Corner.x]                        ; load X and Y of the first corner
  mov       rcx, [Mesh_Corners+Corner_size+Corner.x]            ; load X and Y of the second corner
  mov       [Mesh_Corners+Corner.x], rcx                        ; turn the surface, so it faces down
  mov       [Mesh_Corners+Corner_size+Corner.x], rax            ; store the other end
  mov       rax, [Mesh_Corners+2*Corner_size+Corner.x]          ; load X and Y of the third corner
  mov       rcx, [Mesh_Corners+3*Corner_size+Corner.x]          ; load X and Y of the last corner
  mov       [Mesh_Corners+2*Corner_size+Corner.x], rcx          ; turn this side too
  mov       [Mesh_Corners+3*Corner_size+Corner.x], rax          ; store the other end
  mov       ecx, [rbx+MapSector.ceiling_texture]                ; load texture of the ceiling
  movss     xmm1, [rbx+MapSector.ceiling]                       ; load height of the ceiling
  movss     xmm2, [rbx+MapSector.light]                         ; load the light
  call      Add_Flat                                            ; add the ceiling
  jmp       .Add_Strip_Next                                     ; repeat for the next two
.Add_Strip_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds floor and ceiling of a sector.
;
; @details Every height where an edge ends starts a new strip.
;
; @param   rcx  sector
; @retval  None
;
Add_Sector:
.Add_Sector_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the sector
.Add_Sector_Collect:
  call      Collect_Edges                                       ; collect the edges
  xor       esi, esi                                            ; start with the first strip
.Add_Sector_Next:
  inc       esi                                                 ; go to the next level
  cmp       esi, [Mesh_Level_Count]                             ; compare with the number of levels
  jge       .Add_Sector_Pop_Registers                           ; branch if all strips are done
  mov       rax, [Mesh_Levels]                                  ; load address of the levels
  movss     xmm0, [rax+rsi*4-4]                                 ; load Y of the south
  movss     xmm1, [rax+rsi*4]                                   ; load Y of the north
  mov       rcx, rbx                                            ; load the sector
  call      Add_Strip                                           ; add the strip
  jmp       .Add_Sector_Next                                    ; repeat for the next strip
.Add_Sector_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Gets the memory for the work on floors.
;
; @details No sector can have more edges than the map has lines.
;
; @param   None
; @retval  eax  1 if there is memory, else 0
;
Get_Memory:
.Get_Memory_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, [Map_Line_Count]                               ; load number of lines
  inc       ebx                                                 ; one more, so it is never empty
  shl       ebx, 4                                              ; multiply by the size of an edge
.Get_Memory_Get:
  mov       ecx, ebx                                            ; load the size
  call      MemAlloc                                            ; get memory for the edges
  mov       [Mesh_Edges], rax                                   ; store the address
  mov       ecx, ebx                                            ; load the size
  call      MemAlloc                                            ; get memory for the crossings
  mov       [Mesh_Crosses], rax                                 ; store the address
  mov       ecx, ebx                                            ; load the size, two levels need 8 bytes
  call      MemAlloc                                            ; get memory for the levels
  mov       [Mesh_Levels], rax                                  ; store the address
  xor       ecx, ecx                                            ; load zero
  cmp       [Mesh_Edges], rcx                                   ; test the edges
  setne     al                                                  ; set if there is memory
  cmp       [Mesh_Crosses], rcx                                 ; test the crossings
  setne     dl                                                  ; set if there is memory
  and       al, dl                                              ; join both results
  cmp       [Mesh_Levels], rcx                                  ; test the levels
  setne     dl                                                  ; set if there is memory
  and       al, dl                                              ; join all results
  movzx     eax, al                                             ; keep the result byte only
.Get_Memory_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tests if the walls of a line can change.
;
; @details They do if a lift or a door is on one of its sides.
;
; @param   rcx  line
; @retval  eax  1 if they do, else 0
;
Line_Moves:
.Line_Moves_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the line
  test      dword [rbx+MapLine.look], LOOK_SWITCH               ; test for a switch
  jnz       .Line_Moves_Yes                                     ; branch if it can change
  mov       ecx, [rbx+MapLine.back]                             ; load the back side
  call      MapSideSector                                       ; get its sector
  test      rax, rax                                            ; test the sector
  jz        .Line_Moves_Front                                   ; branch if there is none
  cmp       dword [rax+MapSector.moves], 0                      ; test if it moves
  jne       .Line_Moves_Yes                                     ; branch if it does
.Line_Moves_Front:
  mov       ecx, [rbx+MapLine.front]                            ; load the right side
  call      MapSideSector                                       ; get its sector
  mov       eax, [rax+MapSector.moves]                          ; load if it moves
  jmp       .Line_Moves_Pop_Registers                           ; branch to the end
.Line_Moves_Yes:
  mov       eax, 1                                              ; load result, it moves
.Line_Moves_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Makes all surfaces of the map.
;
; @details The list is in Mesh_Surfaces, in the order of sectors and lines.
;          Lifts and doors are kept apart, because their surfaces change.
;
; @param   ecx  0 for all that stands still, 1 for lifts and doors
; @retval  eax  number of surfaces
;
global MeshBuild
MeshBuild:
.MeshBuild_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       edi, ecx                                            ; keep which surfaces are wanted
  mov       dword [Mesh_Count], 0                               ; start without surfaces
.MeshBuild_Sectors:
  call      Get_Memory                                          ; get memory for the work
  test      eax, eax                                            ; test result
  jz        .MeshBuild_Release                                  ; branch if memory is full
  mov       rbx, [Map_Sectors]                                  ; load the first sector
  mov       esi, [Map_Sector_Count]                             ; load number of sectors
.MeshBuild_Sector:
  sub       esi, 1                                              ; count down
  js        .MeshBuild_Lines                                    ; branch if all sectors are done
  cmp       [rbx+MapSector.moves], edi                          ; test if the sector is wanted
  jne       .MeshBuild_Skip                                     ; branch if it is not
  mov       rcx, rbx                                            ; load the sector
  call      Add_Sector                                          ; add floor and ceiling
.MeshBuild_Skip:
  add       rbx, MapSector_size                                 ; go to the next sector
  jmp       .MeshBuild_Sector                                   ; repeat for the next sector
.MeshBuild_Lines:
  mov       rbx, [Map_Lines]                                    ; load the first line
  mov       esi, [Map_Line_Count]                               ; load number of lines
.MeshBuild_Line:
  sub       esi, 1                                              ; count down
  js        .MeshBuild_Release                                  ; branch if all lines are done
  mov       rcx, rbx                                            ; load the line
  call      Line_Moves                                          ; test if it changes
  cmp       eax, edi                                            ; compare with what is wanted
  jne       .MeshBuild_Next                                     ; branch if it is not
  mov       rcx, rbx                                            ; load the line
  xor       edx, edx                                            ; take the right side
  call      Side_Walls                                          ; add its walls
  mov       rcx, rbx                                            ; load the line
  mov       edx, 1                                              ; take the left side
  call      Side_Walls                                          ; add its walls
.MeshBuild_Next:
  add       rbx, MapLine_size                                   ; go to the next line
  jmp       .MeshBuild_Line                                     ; repeat for the next line
.MeshBuild_Release:
  mov       rcx, [Mesh_Edges]                                   ; load the edges
  call      MemFree                                             ; release them
  mov       rcx, [Mesh_Crosses]                                 ; load the crossings
  call      MemFree                                             ; release them
  mov       rcx, [Mesh_Levels]                                  ; load the levels
  call      MemFree                                             ; release them
  mov       eax, [Mesh_Count]                                   ; load number of surfaces
.MeshBuild_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Sorts the surfaces by texture and makes triangles of them.
;
; @details Counts how many surfaces each texture has, so each surface knows its
;          place at once. Mesh_First holds the first corner of each texture, and
;          the entry behind it holds the end.
;
; @param   None
; @retval  rax  address of the corners, the caller releases it, or 0
;
global MeshSort
MeshSort:
.MeshSort_Push_Registers:
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 40                                             ; reserve shadow space
.MeshSort_Memory:
  mov       ecx, [Mesh_Count]                                   ; load number of surfaces
  inc       ecx                                                 ; one more, so it is never empty
  imul      ecx, SENT_SIZE                                      ; calculate the size
  call      MemAlloc                                            ; get the memory
  test      rax, rax                                            ; test the address
  jz        .MeshSort_Pop_Registers                             ; branch if memory is full
  lea       rdx, [Mesh_First]                                   ; load address of the counters
  xor       ecx, ecx                                            ; start with the first one
.MeshSort_Clear:
  mov       dword [rdx+rcx*4], 0                                ; clear the counter
  inc       ecx                                                 ; go to the next one
  cmp       ecx, MAX_TEXTURES+2                                 ; compare with the number of counters
  jb        .MeshSort_Clear                                     ; branch until all are clear
.MeshSort_Count:
  mov       rsi, [Mesh_Surfaces]                                ; load the first surface
  mov       ecx, [Mesh_Count]                                   ; load number of surfaces
.MeshSort_Count_Next:
  sub       ecx, 1                                              ; count down
  js        .MeshSort_Add                                       ; branch if all are counted
  mov       edi, [rsi+Corner.texture]                           ; load the texture
  add       dword [rdx+rdi*4+8], 6                              ; count six corners, two places later
  add       rsi, SURFACE_SIZE                                   ; go to the next surface
  jmp       .MeshSort_Count_Next                                ; repeat for the next surface
.MeshSort_Add:
  mov       ecx, 1                                              ; start with the second counter
.MeshSort_Add_Next:
  mov       r8d, [rdx+rcx*4-4]                                  ; load the sum so far
  add       [rdx+rcx*4], r8d                                    ; add it to the counter
  inc       ecx                                                 ; go to the next one
  cmp       ecx, MAX_TEXTURES+2                                 ; compare with the number of counters
  jb        .MeshSort_Add_Next                                  ; branch until all are added
.MeshSort_Place:
  mov       rsi, [Mesh_Surfaces]                                ; load the first surface
  mov       r9d, [Mesh_Count]                                   ; load number of surfaces
.MeshSort_Place_Next:
  sub       r9d, 1                                              ; count down
  js        .MeshSort_Pop_Registers                             ; branch if all are placed
  mov       edi, [rsi+Corner.texture]                           ; load the texture
  mov       r8d, [rdx+rdi*4+4]                                  ; load place of the next corner
  add       dword [rdx+rdi*4+4], 6                              ; go behind this surface
  shl       r8, 5                                               ; multiply by the size of a corner
  add       r8, rax                                             ; calculate the address
  lea       r10, [Mesh_Order]                                   ; load order of the corners
  xor       ecx, ecx                                            ; start with the first corner
.MeshSort_Corner:
  movzx     r11d, byte [r10+rcx]                                ; load place of the corner in the surface
  movups    xmm0, [rsi+r11]                                     ; load the first half
  movups    xmm1, [rsi+r11+16]                                  ; load the second half
  movups    [r8], xmm0                                          ; store the first half
  movups    [r8+16], xmm1                                       ; store the second half
  add       r8, Corner_size                                     ; go to the next corner
  inc       ecx                                                 ; count the corner
  cmp       ecx, 6                                              ; compare with two triangles
  jb        .MeshSort_Corner                                    ; branch until both are done
  add       rsi, SURFACE_SIZE                                   ; go to the next surface
  jmp       .MeshSort_Place_Next                                ; repeat for the next surface
.MeshSort_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Mesh_Contrast:
  dd        0.0627451                                           ; 16 of 255 steps of light

Mesh_Order:
  db        0, Corner_size, 2*Corner_size                       ; first triangle
  db        0, 2*Corner_size, 3*Corner_size                     ; second triangle

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Mesh_Count
global Mesh_First
global Mesh_Surfaces
  alignb    16                                                  ; corners are copied 16 bytes at once
Mesh_Corners:
  resb      SURFACE_SIZE                                        ; surface that is made now
Mesh_Wall_Left:
  resq      1                                                   ; X and Y of the left end
Mesh_Wall_Right:
  resq      1                                                   ; X and Y of the right end
Mesh_Surfaces:
  resq      1                                                   ; all surfaces
Mesh_Edges:
  resq      1                                                   ; edges of a sector
Mesh_Crosses:
  resq      1                                                   ; edges that cross a strip
Mesh_Levels:
  resq      1                                                   ; Y of all strips
Mesh_Wall_Length:
  resd      1                                                   ; length of the wall
Mesh_Wall_Light:
  resd      1                                                   ; light of the wall
Mesh_Wall_Column:
  resd      1                                                   ; texture offset to the right
Mesh_Wall_Row:
  resd      1                                                   ; texture offset to the bottom
Mesh_Count:
  resd      1                                                   ; number of surfaces
Mesh_Room:
  resd      1                                                   ; surfaces that fit into the memory
Mesh_Edge_Count:
  resd      1                                                   ; number of edges
Mesh_Cross_Count:
  resd      1                                                   ; number of crossings
Mesh_Level_Count:
  resd      1                                                   ; number of levels
Mesh_First:
  resd      MAX_TEXTURES+2                                      ; first corner of each texture
