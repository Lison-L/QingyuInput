#ifndef QINGYU_RIME_BRIDGE_H
#define QINGYU_RIME_BRIDGE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct QYRimeContext {
  char *preedit;
  char *commit_preview;
  char *raw_input;
  int cursor_pos;
  int page_no;
  int page_size;
  int highlighted;
  int is_last_page;
  int candidate_count;
  char **candidates;
  char **comments;
} QYRimeContext;

int qy_rime_initialize(const char *shared_data_dir, const char *user_data_dir,
                       const char *log_dir);
void qy_rime_finalize(void);
int qy_rime_start_maintenance(int full_check);
void qy_rime_join_maintenance(void);
int qy_rime_is_maintenance(void);
const char *qy_rime_version(void);

uint64_t qy_rime_create_session(void);
void qy_rime_destroy_session(uint64_t session_id);
int qy_rime_process_key(uint64_t session_id, int keycode, int mask);
int qy_rime_select_candidate(uint64_t session_id, size_t index);
void qy_rime_clear_composition(uint64_t session_id);
void qy_rime_set_option(uint64_t session_id, const char *name, int value);

int qy_rime_get_context(uint64_t session_id, QYRimeContext *out);
void qy_rime_free_context(QYRimeContext *ctx);
int qy_rime_take_commit(uint64_t session_id, char **out_text);
void qy_rime_free_string(char *text);

#ifdef __cplusplus
}
#endif

#endif

