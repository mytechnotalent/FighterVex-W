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
// File:    looks_dump.c
// Desc:    Print how the textures of the WAD files change.
// Created: 2026

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

/** @brief One texture, laid out like Texture in structs.inc. */
typedef struct {
    char name[8];                   ///< Packed name.
    uint32_t id, kind;              ///< Number on the graphics card, and kind.
    float width, height, left, top; ///< Size and middle.
} Texture;

/** @brief How a texture changes, laid out like Look in structs.inc. */
typedef struct {
    uint32_t next, count; ///< Animation.
    float time;           ///< Time of a picture.
    uint32_t other;       ///< Texture of the pressed switch.
} Look;

/** @brief All textures and their number. */
extern Texture Tex_Table[];
extern uint32_t Tex_Count;
/** @brief How they change. */
extern Look Looks[];
/** @brief Time of one frame. */
float Player_Time;

/** @brief Add a WAD. @param path Its path. @return 1 on success. */
int WadAdd(const char *path);
/** @brief Find a texture. @param name Its name. @param kind 1 for a floor. @return Its number. */
int TexFind(const char *name, int kind);
/** @brief Find the texture that shows now. @param texture Number. @return Number. */
int LookShown(int texture);
/** @brief Parts of the engine that the test calls. */
void TexInit(void), LooksInit(void), LooksLoad(void), LooksUpdate(void);

/** @brief Stand in for the graphics card. @param texture Its texture. @return The same one. */
uint32_t *LoadTextureFromImage(uint32_t *texture) {
    static uint32_t count;
    return *texture = ++count, texture;
}
/** @brief Stand in for the graphics card. */
void GenTextureMipmaps(void) {}
/** @brief Stand in for the graphics card. */
void rlTextureParameters(void) {}

/** @brief Print one texture. @param number Its number. */
static void print_look(int number) {
    const Look *look = &Looks[number];
    const Texture *next = &Tex_Table[look->next], *other = &Tex_Table[look->other];
    printf("look|%.8s|%d|%u|%.0f|%.8s|%.8s\n", Tex_Table[number].name, Tex_Table[number].kind, look->count, look->time,
           next->name, other->name);
}

/** @brief Print what one texture shows, one picture after the other. @param number Its number. */
static void print_shown(int number) {
    float time = Looks[number].time;
    if (!Looks[number].count) return;
    printf("shown|%.8s", Tex_Table[number].name);
    for (uint32_t i = 0; i <= Looks[number].count; i++) {
        Player_Time = i ? time / 35 : time / 70, LooksUpdate();
        printf("|%.8s", Tex_Table[LookShown(number)].name);
    }
    printf("\n");
    Player_Time = -time * (Looks[number].count + 0.5f) / 35, LooksUpdate();
}

/**
 * @brief Load textures and print how they change.
 *
 * @param argc  Number of words.
 * @param argv  Two WAD files, then W or F with the name of a wall or a floor.
 * @return int  0 on success, 1 without the WAD files.
 */
int main(int argc, char **argv) {
    if (argc < 3 || !WadAdd(argv[1]) || !WadAdd(argv[2])) return 1;
    TexInit(), LooksInit();
    for (int i = 3; i < argc; i++) TexFind(argv[i] + 1, argv[i][0] == 'F');
    LooksLoad();
    for (uint32_t i = 2; i < Tex_Count; i++) print_look((int)i), print_shown((int)i);
    return 0;
}
