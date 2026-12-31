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
// File:    wad_dump.c
// Desc:    Print what the engine reads, so that a test can compare it.
// Created: 2026

#include <stdint.h>
#include <stdio.h>

/** @brief One lump, laid out like Lump in structs.inc. */
typedef struct {
    const uint8_t *data; ///< Address of the contents.
    char name[8];        ///< Packed name.
    uint32_t size;       ///< Size in bytes.
    uint32_t file;       ///< Number of the WAD file.
    uint32_t kind;       ///< Kind that the markers give it.
    uint32_t pad;        ///< Keeps the size a power of 2.
} Lump;

/** @brief Command line, laid out like Options in structs.inc. */
typedef struct {
    const char *iwad;      ///< Main WAD, or NULL.
    const char *files[32]; ///< More WAD files.
    const char *shot;      ///< Picture file, or NULL.
    char map[8];           ///< Packed map name.
    const char *host;      ///< Address to listen at, or NULL.
    const char *join;      ///< Address of a host, or NULL.
    uint32_t file_count;   ///< Number of more WAD files.
    uint32_t skill;        ///< Skill, or 0.
    uint32_t at;           ///< 1 if a start place is given.
    float place[3];        ///< X, Y and angle of the start place.
    uint32_t pad[2];       ///< Keeps the size a multiple of 8.
} Options;

/** @brief Contents of game.cfg, laid out like Config in structs.inc. */
typedef struct {
    const char *title; ///< Name of the game.
    const char *base;  ///< WAD with shared pictures.
    const char *wad;   ///< WAD of the game.
    const char *scale; ///< Scene pixels per monitor pixel.
    const char *map;   ///< First map.
    const char *music; ///< Music that repeats.
    const char *pack;  ///< WAD with textures.
    const char *port;  ///< Port for games with others.
} Config;

/** @brief Command line that OptionsRead fills. */
extern Options Game_Options;
/** @brief Configuration that ConfigLoad fills. */
extern Config Game_Config;
/** @brief Read the command line. @param count Number of words. @param words The words. */
void OptionsRead(int count, char **words);
/** @brief Read game.cfg next to the program. */
void ConfigLoad(void);
/** @brief Load a WAD. @param path Path of the file. @return 1 if loaded, else 0. */
int WadAdd(const char *path);
/** @brief Pack a lump name. @param name The name. @return The packed name. */
uint64_t WadPackName(const char *name);
/** @brief Find a lump. @param name Packed name. @return Number of the lump, or -1. */
int WadFind(uint64_t name);
/** @brief Find a lump of one file. @param name Packed name. @param file Its number. @return Number, or -1. */
int WadFindFile(uint64_t name, uint32_t file);
/** @brief Get a lump. @param index Number of the lump. @return The lump, or NULL. */
const Lump *WadGetLump(int index);
/** @brief Release all WAD files. */
void WadUnload(void);

/**
 * @brief Add up all bytes of a lump, which also proves that they can be read.
 *
 * @param lump  Lump to read.
 * @return uint32_t Sum of its bytes.
 */
static uint32_t sum_lump(const Lump *lump) {
    uint32_t sum = 0;
    for (uint32_t i = 0; i < lump->size; i++) sum += lump->data[i];
    return sum;
}

/** @brief Print the command line and game.cfg. */
static void print_settings(void) {
    const Config *c = &Game_Config;
    const Options *o = &Game_Options;
    printf("options|%.8s|%u|%u|%u|%g|%g|%g\n", o->map, o->skill, o->file_count, o->at,
           o->place[0], o->place[1], o->place[2]);
    const char *values[] = {c->title, c->base, c->wad, c->scale, c->map, c->music, c->pack};
    printf("config");
    for (int i = 0; i < 7; i++) printf("|%s", values[i] ? values[i] : "");
    printf("\n");
}

/** @brief Load every file of the command line and print the result. */
static void load_files(void) {
    if (Game_Options.iwad) printf("load|%d\n", WadAdd(Game_Options.iwad));
    for (uint32_t i = 0; i < Game_Options.file_count; i++)
        printf("load|%d\n", WadAdd(Game_Options.files[i]));
}

/** @brief Print name, size, file and sum of every lump. */
static void print_lumps(void) {
    const Lump *lump;
    for (int i = 0; (lump = WadGetLump(i)) != NULL; i++)
        printf("lump|%.8s|%u|%u|%u|%u\n", lump->name, lump->size, lump->file, lump->kind,
               sum_lump(lump));
}

/**
 * @brief Print everything that the engine reads.
 *
 * @param argc  Number of words.
 * @param argv  Words of the command line.
 * @return int  0 always.
 */
int main(int argc, char **argv) {
    OptionsRead(argc, argv);
    ConfigLoad();
    print_settings();
    load_files();
    print_lumps();
    printf("find|%d|%d\n", WadFind(WadPackName("map01")), WadFind(WadPackName("NOTHERE")));
    uint64_t list = WadPackName("PNAMES");
    printf("lists|%d|%d|%d\n", WadFindFile(list, 0), WadFindFile(list, 1), WadFindFile(list, 2));
    WadUnload();
    printf("empty|%d\n", WadFind(WadPackName("map01")));
    return 0;
}
