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
// File:    game_dump.c
// Desc:    Play the whole game without a screen. Commands and packets come from the input.
// Created: 2026

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/** @brief Two floats of raylib. */
typedef struct {
    float x, y; ///< Both floats.
} Pair;

/** @brief Largest number of a key. */
#define KEYS 512
/** @brief Command that calls a function with three numbers. */
#define COMMANDS (sizeof commands / sizeof *commands)
/** @brief Most packets that wait. */
#define PACKETS 256
/** @brief Largest packet. */
#define PACKET_BYTES 1472

/** @brief Somebody on the map, laid out like Body in structs.inc. */
typedef struct {
    float x, y, z, ground; ///< Place, and the ground below.
    float radius, height;  ///< Size.
    uint32_t kind, tough;  ///< Kind, and if explosions do not hurt.
} Body;

/** @brief One enemy, laid out like Enemy in structs.inc. */
typedef struct {
    Body body;                             ///< Where it is.
    const int *kind;                       ///< What it is, or NULL.
    const char *frame;                     ///< Picture that it shows.
    const void *target;                    ///< Body that it hunts.
    float time;                            ///< Seconds until the next picture.
    int health;                            ///< Health.
    float way[2], turn;                    ///< Direction and angle.
    int state, steps;                      ///< What it does.
    float light;                           ///< Light.
    int ambush, react;                     ///< Rules for its attack.
    float push[2], fall;                   ///< Speed.
    int pad;                               ///< Keeps the size a multiple of 8.
} Enemy;

/** @brief One sector, laid out like MapSector in structs.inc. */
typedef struct {
    float floor, ceiling, light;             ///< Heights and light.
    uint32_t floor_texture, ceiling_texture; ///< Textures.
    uint32_t special, tag, moves;            ///< Type, tag, and if it moves.
} Sector;

/** @brief Options, laid out like Options in structs.inc. */
struct {
    char *iwad, *files[32], *shot; ///< Files.
    uint64_t map;                  ///< Packed name of the map.
    char *host, *join;             ///< Addresses.
    int file_count, skill, at;     ///< Numbers.
    float place[3];                ///< Start place.
    int pad[2];                    ///< Keeps the size a multiple of 8.
} Game_Options;

/** @brief Size of the screen, the Booth mode, the menu, and if there is a map. */
int View_Width, View_Height, Booth_On, Menu_Open, Main_Playing;
/** @brief Settings, all empty. */
void *Game_Config[8];
/** @brief Other players, with one more place for the numbers behind them. */
extern Enemy Mates[4];
/** @brief Role, number of this player and number of the map. */
extern int Net_Role, Net_Player, Net_Round;
/** @brief Message for the player, and its time. */
extern const char *Weapon_Message_Text;
extern float Weapon_Message;
/** @brief Things that lie on the map. */
extern int Items_Count;
/** @brief Player: body, speed, eyes and time of a frame. */
extern Body Player_Body;
extern float Player_Speed[2], Player_View[12], Player_Time;
/** @brief Health of the player. */
extern int Health, Health_Armor, Health_Dead, Health_Berserk;
/** @brief Enemies of the map. */
extern Enemy *Enemies;
extern int Enemies_Count, Enemies_Total, Enemies_Killed;
/** @brief Pictures of the enemies. */
extern const char Enemy_Frames[], Enemy_Kinds[];
/** @brief State of the weapons. */
extern int Weapon_Owned, Weapon_Now, Weapon_Next, Weapon_Ammo[4];
/** @brief Keys of the player. */
extern int Keys_Owned;
/** @brief 1 if the map is finished. */
extern int Exit_Shown;
/** @brief One line, laid out like MapLine in structs.inc. */
typedef struct {
    int start, end, flags, special, tag, front, back, look; ///< Ends, purpose, sides and switch.
} Line;

/** @brief How a texture changes, laid out like Look in structs.inc. */
typedef struct {
    int next, count; ///< Animation.
    float time;      ///< Time of a picture.
    int other;       ///< Texture of the pressed switch.
} Look;

/** @brief Lines of the map. */
extern Line *Map_Lines;
extern int Map_Line_Count;
/** @brief Texture 2 is a switch, 3 is the pressed one. */
Look Looks[4096] = {[2] = {.other = 3}, [3] = {.other = 2}};
/** @brief Sectors of the map. */
extern Sector *Map_Sectors;
extern int Map_Sector_Count;

int WadAdd(const char *path);
uint64_t WadPackName(const char *name);
int MapLoad(uint64_t name);
int BodyFits(const Body *body);
int FightSight(const Body *from, const Body *to);
void EnemyHurt(Enemy *enemy, int damage, const void *from);
void HealthHurt(Body *body, int damage);
void FightBlast(const float *place, int damage, const void *from);
/** @brief Parts of the main loop, in their order. */
void MoversLoad(void), PlayerStart(void), ExitStart(void), EffectsClear(void), ItemsLoad(void), EnemiesLoad(void);
void SwitchesLoad(void);
int SwitchesUpdate(void);
void MoversUpdate(void), PlayerUpdate(void), ExitUpdate(void), ItemsUpdate(void), EnemiesUpdate(void);
void NetUpdate(void), NetHost(const char *), NetJoin(const char *), NetClose(void), EventEnter(void), MatesUpdate(void);
int NetCount(void);
void EffectsUpdate(void), HealthUpdate(void), WeaponUpdate(void), ExitDraw(void), WeaponStart(void), HealthStart(void);

/** @brief Keys that are held, keys that were just pressed, and the mouse button. */
static int held[KEYS], pressed[KEYS], trigger;
/** @brief Time of a frame, and counts of sounds, pictures and faults. */
static float frame_time = 1.0f / 60;
static int sounds, pictures, missing, faults;

/** @brief One packet that waits. */
typedef struct {
    int size;                         ///< Number of bytes.
    uint64_t from;                    ///< Address of the sender.
    unsigned char data[PACKET_BYTES]; ///< Contents.
} Waiting;
/** @brief Packets that wait, their places in the ring, and the own number. */
static Waiting waiting[PACKETS];
static unsigned first_packet, last_packet, own_number;
/** @brief Clock of the game. */
static double now;

/** @brief Stand in for the clock. @return Seconds. */
double GetTime(void) { return now; }
/** @brief Stand in for the address book. @param name Number. @param port Port. @param to Address. @return 1 if good. */
int PlatformNetFind(const char *name, const char *port, uint64_t *to) {
    (void)port, to[0] = name ? strtoull(name, NULL, 10) : 0, to[1] = 0;
    return !name || to[0];
}
/** @brief Stand in for the network. @param address Address. @return 1 always. */
int PlatformNetOpen(const void *address) { return (void)address, first_packet = last_packet, 1; }
/** @brief Stand in for the network. */
void PlatformNetClose(void) {}
/** @brief Print a packet. @param data Bytes. @param size Number. @param to Address. */
void PlatformNetSend(const unsigned char *data, int size, const uint64_t *to) {
    printf("packet|%d|", (int)*to);
    for (int i = 0; i < size; i++) printf("%02x", data[i]);
    printf("\n");
}
/** @brief Take a packet. @param data Place. @param size Its size. @param from Sender. @return Size, or -1. */
int PlatformNetReceive(void *data, int size, uint64_t *from) {
    if (first_packet == last_packet) return -1;
    const Waiting *w = &waiting[first_packet++ % PACKETS];
    memcpy(data, w->data, w->size < size ? w->size : size), from[0] = w->from, from[1] = 0;
    return w->size;
}
/** @brief Make bytes that differ for every player. @param data Place. @param size Number. */
void PlatformRandom(unsigned char *data, int size) {
    static unsigned seed;
    for (int i = 0; i < size; i++) seed = seed * 1664525 + 1013904223 + own_number, data[i] = seed >> 16;
}

/** @brief Stand in for keys. @param key Key. @return 1 if it is held. */
int IsKeyDown(int key) { return held[key]; }
/** @brief Stand in for keys. @param key Key. @return 1 if it was just pressed. */
int IsKeyPressed(int key) { return pressed[key]; }
/** @brief Stand in for the mouse. @param button Button. @return Trigger. */
int IsMouseButtonDown(int button) { return !button && trigger; }
/** @brief Stand in for the wheel. @return 0 always. */
float GetMouseWheelMove(void) { return 0; }
/** @brief Stand in for the mouse. @return No way. */
Pair GetMouseDelta(void) { return (Pair){0, 0}; }
/** @brief Stand in for the clock. @return Time of a frame. */
float GetFrameTime(void) { return frame_time; }
/** @brief Stand in for the text. */
void BrowserCell(void) {}
/** @brief Stand in for drawing. */
void DrawRectangle(void) {}
/** @brief Stand in for sounds. */
void SoundPlay(void) { sounds++; }
/** @brief Stand in for sounds. */
void SoundAt(void) { sounds++; }
/** @brief Stand in for sounds. */
void SoundFind(void) {}
/** @brief Stand in for sprites. */
void SpriteScreen(void) {}
/** @brief Stand in for sprites. */
void SpriteAdd(void) { pictures++; }
/** @brief Count pictures of enemies. @param texture Texture. */
void SpriteShow(int texture) { pictures++, missing += !texture; }
/** @brief Find a sprite. @param name Its name. @param kind Kind. @return 1 if it is there, 2 for a switch. */
int TexFind(const uint64_t *name, int kind) {
    int WadFind(uint64_t);
    if (!memcmp(name, "SWITCH", 6)) return 2;
    return kind != 4 || WadFind(*name) >= 0;
}

/** @brief Start the map again, as in main.asm. */
void MapEnter(void) {
    Main_Playing = MapLoad(Game_Options.map);
    if (!Main_Playing && !Net_Role) exit(2);
    if (!Main_Playing) return;
    MoversLoad(), SwitchesLoad(), PlayerStart(), ExitStart(), EffectsClear(), ItemsLoad(), EnemiesLoad();
    Health_Berserk = Keys_Owned = 0, EventEnter();
}

/** @brief Test if a body has a real place. @param b Body. @return 1 if it has. */
static int is_real(const Body *b) { return isfinite(b->x + b->y + b->z) && fabsf(b->z) < 1e5f; }

/** @brief Count everything that can never be right. */
static void check_all(void) {
    faults += !is_real(&Player_Body) || Health < 0 || Health > 200 || Health_Armor < 0 || Health_Armor > 200;
    faults += Health_Dead != !Health || Enemies_Killed > Enemies_Total;
    for (Enemy *e = Enemies; e < Enemies + Enemies_Count; e++) {
        if (!e->kind) continue;
        int right = e->frame >= Enemy_Frames && e->frame < Enemy_Kinds && is_real(&e->body);
        faults += !right || (e->state == 5) != (e->health <= 0) || e->target == e;
    }
}

/** @brief Run one frame, as in main.asm. */
static void run_frame(void) {
    now += frame_time, NetUpdate();
    if (Exit_Shown) ExitDraw();
    if (Exit_Shown || !Main_Playing) return;
    MoversUpdate(), SwitchesUpdate(), PlayerUpdate();
    if (!Health_Dead) ExitUpdate();
    ItemsUpdate(), EnemiesUpdate(), MatesUpdate(), EffectsUpdate(), HealthUpdate();
    if (!Health_Dead) WeaponUpdate();
    check_all();
}

/** @brief Load a map. @param v Skill, and if a start place was given. */
static void do_skill(const float *v) { Game_Options.skill = (int)v[0]; }
/** @brief Set the start place. @param v X, Y and angle. */
static void do_at(const float *v) { Game_Options.at = 1, memcpy(Game_Options.place, v, 12); }
/** @brief Set the speed of the game. @param v Frames per second. */
static void do_rate(const float *v) { frame_time = 1 / v[0]; }
/** @brief Hold or release a key. @param v Key, and 1 or 0. */
static void do_hold(const float *v) { held[(int)v[0]] = (int)v[1]; }
/** @brief Hold or release the trigger. @param v 1 or 0. */
static void do_fire(const float *v) { trigger = (int)v[0]; }
/** @brief Switch the Booth mode. @param v 1 or 0. */
static void do_booth(const float *v) { Booth_On = (int)v[0]; }
/** @brief Hurt an enemy. @param v Number and damage. */
static void do_hurt(const float *v) { EnemyHurt(Enemies + (int)v[0], (int)v[1], &Player_Body); }
/** @brief Let one enemy hurt another. @param v Who is hurt, who did it, and damage. */
static void do_anger(const float *v) { EnemyHurt(Enemies + (int)v[0], (int)v[2], Enemies + (int)v[1]); }
/** @brief Hurt the player. @param v Damage. */
static void do_wound(const float *v) { HealthHurt(&Player_Body, (int)v[0]); }
/** @brief Change a type. @param v Number of the sector and its type. */
static void do_special(const float *v) { Map_Sectors[(int)v[0]].special = (int)v[1]; }
/** @brief Explode. @param v Place. */
static void do_blast(const float *v) { FightBlast(v, 128, NULL); }

/** @brief Give all weapons and choose one. @param v Number of the weapon. */
static void do_weapon(const float *v) {
    Weapon_Owned = 0x1FF, Weapon_Next = (int)v[0];
    for (int i = 0; i < 4; i++) Weapon_Ammo[i] = 200;
}

/** @brief Run the game. @param v Seconds. */
static void do_wait(const float *v) {
    for (int i = (int)roundf(v[0] / frame_time); i > 0; i--) run_frame();
}

/** @brief Press a key for one frame. @param v Key. */
static void do_press(const float *v) {
    pressed[(int)v[0]] = 1, run_frame(), pressed[(int)v[0]] = 0;
}

/** @brief Set the own number. @param v Number. */
static void do_number(const float *v) { own_number = (unsigned)v[0]; }
/** @brief Start a game for others. @param v Not used. */
static void do_host(const float *v) { (void)v, NetHost(NULL); }
/** @brief Leave a game with others as the program does at its end. @param v Not used. */
static void do_close(const float *v) { (void)v, NetClose(); }
/** @brief Open or close the menu. @param v 1 or 0. */
static void do_menu(const float *v) { Menu_Open = (int)v[0]; }
/** @brief Print a line that shows that everything before is done. @param v Not used. */
static void do_done(const float *v) { (void)v, printf("done\n"), fflush(stdout); }

/** @brief Go to a host. @param v Its number. */
static void do_join(const float *v) {
    char name[16];
    snprintf(name, sizeof name, "%d", (int)v[0]);
    NetJoin(name);
}

/** @brief Print the game with others. @param v Not used. */
static void do_mates(const float *v) {
    (void)v;
    printf("net|%d|%d|%d|%d|%d|%d|%s\n", Net_Role, Net_Player, Net_Round, NetCount(), Main_Playing, Items_Count,
           Weapon_Message > 0 ? Weapon_Message_Text : "");
    for (Enemy *m = Mates; m < Mates + 4; m++)
        printf("mate|%d|%d|%d|%.0f|%.0f|%.0f|%.2f\n", !!m->kind, m->health, m->state, m->body.x, m->body.y, m->body.z, m->turn);
    for (Sector *s = Map_Sectors; s < Map_Sectors + Map_Sector_Count; s++) printf("sector|%.1f|%.1f\n", s->floor, s->ceiling);
}

/** @brief Print the keys, the message, and all lines that do something. @param v Not used. */
static void do_lines(const float *v) {
    (void)v;
    printf("keys|%d|%s\n", Keys_Owned, Weapon_Message > 0 ? Weapon_Message_Text : "");
    for (Line *l = Map_Lines; l < Map_Lines + Map_Line_Count; l++)
        if (l->special || l->look) printf("line|%d|%d\n", l->special, l->look);
}

/** @brief Find the number of a target. @param target Body. @return Number, -1 for the player, -2 for none, -10 to -7 for others. */
static int find_target(const void *target) {
    if (target >= (const void *)Mates && target < (const void *)(Mates + 4)) return (int)((const Enemy *)target - Mates) - 10;
    return !target ? -2 : target == &Player_Body ? -1 : (int)((const Enemy *)target - Enemies);
}

/** @brief Print the player and all enemies. @param v Not used. */
static void do_show(const float *v) {
    (void)v;
    printf("player|%d|%d|%d|%d|%d|%d|%.0f|%.0f|%.0f\n", Health, Health_Armor, Health_Dead, Enemies_Killed, Enemies_Total,
           Exit_Shown, Player_Body.x, Player_Body.y, Player_Body.z);
    printf("weapon|%d|%d|%d|%d|%d\n", Weapon_Now, Weapon_Ammo[0], Weapon_Ammo[1], Weapon_Ammo[2], Weapon_Ammo[3]);
    for (Enemy *e = Enemies; e < Enemies + Enemies_Count; e++)
        printf("enemy|%d|%d|%d|%d|%.0f|%.0f|%.0f|%d|%d\n", e->kind ? *e->kind : 0, e->health, e->state, find_target(e->target),
               e->body.x, e->body.y, e->body.z, BodyFits(&e->body), FightSight(&Player_Body, &e->body));
    printf("end|%d|%d|%d|%d\n", sounds, pictures, missing, faults);
    fflush(stdout);
}

/** @brief Play with random keys. @param v Seconds and a number that starts the dice. */
static void do_random(const float *v) {
    static const int keys[] = {'W', 'W', 'W', 'A', 'S', 'D', 262, 263};
    srand((unsigned)v[1]);
    for (int i = (int)(v[0] / frame_time); i > 0; i--) {
        if (rand() % 20 == 0) held[keys[rand() % 8]] ^= 1, trigger = rand() % 3 > 0;
        pressed['E'] = rand() % 40 == 0, pressed['1' + rand() % 7] = rand() % 300 == 0;
        run_frame(), memset(pressed, 0, sizeof pressed);
    }
}

/** @brief One command: its word and its function. */
static const struct {
    const char *word;            ///< Word at the start of the line.
    void (*run)(const float *v); ///< What it does with up to three numbers.
} commands[] = {{"skill", do_skill}, {"at", do_at}, {"rate", do_rate}, {"hold", do_hold}, {"fire", do_fire},
                {"booth", do_booth}, {"hurt", do_hurt}, {"anger", do_anger}, {"wound", do_wound}, {"special", do_special},
                {"blast", do_blast}, {"weapon", do_weapon}, {"wait", do_wait}, {"press", do_press}, {"show", do_show},
                {"random", do_random}, {"number", do_number}, {"host", do_host}, {"join", do_join},
                {"close", do_close}, {"menu", do_menu}, {"mates", do_mates}, {"lines", do_lines}, {"done", do_done}};

/** @brief Start a new game on a map. @param name Name of the map. */
static void start_map(const char *name) {
    Game_Options.map = WadPackName(name);
    HealthStart(), MapEnter(), WeaponStart();
}

/** @brief Let a packet wait. @param text Number of the sender, a blank, and the bytes. */
static void add_packet(const char *text) {
    char *hex;
    Waiting *w = &waiting[last_packet % PACKETS];
    w->from = strtoull(text, &hex, 10), w->size = 0, hex++;
    for (unsigned b; w->size < PACKET_BYTES && sscanf(hex, "%2x", &b) == 1; hex += 2) w->data[w->size++] = (unsigned char)b;
    last_packet += last_packet - first_packet < PACKETS;
}

/** @brief Run one line of the input. @param line The line. */
static void run_line(const char *line) {
    char word[16] = "", name[16] = "";
    float v[3] = {0, 0, 0};
    if (!strncmp(line, "packet ", 7)) add_packet(line + 7);
    if (sscanf(line, "map %15s", name) == 1) start_map(name);
    sscanf(line, "%15s %f %f %f", word, v, v + 1, v + 2);
    for (size_t i = 0; i < COMMANDS; i++)
        if (!strcmp(word, commands[i].word)) commands[i].run(v);
}

/**
 * @brief Load the WAD files and play what the input says.
 *
 * @param argc  Number of words.
 * @param argv  WAD files.
 * @return int  0 on success, 1 without a WAD file, 2 without a map.
 */
int main(int argc, char **argv) {
    static char line[PACKET_BYTES * 2 + 64];
    for (int i = 1; i < argc; i++)
        if (!WadAdd(argv[i])) return 1;
    while (fgets(line, sizeof line, stdin)) run_line(line);
    return 0;
}
