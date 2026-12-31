;
; FILE: music.asm
;
; DESCRIPTION:
; FighterVex Music. Plays one piece of music again and again. It is a file next to
; the exe, or a lump that SLADE put into a WAD. OGG, MP3, FLAC, WAV and QOA
; work, the file type comes from the first bytes.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern ConfigPath
extern FileExists
extern IsMusicValid
extern LoadFileData
extern LoadMusicStreamFromMemory
extern PlayMusicStream
extern StopMusicStream
extern UnloadFileData
extern UnloadMusicStream
extern UpdateMusicStream
extern WadFind
extern WadGetLump
extern WadPackName

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Copies the music for a call.
;
; @details A large structure goes to a function as the address of a copy,
;          which the function may change.
;
; @param   rcx  address of the copy
; @retval  rcx  the same address, ready for the call
;
Copy_Music:
.Copy_Music_Start:
  movups    xmm0, [Music_Stream]                                ; load the first 16 bytes
  movups    xmm1, [Music_Stream+16]                             ; load the next 16 bytes
  movups    xmm2, [Music_Stream+32]                             ; load the next 16 bytes
  mov       rax, [Music_Stream+48]                              ; load the last 8 bytes
  movups    [rcx], xmm0                                         ; store the first 16 bytes
  movups    [rcx+16], xmm1                                      ; store the next 16 bytes
  movups    [rcx+32], xmm2                                      ; store the next 16 bytes
  mov       [rcx+48], rax                                       ; store the last 8 bytes
  ret                                                           ; return to caller

;
; @brief   Finds the type of a piece of music.
;
; @details Compares the first four bytes with a table. An MP3 without a mark
;          starts with eleven set bits.
;
; @param   rcx  address of the music
; @param   edx  size in bytes
; @retval  rax  file extension, or 0 if the type is unknown
;
Find_Type:
.Find_Type_Start:
  xor       eax, eax                                            ; load result, unknown
  cmp       edx, 4                                              ; compare with the shortest mark
  jl        .Find_Type_Return                                   ; branch if the music is too short
  mov       edx, [rcx]                                          ; load the first four bytes
  lea       r8, [Music_Types]                                   ; load address of the table
.Find_Type_Next:
  mov       rax, [r8+8]                                         ; load the file extension
  test      rax, rax                                            ; test for the end of the table
  jz        .Find_Type_Return                                   ; branch if no type is left
  mov       ecx, edx                                            ; load the first four bytes
  and       ecx, [r8+4]                                         ; keep the bits that count
  cmp       ecx, [r8]                                           ; compare with the mark
  lea       r8, [r8+16]                                         ; go to the next type
  jne       .Find_Type_Next                                     ; branch if they differ
.Find_Type_Return:
  ret                                                           ; return to caller

;
; @brief   Finds the data of a piece of music.
;
; @details A file next to the exe comes first, then a lump.
;
; @param   rcx  name of the file or the lump
; @param   rdx  address that receives the size
; @retval  rax  address of the data, or 0 if there is none
;
Find_Data:
.Find_Data_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the name
  mov       rsi, rdx                                            ; keep address of the size
.Find_Data_File:
  call      ConfigPath                                          ; get the whole path
  mov       rdi, rax                                            ; keep the path
  mov       rcx, rax                                            ; load the path
  call      FileExists                                          ; look for the file
  test      al, al                                              ; test result
  jz        .Find_Data_Lump                                     ; branch if there is none
  mov       rcx, rdi                                            ; load the path
  mov       rdx, rsi                                            ; load address of the size
  call      LoadFileData                                        ; read the file
  mov       [Music_File], rax                                   ; keep the file to release it later
  jmp       .Find_Data_Pop_Registers                            ; branch to the end
.Find_Data_Lump:
  mov       rcx, rbx                                            ; load the name
  call      WadPackName                                         ; pack the name
  mov       rcx, rax                                            ; load the packed name
  call      WadFind                                             ; find the lump
  mov       ecx, eax                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Find_Data_Pop_Registers                            ; branch if there is none
  mov       ecx, [rax+Lump.size]                                ; load size of the lump
  mov       [rsi], ecx                                          ; store the size
  mov       rax, [rax+Lump.data]                                ; load address of the contents
.Find_Data_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Plays music that repeats without end.
;
; @details Stops the music from before. If the name is unknown or the type is
;          not supported, it stays silent.
;
; @param   rcx  name of the file or the lump, or 0 for silence
; @retval  eax  1 if music plays, else 0
;
global MusicPlay
MusicPlay:
.copy                         equ 32                            ; place of the copy
.size                         equ 88                            ; place of the size
.MusicPlay_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 96                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the name
.MusicPlay_Find:
  call      MusicStop                                           ; stop the music from before
  test      rbx, rbx                                            ; test for silence
  jz        .MusicPlay_Fail                                     ; branch if no music is wanted
  mov       rcx, rbx                                            ; load the name
  lea       rdx, [rsp+.size]                                    ; load address of the size
  call      Find_Data                                           ; find the data
  test      rax, rax                                            ; test address of the data
  jz        .MusicPlay_Fail                                     ; branch if there is none
  mov       rbx, rax                                            ; keep the data
  mov       rcx, rax                                            ; load the data
  mov       edx, [rsp+.size]                                    ; load the size
  call      Find_Type                                           ; find the type
  test      rax, rax                                            ; test the type
  jz        .MusicPlay_Fail                                     ; branch if it is unknown
.MusicPlay_Load:
  lea       rcx, [Music_Stream]                                 ; load address for the music
  mov       rdx, rax                                            ; load the type
  mov       r8, rbx                                             ; load the data
  mov       r9d, [rsp+.size]                                    ; load the size
  call      LoadMusicStreamFromMemory                           ; prepare the music
  lea       rcx, [rsp+.copy]                                    ; load address of the copy
  call      Copy_Music                                          ; copy the music
  call      IsMusicValid                                        ; check the music
  movzx     eax, al                                             ; keep the result byte only
  mov       [Music_On], eax                                     ; remember if music plays
  test      eax, eax                                            ; test result
  jz        .MusicPlay_Fail                                     ; branch if it is broken
  mov       byte [Music_Stream+Music.looping], 1                ; repeat without end
  lea       rcx, [rsp+.copy]                                    ; load address of the copy
  call      Copy_Music                                          ; copy the music
  call      PlayMusicStream                                     ; start the music
  mov       eax, 1                                              ; load result, music plays
  jmp       .MusicPlay_Pop_Registers                            ; branch to the end
.MusicPlay_Fail:
  xor       eax, eax                                            ; load result, it is silent
.MusicPlay_Pop_Registers:
  add       rsp, 96                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Keeps the music going.
;
; @details Must run in every frame, or the sound breaks up.
;
; @param   None
; @retval  None
;
global MusicUpdate
MusicUpdate:
.copy                         equ 32                            ; place of the copy
.MusicUpdate_Push_Registers:
  sub       rsp, 88                                             ; reserve space on the stack
.MusicUpdate_Fill:
  cmp       dword [Music_On], 0                                 ; test for silence
  je        .MusicUpdate_Pop_Registers                          ; branch if no music plays
  lea       rcx, [rsp+.copy]                                    ; load address of the copy
  call      Copy_Music                                          ; copy the music
  call      UpdateMusicStream                                   ; decode the next piece
.MusicUpdate_Pop_Registers:
  add       rsp, 88                                             ; release the stack
  ret                                                           ; return to caller

;
; @brief   Stops the music and releases it.
;
; @details Does nothing if it is silent.
;
; @param   None
; @retval  None
;
global MusicStop
MusicStop:
.copy                         equ 32                            ; place of the copy
.MusicStop_Push_Registers:
  sub       rsp, 88                                             ; reserve space on the stack
.MusicStop_Stream:
  cmp       dword [Music_On], 0                                 ; test for silence
  je        .MusicStop_File                                     ; branch if no music plays
  lea       rcx, [rsp+.copy]                                    ; load address of the copy
  call      Copy_Music                                          ; copy the music
  call      StopMusicStream                                     ; stop the sound
  lea       rcx, [rsp+.copy]                                    ; load address of the copy
  call      Copy_Music                                          ; copy the music
  call      UnloadMusicStream                                   ; release the decoder
  mov       dword [Music_On], 0                                 ; remember that it is silent
.MusicStop_File:
  mov       rcx, [Music_File]                                   ; load the file
  test      rcx, rcx                                            ; test for a file
  jz        .MusicStop_Pop_Registers                            ; branch if it was a lump
  call      UnloadFileData                                      ; release the file
  mov       qword [Music_File], 0                               ; forget the file
.MusicStop_Pop_Registers:
  add       rsp, 88                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

  align     8                                                   ; addresses need multiples of 8
Music_Types:
  dd        "OggS", 0xFFFFFFFF                                  ; mark of OGG
  dq        Music_Ogg                                           ; extension of OGG
  dd        "RIFF", 0xFFFFFFFF                                  ; mark of WAV
  dq        Music_Wav                                           ; extension of WAV
  dd        "fLaC", 0xFFFFFFFF                                  ; mark of FLAC
  dq        Music_Flac                                          ; extension of FLAC
  dd        "qoaf", 0xFFFFFFFF                                  ; mark of QOA
  dq        Music_Qoa                                           ; extension of QOA
  dd        "ID3", 0x00FFFFFF                                   ; mark of MP3 with a title
  dq        Music_Mp3                                           ; extension of MP3
  dd        0xE0FF, 0xE0FF                                      ; mark of MP3 without a title
  dq        Music_Mp3                                           ; extension of MP3
  dq        0, 0                                                ; end of the table
Music_Ogg:
  db        ".ogg", 0                                           ; extension of OGG
Music_Wav:
  db        ".wav", 0                                           ; extension of WAV
Music_Flac:
  db        ".flac", 0                                          ; extension of FLAC
Music_Qoa:
  db        ".qoa", 0                                           ; extension of QOA
Music_Mp3:
  db        ".mp3", 0                                           ; extension of MP3

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

  alignb    8                                                   ; addresses need multiples of 8
Music_Stream:
  resb      Music_size                                          ; music that plays
Music_File:
  resq      1                                                   ; file of the music, or 0
global Music_On
Music_On:
  resd      1                                                   ; 1 while music plays
