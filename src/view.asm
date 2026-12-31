;
; FILE: view.asm
;
; DESCRIPTION:
; FighterVex View. Draws the map into a picture with more pixels than the monitor
; has, in 16-bit floats, and joins them to the final picture. This makes edges
; smooth without making textures soft.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"
%include "raylib.inc"

extern atoi
extern Game_Config
extern GetRenderHeight
extern GetRenderWidth
extern LookShown
extern MemFree
extern Mesh_Count
extern Mesh_First
extern MeshBuild
extern MeshSort
extern Player_View
extern rlActiveTextureSlot
extern rlClearColor
extern rlClearScreenBuffers
extern rlDisableBackfaceCulling
extern rlDisableColorBlend
extern rlDisableDepthTest
extern rlDisableFramebuffer
extern rlDisableShader
extern rlDisableTexture
extern rlDisableVertexArray
extern rlDrawRenderBatchActive
extern rlDrawVertexArray
extern rlEnableBackfaceCulling
extern rlEnableColorBlend
extern rlEnableDepthTest
extern rlEnableFramebuffer
extern rlEnableShader
extern rlEnableTexture
extern rlEnableVertexArray
extern rlEnableVertexAttribute
extern rlFramebufferAttach
extern rlFramebufferComplete
extern rlGetLocationUniform
extern rlLoadFramebuffer
extern rlLoadShaderProgram
extern rlLoadTexture
extern rlLoadTextureDepth
extern rlLoadVertexArray
extern rlLoadVertexBuffer
extern rlSetUniform
extern rlSetVertexAttribute
extern rlUnloadFramebuffer
extern rlUnloadTexture
extern rlUnloadVertexArray
extern rlUnloadVertexBuffer
extern rlUpdateVertexBuffer
extern rlViewport
extern Sprite_Corners
extern Sprite_Count
extern Sprite_Screen_Count
extern Sprite_Textures
extern Tex_Count
extern Tex_Table
extern Weapon_Flash

MOST_SCALE                    equ 4                             ; most pixels per monitor pixel and axis
USUAL_SCALE                   equ 2                             ; pixels per monitor pixel and axis without a wish

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Prepares the shaders.
;
; @details Also reads the wanted resolution of game.cfg.
;
; @param   None
; @retval  None
;
global ViewInit
ViewInit:
.ViewInit_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.ViewInit_Scale:
  mov       eax, USUAL_SCALE                                    ; load the usual scale
  mov       rcx, [Game_Config+Config.scale]                     ; load the wish
  test      rcx, rcx                                            ; test for a wish
  jz        .ViewInit_Limit                                     ; branch if there is none
  call      atoi                                                ; make a number of it
.ViewInit_Limit:
  mov       ecx, 1                                              ; load the smallest scale
  cmp       eax, ecx                                            ; compare with it
  cmovl     eax, ecx                                            ; not below
  mov       ecx, MOST_SCALE                                     ; load the largest scale
  cmp       eax, ecx                                            ; compare with it
  cmovg     eax, ecx                                            ; not above
  mov       [View_Scale], eax                                   ; store the scale
.ViewInit_Scene:
  lea       rcx, [View_Scene_Corners]                           ; load the first part
  lea       rdx, [View_Scene_Pixels]                            ; load the second part
  call      rlLoadShaderProgram                                 ; prepare the shader of the scene
  mov       [View_Scene], eax                                   ; store its number
  mov       ecx, eax                                            ; load the shader
  lea       rdx, [View_Name_View]                               ; load a name
  call      rlGetLocationUniform                                ; find its place
  mov       [View_Place_View], eax                              ; store the place
  mov       ecx, [View_Scene]                                   ; load the shader
  lea       rdx, [View_Name_Sky]                                ; load a name
  call      rlGetLocationUniform                                ; find its place
  mov       [View_Place_Sky], eax                               ; store the place
  mov       ecx, [View_Scene]                                   ; load the shader
  lea       rdx, [View_Name_Flash]                              ; load a name
  call      rlGetLocationUniform                                ; find its place
  mov       [View_Place_Flash], eax                             ; store the place
.ViewInit_Final:
  lea       rcx, [View_Final_Corners]                           ; load the first part
  lea       rdx, [View_Final_Pixels]                            ; load the second part
  call      rlLoadShaderProgram                                 ; prepare the shader of the final picture
  mov       [View_Final], eax                                   ; store its number
  mov       ecx, eax                                            ; load the shader
  lea       rdx, [View_Name_Scale]                              ; load a name
  call      rlGetLocationUniform                                ; find its place
  mov       [View_Place_Scale], eax                             ; store the place
  call      rlLoadVertexArray                                   ; make an empty list of corners
  mov       [View_Empty], eax                                   ; store its number
  call      Make_Sprites                                        ; make room for sprites
.ViewInit_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Tells the graphics card where a value of a corner lies.
;
; @details All values are floats.
;
; @param   ecx  number of the value in the shader
; @param   edx  number of floats
; @param   r8d  place in the corner
; @retval  None
;
Set_Value:
.stride                       equ 32                            ; place of argument 5
.offset                       equ 40                            ; place of argument 6
.Set_Value_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  mov       ebx, ecx                                            ; keep the number
.Set_Value_Set:
  mov       [rsp+.offset], r8d                                  ; store the place as argument 6
  mov       dword [rsp+.stride], Corner_size                    ; store size of a corner as argument 5
  mov       r8d, RL_FLOAT                                       ; load the number type
  xor       r9d, r9d                                            ; do not scale the numbers
  call      rlSetVertexAttribute                                ; describe the value
  mov       ecx, ebx                                            ; load the number
  call      rlEnableVertexAttribute                             ; use the value
.Set_Value_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Tells the graphics card how a corner is built.
;
; @details List and buffer of the corners must be in use.
;
; @param   None
; @retval  None
;
Set_Values:
.Set_Values_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Set_Values_Set:
  xor       ecx, ecx                                            ; first value of the shader
  mov       edx, 3                                              ; it has three floats
  mov       r8d, Corner.x                                       ; load its place
  call      Set_Value                                           ; describe the place on the map
  mov       ecx, 1                                              ; second value of the shader
  mov       edx, 2                                              ; it has two floats
  mov       r8d, Corner.u                                       ; load its place
  call      Set_Value                                           ; describe the place in the texture
  mov       ecx, 2                                              ; third value of the shader
  mov       edx, 1                                              ; it has one float
  mov       r8d, Corner.light                                   ; load its place
  call      Set_Value                                           ; describe the light
.Set_Values_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Makes the room for all sprites on the graphics card.
;
; @details Its contents change with every picture.
;
; @param   None
; @retval  None
;
Make_Sprites:
.Make_Sprites_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Make_Sprites_Make:
  call      rlLoadVertexArray                                   ; make a list of corners
  mov       [View_Sprites], eax                                 ; store its number
  mov       ecx, eax                                            ; load the list
  call      rlEnableVertexArray                                 ; use it
  lea       rcx, [Sprite_Corners]                               ; load the corners
  mov       edx, MAX_SPRITES*SPRITE_CORNERS*Corner_size         ; load their size
  mov       r8d, 1                                              ; they change often
  call      rlLoadVertexBuffer                                  ; make the buffer
  mov       [View_Sprite_Buffer], eax                           ; store its number
  call      Set_Values                                          ; describe the corners
  call      rlDisableVertexArray                                ; stop using the list
.Make_Sprites_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Sends surfaces of the map to the graphics card.
;
; @details They stay there, so a frame only needs one order per texture. Lifts
;          and doors are sent again whenever they move.
;
; @param   ecx  0 for all that stands still, 1 for lifts and doors
; @retval  eax  1 if they can be drawn, else 0
;
global ViewLoad
ViewLoad:
.ViewLoad_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       esi, ecx                                            ; keep which list it is
  call      MeshBuild                                           ; make the surfaces
.ViewLoad_Release:
  lea       rdi, [View_Map]                                     ; load the lists
  mov       ecx, [rdi+rsi*4]                                    ; load the list from before
  test      ecx, ecx                                            ; test for the first time
  jz        .ViewLoad_Sort                                      ; branch if there was none
  call      rlUnloadVertexArray                                 ; release the list
  mov       ecx, [rdi+rsi*4+8]                                  ; load its corners
  call      rlUnloadVertexBuffer                                ; release them
  mov       dword [rdi+rsi*4], 0                                ; forget the list
.ViewLoad_Sort:
  call      MeshSort                                            ; sort the surfaces
  test      rax, rax                                            ; test the address
  jz        .ViewLoad_Pop_Registers                             ; branch if memory is full
  mov       rbx, rax                                            ; keep the corners
  call      rlLoadVertexArray                                   ; make a list of corners
  mov       [rdi+rsi*4], eax                                    ; store its number
  mov       ecx, eax                                            ; load the list
  call      rlEnableVertexArray                                 ; use it
  mov       rcx, rbx                                            ; load the corners
  mov       edx, [Mesh_Count]                                   ; load number of surfaces
  inc       edx                                                 ; one more, so it is never empty
  imul      edx, edx, 6*Corner_size                             ; calculate the size
  xor       r8d, r8d                                            ; they do not change
  call      rlLoadVertexBuffer                                  ; send them
  mov       [rdi+rsi*4+8], eax                                  ; store their number
  call      Set_Values                                          ; describe the corners
  call      rlDisableVertexArray                                ; stop using the list
  mov       rcx, rbx                                            ; load the corners
  call      MemFree                                             ; release them
.ViewLoad_Places:
  imul      ecx, esi, 4*(MAX_TEXTURES+2)                        ; calculate place of the table
  lea       rdx, [View_First]                                   ; load address of the tables
  add       rdx, rcx                                            ; calculate address of this one
  lea       r8, [Mesh_First]                                    ; load the new places
  xor       ecx, ecx                                            ; start with the first one
.ViewLoad_Copy:
  mov       eax, [r8+rcx*4]                                     ; load a place
  mov       [rdx+rcx*4], eax                                    ; store it
  inc       ecx                                                 ; go to the next one
  cmp       ecx, MAX_TEXTURES+2                                 ; compare with their number
  jb        .ViewLoad_Copy                                      ; branch until all are copied
  mov       eax, 1                                              ; load result, they can be drawn
.ViewLoad_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Releases the picture of the scene.
;
; @details Does nothing if there is none.
;
; @param   None
; @retval  None
;
Drop_Picture:
.Drop_Picture_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Drop_Picture_Release:
  mov       ecx, [View_Frame]                                   ; load the frame
  test      ecx, ecx                                            ; test for a frame
  jz        .Drop_Picture_Pop_Registers                         ; branch if there is none
  call      rlUnloadFramebuffer                                 ; release it, with its depth
  mov       ecx, [View_Color]                                   ; load the color picture
  call      rlUnloadTexture                                     ; release it
  mov       dword [View_Frame], 0                               ; forget the frame
.Drop_Picture_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Makes the picture of the scene in one size.
;
; @details The color has 16-bit floats, the depth is read as a texture later.
;
; @param   None
; @retval  eax  1 if the graphics card can use it, else 0
;
Make_Picture:
.level                        equ 32                            ; place of argument 5
.Make_Picture_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 56                                             ; reserve space on the stack
.Make_Picture_Make:
  call      Drop_Picture                                        ; release the old one
  mov       ebx, [View_Width]                                   ; load width of the monitor
  imul      ebx, [View_Scale]                                   ; calculate width of the scene
  mov       esi, [View_Height]                                  ; load height of the monitor
  imul      esi, [View_Scale]                                   ; calculate height of the scene
  call      rlLoadFramebuffer                                   ; make the frame
  mov       [View_Frame], eax                                   ; store its number
  xor       ecx, ecx                                            ; start without pixels
  mov       edx, ebx                                            ; load width
  mov       r8d, esi                                            ; load height
  mov       r9d, PIXELFORMAT_HALF                               ; load the format
  mov       dword [rsp+.level], 1                               ; store one size as argument 5
  call      rlLoadTexture                                       ; make the color picture
  mov       [View_Color], eax                                   ; store its number
  mov       ecx, ebx                                            ; load width
  mov       edx, esi                                            ; load height
  xor       r8d, r8d                                            ; make a texture of it
  call      rlLoadTextureDepth                                  ; make the depth picture
  mov       ebx, eax                                            ; keep its number
.Make_Picture_Join:
  mov       ecx, [View_Frame]                                   ; load the frame
  mov       edx, [View_Color]                                   ; load the color picture
  mov       r8d, RL_ATTACH_COLOR                                ; load its use
  mov       r9d, RL_ATTACH_TEXTURE                              ; load its type
  mov       dword [rsp+.level], 0                               ; store the first size as argument 5
  call      rlFramebufferAttach                                 ; join them
  mov       ecx, [View_Frame]                                   ; load the frame
  mov       edx, ebx                                            ; load the depth picture
  mov       r8d, RL_ATTACH_DEPTH                                ; load its use
  mov       r9d, RL_ATTACH_TEXTURE                              ; load its type
  mov       dword [rsp+.level], 0                               ; store the first size as argument 5
  call      rlFramebufferAttach                                 ; join them
  mov       ecx, [View_Frame]                                   ; load the frame
  call      rlFramebufferComplete                               ; check the frame
  movzx     eax, al                                             ; keep the result byte only
.Make_Picture_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Fits the picture of the scene to the window.
;
; @details If the graphics card cannot make it that large, the scale goes down.
;
; @param   None
; @retval  None
;
Fit_Picture:
.Fit_Picture_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
.Fit_Picture_Compare:
  call      GetRenderWidth                                      ; get width of the window
  mov       ebx, eax                                            ; keep it
  call      GetRenderHeight                                     ; get height of the window
  mov       esi, eax                                            ; keep it
  cmp       ebx, [View_Width]                                   ; compare the width
  jne       .Fit_Picture_Store                                  ; branch if it is new
  cmp       esi, [View_Height]                                  ; compare the height
  je        .Fit_Picture_Pop_Registers                          ; branch if nothing is new
.Fit_Picture_Store:
  mov       [View_Width], ebx                                   ; store the width
  mov       [View_Height], esi                                  ; store the height
.Fit_Picture_Make:
  call      Make_Picture                                        ; make the picture
  test      eax, eax                                            ; test result
  jnz       .Fit_Picture_Pop_Registers                          ; branch if it works
  cmp       dword [View_Scale], 1                               ; compare with the smallest scale
  jbe       .Fit_Picture_Pop_Registers                          ; branch if it cannot go down
  dec       dword [View_Scale]                                  ; try a smaller one
  jmp       .Fit_Picture_Make                                   ; repeat with the new scale
.Fit_Picture_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Gives the shader the eye and the axes.
;
; @details Right and up are divided by the size of the view.
;
; @param   None
; @retval  None
;
Send_View:
.view                         equ 32                            ; place of the four vectors
.Send_View_Push_Registers:
  sub       rsp, 88                                             ; reserve space on the stack
.Send_View_Copy:
  lea       rdx, [Player_View]                                  ; load address of the vectors
  xor       ecx, ecx                                            ; start with the first float
.Send_View_Next:
  mov       eax, [rdx+rcx*4]                                    ; load a float
  mov       [rsp+.view+rcx*4], eax                              ; store it
  inc       ecx                                                 ; go to the next one
  cmp       ecx, 12                                             ; compare with four vectors
  jb        .Send_View_Next                                     ; branch until all are copied
.Send_View_Size:
  cvtsi2ss  xmm0, dword [View_Height]                           ; load height of the window
  cvtsi2ss  xmm1, dword [View_Width]                            ; load width of the window
  divss     xmm0, xmm1                                          ; calculate the shape of the window
  movss     xmm1, [View_Zoom]                                   ; load the zoom
  mulss     xmm0, xmm1                                          ; calculate the zoom to the side
  mov       ecx, 3                                              ; start with the axis to the right
.Send_View_Scale:
  movss     xmm2, [rsp+.view+rcx*4]                             ; load a float of right
  mulss     xmm2, xmm0                                          ; scale it
  movss     [rsp+.view+rcx*4], xmm2                             ; store it
  movss     xmm2, [rsp+.view+rcx*4+12]                          ; load a float of up
  mulss     xmm2, xmm1                                          ; scale it
  movss     [rsp+.view+rcx*4+12], xmm2                          ; store it
  inc       ecx                                                 ; go to the next float
  cmp       ecx, 6                                              ; compare with the end of right
  jb        .Send_View_Scale                                    ; branch until all are scaled
  mov       ecx, [View_Place_View]                              ; load the place in the shader
  lea       rdx, [rsp+.view]                                    ; load the vectors
  mov       r8d, RL_UNIFORM_VEC3                                ; load their type
  mov       r9d, 4                                              ; load their number
  call      rlSetUniform                                        ; send them
.Send_View_Pop_Registers:
  add       rsp, 88                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws all surfaces with one texture.
;
; @details The sky repeats four times if it has 256 pixels, like in the old
;          games.
;
; @param   ecx  number of the texture
; @retval  None
;
Draw_Texture:
.sky                          equ 32                            ; place of the repeats of the sky
.Draw_Texture_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 48                                             ; reserve space on the stack
.Draw_Texture_Count:
  mov       rax, [View_Places]                                  ; load places of the first corners
  mov       esi, [rax+rcx*4]                                    ; load the first corner
  mov       edi, [rax+rcx*4+4]                                  ; load the end
  sub       edi, esi                                            ; calculate number of corners
  jz        .Draw_Texture_Pop_Registers                         ; branch if there are none
  xorps     xmm0, xmm0                                          ; no sky
  mov       ebx, ecx                                            ; copy the texture
  shl       ebx, 5                                              ; multiply by the size of a texture
  lea       rax, [Tex_Table]                                    ; load address of the textures
  add       rbx, rax                                            ; calculate address of the texture
  cmp       ecx, TEXTURE_SKY                                    ; compare with the sky
  jne       .Draw_Texture_Draw                                  ; branch if it is another one
  movss     xmm0, [View_Sky_Width]                              ; load width of the whole sky
  divss     xmm0, [rbx+Texture.width]                           ; calculate the repeats
.Draw_Texture_Draw:
  movss     [rsp+.sky], xmm0                                    ; store the repeats
  mov       ecx, [View_Place_Sky]                               ; load the place in the shader
  lea       rdx, [rsp+.sky]                                     ; load the repeats
  mov       r8d, RL_UNIFORM_FLOAT                               ; load the type
  mov       r9d, 1                                              ; load the number
  call      rlSetUniform                                        ; send the repeats
  mov       rcx, rbx                                            ; load the texture
  lea       rax, [Tex_Table]                                    ; load address of the textures
  sub       rcx, rax                                            ; calculate its place
  shr       ecx, 5                                              ; calculate its number
  call      LookShown                                           ; find the picture that shows now
  shl       eax, 5                                              ; calculate its place
  lea       rcx, [Tex_Table]                                    ; load address of the textures
  mov       ecx, [rcx+rax+Texture.id]                           ; load its number on the graphics card
  call      rlEnableTexture                                     ; use it
  mov       ecx, esi                                            ; load the first corner
  mov       edx, edi                                            ; load number of corners
  call      rlDrawVertexArray                                   ; draw them
.Draw_Texture_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Gives the shader one float.
;
; @details The shader of the scene must be in use.
;
; @param   ecx  place in the shader
; @param   xmm1 number
; @retval  None
;
Send_Float:
.number                       equ 32                            ; place of the number
.Send_Float_Push_Registers:
  sub       rsp, 40                                             ; reserve space on the stack
.Send_Float_Send:
  movss     [rsp+.number], xmm1                                 ; store the number
  lea       rdx, [rsp+.number]                                  ; load its address
  mov       r8d, RL_UNIFORM_FLOAT                               ; load the type
  mov       r9d, 1                                              ; load the number of floats
  call      rlSetUniform                                        ; send it
.Send_Float_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws all sprites.
;
; @details Sprites on the screen come last and hide everything.
;
; @param   None
; @retval  None
;
Draw_Sprites:
.Draw_Sprites_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
.Draw_Sprites_Send:
  mov       r8d, [Sprite_Count]                                 ; load number of sprites
  test      r8d, r8d                                            ; test for none
  jz        .Draw_Sprites_Pop_Registers                         ; branch if there are none
  imul      r8d, r8d, SPRITE_CORNERS*Corner_size                ; calculate size of the corners
  mov       ecx, [View_Sprite_Buffer]                           ; load the buffer
  lea       rdx, [Sprite_Corners]                               ; load the corners
  xor       r9d, r9d                                            ; start at the first one
  call      rlUpdateVertexBuffer                                ; send them
  mov       ecx, [View_Sprites]                                 ; load the list
  call      rlEnableVertexArray                                 ; use it
  mov       ecx, [View_Place_Sky]                               ; load the place in the shader
  xorps     xmm1, xmm1                                          ; a sprite is no sky
  call      Send_Float                                          ; send it
  xor       ebx, ebx                                            ; start with the first sprite
.Draw_Sprites_Next:
  mov       eax, [Sprite_Count]                                 ; load number of sprites
  sub       eax, [Sprite_Screen_Count]                          ; calculate the first one on the screen
  cmp       ebx, eax                                            ; compare with this one
  jne       .Draw_Sprites_Draw                                  ; branch if it is another one
  call      rlDisableDepthTest                                  ; draw over everything
.Draw_Sprites_Draw:
  lea       rax, [Sprite_Textures]                              ; load address of the textures
  mov       eax, [rax+rbx*4]                                    ; load the texture
  shl       eax, 5                                              ; multiply by the size of a texture
  lea       rcx, [Tex_Table]                                    ; load address of the table
  mov       ecx, [rcx+rax+Texture.id]                           ; load the picture
  call      rlEnableTexture                                     ; use it
  imul      ecx, ebx, SPRITE_CORNERS                            ; calculate the first corner
  mov       edx, SPRITE_CORNERS                                 ; load number of corners
  call      rlDrawVertexArray                                   ; draw the sprite
  inc       ebx                                                 ; go to the next one
  cmp       ebx, [Sprite_Count]                                 ; compare with the number of sprites
  jb        .Draw_Sprites_Next                                  ; branch until all are drawn
.Draw_Sprites_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws all surfaces of one list.
;
; @details Near rooms hide far ones by their depth.
;
; @param   ecx  0 for all that stands still, 1 for lifts and doors
; @retval  None
;
Draw_List:
.Draw_List_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  lea       rax, [View_Map]                                     ; load the lists
  imul      edx, ecx, 4*(MAX_TEXTURES+2)                        ; calculate place of the table
  lea       r8, [View_First]                                    ; load address of the tables
  add       rdx, r8                                             ; calculate address of this one
  mov       [View_Places], rdx                                  ; use it
  mov       ecx, [rax+rcx*4]                                    ; load the corners
  call      rlEnableVertexArray                                 ; use them
  mov       ebx, TEXTURE_SKY                                    ; start with the sky
.Draw_List_Next:
  mov       ecx, ebx                                            ; load the texture
  call      Draw_Texture                                        ; draw its surfaces
  inc       ebx                                                 ; go to the next one
  cmp       ebx, [Tex_Count]                                    ; compare with the number of textures
  jb        .Draw_List_Next                                     ; branch until all are drawn
.Draw_List_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws the map into the picture of the scene.
;
; @details Both sides of a surface show, so grates need no second one.
;
; @param   None
; @retval  None
;
Draw_Scene:
.Draw_Scene_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
.Draw_Scene_Prepare:
  mov       ecx, [View_Frame]                                   ; load the frame
  call      rlEnableFramebuffer                                 ; draw into it
  xor       ecx, ecx                                            ; start on the left
  xor       edx, edx                                            ; start at the bottom
  mov       r8d, [View_Width]                                   ; load width of the window
  imul      r8d, [View_Scale]                                   ; calculate width of the scene
  mov       r9d, [View_Height]                                  ; load height of the window
  imul      r9d, [View_Scale]                                   ; calculate height of the scene
  call      rlViewport                                          ; use the whole picture
  xor       ecx, ecx                                            ; no red
  xor       edx, edx                                            ; no green
  xor       r8d, r8d                                            ; no blue
  mov       r9d, 255                                            ; full opacity
  call      rlClearColor                                        ; set the color
  call      rlClearScreenBuffers                                ; clear color and depth
  call      rlEnableDepthTest                                   ; near things hide far ones
  call      rlEnableBackfaceCulling                             ; show the side that faces the room
  call      rlDisableColorBlend                                 ; nothing is half clear
  mov       ecx, [View_Scene]                                   ; load the shader
  call      rlEnableShader                                      ; use it
  call      Send_View                                           ; send the view
  mov       ecx, [View_Place_Flash]                             ; load the place in the shader
  movss     xmm1, [Weapon_Flash]                                ; load light of a shot
  call      Send_Float                                          ; send it
  xor       ecx, ecx                                            ; load the first slot
  call      rlActiveTextureSlot                                 ; use it
  xor       ecx, ecx                                            ; load all that stands still
  call      Draw_List                                           ; draw it
  mov       ecx, 1                                              ; load lifts and doors
  call      Draw_List                                           ; draw them
  call      rlDisableBackfaceCulling                            ; sprites have no back
  call      Draw_Sprites                                        ; draw all sprites
  call      rlDisableDepthTest                                  ; stop testing the depth
  call      rlDisableFramebuffer                                ; draw on the screen again
.Draw_Scene_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws the final picture on the screen.
;
; @details Leaves everything as raylib expects it, so text can follow.
;
; @param   None
; @retval  None
;
Draw_Final:
.Draw_Final_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.Draw_Final_Draw:
  xor       ecx, ecx                                            ; start on the left
  xor       edx, edx                                            ; start at the bottom
  mov       r8d, [View_Width]                                   ; load width of the window
  mov       r9d, [View_Height]                                  ; load height of the window
  call      rlViewport                                          ; use the whole window
  mov       ecx, [View_Final]                                   ; load the shader
  call      rlEnableShader                                      ; use it
  mov       ecx, [View_Place_Scale]                             ; load the place in the shader
  lea       rdx, [View_Scale]                                   ; load the scale
  mov       r8d, RL_UNIFORM_INT                                 ; load its type
  mov       r9d, 1                                              ; load the number
  call      rlSetUniform                                        ; send it
  mov       ecx, [View_Color]                                   ; load the picture of the scene
  call      rlEnableTexture                                     ; use it
  mov       ecx, [View_Empty]                                   ; load the empty list of corners
  call      rlEnableVertexArray                                 ; use it
  xor       ecx, ecx                                            ; start with the first corner
  mov       edx, 3                                              ; draw one triangle
  call      rlDrawVertexArray                                   ; draw it
  call      rlDisableVertexArray                                ; stop using the corners
  call      rlDisableTexture                                    ; stop using the picture
  call      rlDisableShader                                     ; stop using the shader
  call      rlEnableColorBlend                                  ; text needs soft edges
.Draw_Final_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Draws the view of the player.
;
; @details Must run between BeginDrawing and the first text.
;
; @param   None
; @retval  None
;
global ViewDraw
ViewDraw:
.ViewDraw_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.ViewDraw_Draw:
  call      rlDrawRenderBatchActive                             ; finish what raylib has to draw
  call      Fit_Picture                                         ; follow the size of the window
  call      Draw_Scene                                          ; draw the map
  call      Draw_Final                                          ; draw the final picture
.ViewDraw_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

global View_Zoom
View_Zoom:
  dd        1.42                                                ; 1 / tangent of half the view from top to bottom
View_Sky_Width:
  dd        1024.0                                              ; pixels of the sky all around
View_Name_View:
  db        "View", 0                                           ; eye and axes in the shader
View_Name_Sky:
  db        "Sky", 0                                            ; repeats of the sky in the shader
View_Name_Flash:
  db        "Flash", 0                                          ; light of a shot in the shader
View_Name_Scale:
  db        "Scale", 0                                          ; scale in the shader
View_Scene_Corners:
  incbin    "src/shaders/scene.vs"                              ; shader of the scene
  db        0                                                   ; end of the text
View_Scene_Pixels:
  incbin    "src/shaders/scene.fs"                              ; shader of the scene
  db        0                                                   ; end of the text
View_Final_Corners:
  incbin    "src/shaders/final.vs"                              ; shader of the final picture
  db        0                                                   ; end of the text
View_Final_Pixels:
  incbin    "src/shaders/final.fs"                              ; shader of the final picture
  db        0                                                   ; end of the text

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global View_Height
global View_Scale
global View_Width
View_Scale:
  resd      1                                                   ; scene pixels per monitor pixel and axis
View_Width:
  resd      1                                                   ; width of the window
View_Height:
  resd      1                                                   ; height of the window
View_Scene:
  resd      1                                                   ; shader of the scene
View_Final:
  resd      1                                                   ; shader of the final picture
View_Place_View:
  resd      1                                                   ; place of the axes in the shader
View_Place_Sky:
  resd      1                                                   ; place of the sky in the shader
View_Place_Scale:
  resd      1                                                   ; place of the scale in the shader
View_Frame:
  resd      1                                                   ; frame of the scene, or 0
View_Color:
  resd      1                                                   ; color picture of the scene
View_Map:
  resd      2                                                   ; both lists of the map
View_Buffer:
  resd      2                                                   ; their corners, must follow
View_Empty:
  resd      1                                                   ; empty list of corners
View_Sprites:
  resd      1                                                   ; corners of the sprites
View_Sprite_Buffer:
  resd      1                                                   ; buffer of these corners
View_Place_Flash:
  resd      1                                                   ; place of the light of a shot in the shader
  alignb    8                                                   ; addresses need multiples of 8
View_Places:
  resq      1                                                   ; table of the list that is drawn
View_First:
  resd      2*(MAX_TEXTURES+2)                                  ; first corner of each texture, for both lists
