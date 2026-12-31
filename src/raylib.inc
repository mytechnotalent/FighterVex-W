;
; FILE: raylib.inc
;
; DESCRIPTION:
; FighterVex raylib Constants. Defines the numbers of raylib that the engine uses. A
; color is one number with alpha, blue, green and red.
;
; AUTHOR: Kevin Thomas
; CREATION DATE: December 26, 2026
; UPDATE DATE: December 31, 2026
;

WHITE                         equ 0xFFFFFFFF                    ; white
BLACK                         equ 0xFF000000                    ; black
GRAY                          equ 0xFFB9AFA5                    ; gray, for details
GOLD                          equ 0xFF46CDFF                    ; gold, for titles
RED                           equ 0xFF3C46FF                    ; red, for faults
KEY_ESCAPE                    equ 256                           ; escape key
KEY_DOWN                      equ 264                           ; down arrow key
KEY_UP                        equ 265                           ; up arrow key
KEY_PAGE_UP                   equ 266                           ; page up key
KEY_PAGE_DOWN                 equ 267                           ; page down key
FLAG_WINDOW_HIDDEN            equ 0x0080                        ; window: nobody sees it
FLAG_VSYNC_HINT               equ 0x0040                        ; picture waits for the monitor
GL_RENDERER                   equ 0x1F01                        ; name of the graphics card
GL_VERSION                    equ 0x1F02                        ; version of OpenGL
LOG_INFO                      equ 3                             ; message level of normal messages
LOG_WARNING                   equ 4                             ; message level of warnings
PIXELFORMAT_RGBA              equ 7                             ; four bytes per pixel
PIXELFORMAT_HALF              equ 13                            ; four half floats per pixel
TEXTURE_FILTER_BILINEAR       equ 1                             ; smooth texture
RL_TEXTURE_MAG_FILTER         equ 0x2800                        ; how a texture is read up close
RL_TEXTURE_MIN_FILTER         equ 0x2801                        ; how a texture is read far away
RL_NEAREST                    equ 0x2600                        ; hard pixels
RL_LINEAR                     equ 0x2601                        ; smooth pixels
RL_MIP_LINEAR                 equ 0x2703                        ; smooth between pixels and sizes
RL_ANISOTROPIC                equ 0x3000                        ; quality of slanted surfaces
RL_FLOAT                      equ 0x1406                        ; number type of a float
RL_UNIFORM_FLOAT              equ 0                             ; one float
RL_UNIFORM_VEC3               equ 2                             ; three floats
RL_UNIFORM_INT                equ 4                             ; one whole number
RL_ATTACH_COLOR               equ 0                             ; picture stores color
RL_ATTACH_DEPTH               equ 100                           ; picture stores depth
RL_ATTACH_TEXTURE             equ 100                           ; picture is a texture
KEY_A                         equ 65                            ; A key
KEY_D                         equ 68                            ; D key
KEY_S                         equ 83                            ; S key
KEY_W                         equ 87                            ; W key
KEY_RIGHT                     equ 262                           ; right arrow key
KEY_LEFT                      equ 263                           ; left arrow key
KEY_F1                        equ 290                           ; F1 key
KEY_LEFT_SHIFT                equ 340                           ; left shift key
KEY_RIGHT_SHIFT               equ 344                           ; right shift key
MOUSE_LEFT                    equ 0                             ; left mouse button
KEY_ONE                       equ 49                            ; key 1, the others follow
KEY_LEFT_CONTROL              equ 341                           ; left control key
KEY_SPACE                     equ 32                            ; space bar
KEY_E                         equ 69                            ; E key
KEY_ENTER                     equ 257                           ; enter key
KEY_BACKSPACE                 equ 259                           ; backspace key
KEY_V                         equ 86                            ; V key
