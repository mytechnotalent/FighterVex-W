;
; FILE: wad.asm
;
; DESCRIPTION:
; FighterVex WAD Files. Loads the WAD files that Ultimate Doom Builder and SLADE
; save, and keeps one table of all lumps. A later lump replaces an earlier
; one with the same name. Broken files are refused, never trusted.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern GetFileName
extern LoadFileData
extern MemFree
extern MemRealloc
extern strncpy
extern UnloadFileData

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Turns a lump name into one number.
;
; @details Letters become capitals and everything after the end is zero, so
;          two names are equal exactly when their numbers are equal.
;
; @param   rcx  address of the name, ended by zero or eight letters long
; @retval  rax  packed name
;
global WadPackName
WadPackName:
.WadPackName_Start:
  xor       edx, edx                                            ; start with the first letter
  mov       [rsp+8], rdx                                        ; clear the name in the shadow space
.WadPackName_Letter:
  movzx     eax, byte [rcx+rdx]                                 ; load the next letter
  test      eax, eax                                            ; test for the end of the name
  jz        .WadPackName_Return                                 ; branch if the name ends
  cmp       eax, 'a'                                            ; compare with the first small letter
  jb        .WadPackName_Store                                  ; branch if it is no small letter
  cmp       eax, 'z'                                            ; compare with the last small letter
  ja        .WadPackName_Store                                  ; branch if it is no small letter
  sub       eax, 'a'-'A'                                        ; make it a capital
.WadPackName_Store:
  mov       [rsp+8+rdx], al                                     ; store the letter
  inc       edx                                                 ; go to the next letter
  cmp       edx, 8                                              ; compare with the longest name
  jb        .WadPackName_Letter                                 ; branch until eight letters are done
.WadPackName_Return:
  mov       rax, [rsp+8]                                        ; load the whole name as one number
  ret                                                           ; return to caller

;
; @brief   Checks the header of a WAD file.
;
; @details The directory must lie inside the file. The sum has 64 bits, so
;          huge numbers in a broken file cannot wrap around.
;
; @param   rcx  address of the file
; @param   edx  size of the file in bytes
; @retval  eax  1 if the file is a WAD, else 0
;
Check_Header:
.Check_Header_Start:
  cmp       edx, WAD_HEADER_SIZE                                ; compare with the smallest WAD
  jl        .Check_Header_Bad                                   ; branch if the file is too short
  cmp       dword [rcx], IWAD_MAGIC                             ; compare with a complete WAD
  je        .Check_Header_Range                                 ; branch if it is one
  cmp       dword [rcx], PWAD_MAGIC                             ; compare with a WAD that adds
  jne       .Check_Header_Bad                                   ; branch if it is no WAD at all
.Check_Header_Range:
  mov       eax, [rcx+4]                                        ; load number of lumps
  test      eax, eax                                            ; test for a negative number
  js        .Check_Header_Bad                                   ; branch if the number is broken
  mov       r8d, [rcx+8]                                        ; load place of the directory
  test      r8d, r8d                                            ; test for a negative place
  js        .Check_Header_Bad                                   ; branch if the place is broken
  shl       rax, 4                                              ; 16 bytes for each lump
  add       rax, r8                                             ; add place of the directory
  mov       edx, edx                                            ; clear the upper half of the size
  cmp       rax, rdx                                            ; compare end of the directory with the size
  ja        .Check_Header_Bad                                   ; branch if the directory is cut off
  mov       eax, 1                                              ; load result, the file is good
  ret                                                           ; return to caller
.Check_Header_Bad:
  xor       eax, eax                                            ; load result, the file is broken
  ret                                                           ; return to caller

;
; @brief   Makes room in the lump table.
;
; @details The table may move, so addresses into it are only valid until the
;          next WAD file is loaded.
;
; @param   ecx  number of lumps to add
; @retval  eax  1 if there is room, else 0
;
global WadGrow
WadGrow:
.WadGrow_Push_Registers:
  sub       rsp, 40                                             ; reserve shadow space
.WadGrow_Size:
  mov       eax, [Wad_Lump_Count]                               ; load number of lumps so far
  mov       ecx, ecx                                            ; clear the upper half
  add       rax, rcx                                            ; add the new ones
  imul      rdx, rax, Lump_size                                 ; multiply by the size of a lump
  cmp       rdx, MAX_TABLE_BYTES                                ; compare with the largest table
  ja        .WadGrow_Fail                                       ; branch if it is too large
  test      edx, edx                                            ; test for an empty table
  jz        .WadGrow_Done                                       ; branch if there is nothing to store
  mov       rcx, [Wad_Lumps]                                    ; load address of the old table
  call      MemRealloc                                          ; make the table larger
  test      rax, rax                                            ; test address of the new table
  jz        .WadGrow_Fail                                       ; branch if memory is full
  mov       [Wad_Lumps], rax                                    ; store address of the new table
.WadGrow_Done:
  mov       eax, 1                                              ; load result, there is room
  jmp       .WadGrow_Pop_Registers                              ; branch to the end
.WadGrow_Fail:
  xor       eax, eax                                            ; load result, there is no room
.WadGrow_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Keeps track of the markers in a WAD file.
;
; @details Pictures for floors lie between F_START and F_END. The same name can
;          mean something else outside of the markers.
;
; @param   rcx  packed name of the lump
; @retval  eax  kind of the lump, see KIND_ names
;
Change_Kind:
.Change_Kind_Start:
  lea       rdx, [Wad_Markers]                                  ; load address of the table
.Change_Kind_Next:
  mov       r8, [rdx]                                           ; load name of the marker
  test      r8, r8                                              ; test for the end of the table
  jz        .Change_Kind_Return                                 ; branch if the lump is no marker
  add       rdx, 16                                             ; go to the next marker
  cmp       r8, rcx                                             ; compare the names
  jne       .Change_Kind_Next                                   ; branch if they differ
  mov       eax, [rdx-8]                                        ; load the kind that starts here
  mov       [Wad_Kind], eax                                     ; remember it for the next lumps
.Change_Kind_Return:
  mov       eax, [Wad_Kind]                                     ; load the kind
  ret                                                           ; return to caller

;
; @brief   Copies one directory entry into the lump table.
;
; @details A lump that reaches outside of the file becomes empty.
;
; @param   rcx  WAD file
; @param   rdx  directory entry on disk
; @param   r8   lump that is filled
; @retval  None
;
Copy_Lump:
.Copy_Lump_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, r8                                             ; keep the lump
.Copy_Lump_Range:
  mov       r9d, [rdx+DiskLump.position]                        ; load place in the file
  mov       r10d, [rdx+DiskLump.size]                           ; load size
  lea       r11, [r9+r10]                                       ; calculate the end with 64 bits
  mov       eax, [rcx+WadFile.size]                             ; load size of the file
  cmp       r11, rax                                            ; compare the end with the size
  jbe       .Copy_Lump_Store                                    ; branch if the lump is inside
  xor       r9d, r9d                                            ; point to the start of the file
  xor       r10d, r10d                                          ; make the lump empty
.Copy_Lump_Store:
  add       r9, [rcx+WadFile.data]                              ; add address of the file
  mov       [rbx+Lump.data], r9                                 ; store address of the contents
  mov       [rbx+Lump.size], r10d                               ; store size
  mov       eax, [Wad_File_Count]                               ; load number of this file
  mov       [rbx+Lump.file], eax                                ; store number of the file
  lea       rcx, [rdx+DiskLump.name]                            ; load address of the name on disk
  call      WadPackName                                         ; pack the name
  mov       [rbx+Lump.name], rax                                ; store the name
  mov       rcx, rax                                            ; load the name
  call      Change_Kind                                         ; look for a marker
  mov       [rbx+Lump.kind], eax                                ; store what the markers say
.Copy_Lump_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Adds all lumps of a WAD file to the table.
;
; @details The order of the file stays, because the lumps of a map are found
;          by their place behind the map name.
;
; @param   rcx  WAD file with data, size and count
; @retval  eax  1 if all lumps are added, else 0
;
Add_Lumps:
.Add_Lumps_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  push      r12                                                 ; push r12 to the stack
  sub       rsp, 40                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the WAD file
.Add_Lumps_Room:
  mov       ecx, [rbx+WadFile.count]                            ; load number of lumps
  call      WadGrow                                             ; make room for them
  test      eax, eax                                            ; test result
  jz        .Add_Lumps_Pop_Registers                            ; branch if memory is full
  mov       rax, [rbx+WadFile.data]                             ; load address of the file
  mov       esi, [rax+8]                                        ; load place of the directory
  add       rsi, rax                                            ; calculate address of the directory
  mov       eax, [Wad_Lump_Count]                               ; load number of lumps so far
  imul      rdi, rax, Lump_size                                 ; calculate place of the first new lump
  add       rdi, [Wad_Lumps]                                    ; add address of the table
  mov       dword [Wad_Kind], KIND_NONE                         ; start outside of all markers
  mov       r12d, [rbx+WadFile.count]                           ; load number of lumps to copy
  add       [Wad_Lump_Count], r12d                              ; count the new lumps
.Add_Lumps_Next:
  sub       r12d, 1                                             ; count down
  js        .Add_Lumps_Done                                     ; branch if all lumps are copied
  mov       rcx, rbx                                            ; load the WAD file
  mov       rdx, rsi                                            ; load the directory entry
  mov       r8, rdi                                             ; load the lump
  call      Copy_Lump                                           ; copy one lump
  add       rsi, DiskLump_size                                  ; go to the next entry
  add       rdi, Lump_size                                      ; go to the next lump
  jmp       .Add_Lumps_Next                                     ; repeat for the next lump
.Add_Lumps_Done:
  mov       eax, 1                                              ; load result, all lumps are there
.Add_Lumps_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       r12                                                 ; pop r12 from the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Loads one WAD file.
;
; @details The file stays in memory, because all lumps point into it.
;
; @param   rcx  path of the file
; @retval  eax  1 if loaded, else 0
;
global WadAdd
WadAdd:
.size                         equ 32                            ; place of the file size
.WadAdd_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 48                                             ; reserve space on the stack
  mov       rsi, rcx                                            ; keep the path
.WadAdd_Read:
  cmp       dword [Wad_File_Count], MAX_WADS                    ; compare with the most files
  jae       .WadAdd_Fail                                        ; branch if there are too many
  lea       rdx, [rsp+.size]                                    ; load address of the size
  call      LoadFileData                                        ; read the whole file
  test      rax, rax                                            ; test address of the file
  jz        .WadAdd_Fail                                        ; branch if it cannot be read
  mov       rdi, rax                                            ; keep address of the file
  mov       rcx, rax                                            ; load address of the file
  mov       edx, [rsp+.size]                                    ; load size
  call      Check_Header                                        ; check that it is a WAD
  test      eax, eax                                            ; test result
  jz        .WadAdd_Release                                     ; branch if it is broken
.WadAdd_Store:
  mov       eax, [Wad_File_Count]                               ; load number of files so far
  imul      eax, WadFile_size                                   ; calculate place of the new one
  lea       rbx, [Wad_Files]                                    ; load address of the first file
  add       rbx, rax                                            ; calculate address of the new file
  mov       [rbx+WadFile.data], rdi                             ; store address of the contents
  mov       eax, [rsp+.size]                                    ; load size
  mov       [rbx+WadFile.size], eax                             ; store size
  mov       eax, [rdi+4]                                        ; load number of lumps
  mov       [rbx+WadFile.count], eax                            ; store number of lumps
  mov       rcx, rsi                                            ; load the path
  call      GetFileName                                         ; find the name behind the folders
  lea       rcx, [rbx+WadFile.name]                             ; load address for the name
  mov       rdx, rax                                            ; load the name
  mov       r8d, 31                                             ; load most letters, a zero follows
  call      strncpy                                             ; copy the name
  mov       rcx, rbx                                            ; load the WAD file
  call      Add_Lumps                                           ; add its lumps to the table
  test      eax, eax                                            ; test result
  jz        .WadAdd_Release                                     ; branch if memory is full
  inc       dword [Wad_File_Count]                              ; count the file
  mov       eax, 1                                              ; load result, the file is loaded
  jmp       .WadAdd_Pop_Registers                               ; branch to the end
.WadAdd_Release:
  mov       rcx, rdi                                            ; load address of the file
  call      UnloadFileData                                      ; release the file
.WadAdd_Fail:
  xor       eax, eax                                            ; load result, nothing is loaded
.WadAdd_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds the newest lump with a name.
;
; @details Searches from the end, so a WAD file replaces the pictures and maps
;          of all files that were loaded before it.
;
; @param   rcx  packed name
; @retval  eax  number of the lump, or -1 if there is none
;
global WadFind
WadFind:
.WadFind_Start:
  mov       r8, [Wad_Lumps]                                     ; load address of the table
  mov       eax, [Wad_Lump_Count]                               ; load number of lumps
.WadFind_Next:
  sub       eax, 1                                              ; go to the lump in front
  js        .WadFind_Return                                     ; branch if no lump is left, eax is -1
  mov       edx, eax                                            ; copy the number
  shl       rdx, 5                                              ; multiply by the size of a lump
  cmp       [r8+rdx+Lump.name], rcx                             ; compare the names
  jne       .WadFind_Next                                       ; branch if they differ
.WadFind_Return:
  ret                                                           ; return to caller

;
; @brief   Finds the newest lump with a name and a kind.
;
; @details Needed for names that a wall and a floor share.
;
; @param   rcx  packed name
; @param   edx  kind, see KIND_ names
; @retval  eax  number of the lump, or -1 if there is none
;
global WadFindKind
WadFindKind:
.WadFindKind_Start:
  mov       r8, [Wad_Lumps]                                     ; load address of the table
  mov       eax, [Wad_Lump_Count]                               ; load number of lumps
.WadFindKind_Next:
  sub       eax, 1                                              ; go to the lump in front
  js        .WadFindKind_Return                                 ; branch if no lump is left, eax is -1
  mov       r9d, eax                                            ; copy the number
  shl       r9, 5                                               ; multiply by the size of a lump
  cmp       [r8+r9+Lump.name], rcx                              ; compare the names
  jne       .WadFindKind_Next                                   ; branch if they differ
  cmp       [r8+r9+Lump.kind], edx                              ; compare the kinds
  jne       .WadFindKind_Next                                   ; branch if they differ
.WadFindKind_Return:
  ret                                                           ; return to caller

;
; @brief   Finds the newest lump with a name in one file.
;
; @details Needed for lists that only fit to other lists of the same file.
;
; @param   rcx  packed name
; @param   edx  number of the file
; @retval  eax  number of the lump, or -1 if there is none
;
global WadFindFile
WadFindFile:
.WadFindFile_Start:
  mov       r8, [Wad_Lumps]                                     ; load address of the table
  mov       eax, [Wad_Lump_Count]                               ; load number of lumps
.WadFindFile_Next:
  sub       eax, 1                                              ; go to the lump in front
  js        .WadFindFile_Return                                 ; branch if no lump is left, eax is -1
  mov       r9d, eax                                            ; copy the number
  shl       r9, 5                                               ; multiply by the size of a lump
  cmp       [r8+r9+Lump.name], rcx                              ; compare the names
  jne       .WadFindFile_Next                                   ; branch if they differ
  cmp       [r8+r9+Lump.file], edx                              ; compare the files
  jne       .WadFindFile_Next                                   ; branch if they differ
.WadFindFile_Return:
  ret                                                           ; return to caller

;
; @brief   Gets one lump.
;
; @details The address is valid until the next WAD file is loaded.
;
; @param   ecx  number of the lump
; @retval  rax  address of the lump, or 0 if there is none
;
global WadGetLump
WadGetLump:
.WadGetLump_Start:
  xor       eax, eax                                            ; load result, no lump
  cmp       ecx, [Wad_Lump_Count]                               ; compare with the number of lumps
  jae       .WadGetLump_Return                                  ; branch if it is too large or negative
  mov       ecx, ecx                                            ; clear the upper half
  imul      rax, rcx, Lump_size                                 ; calculate place of the lump
  add       rax, [Wad_Lumps]                                    ; add address of the table
.WadGetLump_Return:
  ret                                                           ; return to caller

;
; @brief   Gets one WAD file.
;
; @details The number is in the lump as Lump.file.
;
; @param   ecx  number of the file
; @retval  rax  address of the file, or 0 if there is none
;
global WadGetFile
WadGetFile:
.WadGetFile_Start:
  xor       eax, eax                                            ; load result, no file
  cmp       ecx, [Wad_File_Count]                               ; compare with the number of files
  jae       .WadGetFile_Return                                  ; branch if it is too large or negative
  mov       ecx, ecx                                            ; clear the upper half
  imul      rcx, rcx, WadFile_size                              ; calculate place of the file
  lea       rax, [Wad_Files]                                    ; load address of the first file
  add       rax, rcx                                            ; calculate address of the file
.WadGetFile_Return:
  ret                                                           ; return to caller

;
; @brief   Releases all WAD files.
;
; @details Afterwards everything is empty and files can be loaded again.
;
; @param   None
; @retval  None
;
global WadUnload
WadUnload:
.WadUnload_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       ebx, [Wad_File_Count]                               ; load number of files
.WadUnload_Next:
  sub       ebx, 1                                              ; go to the file in front
  js        .WadUnload_Table                                    ; branch if all files are released
  imul      eax, ebx, WadFile_size                              ; calculate place of the file
  lea       rcx, [Wad_Files]                                    ; load address of the first file
  mov       rcx, [rcx+rax+WadFile.data]                         ; load address of its contents
  call      UnloadFileData                                      ; release the contents
  jmp       .WadUnload_Next                                     ; repeat for the next file
.WadUnload_Table:
  mov       rcx, [Wad_Lumps]                                    ; load address of the table
  call      MemFree                                             ; release the table
  xor       eax, eax                                            ; load zero
  mov       [Wad_Lumps], rax                                    ; forget the table
  mov       [Wad_Lump_Count], eax                               ; no lumps are left
  mov       [Wad_File_Count], eax                               ; no files are left
.WadUnload_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

  align     8                                                   ; addresses need multiples of 8
Wad_Markers:
  dq        "F_START", KIND_FLAT                                ; start of the floors
  dq        "FF_START", KIND_FLAT                               ; start of more floors
  dq        "F_END", KIND_NONE                                  ; end of the floors
  dq        "FF_END", KIND_NONE                                 ; end of more floors
  dq        "S_START", KIND_SPRITE                              ; start of the sprites
  dq        "SS_START", KIND_SPRITE                             ; start of more sprites
  dq        "S_END", KIND_NONE                                  ; end of the sprites
  dq        "SS_END", KIND_NONE                                 ; end of more sprites
  dq        "TX_START", KIND_TEXTURE                            ; start of whole textures
  dq        "TX_END", KIND_NONE                                 ; end of whole textures
  dq        "HI_START", KIND_SHARP                              ; start of sharp versions
  dq        "HI_END", KIND_NONE                                 ; end of sharp versions
  dq        0                                                   ; end of the table

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

global Wad_File_Count
global Wad_Files
global Wad_Lump_Count
global Wad_Lumps
  alignb    8                                                   ; addresses need multiples of 8
Wad_Lumps:
  resq      1                                                   ; address of the lump table
Wad_Files:
  resb      WadFile_size*MAX_WADS                               ; loaded files
Wad_Kind:
  resd      1                                                   ; what the last marker said
Wad_Lump_Count:
  resd      1                                                   ; number of lumps
Wad_File_Count:
  resd      1                                                   ; number of files
