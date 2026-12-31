;
; FILE: sound.asm
;
; DESCRIPTION:
; FighterVex Sounds. Plays the short sounds of a WAD file: the old format of Doom, or
; WAV and OGG files that SLADE imports. Every sound can overlap itself.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern LoadSoundAlias
extern LoadSoundFromWave
extern LoadWaveFromMemory
extern Player_View
extern PlaySound
extern SetSoundPan
extern SetSoundVolume
extern UnloadSound
extern UnloadSoundAlias
extern WadFind
extern WadGetLump

MAX_SOUNDS                    equ 128                           ; most different sounds
VOICES                        equ 4                             ; how often a sound overlaps itself
DOOM_HEAD                     equ 8                             ; bytes in front of the samples
DOOM_PAD                      equ 16                            ; samples at both ends that only repeat
WAV_MARK                      equ "RIFF"                        ; first four bytes of a WAV file
OGG_MARK                      equ "OggS"                        ; first four bytes of an OGG file
RIGHT                         equ 12                            ; way to the right in Player_View

; One sound that is loaded
struc Entry
  .name:                resq 1                                  ; packed name
  .voices:              resb VOICES*Sound_size                  ; the sound and its copies
  .next:                resd 1                                  ; copy that plays next
  .good:                resd 1                                  ; 1 if the sound can be played
endstruc

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Reads the samples of a lump.
;
; @details The old format has one byte per sample.
;
; @param   rcx  wave that is filled
; @param   rdx  lump
; @retval  eax  1 if there are samples, else 0
;
Read_Wave:
.Read_Wave_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the wave
.Read_Wave_Type:
  xor       eax, eax                                            ; load result, no samples
  mov       r9d, [rdx+Lump.size]                                ; load size of the lump
  cmp       r9d, DOOM_HEAD+2*DOOM_PAD                           ; compare with an empty sound
  jbe       .Read_Wave_Pop_Registers                            ; branch if there is nothing to hear
  mov       r8, [rdx+Lump.data]                                 ; load address of the lump
  lea       rdx, [Sound_Wav]                                    ; load extension of WAV
  cmp       dword [r8], WAV_MARK                                ; compare with WAV
  je        .Read_Wave_File                                     ; branch if it is WAV
  lea       rdx, [Sound_Ogg]                                    ; load extension of OGG
  cmp       dword [r8], OGG_MARK                                ; compare with OGG
  je        .Read_Wave_File                                     ; branch if it is OGG
.Read_Wave_Doom:
  cmp       word [r8], 3                                        ; compare with the number of the old format
  jne       .Read_Wave_Pop_Registers                            ; branch if it is something else
  mov       ecx, [r8+4]                                         ; load number of samples
  sub       r9d, DOOM_HEAD                                      ; calculate how many are in the lump
  cmp       ecx, r9d                                            ; compare both
  cmova     ecx, r9d                                            ; never read behind the lump
  sub       ecx, 2*DOOM_PAD                                     ; leave out both ends
  jbe       .Read_Wave_Pop_Registers                            ; branch if nothing is left
  mov       [rbx+Wave.frames], ecx                              ; store number of samples
  movzx     ecx, word [r8+2]                                    ; load samples per second
  mov       [rbx+Wave.rate], ecx                                ; store them
  mov       dword [rbx+Wave.sample_size], 8                     ; store bits per sample
  mov       dword [rbx+Wave.channels], 1                        ; store number of channels
  add       r8, DOOM_HEAD+DOOM_PAD                              ; go to the first sample
  mov       [rbx+Wave.data], r8                                 ; store its address
  mov       eax, 1                                              ; load result, there are samples
  jmp       .Read_Wave_Pop_Registers                            ; branch to the end
.Read_Wave_File:
  mov       rcx, rbx                                            ; load the wave
  call      LoadWaveFromMemory                                  ; decode the file
  xor       eax, eax                                            ; load result, no samples
  cmp       qword [rbx+Wave.data], 0                            ; test the samples
  setne     al                                                  ; set result if there are any
.Read_Wave_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds the lump of a sound.
;
; @details A WAD file can replace the sounds that are inside of the exe.
;
; @param   rcx  packed name
; @retval  rax  lump, or 0 if there is none
;
Find_Lump:
.Find_Lump_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
  mov       rbx, rcx                                            ; keep the name
.Find_Lump_Wad:
  call      WadFind                                             ; find the lump in the WAD files
  mov       ecx, eax                                            ; load number of the lump
  call      WadGetLump                                          ; get the lump
  test      rax, rax                                            ; test address of the lump
  jnz       .Find_Lump_Pop_Registers                            ; branch if it is found
  lea       rax, [Sound_Own]                                    ; load the first sound of the exe
  cmp       [rax+Lump.name], rbx                                ; compare the names
  je        .Find_Lump_Pop_Registers                            ; branch if it is found
  add       rax, Lump_size                                      ; go to the second one
  cmp       [rax+Lump.name], rbx                                ; compare the names
  je        .Find_Lump_Pop_Registers                            ; branch if it is found
  xor       eax, eax                                            ; load result, nothing found
.Find_Lump_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Loads a sound and makes its copies.
;
; @details A missing sound is remembered too, so it is not searched again. The
;          samples of a WAV or OGG file stay in memory until the end.
;
; @param   rcx  entry with the name
; @retval  None
;
Load_Entry:
.wave                         equ 32                            ; place of the wave
.Load_Entry_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  push      rdi                                                 ; push rdi to the stack
  sub       rsp, 64                                             ; reserve space on the stack
  mov       rbx, rcx                                            ; keep the entry
.Load_Entry_Find:
  mov       rcx, [rbx+Entry.name]                               ; load the name
  call      Find_Lump                                           ; find the lump
  test      rax, rax                                            ; test address of the lump
  jz        .Load_Entry_Pop_Registers                           ; branch if there is none
  lea       rcx, [rsp+.wave]                                    ; load the wave
  mov       rdx, rax                                            ; load the lump
  call      Read_Wave                                           ; read the samples
  mov       [rbx+Entry.good], eax                               ; remember the result
  test      eax, eax                                            ; test result
  jz        .Load_Entry_Pop_Registers                           ; branch if there are none
  lea       rcx, [rbx+Entry.voices]                             ; load the first copy
  lea       rdx, [rsp+.wave]                                    ; load the wave
  call      LoadSoundFromWave                                   ; make a sound of it
  lea       rsi, [rbx+Entry.voices+Sound_size]                  ; load the second copy
  mov       edi, VOICES-1                                       ; load number of copies
.Load_Entry_Copy:
  mov       rcx, rsi                                            ; load the copy
  lea       rdx, [rbx+Entry.voices]                             ; load the sound
  call      LoadSoundAlias                                      ; use the same samples
  add       rsi, Sound_size                                     ; go to the next copy
  dec       edi                                                 ; count down
  jnz       .Load_Entry_Copy                                    ; branch until all are made
.Load_Entry_Pop_Registers:
  add       rsp, 64                                             ; release the stack
  pop       rdi                                                 ; pop rdi from the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Finds a sound and loads it the first time.
;
; @details Can be called early, so the first shot does not wait.
;
; @param   rcx  packed name, or 0
; @retval  rax  entry of the sound, or 0
;
global SoundFind
SoundFind:
.SoundFind_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 32                                             ; reserve shadow space
.SoundFind_Search:
  xor       eax, eax                                            ; load result, no sound
  test      rcx, rcx                                            ; test the name
  jz        .SoundFind_Pop_Registers                            ; branch if there is none
  lea       rbx, [Sound_Table]                                  ; load the first entry
  mov       edx, [Sound_Count]                                  ; load number of sounds
.SoundFind_Next:
  sub       edx, 1                                              ; count down
  js        .SoundFind_New                                      ; branch if it is not loaded
  mov       rax, rbx                                            ; load the entry
  add       rbx, Entry_size                                     ; go to the next entry
  cmp       [rax+Entry.name], rcx                               ; compare the names
  jne       .SoundFind_Next                                     ; branch if they differ
  jmp       .SoundFind_Pop_Registers                            ; branch to the end, it is found
.SoundFind_New:
  xor       eax, eax                                            ; load result, no sound
  cmp       dword [Sound_Count], MAX_SOUNDS                     ; compare with the most sounds
  jae       .SoundFind_Pop_Registers                            ; branch if the table is full
  inc       dword [Sound_Count]                                 ; count the sound
  mov       [rbx+Entry.name], rcx                               ; store the name
  mov       rcx, rbx                                            ; load the entry
  call      Load_Entry                                          ; load the sound
  mov       rax, rbx                                            ; load result, the entry
.SoundFind_Pop_Registers:
  add       rsp, 32                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Plays a sound with a volume and a side.
;
; @details The oldest copy is used again, so a sound can overlap itself.
;
; @param   rcx  packed name of the lump, or 0
; @param   xmm1 volume from 0 to 1
; @param   xmm2 side, -1 for left to 1 for right
; @retval  None
;
Play_Voice:
.volume                       equ 32                            ; place of the volume
.side                         equ 36                            ; place of the side
.Play_Voice_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 48                                             ; reserve space for both numbers
  movss     [rsp+.volume], xmm1                                 ; keep the volume
  movss     [rsp+.side], xmm2                                   ; keep the side
  call      SoundFind                                           ; find the sound
  test      rax, rax                                            ; test the entry
  jz        .Play_Voice_Pop_Registers                           ; branch if there is none
  cmp       dword [rax+Entry.good], 0                           ; test the samples
  je        .Play_Voice_Pop_Registers                           ; branch if there are none
  mov       ecx, [rax+Entry.next]                               ; load the oldest copy
  lea       edx, [rcx+1]                                        ; go to the next copy
  and       edx, VOICES-1                                       ; go back to the first after the last
  mov       [rax+Entry.next], edx                               ; store it
  imul      ecx, ecx, Sound_size                                ; calculate place of the copy
  lea       rbx, [rax+rcx+Entry.voices]                         ; load the copy
  mov       rcx, rbx                                            ; load the copy
  movss     xmm1, [rsp+.volume]                                 ; load the volume
  call      SetSoundVolume                                      ; use it
  mov       rcx, rbx                                            ; load the copy
  movss     xmm1, [rsp+.side]                                   ; load the side
  call      SetSoundPan                                         ; use it
  mov       rcx, rbx                                            ; load the copy
  call      PlaySound                                           ; play it
.Play_Voice_Pop_Registers:
  add       rsp, 48                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Plays a sound of the player.
;
; @details It is loud and in the middle.
;
; @param   rcx  packed name of the lump, or 0
; @retval  None
;
global SoundPlay
SoundPlay:
.SoundPlay_Start:
  movss     xmm1, [Sound_Loud]                                  ; load full volume
  xorps     xmm2, xmm2                                          ; load the middle
  jmp       Play_Voice                                          ; play it

;
; @brief   Plays a sound at a place on the map.
;
; @details It gets weaker with the distance and comes from the right side.
;
; @param   rcx  packed name of the lump, or 0
; @param   rdx  address of the place
; @retval  None
;
global SoundAt
SoundAt:
.SoundAt_Start:
  movss     xmm3, [rdx]                                         ; load X
  subss     xmm3, [Player_View]                                 ; calculate the way from the ears
  movss     xmm4, [rdx+4]                                       ; load Y
  subss     xmm4, [Player_View+4]                               ; calculate the way from the ears
  movss     xmm2, xmm3                                          ; copy X
  mulss     xmm2, [Player_View+RIGHT]                           ; multiply by the way to the right
  movss     xmm0, xmm4                                          ; copy Y
  mulss     xmm0, [Player_View+RIGHT+4]                         ; multiply by the way to the right
  addss     xmm2, xmm0                                          ; calculate how far it is to the right
  mulss     xmm3, xmm3                                          ; calculate square of X
  mulss     xmm4, xmm4                                          ; calculate square of Y
  addss     xmm3, xmm4                                          ; calculate square of the distance
  sqrtss    xmm3, xmm3                                          ; calculate the distance
  movss     xmm1, [Sound_Farthest]                              ; load the farthest place
  subss     xmm1, xmm3                                          ; subtract the distance
  mulss     xmm1, [Sound_Weaker]                                ; calculate the volume
  xorps     xmm0, xmm0                                          ; load 0
  comiss    xmm1, xmm0                                          ; compare with silence
  jbe       .SoundAt_Return                                     ; branch if it is not heard
  minss     xmm1, [Sound_Loud]                                  ; near sounds are all loud
  addss     xmm3, [Sound_Middle]                                ; near sounds are in the middle
  divss     xmm2, xmm3                                          ; calculate the side
  mulss     xmm2, [Sound_Wide]                                  ; both ears hear a little of it
  jmp       Play_Voice                                          ; play it
.SoundAt_Return:
  ret                                                           ; return to caller

;
; @brief   Releases all sounds.
;
; @details Must run before the sound device closes.
;
; @param   None
; @retval  None
;
global SoundUnload
SoundUnload:
.SoundUnload_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  push      rsi                                                 ; push rsi to the stack
  sub       rsp, 40                                             ; reserve shadow space
  lea       rbx, [Sound_Table]                                  ; load the first entry
.SoundUnload_Next:
  sub       dword [Sound_Count], 1                              ; count down
  js        .SoundUnload_Done                                   ; branch if all are released
  cmp       dword [rbx+Entry.good], 0                           ; test if it was loaded
  je        .SoundUnload_Skip                                   ; branch if it was not
  mov       esi, VOICES-1                                       ; start with the last copy
.SoundUnload_Copy:
  imul      ecx, esi, Sound_size                                ; calculate place of the copy
  lea       rcx, [rbx+rcx+Entry.voices]                         ; calculate its address
  call      UnloadSoundAlias                                    ; release the copy
  dec       esi                                                 ; go to the copy in front
  jnz       .SoundUnload_Copy                                   ; branch until only the sound is left
  lea       rcx, [rbx+Entry.voices]                             ; load the sound
  call      UnloadSound                                         ; release it
.SoundUnload_Skip:
  add       rbx, Entry_size                                     ; go to the next entry
  jmp       .SoundUnload_Next                                   ; repeat for the next entry
.SoundUnload_Done:
  mov       dword [Sound_Count], 0                              ; no sounds are left
.SoundUnload_Pop_Registers:
  add       rsp, 40                                             ; release the stack
  pop       rsi                                                 ; pop rsi from the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Sound_Loud:
  dd        1.0                                                 ; full volume
Sound_Farthest:
  dd        1200.0                                              ; distance where nothing is heard
Sound_Weaker:
  dd        0.00096154                                          ; volume for each unit, full within 160
Sound_Middle:
  dd        32.0                                                ; distance where the side gets clear
Sound_Wide:
  dd        0.8                                                 ; strongest side

Sound_Wav:
  db        ".wav", 0                                           ; extension of WAV
Sound_Ogg:
  db        ".ogg", 0                                           ; extension of OGG
  align     8                                                   ; addresses need multiples of 8
Sound_Own:
  dq        Sound_On, "BOOTHON"                                 ; start of the Booth mode
  dd        Sound_On_End-Sound_On, 0, 0, 0                      ; its size
  dq        Sound_Off, "BOOTHOFF"                               ; end of the Booth mode
  dd        Sound_Off_End-Sound_Off, 0, 0, 0                    ; its size
Sound_On:
  incbin    "assets/audio/booth_on.wav"                         ; file of the start
Sound_On_End:
  db        0                                                   ; end of the file
Sound_Off:
  incbin    "assets/audio/booth_off.wav"                        ; file of the end
Sound_Off_End:
  db        0                                                   ; end of the file

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

  alignb    16                                                  ; addresses need multiples of 8
Sound_Table:
  resb      MAX_SOUNDS*Entry_size                               ; all sounds
Sound_Count:
  resd      1                                                   ; number of sounds
