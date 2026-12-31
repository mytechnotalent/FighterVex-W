// MIT License
//
// Copyright (c) 2026 Kevin Thomas
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
//
// Author:  Kevin Thomas
// Email:   kevin@mytechnotalent.com
// GitHub:  https://github.com/mytechnotalent
// File:    exit_dump.c
// Desc:    Finish maps without a screen and print where the exits lead.
// Created: 2026

#include <stdint.h>
#include <stdio.h>
#include <string.h>

/** @brief One line, laid out like MapLine in structs.inc. */
typedef struct {
    int start, end, flags, special, tag, front, back, pad; ///< Ends, purpose and sides.
} Line;

/** @brief Options, laid out like Options in structs.inc. */
struct {
    char *iwad, *files[32], *shot; ///< Files.
    uint64_t map;                  ///< Packed name of the map.
    char *host, *join;             ///< Addresses.
    int rest[8];                   ///< Numbers.
} Game_Options;

/** @brief Ends of the lines: one across the way, one wall in front of it. */
float points[][2] = {{-32, 40}, {32, 40}, {-32, 20}, {32, 20}};
/** @brief Lines of the map. */
static Line lines[2];
/** @brief The same lines for the engine. */
Line *Map_Lines = lines;
/** @brief Number of lines. */
int Map_Line_Count = 1;
/** @brief Place of the player. */
float Player_Body[8];
/** @brief Time of a frame. */
float Player_Time = 0.01f;
/** @brief Eye and axes. The player looks to the north. */
float Player_View[12] = {0, 0, 41, 1, 0, 0};
/** @brief Size of the screen. */
int View_Width, View_Height;
/** @brief 1 if the map is finished. */
extern int Exit_Shown;
/** @brief Find the next map. @param name Packed name. @param secret Kind of exit. @return Name. */
uint64_t ExitNext(uint64_t name, int secret);
/** @brief Prepare the exits. */
void ExitStart(void);
/** @brief Look for exits. */
void ExitUpdate(void);

/** @brief Key that is pressed. */
static int pressed;
/** @brief Stand in for keys. @param key Key. @return 1 if it is pressed. */
int IsKeyPressed(int key) { return key == pressed; }
/** @brief Stand in for WAD files. @return No lump. */
int WadFind(void) { return -1; }
/** @brief Stand in for WAD files. @return No lump. */
void *WadGetLump(void) { return NULL; }
/** @brief Stand in for the sector search. @return No sector. */
void *MapFindSector(void) { return NULL; }
/** @brief Stand in for the sides. @return No sector. */
void *MapSideSector(void) { return NULL; }
/** @brief Stand in for the text. */
void BrowserCell(void) {}
/** @brief Stand in for the text. @return Empty text. */
const char *TextFormat(void) { return ""; }
/** @brief Stand in for drawing. */
void DrawRectangle(void) {}
/** @brief Stand in for the map change. */
void MapEnter(void) {}
/** @brief Stand in for the grid. @return No lines. */
void *GridCell(void) { return NULL; }
/** @brief Stand in for lifts and doors. @return 0, no line works by hand. */
int MoverHand(void) { return 0; }
/** @brief Stand in for lifts and doors. */
void MoverTrigger(void) {}
/** @brief Stand in for keys. @return 1, no line needs one. */
int KeysMay(void) { return 1; }
/** @brief Stand in for switches. */
void SwitchPress(void) {}
/** @brief Stand in for sounds. */
void SoundPlay(void) {}
/** @brief Stand in for enemies. */
int Enemies_Killed, Enemies_Total;
/** @brief Stand in for the menu, the health and the game with others. */
int Menu_Open, Health_Dead, Net_Role;
/** @brief Stand in for the game with others. */
void EventFinish(void) {}
/** @brief Stand in for the game with others. */
void EventGo(void) {}
/** @brief Stand in for the health. */
void HealthStart(void) {}
/** @brief Stand in for weapons. */
void WeaponStart(void) {}

/** @brief Four floats that a function returns in xmm0 to xmm3. */
__asm__(".globl MapLineEnds\nMapLineEnds:\n"
        "movslq (%rcx), %rax\nlea points(%rip), %r8\n"
        "movss (%r8,%rax,8), %xmm0\nmovss 4(%r8,%rax,8), %xmm1\n"
        "movslq 4(%rcx), %rax\n"
        "movss (%r8,%rax,8), %xmm2\nmovss 4(%r8,%rax,8), %xmm3\nret\n");

/** @brief Print the map behind an exit. @param name Name. @param secret Kind of exit. */
static void next(const char *name, int secret) {
    uint64_t text[2] = {0, 0};
    memcpy(text, name, strlen(name));
    text[0] = ExitNext(text[0], secret);
    printf("next|%s|%d|%s\n", name, secret, (char *)text);
}

/**
 * @brief Try one exit and print if the map is finished.
 *
 * @param special  What the line does.
 * @param from     Place of the player.
 * @param to       Place in the next frame.
 * @param key      Key that is pressed.
 */
static void attempt(int special, float from, float to, int key) {
    lines[0].special = special, pressed = key;
    Player_Body[1] = from, ExitStart();
    Player_Body[1] = to, ExitUpdate();
    printf("exit|%d|%.0f|%.0f|%d|%d|%d\n", special, from, to, key, Map_Line_Count, Exit_Shown);
}

/** @brief Run all checks. @return 0 always. */
int main(void) {
    const char *names[] = {"MAP01", "MAP09", "MAP15", "MAP30", "MAP31", "MAP32", "MAP99", "E1M1", "E1M8", "E1M9", "E3M9", "TOWN"};
    for (int i = 0; i < 12; i++) next(names[i], 0), next(names[i], 1);
    lines[0] = (Line){.start = 0, .end = 1, .front = 0, .back = -1};
    lines[1] = (Line){.start = 2, .end = 3, .front = 0, .back = -1};
    attempt(52, 30, 50, 0), attempt(52, 30, 39, 0), attempt(124, 50, 30, 0), attempt(1, 30, 50, 69);
    attempt(11, 0, 0, 69), attempt(11, 0, 0, 32), attempt(11, 0, 0, 0), attempt(11, -30, -30, 69), attempt(51, 0, 0, 69);
    attempt(11, 60, 60, 69);
    Map_Line_Count = 2, attempt(11, 0, 0, 69), attempt(11, 25, 25, 69);
    return 0;
}
