;
; FILE: textures.asm
;
; DESCRIPTION:
; FighterVex Textures. Makes pictures for the graphics card out of WAD files: the old
; ones that are put together from patches, floors, and PNG or JPG files that
; SLADE imports. A sharp version between HI_START and HI_END replaces the
; pixels of a texture, but keeps its size on the map.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"
%include "raylib.inc"

extern GenTextureMipmaps
extern ImageFormat
extern LoadImageFromMemory
extern LoadTextureFromImage
extern MemAlloc
extern MemFree
extern rlTextureParameters
extern TraceLog
extern WadFind
extern WadFindFile
extern WadFindKind
extern WadGetLump
extern WadPackName

PNG_MARK                      equ 0x474E5089                    ; first four bytes of a PNG file
JPG_MARK                      equ 0xFFD8FF                      ; first three bytes of a JPG file
FLAT_SIDE                     equ 64                            ; width and height of a floor picture
FLAT_BYTES                    equ FLAT_SIDE*FLAT_SIDE           ; size of a floor picture
PALETTE_BYTES                 equ 768                           ; size of 256 colors
DEFINITION_BYTES              equ 22                            ; size of a definition without patches
MAX_SIDE                      equ 8192                          ; largest side of a texture
ANISOTROPY                    equ 16                            ; quality of slanted surfaces
FIRST_LIST                    equ 1 << 24                       ; added to places in TEXTURE1

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Reads the 256 colors of the game.
;
; @details Each color gets full opacity. Without PLAYPAL all stay black.
;
; @param   None
; @retval  None
;
global TexInit
TexInit:
.TexInit_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.TexInit_Find:
  mov       rcx, "PLAYPAL"                                      ; load name of the colors
  call      WadFind                                             ; find the lump
  mov       ecx, eax                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jz        .TexInit_Sky                                        ; branch if there is none
  cmp       dword [rax+Lump.size], PALETTE_BYTES                ; compare with the size of the colors
  jb        .TexInit_Sky                                        ; branch if it is cut off
  mov       rdx, [rax+Lump.data]                                ; load address of the colors
  lea       r8, [Tex_Palette]                                   ; load address of the result
  xor       ecx, ecx                                            ; start with the first color
.TexInit_Color:
  movzx     eax, byte [rdx+2]                                   ; load blue
  shl       eax, 8                                              ; move blue to the left
  mov       al, [rdx+1]                                         ; load green
  shl       eax, 8                                              ; move blue and green to the left
  mov       al, [rdx]                                           ; load red
  or        eax, BLACK                                          ; add full opacity
  mov       [r8+rcx*4], eax                                     ; store the color
  add       rdx, 3                                              ; go to the next color of the lump
  inc       ecx                                                 ; go to the next color
  cmp       ecx, 256                                            ; compare with the number of colors
  jb        .TexInit_Color                                      ; branch until all are done
.TexInit_Sky:
  mov       dword [Tex_Count], TEXTURE_SKY                      ; make the sky the first texture
  lea       rcx, [Tex_Sky_Name]                                 ; load name of the sky
  xor       edx, edx                                            ; ask for a wall texture
  call      TexFind                                             ; load the sky
.TexInit_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Reads a PNG or JPG file.
;
; @details The result always has four bytes per pixel.
;
; @param   rcx  image that is filled
; @param   edx  number of the lump, or -1
; @retval  eax  1 if the image is there, else 0
;
Read_File:
.Read_File_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the image
.Read_File_Type:
  mov       ecx, edx                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Read_File_Fail                                     ; branch if there is none
  cmp       dword [rax+Lump.size], 4                            ; compare with the shortest mark
  jb        .Read_File_Fail                                     ; branch if it is too short
  mov       r8, [rax+Lump.data]                                 ; load address of the file
  mov       r9d, [rax+Lump.size]                                ; load size of the file
  lea       rdx, [Tex_Png]                                      ; load extension of PNG
  mov       eax, [r8]                                           ; load the first four bytes
  cmp       eax, PNG_MARK                                       ; compare with PNG
  je        .Read_File_Load                                     ; branch if it is PNG
  lea       rdx, [Tex_Jpg]                                      ; load extension of JPG
  and       eax, 0xFFFFFF                                       ; keep three bytes
  cmp       eax, JPG_MARK                                       ; compare with JPG
  jne       .Read_File_Fail                                     ; branch if it is another file
.Read_File_Load:
  mov       rcx, rbx                                            ; load the image
  call      LoadImageFromMemory                                 ; decode the file
  cmp       qword [rbx+Image.data], 0                           ; test the pixels
  je        .Read_File_Fail                                     ; branch if the file is broken
  mov       rcx, rbx                                            ; load the image
  mov       edx, PIXELFORMAT_RGBA                               ; load the format
  call      ImageFormat                                         ; change the format
  mov       eax, 1                                              ; load result, the image is there
  jmp       .Read_File_Pop_Registers                            ; branch to the end
.Read_File_Fail:
  xor       eax, eax                                            ; load result, there is no image
.Read_File_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Makes an empty image.
;
; @details All pixels are clear.
;
; @param   rcx  image that is filled
; @param   edx  width
; @param   r8d  height
; @retval  eax  1 if the image is there, else 0
;
Make_Image:
.Make_Image_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the image
.Make_Image_Check:
  xor       eax, eax                                            ; load result, there is no image
  lea       ecx, [rdx-1]                                        ; make zero the largest number
  cmp       ecx, MAX_SIDE                                       ; compare with the largest side
  jae       .Make_Image_Pop_Registers                           ; branch if the width is wrong
  lea       ecx, [r8-1]                                         ; make zero the largest number
  cmp       ecx, MAX_SIDE                                       ; compare with the largest side
  jae       .Make_Image_Pop_Registers                           ; branch if the height is wrong
  mov       [rbx+Image.width], edx                              ; store width
  mov       [rbx+Image.height], r8d                             ; store height
  mov       dword [rbx+Image.mipmaps], 1                        ; store number of sizes
  mov       dword [rbx+Image.format], PIXELFORMAT_RGBA          ; store format
  mov       ecx, edx                                            ; load width
  imul      ecx, r8d                                            ; multiply by height
  shl       ecx, 2                                              ; four bytes per pixel
  call      MemAlloc                                            ; get clear memory
  mov       [rbx+Image.data], rax                               ; store address of the pixels
  test      rax, rax                                            ; test the address
  setnz     al                                                  ; set result if there is memory
  movzx     eax, al                                             ; keep the result byte only
.Make_Image_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads a floor picture.
;
; @details It has 64 rows of 64 pixels and no size of its own.
;
; @param   rcx  image that is filled
; @param   rdx  packed name
; @retval  eax  1 if the image is there, else 0
;
Read_Flat:
.Read_Flat_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the image
.Read_Flat_Find:
  mov       rcx, rdx                                            ; load the name
  mov       edx, KIND_FLAT                                      ; ask for a floor
  call      WadFindKind                                         ; find the lump
  mov       esi, eax                                            ; keep number of the lump
  mov       rcx, rbx                                            ; load the image
  mov       edx, eax                                            ; load number of the lump
  call      Read_File                                           ; try PNG and JPG
  test      eax, eax                                            ; test result
  jnz       .Read_Flat_Pop_Registers                            ; branch if it is done
  mov       ecx, esi                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Read_Flat_Fail                                     ; branch if there is none
  cmp       dword [rax+Lump.size], FLAT_BYTES                   ; compare with the size of a floor
  jb        .Read_Flat_Fail                                     ; branch if it is cut off
  mov       rsi, [rax+Lump.data]                                ; keep address of the pixels
  mov       rcx, rbx                                            ; load the image
  mov       edx, FLAT_SIDE                                      ; load width
  mov       r8d, FLAT_SIDE                                      ; load height
  call      Make_Image                                          ; make the image
  test      eax, eax                                            ; test result
  jz        .Read_Flat_Pop_Registers                            ; branch if memory is full
.Read_Flat_Copy:
  mov       r8, [rbx+Image.data]                                ; load address of the image
  lea       r9, [Tex_Palette]                                   ; load address of the colors
  xor       ecx, ecx                                            ; start with the first pixel
.Read_Flat_Pixel:
  movzx     eax, byte [rsi+rcx]                                 ; load number of the color
  mov       eax, [r9+rax*4]                                     ; load the color
  mov       [r8+rcx*4], eax                                     ; store the pixel
  inc       ecx                                                 ; go to the next pixel
  cmp       ecx, FLAT_BYTES                                     ; compare with the number of pixels
  jb        .Read_Flat_Pixel                                    ; branch until all are done
  mov       eax, 1                                              ; load result, the image is there
  jmp       .Read_Flat_Pop_Registers                            ; branch to the end
.Read_Flat_Fail:
  xor       eax, eax                                            ; load result, there is no image
.Read_Flat_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds a definition in one list of textures.
;
; @details A definition that reaches outside of the lump is not found.
;
; @param   rcx  packed name of the list
; @param   rdx  packed name of the texture
; @retval  rax  address of the definition, or 0 if there is none
;
Find_Definition:
.Find_Definition_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  push      r13                                                 ; push r13 to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rdx                                            ; keep the name
.Find_Definition_List:
  call      WadFind                                             ; find the list
  mov       ecx, eax                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Find_Definition_Pop_Registers                      ; branch if there is none
  mov       edx, [rax+Lump.file]                                ; load number of its file
  mov       [Tex_File], edx                                     ; its patch names are there too
  mov       rsi, [rax+Lump.data]                                ; keep address of the list
  mov       edi, [rax+Lump.size]                                ; keep size of the list
  xor       eax, eax                                            ; load result, nothing found
  cmp       edi, 4                                              ; compare with the size of the count
  jb        .Find_Definition_Pop_Registers                      ; branch if the list is empty
  mov       r12d, [rsi]                                         ; load number of textures
  lea       ecx, [rdi-4]                                        ; calculate bytes behind the count
  shr       ecx, 2                                              ; calculate most numbers that fit
  cmp       r12d, ecx                                           ; compare with the number of textures
  cmova     r12d, ecx                                           ; never read behind the lump
.Find_Definition_Next:
  sub       r12d, 1                                             ; go to the texture in front
  js        .Find_Definition_None                               ; branch if none is left
  mov       r13d, [rsi+r12*4+4]                                 ; load place of the definition
  lea       rax, [r13+DEFINITION_BYTES]                         ; calculate its end
  cmp       rax, rdi                                            ; compare with the size of the list
  ja        .Find_Definition_Next                               ; branch if it is outside
  add       r13, rsi                                            ; calculate its address
  movzx     eax, word [r13+20]                                  ; load number of patches
  imul      eax, 10                                             ; ten bytes for each patch
  lea       rcx, [r13+rax+DEFINITION_BYTES]                     ; calculate the end with patches
  lea       rax, [rsi+rdi]                                      ; calculate the end of the list
  cmp       rcx, rax                                            ; compare both ends
  ja        .Find_Definition_Next                               ; branch if patches are outside
  mov       rcx, r13                                            ; load address of the name
  call      WadPackName                                         ; pack the name
  cmp       rax, rbx                                            ; compare the names
  jne       .Find_Definition_Next                               ; branch if they differ
  mov       [Tex_Index], r12d                                   ; keep its place in the list
  mov       rax, r13                                            ; load the definition
  jmp       .Find_Definition_Pop_Registers                      ; branch to the end
.Find_Definition_None:
  xor       eax, eax                                            ; load result, nothing found
.Find_Definition_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       r13                                                 ; pop r13 from the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds a patch by its number.
;
; @details PNAMES holds the names of all patches. Every file has its own list.
;
; @param   ecx  number of the patch
; @retval  rax  lump of the patch, or 0 if there is none
;
Find_Patch:
.Find_Patch_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, ecx                                            ; keep the number
.Find_Patch_Name:
  mov       rcx, "PNAMES"                                       ; load name of the list
  mov       edx, [Tex_File]                                     ; load the file of the definition
  call      WadFindFile                                         ; find the list of the same file
  mov       ecx, eax                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Find_Patch_Pop_Registers                           ; branch if there is none
  lea       rcx, [rbx*8+12]                                     ; calculate the end of the name
  mov       edx, [rax+Lump.size]                                ; load size of the list
  cmp       rcx, rdx                                            ; compare with the size
  mov       rcx, [rax+Lump.data]                                ; load address of the list
  mov       eax, 0                                              ; load result, no patch
  ja        .Find_Patch_Pop_Registers                           ; branch if the number is too large
  lea       rcx, [rcx+rbx*8+4]                                  ; calculate address of the name
  call      WadPackName                                         ; pack the name
  mov       rcx, rax                                            ; load the name
  call      WadFind                                             ; find the patch
  mov       ecx, eax                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
.Find_Patch_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws one column of a patch.
;
; @details A column is a list of posts: top, length, one byte of padding, the
;          pixels, one more byte. 255 ends it. A top that does not grow counts
;          from the last one, which allows patches above 254 pixels.
;
; @param   rcx  first post
; @param   rdx  end of the patch
; @param   r8   address of the top pixel of the column in the image
; @param   r9d  row where the patch starts, can be negative
; @retval  None
;
Draw_Column:
.Draw_Column_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  lea       rsi, [Tex_Palette]                                  ; load address of the colors
  mov       r12d, -1                                            ; no post in front of the first one
.Draw_Column_Post:
  lea       rax, [rcx+4]                                        ; calculate the end of the shortest post
  cmp       rax, rdx                                            ; compare with the end of the patch
  ja        .Draw_Column_Pop_Registers                          ; branch if the patch is cut off
  movzx     eax, byte [rcx]                                     ; load the top
  cmp       eax, 255                                            ; compare with the end of the column
  je        .Draw_Column_Pop_Registers                          ; branch if the column ends
  lea       edi, [rax+r12]                                      ; add the last top
  cmp       eax, r12d                                           ; compare with the last top
  cmovg     edi, eax                                            ; take the top itself if it grows
  mov       r12d, edi                                           ; keep the top
  movzx     r10d, byte [rcx+1]                                  ; load the length
  lea       rax, [rcx+r10+4]                                    ; calculate the end of the post
  cmp       rax, rdx                                            ; compare with the end of the patch
  ja        .Draw_Column_Pop_Registers                          ; branch if the pixels are cut off
  add       rcx, 3                                              ; go to the first pixel
  add       edi, r9d                                            ; calculate the row in the image
.Draw_Column_Pixel:
  sub       r10d, 1                                             ; count down
  js        .Draw_Column_Next                                   ; branch if the post is done
  cmp       edi, [Tex_Image+Image.height]                       ; compare with the height
  jae       .Draw_Column_Skip                                   ; branch if the row is outside
  movzx     eax, byte [rcx]                                     ; load number of the color
  mov       ebx, [rsi+rax*4]                                    ; load the color
  mov       eax, [Tex_Image+Image.width]                        ; load width of the image
  imul      eax, edi                                            ; calculate the place of the row
  mov       [r8+rax*4], ebx                                     ; store the pixel
.Draw_Column_Skip:
  inc       rcx                                                 ; go to the next pixel
  inc       edi                                                 ; go to the next row
  jmp       .Draw_Column_Pixel                                  ; repeat for the next pixel
.Draw_Column_Next:
  inc       rcx                                                 ; skip the last byte of the post
  jmp       .Draw_Column_Post                                   ; repeat for the next post
.Draw_Column_Pop_Registers:
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws a patch into the image.
;
; @details What lies outside of the image is cut off.
;
; @param   rcx  lump of the patch
; @param   edx  column where the patch starts, can be negative
; @param   r8d  row where the patch starts, can be negative
; @retval  None
;
Draw_Patch:
.Draw_Patch_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  push      r13                                                 ; push r13 to the stack
  push      r14                                                 ; push r14 to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rsi, [rcx+Lump.data]                                ; keep address of the patch
  mov       edi, [rcx+Lump.size]                                ; keep size of the patch
  mov       r12d, edx                                           ; keep the column
  mov       r13d, r8d                                           ; keep the row
  xor       ebx, ebx                                            ; start with the first column
.Draw_Patch_Check:
  cmp       edi, 8                                              ; compare with the size of the header
  jb        .Draw_Patch_Pop_Registers                           ; branch if the patch is cut off
  movzx     r14d, word [rsi]                                    ; load number of columns
  lea       eax, [r14*4+8]                                      ; calculate the end of the column places
  cmp       eax, edi                                            ; compare with the size of the patch
  ja        .Draw_Patch_Pop_Registers                           ; branch if the patch is cut off
.Draw_Patch_Column:
  cmp       ebx, r14d                                           ; compare with the number of columns
  jae       .Draw_Patch_Pop_Registers                           ; branch if all are drawn
  lea       eax, [r12+rbx]                                      ; calculate the column in the image
  cmp       eax, [Tex_Image+Image.width]                        ; compare with the width
  jae       .Draw_Patch_Next                                    ; branch if it is outside
  mov       ecx, [rsi+rbx*4+8]                                  ; load place of the column
  cmp       ecx, edi                                            ; compare with the size of the patch
  jae       .Draw_Patch_Next                                    ; branch if it is outside
  add       rcx, rsi                                            ; calculate address of the column
  lea       rdx, [rsi+rdi]                                      ; calculate the end of the patch
  mov       r8, [Tex_Image+Image.data]                          ; load address of the image
  lea       r8, [r8+rax*4]                                      ; calculate address of the top pixel
  mov       r9d, r13d                                           ; load the row
  call      Draw_Column                                         ; draw the column
.Draw_Patch_Next:
  inc       ebx                                                 ; go to the next column
  jmp       .Draw_Patch_Column                                  ; repeat for the next column
.Draw_Patch_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r14                                                 ; pop r14 from the stack
  pop       r13                                                 ; pop r13 from the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Puts a wall texture together.
;
; @details TEXTURE2 comes first, because it holds what a game adds.
;
; @param   rcx  packed name
; @retval  eax  1 if the image is there, else 0
;
Read_Wall:
.Read_Wall_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the name
.Read_Wall_Find:
  mov       rdx, rcx                                            ; load the name
  mov       rcx, "TEXTURE2"                                     ; load name of the second list
  call      Find_Definition                                     ; search the second list
  test      rax, rax                                            ; test the definition
  jnz       .Read_Wall_Make                                     ; branch if it is found
  mov       rcx, "TEXTURE1"                                     ; load name of the first list
  mov       rdx, rbx                                            ; load the name
  call      Find_Definition                                     ; search the first list
  test      rax, rax                                            ; test the definition
  jz        .Read_Wall_Pop_Registers                            ; branch if the texture does not exist
.Read_Wall_Make:
  mov       rbx, rax                                            ; keep the definition
  lea       rcx, [Tex_Image]                                    ; load the image
  movzx     edx, word [rbx+12]                                  ; load width
  movzx     r8d, word [rbx+14]                                  ; load height
  call      Make_Image                                          ; make the image
  test      eax, eax                                            ; test result
  jz        .Read_Wall_Pop_Registers                            ; branch if the size is wrong
  movzx     edi, word [rbx+20]                                  ; load number of patches
  lea       rsi, [rbx+DEFINITION_BYTES]                         ; load address of the first patch
.Read_Wall_Patch:
  sub       edi, 1                                              ; count down
  js        .Read_Wall_Done                                     ; branch if all patches are drawn
  movzx     ecx, word [rsi+4]                                   ; load number of the patch
  call      Find_Patch                                          ; find the patch
  test      rax, rax                                            ; test the patch
  jz        .Read_Wall_Next                                     ; branch if it is missing
  mov       rcx, rax                                            ; load the patch
  movsx     edx, word [rsi]                                     ; load the column
  movsx     r8d, word [rsi+2]                                   ; load the row
  call      Draw_Patch                                          ; draw the patch
.Read_Wall_Next:
  add       rsi, 10                                             ; go to the next patch
  jmp       .Read_Wall_Patch                                    ; repeat for the next patch
.Read_Wall_Done:
  mov       eax, 1                                              ; load result, the image is there
.Read_Wall_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Reads the place of a sprite from a PNG file.
;
; @details SLADE writes it into a part with the name grAb. Without one, the
;          sprite stands on the middle of its lower edge.
;
; @param   rcx  texture that gets the place
; @param   rdx  lump of the file
; @retval  None
;
Read_Place:
.Read_Place_Start:
  mov       r8, [rdx+Lump.data]                                 ; load address of the file
  mov       r9d, [rdx+Lump.size]                                ; load size of the file
  add       r9, r8                                              ; calculate the end of the file
  add       r8, 8                                               ; skip the mark of the file
.Read_Place_Next:
  lea       rax, [r8+16]                                        ; calculate the end of head and place
  cmp       rax, r9                                             ; compare with the end of the file
  ja        .Read_Place_Middle                                  ; branch if there is no place
  cmp       dword [r8+4], "grAb"                                ; compare name of the part
  je        .Read_Place_Found                                   ; branch if it is the place
  mov       eax, [r8]                                           ; load size of the part
  bswap     eax                                                 ; the file has the high byte first
  lea       r8, [r8+rax+12]                                     ; go to the next part
  jmp       .Read_Place_Next                                    ; repeat for the next part
.Read_Place_Found:
  mov       eax, [r8+8]                                         ; load X of the place
  bswap     eax                                                 ; the file has the high byte first
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  mov       eax, [r8+12]                                        ; load Y of the place
  bswap     eax                                                 ; the file has the high byte first
  cvtsi2ss  xmm1, eax                                           ; make a float of it
  jmp       .Read_Place_Store                                   ; branch to store both
.Read_Place_Middle:
  cvtsi2ss  xmm0, dword [Tex_Image+Image.width]                 ; load width of the image
  mulss     xmm0, [Tex_Half]                                    ; calculate the middle
  cvtsi2ss  xmm1, dword [Tex_Image+Image.height]                ; load height of the image
.Read_Place_Store:
  movss     [rcx+Texture.left], xmm0                            ; store X of the place
  movss     [rcx+Texture.top], xmm1                             ; store Y of the place
  ret                                                           ; return to caller

;
; @brief   Reads a sprite.
;
; @details It is a single patch, or a PNG or JPG file.
;
; @param   rcx  texture with the name, gets the place too
; @retval  eax  1 if Tex_Image is there, else 0
;
Read_Sprite:
.Read_Sprite_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the texture
.Read_Sprite_Find:
  mov       rcx, [rbx+Texture.name]                             ; load the name
  mov       edx, KIND_SPRITE                                    ; ask for a sprite
  call      WadFindKind                                         ; find the lump
  mov       esi, eax                                            ; keep number of the lump
  mov       ecx, eax                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Read_Sprite_Pop_Registers                          ; branch if there is none
  lea       rcx, [Tex_Image]                                    ; load the image
  mov       edx, esi                                            ; load number of the lump
  mov       rsi, rax                                            ; keep the lump
  call      Read_File                                           ; try PNG and JPG
  test      eax, eax                                            ; test result
  jz        .Read_Sprite_Patch                                  ; branch if it is a patch
  mov       rcx, rbx                                            ; load the texture
  mov       rdx, rsi                                            ; load the lump
  call      Read_Place                                          ; read the place
  mov       eax, 1                                              ; load result, the image is there
  jmp       .Read_Sprite_Pop_Registers                          ; branch to the end
.Read_Sprite_Patch:
  cmp       dword [rsi+Lump.size], 8                            ; compare with the size of the head
  jb        .Read_Sprite_Pop_Registers                          ; branch if it is cut off
  mov       r9, [rsi+Lump.data]                                 ; load address of the patch
  movsx     eax, word [r9+4]                                    ; load X of the place
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rbx+Texture.left], xmm0                            ; store it
  movsx     eax, word [r9+6]                                    ; load Y of the place
  cvtsi2ss  xmm0, eax                                           ; make a float of it
  movss     [rbx+Texture.top], xmm0                             ; store it
  lea       rcx, [Tex_Image]                                    ; load the image
  movzx     edx, word [r9]                                      ; load width
  movzx     r8d, word [r9+2]                                    ; load height
  call      Make_Image                                          ; make an empty image
  test      eax, eax                                            ; test result
  jz        .Read_Sprite_Pop_Registers                          ; branch if the size is wrong
  mov       rcx, rsi                                            ; load the patch
  xor       edx, edx                                            ; start in the first column
  xor       r8d, r8d                                            ; start in the first row
  call      Draw_Patch                                          ; draw it
  mov       eax, 1                                              ; load result, the image is there
.Read_Sprite_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds the picture of a texture.
;
; @details Whole textures come first, then the wanted kind, then the other.
;
; @param   rcx  texture with name and kind
; @retval  eax  1 if Tex_Image is there, else 0
;
Read_Picture:
.Read_Picture_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the texture
.Read_Picture_Sprite:
  cmp       dword [rbx+Texture.kind], KIND_SPRITE               ; compare with a sprite
  jne       .Read_Picture_Whole                                 ; branch if it is none
  call      Read_Sprite                                         ; read the sprite
  jmp       .Read_Picture_Pop_Registers                         ; branch to the end
.Read_Picture_Whole:
  mov       rcx, [rbx+Texture.name]                             ; load the name
  mov       edx, KIND_TEXTURE                                   ; ask for a whole texture
  call      WadFindKind                                         ; find the lump
  lea       rcx, [Tex_Image]                                    ; load the image
  mov       edx, eax                                            ; load number of the lump
  call      Read_File                                           ; read the file
  test      eax, eax                                            ; test result
  jnz       .Read_Picture_Pop_Registers                         ; branch if it is done
  cmp       dword [rbx+Texture.kind], KIND_FLAT                 ; compare with a floor
  je        .Read_Picture_Flat                                  ; branch if a floor is wanted
  mov       rcx, [rbx+Texture.name]                             ; load the name
  call      Read_Wall                                           ; try a wall
  test      eax, eax                                            ; test result
  jnz       .Read_Picture_Pop_Registers                         ; branch if it is done
.Read_Picture_Flat:
  lea       rcx, [Tex_Image]                                    ; load the image
  mov       rdx, [rbx+Texture.name]                             ; load the name
  call      Read_Flat                                           ; try a floor
  test      eax, eax                                            ; test result
  jnz       .Read_Picture_Pop_Registers                         ; branch if it is done
  mov       rcx, [rbx+Texture.name]                             ; load the name
  call      Read_Wall                                           ; try a wall
.Read_Picture_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Exchanges the pixels for a sharp version.
;
; @details The texture keeps its size on the map.
;
; @param   rcx  texture
; @retval  eax  1 if there is a sharp version, else 0
;
Read_Sharp:
.new                          equ 32                            ; place of the new image
.Read_Sharp_Push_Registers:
  sub       rsp, 72                                             ; reserve space on the stack
.Read_Sharp_Find:
  mov       rcx, [rcx+Texture.name]                             ; load the name
  mov       edx, KIND_SHARP                                     ; ask for a sharp version
  call      WadFindKind                                         ; find the lump
  lea       rcx, [rsp+.new]                                     ; load the new image
  mov       edx, eax                                            ; load number of the lump
  call      Read_File                                           ; read the file
  test      eax, eax                                            ; test result
  jz        .Read_Sharp_Pop_Registers                           ; branch if there is none
  mov       rcx, [Tex_Image+Image.data]                         ; load the old pixels
  call      MemFree                                             ; release them
  movups    xmm0, [rsp+.new]                                    ; load the first part of the new image
  movups    [Tex_Image], xmm0                                   ; store the first part
  mov       rax, [rsp+.new+16]                                  ; load the rest
  mov       [Tex_Image+16], rax                                 ; store the rest
  mov       eax, 1                                              ; load result, the pixels are sharp
.Read_Sharp_Pop_Registers:
  add       rsp, 72                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Sends the image to the graphics card.
;
; @details Old textures keep their hard pixels up close. Everything is smooth
;          far away and on slanted surfaces.
;
; @param   ecx  1 for a smooth picture up close, 0 for hard pixels
; @retval  eax  number on the graphics card
;
Send_Image:
.texture                      equ 32                            ; place of the texture of raylib
.copy                         equ 56                            ; place of the copy of the image
.Send_Image_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 88                                             ; reserve space on the stack
  mov       ebx, RL_LINEAR                                      ; load the smooth filter
  mov       eax, RL_NEAREST                                     ; load the filter for hard pixels
  test      ecx, ecx                                            ; test which one is wanted
  cmovz     ebx, eax                                            ; use hard pixels
.Send_Image_Load:
  movups    xmm0, [Tex_Image]                                   ; load the first part of the image
  movups    [rsp+.copy], xmm0                                   ; store the first part
  mov       rax, [Tex_Image+16]                                 ; load the rest
  mov       [rsp+.copy+16], rax                                 ; store the rest
  lea       rcx, [rsp+.texture]                                 ; load address of the result
  lea       rdx, [rsp+.copy]                                    ; load the copy
  call      LoadTextureFromImage                                ; send the pixels
  lea       rcx, [rsp+.texture]                                 ; load the texture
  call      GenTextureMipmaps                                   ; make smaller sizes
  mov       esi, [rsp+.texture]                                 ; keep the number
.Send_Image_Filter:
  mov       ecx, esi                                            ; load the number
  mov       edx, RL_TEXTURE_MIN_FILTER                          ; ask for the filter far away
  mov       r8d, RL_MIP_LINEAR                                  ; load the smoothest filter
  call      rlTextureParameters                                 ; set the filter
  mov       ecx, esi                                            ; load the number
  mov       edx, RL_TEXTURE_MAG_FILTER                          ; ask for the filter up close
  mov       r8d, ebx                                            ; load the filter
  call      rlTextureParameters                                 ; set the filter
  mov       ecx, esi                                            ; load the number
  mov       edx, RL_ANISOTROPIC                                 ; ask for slanted surfaces
  mov       r8d, ANISOTROPY                                     ; load the quality
  call      rlTextureParameters                                 ; set the quality
  mov       rcx, [Tex_Image+Image.data]                         ; load the pixels
  call      MemFree                                             ; release them
  mov       eax, esi                                            ; load the number
.Send_Image_Pop_Registers:
  add       rsp, 88                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Loads one texture.
;
; @details If the picture is missing, the log says so and the surface shows a
;          single gray pixel.
;
; @param   rcx  texture with name and kind
; @retval  None
;
Load_Texture:
.Load_Texture_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the texture
.Load_Texture_Read:
  call      Read_Picture                                        ; find the picture
  test      eax, eax                                            ; test result
  jnz       .Load_Texture_Size                                  ; branch if it is there
  mov       ecx, LOG_WARNING                                    ; load level of the message
  lea       rdx, [Tex_Missing]                                  ; load the message
  mov       r8, rbx                                             ; load the name
  call      TraceLog                                            ; write the message
  lea       rcx, [Tex_Image]                                    ; load the image
  mov       edx, 1                                              ; load width
  mov       r8d, 1                                              ; load height
  call      Make_Image                                          ; make one pixel
  mov       rax, [Tex_Image+Image.data]                         ; load address of the pixel
  mov       dword [rax], GRAY                                   ; make it gray
.Load_Texture_Size:
  cvtsi2ss  xmm0, dword [Tex_Image+Image.width]                 ; load width as a float
  movss     [rbx+Texture.width], xmm0                           ; store width
  cvtsi2ss  xmm0, dword [Tex_Image+Image.height]                ; load height as a float
  movss     [rbx+Texture.height], xmm0                          ; store height
  mov       rcx, rbx                                            ; load the texture
  call      Read_Sharp                                          ; look for a sharp version
  mov       ecx, eax                                            ; smooth up close if it is sharp
  call      Send_Image                                          ; send it to the graphics card
  mov       [rbx+Texture.id], eax                               ; store the number
.Load_Texture_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds the place of a texture among all others.
;
; @details An animation is a row of textures between two names, as they lie in the WAD.
;
; @param   rcx  packed name
; @param   edx  KIND_FLAT or 0
; @retval  eax  place, or -1
;
global TexPlace
TexPlace:
.TexPlace_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; load the name
  test      edx, edx                                            ; test for a floor
  jnz       .TexPlace_Flat                                      ; branch if it is one
  mov       rcx, "TEXTURE2"                                     ; load name of the second list
  mov       rdx, rbx                                            ; load the name
  call      Find_Definition                                     ; look there
  mov       ecx, [Tex_Index]                                    ; load its place
  test      rax, rax                                            ; test for the definition
  jnz       .TexPlace_Return                                    ; branch if it is there
  mov       rcx, "TEXTURE1"                                     ; load name of the first list
  mov       rdx, rbx                                            ; load the name
  call      Find_Definition                                     ; look there
  mov       ecx, [Tex_Index]                                    ; load its place
  or        ecx, FIRST_LIST                                     ; mark the list
  test      rax, rax                                            ; test for the definition
  jnz       .TexPlace_Return                                    ; branch if it is there
  mov       ecx, -1                                             ; load no place
.TexPlace_Return:
  mov       eax, ecx                                            ; load the result
  jmp       .TexPlace_Pop_Registers                             ; branch to the end
.TexPlace_Flat:
  call      WadFindKind                                         ; the number of the lump is the place
.TexPlace_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds the name of the texture at a place.
;
; @details The opposite of TexPlace.
;
; @param   ecx  place
; @param   edx  KIND_FLAT or 0
; @retval  rax  packed name, or 0
;
global TexName
TexName:
.TexName_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve space on the stack
  mov       ebx, ecx                                            ; load the place
  test      edx, edx                                            ; test for a floor
  jnz       .TexName_Flat                                       ; branch if it is one
  mov       rcx, "TEXTURE2"                                     ; load name of the second list
  mov       rax, "TEXTURE1"                                     ; load name of the first list
  btr       ebx, 24                                             ; test and remove the mark of the list
  cmovc     rcx, rax                                            ; use the first list if it is marked
  call      WadFind                                             ; find the list
  mov       ecx, eax                                            ; load its number
  call      WadGetLump                                          ; get the list
  test      rax, rax                                            ; test address
  jz        .TexName_Pop_Registers                              ; branch if there is none
  mov       r8d, [rax+Lump.size]                                ; load its size
  mov       rcx, [rax+Lump.data]                                ; load its contents
  xor       eax, eax                                            ; nothing is found yet
  lea       r9, [rbx*4+8]                                       ; calculate the end of the entry
  cmp       r9, r8                                              ; compare with the size
  ja        .TexName_Pop_Registers                              ; branch if it is not there
  mov       r9d, [rcx+rbx*4+4]                                  ; load position of the definition
  lea       r10, [r9+DEFINITION_BYTES]                          ; calculate its end
  cmp       r10, r8                                             ; compare with the size
  ja        .TexName_Pop_Registers                              ; branch if it is not there
  add       rcx, r9                                             ; calculate its address
  call      WadPackName                                         ; get the name
  jmp       .TexName_Pop_Registers                              ; branch to the end
.TexName_Flat:
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address
  jz        .TexName_Pop_Registers                              ; branch if there is none
  mov       rax, [rax+Lump.name]                                ; load its name
.TexName_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds a texture and loads it the first time.
;
; @details The name "-" means no texture, F_SKY1 means the sky.
;
; @param   rcx  address of the name, up to eight letters
; @param   edx  KIND_FLAT for floors, KIND_SPRITE for sprites, 0 for walls
; @retval  eax  number of the texture, TEXTURE_NONE if there is none
;
global TexFind
TexFind:
.TexFind_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       esi, edx                                            ; keep the kind
  call      WadPackName                                         ; pack the name
  mov       rcx, rax                                            ; keep the name
.TexFind_Special:
  xor       eax, eax                                            ; load result, no texture
  test      rcx, rcx                                            ; test for an empty name
  jz        .TexFind_Pop_Registers                              ; branch if it is empty
  cmp       rcx, '-'                                            ; compare with no texture
  je        .TexFind_Pop_Registers                              ; branch if none is wanted
  mov       eax, TEXTURE_SKY                                    ; load result, the sky
  mov       rdx, "F_SKY1"                                       ; load name of the sky
  cmp       rcx, rdx                                            ; compare the names
  je        .TexFind_Pop_Registers                              ; branch if it is the sky
.TexFind_Search:
  mov       eax, [Tex_Count]                                    ; load number of textures
  lea       rbx, [Tex_Table]                                    ; load address of the table
.TexFind_Next:
  sub       eax, 1                                              ; go to the texture in front
  js        .TexFind_New                                        ; branch if it is not loaded
  mov       edx, eax                                            ; copy the number
  shl       edx, 5                                              ; multiply by the size of a texture
  cmp       [rbx+rdx+Texture.name], rcx                         ; compare the names
  jne       .TexFind_Next                                       ; branch if they differ
  cmp       [rbx+rdx+Texture.kind], esi                         ; compare the kinds
  jne       .TexFind_Next                                       ; branch if they differ
  jmp       .TexFind_Pop_Registers                              ; branch to the end, it is found
.TexFind_New:
  xor       eax, eax                                            ; load result, no texture
  mov       edx, [Tex_Count]                                    ; load number of textures
  cmp       edx, MAX_TEXTURES                                   ; compare with the most textures
  jae       .TexFind_Pop_Registers                              ; branch if the table is full
  inc       dword [Tex_Count]                                   ; count the texture
  shl       edx, 5                                              ; multiply by the size of a texture
  add       rbx, rdx                                            ; calculate address of the texture
  mov       [rbx+Texture.name], rcx                             ; store the name
  mov       [rbx+Texture.kind], esi                             ; store the kind
  mov       rcx, rbx                                            ; load the texture
  call      Load_Texture                                        ; load it
  mov       eax, [Tex_Count]                                    ; load number of textures
  dec       eax                                                 ; calculate the number of this one
.TexFind_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Tex_Half:
  dd        0.5                                                 ; one half
Tex_Sky_Name:
  db        "SKY1", 0, 0, 0, 0                                  ; name of the sky
Tex_Png:
  db        ".png", 0                                           ; extension of PNG
Tex_Jpg:
  db        ".jpg", 0                                           ; extension of JPG
Tex_Missing:
  db        "TEXTURE: %.8s is missing", 0                       ; message for the log

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Tex_Count
global Tex_Table
  alignb    16                                                  ; pictures need multiples of 16
Tex_Table:
  resb      Texture_size*MAX_TEXTURES                           ; all textures
Tex_Image:
  resb      Image_size                                          ; picture that is made now
Tex_Palette:
  resd      256                                                 ; colors of the game
Tex_Count:
  resd      1                                                   ; number of textures
Tex_File:
  resd      1                                                   ; file of the last definition
Tex_Index:
  resd      1                                                   ; place of the last definition in its list
