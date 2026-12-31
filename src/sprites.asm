;
; FILE: sprites.asm
;
; DESCRIPTION:
; FighterVex Sprites. Collects all flat pictures of one frame: things on the map that
; always face the player, and the weapon in front of the eyes. The view draws
; them together, so they have the same light and the same smooth edges.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern Player_View
extern Tex_Table
extern TexFind
extern View_Zoom

RIGHT                         equ 12                            ; place of the axis to the right behind the eye
UP                            equ 24                            ; place of the axis upward behind the eye
FORWARD                       equ 36                            ; place of the axis forward behind the eye

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Forgets all sprites.
;
; @details Must run once per frame, before the first sprite.
;
; @param   None
; @retval  None
;
global SpriteClear
SpriteClear:
.SpriteClear_Start:
  mov       dword [Sprite_Count], 0                             ; no sprites are left
  mov       dword [Sprite_Screen_Count], 0                      ; none of them is on the screen
  ret                                                           ; return to caller

;
; @brief   Adds the two triangles of a sprite.
;
; @details Sprite_Start is the upper left corner. Sprite_Right and Sprite_Down
;          lead to the other corners.
;
; @param   ecx  number of the texture
; @param   xmm1 light from 0 to 1
; @retval  None
;
Add_Quad:
.Add_Quad_Start:
  mov       eax, [Sprite_Count]                                 ; load number of sprites
  cmp       eax, MAX_SPRITES                                    ; compare with the most sprites
  jae       .Add_Quad_Return                                    ; branch if the list is full
  inc       dword [Sprite_Count]                                ; count the sprite
  lea       rdx, [Sprite_Textures]                              ; load address of the textures
  mov       [rdx+rax*4], ecx                                    ; store the texture
  imul      eax, eax, SPRITE_CORNERS*Corner_size                ; calculate place of the corners
  lea       r8, [Sprite_Corners]                                ; load address of the corners
  add       r8, rax                                             ; calculate address of the first one
  lea       r9, [Sprite_Order]                                  ; load order of the corners
  mov       r10d, SPRITE_CORNERS                                ; load number of corners
  movups    xmm2, [Sprite_Start]                                ; load the upper left corner
  movups    xmm3, [Sprite_Right]                                ; load the way to the right
  movups    xmm4, [Sprite_Down]                                 ; load the way down
.Add_Quad_Corner:
  movss     xmm0, [r9]                                          ; load part of the way to the right
  movss     xmm5, [r9+4]                                        ; load part of the way down
  movss     [r8+Corner.light], xmm1                             ; store the light
  mov       [r8+Corner.texture], ecx                            ; store the texture
  shufps    xmm0, xmm0, 0                                       ; use it for all axes
  shufps    xmm5, xmm5, 0                                       ; use it for all axes
  mulps     xmm0, xmm3                                          ; calculate the way to the right
  mulps     xmm5, xmm4                                          ; calculate the way down
  addps     xmm0, xmm5                                          ; add both ways
  addps     xmm0, xmm2                                          ; add the upper left corner
  movlps    [r8+Corner.x], xmm0                                 ; store X and Y
  shufps    xmm0, xmm0, 0xAA                                    ; take the height
  movss     [r8+Corner.z], xmm0                                 ; store the height
  mov       rax, [r9]                                           ; load both parts
  mov       [r8+Corner.u], rax                                  ; they are the place in the texture too
  add       r8, Corner_size                                     ; go to the next corner
  add       r9, 8                                               ; go to the next parts
  dec       r10d                                                ; count down
  jnz       .Add_Quad_Corner                                    ; branch until all are done
.Add_Quad_Return:
  ret                                                           ; return to caller

;
; @brief   Finds the picture of a sprite.
;
; @details It is loaded the first time.
;
; @param   rcx  address of the name, eight letters
; @retval  eax  number of the texture, or 0
; @retval  r9   address of the texture
;
Find_Sprite:
.Find_Sprite_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Find_Sprite_Find:
  mov       edx, KIND_SPRITE                                    ; ask for a sprite
  call      TexFind                                             ; find the picture
  mov       ecx, eax                                            ; copy the number
  shl       ecx, 5                                              ; multiply by the size of a texture
  lea       r9, [Tex_Table]                                     ; load address of the table
  add       r9, rcx                                             ; calculate address of the texture
.Find_Sprite_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tests if a place can be on the screen.
;
; @details Needs no stack and keeps all registers but rax, xmm0 and xmm1.
;
; @param   rdx  address of the place
; @retval  eax  1 if it is in front of the eyes and not too far, else 0
;
Is_Seen:
.Is_Seen_Start:
  lea       rax, [Player_View]                                  ; load the eyes
  movss     xmm0, [rdx]                                         ; load X of the place
  subss     xmm0, [rax]                                         ; calculate the way from the eyes
  mulss     xmm0, [rax+FORWARD]                                 ; multiply by the direction
  movss     xmm1, [rdx+4]                                       ; load Y of the place
  subss     xmm1, [rax+4]                                       ; calculate the way from the eyes
  mulss     xmm1, [rax+FORWARD+4]                               ; multiply by the direction
  addss     xmm0, xmm1                                          ; calculate how far it is in front
  xor       eax, eax                                            ; load result, not seen
  comiss    xmm0, [Sprite_Behind]                               ; compare with the back
  jb        .Is_Seen_Return                                     ; branch if it is behind the eyes
  comiss    xmm0, [Sprite_Far]                                  ; compare with the farthest place
  setbe     al                                                  ; set 1 if it is near enough
.Is_Seen_Return:
  ret                                                           ; return to caller

;
; @brief   Adds a picture on the map.
;
; @details The picture always faces the player and stands upright.
;
; @param   ecx  texture, or the negative number to turn it around
; @param   rdx  address of the place
; @param   r8d  SPRITE_STANDS or SPRITE_FLOATS
; @param   xmm3 light
; @retval  None
;
global SpriteShow
SpriteShow:
.SpriteShow_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
  test      ecx, ecx                                            ; test the texture
  jz        .SpriteShow_Pop_Registers                           ; branch if there is none
  call      Is_Seen                                             ; test the place
  test      eax, eax                                            ; test the result
  jz        .SpriteShow_Pop_Registers                           ; branch if it is not on the screen
  movups    xmm5, [Player_View+RIGHT]                           ; load the way to the right
  test      ecx, ecx                                            ; test the sign
  jns       .SpriteShow_Height                                  ; branch if it is not turned around
  neg       ecx                                                 ; make the number positive
  xorps     xmm0, xmm0                                          ; load 0
  subps     xmm0, xmm5                                          ; turn the way around
  movaps    xmm5, xmm0                                          ; use it
.SpriteShow_Height:
  mov       eax, ecx                                            ; load the texture
  shl       eax, 5                                              ; multiply by the size of a texture
  lea       r9, [Tex_Table]                                     ; load the table
  add       r9, rax                                             ; go to the texture
  movss     xmm4, [r9+Texture.top]                              ; load the way from the place to the top
  test      r8d, r8d                                            ; test how it stands
  jz        .SpriteShow_Corner                                  ; branch if it floats
  maxss     xmm4, [r9+Texture.height]                           ; do not sink into the floor
.SpriteShow_Corner:
  movss     xmm0, [r9+Texture.left]                             ; load the way to the left edge
  shufps    xmm0, xmm0, 0                                       ; copy it to all places
  mulps     xmm0, xmm5                                          ; calculate the way on the map
  movss     xmm1, [rdx]                                         ; load X
  subss     xmm1, xmm0                                          ; go to the left edge
  movss     [Sprite_Start], xmm1                                ; store X
  shufps    xmm0, xmm0, 0x55                                    ; load Y of the way
  movss     xmm1, [rdx+4]                                       ; load Y
  subss     xmm1, xmm0                                          ; go to the left edge
  movss     [Sprite_Start+4], xmm1                              ; store Y
  addss     xmm4, [rdx+8]                                       ; calculate the height of the top
  movss     [Sprite_Start+8], xmm4                              ; store it
.SpriteShow_Ways:
  movss     xmm1, [r9+Texture.width]                            ; load the width
  shufps    xmm1, xmm1, 0                                       ; copy it to all places
  mulps     xmm5, xmm1                                          ; calculate the upper edge
  movups    [Sprite_Right], xmm5                                ; store it
  xorps     xmm0, xmm0                                          ; load 0
  movups    [Sprite_Down], xmm0                                 ; clear the left edge
  subss     xmm0, [r9+Texture.height]                           ; load the height downward
  movss     [Sprite_Down+8], xmm0                               ; store it
  movss     xmm1, xmm3                                          ; load the light
  call      Add_Quad                                            ; add the triangles
.SpriteShow_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Adds a sprite on the map by its name.
;
; @details None.
;
; @param   rcx  address of the name
; @param   rdx  address of the place
; @param   r8d  SPRITE_STANDS or SPRITE_FLOATS
; @param   xmm3 light
; @retval  None
;
global SpriteAdd
SpriteAdd:
.light                        equ 32                            ; place of the light
.SpriteAdd_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rdx                                            ; keep the place
  mov       esi, r8d                                            ; keep how it stands
  movss     [rsp+.light], xmm3                                  ; keep the light
  call      Is_Seen                                             ; test the place
  test      eax, eax                                            ; test the result
  jz        .SpriteAdd_Pop_Registers                            ; branch if it is not on the screen
  mov       edx, KIND_SPRITE                                    ; load kind of a sprite
  call      TexFind                                             ; find the texture
  mov       ecx, eax                                            ; load the texture
  mov       rdx, rbx                                            ; load the place
  mov       r8d, esi                                            ; load how it stands
  movss     xmm3, [rsp+.light]                                  ; load the light
  call      SpriteShow                                          ; show it
.SpriteAdd_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds a sprite on the screen, such as a weapon.
;
; @details Weapons are painted for a screen of 320 x 200 with pixels that are a
;          little higher than wide. The sprite is put in front of the eyes, so
;          it fits every screen.
;
; @param   rcx  address of the name, eight letters
; @param   xmm1 way to the right in old pixels
; @param   xmm2 way down in old pixels
; @param   xmm3 light from 0 to 1
; @retval  None
;
global SpriteScreen
SpriteScreen:
.x                            equ 32                            ; place of the way to the right
.y                            equ 36                            ; place of the way down
.light                        equ 40                            ; place of the light
.SpriteScreen_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
  movss     [rsp+.x], xmm1                                      ; keep the way to the right
  movss     [rsp+.y], xmm2                                      ; keep the way down
  movss     [rsp+.light], xmm3                                  ; keep the light
.SpriteScreen_Find:
  call      Find_Sprite                                         ; find the picture
  test      eax, eax                                            ; test the picture
  jz        .SpriteScreen_Pop_Registers                         ; branch if there is none
  lea       r8, [Player_View]                                   ; load the view
.SpriteScreen_Unit:
  movss     xmm5, [Sprite_Distance]                             ; load distance from the eyes
  divss     xmm5, [View_Zoom]                                   ; calculate half the height of the view there
  movss     xmm4, xmm5                                          ; copy it
  divss     xmm4, [Sprite_Half_Width]                           ; calculate width of an old pixel
  movss     xmm3, xmm5                                          ; copy it
  divss     xmm3, [Sprite_Half_Height]                          ; calculate height of an old pixel
  shufps    xmm4, xmm4, 0                                       ; use it for all axes
  shufps    xmm3, xmm3, 0                                       ; use it for all axes
  movups    xmm0, [r8+RIGHT]                                    ; load the axis to the right
  mulps     xmm4, xmm0                                          ; calculate one pixel to the right
  movups    xmm0, [r8+UP]                                       ; load the axis upward
  mulps     xmm3, xmm0                                          ; calculate one pixel upward
.SpriteScreen_Corner:
  movss     xmm0, [rsp+.x]                                      ; load the way to the right
  subss     xmm0, [r9+Texture.left]                             ; add place of the sprite
  subss     xmm0, [Sprite_Middle_X]                             ; count from the middle of the screen
  shufps    xmm0, xmm0, 0                                       ; use it for all axes
  mulps     xmm0, xmm4                                          ; calculate the way to the right
  movss     xmm1, [Sprite_Middle_Y]                             ; load the middle of the screen
  subss     xmm1, [rsp+.y]                                      ; subtract the way down
  addss     xmm1, [r9+Texture.top]                              ; add place of the sprite
  shufps    xmm1, xmm1, 0                                       ; use it for all axes
  mulps     xmm1, xmm3                                          ; calculate the way upward
  addps     xmm0, xmm1                                          ; add both ways
  movups    xmm1, [r8+FORWARD]                                  ; load the axis forward
  movss     xmm2, [Sprite_Distance]                             ; load distance from the eyes
  shufps    xmm2, xmm2, 0                                       ; use it for all axes
  mulps     xmm1, xmm2                                          ; calculate the way forward
  addps     xmm0, xmm1                                          ; add it
  movups    xmm1, [r8]                                          ; load the eye
  addps     xmm0, xmm1                                          ; add it
  movups    [Sprite_Start], xmm0                                ; store the upper left corner
.SpriteScreen_Ways:
  movss     xmm0, [r9+Texture.width]                            ; load the width
  shufps    xmm0, xmm0, 0                                       ; use it for all axes
  mulps     xmm0, xmm4                                          ; calculate the way to the right
  movups    [Sprite_Right], xmm0                                ; store it
  xorps     xmm0, xmm0                                          ; load zero
  subss     xmm0, [r9+Texture.height]                           ; load the height, down is negative
  shufps    xmm0, xmm0, 0                                       ; use it for all axes
  mulps     xmm0, xmm3                                          ; calculate the way down
  movups    [Sprite_Down], xmm0                                 ; store it
  mov       ecx, eax                                            ; load the picture
  movss     xmm1, [rsp+.light]                                  ; load the light
  call      Add_Quad                                            ; add the sprite
  inc       dword [Sprite_Screen_Count]                         ; it is on the screen
.SpriteScreen_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Sprite_Behind:
  dd        -128.0                                              ; sprites behind this are not drawn
Sprite_Far:
  dd        5000.0                                              ; sprites farther than this are not drawn
Sprite_Order:
  dd        0.0, 0.0                                            ; upper left corner
  dd        1.0, 0.0                                            ; upper right corner
  dd        1.0, 1.0                                            ; lower right corner
  dd        0.0, 0.0                                            ; upper left corner
  dd        1.0, 1.0                                            ; lower right corner
  dd        0.0, 1.0                                            ; lower left corner
Sprite_Distance:
  dd        64.0                                                ; distance of a weapon from the eyes
Sprite_Middle_X:
  dd        160.0                                               ; middle of the old screen
Sprite_Middle_Y:
  dd        100.0                                               ; middle of the old screen
Sprite_Half_Width:
  dd        120.0                                               ; old pixels from the middle to a square edge
Sprite_Half_Height:
  dd        100.0                                               ; old pixels from the middle to the top

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Sprite_Corners
global Sprite_Count
global Sprite_Screen_Count
global Sprite_Textures
  alignb    16                                                  ; corners are read 16 bytes at once
Sprite_Corners:
  resb      MAX_SPRITES*SPRITE_CORNERS*Corner_size              ; corners of all sprites
Sprite_Textures:
  resd      MAX_SPRITES                                         ; textures of all sprites
Sprite_Start:
  resd      4                                                   ; upper left corner
Sprite_Right:
  resd      4                                                   ; way to the right corner
Sprite_Down:
  resd      4                                                   ; way to the lower corner
Sprite_Count:
  resd      1                                                   ; number of sprites
Sprite_Screen_Count:
  resd      1                                                   ; how many of them are on the screen
