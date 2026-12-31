;
; FILE: text.asm
;
; DESCRIPTION:
; FighterVex Text. Draws letters with the font Share Tech Mono, which is inside of
; the exe. The letters are made in exactly the size that the screen needs, so
; each one is sharp at every resolution.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 26, 2026
;

default rel                                                     ; addresses are relative to rip

%include "constants.inc"
%include "structs.inc"

extern DrawTextEx
extern LoadFontFromMemory
extern UnloadFont

;
; Initialize the .text section.
; The .text section contains executable code.
;
section .text                                                   ; code section

;
; @brief   Makes the letters in one size.
;
; @details Does nothing if they already have this size.
;
; @param   ecx  height of the letters in pixels
; @retval  None
;
global TextSetSize
TextSetSize:
.size                         equ 32                            ; place of argument 5
.letters                      equ 40                            ; place of argument 6
.count                        equ 48                            ; place of argument 7
.TextSetSize_Push_Registers:
  push      rbx                                                 ; push rbx to the stack
  sub       rsp, 64                                             ; reserve space on the stack
  mov       ebx, ecx                                            ; keep the size
.TextSetSize_Old:
  cmp       ebx, [Text_Size]                                    ; compare with the size from before
  je        .TextSetSize_Pop_Registers                          ; branch if it is the same
  cmp       dword [Text_Size], 0                                ; test for old letters
  je        .TextSetSize_New                                    ; branch if there are none
  lea       rcx, [Text_Font]                                    ; load the font
  call      UnloadFont                                          ; release the old letters
.TextSetSize_New:
  mov       [Text_Size], ebx                                    ; remember the size
  lea       rcx, [Text_Font]                                    ; load address of the result
  lea       rdx, [Text_Type]                                    ; load extension of the file
  lea       r8, [Text_File]                                     ; load address of the file
  mov       r9d, Text_File_End-Text_File                        ; load size of the file
  mov       [rsp+.size], ebx                                    ; store size of the letters as argument 5
  xor       eax, eax                                            ; load zero
  mov       [rsp+.letters], rax                                 ; store no list of letters as argument 6
  mov       [rsp+.count], eax                                   ; store all usual letters as argument 7
  call      LoadFontFromMemory                                  ; make the letters
.TextSetSize_Pop_Registers:
  add       rsp, 64                                             ; release the stack
  pop       rbx                                                 ; pop rbx from the stack
  ret                                                           ; return to caller

;
; @brief   Draws a line of text.
;
; @details The place is a whole number of pixels, which keeps letters sharp.
;
; @param   rcx  text
; @param   edx  X in pixels
; @param   r8d  Y in pixels
; @param   r9d  color
; @retval  None
;
global TextDraw
TextDraw:
.gap                          equ 32                            ; place of argument 5
.color                        equ 40                            ; place of argument 6
.place                        equ 48                            ; place of X and Y
.TextDraw_Push_Registers:
  sub       rsp, 56                                             ; reserve space on the stack
.TextDraw_Draw:
  cvtsi2ss  xmm0, edx                                           ; make a float of X
  movss     [rsp+.place], xmm0                                  ; store X
  cvtsi2ss  xmm0, r8d                                           ; make a float of Y
  movss     [rsp+.place+4], xmm0                                ; store Y
  mov       [rsp+.color], r9d                                   ; store the color as argument 6
  mov       dword [rsp+.gap], 0                                 ; store no extra gap as argument 5
  mov       rdx, rcx                                            ; load the text
  lea       rcx, [Text_Font]                                    ; load the font
  mov       r8, [rsp+.place]                                    ; load X and Y as one number
  cvtsi2ss  xmm3, dword [Text_Size]                             ; load the size
  call      DrawTextEx                                          ; draw the text
.TextDraw_Pop_Registers:
  add       rsp, 56                                             ; release the stack
  ret                                                           ; return to caller

;
; Constants.
; The .rdata section is used for constants and static data.
;
section .rdata                                                  ; read-only data section

Text_Type:
  db        ".ttf", 0                                           ; extension of the font
Text_File:
  incbin    "assets/fonts/text.ttf"                             ; font file
Text_File_End:
  db        0                                                   ; end of the font file

;
; Variables.
; The .bss section holds data that starts as zero.
;
section .bss                                                    ; variables section

  alignb    8                                                   ; addresses need multiples of 8
Text_Font:
  resb      Font_size                                           ; letters in one size
Text_Size:
  resd      1                                                   ; height of the letters, 0 without letters
