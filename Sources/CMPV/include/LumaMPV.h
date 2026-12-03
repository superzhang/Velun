#pragma once
void *luma_create(int headless, const char *hwdec);
void luma_destroy(void *player);
int luma_load(void *player, const char *path, double start);
int luma_add_external_subtitle(void *player, const char *path);
int luma_prefer_external_subtitle(void *player, const char *path);
int luma_command(void *player, const char *command, const char *argument, const char *argument2);
int luma_set(void *player, const char *name, const char *value);
char *luma_get(void *player, const char *name);
void luma_free(void *value);
// Drains one event. Returns 0 when none is pending, otherwise a compact code the Swift side switches
// on: 1 file loaded, 2 playback error, 3 time-pos, 4 duration, 5 pause, 6 buffering, 7 track-list,
// 8 end of file, 10 eof-reached, 11..25 observed properties, 19 rejected setting, 26 failed command.
int luma_event(void *player, double *number, const char **error);
void *luma_render_create(void *player, int reshape_dolby_vision);
int luma_render(void *render, int width, int height, int floating_point, int framebuffer);
void luma_render_free(void *render);

void *luma_frame_flag_create(void);
void luma_frame_flag_free(void *flag);
int luma_frame_flag_take(void *flag);
void luma_render_watch(void *render, void *flag);

int luma_track_count(const void *node);
long long luma_track_id(const void *node, int index);
const char *luma_track_string(const void *node, int index, const char *key);

double luma_node_number(const void *node, int index, const char *key);
